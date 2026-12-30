import Foundation

// A function written with its name, and a value of it asked for: f(x) = 2x + 1, x = 3 and f(x) = 2x + 1, f(3)
// are both 7. The brackets are not a product, as they would be in F(d) = W. Several functions may be given, one
// taken of another's value, g(f(2)), and what is asked may be a sum of them, f(3) − f(1).
struct FunctionValue {
    private struct Function { let name: String, variable: String, body: String }
    struct Found { let asked: String; let answer: Answer; let steps: [Step]; var isPlain = false }   // plain: a number already, with nothing to work out

    let given: String
    let found: [Found]

    static func parse(_ input: String) -> FunctionValue? {
        let parts = LinearSystem.parts(input)
        guard parts.count >= 2, parts.count <= 8 else { return nil }
        var equations: [(String, String)] = []
        var functions: [Function] = [], values: [(name: String, value: Double)] = [], marked: [String: String] = [:], questions: [String] = []
        for part in parts {
            let sides = part.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard sides.count <= 2, !part.contains(where: { "<>≤≥≠".contains($0) }) else { return nil }
            if sides.count == 1 || sides[1] == "?" { questions.append(sides[0]); continue }
            if sides[0].range(of: "^[A-Za-z]\\s*\\(\\s*[A-Za-zθ]\\s*\\)$", options: .regularExpression) != nil {
                let letters = sides[0].filter(\.isLetter).map(String.init)
                guard letters[0] != letters[1], !["e", "i"].contains(letters[1]), !sides[1].isEmpty else { return nil }
                // Said a second time, f(x) = 7, it is an equation.
                if functions.contains(where: { $0.name == letters[0] }) { equations.append((sides[0], sides[1])); continue }
                functions.append(Function(name: letters[0], variable: letters[1], body: sides[1]))
            } else if sides[0].range(of: "^[A-Za-zθ]$", options: .regularExpression) != nil, let v = (try? Parser.constant(sides[1]))?.eval(0), v.isFinite {
                values.append((sides[0], v))
                marked[sides[0]] = sides[1]
            } else { return nil }
        }
        guard !functions.isEmpty else { return nil }
        if !equations.isEmpty { return questions.isEmpty && values.isEmpty && equations.count == 1 ? solved(functions, equations[0]) : nil }
        // x = 3 asks for f(3), where nothing else is asked.
        if questions.isEmpty {
            questions = functions.compactMap { f in marked[f.variable].map { "\(f.name)(\($0))" } }
            guard questions.count == functions.count else { return nil }
        }
        let variables = Set(functions.map(\.variable)), names = Set(functions.map(\.name))
        guard questions.allSatisfy({ q in names.contains { q.range(of: "(?<![A-Za-z])\($0)\\s*\\(", options: .regularExpression) != nil } }) else { return nil }
        let letters = values.filter { !variables.contains($0.name) && !names.contains($0.name) }
        guard letters.count == values.count || questions.count == functions.count else { return nil }

        // Each f( … ) in what is asked, with the function written in for it, from the inside out.
        var steps: [Step] = []
        func written(_ text: String, _ depth: Int = 0) -> String? {
            guard depth < 6 else { return nil }
            var out = "", rest = Substring(text)
            let alone = depth == 0 && text.range(of: "^[A-Za-z]\\s*\\([^()]*\\)$", options: .regularExpression) != nil
            while let c = rest.first {
                let before = out.last
                if let f = functions.first(where: { $0.name == String(c) }), before?.isLetter != true, case let after = rest.dropFirst().drop(while: { $0 == " " }), after.first == "(" {
                    var open = 0, end = after.startIndex
                    for k in after.indices { if after[k] == "(" { open += 1 } else if after[k] == ")" { open -= 1; if open == 0 { end = k; break } } }
                    guard open == 0, end > after.startIndex, let inside = written(String(after[after.index(after: after.startIndex)..<end]), depth + 1),
                          let x = (try? Parser.constant(inside))?.eval(0), x.isFinite,
                          let body = Given.write(letters + [(f.variable, x)], marked.filter { k, _ in letters.contains { $0.name == k } }.merging([f.variable: inside]) { $1 }, into: f.body),
                          let v = (try? Parser.constant(body))?.eval(0) else { return nil }
                    // One value among several is worked out by itself first.
                    let call = "\(f.name)(\(tidy(inside)))"
                    if call.filter({ $0 != " " }) != tidy(text).filter({ $0 != " " }) || depth > 0, v.isFinite, !steps.contains(where: { $0.label == "Evaluating \(call)" }) {
                        steps.append(Step(label: "Evaluating \(call)", math: row(t(call + " = "), expression(body), t(" \(shownWhole(v) ? "=" : "≈") \(decimal(v))"))))
                    }
                    out += v == v.rounded() && abs(v) < 1e12 && !alone ? (v < 0 ? "(\(String(format: "%.0f", v)))" : String(format: "%.0f", v)) : "(\(body))"
                    rest = after[after.index(after: end)...]
                } else { out.append(c); rest = rest.dropFirst() }
            }
            return out
        }
        var found: [Found] = []
        for q in questions {
            steps = []
            guard var text = written(q), (try? Parser.constant(text)) != nil else { return nil }
            if steps.isEmpty || text.hasPrefix("("), text.hasSuffix(")"), wholly(bracketed: text) { text = String(text.dropFirst().dropLast()) }
            let before = steps
            // A number by itself, f(x) = 5, is worked out by adding nothing to it.
            guard let answer = Double(text) == nil ? Solver.answer(text) : Solver.answer(text + "+0"), Solver.isWorked(text) else { return nil }
            let writing = Step(label: before.isEmpty ? "Substituting into the function" : "Substituting the values", math: row(t(tidy(q) + " = "), expression(text)))
            let isPlain = Double(text) != nil
            found.append(Found(asked: tidy(q), answer: answer, steps: before + (isPlain && !before.isEmpty ? [] : [writing]), isPlain: isPlain))
        }
        return FunctionValue(given: functions.map { "\($0.name)(\($0.variable)) = \($0.body)" }.joined(separator: ", ") + letters.map { ", \($0.name) = \(marked[$0.name] ?? decimal($0.value))" }.joined(), found: found)
    }

