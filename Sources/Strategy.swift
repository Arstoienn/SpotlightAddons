import Foundation

// Equations solved by what they are made of, and not by which kind of question they are. Each strategy
// turns an equation into a simpler one, which is then solved in the same way, until x stands alone:
//
//   peeling        x is in one place: what is done to it is undone, from the outside in
//   substituting   x is only ever inside the same thing, eˣ or ln x: that is u, and the equation one in u
//   combining      logarithms to one base are made one logarithm
//   squaring       a square root is put by itself, and both sides squared
//   factorising    a polynomial past a quadratic is divided by a factor for each root the factor theorem finds
//
// The roots are kept exactly (Surd.swift) or as they are written, ln 20/ln 3 − 3, and each is put back
// into the equation it came from: one that does not satisfy it is rejected, and said to be.
enum Strategy {
    struct Solved {
        var steps: [Step]
        var roots: [Expr]          // each without the unknown, as it is to be written
        var note: String? = nil    // why there are none, or that some were rejected
        var turn = false           // angles, from 0 to 2π
    }

    // For what the solver has no exact way with of its own. Sines are solved over a turn elsewhere.
    // The working of a quadratic with its unknown in one place only, where it has real roots.
    static func once(_ eq: Equation) -> [Step]? {
        guard Options.exact, count(eq.left) + count(eq.right) == 1, let l = poly(eq.left), let r = poly(eq.right), trim(sub(l, r)).count == 3,
              let one = peel(eq.left, eq.right, eq.unknown), !one.roots.isEmpty, !one.steps.isEmpty, one.roots.allSatisfy({ satisfies(eq.left, eq.right, $0.eval(0)) }) else { return nil }
        return one.steps
    }

    static func solve(_ eq: Equation) -> Solved? {
        guard Options.exact, eq.constants.isEmpty, Working.small(eq.left, limit: 80), Working.small(eq.right, limit: 80),
              suits(eq.left), suits(eq.right) else { return nil }
        // One sine of x alone is solved, over a turn, by the part of the solver that is for it.
        if count(eq.left) + count(eq.right) == 1 {
            func alone(_ e: Expr) -> Bool {
                switch e {
                case .call(let f, _): return ["sin", "cos", "tan"].contains(f)
                case .neg(let a): return alone(a)
                case .op(let o, let a, let b): return "+-*/".contains(o) && (a.hasUnknown ? alone(a) : alone(b))
                default: return false
                }
            }
            if alone(eq.left.hasUnknown ? eq.left : eq.right) { return nil }
        }
        guard var found = attempt(eq.left, eq.right, eq.unknown, depth: 0) else { return nil }
        found.turn = sines(eq.left) || sines(eq.right)
        // e⁸⁰⁰ is beyond any number that can be held, and cannot be put back.
        guard found.roots.allSatisfy({ r in let v = r.eval(0); return v.isFinite && (v != 0 || Surd(r)?.isZero == true) }) else { return nil }
        // Put back into the equation as it was typed.
        let kept = found.roots.filter { satisfies(eq.left, eq.right, $0.eval(0)) }
        if kept.count < found.roots.count {
            let gone = found.roots.filter { !satisfies(eq.left, eq.right, $0.eval(0)) }
            let names = gone.map { "\(eq.unknown) = \(typeset($0, "").plain)" }.joined(separator: " and ")
            found.steps.append(Step(label: "Rejecting what does not satisfy the equation", math: t(names),
                                    note: "Put back into the equation, \(gone.count == 1 ? "it does" : "they do") not satisfy it."))
            found.roots = kept
            if kept.isEmpty { found.note = "No value satisfies the equation as it was given." }
        }
        found.roots = distinct(found.roots)
        return found
    }

    // MARK: Looking at expressions

    private static func suits(_ e: Expr) -> Bool {
        switch e {
        case .num(let v): return v.isFinite
        case .unknown: return true
        case .neg(let a): return suits(a)
        case .op(let o, let a, let b): return "+-*/^⒧".contains(o) && suits(a) && suits(b)
        case .call(let f, let a): return (["sqrt", "ln", "log", "exp", "abs"].contains(f) || !a.hasUnknown || (["sin", "cos", "tan"].contains(f) && Algebra.linear(a) != nil)) && suits(a)
        case .apply("root", let args): return args.count == 2 && !args[1].hasUnknown && args.allSatisfy(suits)
        default: return false
        }
    }
    private static func sines(_ e: Expr) -> Bool {
        switch e {
        case .call(let f, let a): return (["sin", "cos", "tan"].contains(f) && a.hasUnknown) || sines(a)
        case .neg(let a): return sines(a)
        case .op(_, let a, let b): return sines(a) || sines(b)
        case .apply(_, let args): return args.contains(where: sines)
        default: return false
        }
    }
    private static func count(_ e: Expr) -> Int {
        switch e {
        case .unknown: return 1
        case .neg(let a), .call(_, let a): return count(a)
        case .op(_, let a, let b): return count(a) + count(b)
        case .apply(_, let args): return args.reduce(0) { $0 + count($1) }
        default: return 0
        }
    }
    private static func satisfies(_ l: Expr, _ r: Expr, _ x: Double) -> Bool {
        let a = l.eval(x), b = r.eval(x)
        return a.isFinite && b.isFinite && abs(a - b) <= 1e-7 * max(1, abs(a), abs(b))
    }
    private static func distinct(_ roots: [Expr]) -> [Expr] {
        var out: [Expr] = []
        for r in roots.sorted(by: { $0.eval(0) < $1.eval(0) }) where !out.contains(where: { abs($0.eval(0) - r.eval(0)) < 1e-9 * max(1, abs(r.eval(0))) }) { out.append(r) }
        return out
    }

    // A value in its simplest form: exactly where it can be, worked out where a decimal is in it, and as it is otherwise.
    static func simplest(_ e: Expr) -> Expr {
        if let s = Surd(e), s.isReal, s.isPresentable, s.terms.keys.allSatisfy({ k in k.symbols.allSatisfy { !($0.key.hasPrefix("ln ") && $0.value < 0) } }),
           s.terms.count < 3 || !s.terms.keys.contains(where: { !$0.symbols.isEmpty }) { return s.expression }
        var hasDecimal = false
        func look(_ e: Expr) {
            switch e {
            case .num(let v): if v != v.rounded(), v != .pi, v != M_E { hasDecimal = true }
            case .neg(let a), .call(_, let a): look(a)
            case .op(_, let a, let b): look(a); look(b)
            case .apply(_, let args): args.forEach(look)
            default: break
            }
        }
        look(e)
        if hasDecimal { return .num(e.eval(0)) }
        // ln 20/ln 3 − 3 with its numbers worked and its shape kept.
        switch e {
        case .op(let o, let a, let b):
            let (x, y) = (simplest(a), simplest(b))
            if o == "/", case .num(1) = y { return x }
            if o == "/", case .op("/", let p, let q) = x { return .op("/", p, simplest(.op("*", q, y))) }
            if o == "+", case .num(let v) = y, v < 0 { return .op("-", x, .num(-v)) }
            if o == "-", case .num(let v) = y, v < 0 { return .op("+", x, .num(-v)) }
            if o == "+" || o == "-", case .num(0) = y { return x }
            return .op(o, x, y)
        case .neg(let a): return .neg(simplest(a))
        default: return e
        }
    }
    private static func line(_ l: Expr, _ r: Expr, _ n: String) -> Math { row(typeset(l, n), t(" = "), typeset(r, n)) }
    private static func shown(_ e: Expr, _ n: String = "") -> String { typeset(e, n).plain }

    // MARK: Choosing

