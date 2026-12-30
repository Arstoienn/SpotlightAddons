import Foundation

// Fractions with a letter below the line, in their simplest form: (x² − 16)/(x − 4) is x + 4, where x ≠ 4,
// and 1/(x + 1) + 1/(x − 2) is (2x − 1)/((x + 1)(x − 2)). Whatever is added, multiplied and divided is put
// over one denominator; both are factorised, and what they share is cancelled.
struct AlgebraicFraction {
    let name: String
    let typed: Expr
    let top: [Int], bottom: [Int]              // over one denominator, before anything is cancelled
    let above: Factored, below: Factored       // the two factorised
    let shared: [[Int]]                        // the factors cancelled
    let result: Math
    let excluded: [Rational]

    // k times linear and other factors, each with its power.
    struct Factored {
        var k: Int
        var factors: [(p: [Int], power: Int)]

        func math(_ n: String) -> Math {
            var out: [Math] = factors.map { f in
                let one: Math = f.p == [0, 1] ? t(n) : factors.count == 1 && f.power == 1 && k == 1 ? polyMath(f.p.map(Double.init), n) : .group(polyMath(f.p.map(Double.init), n))
                return f.power == 1 ? one : .power(one, t("\(f.power)"))
            }
            if k != 1 || out.isEmpty { out.insert(t(k == -1 && !out.isEmpty ? "−" : minus(k)), at: 0) }
            return .row(out)
        }
        var expanded: [Int]? {
            var out = [k]
            for f in factors { for _ in 0..<f.power { guard let m = AlgebraicFraction.times(out, f.p) else { return nil }; out = m } }
            return out
        }
    }

    static func times(_ a: [Int], _ b: [Int]) -> [Int]? {
        var out = [Int](repeating: 0, count: a.count + b.count - 1)
        for (i, x) in a.enumerated() { for (j, y) in b.enumerated() {
            let (m, o) = x.multipliedReportingOverflow(by: y), (s, q) = out[i + j].addingReportingOverflow(m)
            if o || q || abs(s) > 1_000_000_000_000 { return nil }
            out[i + j] = s
        } }
        return out
    }

    // Its factors over the fractions: one for each root that is a fraction, and what is left.
    static func factored(_ p: [Int]) -> Factored? {
        guard var c = Optional(p), let lead = c.last, lead != 0 else { return nil }
        var k = c.reduce(0) { gcd($0, abs($1)) }
        if lead < 0 { k = -k }
        c = c.map { $0 / k }
        var out: [(p: [Int], power: Int)] = []
        func add(_ f: [Int]) { if let i = out.firstIndex(where: { $0.p == f }) { out[i].power += 1 } else { out.append((f, 1)) } }
        while c.count > 2 {
            if c[0] == 0 { add([0, 1]); c.removeFirst(); continue }
            guard let r = Strategy.rationalRoot(c) else { break }
            var quotient = [Int](repeating: 0, count: c.count - 1), carry = 0
            for i in stride(from: c.count - 1, to: 0, by: -1) {
                let v = c[i] + carry
                guard v % r.bottom == 0 else { return nil }
                quotient[i - 1] = v / r.bottom; carry = quotient[i - 1] * r.top
            }
            add([-r.top, r.bottom]); c = quotient
        }
        if c.count > 1 { add(c) }
        return Factored(k: k, factors: out.sorted { ($0.p.count, $0.p.last!, abs($0.p[0]), $0.p[0]) < ($1.p.count, $1.p.last!, abs($1.p[0]), $1.p[0]) })
    }

    static func parse(_ input: String) -> AlgebraicFraction? {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard text.contains("/"), text.contains(where: \.isNumber), !text.contains(where: { "=<>≤≥≠≈,?!|&[]{}%\"'".contains($0) }), let tokens = try? Parser.tokenize(text) else { return nil }
        var letters: [String] = []
        for token in tokens { if case .letter(let s) = token, !letters.contains(s) { letters.append(s) } }
        guard letters.count == 1, let name = letters.first, name != "e", name != "i", Roles.constants(among: [name]).isEmpty else { return nil }
        var state = Parser.State(tokens: tokens, unknown: name, constants: [])
        guard let e = try? state.expression(), state.at == tokens.count, Working.small(e, limit: 60), below(e),
              let f = RationalEquation.fractionOf(e), let (top, bottom) = whole(trim(f.top), trim(f.bottom)),
              let a = factored(top), let b = factored(bottom) else { return nil }
        // What the two share.
        var above = a, under = b, shared: [[Int]] = []
        for f in a.factors {
            guard let j = under.factors.firstIndex(where: { $0.p == f.p }), let i = above.factors.firstIndex(where: { $0.p == f.p }) else { continue }
            let k = min(above.factors[i].power, under.factors[j].power)
            above.factors[i].power -= k; under.factors[j].power -= k
            shared.append(f.p)
        }
        above.factors.removeAll { $0.power == 0 }; under.factors.removeAll { $0.power == 0 }
        let g = gcd(abs(above.k), abs(under.k)), sign = under.k < 0 ? -1 : 1
        above.k = above.k / g * sign; under.k = under.k / g * sign
        guard let high = above.expanded, let low = under.expanded else { return nil }
        let result: Math
        if under.factors.isEmpty {
            result = under.k == 1 ? polyMath(high.map(Double.init), name) : .fraction(polyMath(high.map(Double.init), name), t("\(under.k)"))
        } else {
            // One factor or a square above is kept so; a sum of several terms is written out.
            let topMath = above.factors.count > 1 || above.factors.contains { $0.power > 1 } ? above.math(name) : polyMath(high.map(Double.init), name)
            result = .fraction(topMath, low.count == 2 ? polyMath(low.map(Double.init), name) : under.math(name))
        }
        guard result.plain != typeset(e, name).plain else { return nil }
        // Nothing cancelled and nothing put together: x/(x² − 1) is as simple as it was.
        guard !shared.isEmpty || g > 1 || fractions(e) > 1 else { return nil }
        let excluded = b.factors.compactMap { $0.p.count == 2 ? Rational(-$0.p[0], $0.p[1]) : nil }
        return AlgebraicFraction(name: name, typed: e, top: top, bottom: bottom, above: a, below: b, shared: shared, result: result, excluded: excluded)
    }

