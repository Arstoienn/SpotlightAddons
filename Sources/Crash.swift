import AppKit
import CryptoKit
import UserNotifications

// When the app stops unexpectedly. The moment it does, a mark is left on disk and, if it had been
// running for more than half a minute, it is opened again (not after a crash on opening, which would
// only crash again). Opened after one, it says so in a notification, and the crash is written in
// SpotlightAddons.log whether or not the log is being kept: when, what stopped it, and, from the
// report macOS writes a few seconds later, where in the code it was and the report's own path.
enum Crash {
    private static let mark = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/SpotlightAddons.crashed")
    private static let reports = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")

    // Whether this launch is the one after a crash, which opens quietly, as at login.
    static var reopened: Bool { CommandLine.arguments.contains("--after-crash") }

    // Set up as the app starts. What the signal handler uses is made ready here, as it may do
    // nothing there but write a file and start a process.
    static func watch() {
        crashMark = strdup(mark.path)
        Freeze.done()
        startedAt = time(nil)
        let again = "sleep 1; /usr/bin/open -g -a '\(Bundle.main.bundlePath)' --args --after-crash"
        let argv = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: 4)
        argv[0] = strdup("/bin/sh"); argv[1] = strdup("-c"); argv[2] = strdup(again); argv[3] = nil
        reopenArguments = argv
        environment = environ
        var action = sigaction()
        action.__sigaction_u.__sa_handler = crashed
        // On a stack of its own, for a crash that is the main thread's running out.
        action.sa_flags = SA_ONSTACK
        let room = 1 << 17
        var stack = stack_t(ss_sp: malloc(room), ss_size: room, ss_flags: 0)
        sigaltstack(&stack, nil)
        sigemptyset(&action.sa_mask)
        for signal in [SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE, SIGQUIT] { sigaction(signal, &action, nil) }
        lookBack()
    }

    // A crash left marked by the last run: recorded, and said.
    private static func lookBack() {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: mark.path),
              let when = attributes[.modificationDate] as? Date else { return }
        let lines = (try? String(contentsOf: mark, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        let signal = lines.first.flatMap { Int32($0) } ?? 0
        if lines.count > 1 { Freeze.gave(lines[1]) }
        try? FileManager.default.removeItem(at: mark)
        Log.always("Spotlight Add-ons stopped " + (signal == SIGQUIT ? "responding" : "unexpectedly (\(name(signal)))") + (reopened ? " and was opened again." : "."))
        notify(reopened, frozen: signal == SIGQUIT)
        // macOS's report is written some seconds after the crash; looked for when it should be there.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { attachReport(since: when) }
    }

    private static func name(_ signal: Int32) -> String {
        switch signal {
        case SIGSEGV: "SIGSEGV, a bad memory access"
        case SIGBUS: "SIGBUS, a bad memory access"
        case SIGILL, SIGTRAP: "\(signal == SIGILL ? "SIGILL" : "SIGTRAP"), a check in the code that failed"
        case SIGABRT: "SIGABRT, an abort"
        case SIGFPE: "SIGFPE, an arithmetic fault"
        default: "signal \(signal)"
        }
    }

    // The newest report macOS wrote for the app since the crash: its exception, the frames of the
    // thread that crashed, and where it is.
    private static func attachReport(since when: Date) {
        let found = (try? FileManager.default.contentsOfDirectory(at: reports, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let report = found
            .filter { $0.lastPathComponent.hasPrefix("SpotlightAddons") && $0.pathExtension == "ips" }
            .compactMap { url in (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate).map { (url, $0) } }
            .filter { $0.1 >= when.addingTimeInterval(-10) }
            .max { $0.1 < $1.1 }?.0
        guard let report else { Log.always("No crash report from macOS was found in \(reports.path)."); return }
        var lines = ["Crash report: \(report.path)"]
        if let text = try? String(contentsOf: report, encoding: .utf8), let newline = text.firstIndex(of: "\n"),
           let body = try? JSONSerialization.jsonObject(with: Data(text[text.index(after: newline)...].utf8)) as? [String: Any] {
            if let exception = body["exception"] as? [String: Any] {
                lines.append("  Exception: " + [exception["type"], exception["signal"], exception["subtype"]].compactMap { $0 as? String }.joined(separator: ", "))
            }
            let images = (body["usedImages"] as? [[String: Any]]) ?? []
            if let threads = body["threads"] as? [[String: Any]], let crashed = threads.first(where: { $0["triggered"] as? Bool == true }),
               let frames = crashed["frames"] as? [[String: Any]] {
                lines.append("  The thread that crashed:")
                for frame in frames.prefix(12) {
                    let image = (frame["imageIndex"] as? Int).flatMap { $0 < images.count ? images[$0]["name"] as? String : nil } ?? "?"
                    lines.append("    \(frame["symbol"] as? String ?? "?") (\(image))")
                }
            }
        }
        Log.always(lines.joined(separator: "\n"))
    }

    private static func notify(_ reopened: Bool, frozen: Bool) {
        Notices.show("crash", frozen ? "Spotlight Add-ons stopped responding" : "Spotlight Add-ons quit unexpectedly", (reopened ? "It has been opened again. " : "") + "What happened is recorded in SpotlightAddons.log; click to open it.")
    }
}

// When the app stops answering without stopping: what is typed is worked out on the main thread, and while that goes
// on without end the card can neither follow Spotlight nor go away. So the main thread is asked every other second
// whether it is there, from a thread of its own. One that has been hard at work for five seconds and has not
// answered is stopped where it is, as a crash would stop it: the card goes with it, the app is opened again, and
// macOS's report says where in the code it was. What was being worked out is not tried again, whether it froze the
// app or crashed it, or the app, opened again with the same line still in Spotlight, would only stop again.
enum Freeze {
    private static let limit = 5.0            // seconds at work
    private static let blocked = 30.0         // seconds waiting for something else, which may yet come
    private static let lock = NSLock()
    nonisolated(unsafe) private static var answered = true
    nonisolated(unsafe) private static var given: Set<String> = []
    private static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/SpotlightAddons.frozen")
    // Another build may well manage what this one did not: the file is of the one that is running.
    private static let build = Bundle.main.executableURL.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }.map { "\(Int($0.timeIntervalSince1970))" } ?? ""

    // Whether this may be worked out, asked before it is; and that it has been. Between the two, what stops the app is
    // taken to be this. Kept as a digest: what is typed into Spotlight is nobody's business, a file's least of all.
    static func begins(_ text: String) -> Bool {
        let digest = SHA256.hash(data: Data(text.utf8)).map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
        guard !given.contains(digest) else { return false }
        workingOn.withMemoryRebound(to: CChar.self, capacity: 65) { _ = strlcpy($0, digest, 65) }
        return true
    }
    static func done() { workingOn[0] = 0 }

    // Left by the last run as what stopped it.
    fileprivate static func gave(_ digest: String) {
        let before = (try? String(contentsOf: file, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        let all = (before.first == build ? Array(before.dropFirst()) : []) + [digest]
        try? ([build] + all.suffix(50)).joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    // Set going on the main thread, after Crash.watch.
    static func watch() {
        let kept = (try? String(contentsOf: file, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        if kept.first == build { given = Set(kept.dropFirst()) } else { try? FileManager.default.removeItem(at: file) }
        let main = pthread_self(), port = pthread_mach_thread_np(main)
        let thread = Thread {
            while true {
                lock.withLock { answered = false }
                DispatchQueue.main.async { lock.withLock { answered = true } }
                var from = ProcessInfo.processInfo.systemUptime, last = from, spent = worked(port)
                while !lock.withLock({ answered }) {
                    Thread.sleep(forTimeInterval: 0.5)
                    let now = ProcessInfo.processInfo.systemUptime
                    // This thread was itself held up, as when the Mac is asleep or overrun: counted afresh.
                    if now - last > 2 { (from, spent) = (now, worked(port)) }
                    last = now
                    let waited = now - from, busy = worked(port) - spent
                    if waited > limit && busy > waited / 2 || waited > blocked { stop(main, busy: busy > waited / 2) }
                }
                Thread.sleep(forTimeInterval: 2)
            }
        }
        thread.name = "Freeze"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    // The time the thread has spent at work, in seconds.
    private static func worked(_ port: mach_port_t) -> Double {
        var info = thread_basic_info(), count = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<natural_t>.size)
        let read = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { thread_info(port, thread_flavor_t(THREAD_BASIC_INFO), $0, &count) } }
        guard read == KERN_SUCCESS else { return 0 }
        return Double(info.user_time.seconds + info.system_time.seconds) + Double(info.user_time.microseconds + info.system_time.microseconds) / 1e6
    }

    private static func stop(_ main: pthread_t, busy: Bool) {
        if !busy { done() }      // held up by something else, and not by what was typed
        // On the main thread, so that it is that thread the report is of; from here if it cannot be reached.
        pthread_kill(main, SIGQUIT)
        Thread.sleep(forTimeInterval: 3)
        crashed(SIGQUIT)
    }
}

// What the app has to say while it has no window: that it crashed, or that there is a newer version. Shown even though the
// app is the one in front; what a click on each opens is by its name.
final class Notices: NSObject, UNUserNotificationCenterDelegate {
    private static let shared = Notices()
    static var opened: [String: () -> Void] = ["crash": { NSWorkspace.shared.open(Log.url) }]

    // As the app starts, so that a click on one from before it was last quit is told of too.
    static func listen() { UNUserNotificationCenter.current().delegate = shared }

    static func show(_ name: String, _ title: String, _ body: String) {
        listen()
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            (content.title, content.body) = (title, body)
            center.add(UNNotificationRequest(identifier: name, content: content, trigger: nil))
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let name = response.notification.request.identifier
        DispatchQueue.main.async { Notices.opened[name]?() }
        completionHandler()
    }
}

// What the signal handler reads: made ready beforehand, as it may not allocate.
nonisolated(unsafe) private var crashMark: UnsafeMutablePointer<CChar>?
nonisolated(unsafe) private var reopenArguments: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
nonisolated(unsafe) private var environment: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
nonisolated(unsafe) private var startedAt: time_t = 0
nonisolated(unsafe) private let workingOn: UnsafeMutablePointer<UInt8> = { let p = UnsafeMutablePointer<UInt8>.allocate(capacity: 65); p.initialize(repeating: 0, count: 65); return p }()

// Only what is safe in a signal handler: the mark written with open and write, the app opened again
// with posix_spawn, and the signal then given its usual course, so that macOS still writes its report.
private func crashed(_ signal: Int32) {
    if let path = crashMark {
        let file = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        if file >= 0 {
            var digits: (UInt8, UInt8, UInt8) = (UInt8(48 + signal / 10 % 10), UInt8(48 + signal % 10), 10)
            _ = withUnsafeBytes(of: &digits) { write(file, $0.baseAddress, 3) }
            if workingOn[0] != 0 { write(file, workingOn, 64) }
            close(file)
        }
    }
    // Even just after opening, where it was over something typed: it will not come to the same again.
    if workingOn[0] != 0 || time(nil) - startedAt > 30, let argv = reopenArguments {
        var child: pid_t = 0
        _ = posix_spawn(&child, "/bin/sh", nil, nil, argv, environment)
    }
    // macOS writes no report of SIGQUIT, and where it was frozen is what is wanted of one.
    let last = signal == SIGQUIT ? SIGABRT : signal
    Darwin.signal(last, SIG_DFL)
    raise(last)
}