    private static func attempt(_ left: Expr, _ right: Expr, _ n: String, depth: Int) -> Solved? {
        guard depth < 6 else { return nil }
        if count(left) + count(right) == 1 { return peel(left, right, n) }
        if let l = poly(left), let r = poly(right) { return polynomial(trim(sub(l, r)), left, right, n) }
        if let (l, r, said) = halved(left, right, n) {
            return attempt(l, r, n, depth: depth + 1).map { Solved(steps: [Step(label: "Applying the double-angle identity", math: line(l, r, n), note: said)] + $0.steps, roots: $0.roots, note: $0.note) }
        }
        if let (l, r, said) = oneSine(left, right, n) {
            return attempt(l, r, n, depth: depth + 1).map { Solved(steps: [Step(label: "Applying the Pythagorean identity", math: line(l, r, n), note: said)] + $0.steps, roots: $0.roots, note: $0.note) }
        }
        if let (l, r, said) = oneBase(left, right, n) {
            return attempt(l, r, n, depth: depth + 1).map { Solved(steps: [Step(label: "Writing the logarithms to one base", math: line(l, r, n), note: said)] + $0.steps, roots: $0.roots, note: $0.note) }
        }
        if let found = moduli(left, right, n, depth) ?? product(left, right, n, depth) ?? exponent(left, right, n, depth) ?? waves(left, right, n) { return found }
        // sin x = cos x: the tangent.
        if case .call("sin", let a) = left, case .call("cos", let b) = right, shown(a, n) == shown(b, n), let one = turn("tan", a, .num(1), n) {
            return Solved(steps: [Step(label: "Dividing both sides by cos(\(shown(a, n)))", math: line(.call("tan", a), .num(1), n), note: "Where the cosine is 0 the sine is not, so nothing is lost.")] + one.steps, roots: one.roots)
        }
        return bases(left, right, n) ?? combine(left, right, n, depth) ?? substitute(left, right, n, depth) ?? square(left, right, n, depth)
    }

    // MARK: Peeling

    static func peel(_ left: Expr, _ right: Expr, _ n: String) -> Solved? {
        var steps: [Step] = [], side = left, values = [right]
        if !left.hasUnknown { (side, values) = (right, [left]) }
        values = values.map(simplest)
        if !left.hasUnknown { steps.append(Step(label: "Interchanging the sides", math: line(side, values[0], n))) }
        func say(_ label: String, _ note: String? = nil) {
            let parts = values.enumerated().flatMap { i, v in (i > 0 ? [t("  or  ")] : []) + [line(side, v, n)] }
            steps.append(Step(label: label, math: .row(parts), note: note))
        }
        func none(_ why: String) -> Solved { Solved(steps: steps, roots: [], note: why) }
        func each(_ f: (Expr) -> Expr) { values = values.map { simplest(f($0)) } }
        func size(_ e: Expr) -> (text: String, negative: Bool, Expr) {
            let v = simplest(e), negative = v.eval(0) < 0, m = negative ? simplest(.neg(v)) : v
            return (shown(m), negative, m)
        }
        for _ in 0..<30 {
            switch side {
            case .unknown: return Solved(steps: steps, roots: values)
            case .neg(let a):
                each { .neg($0) }; side = a; say("Multiplying both sides by −1")
            case .op("+", let a, let b):
                let (inner, k) = a.hasUnknown ? (a, b) : (b, a), s = size(k)
                each { .op("-", $0, k) }; side = inner
                say(s.negative ? "Adding \(s.text) to both sides" : "Subtracting \(s.text) from both sides")
            case .op("-", let a, let b) where a.hasUnknown:
                let s = size(b)
                each { .op("+", $0, b) }; side = a
                say(s.negative ? "Subtracting \(s.text) from both sides" : "Adding \(s.text) to both sides")
            case .op("-", let a, let b):
                each { .op("-", a, $0) }; side = b; say("Rearranging")
            case .op("*", let a, let b):
                let (inner, k) = a.hasUnknown ? (a, b) : (b, a), s = size(k)
                guard k.eval(0) != 0 else { return nil }
                each { .op("/", $0, k) }; side = inner; say("Dividing both sides by \(s.negative ? "−" : "")\(s.text)")
            case .op("/", let a, let b) where a.hasUnknown:
                let s = size(b)
                each { .op("*", $0, b) }; side = a; say("Multiplying both sides by \(s.negative ? "−" : "")\(s.text)")
            case .op("/", let a, let b):
                guard values.allSatisfy({ $0.eval(0) != 0 }) else { return none("A fraction is zero only where its numerator is.") }
                each { .op("/", a, $0) }; side = b; say("Taking the reciprocal of both sides", "The two sides are equal, and so are what each divides \(shown(a)) into.")
            case .op("^", let base, let k) where base.hasUnknown:
                guard let power = Surd(k)?.rational, power.top != 0 else { return nil }
                if power.top < 0 {
                    guard values.allSatisfy({ $0.eval(0) != 0 }) else { return none("A power of a number is never zero.") }
                    each { .op("/", .num(1), $0) }; side = .op("^", base, simplest(.neg(k))); say("Taking the reciprocal of both sides"); continue
                }
                if power.bottom > 1 {
                    // x^(2/3) = 4: a root is never negative, and its top may leave two.
                    guard power.bottom % 2 == 1 || values.allSatisfy({ $0.eval(0) >= 0 }) else { return none("An even root is never negative.") }
                    each { .op("^", $0, .num(Double(power.bottom))) }; side = power.top == 1 ? base : .op("^", base, .num(Double(power.top)))
                    say("Raising both sides to the power \(power.bottom)"); continue
                }
                if !root(power.top, of: base) { return none("An even power of a real number is never negative.") }
            case .op("^", let base, let k):
                if let why = logarithm(base, k) { return none(why) }
            case .call("exp", let k):
                if let why = logarithm(.num(M_E), k) { return none(why) }
            case .call("sqrt", let a):
                guard values.allSatisfy({ $0.eval(0) >= 0 }) else { return none("A square root is never negative.") }
                each { .op("^", $0, .num(2)) }; side = a; say("Squaring both sides")
            case .apply("root", let args):
                guard let k = Surd(args[1])?.rational, k.isWhole, k.top >= 2 else { return nil }
                guard k.top % 2 == 1 || values.allSatisfy({ $0.eval(0) >= 0 }) else { return none("An even root is never negative.") }
                each { .op("^", $0, args[1]) }; side = args[0]; say(k.top == 3 ? "Cubing both sides" : "Raising both sides to the power \(k.top)")
            case .call("ln", let a):
                each { .op("^", .num(M_E), $0) }; side = a; say("Rewriting in exponential form")
            case .call("log", let a):
                each { .op("^", .num(10), $0) }; side = a; say("Rewriting in exponential form")
            case .op("⒧", let a, let b) where a.hasUnknown:
                each { .op("^", b, $0) }; side = a; say("Rewriting in exponential form")
            case .op("⒧", let a, let b):
                // log of a to the base x is c: xᶜ = a.
                guard values.count == 1, let c = Surd(values[0])?.rational, c.top != 0 else { return nil }
                side = .op("^", b, values[0]); values = [simplest(a)]; say("Rewriting in exponential form")
                if c.top == 1, c.isWhole { side = b }
            case .call(let f, let a) where ["sin", "cos", "tan"].contains(f):
                // Each value in its turn, and the angles of them all together.
                var all: [Expr] = [], why: String?
                for v in values {
                    guard let one = turn(f, a, v, n) else { return nil }
                    if values.count > 1, !one.steps.isEmpty { steps.append(Step(label: "Taking \(shown(side, n)) = \(shown(v))", math: one.steps[0].math, note: one.steps[0].note)); steps += one.steps.dropFirst() } else { steps += one.steps }
                    all += one.roots; why = one.note
                }
                return Solved(steps: steps, roots: distinct(all), note: all.isEmpty ? why : nil)
            case .call("abs", let a):
                guard values.allSatisfy({ $0.eval(0) >= 0 }) else { return none("A modulus is never negative.") }
                values = values.flatMap { v in v.eval(0) == 0 ? [v] : [v, simplest(.neg(v))] }; side = a
                say("Removing the modulus", "What is inside it may be either positive or negative.")
            default: return nil
            }
        }
        return nil

        // xᵏ = c, k a whole number: false where it has no real root.
        func root(_ k: Int, of base: Expr) -> Bool {
            side = base
            if k == 1 { return true }
            let even = k % 2 == 0, name = k == 2 ? "square root" : k == 3 ? "cube root" : ([4: "fourth", 5: "fifth", 6: "sixth"][k] ?? "\(k)th") + " root"
            guard !even || values.contains(where: { $0.eval(0) >= 0 }) else { return false }
            values = values.filter { !even || $0.eval(0) >= 0 }.flatMap { v -> [Expr] in
                let negative = v.eval(0) < 0, m = negative ? simplest(.neg(v)) : v
                // ∜4 is √2: halved for as long as what is under it is a square.
                var under = m, k = k
                while k % 2 == 0, k > 2, let half = Surd(under)?.rational?.root(2) { under = Surd(half).expression; k /= 2 }
                let whole = Surd(under)?.rational.flatMap { $0.root(k) }.map { Surd($0).expression }
                let r = whole ?? (k == 2 ? simplest(.call("sqrt", under)) : Expr.apply("root", [under, .num(Double(k))]))
                if v.eval(0) == 0 { return [.num(0)] }
                return even ? [r, simplest(.neg(r))] : [negative ? simplest(.neg(r)) : r]
            }
            say("Taking the \(name) of both sides", even ? "An even power has two real roots, equal and opposite." : nil)
            return true
        }

        // bᵏ = c, x being in k: why not, where it has no solution.
        func logarithm(_ base: Expr, _ k: Expr) -> String? {
            let b = base.eval(0)
            guard b > 0, b != 1 else { return "Its base must be positive, and not 1." }
            guard values.allSatisfy({ $0.eval(0) > 0 }) else { return "A power of a positive number is always positive." }
            let natural = b == M_E
            // Both sides powers of one number, 4ˣ = 8 as 2²ˣ = 2³: the exponents are equal.
            if values.count == 1, let (root, p, q) = commonBase(b, values[0].eval(0)), Double(root) != b || Surd(values[0]) == nil {
                let whole = Expr.num(Double(root)), up: Expr = p == 1 ? k : p == -1 ? .neg(k) : .op("*", p < 0 ? .neg(.num(Double(-p))) : .num(Double(p)), k)
                let c: Expr = q < 0 ? .neg(.num(Double(-q))) : .num(Double(q))
                if p != 1 {
                    let inner: Expr = .op("^", whole, p < 0 ? .neg(.num(Double(-p))) : .num(Double(p)))
                    steps.append(Step(label: "Expressing both sides as powers of \(root)", math: line(.op("^", inner, k), .op("^", whole, c), n)))
                }
                steps.append(Step(label: p == 1 ? "Expressing both sides as powers of \(root)" : "Multiplying the exponents", math: line(.op("^", whole, up), .op("^", whole, c), n)))
                values = [c]; side = up
                say("Equating the exponents")
                return nil
            }
            if values.count == 1, let c = Surd(values[0]), let l = c.logarithm, let lb = Surd(base)?.logarithm, let q = l / lb, let e = q.rational {
                let expr = Surd(e).expression
                steps.append(Step(label: "Expressing both sides as powers of \(shown(base))", math: line(.op("^", base, k), .op("^", base, expr), n)))
                values = [expr]; side = k
                say("Equating the exponents")
                return nil
            }
            side = k
            if !natural, values.count == 1 {
                let l = Expr.call("ln", base), r = Expr.call("ln", values[0])
                steps.append(Step(label: "Taking the logarithm of both sides", math: line(.call("ln", .op("^", base, k)), r, n)))
                steps.append(Step(label: "Applying the power rule for logarithms", math: line(.op("*", k, l), r, n)))
            }
            values = values.map { v in natural ? simplest(.call("ln", v)) : .op("/", .call("ln", v), .call("ln", base)) }
            say(natural ? "Taking the natural logarithm of both sides" : values.count == 1 ? "Dividing by ln(\(shown(base)))" : "Taking the logarithm of both sides")
            return nil
        }
    }

