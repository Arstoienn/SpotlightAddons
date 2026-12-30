import Foundation

// Integrals found by rule, each rule turning one into simpler ones that are found in the same way:
// a sum split, a constant taken out, u for what is inside, parts, powers of sines by the double angle or by
// u, a fraction of polynomials divided and split into partial fractions, √(ax + b) as u. The steps are the
// rules as they are applied. What is found is differentiated and must give the integrand back, or it is not
// given at all.
enum Integrator {
    typealias Found = (F: Expr, steps: [Step])

    static func solve(_ e: Expr, _ name: String) -> Found? {
        let e = folded(e)
        guard Working.small(e, limit: 60), var found = find(e, name, 0) else { return nil }
        found.F = Algebra.cleaned(found.F)
        guard checks(found.F, e) else { return nil }
        return found
    }

    // A power of minus two is that, however the minus was read.
    private static func folded(_ e: Expr) -> Expr {
        switch e {
        case .op("^", let a, .neg(.num(let k))): return .op("^", folded(a), .num(-k))
        case .op(let o, let a, let b): return .op(o, folded(a), folded(b))
        case .neg(let a): return .neg(folded(a))
        case .call(let f, let a): return .call(f, folded(a))
        default: return e
        }
    }

    static func checks(_ F: Expr, _ f: Expr) -> Bool {
        var tested = 0
        for x in [0.317, 0.823, 1.411, 2.273, 3.891, -0.613, -1.732, 5.17] {
            let h = 1e-5, d = (F.eval(x + h) - F.eval(x - h)) / (2 * h), v = f.eval(x)
            guard d.isFinite, v.isFinite else { continue }
            if abs(d - v) > 1e-5 * max(1, abs(v)) { return false }
            tested += 1
        }
        return tested >= 2
    }

    // MARK: Writing

    private static func whole(_ n: Int) -> Expr { n < 0 ? .neg(.num(Double(-n))) : .num(Double(n)) }
    // k times e, k a fraction: −3 sin x/4.
    private static func times(_ k: Rational, _ e: Expr) -> Expr {
        if k.top == 0 { return .num(0) }
        var e = e, k = k
        while true {   // 2 times e^u/2 is e^u
            if case .neg(let a) = e { e = a; k = -k }
            else if case .op("/", let a, .num(let q)) = e, q == q.rounded(), q != 0, abs(q) < 1e6, let r = k / Rational(Int(q))! { e = a; k = r }
            else if case .op("*", .num(let p), let a) = e, p == p.rounded(), abs(p) < 1e6, let r = k * Rational(Int(p))! { e = a; k = r }
            else { break }
        }
        let p = abs(k.top)
        var out: Expr
        if case .num(let v) = e, v == v.rounded(), abs(v) < 1e9 { out = .num(v * Double(p)) } else { out = p == 1 ? e : .op("*", .num(Double(p)), e) }
        if k.bottom != 1 { out = .op("/", out, .num(Double(k.bottom))) }
        return k.top < 0 ? .neg(out) : out
    }
    private static func sum(_ parts: [Expr]) -> Expr {
        let parts = parts.filter { if case .num(0) = $0 { false } else { true } }
        return parts.dropFirst().reduce(parts.first ?? .num(0)) { a, b in if case .neg(let c) = b { .op("-", a, c) } else { .op("+", a, b) } }
    }
    private static func integral(_ e: Expr, _ n: String) -> Math { row(t("∫ "), termMath(e, n), t(" d\(n)")) }
    private static func fraction(_ e: Expr) -> Rational? { Surd(e)?.rational }
    private static func power(_ e: Expr, _ k: Int) -> Expr { k == 1 ? e : .op("^", e, .num(Double(k))) }
    private static func made(_ p: [Rational], _ x: Expr = .unknown) -> Expr {
        sum(p.enumerated().reversed().filter { $0.element.top != 0 }.map { k, c in times(c, k == 0 ? .num(1) : power(x, k)) })
    }

    // MARK: Rules

    private static func find(_ e: Expr, _ n: String, _ depth: Int) -> Found? {
        guard depth < 16 else { return nil }
        // What is known already, with working of its own.
        if poly(e) != nil || isStandard(e), var F = Algebra.integrated(e).map(Algebra.cleaned) {
            // x/2, and not 0.5x, of which nothing exact could be made.
            if let p = poly(e).map(trim), case let c = p.map({ Rational(decimal: $0) }), c.allSatisfy({ $0 != nil }), c.contains(where: { !$0!.isWhole }) {
                F = made([Rational(0)!] + c.enumerated().map { ($1! / Rational($0 + 1)!)! })
            }
            return (F, [Step(label: rule(e), math: row(integral(e, n), t(" = "), typeset(F, n), t(" + C")), note: said(e, n))])
        }
        switch e {
        case .neg(let a): return find(a, n, depth + 1).map { (.neg($0.F), $0.steps) }
        case .op(let o, let a, let b) where o == "+" || o == "-":
            guard let x = find(a, n, depth + 1), let y = find(b, n, depth + 1) else { return nil }
            let F: Expr = { if o == "+", case .neg(let c) = y.F { return .op("-", x.F, c) }; if o == "-", case .neg(let c) = y.F { return .op("+", x.F, c) }; return .op(o, x.F, y.F) }()
            return (F, [Step(label: "Splitting the integral", math: row(integral(e, n), t(" = "), integral(a, n), t(o == "+" ? " + " : " − "), integral(b, n)))] + x.steps + y.steps)
        case .op("*", let a, let b) where !a.hasUnknown: return find(b, n, depth + 1).map { r in (fraction(a).map { times($0, r.F) } ?? .op("*", a, r.F), r.steps) }
        case .op("*", let a, let b) where !b.hasUnknown: return find(.op("*", b, a), n, depth)
        case .op("/", let a, let b) where !b.hasUnknown: return find(a, n, depth + 1).map { r in (fraction(b).flatMap { Rational.one / $0 }.map { times($0, r.F) } ?? .op("/", r.F, b), r.steps) }
        default: break
        }
        return trigonometric(e, n, depth) ?? rational(e, n, depth) ?? substitution(e, n, depth) ?? radical(e, n, depth) ?? parts(e, n, depth) ?? expanded(e, n, depth) ?? old(e, n)
    }

