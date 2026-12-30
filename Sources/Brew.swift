import Foundation

// brew ffmpeg: what a Homebrew package is, whether it is here, and the command that puts it here or brings it up
// to date. Nothing about any package is written in this file: it is all read from the list Homebrew itself keeps
// on this Mac, of every package there is, and so is as good for one as for another. Homebrew is not run.
struct Brew {
    struct Package: Equatable {
        var name: String, cask: Bool, about: String, version: String
        var homepage = "", titles: [String] = [], aliases: [String] = [], programs: [String] = [], needs: [String] = []
        var updatesItself = false, caveats: String?, retired: String?, scheme = 0
        var formerly: [String] = []          // names it was installed under before it was given this one
        var install: String { "brew install \(cask ? "--cask " : "")\(name)" }
        var upgrade: String { "brew upgrade \(cask ? "--cask " : "")\(name)" }
    }
    struct Catalogue {
        var packages: [Package] = []
        var byName: [String: Int] = [:]          // formulae before casks of the same name, as Homebrew has it
        var casks: [String: Int] = [:]
        var otherNames: [String: String] = [:]   // aliases, and names given up
        var byProgram: [String: [Int]] = [:]
    }

    static let installer = "/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""

    // MARK: Where Homebrew is

    // Set by the tests, to a Homebrew made up for them, or to none.
    nonisolated(unsafe) static var prefix: () -> String? = {
        ["/opt/homebrew", "/usr/local"].first { FileManager.default.isExecutableFile(atPath: $0 + "/bin/brew") }
    }
    nonisolated(unsafe) static var lists: () -> [URL] = {
        let api = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Caches/Homebrew/api")
        func files(_ folder: URL) -> [URL] { (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] }
        func age(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        // Everything in one, as Homebrew has kept it of late; or the two there were before.
        if let one = files(api.appending(path: "internal")).filter({ $0.lastPathComponent.hasPrefix("packages.") && $0.lastPathComponent.hasSuffix(".jws.json") }).max(by: { age($0) < age($1) }) { return [one] }
        return ["formula.jws.json", "cask.jws.json"].map { api.appending(path: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    // The versions of it that are here, the newest last.
    static func installed(_ p: Package) -> [String] {
        guard let prefix = prefix() else { return [] }
        for name in [p.name] + p.formerly {
            let folder = prefix + (p.cask ? "/Caskroom/" : "/Cellar/") + name
            // Linked, as an old name to the new, it is there under the new.
            let here = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { !$0.hasPrefix(".") }
            if !here.isEmpty { return here.sorted { $0.compare($1, options: .numeric) == .orderedAscending } }
        }
        return []
    }
    // Whether the one here is older. Now and then a package begins to be numbered anew, 3.5 after 3.6, and has a
    // number for how often it has, which what is installed keeps too.
    private static func older(_ here: String, _ p: Package) -> Bool {
        if p.scheme > 0, let prefix = prefix() {
            for name in [p.name] + p.formerly {
                guard let data = FileManager.default.contents(atPath: "\(prefix)/Cellar/\(name)/\(here)/INSTALL_RECEIPT.json"), let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let versions = (d["source"] as? [String: Any])?["versions"] as? [String: Any] else { continue }
                let scheme = versions["version_scheme"] as? Int ?? 0
                if scheme != p.scheme { return scheme < p.scheme }
            }
        }
        return here.compare(p.version, options: .numeric) == .orderedAscending
    }
    // The program of this name that is here already, from another package or from macOS.
    static func program(_ name: String) -> (path: String, from: (name: String, version: String)?)? {
        guard name.range(of: "^[a-z0-9][a-z0-9+._-]*$", options: .regularExpression) != nil else { return nil }
        if let prefix = prefix(), let to = try? FileManager.default.destinationOfSymbolicLink(atPath: "\(prefix)/bin/\(name)") {
            let parts = to.split(separator: "/").map(String.init)
            if let i = parts.firstIndex(of: "Cellar"), parts.count > i + 2 { return ("\(prefix)/bin/\(name)", (parts[i + 1], parts[i + 2])) }
        }
        guard system(name) else { return nil }
        return (path: "/usr/bin/\(name)", from: nil)
    }
    nonisolated(unsafe) static var system: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: "/usr/bin/" + $0) }
    private static func allInstalled() -> (formulae: Set<String>, casks: Set<String>) {
        guard let prefix = prefix() else { return ([], []) }
        func names(_ f: String) -> Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: prefix + f)) ?? []) }
        return (names("/Cellar"), names("/Caskroom"))
    }

    // MARK: The list

    static let changed = Notification.Name("SpotlightAddonsPackagesRead")
    nonisolated(unsafe) static var synchronous = false          // for the tests
    nonisolated(unsafe) private static var read: (catalogue: Catalogue, files: [URL], at: Date)?
    nonisolated(unsafe) private static var reading = false

    static func forget() { read = nil }

    // Read once, away from the keys being typed, and again when Homebrew has written a newer one.
    static var catalogue: Catalogue? {
        let files = lists()
        let newest = files.compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }.max() ?? .distantPast
        if let read, read.files == files, read.at == newest { return read.catalogue }
        guard !files.isEmpty else { return nil }
        if synchronous { let c = parsed(files); read = (c, files, newest); return c }
        if !reading {
            reading = true
            DispatchQueue.global(qos: .userInitiated).async {
                let c = parsed(files)
                DispatchQueue.main.async {
                    read = (c, files, newest); reading = false
                    NotificationCenter.default.post(name: changed, object: nil)
                }
            }
        }
        return read?.catalogue
    }

    // Signed, the list is a line about the signature and then the list itself, or has the list within it as text.
    static func parsed(_ files: [URL]) -> Catalogue {
        var formulae: [(String, [String: Any])] = [], casks: [(String, [String: Any])] = [], other: [String: String] = [:]
        for url in files {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { continue }
            var root = (try? JSONSerialization.jsonObject(with: data)) as Any?
            if root == nil, let line = data.firstIndex(of: 10) { root = try? JSONSerialization.jsonObject(with: data[data.index(after: line)...]) }
            if let d = root as? [String: Any], let inner = d["payload"] as? String { root = try? JSONSerialization.jsonObject(with: Data(inner.utf8)) }
            if let d = root as? [String: Any] {
                formulae += (d["formulae"] as? [String: [String: Any]] ?? [:]).map { ($0.key, $0.value) }
                casks += (d["casks"] as? [String: [String: Any]] ?? [:]).map { ($0.key, $0.value) }
                for key in ["formula_aliases", "formula_renames", "cask_renames"] { other.merge(d[key] as? [String: String] ?? [:]) { a, _ in a } }
            } else if let all = root as? [[String: Any]] {
                for d in all { if let n = d["token"] as? String { casks.append((n, d)) } else if let n = d["name"] as? String { formulae.append((n, d)) } }
            }
        }
        var out = Catalogue()
        func strings(_ v: Any?) -> [String] { (v as? [Any])?.compactMap { $0 as? String } ?? (v as? String).map { [$0] } ?? [] }
        let today = ISO8601DateFormatter.string(from: Moment.now(), timeZone: .current, formatOptions: .withFullDate)
        func retired(_ d: [String: Any]) -> String? {
            // Each from a day, which may be yet to come: 2027-09-07, and as text sorts by date.
            func day(_ args: String, _ plain: String) -> String? { (d[args] as? [String: Any]).flatMap { ($0[":date"] ?? $0["date"]) as? String } ?? d[plain] as? String }
            if d["disabled"] as? Bool == true || day("disable_args", "disable_date").map({ $0 <= today }) == true { return "Disabled: Homebrew no longer installs it." }
            if let end = day("disable_args", "disable_date") { return "To be disabled by Homebrew on \(end)." }
            if d["deprecated"] as? Bool == true || day("deprecate_args", "deprecation_date").map({ $0 <= today }) == true { return "Deprecated by Homebrew." }
            return nil
        }
        for (name, d) in formulae.sorted(by: { $0.0 < $1.0 }) {
            let revision = d["revision"] as? Int ?? 0, stable = d["stable_version"] as? String ?? (d["versions"] as? [String: Any])?["stable"] as? String ?? ""
            var p = Package(name: name, cask: false, about: d["desc"] as? String ?? "", version: stable + (revision > 0 && !stable.isEmpty ? "_\(revision)" : ""))
            p.homepage = d["homepage"] as? String ?? ""
            p.aliases = strings(d["aliases"]); p.programs = strings(d["executables"])
            // Those it is run with, and not those only for building or testing it, or that say what Mac it is for.
            p.needs = (d["stable_dependencies"] as? [Any] ?? d["dependencies"] as? [Any] ?? []).compactMap { one -> String? in
                if let s = one as? String { return s.hasPrefix(":") ? nil : s }
                guard let (name, tags) = (one as? [String: Any])?.first, !name.hasPrefix(":") else { return nil }
                return strings(tags).contains { [":build", ":test"].contains($0) } ? nil : name
            }
            p.scheme = d["version_scheme"] as? Int ?? 0
            p.caveats = d["caveats"] as? String; p.retired = retired(d)
            out.byName[name] = out.packages.count
            for a in p.aliases { other[a] = other[a] ?? name }
            for e in p.programs { out.byProgram[e.lowercased(), default: []].append(out.packages.count) }
            out.packages.append(p)
        }
        for (name, d) in casks.sorted(by: { $0.0 < $1.0 }) {
            var p = Package(name: name, cask: true, about: d["desc"] as? String ?? "", version: d["version"] as? String ?? "")
            p.homepage = d["homepage"] as? String ?? ""
            p.titles = strings(d["names"] ?? d["name"])
            p.updatesItself = d["auto_updates"] as? Bool ?? false
            p.caveats = (d["raw_caveats"] ?? d["caveats"]) as? String; p.retired = retired(d)
            out.casks[name] = out.packages.count
            out.packages.append(p)
        }
        out.otherNames = other
        for (old, new) in other { if let i = out.byName[new] ?? out.casks[new] { out.packages[i].formerly.append(old) } }
        return out
    }

    // The package of that name; of another name it has; or that has the program of that name, as ripgrep has rg.
    static func find(_ name: String, in c: Catalogue) -> (package: Package, others: [Package])? {
        if let i = c.byName[name] ?? c.otherNames[name].flatMap({ c.byName[$0] ?? c.casks[$0] }) ?? c.casks[name] {
            return (c.packages[i], c.packages[i].cask ? [] : c.casks[name].map { [c.packages[$0]] } ?? [])
        }
        guard let owners = c.byProgram[name], !owners.isEmpty else { return nil }
        let here = allInstalled().formulae
        let sorted = owners.map { c.packages[$0] }.sorted { (here.contains($0.name) ? 0 : 1, $0.programs.count, $0.name.count, $0.name) < (here.contains($1.name) ? 0 : 1, $1.programs.count, $1.name.count, $1.name) }
        return (sorted[0], Array(sorted.dropFirst()))
    }

    // Where an installed package is, and the programs of it that can be typed.
    private static func root(_ name: String?) -> String? { name.flatMap { n in prefix().map { $0 + "/opt/" + n } }.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil } }
    private static func linked(_ name: String?) -> [String]? {
        guard let root = root(name), let all = try? FileManager.default.contentsOfDirectory(atPath: root + "/bin"), !all.isEmpty else { return nil }
        return all.filter { !$0.hasPrefix(".") }
    }

    // MARK: What is typed

    private static let words: Set<String> = ["install", "info", "home", "list", "update", "upgrade", "uninstall", "remove", "search", "doctor", "cleanup", "outdated", "tap", "untap", "services", "deps", "uses",
                                             "leaves", "pin", "unpin", "link", "unlink", "config", "autoremove", "bundle", "desc", "cat", "edit", "audit", "help", "reinstall", "fetch", "log", "commands", "options"]

    // The name after brew, or after brew install or brew info, and where it begins, in UTF-16.
    static func asked(_ typed: String) -> (name: String, at: Int)? {
        guard typed.count <= 80, let r = typed.range(of: "^\\s*(?:home)?brew\\s+(?:(?:install|info|upgrade|desc)\\s+)?(?:--casks?\\s+|--formulae?\\s+)?", options: [.regularExpression, .caseInsensitive]) else { return nil }
        let name = String(typed[r.upperBound...])
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty, name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "@+-_./ ".contains($0)) }) else { return nil }
        return (name.trimmingCharacters(in: .whitespaces).lowercased(), typed[..<r.upperBound].utf16.count)
    }

    // What fits what has been typed of a name, but not once it is a name.
    static func list(_ typed: String, caret: Int?) -> Completion.List? {
        guard let (name, at) = asked(typed), prefix() != nil, caret.map({ $0 >= (typed as NSString).length }) ?? true, let c = catalogue,
              c.byName[name] == nil, c.casks[name] == nil, !words.contains(name) else { return nil }
        let items = matching(name, in: c)
        // rg is whole already, though it is a program and no package; but for that only where nothing begins with it.
        guard !items.isEmpty, !(c.byProgram[name] != nil && !items.contains { $0.insertion.hasPrefix(name) }) else { return nil }
        return Completion.List(text: typed, stage: .package, fragment: name, replaced: NSRange(location: at, length: (typed as NSString).length - at), items: items)
    }

    // The likelier first: one that has a program of just this name, or whose own name begins so; of those, one that
    // is here, and then those most often installed.
    static func matching(_ q: String, in c: Catalogue, most: Int = 40) -> [Completion.Item] {
        let counts = Popularity.counts
        let here = allInstalled(), dashed = q.replacingOccurrences(of: " ", with: "-")
        var found: [(rank: Int, i: Int, program: String?)] = []
        for (i, p) in c.packages.enumerated() {
            if p.name.hasPrefix(dashed) { found.append((1, i, nil)) }
            else if p.programs.contains(where: { $0 == q }) { found.append((1, i, q)) }
            else if p.titles.contains(where: { $0.lowercased().hasPrefix(q) }) { found.append((2, i, nil)) }
            else if q.count > 1, p.name.contains("-" + dashed) { found.append((3, i, nil)) }
            else if q.count > 2, p.name.contains(dashed) || p.titles.contains(where: { $0.lowercased().contains(q) }) { found.append((4, i, nil)) }
        }
        func isHere(_ p: Package) -> Bool { (p.cask ? here.casks : here.formulae).contains(p.name) }
        return found.sorted { a, b in
            let (p, q) = (c.packages[a.i], c.packages[b.i])
            let (m, n) = (counts[(p.cask ? "c:" : "") + p.name] ?? 0, counts[(q.cask ? "c:" : "") + q.name] ?? 0)
            if (p.retired == nil) != (q.retired == nil) { return p.retired == nil }
            // Here already, it counts for ten times as many; found only by a later word of its name, or by what is
            // somewhere within it, for fewer: chrome is first of all Google Chrome, but not everything with an f in it is ffmpeg.
            func weight(_ count: Int, _ rank: Int, _ here: Bool) -> Double { Double(count + 1) * (here ? 10 : 1) * [1, 1, 0.8, 0.5, 0.02][rank] }
            let (x, y) = (weight(m, a.rank, isHere(p)), weight(n, b.rank, isHere(q)))
            return x != y ? x > y : (a.rank, p.name.count, p.name) < (b.rank, q.name.count, q.name)
        }.prefix(most).map { f in
            let p = c.packages[f.i]
            return Completion.Item(title: p.name, detail: (isHere(p) ? "Installed · " : "") + (f.program.map { "has \($0) · " } ?? "") + (p.about.isEmpty ? p.titles.first ?? "" : p.about), insertion: p.name)
        }
    }

    // MARK: The answer

    static func parse(_ typed: String) -> Lookup? {
        guard let (name, _) = asked(typed), !words.contains(name) else { return nil }
        // Without Homebrew, how to have it, and then this; for a name that could be one, as nothing here can say.
        guard prefix() != nil else {
            guard name.range(of: "^[a-z0-9][a-z0-9@+._-]*$", options: .regularExpression) != nil, name.count > 1 else { return nil }
            let page = Guide.of([name], roots: [])
            var l = Lookup(asked: "brew \(name)", symbol: "shippingbox", solution: Solution(exact: installer, approx: "Homebrew is required first; then run brew install \(name)"),
                           lines: ["Homebrew is not installed"], title: "Package", copyText: installer)
            l.verbatim = true
            l.draft = page.flatMap(CommandDraft.init)
            l.sheets = [Sheet(title: "Commands", rows: [.init("Install Homebrew (official command from brew.sh)", code: installer), .init("Then install \(name)", code: "brew install \(name)")])] + uses(page)
            return l
        }
        guard let c = catalogue else {
            guard lists().isEmpty, name.range(of: "^[a-z0-9][a-z0-9@+._-]*$", options: .regularExpression) != nil else { return nil }   // still being read
            var l = Lookup(asked: "brew \(name)", symbol: "shippingbox", solution: Solution(exact: "brew install \(name)", approx: "Homebrew’s package list is missing; brew update downloads it"), lines: ["brew install \(name)"], title: "Package", copyText: "brew install \(name)")
            l.verbatim = true
            return l
        }
        guard let (p, others) = find(name, in: c) else { return nil }
        let have = installed(p), newest = have.last
        // Not said of an app that updates itself, whose version here is only the one it came as.
        let behind = newest.map { !p.updatesItself && !p.version.isEmpty && older($0, p) } ?? false
        let command = newest == nil ? p.install : behind ? p.upgrade : nil
        // ffmpeg is here where ffmpeg-full is, and need not be installed again to be used.
        let already = newest == nil && !p.cask ? program(p.programs.contains(name) ? name : p.name) : nil
        let solution: Solution
        if let from = already?.from {
            solution = Solution(exact: "\(p.programs.contains(name) ? name : p.name) \(from.version) is installed", approx: "Provided by \(from.name)" + (p.about.isEmpty ? "" : ": " + p.about))
        } else if let command {
            solution = Solution(exact: command, approx: (newest.map { "\($0) installed, \(p.version) available" } ?? "Not installed; version \(p.version)") + (p.about.isEmpty ? "" : ": " + p.about))
        } else {
            solution = Solution(exact: "\(p.name) \(newest!) is installed", approx: p.about.isEmpty ? "Up to date" : p.about)
        }
        var l = Lookup(asked: "brew \(p.name)", symbol: "shippingbox", solution: solution, lines: [already?.from.map { "\(p.programs.contains(name) ? name : p.name) \($0.version), provided by \($0.name)" } ?? (newest == nil ? "\(p.name) \(p.version), not installed" : "\(p.name) \(newest!), installed" + (behind ? "; \(p.version) available" : p.updatesItself ? "" : ", up to date"))],
                       title: "Package", copyText: (already?.from == nil ? command : nil) ?? (p.programs.contains(name) ? name : nil) ?? p.programs.first { $0 == p.name } ?? p.name)
        l.verbatim = command != nil && already?.from == nil
        // What it is first, and all else about it in small under that.
        var about = [Sheet.Row("", p.about.isEmpty ? p.titles.first ?? p.name : p.about), Sheet.Row("", l.lines[0])], commands = [Sheet.Row]()
        if let why = p.retired { about.append(.init("Status", why)) }
        if name != p.name { about.append(.init("Match", c.byProgram[name] != nil && c.otherNames[name] == nil ? "It provides the command \(name)." + (others.isEmpty ? "" : " So do \(others.prefix(4).map(\.name).joined(separator: ", ")).") : "\(name) is another name for it.")) }
        else if let app = others.first { about.append(.init("App of the same name", "\(app.titles.first ?? app.name): \(app.install)")) }
        let provided = linked(already?.from?.name ?? (newest == nil ? nil : p.name)) ?? p.programs
        if !provided.isEmpty {
            let main = (provided.contains(p.name) ? [p.name] : []) + provided.filter { $0 != p.name && p.name.contains($0) }.sorted { ($1.count, $0) < ($0.count, $1) } + provided.filter { $0 != p.name && !p.name.contains($0) }.sorted { (-$0.commonPrefix(with: p.name).count, $0.count, $0) < (-$1.commonPrefix(with: p.name).count, $1.count, $1) }
            about.append(.init(provided.count == 1 ? "Command" : "Commands", main.prefix(provided.count > 6 ? 5 : 6).joined(separator: ", ") + (provided.count > 6 ? " and \(provided.count - 5) more" : "")))
        }
        // A library, which there is no knowing how to use from its name.
        if !p.cask, p.programs.isEmpty, provided.isEmpty { about.append(.init("", "A library for use by other programs; it provides no command.")) }
        else if !p.cask, Guide.searched(Guide.names(p)) { about.append(.init("", newest == nil ? "Its options are not published; they are read from the program once it is installed." : "Its options are not published, and the program does not list them.")) }
        if already != nil, already?.from == nil { about.append(.init("Also", "macOS supplies its own, \(already!.path)")) }
        if !p.needs.isEmpty { about.append(.init("Dependencies", p.needs.count > 6 ? "\(p.needs.count)" : p.needs.joined(separator: ", "))) }
        if !p.homepage.isEmpty { about.append(.init("Homepage", p.homepage)) }
        if let note = p.caveats?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty, note.count < 400 { about.append(.init("Note", note)) }
        if newest == nil { commands.append(.init(already?.from == nil ? "" : "Install the separate \(p.name) package, \(p.version)", code: p.install)) } else {
            if behind { commands.append(.init("", code: p.upgrade)) }
        }
        // Of one that is here, how it is used comes before how it is taken away.
        let guide = p.cask || p.programs.isEmpty && provided.isEmpty ? nil : Guide.of(Guide.names(p), roots: root(already?.from?.name ?? (newest == nil ? nil : p.name)).map { [$0] } ?? [], package: p.name)
        let use = uses(guide), install = Sheet(title: newest == nil ? "Install" : "Upgrade", rows: commands)
        let remove = newest == nil ? [] : [Sheet(title: "Uninstall", rows: [.init("", code: "brew uninstall \(p.cask ? "--cask " : "")\(p.name)")])]
        l.sheets = [Sheet(title: "About", rows: about, look: .about)] + (newest == nil && already?.from == nil || behind ? [install] + use : commands.isEmpty ? use : use + [install]) + remove
        l.draft = guide.flatMap(CommandDraft.init)
        return l
    }

    // Its form, and its options, to be switched on into a command.
    private static func uses(_ guide: Guide?) -> [Sheet] {
        guard let guide else { return [] }
        var out: [Sheet] = []
        if let usage = guide.usage { out.append(Sheet(title: "Usage", rows: [.init(guide.tried ? "As used in Homebrew’s test" : "", code: usage)])) }
        if !guide.commands.isEmpty { out.append(Sheet(title: "Common commands", rows: guide.commands.map { .init($0.says, code: $0.command) }, look: .choice)) }
        if !guide.flags.isEmpty { out.append(Sheet(title: "Options", rows: guide.flags.map { .init($0.name, $0.says) }, look: .switches)) }
        return out
    }
}

