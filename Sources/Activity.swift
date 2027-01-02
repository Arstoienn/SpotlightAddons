import Foundation
import IOKit
import Observation

// What this Mac is busy with, as it happens: top, > top, top memory. It is macOS's own top that says, which may see
// every process and not only this person's, asked for a new count each second for as long as the card is up. What an
// app does through helpers of its own is counted as the app's.
struct Activity: Equatable {
    enum Order { case cpu, memory }
    struct Program: Equatable, Identifiable {
        var id: String          // the app it is of, or the program itself
        var name: String
        var app: String?        // where the app is, for its icon
        var cpu: Double         // in hundredths of one core, as top and Activity Monitor count
        var memory: Double      // bytes
        var processes: Int
        var pid: Int32 = 0           // the app's own, and of what is no app the busiest of them
        var threads = 0
        var time = 0.0               // seconds of a processor it has had since it was started
        var user = ""
        var clients: [String] = []   // the apps it is at work for, as Safari is whose pages WebKit draws
        var isSystem = false
    }
    var cpu: Double             // of all the cores, in hundredths
    var used: Double, unused: Double
    var graphics: Double? = nil // of what is used, the graphics processor's: a Mac has one memory for both
    var other: Double? { graphics.map { max(0, used - $0) } }
    var programs: [Program]

    func busiest(_ order: Order, _ most: Int) -> [Program] {
        Array(programs.sorted { order == .cpu ? ($0.cpu, $0.memory) > ($1.cpu, $1.memory) : ($0.memory, $0.cpu) > ($1.memory, $1.cpu) }.prefix(most))
    }

    // MARK: Asking for it

    static func asked(_ typed: String) -> Order? {
        var text = typed.trimmingCharacters(in: .whitespaces).lowercased()
        if text.hasPrefix(">") {
            // The line itself, still typed in Terminal by Return; where lines for Terminal are not wanted it is nothing.
            guard Options.commands else { return nil }
            text = text.dropFirst().trimmingCharacters(in: .whitespaces)
            return text == "top" ? .cpu : nil
        }
        switch text {
        case "top", "top cpu", "cpu usage": return .cpu
        case "top memory", "top mem", "top ram", "memory usage", "ram usage", "vram", "top vram", "vram usage", "gpu memory": return .memory
        default: return nil
        }
    }
    static func lookup(_ typed: String) -> Lookup? {
        asked(typed).map { Lookup(asked: "top", symbol: "gauge.with.dots.needle.33percent", solution: Solution(exact: $0 == .cpu ? "Processor use" : "Memory use", approx: "Current use, by app"), lines: []) }
    }

    // MARK: Reading what top says

    // 380M+, 1024K, 2G, with a sign for having grown or shrunk.
    static func bytes(_ s: some StringProtocol) -> Double? {
        let s = s.trimmingCharacters(in: CharacterSet(charactersIn: "+-"))
        guard let unit = s.last, let i = "BKMGT".firstIndex(of: unit), let n = Double(s.dropLast()) else { return Double(s) }
        return n * pow(1024, Double("BKMGT".distance(from: "BKMGT".startIndex, to: i)))
    }