    private static func old(_ e: Expr, _ n: String) -> Found? {
        guard let F = Algebra.integrated(e).map(Algebra.cleaned) else { return nil }
        let steps = Working.integral(e, primitive: F, name: n).filter { $0.label != "Combining the antiderivative" }
        guard !steps.isEmpty, !steps[0].label.hasPrefix("Differentiating") else { return nil }
        return (F, steps)
    }

    // One function of a line in x, whose integral is in the booklet.
    private static func isStandard(_ e: Expr) -> Bool {
        switch e {
        case .call(let f, let g): return ["sin", "cos", "exp", "sinh", "cosh", "sqrt"].contains(f) && Algebra.linear(g) != nil
        case .op("^", let a, let b):
            if !b.hasUnknown { return Algebra.linear(a) != nil && b.eval(0) != -1 }
            return !a.hasUnknown && Algebra.linear(b) != nil
        case .op("/", let a, let b): return !a.hasUnknown && Algebra.linear(b) != nil
        default: return false
        }
    }
    // What is used, and what is inside it where that is not x alone.
    private static func said(_ e: Expr, _ n: String) -> String? {
        if poly(e) != nil { return nil }
        let inside: Expr, rule: String
        switch e {
        case .call("sin", let g): (inside, rule) = (g, "∫ sin u du = −cos u + C")
        case .call("cos", let g): (inside, rule) = (g, "∫ cos u du = sin u + C")
        case .call("exp", let g), .op("^", .num(M_E), let g): (inside, rule) = (g, "∫ eᵘ du = eᵘ + C")
        case .call("sqrt", let g): (inside, rule) = (g, "∫ u^(1/2) du = (2/3)u^(3/2) + C")
        case .op("^", let g, let k) where !k.hasUnknown: (inside, rule) = (g, "∫ uⁿ du = uⁿ⁺¹/(n + 1) + C")
        case .op("^", _, let g): (inside, rule) = (g, "∫ aᵘ du = aᵘ/ln a + C")
        case .op("/", _, let g): (inside, rule) = (g, "∫ du/u = ln|u| + C")
        default: return nil
        }
        guard let (a, _) = Algebra.linear(inside), a != 1 else { return rule + "." }
        return "\(rule), with u = \(typeset(inside, n).plain), so it is divided by \(decimal(a))."
    }
    private static func rule(_ e: Expr) -> String {
        if poly(e) != nil { return "Power rule for integration" }
        switch e {
        case .call(let f, _): return f == "sqrt" ? "Power rule for integration" : f == "exp" ? "Integrating the exponential" : "Integrating the \(["sin": "sine", "cos": "cosine"][f] ?? f)"
        case .op("^", _, let b): return b.hasUnknown ? "Integrating the exponential" : "Power rule for integration"
        default: return "Logarithm rule for integration"
        }
    }

    // MARK: Sines and cosines