    // MARK: Sines

    // sin(ax + b) = v from 0 to 2π: every angle in the range that ax + b goes through, and then x from each.
    private static func turn(_ f: String, _ inside: Expr, _ v: Expr, _ n: String) -> Solved? {
        guard let (a, _) = Algebra.linear(inside), a != 0, let exact = Surd(v)?.expression ?? Optional(v) else { return nil }
        let size = v.eval(0)
        if f != "tan", abs(size) > 1 + 1e-12 { return Solved(steps: [], roots: [], note: "A \(f == "sin" ? "sine" : "cosine") is never beyond −1 and 1.") }
        let inverse = "a" + f
        let first = simplest(Surd(.call(inverse, exact))?.expression ?? .call(inverse, exact)), two = Expr.op("*", .num(2), .num(.pi))
        // The two in a turn: θ and π − θ for a sine, θ and −θ for a cosine; one in each half for a tangent.
        var bases = [first]
        if f == "sin" { bases.append(simplest(.op("-", .num(.pi), first))) } else if f == "cos" { bases.append(simplest(.neg(first))) }
        let period: Expr = f == "tan" ? .num(.pi) : two
        let ends = [inside.eval(0), inside.eval(2 * .pi)].sorted()
        var angles: [Expr] = []
        for b in bases {
            for k in -40...40 {
                let angle = simplest(k == 0 ? b : .op("+", b, .op("*", .num(Double(k)), period))), t = angle.eval(0)
                if t > ends[0] - 1e-9, t < ends[1] + 1e-9, !angles.contains(where: { abs($0.eval(0) - t) < 1e-9 }) { angles.append(angle) }
            }
        }
        angles.sort { $0.eval(0) < $1.eval(0) }
        guard angles.count <= 40 else { return nil }
        var steps: [Step] = []
        func say(_ label: String, _ s: Expr, _ all: [Expr], _ note: String?) {
            steps.append(Step(label: label, math: row(typeset(s, n), t(" = " + all.prefix(8).map { shown($0) }.joined(separator: ", ") + (all.count > 8 ? ", …" : ""))), note: note))
        }
        if angles.isEmpty { return Solved(steps: [], roots: [], note: "There is no such angle for 0 ≤ \(n) ≤ 2π.") }
        say("Finding the angles", inside, angles, "For 0 ≤ \(n) ≤ 2π" + (count(inside) == 1 && a != 1 ? ", through which \(shown(inside, n)) goes from \(shown(simplest(inside.substitutingUnknown(.num(0))))) to \(shown(simplest(inside.substitutingUnknown(two))))." : "."))
        var roots: [Expr] = []
        for angle in angles { guard let r = peel(inside, angle, n)?.roots.first else { return nil }; roots.append(r) }
        if case .unknown = inside {} else { say("Solving for \(n)", .unknown, roots, nil) }
        return Solved(steps: steps, roots: roots)
    }

    // cos 2x with a sine or a cosine of x: in x alone; and sin 2x with either, all on one side and the common factor out.
    private static func halved(_ left: Expr, _ right: Expr, _ n: String) -> (Expr, Expr, String)? {
        var single = Set<String>(), double = Set<String>(), other = false
        func look(_ e: Expr) {
            switch e {
            case .call(let f, .unknown) where f == "sin" || f == "cos": single.insert(f)
            case .call(let f, let a) where a.hasUnknown:
                if f == "sin" || f == "cos", let (k, c) = Algebra.linear(a), k == 2, c == 0 { double.insert(f) } else { other = true }
            case .unknown: other = true
            case .neg(let a): look(a)
            case .op(_, let a, let b): look(a); look(b)
            default: break
            }
        }
        look(left); look(right)
        guard !other, single.count == 1, double.count == 1, let one = single.first, let two = double.first else { return nil }
        let s = Expr.call("sin", .unknown), c = Expr.call("cos", .unknown)
        if two == "sin" {
            // sin 2x = k cos x, or k sin x, and nothing else.
            func times(_ e: Expr, _ f: String) -> Double? {
                switch e {
                case .call(let g, _) where g == f: return 1
                case .neg(let a): return times(a, f).map { -$0 }
                case .op("*", .num(let k), let a): return times(a, f).map { $0 * k }
                default: return nil
                }
            }
            let (a, b) = (left, right)
            guard let k = times(a, "sin").flatMap({ x in times(b, one).map { $0 / x } }) ?? times(b, "sin").flatMap({ x in times(a, one).map { $0 / x } }), k == k.rounded(),
                  !(one == "sin" && (count(a) != 1 || count(b) != 1)) else { return nil }
            func isDouble(_ e: Expr) -> Bool { switch e { case .call(_, .unknown): false; case .call: true; case .neg(let a), .op(_, _, let a): isDouble(a); default: false } }
            guard isDouble(a) != isDouble(b) else { return nil }
            let kept = one == "cos" ? c : s, rest = Expr.op(k < 0 ? "+" : "-", .op("*", .num(2), one == "cos" ? s : c), .num(abs(k)))
            return (.op("*", kept, rest), .num(0), "sin 2\(n) = 2 sin \(n) cos \(n); everything is taken to one side, and \(one) \(n) out of it.")
        }
        func swap(_ e: Expr) -> Expr {
            switch e {
            case .call("cos", let a) where a.hasUnknown: if case .unknown = a { return e }
                return one == "sin" ? .op("-", .num(1), .op("*", .num(2), .op("^", s, .num(2)))) : .op("-", .op("*", .num(2), .op("^", c, .num(2))), .num(1))
            case .neg(let a): return .neg(swap(a))
            case .op(let o, let a, let b): return .op(o, swap(a), swap(b))
            default: return e
            }
        }
        return (swap(left), swap(right), one == "sin" ? "cos 2\(n) = 1 − 2 sin²\(n)." : "cos 2\(n) = 2 cos²\(n) − 1.")
    }

