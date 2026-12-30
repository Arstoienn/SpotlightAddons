import Foundation

// The working of any expression whose value can be had exactly (Surd.swift), whatever is in it: roots,
// sines, i, π, logarithms, brackets and fractions one inside another. There is no method here for one
// kind of question or another. Each round takes the parts of the expression that are ready, those made
// only of values already in their simplest form, works them out, and writes the whole expression again,
// until it is one value:
//
//   1. functions and roots of what is ready are written as what they are, cos(5π/6) as −√3/2;
//   2. products of sums are multiplied out, like terms are collected;
//   3. a denominator with a root or an i in it is rid of it, above and below being multiplied by the
//      same thing: its conjugate, or the root.
//
// Each round is checked against the value of the whole before it is shown (steps), so that no line of a
// working is ever not equal to the line above it. One that fails is no working at all.
enum ExactWorking {
    // What was done in a round.
    enum Done: Hashable {
        case value(String)              // cos(π/3) = 1/2
        case root(String)               // √12 = 2√3
        case euler, power, moivre(String)
        case expanding(i: Bool), collecting, multiplying, dividing, cancelling
        case conjugate(String), rationalising(String)
    }

    // MARK: What is ready

    // A value as it is written in its simplest form, and so nothing more to do to it.
    private static func isDone(_ e: Expr) -> Bool {
        switch e {
        case .num(let v): return v >= 0
        case .index("i"): return true
        default: break
        }
        guard let v = Surd(e) else { return false }
        return typeset(v.expression, "").plain == typeset(e, "").plain
    }

    private static func terms(_ e: Expr) -> [(negative: Bool, Expr)] {
        switch e {
        case .op("+", let a, let b): return terms(a) + terms(b)
        case .op("-", let a, let b): return terms(a) + terms(b).map { (!$0.negative, $0.1) }
        case .neg(let a): return terms(a).map { (!$0.negative, $0.1) }
        default: return [(false, e)]
        }
    }
    private static func sum(_ parts: [(negative: Bool, Expr)]) -> Expr {
        // A term whose own sign is minus takes it into the sum: a − (−b) is a + b.
        let parts = parts.map { p -> (negative: Bool, Expr) in
            if case .neg(let inner) = p.1 { return (!p.negative, inner) }
            if case .num(let v) = p.1, v < 0 { return (!p.negative, .num(-v)) }
            return p
        }
        guard var out = parts.first.map({ $0.negative ? Expr.neg($0.1) : $0.1 }) else { return .num(0) }
        for p in parts.dropFirst() { out = .op(p.negative ? "-" : "+", out, p.1) }
        return out
    }
    private static func factors(_ e: Expr) -> [Expr] {
        if case .op("*", let a, let b) = e { return factors(a) + factors(b) }
        return [e]
    }
    private static func product(_ f: [Expr]) -> Expr { f.dropFirst().reduce(f.first ?? .num(1)) { .op("*", $0, $1) } }

    // What is only a matter of writing, done with the round it comes from and no step of its own: √3/2 times
    // i as √3 i/2, a − (−b) as a + b, and nothing left over 1.
    private static func tidy(_ e: Expr) -> Expr {
        switch e {
        case .op("+", _, _), .op("-", _, _), .neg:
            let kept = terms(e).map { ($0.negative, tidy($0.1)) }.filter { if case .num(0) = $0.1 { false } else { true } }
            return sum(kept)
        case .op("*", _, _):
            let f = factors(e).map(tidy)
            let values = f.compactMap { isDone($0) ? Surd($0) : nil }
            if values.count == f.count, isTrivial(values), let v = Surd(e) { return v.expression }
            let kept = f.filter { if case .num(1) = $0 { false } else { true } }
            return kept.isEmpty ? .num(1) : product(kept)
        case .op("/", let a, let b):
            let (x, y) = (tidy(a), tidy(b))
            return isDone(y) && Surd(y) == Surd(1) ? x : .op("/", x, y)
        case .op("^", let a, let k): return .op("^", tidy(a), tidy(k))
        case .call(let f, let a): return .call(f, tidy(a))
        default: return e
        }
    }
    // A product with no multiplying to do in it: all but one of its factors are i, 1 or −1.
    private static func isTrivial(_ values: [Surd]) -> Bool {
        values.filter { v in v != Surd.i && v.rational.map { abs($0.top) != 1 || $0.bottom != 1 } ?? true }.count < 2 && values.allSatisfy(\.isSingle)
    }

    // MARK: A round