    private static func trigonometric(_ e: Expr, _ n: String, _ depth: Int) -> Found? {
        // sin and cos of one line in x, each to a whole power, and nothing else.
        var angle: Expr?, s = 0, c = 0, others = false, tangent = 0
        func take(_ e: Expr, _ k: Int) {
            switch e {
            case .op("*", let a, let b): take(a, k); take(b, k)
            case .op("/", let a, let b): if fraction(a) == .one { take(b, -k) } else { take(a, k); take(b, -k) }
            case .op("^", let a, .num(let p)) where p == p.rounded() && abs(p) < 9: take(a, k * Int(p))
            case .call(let f, let u) where ["sin", "cos", "tan", "sec", "csc", "cot"].contains(f) && Algebra.linear(u) != nil:
                if let angle, typeset(angle, n).plain != typeset(u, n).plain { others = true }
                angle = u
                switch f {
                case "sin": s += k
                case "cos": c += k
                case "tan": tangent += k; s += k; c -= k
                case "cot": s -= k; c += k
                case "sec": c -= k
                default: s -= k
                }
            default: others = true
            }
        }
        take(e, 1)
        if others { return products(e, n) }
        guard let u = angle, let (k, _) = Algebra.linear(u), let slope = Rational(decimal: k), let over = Rational.one / slope else { return nil }
        let S = Expr.call("sin", u), C = Expr.call("cos", u)
        func known(_ F: Expr, _ said: String, _ label: String = "Standard integral") -> Found {
            let F = times(over, F)
            return (F, [Step(label: label, math: row(integral(e, n), t(" = "), typeset(F, n), t(" + C")), note: said)])
        }
        switch (s, c) {
        case (0, -2): return known(.call("tan", u), "∫ sec²u du = tan u + C.")
        case (-2, 0): return known(.neg(.call("cot", u)), "∫ csc²u du = −cot u + C.")
        case (1, -1): return known(.neg(.call("ln", .call("abs", C))), "∫ tan u du = −ln|cos u| + C.")
        case (-1, 1): return known(.call("ln", .call("abs", S)), "∫ cot u du = ln|sin u| + C.")
        case (0, -1): return known(.call("ln", .call("abs", .op("+", .call("sec", u), .call("tan", u)))), "∫ sec u du = ln|sec u + tan u| + C.")
        case (1, -2): return known(.call("sec", u), "∫ sec u tan u du = sec u + C.")
        case (2, -2):
            let F = sum([times(over, .call("tan", u)), .neg(.unknown)])
            return (F, [Step(label: "Applying a trigonometric identity", math: row(integral(e, n), t(" = "), integral(.op("-", .op("^", .call("sec", u), .num(2)), .num(1)), n)), note: "tan²u = sec²u − 1."),
                        Step(label: "Standard integral", math: row(typeset(F, n), t(" + C")), note: "∫ sec²u du = tan u + C.")])
        default: break
        }
        guard s >= 0, c >= 0, s + c > 0 else { return nil }
        if c % 2 == 1 || s % 2 == 1 {
            // An odd power gives up one for du: cos³u = (1 − sin²u) cos u.
            let onSine = c % 2 == 1, rest = onSine ? (c - 1) / 2 : (s - 1) / 2, start = onSine ? s : c, inner = onSine ? S : C
            var p = [Rational](repeating: Rational(0)!, count: start + 2 * rest + 1)
            for j in 0...rest { p[start + 2 * j] = Rational((j % 2 == 0 ? 1 : -1) * binomial(rest, j))! }
            let scale = onSine ? over : -over
            let F = times2(p.enumerated().map { j, a in (a * Rational(1, j + 1)!)! }, inner, scale)
            var steps: [Step] = []
            if rest > 0 {
                steps.append(Step(label: "Applying a trigonometric identity", math: row(integral(e, n), t(" = "),
                                  integral(product([start > 0 ? power(inner, start) : nil, power(.op("-", .num(1), .op("^", inner, .num(2))), rest), onSine ? C : S]), n)), note: "sin²u + cos²u = 1."))
            }
            let du = times(onSine ? slope : -slope, onSine ? C : S)
            steps.append(Step(label: "Choosing the substitution", math: row(t("u = "), typeset(inner, n), t(",  du = "), typeset(du, n), t(" d\(n)"))))
            steps.append(Step(label: "Rewriting the integral in u", math: integral(made(p.map { ($0 * scale)! }), "u")))
            steps.append(Step(label: "Integrating, and substituting back", math: row(typeset(F, n), t(" + C"))))
            return (F, steps)
        }
        // Both even: by the double angle, as a polynomial in cos 2u.
        let half = Rational(1, 2)!
        var p = [Rational.one]
        func multiply(_ a: Rational, _ b: Rational) { var q = [Rational](repeating: Rational(0)!, count: p.count + 1); for (i, v) in p.enumerated() { q[i] = (q[i] + (v * a)!)!; q[i + 1] = (q[i + 1] + (v * b)!)! }; p = q }
        for _ in 0..<(s / 2) { multiply(half, -half) }
        for _ in 0..<(c / 2) { multiply(half, half) }
        let twice = Algebra.cleaned(.op("*", .num(2), u)), D = Expr.call("cos", simpler(twice))
        let turned = made(p, D)
        guard let rest = find(turned, n, depth + 1) else { return nil }
        return (rest.F, [Step(label: "Applying the double-angle identity", math: row(integral(e, n), t(" = "), integral(turned, n)),
                              note: s > 0 && c > 0 ? "sin²u = (1 − cos 2u)/2 and cos²u = (1 + cos 2u)/2." : s > 0 ? "sin²u = (1 − cos 2u)/2." : "cos²u = (1 + cos 2u)/2.")] + rest.steps)
    }
    private static func simpler(_ e: Expr) -> Expr {
        guard let p = poly(e).map(trim), p.count <= 2, p.allSatisfy({ Rational(decimal: $0) != nil }) else { return e }
        return made(p.map { Rational(decimal: $0)! })
    }
    private static func product(_ f: [Expr?]) -> Expr { let f = f.compactMap { $0 }; return f.dropFirst().reduce(f[0]) { .op("*", $0, $1) } }
    private static func times2(_ p: [Rational], _ inner: Expr, _ scale: Rational) -> Expr {
        sum(p.enumerated().filter { $0.element.top != 0 }.map { j, a in times((a * scale)!, power(inner, j + 1)) })
    }
    private static func binomial(_ n: Int, _ k: Int) -> Int { k == 0 ? 1 : binomial(n, k - 1) * (n - k + 1) / k }