    // sin²x with cos x in the same equation: 1 − cos²x, so that there is only the one.
    private static func oneSine(_ left: Expr, _ right: Expr, _ n: String) -> (Expr, Expr, String)? {
        var squares = Set<String>(), firsts = Set<String>(), angles = Set<String>()
        func look(_ e: Expr) {
            switch e {
            case .op("^", .call(let f, let a), .num(2)) where f == "sin" || f == "cos": squares.insert(f); angles.insert(shown(a, n))
            case .call(let f, let a) where a.hasUnknown: firsts.insert(f); angles.insert(shown(a, n))
            case .neg(let a): look(a)
            case .op(_, let a, let b): look(a); look(b)
            default: break
            }
        }
        look(left); look(right)
        guard angles.count == 1 else { return nil }
        let keep: String
        if firsts == ["sin"], squares.contains("cos") { keep = "sin" } else if firsts == ["cos"], squares.contains("sin") { keep = "cos" }
        else if firsts.isEmpty, squares.count == 2 { keep = "sin" } else { return nil }
        func swap(_ e: Expr) -> Expr {
            switch e {
            case .op("^", .call(let f, let a), .num(2)) where f != keep && (f == "sin" || f == "cos"): return .op("-", .num(1), .op("^", .call(keep, a), .num(2)))
            case .neg(let a): return .neg(swap(a))
            case .op(let o, let a, let b): return .op(o, swap(a), swap(b))
            default: return e
            }
        }
        return (swap(left), swap(right), keep == "sin" ? "cos²\(n) = 1 − sin²\(n)." : "sin²\(n) = 1 − cos²\(n).")
    }

    // MARK: One form for another

    // log₂x + log₄x: the 4 is a power of 2, and so log₄x is log₂x/2.
    private static func oneBase(_ left: Expr, _ right: Expr, _ n: String) -> (Expr, Expr, String)? {
        var bases = Set<Double>()
        func look(_ e: Expr) {
            switch e {
            case .op("⒧", let a, .num(let b)) where a.hasUnknown: bases.insert(b)
            case .call("log", let a) where a.hasUnknown: bases.insert(10)
            case .neg(let a), .call(_, let a): look(a)
            case .op(_, let a, let b): look(a); look(b)
            default: break
            }
        }
        look(left); look(right)
        guard bases.count > 1, let least = bases.min(), let greatest = bases.max(), least > 1, let (root, p, _) = commonBase(least, greatest) else { return nil }
        var said: [String] = [], fits = true
        func swap(_ e: Expr) -> Expr {
            switch e {
            case .op("⒧", let a, .num(let b)) where a.hasUnknown && b != least:
                guard let (r, k, one) = commonBase(b, least), r == root, one == p, k % p == 0 else { fits = false; return e }
                let to = Expr.op("⒧", a, .num(least))
                if !said.contains(where: { $0.hasPrefix("log base \(decimal(b))") }) { said.append("log base \(decimal(b)) is log base \(decimal(least)) divided by \(k / p), as \(decimal(b)) = \(decimal(least))\(superscript(k / p))") }
                return .op("/", to, .num(Double(k / p)))
            case .neg(let a): return .neg(swap(a))
            case .op(let o, let a, let b): return .op(o, swap(a), swap(b))
            default: return e
            }
        }
        let (l, r) = (swap(left), swap(right))
        return fits && !said.isEmpty ? (l, r, said.joined(separator: "; ") + ".") : nil
    }

    // |A| = |B|, and |A| = B: one is the other, or its opposite. What makes B negative is turned away when it is put back.
    private static func moduli(_ left: Expr, _ right: Expr, _ n: String, _ depth: Int) -> Solved? {
        let a: Expr, b: Expr, note: String
        switch (left, right) {
        case (.call("abs", let x), .call("abs", let y)): (a, b, note) = (x, y, "Two moduli are equal where what is in them is equal, or equal and opposite.")
        case (.call("abs", let x), let y) where y.hasUnknown: (a, b, note) = (x, y, "What is inside it may be either positive or negative; the other side may not be negative.")
        case (let y, .call("abs", let x)) where y.hasUnknown: (a, b, note) = (x, y, "What is inside it may be either positive or negative; the other side may not be negative.")
        default: return nil
        }
        guard poly(a) != nil, poly(b) != nil else { return nil }
        let other: Expr = { if case .op("-", let p, let q) = b { return .op("-", q, p) }; if poly(b).map({ $0.filter { $0 != 0 }.count == 1 }) == true { return .neg(b) }; return .neg(b) }()
        return either([(a, b), (a, other)], "Removing the modulus", note, n, depth)
    }

    // A·B = 0, whatever A and B are.
    private static func product(_ left: Expr, _ right: Expr, _ n: String, _ depth: Int) -> Solved? {
        guard case .num(0) = right else { if case .num(0) = left, right.hasUnknown { return product(right, left, n, depth) }; return nil }
        func factors(_ e: Expr) -> [Expr] { if case .op("*", let a, let b) = e { factors(a) + factors(b) } else if case .neg(let a) = e { factors(a) } else { [e] } }
        let all = factors(left).filter(\.hasUnknown)
        guard all.count > 1, all.count < 5 else { return nil }
        return either(all.map { ($0, .num(0)) }, "Equating each factor to zero", "A product is zero if and only if at least one factor is zero.", n, depth)
    }

    // Each of several equations in its turn, and the roots of them all.
    private static func either(_ cases: [(Expr, Expr)], _ label: String, _ note: String, _ n: String, _ depth: Int) -> Solved? {
        var steps = [Step(label: label, math: .row(cases.enumerated().flatMap { i, c in (i > 0 ? [t("  or  ")] : []) + [line(c.0, c.1, n)] }), note: note)], roots: [Expr] = [], last: Step?
        for (l, r) in cases {
            guard let one = solved(l, r, n, depth + 1) else { return nil }
            if one.roots.isEmpty { last = Step(label: "Solving \(line(l, r, n).plain)", math: nil, note: one.note ?? "It has no real solutions.") } else { last = nil }
            for (i, s) in one.steps.enumerated() { steps.append(i == 0 && cases.count > 1 ? Step(label: "Solving \(line(l, r, n).plain): " + s.label.prefix(1).lowercased() + s.label.dropFirst(), math: s.math, note: s.note) : s) }
            if let last { steps.append(last) }
            roots += one.roots
        }
        return Solved(steps: steps, roots: distinct(roots), note: roots.isEmpty ? "None of these has a real solution." : nil)
    }

    // 2^(x² − 2x + 1) = 8: x several times over, but only in the exponent.
    private static func exponent(_ left: Expr, _ right: Expr, _ n: String, _ depth: Int) -> Solved? {
        let (side, other) = left.hasUnknown ? (left, right) : (right, left)
        guard !other.hasUnknown, case .op("^", let b, let k) = side, !b.hasUnknown, k.hasUnknown, poly(k) != nil else { return nil }
        let base = b.eval(0), c = other.eval(0)
        guard base > 0, base != 1 else { return nil }
        guard c > 0 else { return Solved(steps: [], roots: [], note: "A power of a positive number is always positive.") }
        let value = c == 1 ? Expr.num(0) : simplest(b.eval(0) == M_E ? .call("ln", other) : Surd(.op("⒧", other, b))?.expression ?? .op("/", .call("ln", other), .call("ln", b)))
        let powers = Surd(value)?.rational != nil && base != M_E || c == 1
        let step = powers ? Step(label: "Expressing both sides as powers of \(shown(b))", math: line(side, .op("^", b, value), n))
                          : Step(label: "Taking the logarithm of both sides", math: line(.call("ln", side), .call("ln", other), n))
        guard let rest = solved(k, value, n, depth + 1) else { return nil }
        return Solved(steps: [step, Step(label: powers ? "Equating the exponents" : "Taking down the exponent", math: line(k, value, n))] + rest.steps, roots: rest.roots, note: rest.note)
    }