private extension Array { func appending(_ other: [Element]) -> [Element] { self + other } }

// Rows of the panel that are words or commands and not mathematics: each with a small name over it, copied by a click.
struct Sheet {
    struct Row { var label: String, text: String, code: Bool
        init(_ label: String, _ text: String) { (self.label, self.text, self.code) = (label, text, false) }
        init(_ label: String, code: String) { (self.label, text, self.code) = (label, code, true) }
    }
    // A name over each; options, each with its switch; commands, of which one is chosen; the first in full, and the rest small under it.
    enum Look: Equatable { case rows, switches, choice, about, map, country(String), facts
        var isMap: Bool { if case .country = self { return true }; return self == .map }
    }
    var title: String
    var rows: [Row]
    var note: String? = nil
    var look = Look.rows
}

// How often each package is installed, as Homebrew itself counts and gives out: the whole list, had once a week and
// kept, so that what is typed is told to no one. Until it has come, the shorter names are first.
enum Popularity {
    nonisolated(unsafe) static var folder: URL? = Guide.folder?.deletingLastPathComponent()
    nonisolated(unsafe) static var transport: (URLRequest, @escaping (_ status: Int?, Data?) -> Void) -> Void = { Guide.transport($0, $1) }
    nonisolated(unsafe) private static var had: [String: Int]?
    nonisolated(unsafe) private static var tried: Date?
    static func forget() { had = nil; tried = nil }