    // sin ax cos bx and the like, of two angles: as a sum.
    private static func products(_ e: Expr, _ n: String) -> Found? {
        guard case .op("*", .call(let f, let a), .call(let g, let b)) = e, ["sin", "cos"].contains(f), ["sin", "cos"].contains(g),
              Algebra.linear(a) != nil, Algebra.linear(b) != nil else { return nil }
        if f == "cos", g == "sin" { return products(.op("*", .call(g, b), .call(f, a)), n) }
        let plus = simpler(.op("+", a, b)), minus = simpler(.op("-", a, b))
        let half = Rational(1, 2)!
        let (inside, said): (Expr, String) = f == "sin" && g == "cos" ? (.op("+", .call("sin", plus), .call("sin", minus)), "sin A cos B = ½(sin(A + B) + sin(A − B)).")
            : f == "cos" ? (.op("+", .call("cos", minus), .call("cos", plus)), "cos A cos B = ½(cos(A − B) + cos(A + B)).") : (.op("-", .call("cos", minus), .call("cos", plus)), "sin A sin B = ½(cos(A − B) − cos(A + B)).")
        guard let F = Algebra.integrated(inside).map(Algebra.cleaned) else { return nil }
        let G: Expr = .op("/", F, .num(2))
        return (G, [Step(label: "Writing the product as a sum", math: row(integral(e, n), t(" = "), integral(times(half, inside), n)), note: said),
                    Step(label: "Integrating each term", math: row(typeset(G, n), t(" + C")))])
    }

    // MARK: Fractions of polynomials

