import Foundation

// Choosing and arranging with letters in them. C(n, k) and P(n, k) are worked out as numbers
// elsewhere (Number.choose, Number.arrangements); with a letter in either, each is written as its
// definition makes it, where that leaves no C or P:
//   C(n, 2) = n(n − 1)/2!, and P(n, 3) = n(n − 1)(n − 2), for any n, as a binomial expansion has it;
//   C(n, n − 2) = C(n, 2), what is left out being chosen as surely as what is taken;
//   P(n, n − 2) = n!/2!;
//   C(r, r + 1) = P(r, r + 1) = 0, there being no way of taking more than there are.
// The last three hold for whole numbers n and r, nought or more, as counting has them. An equation
// with the unknown in one is solved in what that writes out, and a root that is no such whole
// number is rejected: C(n, 2) = 10 is n = 5, not −4. With the unknown where only a whole number
// can stand, C(10, r) = 45, each whole number in turn is tried.

// One C(n, k) or P(n, k) with a letter in it, and what it is by its definition.
struct Choice {
    var combination: Bool
    var top: Expr, bottom: Expr
    var form: Form

    enum Form: Equatable {
        case falling(Int)       // k a whole number: n(n − 1)⋯(n − k + 1), over k! for C
        case complement(Int)    // k = n − m: C(n, m) for C, n!/m! for P
        case none               // k = n + d, d ≥ 1: nought
        case factorials         // neither: n!/(k!(n − k)!), n!/(n − k)!; no polynomial
    }

    // Beyond this many factors a product is not written out: n(n − 1)⋯(n − 39) helps no one.
    static let most = 20

    init(combination: Bool, top: Expr, bottom: Expr) {
        self.combination = combination
        self.top = top
        self.bottom = bottom
        form = .factorials
        if case .exact(let k)? = bottom.number {
            if k.isWhole, k.top >= 0, k.top <= Choice.most { form = .falling(k.top) }
        } else if let d = Choice.difference(bottom, top), d.isWhole {
            if d.top >= 1 { form = .none } else if -d.top <= Choice.most { form = .complement(-d.top) }
        }
    }

    // Whether there is a polynomial, or nought, for it.
    var isWritten: Bool { form != .factorials }

    // Whether it holds only for whole numbers, nought or more, and not for any n.
    var needsWhole: Bool { if case .falling = form { return false } else { return true } }

    // b − a, where it is a number whatever the letters are: (r + 1) − r is 1.
    static func difference(_ b: Expr, _ a: Expr) -> Rational? {
        guard let terms = Simplification.collected(Expr.op("-", b, a).namingUnknown) else { return nil }
        if terms.isEmpty { return Rational(0, 1) }
        guard terms.count == 1, terms[0].powers.isEmpty, case .exact(let r) = terms[0].coefficient else { return nil }
        return r
    }

    // e − i, written as it would be: n + 1 − 1 is n, and n − 1 − 1 is n − 2.
    static func shifted(_ e: Expr, _ i: Int) -> Expr {
        guard i != 0 else { return e }
        var base = e, constant = 0.0
        if case .op("+", let a, .num(let c)) = e { (base, constant) = (a, c) }
        if case .op("-", let a, .num(let c)) = e { (base, constant) = (a, -c) }
        let left = constant - Double(i)
        if left == 0 { return base }
        return left > 0 ? .op("+", base, .num(left)) : .op("-", base, .num(-left))
    }

    // n(n − 1)⋯(n − k + 1), k factors; 1 for none.
    static func falling(_ n: Expr, _ k: Int) -> Expr {
        guard k > 0 else { return .num(1) }
        return (1..<k).reduce(n) { .op("*", $0, shifted(n, $1)) }
    }

    // k!, as written in the working, or as the number it is.
    private static func factorial(_ k: Int, _ kept: Bool) -> Expr {
        kept ? .call("fact", .num(Double(k))) : .num((1...max(k, 1)).reduce(1.0) { $0 * Double($1) })
    }

    // What it is, by its definition; the k! below the line kept as a factorial where `factorials` is
    // set, as the formula is applied, and worked out where it is not.
    func written(factorials: Bool) -> Expr {
        switch form {
        case .none: return .num(0)
        case .falling(let k):
            let product = Choice.falling(top, k)
            return combination && k > 1 ? .op("/", product, Choice.factorial(k, factorials)) : product
        case .complement(let m):
            // C(n, n − m) is C(n, m); P(n, n − m) is n!/m!.
            let above = combination ? Choice.falling(top, m) : .call("fact", top)
            return m > 1 ? .op("/", above, Choice.factorial(m, factorials)) : above
        case .factorials:
            let rest = Expr.op("-", top, bottom)
            return combination ? .op("/", .call("fact", top), .op("*", .call("fact", bottom), .call("fact", rest)))
                               : .op("/", .call("fact", top), .call("fact", rest))
        }
    }

