import Foundation

// What is shown for each line of a file, as JSON, for fuzz.py to check: ./fuzz inputs.txt outputs.jsonl
UserDefaults.standard.register(defaults: ["decimalFirst": false])
let arguments = CommandLine.arguments
let inputs = ((try? String(contentsOfFile: arguments[1], encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
FileManager.default.createFile(atPath: arguments[2], contents: nil)
let out = FileHandle(forWritingAtPath: arguments[2])!
for q in inputs {
    let start = Date()
    var line: [String: Any] = ["q": q]
    if let a = Solver.answer(q) {
        line["exact"] = a.solution.exact
        line["approx"] = a.solution.approx ?? ""
        line["kind"] = Analyzer.read(q)?.intent.name ?? ""
        line["values"] = a.values.filter(\.isFinite)
        line["copy"] = a.copy ?? ""
        if let d = Solver.details(q) {
            line["equation"] = d.equation.plain
            line["steps"] = d.steps.map { ["label": $0.label, "math": $0.math?.plain ?? "", "note": $0.note ?? ""] }
            line["solutions"] = d.solutions.map(\.plain)
            line["note"] = d.note ?? ""
        }
    }
    line["ms"] = Date().timeIntervalSince(start) * 1000
    // Written at each line, so that one that crashes is the one after the last.
    out.write(try! JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) + Data("\n".utf8))
}