    private static func rational(_ e: Expr, _ n: String, _ depth: Int) -> Found? {
        guard case .op("/", let a, let b) = e, b.hasUnknown, let p0 = poly(a).map(trim), let q0 = poly(b).map(trim), q0.count >= 2, !p0.isEmpty,
              case let p1 = p0.compactMap({ Rational(decimal: $0) }), case let q1 = q0.compactMap({ Rational(decimal: $0) }), p1.count == p0.count, q1.count == q0.count else { return nil }
        var p = p1, steps: [Step] = [], whole: [Rational] = []
        let q = q1
        if p.count >= q.count {
            // Divided first: x²/(x + 1) = x − 1 + 1/(x + 1).
            whole = [Rational](repeating: Rational(0)!, count: p.count - q.count + 1)
            for i in stride(from: p.count - q.count, through: 0, by: -1) {
                guard let c = p[i + q.count - 1] / q.last! else { return nil }
                whole[i] = c
                for j in q.indices { guard let m = c * q[j], let d = p[i + j] - m else { return nil }; p[i + j] = d }
            }
            while let l = p.last, l.top == 0 { p.removeLast() }
            let left: Expr = p.isEmpty ? made(whole) : sum([made(whole), signed(p, b)])
            steps.append(Step(label: "Dividing the numerator by the denominator", math: row(typeset(e, n), t(" = "), typeset(left, n))))
        }
        let polynomial: Expr? = whole.isEmpty ? nil : sum(whole.enumerated().reversed().filter { $0.element.top != 0 }.map { k, c in times((c * Rational(1, k + 1)!)!, power(.unknown, k + 1)) })
        guard !p.isEmpty else { return polynomial.map { ($0, steps + [Step(label: "Power rule for integration", math: row(typeset($0, n), t(" + C")))]) } }
        func finish(_ F: Expr) -> Found { (polynomial.map { sum([$0, F]) } ?? F, steps) }

        // The denominator's own derivative above it: ln|q|.
        let slope = q.enumerated().dropFirst().map { ($0.element * Rational($0.offset)!)! }
        if p.count == slope.count, let k = p.last! / slope.last!, zip(p, slope).allSatisfy({ ($1 * k) == $0 }), q.count > 2 || whole.isEmpty == false {
            let F = times(k, .call("ln", .call("abs", b)))
            steps.append(Step(label: "Recognising the derivative of the denominator", math: row(integral(signed(p, b), n), t(" = "), typeset(F, n), t(" + C")), note: "∫ f′(\(n))/f(\(n)) d\(n) = ln|f(\(n))| + C."))
            return finish(F)
        }
        // Its factors: one for each fraction that is a root of it, and at most one quadratic with none.
        var rest = q, roots: [(Rational, Int)] = []
        search: while rest.count > 1 {
            let bottom = rest.reduce(1) { lcm($0, $1.bottom) }, ints = rest.map { $0.top * (bottom / $0.bottom) }
            guard ints.allSatisfy({ abs($0) < 1_000_000 }) else { return nil }
            var tried: [Rational] = [Rational(0)!]
            for u in 1...max(1, min(1000, abs(ints[0]))) where ints[0] % u == 0 { for w in 1...min(100, abs(ints.last!)) where ints.last! % w == 0 { tried += [Rational(u, w)!, Rational(-u, w)!] } }
            for r in tried {
                var v = Rational(0)!
                for c in rest.reversed() { guard let m = v * r, let x = m + c else { return nil }; v = x }
                guard v.top == 0 else { continue }
                var out: [Rational] = [], carry = Rational(0)!
                for c in rest.reversed() { carry = ((carry * r)! + c)!; out.append(carry) }
                rest = out.dropLast().reversed()
                if let i = roots.firstIndex(where: { $0.0 == r }) { roots[i].1 += 1 } else { roots.append((r, 1)) }
                continue search
            }
            break
        }
        guard rest.count == 1 || rest.count == 3, roots.count + rest.count > 2 || rest.count == 3 || (roots.first?.1 ?? 0) > 1 else { return nil }
        let lead = rest.last!
        func factor(_ r: Rational) -> Expr { r.top == 0 ? .unknown : r.top < 0 ? .op("+", .unknown, Surd(-r).expression) : .op("-", .unknown, Surd(r).expression) }
        var F: [Expr] = []
        if roots.isEmpty {
            // (αx + β)/(ax² + bx + c) with no real roots: a logarithm and an arctangent.
            guard let (G, more) = arctangent(p, q, b, n) else { return nil }
            steps += more
            return finish(G)
        }
        // A over each factor and each power of it, and (Bx + C) over the quadratic: found by equating coefficients.
        var columns: [[Rational]] = [], shapes: [(Rational, Int)?] = []
        func divide(_ by: [(Rational, Int)], _ quadratic: Bool) -> [Rational] {
            var out = [lead]
            func times(_ f: [Rational]) { var r = [Rational](repeating: Rational(0)!, count: out.count + f.count - 1); for (i, a) in out.enumerated() { for (j, b) in f.enumerated() { r[i + j] = (r[i + j] + (a * b)!)! } }; out = r }
            for (r, k) in by { for _ in 0..<k { times([-r, .one]) } }
            if quadratic { times(rest.map { ($0 / lead)! }) }
            return out
        }
        for (i, (r, k)) in roots.enumerated() { for j in 1...k {
            var left = roots; left[i].1 = k - j
            columns.append(divide(left, rest.count == 3)); shapes.append((r, j))
        } }
        if rest.count == 3 { let c = divide(roots, false); columns.append(c); columns.append([Rational(0)!] + c); shapes += [nil, nil] }
        guard let found = solve(columns, p, q.count - 1) else { return nil }
        var pieces: [Expr] = [], more: [Step] = []
        for (c, shape) in zip(found, shapes) where c.top != 0 {
            guard let (r, j) = shape else { continue }
            pieces.append(piece(c, power(factor(r), j)))
            F.append(j == 1 ? times(c, .call("ln", .call("abs", factor(r)))) : piece((-c * Rational(1, j - 1)!)!, power(factor(r), j - 1)))
        }
        if rest.count == 3 {
            var top = Array(found.suffix(2)); while let l = top.last, l.top == 0 { top.removeLast() }
            if !top.isEmpty {
                let monic = rest.map { ($0 / lead)! }, below = made(monic)
                pieces.append(signed(top, below))
                guard let (G, said) = arctangent(top, monic, below, n) else { return nil }
                F.append(G); more = said
            }
        }
        // One over a power of x, or of x + 2: nothing to split.
        if pieces.count == 1, more.isEmpty {
            steps.append(Step(label: "Applying the power rule", math: row(integral(signed(p, b), n), t(" = "), typeset(sum(F), n), t(" + C")), note: "∫ uⁿ du = uⁿ⁺¹/(n + 1) + C, for n ≠ −1."))
            return finish(sum(F))
        }
        steps.append(Step(label: "Splitting into partial fractions", math: row(typeset(signed(p, b), n), t(" = "), typeset(sum(pieces), n)), note: "The numerators are found by equating coefficients."))
        let G = sum(F)
        steps += more
        steps.append(Step(label: "Integrating each fraction", math: row(typeset(G, n), t(" + C"))))
        return finish(G)
    }
    // p over what is below, its sign in front, and any fractions in it cleared.
    private static func signed(_ p: [Rational], _ below: Expr) -> Expr {
        let negative = p.last!.top < 0, q = negative ? p.map { -$0 } : p
        let bottom = q.reduce(1) { lcm($0, $1.bottom) }
        let top = made(q.map { ($0 * Rational(bottom)!)! })
        let out = Expr.op("/", top, bottom == 1 ? below : .op("*", .num(Double(bottom)), below))
        return negative ? .neg(out) : out
    }
    private static func piece(_ c: Rational, _ below: Expr) -> Expr { signed([c], below) }

    private static func solve(_ columns: [[Rational]], _ p: [Rational], _ size: Int) -> [Rational]? {
        guard columns.count == size else { return nil }
        var m = (0..<size).map { i in columns.map { i < $0.count ? $0[i] : Rational(0)! } + [i < p.count ? p[i] : Rational(0)!] }
        for i in 0..<size {
            guard let k = (i..<size).first(where: { m[$0][i].top != 0 }) else { return nil }
            m.swapAt(i, k)
            for j in 0..<size where j != i && m[j][i].top != 0 {
                guard let f = m[j][i] / m[i][i] else { return nil }
                for c in i...size { guard let x = m[i][c] * f, let y = m[j][c] - x else { return nil }; m[j][c] = y }
            }
        }
        var out: [Rational] = []
        for i in 0..<size { guard let v = m[i][size] / m[i][i] else { return nil }; out.append(v) }
        return out
    }