    var name: String { combination ? "C" : "P" }
    var typed: Expr { .op(combination ? "⒞" : "⒫", top, bottom) }

    // The working of this one by itself: the formula applied, its factorial worked out, and for C(r, r + 1)
    // why it is nought. `unknown` names the unknown of an equation, which is written as itself.
    func steps(_ unknown: String) -> [Step] {
        let shown = { (e: Expr) in typeset(e, unknown) }
        let general: Math
        switch (form, combination) {
        case (.falling, true), (.none, true): general = .fraction(t("n(n − 1)⋯(n − r + 1)"), t("r!"))
        case (.falling, false), (.none, false): general = t("n(n − 1)⋯(n − r + 1)")
        case (_, true): general = .fraction(t("n!"), row(t("r!"), .group(t("n − r")), t("!")))
        case (_, false): general = .fraction(t("n!"), row(.group(t("n − r")), t("!")))
        }
        var steps: [Step] = []
        if case .complement(let m) = form, combination {
            steps.append(Step(label: "Using C(n, r) = C(n, n − r)", math: row(t("= "), shown(.op("⒞", top, .num(Double(m)))))))
            let product: Math = .fraction(t("n(n − 1)⋯(n − r + 1)"), t("r!"))
            steps.append(Step(label: "Applying the formula", math: row(t("C(n, r) = "), product, t(" = "), shown(written(factorials: true)))))
        } else if form == .none {
            // r(r − 1)⋯0: the factors go down one at a time, and reach nought before they stop.
            let factors = row(shown(top), .group(shown(Choice.shifted(top, 1))), t("⋯0"))
            let applied: Math = combination ? .fraction(factors, row(.group(shown(bottom)), t("!"))) : factors
            let (n, k) = (shown(top).plain, shown(bottom).plain)
            let verb = combination ? "chosen" : "arranged"
            steps.append(Step(label: "Applying the formula", math: row(t("\(name)(n, r) = "), general, t(" = "), applied),
                              note: "Since \(n) is a non-negative integer and \(k) > \(n), the factors run down to 0; that is, \(k) objects cannot be \(verb) from \(n)."))
            return steps
        } else {
            // C(n, r) itself is its formula, written once.
            let applied = shown(written(factorials: true))
            steps.append(Step(label: "Applying the formula",
                              math: applied.plain == general.plain ? row(t("\(name)(n, r) = "), general) : row(t("\(name)(n, r) = "), general, t(" = "), applied)))
        }
        let worked = written(factorials: false)
        if typeset(worked, unknown).plain != typeset(written(factorials: true), unknown).plain {
            steps.append(Step(label: "Evaluating the factorial", math: row(t("= "), shown(worked))))
        }
        return steps
    }
}

extension Expr {
    // Every C and P in it with a letter in either of its numbers, outermost first; none inside a sum,
    // whose k is a letter only there.
    var choices: [Choice] {
        switch self {
        case .op(let o, let a, let b) where o == "⒞" || o == "⒫":
            let inner = a.choices + b.choices
            return a.mentionsLetter || b.mentionsLetter ? [Choice(combination: o == "⒞", top: a, bottom: b)] + inner : inner
        case .op(_, let a, let b): return a.choices + b.choices
        case .neg(let a), .call(_, let a): return a.choices
        case .apply(_, let args): return args.flatMap(\.choices)
        case .num, .unknown, .index, .constant, .sum: return []
        }
    }

    // The same with each C and P whose definition leaves none written as that, from the inside out.
    // `all` writes out those that leave a factorial too.
    func writingOutChoices(factorials: Bool = false, all: Bool = false) -> Expr {
        switch self {
        case .op(let o, let a, let b):
            let (x, y) = (a.writingOutChoices(factorials: factorials, all: all), b.writingOutChoices(factorials: factorials, all: all))
            if o == "⒞" || o == "⒫", x.mentionsLetter || y.mentionsLetter {
                let choice = Choice(combination: o == "⒞", top: x, bottom: y)
                if choice.isWritten || all { return choice.written(factorials: factorials) }
            }
            return .op(o, x, y)
        case .neg(let a): return .neg(a.writingOutChoices(factorials: factorials, all: all))
        case .call(let f, let a): return .call(f, a.writingOutChoices(factorials: factorials, all: all))
        case .apply(let f, let args): return .apply(f, args.map { $0.writingOutChoices(factorials: factorials, all: all) })
        case .num, .unknown, .index, .constant, .sum: return self
        }
    }