    // names: only functions, roots and powers of e are written out; the arithmetic waits until there are none.
    private static func round(_ e: Expr, names: Bool, _ done: inout [Done]) -> Expr {
        if isDone(e) { return e }
        switch e {
        case .op("+", _, _), .op("-", _, _), .neg:
            let parts = terms(e)
            if parts.allSatisfy({ isDone($0.1) }) {
                guard !names, let v = Surd(e) else { return e }
                if parts.count > 1 { done.append(.collecting) }
                return v.expression
            }
            return sum(parts.map { ($0.negative, round($0.1, names: names, &done)) })
        case .op("*", _, _):
            let parts = factors(e)
            guard parts.allSatisfy(isDone) else { return product(parts.map { round($0, names: names, &done) }) }
            guard !names, let v = Surd(e) else { return e }
            let values = parts.compactMap { Surd($0) }
            guard values.count == parts.count else { return e }
            // Two sums or more: the first two multiplied out, each term by each.
            if let a = values.firstIndex(where: { !$0.isSingle }), let b = values.dropFirst(a + 1).firstIndex(where: { !$0.isSingle }) {
                let (x, y) = (values[a], values[b])
                let i = !x.isReal && !y.isReal
                done.append(.expanding(i: i))
                var others = values
                others.remove(at: b); others.remove(at: a)
                // Each product written as it comes, before any are put together: √2 + √6 i + √6 i − 3√2.
                if x.terms.count * y.terms.count <= 6 {
                    var out: [(negative: Bool, Expr)] = []
                    for (_, u) in terms(spread(x)) .map({ ($0.negative, $0) }) { for w in terms(spread(y)) {
                        guard let p = Surd(u.1), let q = Surd(w.1), let r = p * q else { return v.expression }
                        out.append((u.negative != w.negative, r.expression))
                    } }
                    let opened = sum(out)
                    return others.isEmpty ? opened : product(others.map(\.expression) + [opened])
                }
                guard let xy = x * y else { return v.expression }
                return product(others.map(\.expression) + [xy.expression])
            }
            // 3 times √2, and a root times i, are only written together; a step says so where numbers are multiplied.
            if !isTrivial(values) { done.append(values.allSatisfy(\.isSingle) ? .multiplying : .expanding(i: values.filter { !$0.isReal }.count > 1)) }
            return v.expression
        case .op("/", let a, let b):
            guard isDone(a), isDone(b) else { return .op("/", round(a, names: names, &done), round(b, names: names, &done)) }
            guard !names, let v = Surd(e), let x = Surd(a), let y = Surd(b) else { return e }
            // Nothing to rid the denominator of, or it divides exactly: √12 ÷ √3.
            guard let c = y.conjugate, v.rational == nil || !y.isSingle, !(y.isSingle && x.isSingle && (y.terms.first!.key.i == false) && v.terms.first!.key.root == x.terms.first!.key.root / max(1, y.terms.first!.key.root) && x.terms.first!.key.root % y.terms.first!.key.root == 0) else {
                done.append(y.rational != nil ? .dividing : .cancelling)
                return v.expression
            }
            let by = c.expression
            done.append(y.isSingle ? .rationalising(typeset(by, "").plain) : .conjugate(typeset(by, "").plain))
            return .op("/", x == Surd(1) ? by : .op("*", a, by), .op("*", b, by))
        case .op("^", .num(M_E), let k):
            guard isDone(k) else { return .op("^", .num(M_E), round(k, names: names, &done)) }
            // e^(iθ) as cos θ + i sin θ.
            if names, let x = Surd(k), !x.isReal, x.real.isZero, let part = x.imaginary.partOfPi, let v = Surd(e) {
                done.append(.euler)
                if part.isWhole { return v.expression }
                let angle = x.imaginary.expression
                return .op("+", .call("cos", angle), .op("*", .index("i"), .call("sin", angle)))
            }
            guard names, let v = Surd(e) else { return e }
            done.append(.value(typeset(e, "").plain + " = " + typeset(v.expression, "").plain))
            return v.expression
        case .op("^", let a, let k):
            guard isDone(a), isDone(k) || Surd(k)?.rational != nil else { return .op("^", round(a, names: names, &done), round(k, names: names, &done)) }
            guard let v = Surd(e), let x = Surd(a), let n = Surd(k)?.rational else { return e }
            if !n.isWhole {
                guard names else { return e }
                done.append(.root(typeset(e, "").plain + " = " + typeset(v.expression, "").plain))
                return v.expression
            }
            guard !names else { return e }
            if !x.isSingle, n.top == 2 { return round(.op("*", a, a), names: names, &done) }
            // (1 + i)⁸ = (√2)⁸(cos 2π + i sin 2π).
            if !x.isReal, !x.isSingle, n.top > 2, let r = x.modulus, let angle = x.argument, let turned = angle * Surd(n) {
                done.append(.moivre(typeset(a, "").plain + " = " + (r == Surd(1) ? "" : typeset(r.expression, "").plain + "(") + "cos(\(typeset(angle.expression, "").plain)) + i sin(\(typeset(angle.expression, "").plain))" + (r == Surd(1) ? "" : ")")))
                let turn = turned.expression
                let circle = Expr.op("+", .call("cos", turn), .op("*", .index("i"), .call("sin", turn)))
                return r == Surd(1) ? circle : .op("*", .op("^", r.expression, k), circle)
            }
            done.append(.power)
            return v.expression
        case .call(let f, let a):
            let degrees = { () -> Bool in if case .call("deg", let d) = a { return isDone(d) }; return false }()
            guard isDone(a) || degrees else { return .call(f, round(a, names: names, &done)) }
            guard names, let v = Surd(e) else { return e }
            let line = typeset(e, "").plain + " = " + typeset(v.expression, "").plain
            done.append(f == "sqrt" ? .root(line) : f == "deg" || f == "rad" ? .multiplying : .value(line))
            return v.expression
        case .apply, .sum, .op("⒧", _, _):
            guard names, let v = Surd(e) else { return e }
            done.append(.value(typeset(e, "").plain + " = " + typeset(v.expression, "").plain))
            return v.expression
        default:
            guard !names, let v = Surd(e) else { return e }
            return v.expression
        }
    }