    private static func arctangent(_ p: [Rational], _ q: [Rational], _ below: Expr, _ n: String) -> (Expr, [Step])? {
        guard q.count == 3, p.count <= 2, let two = Rational(2), let four = Rational(4) else { return nil }
        let (a, b, c) = (q[2], q[1], q[0]), alpha = p.count == 2 ? p[1] : Rational(0)!, beta = p[0]
        guard let bb = b * b, let ac = a * c, let ac4 = ac * four, let d = ac4 - bb, d.top > 0, let ta = a * two,
              let k = alpha / ta, let kb = k * b, let rest = beta - kb, let root = Surd(d).squareRoot else { return nil }
        var F: [Expr] = [], steps: [Step] = []
        if k.top != 0 { F.append(times(k, .call("ln", .call("abs", below)))) }
        if rest.top != 0 {
            // ∫ dx/(ax² + bx + c) = 2/√d · arctan((2ax + b)/√d), d = 4ac − b².
            guard let coefficient = (Surd(rest) * Surd(two)).flatMap({ $0 / root }) else { return nil }
            var inside: Expr
            if b.top == 0, let r = (c / a).flatMap({ Surd($0).squareRoot }) {
                inside = r == Surd(1) ? .unknown : { if let whole = r.rational, whole.isWhole { return .op("/", .unknown, r.expression) } else { return .op("*", ((Surd(1) / r) ?? r).expression, .unknown) } }()
            } else {
                inside = .op("/", made([b, ta]), root.expression)
            }
            if case .op("*", .op("/", let x, let y), .unknown) = inside { inside = .op("/", { if case .num(1) = x { .unknown } else { .op("*", x, .unknown) } }(), y) }
            let atan = Expr.call("atan", inside), negative = coefficient.value.re < 0, m = negative ? -coefficient : coefficient
            let term: Expr
            if let r = m.rational { term = times(r, atan) } else if case .op("/", let x, let y) = m.expression { term = .op("/", .op("*", x, atan), y) } else { term = .op("*", m.expression, atan) }
            F.append(negative ? .neg(term) : term)
            if b.top != 0, let h = b / ta, let hh = h * h, let ca = c / a, let left = ca - hh {
                steps.append(Step(label: "Completing the square in the denominator", math: row(typeset(below, n), t(" = "),
                    typeset(sum([times(a, .op("^", made([h, .one]), .num(2))), times((left * a)!, .num(1))]), n))))
            }
            steps.append(Step(label: k.top != 0 ? "Integrating as a logarithm and an arctangent" : "Integrating as an arctangent", math: row(integral(signed(p, below), n), t(" = "), typeset(sum(F), n), t(" + C")), note: "∫ du/(u² + k²) = arctan(u/k)/k + C."))
        }
        return (sum(F), steps)
    }

    // MARK: Substitution

    private static func substitution(_ e: Expr, _ n: String, _ depth: Int) -> Found? {
        var tried: [Expr] = []
        func gather(_ e: Expr) {
            guard e.hasUnknown else { return }
            func add(_ g: Expr) { if g.hasUnknown, !(poly(g).map { trim($0).count <= 1 } ?? false), !tried.contains(where: { typeset($0, n).plain == typeset(g, n).plain }) { if case .unknown = g { return }; tried.append(g) } }
            switch e {
            case .neg(let a): gather(a)
            case .call(_, let a): add(a); add(e); gather(a)
            case .op("^", let a, let b): if b.hasUnknown { add(b); add(e) } else { add(a) }; gather(a); gather(b)
            case .op("/", let a, let b): gather(a); add(b); gather(b)
            case .op(_, let a, let b): gather(a); gather(b)
            default: break
            }
        }
        gather(e)
        func factors(_ e: Expr, _ up: Bool) -> [(Expr, Bool)] {
            switch e {
            case .op("*", let a, let b): return factors(a, up) + factors(b, up)
            case .op("/", let a, let b): return factors(a, up) + factors(b, !up)
            case .neg(let a): return [(.neg(.num(1)), up)] + factors(a, up)
            default: return [(e, up)]
            }
        }
        for g in tried where Algebra.linear(g) == nil {
            guard let slope = Algebra.differentiated(g).map(Algebra.cleaned) else { continue }
            let name = typeset(g, n).plain
            func swap(_ e: Expr) -> Expr? {   // e in u alone; nil where x is left in it
                if typeset(e, n).plain == name { return .unknown }
                switch e {
                case .unknown: return nil
                case .neg(let a): return swap(a).map { .neg($0) }
                case .op(let o, let a, let b): return swap(a).flatMap { x in swap(b).map { .op(o, x, $0) } }
                case .call(let f, let a): return swap(a).map { .call(f, $0) }
                default: return e.hasUnknown ? nil : e
                }
            }
            var inU: [(Expr, Bool)] = [], left: [(Expr, Bool)] = []
            for (f, up) in factors(e, true) { if let w = swap(f) { inU.append((w, up)) } else { left.append((f, up)) } }
            // What is left, over du/dx, a constant or a constant times u.
            let ratios = [0.31, 0.73, 1.17, 1.61, 2.29, 0.52].map { x in left.reduce(1.0) { $1.1 ? $0 * $1.0.eval(x) : $0 / $1.0.eval(x) } / slope.eval(x) }.filter(\.isFinite)
            guard ratios.count >= 3, let c = ratios.first, ratios.allSatisfy({ abs($0 - c) <= 1e-9 * max(1, abs(c)) }),
                  let k = rational2(c) else { continue }
            func product(_ up: Bool) -> Expr? { let f = inU.filter { $0.1 == up }.map(\.0).filter { if case .num(1) = $0 { false } else { true } }; return f.isEmpty ? nil : f.dropFirst().reduce(f[0]) { .op("*", $0, $1) } }
            let top = product(true) ?? .num(1), inside: Expr = product(false).map { .op("/", top, $0) } ?? top
            guard inside.hasUnknown || !left.isEmpty, let r = find(inside, "u", depth + 1) else { continue }
            func back(_ e: Expr) -> Expr { e.substitutingUnknown(g) }
            let F = times(k, back(r.F))
            var steps = [Step(label: "Choosing the substitution", math: row(t("u = "), typeset(g, n), t(",  du = "), termMath(slope, n), t(" d\(n)"))),
                         Step(label: "Rewriting the integral in u", math: row(integral(e, n), t(" = "), integral(k == .one ? inside : times(k, inside), "u")))]
            steps += r.steps
            steps.append(Step(label: "Substituting back", math: row(typeset(Algebra.cleaned(F), n), t(" + C"))))
            return (F, steps)
        }
        return nil
    }
    private static func rational2(_ v: Double) -> Rational? {
        for q in 1...60 { let p = v * Double(q); if abs(p - p.rounded()) < 1e-8, abs(p) < 1e6 { return Rational(Int(p.rounded()), q) } }
        return nil
    }