    var mentionsLetter: Bool {
        switch self {
        case .unknown, .index: return true
        case .num, .constant: return false
        case .neg(let a), .call(_, let a): return a.mentionsLetter
        case .op(_, let a, let b): return a.mentionsLetter || b.mentionsLetter
        case .apply(_, let args): return args.contains(where: \.mentionsLetter)
        case .sum(_, let from, let to, let body, _): return from.mentionsLetter || to.mentionsLetter || body.mentionsLetter
        }
    }

    // The unknown of an equation as a letter like any other, for collecting terms.
    var namingUnknown: Expr { substituting(.index("\u{1}unknown")) }

    // The unknown replaced by what is given: a whole number to try, or a letter.
    func substituting(_ value: Expr) -> Expr {
        switch self {
        case .unknown: return value
        case .num, .index, .constant: return self
        case .neg(let a): return .neg(a.substituting(value))
        case .op(let o, let a, let b): return .op(o, a.substituting(value), b.substituting(value))
        case .call(let f, let a): return .call(f, a.substituting(value))
        case .apply(let f, let args): return .apply(f, args.map { $0.substituting(value) })
        case .sum(let k, let from, let to, let body, let product):
            return .sum(k, from: from.substituting(value), to: to.substituting(value), body.substituting(value), product: product)
        }
    }
}

// An equation with its unknown in a C or a P: written out and solved, the roots that are not whole
// numbers, nought or more, rejected; or, where the unknown stands where only such a number can,
// each whole number tried in turn.
struct CountingEquation {
    var equation: Equation
    var choices: [Choice]           // those with the unknown in them
    var written: Equation?          // each written out; nil where the whole numbers are tried
    var cleared: Equation?          // and multiplied through by the factorials below the lines
    var scale = 1                   // what it was multiplied through by: 6 for C(n, 3) = C(n, 2)
    var tried: ClosedRange<Int>?    // the whole numbers tried
    var roots: [Double]             // what solves it, before any is rejected
    var kept: [Double]
    var general = false             // no root a whole number, C(n, 2) is taken for any n, as in an expansion
    var solved: Solution?           // the written-out equation's own answer

    init?(_ equation: Equation) {
        let choices = (equation.left.choices + equation.right.choices).filter { $0.top.hasUnknown || $0.bottom.hasUnknown }
        guard !choices.isEmpty else { return nil }
        self.equation = equation
        self.choices = choices
        if !choices.contains(where: { $0.bottom.hasUnknown && !$0.isWritten }) {
            // Nothing is left of the C or P but a polynomial, or a factorial of the unknown,
            // which the rest of the solver knows how to solve.
            let out = Equation(left: equation.left.writingOutChoices(), right: equation.right.writingOutChoices(), unknown: equation.unknown)
            guard out.left.choices.isEmpty, out.right.choices.isEmpty else { return nil }
            // The factorials below the lines cleared, as on paper: C(n, 2) = 10 is n(n − 1) = 20.
            let below = choices.compactMap { choice -> Int? in
                switch choice.form {
                case .falling(let k) where choice.combination && k >= 2: return k
                case .complement(let m) where m >= 2: return m
                default: return nil
                }
            }
            scale = below.reduce(1) { lcm($0, (1...$1).reduce(1, *)) }
            let flat = scale == 1 ? out : Equation(left: Self.scaled(out.left, scale), right: Self.scaled(out.right, scale), unknown: equation.unknown)
            // n = 5, from C(n, 1) = 5, is its own answer to the solver, which gives none for it.
            let solution = Solver.solve(flat), found = Solver.details(of: flat).roots
            guard solution != nil || !found.isEmpty else { return nil }
            written = out
            cleared = flat
            self.solved = solution
            roots = found
            kept = roots.filter { x in choices.allSatisfy { Self.counts($0, at: x) } }
            // C(n, 2) = −1/8 has n = 1/2 in a binomial expansion, where C(n, 2) is n(n − 1)/2 for any n:
            // where no root is a whole number, nought or more, at all.
            let whole = roots.contains { x in choices.allSatisfy { Self.natural($0.top, at: x) && Self.natural($0.bottom, at: x) } }
            if kept.isEmpty, !roots.isEmpty, !whole, choices.allSatisfy({ $0.combination && !$0.needsWhole }) {
                kept = roots
                general = true
            }
        } else {
            // C(10, r) = 45: r from 0 to 10, or to 100 where nothing bounds it.
            let bounds = choices.compactMap { choice -> Int? in
                guard choice.bottom.hasUnknown, case .exact(let n)? = choice.top.number, n.isWhole, n.top >= 0 else { return nil }
                return n.top
            }
            let last = min(bounds.max() ?? 100, 1000)
            tried = 0...last
            roots = (0...last).map(Double.init).filter { Self.holds(equation, at: $0) }
            kept = roots
        }
    }

