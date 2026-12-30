import AppKit
import CryptoKit
import Security
import UserNotifications

// The latest release on GitHub: looked for once a day, or when asked in General; said to be there, and put in
// the place of this one only when that is chosen.
//
// A release is taken for one only if all of these hold: its file is what GitHub says it is, by its digest; what is in it is
// this app, newer than this one, for this macOS; and it is signed by the same developer as this one is. The last is the one that
// matters: whoever could put a file on the page could write its digest too, and could not sign it.
//
// The version there was is kept until the new one has been open for a moment, and is put back if it does not come to that.

struct UpdateFault: Error, Equatable {
    let said: String
    static let offline = UpdateFault(said: "GitHub could not be reached.")
    static let none = UpdateFault(said: "GitHub gave no release that can be installed.")
    static let cut = UpdateFault(said: "The download was interrupted.")
    static let damaged = UpdateFault(said: "The download is not the file that was released. Nothing was changed.")
    static let foreign = UpdateFault(said: "The download is not signed by the developer of this app. Nothing was changed.")
    static let place = UpdateFault(said: "This copy cannot be replaced where it is. Move Spotlight Add-ons to the Applications folder, or download the update by hand.")
    static let own = UpdateFault(said: "This copy is not signed by a developer, so an update cannot be verified against it. Download the update by hand.")
    static let room = UpdateFault(said: "There is not enough free space on the disk.")
    static func system(_ v: String) -> UpdateFault { UpdateFault(said: "The update requires macOS \(v) or later.") }
    static func restored(_ v: String) -> UpdateFault { UpdateFault(said: "Version \(v) could not be opened, and this version was restored.") }
}

@Observable final class Updater {
    static let shared = Updater()

    enum State: Equatable { case idle, checking, current, available(Release), downloading(Release, Double), installing(Release), failed(UpdateFault, Release?) }
    private(set) var state = State.idle

    #if UPDATE_TEST
    private static let latest = URL(string: ProcessInfo.processInfo.environment["UPDATE_FROM"] ?? "http://localhost:1/")!
    #else
    private static let latest = URL(string: "https://api.github.com/repos/Arstoienn/SpotlightAddons/releases/latest")!
    #endif
    static let version = Version(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") ?? Version("0.0")!
    static let page = URL(string: "https://github.com/Arstoienn/SpotlightAddons/releases/latest")!
    private static let id = Bundle.main.bundleIdentifier ?? "com.arstoienn.spotlight-addons"

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watch: NSKeyValueObservation?

    static var automatic: Bool { UserDefaults.standard.object(forKey: "checkForUpdates") as? Bool ?? true }
    var checked: Date? { UserDefaults.standard.object(forKey: "updatesChecked") as? Date }

    // As the app starts: looked for a moment later, and then once a day however long it stays open.
    func begin() {
        arrived()
        let look = { [weak self] in
            guard let self, Updater.automatic, -(checked?.timeIntervalSinceNow ?? -.infinity) > 86_000 else { return }
            if case .downloading = state { return }
            if case .installing = state { return }
            check(asked: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: look)
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in look() }
        timer?.tolerance = 300
    }

    // asked: by hand, when that there is no answer is said; not by itself, when it is tried again in an hour.
    func check(asked: Bool = true) {
        switch state { case .checking, .downloading, .installing: return; default: break }
        let before = state
        state = .checking
        var request = URLRequest(url: Updater.latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SpotlightAddons", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            let code = (response as? HTTPURLResponse)?.statusCode
            DispatchQueue.main.async {
                guard let self else { return }
                guard code == 200, let data, let release = Release(data) else {
                    self.state = asked ? .failed(code == 200 ? .none : .offline, nil) : before
                    return
                }
                UserDefaults.standard.set(Date(), forKey: "updatesChecked")
                guard release.version > Updater.version else { self.state = .current; return }
                self.state = .available(release)
                if !asked { self.tell(release) }
            }
        }.resume()
    }

    // MARK: Putting it in place

    func install() {
        let release: Release
        switch state { case .available(let r): release = r; case .failed(_, let r?): release = r; default: return }
        let app = Bundle.main.bundleURL
        if let fault = Updater.obstacle(app, release.size) { state = .failed(fault, release); return }
        #if !UPDATE_TEST
        guard release.file.scheme == "https", release.file.host == "github.com" else { state = .failed(.none, release); return }
        #endif
        guard let team = Updater.team(app) else { state = .failed(.own, release); return }
        guard let folder = try? FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true) else { state = .failed(.place, release); return }
        state = .downloading(release, 0)
        func end(_ fault: UpdateFault) {
            try? FileManager.default.removeItem(at: folder)
            DispatchQueue.main.async { self.watch = nil; self.state = .failed(fault, release) }
        }
        let zip = folder.appendingPathComponent("update.zip")
        let task = URLSession.shared.downloadTask(with: release.file) { file, response, _ in
            guard let file, (response as? HTTPURLResponse)?.statusCode == 200, (try? FileManager.default.moveItem(at: file, to: zip)) != nil else { return end(.cut) }
            DispatchQueue.main.async { self.watch = nil; self.state = .installing(release) }
            do {
                let new = try Updater.verified(zip, release, in: folder, team: team, id: Updater.id, over: Updater.version)
                DispatchQueue.main.async { if !Updater.exchange(new, for: app, in: folder, release.version) { end(.place) } }
            } catch { end(error as? UpdateFault ?? .damaged) }
        }
        watch = task.progress.observe(\.fractionCompleted) { progress, _ in
            let part = progress.fractionCompleted
            DispatchQueue.main.async { if case .downloading(_, let had) = self.state, part - had > 0.005 { self.state = .downloading(release, part) } }
        }
        task.resume()
    }