    // √(ax + b) as u, with x wherever else: x√(x + 1), x/√(2x − 1).
    private static func radical(_ e: Expr, _ n: String, _ depth: Int) -> Found? {
        var under: Expr?, mixed = false
        func look(_ e: Expr) {
            switch e {
            case .call("sqrt", let a) where Algebra.linear(a) != nil:
                if let u = under, typeset(u, n).plain != typeset(a, n).plain { mixed = true }
                under = a
            case .call(_, let a): if a.hasUnknown { mixed = true }
            case .neg(let a): look(a)
            case .op("^", let a, let b): if b.hasUnknown { mixed = true }; look(a)
            case .op(_, let a, let b): look(a); look(b)
            default: break
            }
        }
        look(e)
        guard !mixed, let under, let (a, b) = Algebra.linear(under), let ra = Rational(decimal: a), let rb = Rational(decimal: b),
              let one = Rational.one / ra, let shift = -rb / ra else { return nil }
        let x = sum([times(one, .op("^", .unknown, .num(2))), times(shift, .num(1))])
        func swap(_ e: Expr) -> Expr {
            switch e {
            case .unknown: return x
            case .call("sqrt", _): return .unknown
            case .neg(let a): return .neg(swap(a))
            case .op(let o, let a, let b): return .op(o, swap(a), swap(b))
            default: return e
            }
        }
        let scaled = Expr.op("*", swap(e), times((one * Rational(2)!)!, .unknown))
        // Multiplied out, or as one fraction, for the rules to take.
        let inside: Expr
        if let p = poly(scaled).map(trim), p.allSatisfy({ Rational(decimal: $0) != nil || rational2($0) != nil }) { inside = made(p.map { rational2($0) ?? Rational(decimal: $0)! }) }
        else if case .op("/", let p, let q) = swap(e) {
            if case .unknown = q, let r = poly(p).map(trim), case let c = r.compactMap({ v in rational2(v * 2 * one.double) }), c.count == r.count { inside = made(c) }
            else { inside = .op("/", .op("*", p, times((one * Rational(2)!)!, .unknown)), q) }
        } else { return nil }
        guard let r = find(inside, "u", depth + 1) else { return nil }
        let root = Expr.call("sqrt", under), F = r.F.substitutingUnknown(root)
        return (F, [Step(label: "Choosing the substitution", math: row(t("u = "), typeset(root, n), t(",  \(n) = "), typeset(x, "u"), t(",  d\(n) = "), termMath(times((one * Rational(2)!)!, .unknown), "u"), t(" du"))),
                    Step(label: "Rewriting the integral in u", math: row(integral(e, n), t(" = "), integral(inside, "u")))] + r.steps
                   + [Step(label: "Substituting back", math: row(typeset(Algebra.cleaned(F), n), t(" + C")))])
    }

    // MARK: Parts