    // What the graphics processor has in use, as its driver says; not "Alloc", which is also what is only set aside for it.
    // Of no one app can it be said: what is drawn for it is largely held by the window server, which may not be asked.
    static func graphics(_ statistics: [String: Any]) -> Double? { (statistics["In use system memory"] as? NSNumber)?.doubleValue }
    static func graphicsNow() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return (IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]).flatMap(graphics)
    }

    // 00:15.81, 14:48:23.
    static func seconds(_ s: some StringProtocol) -> Double { s.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) } }
    // 0:15, 14:48:23.
    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds)
        return s < 3600 ? String(format: "%d:%02d", s / 60, s % 60) : String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }

    // What a program is: whom it is at work for, or what its manual calls it, or at the least that it is of macOS.
    nonisolated(unsafe) static var manual: (String) -> String? = { name in
        ["1", "8"].lazy.compactMap { try? String(contentsOfFile: "/usr/share/man/man\($0)/\(name).\($0)", encoding: .utf8) }.first
    }
    static let ofSystem = "Part of macOS"
    nonisolated(unsafe) private static var described: [String: String] = [:]
    static func about(_ p: Program) -> String? {
        if !p.clients.isEmpty { return "For " + p.clients.sorted().prefix(2).joined(separator: ", ") + (p.clients.count > 2 ? " and \(p.clients.count - 2) more" : "") }
        guard p.isSystem else { return nil }
        if let had = described[p.id] { return had }
        let said = p.id.contains("/") ? nil : manual(p.id).flatMap(title)
        described[p.id] = said ?? ofSystem
        return described[p.id]
    }
    // .Nd Daemon and LaunchAgent that performs trust evaluations
    static func title(_ manual: String) -> String? {
        guard let line = manual.split(separator: "\n").first(where: { $0.hasPrefix(".Nd ") }) else { return nil }
        let s = line.dropFirst(4).trimmingCharacters(in: CharacterSet(charactersIn: " \"."))
        return s.isEmpty || s.contains("\\") ? nil : s.prefix(1).uppercased() + s.dropFirst()
    }
    static func facts(_ p: Program, user: Bool = true) -> String {
        ["PID \(p.pid)", p.processes > 1 ? "\(p.processes) processes" : nil, user && p.isSystem && p.processes == 1 && p.user != NSUserName() ? p.user : nil,
         "\(p.threads) thread\(p.threads == 1 ? "" : "s")", "CPU time \(clock(p.time))"].compactMap { $0 }.joined(separator: " · ")
    }

    // One count, whole. place is where the program of a number is, and client the number of what it is at work for; without is the number of the top that is asked.
    static func read(_ text: String, without: Int32 = -1, place: (Int32) -> String?, client: (Int32) -> Int32? = { _ in nil }) -> Activity? {
        func number(_ pattern: String) -> String? {
            guard let r = text.range(of: pattern, options: .regularExpression) else { return nil }
            return text[r].components(separatedBy: CharacterSet(charactersIn: "0123456789.BKMGT").inverted).first { $0.first?.isNumber == true }
        }
        guard let idle = number("[0-9.]+% idle").flatMap(Double.init), let used = number("PhysMem: [0-9.]+[BKMGT]").flatMap({ bytes($0) }),
              let unused = number("[0-9.]+[BKMGT] unused").flatMap({ bytes($0) }), let head = text.range(of: "PID +COMMAND.*\n", options: .regularExpression) else { return nil }
        var seen: [(pid: Int32, path: String?, short: String, cpu: Double, memory: Double, time: Double, threads: Int, user: String)] = []
        for line in text[head.upperBound...].split(separator: "\n") {
            // A name may have spaces in it: the number is the first of the line, and what is said of it the last five: 20.5 380M+ 01:02.50 12/1 root.
            let part = line.split(separator: " ")
            let n = part.count
            guard n >= 7, let pid = Int32(part[0]), pid != without, let cpu = Double(part[n - 5]), let memory = bytes(part[n - 4]) else { continue }
            seen.append((pid, place(pid), part[1..<(n - 5)].joined(separator: " "), cpu, memory, seconds(part[n - 3]), Int(part[n - 2].prefix { $0 != "/" }) ?? 0, String(part[n - 1])))
        }
        let open = Set(seen.compactMap { $0.path.flatMap(opened) })
        var all: [String: Program] = [:], most: [String: Double] = [:]
        let names = Dictionary(seen.map { ($0.pid, called($0.path, $0.short, open)) }) { a, _ in a }
        for one in seen {
            let (id, name, app) = called(one.path, one.short, open)
            all[id, default: Program(id: id, name: name, app: app, cpu: 0, memory: 0, processes: 0)].cpu += one.cpu
            all[id]!.memory += one.memory
            all[id]!.threads += one.threads
            all[id]!.time += one.time
            let rank = one.cpu + (app != nil && one.path.flatMap(opened) == id ? 1e9 : 0)
            if rank > most[id] ?? -1 { most[id] = rank; all[id]!.pid = one.pid; all[id]!.user = one.user }
            all[id]!.isSystem = app == nil && (one.pid == 0 || one.path.map { p in ["/System/", "/usr/", "/bin/", "/sbin/"].contains(where: p.hasPrefix) && !p.hasPrefix("/usr/local/") } ?? false)
            if let of = client(one.pid).flatMap({ names[$0] }), of.id != id, !all[id]!.clients.contains(of.name) { all[id]!.clients.append(of.name) }
            all[id]!.processes += 1
        }
        return all.isEmpty ? nil : Activity(cpu: min(100, max(0, 100 - idle)), used: used, unused: unused, programs: Array(all.values))
    }

    // The apps a program is in, the outermost first.
    private static func around(_ path: String) -> [String] {
        var out: [String] = [], from = path.startIndex
        while let r = path.range(of: ".app/", range: from..<path.endIndex) { out.append(String(path[..<r.upperBound].dropLast())); from = r.upperBound }
        return out
    }
    // The app that is open, where this is its own program and not one it has with it.
    private static func opened(_ path: String) -> String? {
        around(path).last.flatMap { app in [app, app + "/Contents/MacOS"].contains((path as NSString).deletingLastPathComponent) ? app : nil }
    }
    // /Applications/Discord.app/Contents/Frameworks/Discord Helper.app/… is Discord's: the outermost app it is in that is
    // open. What is only kept in an app, as the Swift compiler is in Xcode, goes by its own name while that app is not open.
    static func called(_ path: String?, _ short: String, _ open: Set<String>) -> (id: String, name: String, app: String?) {
        guard let path, !path.isEmpty else { return (short, short, nil) }
        let apps = around(path)
        if let app = apps.first(where: open.contains) { return (app, String((app as NSString).lastPathComponent.dropLast(4)), app) }
        let name = (path as NSString).lastPathComponent
        if let app = apps.last { return (name, name, app) }
        return (name, name.hasPrefix("com.apple.") ? String(name.dropFirst(10)) : name, nil)
    }
}

