import Foundation

// An expression with nothing asked of it and a letter no value has been given for: 2x, 2x + 3, 3xy, x².
// It is read back as it was understood, 2 · x, with what is wanted before it comes to a number; the
// working tries a few values, and draws it where it has the one letter.
//
// Not everything with a letter and a figure is algebra: 5g, 4k, 3d and f/2 are names of things, and are
// left alone, as is a letter or two without a figure, x + y. The letters that stand for an unknown
// wherever they are met, x and n among them, are enough by themselves; any other has to be in a sum
// or a power that is plainly one.
struct Unfinished {
    let header: Math
    let spelled: Math
    let letters: [String]
    private let expr: Expr?         // in its one letter, where it has only one
    private let square: CompletedSquare?   // what there is to be done with it after all

    private static let usual: Set<String> = ["x", "y", "z", "n", "t", "θ"]

    // complete the square x² + 6x + 5: in so many words, for one letter as well.
    static func asked(_ input: String) -> Unfinished? {
        guard let words = input.range(of: "^\\s*complet(e|ing|ed) (the )?square( form)?( of| for| in)?\\s*:?\\s*", options: [.regularExpression, .caseInsensitive]) else { return nil }
        return parse(String(input[words.upperBound...]), asked: true).flatMap { $0.square == nil ? nil : $0 }
    }

    static func parse(_ input: String, asked: Bool = false) -> Unfinished? {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard text.count <= 60, !text.hasPrefix("802.11"), text != "7z", text.contains(where: \.isNumber),
              !text.contains(where: { "=<>≤≥≠≈,?!|&[]{}%\"'".contains($0) }) else { return nil }
        // A run of letters is a word unless it is a short product of them: clip, tan and ans are words.
        for run in text.split(whereSeparator: { !$0.isLetter }) where run.count > 2 && !run.allSatisfy({ usual.contains(String($0)) }) && Greek.names[String(run)] == nil { return nil }
        guard let tokens = try? Parser.tokenize(text) else { return nil }
        var letters: [String] = []
        for token in tokens { if case .letter(let s) = token, !letters.contains(s) { letters.append(s) } }
        guard (1...4).contains(letters.count), !letters.contains("e"), !letters.contains("i"), Roles.constants(among: Set(letters)).isEmpty else { return nil }
        if !Set(letters).isSubset(of: usual) {
            // Capitals side by side are units, N m² C⁻².
            guard letters.allSatisfy({ $0 == $0.lowercased() }) else { return nil }
            // 3a + b and a² are algebra; 2a, a + 1 and f/2 may be anything.
            guard text.contains(where: { "+-−*×·/^²³(".contains($0) }), letters.count > 1 || text.contains(where: { "*×·^²³(".contains($0) }) else { return nil }
        }
        var state = Parser.State(tokens: tokens, unknown: "", constants: [], bound: letters)
        guard let read = try? state.expression(), state.at == tokens.count else { return nil }
        var one: Expr?
        if letters.count == 1 {
            var state = Parser.State(tokens: tokens, unknown: letters[0], constants: [])
            one = (try? state.expression()).flatMap { state.at == tokens.count ? $0 : nil }
        }
        return Unfinished(header: typeset(read, ""), spelled: spelled(read, alone: true), letters: letters, expr: one, square: asked || letters.count > 1 ? CompletedSquare(read, header: typeset(read, ""), letters: letters) : nil)
    }

    // An expression as it is written on paper, its letters standing for themselves.
    static func typesetting(_ text: String) -> Math? {
        guard let tokens = try? Parser.tokenize(text) else { return nil }
        let letters = tokens.compactMap { if case .letter(let s) = $0 { s } else { nil } }
        var state = Parser.State(tokens: tokens, unknown: "", constants: [], bound: letters)
        guard let read = try? state.expression(), state.at == tokens.count else { return nil }
        return typeset(read, "")
    }

    // Every product written with its sign: 2 · x + 3, 2 · (x + 1), and x · x for x² by itself.
    private static func spelled(_ e: Expr, alone: Bool = false) -> Math {
        func isSum(_ e: Expr) -> Bool { if case .op(let o, _, _) = e { o == "+" || o == "-" } else { false } }
        func isNegative(_ e: Expr) -> Bool { switch e { case .neg: true; case .num(let v): v < 0; default: false } }
        func factor(_ e: Expr) -> Math { isSum(e) || isNegative(e) ? .group(spelled(e)) : spelled(e) }
        switch e {
        case .op("*", let a, let b): return row(isSum(a) ? .group(spelled(a)) : spelled(a), t(" · "), factor(b))
        case .op("+", let a, let b): return row(spelled(a), t(" + "), factor(b))
        case .op("-", let a, let b): return row(spelled(a), t(" − "), factor(b))
        case .op("/", let a, let b): return .fraction(spelled(a), spelled(b))
        case .op("^", let a, .num(let k)) where alone && (k == 2 || k == 3):
            if case .index = a { return .row([spelled(a)] + (1..<Int(k)).flatMap { _ in [t(" · "), spelled(a)] }) }
            return typeset(e, "")
        case .neg(let a): return row(t("−"), factor(a))
        default: return typeset(e, "")
        }
    }

    // "A value is required for x." "Values are required for x and y."
    private var wanted: String {
        letters.count == 1 ? "A value is required for \(letters[0])."
            : "Values are required for \(letters.dropLast().joined(separator: ", ")) and \(letters.last!)."
    }
    private var isSpelledOut: Bool { spelled.plain != header.plain }

    // 2 · x; and where there is no product to write out, x + 3, that it wants something.
    var solution: Solution { square?.solution ?? Solution(exact: isSpelledOut ? spelled.plain : "Insufficient information", approx: wanted) }
    var copyText: String { square?.copyText ?? header.plain.replacingOccurrences(of: "−", with: "-") }

    var details: Details {
        if let square { return square.details }
        var steps: [Step] = []
        if isSpelledOut {
            steps.append(Step(label: "Writing out each product", math: row(header, t(" = "), spelled),
                              note: "A number or a letter written straight before another multiplies it."))
        }
        steps.append(Step(label: letters.count == 1 ? "Identifying the unknown" : "Identifying the unknowns", math: t(letters.joined(separator: ", ")),
                          note: letters.count == 1 ? "It may stand for any number, and nothing given determines it." : "Each may stand for any number, and nothing given determines them."))
        let name = letters[0]
        if let expr {
            let tried = [1.0, 2, 3, 10].filter { expr.eval($0).isFinite }
            if !tried.isEmpty {
                steps.append(Step(label: "Trying some values", math: t(tried.map { x in
                    let v = expr.eval(x)
                    return "\(name) = \(decimal(x)) gives \(shownWhole(v) ? "" : "about ")\(decimal(v))"
                }.joined(separator: ",  "))))
            }
        }
        let given = letters.enumerated().map { "\($1) = \($0 + 2)" }.joined(separator: ", ")
        let plain = header.plain.replacingOccurrences(of: "−", with: "-")
        var d = Details(name: name, equation: header, steps: steps, solutions: [t(isSpelledOut ? "= " + spelled.plain : "Insufficient information")],
                        note: "\(wanted) To work it out, a value is written after it: \(plain), \(given). To solve for \(name), what it equals is written: \(plain) = 6.",
                        f: { _ in .nan }, roots: [])
        d.title = "Expression"
        if let expr {
            let other = name == "y" ? "x" : "y"
            d.graph = Graph(xName: name, yName: other, curves: [Graph.Curve(shape: .function({ expr.eval($0) }), label: row(t("\(other) = "), header))], points: [])
        }
        return d
    }
}