    // Why this copy cannot be replaced: opened from the disk image or folder it was downloaded to, macOS runs it from
    // a place of its own that cannot be written to; or the folder is not this user's to change.
    static func obstacle(_ app: URL, _ size: Int) -> UpdateFault? {
        guard !app.path.contains("/AppTranslocation/"), FileManager.default.isWritableFile(atPath: app.path),
              FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else { return .place }
        let free = try? app.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        return (free ?? .max) < Int64(size) * 6 ? .room : nil
    }

    // The app in the file, once all that has to hold does.
    static func verified(_ zip: URL, _ release: Release, in folder: URL, team: String, id: String, over current: Version) throws -> URL {
        guard try hash(zip) == release.digest else { throw UpdateFault.damaged }
        let out = folder.appendingPathComponent("new")
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", zip.path, out.path]
        unzip.standardError = FileHandle.nullDevice
        try unzip.run()
        unzip.waitUntilExit()
        let apps = ((try? FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "app" }
        guard unzip.terminationStatus == 0, apps.count == 1, let app = apps.first else { throw UpdateFault.damaged }
        // The signature before anything in it is believed.
        guard isSigned(app, team: team, id: id) else { throw UpdateFault.foreign }
        guard let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              let version = (info["CFBundleShortVersionString"] as? String).flatMap(Version.init), version == release.version, version > current else { throw UpdateFault.damaged }
        if let least = info["LSMinimumSystemVersion"] as? String, let v = Version(least) {
            let has = ProcessInfo.processInfo.operatingSystemVersion
            if Version("\(has.majorVersion).\(has.minorVersion).\(has.patchVersion)")! < v { throw UpdateFault.system(least) }
        }
        return app
    }

    private static func hash(_ file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var sha = SHA256()
        while let part = try handle.read(upToCount: 4 << 20), !part.isEmpty { sha.update(data: part) }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // Who signed an app: the ten letters and figures Apple knows a developer by. nil for one signed by nobody.
    static func team(_ app: URL) -> String? {
        var code: SecStaticCode?, info: CFDictionary?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String,
              team.count == 10, team.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return team
    }

    // Whole, everything in it, by a certificate of Apple's to that developer, and this app and no other of theirs.
    static func isSigned(_ app: URL, team: String, id: String) -> Bool {
        var code: SecStaticCode?, wanted: SecRequirement?
        guard id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-".contains($0)) }),
              SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString("anchor apple generic and identifier \"\(id)\" and certificate leaf[subject.OU] = \"\(team)\"" as CFString, [], &wanted) == errSecSuccess, let wanted
        else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode), wanted) == errSecSuccess
    }

    // An app cannot take its own place while it is open: a script waits for it to quit, exchanges the two, opens the new
    // one, and puts the old one back if that has not said within half a minute that it is up (arrived).
    static let pending = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(id).appendingPathComponent("update")
    static let script = """
    pid=$1; new=$2; app=$3; folder=$4; pending=$5; version=$6
    n=0; while kill -0 "$pid" 2>/dev/null; do n=$((n+1)); [ $n -gt 150 ] && { rm -f "$pending"; rm -rf "$folder"; exit 1; }; sleep 0.1; done
    old="$folder/old.app"
    if ! mv "$app" "$old"; then echo "failed $version" > "$pending"; open "$app"; rm -rf "$folder"; exit 1; fi
    if mv "$new" "$app"; then
        open "$app"
        n=0; while [ -e "$pending" ] && [ $n -lt 300 ]; do n=$((n+1)); sleep 0.1; done
        [ -e "$pending" ] || { rm -rf "$folder"; exit 0; }
        for p in $(pgrep -f "^$app/Contents/MacOS/"); do kill -9 "$p"; done
        mv "$app" "$folder/failed.app"
    fi
    mv "$old" "$app" && { echo "failed $version" > "$pending"; open "$app"; rm -rf "$folder"; }
    """

    private static func exchange(_ new: URL, for app: URL, in folder: URL, _ version: Version) -> Bool {
        do {
            try FileManager.default.createDirectory(at: pending.deletingLastPathComponent(), withIntermediateDirectories: true)
            try version.description.write(to: pending, atomically: true, encoding: .utf8)
            let shell = Process()
            shell.executableURL = URL(fileURLWithPath: "/bin/sh")
            shell.arguments = ["-c", script, "update", "\(ProcessInfo.processInfo.processIdentifier)", new.path, app.path, folder.path, pending.path, version.description]
            (shell.standardInput, shell.standardOutput, shell.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice, FileHandle.nullDevice)
            try shell.run()
        } catch {
            try? FileManager.default.removeItem(at: pending)
            return false
        }
        Log.always("Version \(Updater.version) quits, to be replaced by \(version).")
        NSApp.terminate(nil)
        return true
    }

    // The new version, up for two seconds, says so, and the old one is let go of. Or the old one, put back, says that it was.
    private func arrived() {
        guard let said = (try? String(contentsOf: Updater.pending, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        if said.hasPrefix("failed ") {
            try? FileManager.default.removeItem(at: Updater.pending)
            state = .failed(.restored(String(said.dropFirst(7))), nil)
            Log.always("Version \(said.dropFirst(7)) could not be opened; \(Updater.version) was put back.")
        } else if Version(said) == Updater.version {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                try? FileManager.default.removeItem(at: Updater.pending)
                self.state = .current
                Log.always("Updated to version \(Updater.version).")
            }
        }
    }

    // Found by itself: said once for each version, and a click on it opens General.
    private func tell(_ release: Release) {
        guard UserDefaults.standard.string(forKey: "updateTold") != release.version.description else { return }
        UserDefaults.standard.set(release.version.description, forKey: "updateTold")
        Notices.show("update", "Spotlight Add-ons \(release.version) is available", "Click to see what is new and to update.")
    }
}