// The counts as they come. Started as the card comes up and ended with it: nothing is left running.
@Observable final class ActivityFeed {
    static let shared = ActivityFeed()
    private(set) var now: Activity?
    @ObservationIgnored private var top: Process?
    @ObservationIgnored private var ended = Date.distantPast
    var isRunning: Bool { top != nil }

    func start() {
        guard top == nil else { return }
        // What it was a moment ago is better than nothing until the first count; later, it is not.
        if Date().timeIntervalSince(ended) > 5 { now = nil }
        let process = Process(), out = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/top")
        process.arguments = ["-l", "0", "-s", "1", "-stats", "pid,command,cpu,mem,time,th,user"]
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let reader = Reader()
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            guard let count = reader.take(data, of: process.processIdentifier) else { return }
            DispatchQueue.main.async { if let self, self.top === process { self.now = count } }
        }
        guard (try? process.run()) != nil else { return }
        top = process
    }
    func stop() {
        guard let process = top else { return }
        top = nil
        ended = Date()
        (process.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        process.terminate()
    }

    // Puts together what comes in pieces, on the one queue it is read on. A count is whole when the next begins, or
    // when nothing more of it is on its way: so it is known by its last line, which is as many as it says at its top.
    private final class Reader: @unchecked Sendable {
        private var text = "", counts = 0
        private var places: [Int32: String] = [:]
        // As Activity Monitor has it. In no header, so looked for by name, and done without where it is not there.
        private static let responsible = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid").map { unsafeBitCast($0, to: (@convention(c) (Int32) -> Int32).self) }
        func take(_ data: Data, of pid: Int32) -> Activity? {
            text += String(decoding: data, as: UTF8.self)
            // The one being written, from its first line.
            if let r = text.range(of: "Processes: ", options: .backwards), r.lowerBound > text.startIndex { text = String(text[r.lowerBound...]); counts += 1 }
            // The first has what has been used since the Mac was started, and not in this second.
            guard counts > 0, text.hasSuffix("\n"), let total = text.split(separator: " ", maxSplits: 2).dropFirst().first.flatMap({ Int($0) }),
                  let head = text.range(of: "PID +COMMAND.*\n", options: .regularExpression), text[head.upperBound...].count(where: { $0 == "\n" }) >= total else { return nil }
            var count = Activity.read(text, without: pid, place: { self.place($0) }, client: { Reader.responsible?($0) })
            count?.graphics = Activity.graphicsNow()
            text = " "
            return count
        }
        private func place(_ pid: Int32) -> String? {
            if let had = places[pid] { return had }
            var buffer = [CChar](repeating: 0, count: 4096)
            guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
            let path = String(cString: buffer)
            places[pid] = path
            return path
        }
    }
}