    // a sin θ + b cos θ = c as R sin(θ + α) = c, with c = 0 by the tangent; and sin θ cos θ = c as sin 2θ = 2c.
    private static func waves(_ left: Expr, _ right: Expr, _ n: String) -> Solved? {
        var a = Surd(0), b = Surd(0), both = Surd(0), rest = Surd(0), angle: Expr?
        func same(_ e: Expr) -> Bool { if angle == nil { angle = e }; return shown(angle!, n) == shown(e, n) }
        func add(_ e: Expr, _ k: Surd) -> Bool {
            func put(_ s: inout Surd) -> Bool { guard let v = s + k else { return false }; s = v; return true }
            switch e {
            case .op("+", let p, let q): return add(p, k) && add(q, k)
            case .op("-", let p, let q): return add(p, k) && add(q, -k)
            case .neg(let p): return add(p, -k)
            case .op("*", .call("sin", let p), .call("cos", let q)), .op("*", .call("cos", let q), .call("sin", let p)): return p.hasUnknown && same(p) && same(q) && put(&both)
            case .op("*", let p, let q) where !p.hasUnknown: return Surd(p).flatMap { $0 * k }.map { add(q, $0) } ?? false
            case .op("*", let p, let q) where !q.hasUnknown: return Surd(q).flatMap { $0 * k }.map { add(p, $0) } ?? false
            // 2 sin x · cos x, as it is read.
            case .op("*", .op("*", let m, let p), let q) where !m.hasUnknown: return add(.op("*", m, .op("*", p, q)), k)
            case .op("/", let p, let q) where !q.hasUnknown: return Surd(q).flatMap { k / $0 }.map { add(p, $0) } ?? false
            case .call("sin", let p) where p.hasUnknown: return same(p) && put(&a)
            case .call("cos", let p) where p.hasUnknown: return same(p) && put(&b)
            default:
                guard !e.hasUnknown, let v = Surd(e), let w = v * k, let s = rest + w else { return false }
                rest = s; return true
            }
        }
        guard add(left, Surd(1)), add(right, Surd(-1)), let theta = angle, Algebra.linear(theta) != nil, a.isReal, b.isReal, both.isReal, rest.isReal else { return nil }
        let c = -rest
        if !both.isZero {
            guard a.isZero, b.isZero, let v = c / both, let twice = Surd(2) * v else { return nil }
            let double = simplest(.op("*", .num(2), theta)), inside: Expr = { if case .unknown = theta { return .op("*", .num(2), .unknown) }; return double }()
            guard let one = turn("sin", inside, twice.expression, n) else { return nil }
            return Solved(steps: [Step(label: "Applying the double-angle identity", math: line(.call("sin", inside), twice.expression, n), note: "sin 2u = 2 sin u cos u.")] + one.steps, roots: one.roots, note: one.note)
        }
        guard !a.isZero, !b.isZero else { return nil }
        if c.isZero {
            guard let m = (-b) / a, let one = turn("tan", theta, m.expression, n) else { return nil }
            return Solved(steps: [Step(label: "Dividing both sides by cos(\(shown(theta, n)))", math: line(.call("tan", theta), m.expression, n), note: "Where the cosine is 0 the sine is not, so nothing is lost.")] + one.steps, roots: one.roots, note: one.note)
        }
        // R = √(a² + b²) and tan α = b/a, with a made positive.
        let s = a.value.re < 0 ? -1.0 : 1.0, (p, q, w) = s < 0 ? (-a, -b, -c) : (a, b, c)
        guard let pp = p * p, let qq = q * q, let square = pp + qq, let R = square.squareRoot, let t0 = q / p, let v = w / R,
              let alpha = Surd(.call("atan", t0.expression)) else { return nil }
        let negative = alpha.value.re < 0, shift = (negative ? -alpha : alpha).expression, inside = Expr.op(negative ? "-" : "+", theta, shift)
        guard let one = turn("sin", inside, v.expression, n) else { return nil }
        let wave: Expr = R.rational == Rational.one ? .call("sin", inside) : .op("*", R.expression, .call("sin", inside))
        return Solved(steps: [Step(label: "Writing as a single sine", math: line(wave, w.expression, n), note: "a sin u + b cos u = R sin(u + α), where R = √(a² + b²) = \(shown(R.expression)) and tan α = b/a = \(shown(t0.expression)).")]
                      + (R.rational == Rational.one ? [] : [Step(label: "Dividing both sides by \(shown(R.expression))", math: line(.call("sin", inside), v.expression, n))]) + one.steps, roots: one.roots, note: one.note)
    }

    // MARK: Polynomials

    // Past a quadratic: a root found among the divisors, the factor for it divided out, and so on down to a
    // quadratic, which is solved by the formula. The steps are for one already in standard form.
    static func polynomial(_ p: Poly, _ left: Expr, _ right: Expr, _ n: String) -> Solved? {
        guard var c = integerCoefficients(p), c.count >= 2 else { return nil }
        if c.last! < 0 { c = c.map { -$0 } }
        let common = c.reduce(0) { gcd($0, abs($1)) }
        if common > 1 { c = c.map { $0 / common } }
        func math(_ c: [Int]) -> Math { polyMath(c.map(Double.init), n) }
        var steps: [Step] = [], roots: [Expr] = [], factors: [Math] = []
        let standard = row(math(c), t(" = 0"))
        if standard.plain != line(left, right, n).plain { steps.append(Step(label: "Writing in standard form", math: standard)) }
        func factor(_ r: Rational) -> Math { r.top == 0 ? t(n) : .group(math([-r.top, r.bottom])) }
        func so(_ rest: [Int]) -> Math {
            // Repeated factors as a power: (x − 1)²(x − 3).
            var out: [Math] = [], seen: [String] = []
            for f in factors where !seen.contains(f.plain) {
                seen.append(f.plain)
                let k = factors.filter { $0.plain == f.plain }.count
                out.append(k == 1 ? f : .power(f, t("\(k)")))
            }
            if rest.count > 1 { out.append(.group(math(rest))) } else if rest[0] != 1 { out.insert(t(minus(rest[0])), at: 0) }
            return row(.row(out), t(" = 0"))
        }
        // x² only in even powers: a quadratic in x².
        if c.count == 5, c[1] == 0, c[3] == 0, c[0] != 0 {
            guard let (_, us) = quadratic([c[0], c[2], c[4]], "u") else { return nil }
            steps.append(Step(label: "Substituting u = \(n)²", math: row(polyMath([c[0], c[2], c[4]].map(Double.init), "u"), t(" = 0"))))
            steps.append(Step(label: "Solving for u", math: us.isEmpty ? t("No real solutions") : t(us.map { "u = " + shown($0) }.joined(separator: "  or  "))))
            for u in us where u.eval(0) >= 0 {
                let r = simplest(.call("sqrt", u))
                roots += u.eval(0) == 0 ? [.num(0)] : [r, simplest(.neg(r))]
            }
            if !us.isEmpty {
                steps.append(Step(label: "Taking the square root", math: roots.isEmpty ? t("\(n)² < 0") : t(distinct(roots).map { "\(n) = " + shown($0) }.joined(separator: "  or  ")),
                                  note: us.contains { $0.eval(0) < 0 } ? "A square is never negative, so a negative u gives no real solution." : nil))
            }
            return Solved(steps: steps, roots: distinct(roots), note: roots.isEmpty ? "It has no real solutions." : nil)
        }
        if c[0] == 0 {
            let k = c.firstIndex { $0 != 0 }!
            c.removeFirst(k); factors += Array(repeating: t(n), count: k); roots.append(.num(0))
            steps.append(Step(label: "Taking out the common factor", math: so(c)))
        }
        while c.count > 3 {
            guard let r = rationalRoot(c) else { return nil }
            // Divided by (qx − p), from the highest power down.
            var quotient = [Int](repeating: 0, count: c.count - 1), carry = 0
            for i in stride(from: c.count - 1, to: 0, by: -1) {
                let v = c[i] + carry
                guard v % r.bottom == 0 else { return nil }
                quotient[i - 1] = v / r.bottom
                carry = quotient[i - 1] * r.top
            }
            guard c[0] + carry == 0 else { return nil }
            let tried = Surd(r).expression
            let value = c.enumerated().reversed().filter { $0.element != 0 }.map { i, a in
                (a < 0 ? "− " : "+ ") + (i == 0 ? "\(abs(a))" : (abs(a) == 1 ? "" : "\(abs(a))") + (r.isNegative || !r.isWhole ? "(\(shown(tried)))" : abs(a) == 1 ? shown(tried) : "(\(shown(tried)))") + (i == 1 ? "" : superscript(i)))
            }.joined(separator: " ")
            let sum = value.hasPrefix("+ ") ? String(value.dropFirst(2)) : value.replacingOccurrences(of: "^− ", with: "−", options: .regularExpression)
            factors.append(factor(r)); roots.append(tried)
            steps.append(Step(label: "Applying the factor theorem", math: t("\(sum) = 0"),
                              note: "\(n) = \(shown(tried)), a divisor of the constant term\(r.isWhole ? "" : " over one of the leading coefficient"), makes it zero, so \(factor(r).plain) is a factor."))
            c = quotient
            steps.append(Step(label: "Dividing by \(factor(r).plain)", math: so(c)))
        }
        if c.count == 3 {
            guard let (more, rs) = quadratic(c, n) else { return nil }
            if let more, !rs.isEmpty, rs.allSatisfy({ Surd($0)?.rational != nil }) {
                factors += more
                steps.append(Step(label: "Factorising the quadratic", math: so([1])))
            } else {
                let (a, b, k) = (c[2], c[1], c[0]), d = b * b - 4 * a * k
                steps.append(Step(label: rs.isEmpty ? "Finding the discriminant of the quadratic" : "Applying the quadratic formula",
                                  math: rs.isEmpty ? t("Δ = \(b < 0 ? "(\(minus(b)))" : "\(b)")² − 4(\(minus(a)))(\(minus(k))) = \(minus(d))") : t(rs.map { "\(n) = " + shown($0) }.joined(separator: "  or  ")),
                                  note: rs.isEmpty ? "It is negative, so the quadratic has no real roots." : "Δ = \(minus(d))."))
            }
            roots += rs
        } else if c.count == 2, let r = Rational(-c[0], c[1]) {
            roots.append(Surd(r).expression)
        }
        roots = distinct(roots)
        if !roots.isEmpty, factors.count > 1 || c.count == 2 {
            steps.append(Step(label: "Equating each factor to zero", math: t(roots.map { "\(n) = " + shown($0) }.joined(separator: "  or  "))))
        }
        return Solved(steps: steps, roots: roots, note: roots.isEmpty ? "It has no real solutions." : nil)
    }

