import Foundation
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
    }
    var cpu: Double             // of all the cores, in hundredths
    var used: Double, unused: Double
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
        case "top memory", "top mem", "top ram", "memory usage", "ram usage": return .memory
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

    // One count, whole. place is where the program of a number is; without is the number of the top that is asked.
    static func read(_ text: String, without: Int32 = -1, place: (Int32) -> String?) -> Activity? {
        func number(_ pattern: String) -> String? {
            guard let r = text.range(of: pattern, options: .regularExpression) else { return nil }
            return text[r].components(separatedBy: CharacterSet(charactersIn: "0123456789.BKMGT").inverted).first { $0.first?.isNumber == true }
        }
        guard let idle = number("[0-9.]+% idle").flatMap(Double.init), let used = number("PhysMem: [0-9.]+[BKMGT]").flatMap({ bytes($0) }),
              let unused = number("[0-9.]+[BKMGT] unused").flatMap({ bytes($0) }), let head = text.range(of: "PID +COMMAND.*\n", options: .regularExpression) else { return nil }
        var all: [String: Program] = [:]
        for line in text[head.upperBound...].split(separator: "\n") {
            // A name may have spaces in it: the number is the first of the line, and what is used the last two.
            let part = line.split(separator: " ")
            guard part.count >= 4, let pid = Int32(part[0]), pid != without, let cpu = Double(part[part.count - 2]), let memory = bytes(part[part.count - 1]) else { continue }
            let short = part[1..<(part.count - 2)].joined(separator: " ")
            let (id, name, app) = called(place(pid), short)
            all[id, default: Program(id: id, name: name, app: app, cpu: 0, memory: 0, processes: 0)].cpu += cpu
            all[id]!.memory += memory
            all[id]!.processes += 1
        }
        return all.isEmpty ? nil : Activity(cpu: min(100, max(0, 100 - idle)), used: used, unused: unused, programs: Array(all.values))
    }

    // /Applications/Discord.app/Contents/Frameworks/Discord Helper.app/… is Discord's: the outermost app it is in.
    static func called(_ path: String?, _ short: String) -> (id: String, name: String, app: String?) {
        guard let path, !path.isEmpty else { return (short, short, nil) }
        if let r = path.range(of: ".app/") {
            let app = String(path[..<r.upperBound].dropLast())
            return (app, String((app as NSString).lastPathComponent.dropLast(4)), app)
        }
        let name = (path as NSString).lastPathComponent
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
        process.arguments = ["-l", "0", "-s", "1", "-stats", "pid,command,cpu,mem"]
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
        func take(_ data: Data, of pid: Int32) -> Activity? {
            text += String(decoding: data, as: UTF8.self)
            // The one being written, from its first line.
            if let r = text.range(of: "Processes: ", options: .backwards), r.lowerBound > text.startIndex { text = String(text[r.lowerBound...]); counts += 1 }
            // The first has what has been used since the Mac was started, and not in this second.
            guard counts > 0, text.hasSuffix("\n"), let total = text.split(separator: " ", maxSplits: 2).dropFirst().first.flatMap({ Int($0) }),
                  let head = text.range(of: "PID +COMMAND.*\n", options: .regularExpression), text[head.upperBound...].count(where: { $0 == "\n" }) >= total else { return nil }
            let count = Activity.read(text, without: pid) { self.place($0) }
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