    static var counts: [String: Int] {
        let file = folder?.appending(path: "installs.json")
        let age = file.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }.map { Date().timeIntervalSince($0) } ?? .infinity
        if had == nil, let file, let data = try? Data(contentsOf: file) { had = (try? JSONDecoder().decode([String: Int].self, from: data)) }
        if age > 7 * 86400, folder != nil, tried.map({ Date().timeIntervalSince($0) > 3600 }) ?? true {
            tried = Date()
            var all: [String: Int] = [:]
            let group = DispatchGroup()
            for (path, key, mark) in [("install-on-request", "formula", ""), ("cask-install", "cask", "c:")] {
                group.enter()
                transport(URLRequest(url: URL(string: "https://formulae.brew.sh/api/analytics/\(path)/30d.json")!, timeoutInterval: 30)) { status, data in
                    let found = status == 200 ? read(data, key, mark) : [:]
                    DispatchQueue.main.async { all.merge(found) { a, b in a + b }; group.leave() }
                }
            }
            group.notify(queue: .main) {
                guard !all.isEmpty else { return }
                had = all
                if let file, let folder, let data = try? JSONEncoder().encode(all) {
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try? data.write(to: file)
                }
                NotificationCenter.default.post(name: Brew.changed, object: nil)
            }
        }
        return had ?? [:]
    }

    // { "items": [ { "formula": "node", "count": "1,234,567" } ] }: with any options it was installed with after its name.
    static func read(_ data: Data?, _ key: String, _ mark: String) -> [String: Int] {
        guard let data, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let items = root["items"] as? [[String: Any]] else { return [:] }
        return items.reduce(into: [:]) { out, item in
            guard let name = (item[key] as? String)?.split(separator: " ").first, let n = (item["count"] as? String).flatMap({ Int($0.filter(\.isNumber)) }) ?? item["count"] as? Int, n > 9 else { return }
            out[mark + name, default: 0] += n
        }
    }
}