    static func rationalRoot(_ c: [Int]) -> Rational? {
        guard let a = c.last, a != 0, c[0] != 0, abs(c[0]) <= 1_000_000, abs(a) <= 10_000 else { return nil }
        func divisors(_ n: Int) -> [Int] { (1...max(1, Int(Double(abs(n)).squareRoot()))).filter { abs(n) % $0 == 0 }.flatMap { [$0, abs(n) / $0] } }
        let tried = Set(divisors(c[0]).flatMap { p in divisors(a).flatMap { q in [Rational(p, q), Rational(-p, q)] } }.compactMap { $0 })
        // The simplest first, as anyone would try them: 1, −1, 2, −2.
        for r in tried.sorted(by: { ($0.bottom, abs($0.top), $0.top < 0 ? 1 : 0) < ($1.bottom, abs($1.top), $1.top < 0 ? 1 : 0) }) {
            var v: Rational? = Rational(0)
            for k in c.reversed() { v = v.flatMap { $0 * r }.flatMap { x in Rational(k).flatMap { x + $0 } } }
            if v?.top == 0 { return r }
        }
        return nil
    }

    // The real roots of a quadratic, exactly, and its two factors where they are fractions.
    private static func quadratic(_ c: [Int], _ n: String) -> (factors: [Math]?, roots: [Expr])? {
        let (d1, o1) = c[1].multipliedReportingOverflow(by: c[1]), (d2, o2) = (4 * c[2]).multipliedReportingOverflow(by: c[0])
        guard !o1, !o2 else { return nil }
        let d = d1 - d2
        if d < 0 { return (nil, []) }
        guard let root = Surd.root(of: d), let below = Rational(1, 2 * c[2]) else { return nil }
        let both = [Surd(-c[1]) - root, Surd(-c[1]) + root].compactMap { $0.flatMap { $0 * Surd(below) } }
        guard both.count == 2 else { return nil }
        let rs = d == 0 ? [both[0]] : both
        let fs = both.compactMap(\.rational)
        let factors = fs.count == 2 ? fs.map { r in r.top == 0 ? t(n) : Math.group(polyMath([Double(-r.top), Double(r.bottom)], n)) } : nil
        return (factors, rs.map(\.expression))
    }

    // MARK: Substituting

    private static func substitute(_ left: Expr, _ right: Expr, _ n: String, _ depth: Int) -> Solved? {
        // bᵐˣ⁺ˢ for one b, or for powers of one b: 4ˣ with 2ˣ⁺¹.
        var powers: [(base: Int?, slope: Int, shift: Int)] = []
        func exponent(_ e: Expr) -> (Int, Int)? {
            guard let p = poly(e).map(trim), p.count == 2, p.allSatisfy({ $0 == $0.rounded() && abs($0) < 1000 }) else { return nil }
            return (Int(p[1]), Int(p[0]))
        }
        func prime(_ b: Expr) -> (Int, Int)? {   // 8 as 2³
            guard case .num(let v) = b, v == v.rounded(), v > 1, v < 1e6 else { return nil }
            let f = NumberFacts.factors(Int(v)), k = f.reduce(0) { gcd($0, $1.power) }
            return (f.reduce(1) { a, p in a * Int(pow(Double(p.prime), Double(p.power / k))) }, k)
        }
        func gather(_ e: Expr) -> Bool {
            switch e {
            case .op("^", let b, let k) where !b.hasUnknown && k.hasUnknown:
                guard let (m, s) = exponent(k) else { return false }
                if case .num(M_E) = b { powers.append((nil, m, s)); return true }
                guard let (p, k) = prime(b) else { return false }
                powers.append((p, m * k, s * k)); return true
            case .call("exp", let k):
                guard let (m, s) = exponent(k) else { return false }
                powers.append((nil, m, s)); return true
            case .unknown: return false
            case .neg(let a), .call(_, let a): return !a.hasUnknown || gather(a)
            case .op(_, let a, let b): return (!a.hasUnknown || gather(a)) && (!b.hasUnknown || gather(b))
            case .apply(_, let args): return args.allSatisfy { !$0.hasUnknown }
            default: return true
            }
        }
        if gather(left), gather(right), powers.count > 1, Set(powers.map(\.base)).count == 1 {
            let slope = powers.reduce(0) { gcd($0, abs($1.slope)) }, base: Expr = powers[0].base.map { .num(Double($0)) } ?? .num(M_E)
            let least = min(0, powers.map { $0.slope / slope }.min()!)
            func swap(_ e: Expr) -> Expr {
                func u(_ m: Int, _ s: Int) -> Expr {
                    let k = m / slope
                    let up: Expr = k == 1 ? .unknown : k > 0 ? .op("^", .unknown, .num(Double(k))) : .op("/", .num(1), k == -1 ? .unknown : .op("^", .unknown, .num(Double(-k))))
                    return s == 0 ? up : .op("*", simplest(.op("^", base, .num(Double(s)))), up)
                }
                switch e {
                case .op("^", let b, let k) where !b.hasUnknown && k.hasUnknown:
                    let (m, s) = exponent(k)!, f = { () -> Int in if case .num(M_E) = b { return 1 }; return prime(b)!.1 }()
                    return u(m * f, s * f)
                case .call("exp", let k): let (m, s) = exponent(k)!; return u(m, s)
                case .neg(let a): return .neg(swap(a))
                case .op(let o, let a, let b): return .op(o, swap(a), swap(b))
                default: return e
                }
            }
            let part = Expr.op("^", base, slope == 1 ? .unknown : .op("*", .num(Double(slope)), .unknown))
            var (l, r) = (swap(left), swap(right)), more: [Step] = []
            if least < 0 {
                // e⁻ˣ is 1/u: multiplied through by u.
                func times(_ e: Expr) -> Expr {
                    switch e {
                    case .op("+", let a, let b), .op("-", let a, let b):
                        if case .op(let o, _, _) = e { return .op(o, times(a), times(b)) }
                        return e
                    case .neg(let a): return .neg(times(a))
                    case .op("*", let a, .op("/", .num(1), let d)): return poly(d).map(trim).map { $0.count - 1 } == -least ? a : .op("*", a, .op("^", .unknown, .num(Double(-least - (poly(d).map(trim)!.count - 1)))))
                    case .op("/", .num(1), let d):
                        let k = -least - ((poly(d).map(trim)?.count ?? 1) - 1)
                        return k == 0 ? .num(1) : k == 1 ? .unknown : .op("^", .unknown, .num(Double(k)))
                    default: return .op("*", e, least == -1 ? .unknown : .op("^", .unknown, .num(Double(-least))))
                    }
                }
                let before = line(l, r, "u")
                (l, r) = (times(l), times(r))
                more = [Step(label: "Substituting u = \(shown(part, n))", math: before)]
            }
            return through(part, l, r, n, depth, more, "Multiplying both sides by u")
        }
        // The same thing wherever x is, and x nowhere else: ln x, √x, |x|.
        var inside: Expr?, name = ""
        func find(_ e: Expr) -> Bool {
            switch e {
            case .call(_, let a) where a.hasUnknown, .op("⒧", let a, _) where a.hasUnknown:
                if inside == nil { inside = e; name = shown(e, n) }
                return shown(e, n) == name
            case .unknown: return false
            case .neg(let a): return !a.hasUnknown || find(a)
            case .op(_, let a, let b): return (!a.hasUnknown || find(a)) && (!b.hasUnknown || find(b))
            default: return true
            }
        }
        guard find(left), find(right), let part = inside, count(part) < count(left) + count(right) else { return nil }
        func swap(_ e: Expr) -> Expr {
            if e.hasUnknown, shown(e, n) == name { return .unknown }
            switch e {
            case .neg(let a): return .neg(swap(a))
            case .op(let o, let a, let b): return .op(o, swap(a), swap(b))
            default: return e
            }
        }
        return through(part, swap(left), swap(right), n, depth, [], "")
    }