    // A sum as its separate terms, and not over one denominator: √2/2 + √6 i/2 and not (√2 + √6 i)/2.
    private static func spread(_ v: Surd) -> Expr {
        if terms(v.expression).count == v.terms.count { return v.expression }
        let each = v.terms.map { Surd([$0.key: $0.value]) }.sorted { a, b in
            let (j, k) = (a.terms.first!.key, b.terms.first!.key)
            return j.i != k.i ? !j.i : j.root < k.root
        }
        return sum(each.map { x in
            let negative = x.terms.first!.value.top < 0
            return (negative, (negative ? -x : x).expression)
        })
    }

    // MARK: The steps

    private static func label(_ done: [Done]) -> (String, String?) {
        var values: [String] = [], kinds: [Done] = []
        for d in done {
            switch d {
            case .value(let s), .root(let s): if !values.contains(s) { values.append(s) }
            default: break
            }
            if !kinds.contains(d) { kinds.append(d) }
        }
        func has(_ test: (Done) -> Bool) -> Bool { kinds.contains(where: test) }
        let list = values.isEmpty ? nil : values.prefix(6).joined(separator: ",  ") + "."
        if has({ $0 == .euler }) { return ("Applying Euler's formula", "e^(iθ) = cos θ + i sin θ." + (list.map { " " + $0 } ?? "")) }
        for d in kinds { if case .moivre(let polar) = d { return ("Applying De Moivre's theorem", "\(polar); the modulus is raised to the power, and the argument multiplied by it.") } }
        if has({ if case .value = $0 { true } else { false } }) { return ("Writing in the exact values", list) }
        if has({ if case .root = $0 { true } else { false } }) { return ("Simplifying the roots", list) }
        for d in kinds {
            if case .conjugate(let c) = d { return ("Multiplying the numerator and the denominator by the conjugate", "The conjugate of the denominator is \(c); the product of the two has no root, or no i, in it.") }
            if case .rationalising(let c) = d { return ("Multiplying the numerator and the denominator by \(c)", nil) }
        }
        if let d = kinds.first(where: { if case .expanding = $0 { true } else { false } }), case .expanding(let i) = d {
            return ("Expanding the brackets", i ? "i² = −1." : nil)
        }
        if kinds == [.collecting] { return ("Collecting like terms", nil) }
        if kinds == [.dividing] { return ("Dividing", nil) }
        if kinds == [.cancelling] { return ("Cancelling the common factor", nil) }
        if kinds == [.multiplying] { return ("Multiplying", nil) }
        if kinds == [.power] { return ("Working out the power", nil) }
        return ("Simplifying each part", nil)
    }

    // The working from the expression to its value, each line equal to the one before; nil where there is
    // no exact value, or where a line does not agree with it.
    static func steps(_ e: Expr, lead: String = "= ") -> (steps: [Step], value: Surd)? {
        guard Working.small(e, limit: 160), let v = Surd(e) else { return nil }
        let whole = v.value
        guard agrees(e, whole) else { return nil }
        var out: [Step] = [], now = tidy(e), shown = typeset(e, "").plain
        if typeset(now, "").plain.filter({ !"()·".contains($0) }) == shown.filter({ !"()·".contains($0) }) { shown = typeset(now, "").plain }
        for _ in 0..<40 {
            var done: [Done] = []
            var next = round(now, names: true, &done)
            if done.isEmpty { next = round(now, names: false, &done) }
            next = tidy(next)
            let line = typeset(next, "")
            if done.isEmpty, line.plain == typeset(now, "").plain { break }
            guard agrees(next, whole) else { return nil }
            now = next
            // A round that only tidied, or that left the line as it reads, is no step.
            guard line.plain != shown else { continue }
            shown = line.plain
            let (label, note) = label(done.isEmpty ? [.multiplying] : done)
            out.append(Step(label: label, math: row(t(lead), line), note: note))
        }
        guard isDone(now), Surd(now) == v else { return nil }
        return (out, v)
    }