    private static func parts(_ e: Expr, _ n: String, _ depth: Int) -> Found? {
        // A logarithm or an inverse sine is differentiated, with whatever multiplies it integrated.
        func isU(_ e: Expr) -> Bool {
            switch e {
            case .call(let f, _): return ["ln", "log", "atan", "asin", "acos"].contains(f)
            case .op("^", .call("ln", _), .num(let k)): return k == k.rounded() && k > 0 && k < 5
            default: return false
            }
        }
        var u = e, dv: Expr = .num(1)
        if case .op("*", let a, let b) = e { if isU(a) { (u, dv) = (a, b) } else if isU(b) { (u, dv) = (b, a) } }
        else if case .op("/", let a, let b) = e, isU(a) { (u, dv) = (a, .op("/", .num(1), b)) }
        guard isU(u), let du = Algebra.differentiated(u).map(Algebra.cleaned), let v = (dv.hasUnknown ? find(dv, n, depth + 1)?.F : .unknown).map(Algebra.cleaned) else { return nil }
        // v du, its powers of x put together.
        let next = together(.op("*", v, du), n)
        guard let rest = find(next, n, depth + 1) else { return nil }
        let uv = Expr.op("*", v, u)
        let F: Expr = { if case .neg(let a) = rest.F { .op("+", uv, a) } else { .op("-", uv, rest.F) } }()
        return (F, [Step(label: "Integrating by parts", math: row(t("u = "), typeset(u, n), t(",  dv = "), termMath(dv, n), t(" d\(n),  du = "), termMath(du, n), t(" d\(n),  v = "), typeset(v, n)), note: "∫ u dv = uv − ∫ v du."),
                    Step(label: "Applying the formula", math: row(integral(e, n), t(" = "), typeset(Algebra.cleaned(uv), n), t(" − "), integral(next, n)))] + rest.steps
                   + [Step(label: "Putting the parts together", math: row(typeset(Algebra.cleaned(F), n), t(" + C")))])
    }

    // x²/3 · 1/x as x/3: a product as one fraction of polynomials, with what they share divided out, and
    // whatever else is in it left beside.
    private static func together(_ e: Expr, _ n: String) -> Expr {
        var top: Poly = [1], bottom: Poly = [1], others: [(Expr, Bool)] = []
        func take(_ e: Expr, _ up: Bool) {
            if let p = poly(e).map(trim), !p.isEmpty { if up { top = times(top, p) } else { bottom = times(bottom, p) }; return }
            switch e {
            case .op("*", let a, let b): take(a, up); take(b, up)
            case .op("/", let a, let b): take(a, up); take(b, !up)
            case .neg(let a): top = top.map { -$0 }; take(a, up)
            default: others.append((e, up))
            }
        }
        func times(_ a: Poly, _ b: Poly) -> Poly { var r = Poly(repeating: 0, count: a.count + b.count - 1); for (i, x) in a.enumerated() { for (j, y) in b.enumerated() { r[i + j] += x * y } }; return r }
        take(e, true)
        while top.count > 1, bottom.count > 1, top[0] == 0, bottom[0] == 0 { top.removeFirst(); bottom.removeFirst() }
        let p = top.compactMap(rational2), q = bottom.compactMap(rational2)
        guard p.count == top.count, q.count == bottom.count, !q.isEmpty else { return e }
        // Over whole numbers with nothing in common.
        let d = (p + q).reduce(1) { lcm($0, $1.bottom) }
        var a = p.map { $0.top * (d / $0.bottom) }, b = q.map { $0.top * (d / $0.bottom) }
        let g = max(1, (a + b).reduce(0) { gcd($0, abs($1)) })
        a = a.map { $0 / g }; b = b.map { $0 / g }
        if b.last! < 0 { a = a.map { -$0 }; b = b.map { -$0 } }
        let high = made(a.map { Rational($0)! }), low = made(b.map { Rational($0)! })
        var out: Expr = b == [1] ? high : .op("/", high, low)
        for (o, up) in others { out = up ? { if case .num(1) = out { o } else { .op("*", out, o) } }() : .op("/", out, o) }
        return out
    }

    // A bracket multiplied out, or a sum over one thing divided term by term.
    private static func expanded(_ e: Expr, _ n: String, _ depth: Int) -> Found? {
        func terms(_ e: Expr) -> [(Expr, Bool)] {
            switch e {
            case .op("+", let a, let b): return terms(a) + terms(b)
            case .op("-", let a, let b): return terms(a) + terms(b).map { ($0.0, !$0.1) }
            default: return [(e, true)]
            }
        }
        let made: [(Expr, Bool)]
        switch e {
        case .op("*", let a, let b) where terms(a).count > 1: made = terms(a).map { (together(.op("*", $0.0, b), n), $0.1) }
        case .op("*", let a, let b) where terms(b).count > 1: made = terms(b).map { (together(.op("*", a, $0.0), n), $0.1) }
        case .op("/", let a, let b) where terms(a).count > 1: made = terms(a).map { (together(.op("/", $0.0, b), n), $0.1) }
        case .op("^", let a, .num(2)) where terms(a).count == 2: return expanded(.op("*", a, a), n, depth)
        default: return nil
        }
        let opened = made.dropFirst().reduce(made[0].1 ? made[0].0 : .neg(made[0].0)) { .op($1.1 ? "+" : "-", $0, $1.0) }
        guard typeset(opened, n).plain != typeset(e, n).plain, let r = find(opened, n, depth + 1) else { return nil }
        return (r.F, [Step(label: "Expanding the integrand", math: row(integral(e, n), t(" = "), integral(opened, n)))] + r.steps)
    }
}