    private static func below(_ e: Expr) -> Bool {
        switch e {
        case .op("/", let a, let b): return b.hasUnknown || below(a) || below(b)
        case .op(_, let a, let b): return below(a) || below(b)
        case .neg(let a): return below(a)
        default: return false
        }
    }
    private static func fractions(_ e: Expr) -> Int {
        switch e {
        case .op(let o, let a, let b): return (o == "/" ? 1 : 0) + fractions(a) + fractions(b)
        case .neg(let a): return fractions(a)
        default: return 0
        }
    }
    // Both in whole numbers, with nothing taken out.
    static func whole(_ p: Poly, _ q: Poly) -> ([Int], [Int])? {
        guard !p.isEmpty, !q.isEmpty, p.count <= 9, q.count <= 9 else { return nil }
        let a = p.map { Rational(decimal: $0) }, b = q.map { Rational(decimal: $0) }
        guard a.allSatisfy({ $0 != nil }), b.allSatisfy({ $0 != nil }) else { return nil }
        let d = (a + b).reduce(1) { lcm($0, $1!.bottom) }
        guard d < 1_000_000 else { return nil }
        return (a.map { $0!.top * (d / $0!.bottom) }, b.map { $0!.top * (d / $0!.bottom) })
    }

    var solution: Solution {
        let where_ = excluded.isEmpty ? nil : "For \(name) ≠ " + excluded.sorted { $0.double < $1.double }.map(\.description).joined(separator: ", ")
        return Solution(exact: "= " + result.plain, approx: where_)
    }
    var copyText: String { result.plain.replacingOccurrences(of: "−", with: "-") }

    var details: Details {
        var steps: [Step] = [], shown = typeset(typed, name).plain
        func say(_ label: String, _ m: Math, _ note: String? = nil) {
            guard m.plain != shown else { return }
            shown = m.plain
            steps.append(Step(label: label, math: row(t("= "), m), note: note))
        }
        func over(_ a: [Int], _ b: Math) -> Math { .fraction(polyMath(a.map(Double.init), name), b) }
        // Two fractions: each numerator by the other's denominator, before anything is collected.
        if case .op(let o, .op("/", let a, let b), .op("/", let c, let d)) = typed, o == "+" || o == "-", typeset(b, name).plain != typeset(d, name).plain {
            func by(_ e: Expr, _ m: Expr) -> Math { if case .num(1) = e { return typeset(m, name) }; return typeset(.op("*", e, m), name) }
            func inside(_ m: Math, _ e: Expr) -> Math { if o == "-", case .num(1) = e { return .group(m) }; return m }
            say("Writing over a common denominator", .fraction(row(by(a, d), t(o == "+" ? " + " : " − "), inside(by(c, b), c)), typeset(.op("*", b, d), name)), "Each numerator is multiplied by the other denominator.")
            say("Collecting like terms", over(top, below.math(name)))
        } else if AlgebraicFraction.fractions(typed) > 1 { say("Writing over a common denominator", over(top, below.math(name)), "Each numerator is multiplied by what its denominator lacks, and like terms are collected.") }
        say("Factorising the numerator and the denominator", .fraction(above.math(name), below.math(name)))
        say(shared.isEmpty ? "Cancelling the common factor" : "Cancelling " + shared.map { $0 == [0, 1] ? name : "(\(polyMath($0.map(Double.init), name).plain))" }.joined(separator: " and "), result,
            shared.isEmpty ? nil : "It is zero in neither, for \(name) ≠ \(excluded.map(\.description).joined(separator: ", ")).")
        var d = Details(name: name, equation: typeset(typed, name), steps: steps, solutions: [row(t("= "), result)],
                        note: excluded.isEmpty ? nil : "It is not defined at \(name) = \(excluded.map(\.description).joined(separator: ", ")).", f: { [typed] x in typed.eval(x) }, roots: [])
        d.graph = Graph(xName: name, yName: "y", curves: [Graph.Curve(shape: .function({ [typed] x in typed.eval(x) }), label: row(t("y = "), result))], points: [])
        return d
    }
}