    // Each term multiplied by m, the factorial below its line cancelled: n(n − 1)/2 by 2 is n(n − 1),
    // and 3·n(n − 1)/2 by 6 is 9n(n − 1).
    static func scaled(_ e: Expr, _ m: Int) -> Expr {
        if !e.mentionsLetter, case .exact(let r)? = e.number, let v = r * Rational(m)! {
            let size: Expr = v.isWhole ? .num(Double(abs(v.top))) : .op("/", .num(Double(abs(v.top))), .num(Double(v.bottom)))
            return v.top < 0 ? .neg(size) : size
        }
        func times(_ k: Double, _ p: Expr) -> Expr { k == 1 ? p : .op("*", .num(k), p) }
        let l = Double(m)
        switch e {
        case .op("+", let a, let b): return .op("+", scaled(a, m), scaled(b, m))
        case .op("-", let a, let b): return .op("-", scaled(a, m), scaled(b, m))
        case .neg(let a): return .neg(scaled(a, m))
        case .op("/", let p, .num(let f)) where (l / f).rounded() == l / f: return times(l / f, p)
        case .op("*", .num(let a), .op("/", let p, .num(let f))) where (a * l / f).rounded() == a * l / f: return times(a * l / f, p)
        case .op("*", .num(let a), let p) where p.mentionsLetter: return times(a * l, p)
        default: return times(l, e)
        }
    }

    // Whether the choice counts something at x: both its numbers whole, nought or more, and no more
    // taken than there are, as n!/(r!(n − r)!) has it. C(n, 3) = C(n, 2) is n = 5, and not n = 0 or 1,
    // where both are nought.
    static func counts(_ choice: Choice, at x: Double) -> Bool {
        natural(choice.top, at: x) && natural(choice.bottom, at: x)
            && choice.top.substituting(.num(x)).eval(0).rounded() >= choice.bottom.substituting(.num(x)).eval(0).rounded()
    }

    static func natural(_ e: Expr, at x: Double) -> Bool {
        let v = e.substituting(.num(x)).eval(0)
        return v.isFinite && abs(v - v.rounded()) <= 1e-9 * max(1, abs(v)) && v.rounded() >= 0
    }

    // Whether both sides are the same at the whole number x: exactly, where they work out exactly.
    static func holds(_ eq: Equation, at x: Double) -> Bool {
        let (l, r) = (eq.left.substituting(.num(x)), eq.right.substituting(.num(x)))
        if case .exact(let a)? = l.number, case .exact(let b)? = r.number { return a == b }
        let (a, b) = (l.eval(0), r.eval(0))
        return a.isFinite && b.isFinite && abs(a - b) <= 1e-9 * max(1, abs(a), abs(b))
    }

    private var rejected: [Double] { roots.filter { x in !kept.contains(x) } }

    // C(n, n) = 1 holds wherever C(n, n) counts anything: for n ∈ ℕ, from the least whole number at
    // which every choice in it does. Nil where it is no identity.
    private var everywhere: String? {
        let n = equation.unknown
        guard tried == nil, solved?.exact.hasPrefix("\(n) ∈ ℝ") == true else { return nil }
        guard let least = (0...100).first(where: { x in choices.allSatisfy { Self.counts($0, at: Double(x)) } }) else { return "No solution" }
        return least > 0 ? "\(n) ∈ ℕ, \(n) ≥ \(least)" : "\(n) ∈ ℕ"
    }

    private func value(_ x: Double) -> String { decimal(x) }