    // The equation in u solved, and u put back for each of its values.
    private static func through(_ part: Expr, _ l: Expr, _ r: Expr, _ n: String, _ depth: Int, _ before: [Step], _ label: String) -> Solved? {
        guard let inner = solved(l, r, "u", depth + 1), let last = inner.steps.last else { return nil }
        var steps = before + [Step(label: before.isEmpty ? "Substituting u = \(shown(part, n))" : label, math: line(l, r, "u"))] + inner.steps
        guard !inner.roots.isEmpty else { return Solved(steps: steps, roots: [], note: inner.note) }
        let us = t(inner.roots.map { "u = " + shown($0) }.joined(separator: "  or  "))
        if last.math?.plain != us.plain { steps.append(Step(label: "Hence", math: us)) }
        var roots: [Expr] = []
        for u in inner.roots {
            guard let one = peel(part, u, n) else { return nil }
            if one.roots.isEmpty { steps.append(Step(label: "Rejecting u = \(shown(u))", math: line(part, u, n), note: one.note)); continue }
            steps.append(Step(label: "Replacing u with \(shown(part, n))", math: line(part, u, n)))
            steps += one.steps
            roots += one.roots
        }
        return Solved(steps: steps, roots: roots, note: roots.isEmpty ? "It has no real solutions." : nil)
    }

    // One solved whichever way suits it: a quadratic as the rest of the app solves it.
    private static func solved(_ l: Expr, _ r: Expr, _ n: String, _ depth: Int) -> Solved? {
        if count(l) + count(r) > 1, let a = poly(l), let b = poly(r), case let p = trim(sub(a, b)), p.count == 3 || p.count == 2, let c = integerCoefficients(p) {
            let d = Solver.details(of: Equation(left: l, right: r, unknown: n))
            if c.count == 2, let root = Rational(-c[0], c[1]) { return Solved(steps: d.steps, roots: [Surd(root).expression]) }
            guard c.count == 3, let (_, roots) = quadratic(c, n) else { return nil }
            return Solved(steps: d.steps, roots: roots, note: roots.isEmpty ? "It has no real solutions." : nil)
        }
        return attempt(l, r, n, depth: depth)
    }

    // 2ˣ⁺¹ = 3ˣ: a logarithm of each side makes it a line in x.
    private static func bases(_ left: Expr, _ right: Expr, _ n: String) -> Solved? {
        func read(_ e: Expr) -> (k: Expr?, base: Expr, power: Expr)? {
            if case .op("*", let k, let a) = e, !k.hasUnknown, let r = read(a), r.k == nil { return (k, r.base, r.power) }
            if case .op("^", let b, let k) = e, !b.hasUnknown, b.eval(0) > 0, Algebra.linear(k) != nil { return (nil, b, k) }
            return nil
        }
        guard let l = read(left), let r = read(right), l.k == nil, r.k == nil, let (a, b) = Algebra.linear(l.power), let (c, d) = Algebra.linear(r.power),
              [a, b, c, d].allSatisfy({ $0 == $0.rounded() && abs($0) < 1000 }), commonBase(l.base.eval(0), r.base.eval(0)) == nil else { return nil }
        let (p, q) = (Expr.call("ln", l.base), Expr.call("ln", r.base))
        func times(_ k: Double, _ e: Expr) -> Expr { k == 1 ? e : .op("*", .num(abs(k)), e) }
        // (a ln p − c ln q) x = d ln q − b ln p.
        func gathered(_ parts: [(Double, Expr)]) -> Expr? {
            let kept = parts.filter { $0.0 != 0 }.sorted { $0.0 > $1.0 }
            guard let first = kept.first else { return nil }
            return kept.dropFirst().reduce(first.0 < 0 ? .neg(times(-first.0, first.1)) : times(first.0, first.1)) { .op($1.0 < 0 ? "-" : "+", $0, times(abs($1.0), $1.1)) }
        }
        let s: Double = a * p.eval(0) - c * q.eval(0) < 0 ? -1 : 1
        guard let slope = gathered([(s * a, p), (-s * c, q)]), slope.eval(0) != 0 else { return nil }
        let rest = gathered([(s * d, q), (-s * b, p)]) ?? .num(0)
        let root: Expr = { if case .num(0) = rest { return .num(0) }; return .op("/", rest, slope) }()
        return Solved(steps: [Step(label: "Taking the logarithm of both sides", math: line(.call("ln", left), .call("ln", right), n)),
                              Step(label: "Applying the power rule for logarithms", math: line(.op("*", l.power, p), .op("*", r.power, q), n)),
                              Step(label: "Collecting the terms in \(n)", math: line(.op("*", .unknown, slope), rest, n)),
                              Step(label: "Dividing by the coefficient of \(n)", math: line(.unknown, root, n))], roots: [root])
    }

    // MARK: Logarithms

    private static func combine(_ left: Expr, _ right: Expr, _ n: String, _ depth: Int) -> Solved? {
        var base: String?, baseExpr: Expr = .num(M_E), above: [Expr] = [], below: [Expr] = [], rest: Expr = .num(0), parts = 0, name = "ln"
        func add(_ e: Expr, _ sign: Int, _ k: Int = 1) -> Bool {
            func log(_ a: Expr, _ b: Expr, _ f: String) -> Bool {
                guard base == nil || base == shown(b), poly(a) != nil else { return false }
                (base, baseExpr, name) = (shown(b), b, f); parts += 1
                let p: Expr = k == 1 ? a : .op("^", a, .num(Double(k)))
                if sign > 0 { above.append(p) } else { below.append(p) }
                return true
            }
            switch e {
            case .op("+", let a, let b): return add(a, sign, k) && add(b, sign, k)
            case .op("-", let a, let b): return add(a, sign, k) && add(b, -sign, k)
            case .neg(let a): return add(a, -sign, k)
            case .op("*", .num(let m), let a) where a.hasUnknown && m == m.rounded() && m > 0 && m < 10: return add(a, sign, k * Int(m))
            case .call("ln", let a) where a.hasUnknown: return log(a, .num(M_E), "ln")
            case .call("log", let a) where a.hasUnknown: return log(a, .num(10), "log")
            case .op("⒧", let a, let b) where a.hasUnknown && !b.hasUnknown: return log(a, b, "log")
            default:
                guard !e.hasUnknown else { return false }
                rest = simplest(.op(sign > 0 ? "-" : "+", rest, k == 1 ? e : .op("*", .num(Double(k)), e)))
                return true
            }
        }
        guard add(left, 1), add(right, -1), parts > 1, base != nil else { return nil }
        func product(_ f: [Expr]) -> Expr { f.dropFirst().reduce(f.first ?? .num(1)) { .op("*", $0, $1) } }
        let whole: Expr = below.isEmpty ? product(above) : .op("/", product(above), product(below))
        func logged(_ e: Expr) -> Math { typeset(name == "ln" ? .call("ln", e) : base == "10" ? .call("log", e) : .op("⒧", e, baseExpr), n) }
        var steps: [Step] = []
        if case .num(0) = rest, !below.isEmpty, above.count + below.count == 2 {
            // log A = log B.
            steps.append(Step(label: "Equating what the logarithms are of", math: line(product(above), product(below), n), note: "The logarithms are equal, to the same base."))
            guard let one = solved(product(above), product(below), n, depth + 1) else { return nil }
            return Solved(steps: steps + one.steps, roots: one.roots, note: one.note)
        }
        steps.append(Step(label: "Combining the logarithms", math: row(logged(whole), t(" = "), typeset(rest, "")), note: "log a + log b = log(ab), log a − log b = log(a/b) and k log a = log(aᵏ)."))
        let value = simplest(.op("^", baseExpr, rest))
        steps.append(Step(label: "Rewriting in exponential form", math: line(whole, value, n)))
        let (l, r): (Expr, Expr) = below.isEmpty ? (whole, value) : (product(above), .op("*", value, product(below)))
        if !below.isEmpty { steps.append(Step(label: "Multiplying both sides by the denominator", math: line(l, r, n))) }
        guard let one = solved(l, r, n, depth + 1) else { return nil }
        return Solved(steps: steps + one.steps, roots: one.roots, note: one.note)
    }
    // MARK: Roots