    // f(x) = 2x + 1, f(x) = 7: where the function has that value; and f(x) = g(x), where two are equal.
    private static func solved(_ functions: [Function], _ equation: (String, String)) -> FunctionValue? {
        func written(_ side: String) -> String {
            functions.reduce(side) { $0.replacingOccurrences(of: "(?<![A-Za-z])\($1.name)\\s*\\(\\s*\($1.variable)\\s*\\)", with: NSRegularExpression.escapedTemplate(for: "(\($1.body))"), options: .regularExpression) }
        }
        let text = [equation.0, equation.1].map { side -> String in let w = written(side); return wholly(bracketed: w) ? String(w.dropFirst().dropLast()) : w }.joined(separator: " = ")
        guard Set(functions.map(\.variable)).count == 1, let reading = Analyzer.read(text), let answer = Solver.answer(for: reading), let math = answer.details?.equation else { return nil }
        guard case .solveEquation(let e, _) = reading.intent, e.unknown == functions[0].variable else { return nil }
        return FunctionValue(given: functions.map { "\($0.name)(\($0.variable)) = \($0.body)" }.joined(separator: ", ") + ", \(equation.0) = \(equation.1)",
                             found: [Found(asked: "", answer: answer, steps: [Step(label: "Substituting the function", math: math)])])
    }

    private static func tidy(_ s: String) -> String { s.replacingOccurrences(of: "(?<=[A-Za-z0-9)])\\s*([-+])\\s*", with: " $1 ", options: .regularExpression).replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "*", with: "·").replacingOccurrences(of: "pi", with: "π") }
    private static func expression(_ text: String) -> Math { (try? Parser.constant(text)).map { typeset($0, "") } ?? t(tidy(text)) }

    // MARK: Showing

    // f(3) = 7, f(0) is undefined.
    private static func said(_ f: Found) -> String {
        let s = f.answer.solution.exact
        if f.asked.isEmpty { return s }
        return s.hasPrefix("=") || s.hasPrefix("≈") ? "\(f.asked) \(s)" : s == "Undefined" ? "\(f.asked) is undefined" : "\(f.asked): \(s)"
    }
    var solution: Solution {
        guard found.count > 1 else { return Solution(exact: Self.said(found[0]), approx: found[0].answer.solution.approx) }
        return Solution(exact: found.map(Self.said).joined(separator: ", "), approx: nil)
    }
    var details: Details {
        var d = Details(name: "", equation: t(given), steps: [], solutions: [], note: nil, f: { _ in .nan }, roots: [])
        d.equation = .row(LinearSystem.parts(given).enumerated().flatMap { k, part -> [Math] in
            let sides = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            let body = sides.count == 2 ? Unfinished.typesetting(sides[1]) : nil
            return (k == 0 ? [] : [t(",   ")]) + (body.map { [t(sides[0] + " = "), $0] } ?? [t(Self.tidy(part))])
        } + (found[0].asked.isEmpty ? [] : [t(",   " + found.map(\.asked).joined(separator: ",   "))]))
        // An equation has its own answers and its own graph.
        if found[0].asked.isEmpty, var inner = found[0].answer.details { inner.equation = d.equation; inner.steps = found[0].steps + inner.steps; return inner }
        for f in found {
            d.steps += f.steps + (f.isPlain ? [] : f.answer.details?.steps ?? [])
            d.solutions.append(t(Self.said(f)))
            if let more = f.answer.solution.approx, found.count == 1 { d.solutions.append(t(more)) }
        }
        if found.count == 1 { d.unitCircle = found[0].answer.details?.unitCircle }
        return d
    }
    var values: [Double] { found.flatMap(\.answer.values) }
    var copyText: String? { let all = found.compactMap(\.answer.copy); return all.count == found.count ? all.joined(separator: ", ") : nil }
}

extension Solver {
    // Whether what was written is worked out as a sum, and not taken for anything else.
    static func isWorked(_ text: String) -> Bool {
        guard let reading = Analyzer.read(Double(text) == nil ? text : text + "+0") else { return false }
        if case .evaluate = reading.intent { return true }
        return false
    }
}