    var solution: Solution {
        let n = equation.unknown
        if let everywhere { return Solution(exact: everywhere, approx: nil) }
        let listed = kept.isEmpty ? "No solution" : "\(n) = " + kept.sorted().map(value).joined(separator: ", ")
        if let tried {
            return Solution(exact: listed, approx: kept.isEmpty ? "No whole number \(n) from \(tried.lowerBound) to \(tried.upperBound) satisfies the equation." : "for \(n) ∈ ℕ")
        }
        if rejected.isEmpty { return solved ?? Solution(exact: listed, approx: nil) }
        let struck = rejected.sorted().map { "\(n) = \(value($0))" }.joined(separator: " and ")
        return Solution(exact: listed, approx: struck + (rejected.count == 1 ? " is" : " are") + " rejected.")
    }

    func details(_ header: Math, f: @escaping (Double) -> Double) -> Details {
        let n = equation.unknown
        if let tried {
            // Each whole number in turn: those that satisfy it, shown worked out.
            let shown = choices.first { $0.bottom.hasUnknown }.map { typeset($0.typed, n).plain } ?? "the equation"
            var steps = [Step(label: "Trying each whole number from \(tried.lowerBound) to \(tried.upperBound)", math: nil,
                              note: "\(shown) is defined only for \(n) ∈ ℕ, so each value of \(n) from \(tried.lowerBound) to \(tried.upperBound) is tried in turn.")]
            if !kept.isEmpty {
                let lines = kept.map { x in row(typeset(equation.left.substituting(.num(x)), n), t(" = "), typeset(equation.right.substituting(.num(x)), n)) }
                steps.append(Step(label: kept.count == 1 ? "Identifying the value that satisfies it" : "Identifying the values that satisfy it",
                                  math: .row(lines.enumerated().flatMap { i, line in (i == 0 ? [] : [t(";  ")]) + [line] })))
            }
            return Details(name: n, equation: header, steps: steps, solutions: kept.isEmpty ? [t("No solution")] : kept.map { t("\(n) = \(value($0))") },
                           note: nil, f: f, roots: kept)
        }
        guard let written, let cleared else { return Details(name: n, equation: header, steps: [], solutions: [], note: nil, f: f, roots: []) }
        var d = Solver.details(of: cleared)
        d.equation = header
        // The formula, applied: each C and P written out, its factorial kept, then worked out.
        let applied = Equation(left: equation.left.writingOutChoices(factorials: true), right: equation.right.writingOutChoices(factorials: true), unknown: n)
        var first = [Step(label: "Applying the formula", math: row(typeset(applied.left, n), t(" = "), typeset(applied.right, n)))]
        let worked = row(typeset(written.left, n), t(" = "), typeset(written.right, n))
        if worked.plain != first[0].math?.plain { first.append(Step(label: "Evaluating the factorial", math: worked)) }
        if scale > 1 { first.append(Step(label: "Multiplying both sides by \(scale)", math: row(typeset(cleared.left, n), t(" = "), typeset(cleared.right, n)))) }
        d.steps.insert(contentsOf: first, at: 0)
        if let everywhere {
            let choice = choices[0]
            d.steps.append(Step(label: "Restricting to \(n) ∈ ℕ", math: nil,
                                note: "The equation holds for every \(n); \(typeset(choice.typed, n).plain) counts only where its numbers are non-negative integers, the first no smaller than the second."))
            d.solutions = [t(everywhere)]
        }
        if general {
            let choice = choices[0]
            d.steps.append(Step(label: "Taking \(typeset(choice.typed, n).plain) for any \(n)", math: nil,
                                note: "No root makes \(typeset(choice.typed, n).plain) a number of choices; it is hence taken as the binomial coefficient for any \(n), as in a binomial expansion."))
        }
        for x in rejected {
            // The first choice that counts nothing there, and why: a number in it that is not a whole
            // number, nought or more, or more taken than there are.
            let failing = choices.first { !Self.counts($0, at: x) }
            let reason = failing.map { c -> String in
                let written = typeset(c.typed, n).plain
                if let part = [c.top, c.bottom].first(where: { !Self.natural($0, at: x) }) {
                    return "In \(written), \(typeset(part, n).plain) must be a non-negative integer."
                }
                return "In \(written), \(typeset(c.top, n).plain) ≥ \(typeset(c.bottom, n).plain) is required."
            } ?? ""
            d.steps.append(Step(label: "Rejecting \(n) = \(value(x))", math: nil, note: reason))
        }
        if !rejected.isEmpty {
            if d.solutions.count == roots.count {
                d.solutions = zip(d.solutions, roots).filter { kept.contains($0.1) }.map(\.0)
            } else {
                d.solutions = kept.sorted().map { t("\(n) = \(value($0))") }
            }
            if d.solutions.isEmpty { d.solutions = [t("No solution")] }
            d.roots = kept
        }
        return d
    }
}