    private static func square(_ left: Expr, _ right: Expr, _ n: String, _ depth: Int) -> Solved? {
        // Every term on the left, and the root with x in it picked out.
        func terms(_ e: Expr, _ sign: Int) -> [(Int, Expr)] {
            switch e {
            case .op("+", let a, let b): return terms(a, sign) + terms(b, sign)
            case .op("-", let a, let b): return terms(a, sign) + terms(b, -sign)
            case .neg(let a): return terms(a, -sign)
            default: return [(sign, e)]
            }
        }
        func radical(_ e: Expr) -> (k: Expr, under: Expr)? {
            if case .call("sqrt", let a) = e, a.hasUnknown { return (.num(1), a) }
            if case .op("*", let k, .call("sqrt", let a)) = e, !k.hasUnknown, a.hasUnknown { return (k, a) }
            return nil
        }
        let all = terms(left, 1) + terms(right, -1)
        let roots = all.indices.filter { radical(all[$0].1) != nil }
        guard let i = roots.first, roots.count <= 2, all.indices.allSatisfy({ roots.contains($0) || poly(all[$0].1) != nil }), let (k, under) = radical(all[i].1), poly(under) != nil else { return nil }
        // The others moved across, their signs turned where the root's own is plus.
        var other: Expr?
        for j in all.indices where j != i {
            let plus = all[j].0 != all[i].0
            other = other.map { .op(plus ? "+" : "-", $0, all[j].1) } ?? (plus ? all[j].1 : .neg(all[j].1))
        }
        guard let other else { return nil }
        var steps: [Step] = []
        let alone = line(all[i].1, other, n)
        if alone.plain != line(left, right, n).plain, alone.plain != line(right, left, n).plain { steps.append(Step(label: "Putting the root by itself", math: alone)) }
        let l: Expr = { if case .num(1) = k { return under }; return .op("*", simplest(.op("^", k, .num(2))), under) }()
        if roots.count == 1 {
            let r = Expr.op("^", other, .num(2))
            steps.append(Step(label: "Squaring both sides", math: line(l, r, n), note: "This may bring in roots that the equation does not have, so each is checked."))
            guard let one = solved(l, r, n, depth + 1) else { return nil }
            return Solved(steps: steps + one.steps, roots: one.roots, note: one.note)
        }
        // √A = B ± k√C: squared, one root is left, and that is squared in its turn.
        let j = roots[1]
        guard let (m, c) = radical(all[j].1), let pc = poly(.op("*", simplest(.op("^", m, .num(2))), c)) else { return nil }
        var free: Expr = .num(0)
        for q in all.indices where q != i && q != j { free = .op(all[q].0 != all[i].0 ? "+" : "-", free, all[q].1) }
        guard let pa = poly(l), let pb = poly(free), let b2 = poly(.op("^", free, .num(2))) else { return nil }
        // A − B² − k²C = ±2Bk√C.
        let gathered = trim(sub(sub(pa, b2), pc)), twice = trim(pb.map { 2 * $0 })
        let sign: Double = all[j].0 != all[i].0 ? 1 : -1
        steps.append(Step(label: "Squaring both sides", math: line(l, .op("^", other, .num(2)), n), note: "This may bring in roots that the equation does not have, so each is checked."))
        func made(_ p: Poly) -> Expr {
            p.enumerated().reversed().filter { $0.element != 0 }.reduce(nil as Expr?) { out, term in
                let (d, a) = (term.offset, term.element), x: Expr = d == 1 ? .unknown : .op("^", .unknown, .num(Double(d)))
                let one: Expr = d == 0 ? .num(abs(a)) : abs(a) == 1 ? x : .op("*", .num(abs(a)), x)
                return out.map { .op(a < 0 ? "-" : "+", $0, one) } ?? (a < 0 ? .neg(one) : one)
            } ?? .num(0)
        }
        if twice.isEmpty || twice.allSatisfy({ $0 == 0 }) {
            guard let one = solved(made(gathered), .num(0), n, depth + 1) else { return nil }
            return Solved(steps: steps + one.steps, roots: one.roots, note: one.note)
        }
        guard case .num(1) = m else { return nil }
        let rootSide = Expr.op("*", made(twice.map { $0 * sign }), .call("sqrt", c))
        steps.append(Step(label: "Collecting like terms", math: line(made(gathered), rootSide, n)))
        let (l2, r2) = (Expr.op("^", made(gathered), .num(2)), Expr.op("*", .op("^", made(twice), .num(2)), c))
        steps.append(Step(label: "Squaring both sides again", math: line(l2, r2, n)))
        guard let one = solved(l2, r2, n, depth + 1) else { return nil }
        return Solved(steps: steps + one.steps, roots: one.roots, note: one.note)
    }
}

extension Strategy.Solved {
    // x = 5/2 with ≈ 2.5 under it; x = ln(20)/ln(3) − 3.
    func solution(_ n: String) -> Solution {
        guard !roots.isEmpty else { return Solution(exact: note?.contains("for 0 ≤") == true || note?.contains("never beyond") == true ? "No solution" : "No real solutions", approx: note) }
        let values = roots.map { $0.eval(0) }, texts = roots.map { typeset($0, "").plain }
        let whole = zip(roots, values).allSatisfy { r, v in if case .num = r { v != .pi && v != M_E } else if case .neg(.num) = r { true } else { v == v.rounded() && Surd(r)?.rational != nil } }
        let decimals = values.map(decimal).joined(separator: ", ")
        if turn {
            func degrees(_ v: Double) -> String { let d = v * 180 / .pi; return (abs(d - d.rounded()) < 1e-9 ? decimal(d.rounded()) : String(format: "%.1f", d)) + "°" }
            func three(_ v: Double) -> String { v == v.rounded() ? decimal(v) : String(format: "%.3f", v) }
            let few = roots.count <= 4, all = few ? texts : Array(texts.prefix(4)), vs = few ? values : Array(values.prefix(4)), more = few ? "" : ", …"
            return Solution(exact: "\(n) = \(all.joined(separator: ", "))\(more)", approx: "≈ \(vs.map(three).joined(separator: ", "))\(more) = \(vs.map(degrees).joined(separator: ", "))\(more), for 0 ≤ \(n) ≤ 2π")
        }
        if roots.count == 2, let last = values.last, last > 0, values[0] == -last {
            return Solution(exact: "\(n) = ±\(texts[1])", approx: whole ? nil : "≈ ±\(decimal(last))")
        }
        if whole {
            // A decimal in what was typed: the answer is one, and cut short it is not equal.
            let cut = zip(roots, values).contains { r, v in !shownWhole(v) }
            return Solution(exact: "\(n) \(cut ? "≈" : "=") \(decimals)", approx: nil)
        }
        if texts.count > 6 { return Solution(exact: "\(n) = \(texts.prefix(4).joined(separator: ", ")), …", approx: "\(texts.count) solutions") }
        return Solution(exact: "\(n) = \(texts.joined(separator: ", "))", approx: "≈ \(decimals)")
    }

    func lines(_ n: String) -> [Math] {
        guard !roots.isEmpty else { return [t("No real solutions")] }
        return roots.map { r in
            let v = r.eval(0), m = typeset(r, "")
            if case .num = r, v != .pi, v != M_E { return t("\(n) \(shownWhole(v) ? "=" : "≈") \(decimal(v))") }
            return row(t("\(n) = "), m, t(v == v.rounded() ? "" : " \(shownWhole(v) ? "=" : "≈") \(decimal(v))"))
        }
    }
}