    private static func agrees(_ e: Expr, _ v: Complex) -> Bool {
        guard let z = ComplexValue.evaluate(e) ?? { let x = e.eval(0); return x.isFinite ? Complex(x) : nil }() else { return false }
        return (z - v).modulus <= 1e-9 * max(1, v.modulus)
    }

    // The answer for a value that comes from an expression, exactly where it can be: √3/2 with ≈ 0.866025.
    static func answer(_ e: Expr, _ v: Double) -> Solution? {
        guard Options.exact, let s = Surd(e), s.isReal, s.isPresentable, s.rational == nil, abs(s.value.re - v) <= 1e-8 * max(1, abs(v)) else { return Evaluation(name: nil, expr: .num(v)).solution }
        let shown = "= " + typeset(s.expression, "").plain
        return Options.decimalFirst ? Solution(exact: "≈ \(decimal(v))", approx: shown) : Solution(exact: shown, approx: "≈ \(decimal(v))")
    }

    // The largest power there is in a root, taken out of it: ∛24 = ∛(8·3) = 2∛3, and ∜4 = √2.
    static func takenOut(_ e: Expr) -> (whole: Math, steps: [Step])? {
        guard Options.exact, case .apply("root", let args) = e, args.count == 2, case .num(let v) = args[0], case .num(let d) = args[1],
              v == v.rounded(), d == d.rounded(), d >= 3, d <= 12, abs(v) >= 2, abs(v) < 1e9, v > 0 || Int(d) % 2 == 1 else { return nil }
        let k = Int(d), n = Int(abs(v)), f = NumberFacts.factors(n)
        var out = 1, left = 1
        for p in f { for _ in 0..<(p.power / k) { out *= p.prime }; for _ in 0..<(p.power % k) { left *= p.prime } }
        guard left > 1 else { return nil }
        // ∜4: what is left is itself a power, and the root is of a lower order.
        let g = NumberFacts.factors(left).reduce(k) { gcd($0, $1.power) }
        var under = left
        if g > 1 { under = NumberFacts.factors(left).reduce(1) { a, p in (0..<(p.power / g)).reduce(a) { x, _ in x * p.prime } } }
        guard out > 1 || g > 1 else { return nil }
        func root(_ n: Int, _ k: Int) -> Expr { k == 2 ? .call("sqrt", .num(Double(n))) : .apply("root", [.num(Double(n)), .num(Double(k))]) }
        let r = root(under, k / g), sign = v < 0 ? "−" : "", whole = row(t(sign + (out > 1 ? "\(out)" : "")), typeset(r, ""))
        var steps: [Step] = []
        if out > 1 {
            let power = (0..<k).reduce(1) { x, _ in x * out }
            steps.append(Step(label: "Taking out the largest perfect \(k == 3 ? "cube" : k == 4 ? "fourth power" : "power")", math: row(t("= " + sign), typeset(root(power, k), ""), t(" · "), typeset(root(left, k), "")), note: "\(n) = \(power) · \(left), and \(power) = \(out)\(superscript(k))."))
        }
        if g > 1 { steps.append(Step(label: "Lowering the order of the root", math: row(t("= " + sign + (out > 1 ? "\(out) · " : "")), typeset(r, "")), note: "\(left) = \(under)\(superscript(g)).")) }
        if out > 1 { steps.append(Step(label: "Simplifying", math: row(t("= "), whole))) }
        return (whole, steps)
    }

    // Whether the exact value is worth giving for it: something in it is a root, a sine, π or i, and no
    // number in it is a decimal, for what is measured is answered as it is measured.
    static func applies(_ e: Expr) -> Bool {
        var named = false
        func plain(_ e: Expr) -> Bool {
            switch e {
            case .num(let v):
                if v == .pi || v == M_E { named = true; return true }
                return v == v.rounded()
            case .index(let k): named = true; return k == "i"
            case .neg(let a): return plain(a)
            case .op("^", let a, let k):
                if case .op("/", _, _) = k { named = true }
                return plain(a) && plain(k)
            case .op("⒧", let a, let b): named = true; return plain(a) && plain(b)
            case .op(let o, let a, let b): return "+-*/".contains(o) && plain(a) && plain(b)
            case .call(let f, let a): if f != "fact" { named = true }; return plain(a)
            case .apply("root", let args): named = true; return args.allSatisfy(plain)
            case .apply("stdev", let args), .apply("stdevp", let args): named = true; return args.allSatisfy(plain)
            default: return false
            }
        }
        return plain(e) && named && Working.small(e, limit: 160)
    }
}
