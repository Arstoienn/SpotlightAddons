import Foundation

private extension Rational { static let nought = Rational(0, 1)!, less = Rational(-1, 1)! }

// 3x² + 14x + 8 + 3y² as 3(x + 7/3)² + 3y² − 25/3: each letter that is squared and stands alone as well gathered into one
// square, in fractions throughout. An expression in x and y is so written without being asked, there being nothing
// else to be done with it; one in a single letter, which would sooner be factorised, when the words ask for it.
struct CompletedSquare {
    private struct Part { let letter: String; let a: Rational, b: Rational; var h: Rational { (a * Rational(2, 1)!).flatMap { b / $0 } ?? .nought } }   // a·x² + b·x, and x + h
    private let header: Math, parts: [Part], constant: Rational, left: Rational
    private let typed: String

    // e: with each letter in it an index.
    init?(_ e: Expr, header: Math, letters: [String]) {
        guard (1...3).contains(letters.count), let terms = CompletedSquare.expanded(e) else { return nil }
        guard terms.allSatisfy({ k, v in k.values.reduce(0, +) <= 2 && k.count <= 1 || v.top == 0 }) else { return nil }   // none of xy, or of x³
        func part(_ letter: String, _ power: Int) -> Rational { terms[[letter: power]] ?? Rational.nought }
        parts = letters.map { Part(letter: $0, a: part($0, 2), b: part($0, 1)) }.filter { $0.a.top != 0 || $0.b.top != 0 }
        constant = terms[[:]] ?? Rational.nought
        guard parts.contains(where: { $0.a.top != 0 && $0.b.top != 0 }) else { return nil }
        // Every square put in takes its own amount out again.
        var left: Rational? = constant
        for p in parts where p.a.top != 0 && p.b.top != 0 { left = left.flatMap { l in (p.h * p.h).flatMap { $0 * p.a }.flatMap { l - $0 } } }
        guard let left, ([left, constant] + parts.flatMap { [$0.a, $0.b, $0.h] }).allSatisfy({ abs($0.top) < 100_000 && $0.bottom < 1_000 }) else { return nil }
        (self.header, self.left, typed) = (header, left, header.plain.replacingOccurrences(of: "−", with: "-"))
        // As it was typed already.
        guard result.plain != header.plain else { return nil }
    }

    // As a sum of powers of the letters, each with its coefficient; nil for what is no such sum.
    private static func expanded(_ e: Expr) -> [[String: Int]: Rational]? {
        typealias Terms = [[String: Int]: Rational]
        func add(_ a: Terms, _ b: Terms, _ sign: Rational) -> Terms? {
            var out = a
            for (k, v) in b { guard let s = (v * sign).flatMap({ (out[k] ?? Rational.nought) + $0 }) else { return nil }; out[k] = s }
            return out
        }
        func times(_ a: Terms, _ b: Terms) -> Terms? {
            var out: Terms = [:]
            for (k, v) in a { for (l, w) in b { guard let p = v * w, let s = (out[k.merging(l, uniquingKeysWith: +)] ?? Rational.nought) + p else { return nil }; out[k.merging(l, uniquingKeysWith: +)] = s } }
            return out.count < 40 ? out : nil
        }
        switch e {
        case .num(let v): return Rational(decimal: v).map { [[:]: $0] }
        case .index(let s): return [[s: 1]: Rational.one]
        case .neg(let a): return expanded(a).flatMap { add([:], $0, Rational.less) }
        case .op(let o, let a, let b):
            guard let x = expanded(a) else { return nil }
            if o == "^" {
                guard case .num(let k) = b, [1, 2].contains(k) else { return nil }
                return k == 1 ? x : times(x, x)
            }
            guard let y = expanded(b) else { return nil }
            switch o {
            case "+": return add(x, y, Rational.one)
            case "-": return add(x, y, Rational.less)
            case "*": return times(x, y)
            case "/": return y.count == 1 && y.keys.first!.isEmpty ? y.values.first!.top == 0 ? nil : (Rational.one / y.values.first!).flatMap { times(x, [[:]: $0]) } : nil
            default: return nil
            }
        default: return nil
        }
    }

    // MARK: Writing it

    private static func math(_ r: Rational) -> Math { r.isWhole ? t(minus(r.top)) : fractionMath(r.top, r.bottom) }
    private static func size(_ r: Rational) -> Rational { r.isNegative ? -r : r }
    // 14x/3, and x for 1x.
    private static func times(_ r: Rational, _ m: Math) -> Math {
        let n = abs(r.top) == 1 ? m : row(t("\(abs(r.top))"), m)
        return r.isWhole ? n : .fraction(n, t("\(r.bottom)"))
    }
    private static func squared(_ m: Math) -> Math { .power(m, t("2")) }
    // The terms with their signs between them; those that are nothing left out.
    private static func sum(_ terms: [(negative: Bool, Math)]) -> Math {
        terms.isEmpty ? t("0") : .row(terms.enumerated().flatMap { i, x in [t(i == 0 ? (x.negative ? "−" : "") : x.negative ? " − " : " + "), x.1] })
    }
    private static func number(_ r: Rational) -> [(negative: Bool, Math)] { r.top == 0 ? [] : [(r.isNegative, math(size(r)))] }
    private static func bracket(_ p: Part) -> Math { squared(.group(sum([(false, t(p.letter))] + number(p.h)))) }

    // Each letter's part, those with a square to complete as it is told, and the number after them.
    private func written(_ last: Rational, _ whole: (Part) -> [(negative: Bool, Math)]) -> Math {
        CompletedSquare.sum(parts.flatMap { p -> [(negative: Bool, Math)] in
            if p.a.top != 0, p.b.top != 0 { return whole(p) }
            return [(p.a.isNegative, p.a), (p.b.isNegative, p.b)].enumerated().filter { $0.element.1.top != 0 }.map { ($0.element.0, CompletedSquare.times($0.element.1, $0.offset == 0 ? CompletedSquare.squared(t(p.letter)) : t(p.letter))) }
        } + CompletedSquare.number(last))
    }
    private static func scaled(_ a: Rational, _ m: Math) -> Math { size(a) == Rational.one ? m : row(size(a).isWhole ? math(size(a)) : .group(math(size(a))), m) }
    var result: Math { written(left) { [($0.a.isNegative, CompletedSquare.scaled($0.a, CompletedSquare.bracket($0)))] } }

    // Its least value or its greatest, where every letter is in a square and they all go one way.
    private var end: (name: String, at: [Rational])? {
        guard parts.allSatisfy({ $0.a.top != 0 }) else { return nil }
        let down = parts.filter(\.a.isNegative).count
        return down == 0 ? ("Minimum", parts.map { -$0.h }) : down == parts.count ? ("Maximum", parts.map { -$0.h }) : nil
    }
    private var endMath: Math? {
        guard let end else { return nil }
        let at = parts.count == 1 ? row(t("\(parts[0].letter) = "), CompletedSquare.math(end.at[0]))
            : row([t("(")] + end.at.enumerated().flatMap { [t($0.offset == 0 ? "" : ", "), CompletedSquare.math($0.element)] } + [t(")")])
        return row(t("\(end.name) value: "), CompletedSquare.math(left), t(" at "), at)
    }
    private func row(_ parts: [Math]) -> Math { .row(parts) }
    private func row(_ parts: Math...) -> Math { .row(parts) }
    private static func row(_ parts: Math...) -> Math { .row(parts) }

    var solution: Solution { Solution(exact: "= " + result.plain, approx: endMath?.plain ?? "Completed square") }
    var copyText: String { result.plain.replacingOccurrences(of: "−", with: "-") }

    var details: Details {
        typealias C = CompletedSquare
        var steps: [Step] = []
        let full = parts.filter { $0.a.top != 0 && $0.b.top != 0 }
        func inner(_ p: Part) -> Math { let over = p.b / p.a ?? Rational.nought; return C.sum([(false, C.squared(t(p.letter))), (over.isNegative, C.times(over, t(p.letter)))]) }
        let gathered = written(constant) { p in
            p.a == Rational.one ? [(false, .group(inner(p)))] : [(p.a.isNegative, C.scaled(p.a, .group(inner(p))))]
        }
        if gathered.plain != header.plain {
            steps.append(Step(label: full.contains { $0.a != Rational.one } ? "Taking out the coefficient of the square" : "Grouping the terms in each letter", math: row(t("= "), gathered)))
        }
        for p in full {
            let taken = (p.h * p.h) ?? Rational.nought
            steps.append(Step(label: "Completing the square in \(p.letter)", math: row(inner(p), t(" = "), C.bracket(p), t(" − "), C.math(taken)),
                              note: "Half the coefficient of \(p.letter) is \(C.math(p.h).plain), and its square is \(C.math(taken).plain)."))
        }
        steps.append(Step(label: "Substituting", math: row(t("= "), written(constant) { p in
            let taken = (p.h * p.h) ?? Rational.nought, whole = row(C.bracket(p), t(" − "), C.math(taken))
            return p.a == Rational.one ? [(false, C.bracket(p)), (true, C.math(taken))] : [(p.a.isNegative, C.scaled(p.a, .group(whole)))]
        })))
        steps.append(Step(label: "Collecting the constants", math: row(t("= "), result)))
        var d = Details(name: parts[0].letter, equation: header, steps: steps, solutions: [row(t("= "), result)] + (endMath.map { [$0] } ?? []), note: nil, f: { _ in .nan }, roots: [])
        d.title = "Completed square"
        // Where it is nought, in the plane: the circle it is the equation of.
        if Set(parts.map(\.letter)) == ["x", "y"], let zero = Solver.answer(typed + " = 0", real: true), let of = zero.details,
           let kind = ["Circle", "Ellipse", "Hyperbola", "Parabola"].first(where: { zero.solution.exact.hasPrefix($0) }) {
            d.note = "Set equal to 0, this is \("AEIOU".contains(kind.first!) ? "an" : "a") " + kind.lowercased() + zero.solution.exact.dropFirst(kind.count) + "."
            d.graph = of.graph
        } else if parts.count == 1, let p = parts.first {
            let (a, b, c) = (p.a.double, p.b.double, constant.double), other = p.letter == "y" ? "x" : "y"
            d.graph = Graph(xName: p.letter, yName: other, curves: [.init(shape: .function { (a * $0 + b) * $0 + c }, label: row(t("\(other) = "), header))], points: [CGPoint(x: -p.h.double, y: left.double)])
        }
        return d
    }
}
