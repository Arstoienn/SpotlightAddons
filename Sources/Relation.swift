import Foundation

// A curve to draw: y = x², f(x) = sin x, x² + y² = 5. One equation whose only letters are x and y, or
// a function written with its name, f(x) = …, is a relation between the two coordinates, and there is
// nothing to solve for: it is drawn, and what can be said of its shape is said. A straight line has its
// gradient and intercept, a parabola its vertex, a circle its centre and radius, an ellipse or hyperbola
// its centre; any curve has where it crosses the axes, and a function its turning points. Letters other
// than x and y make it a formula, v = u + at, which is turned round instead (Rearrangement), unless the
// one letter is an angle and nothing else, sin(θ) = x, r = 2 cos(θ): that is drawn too, the angle across.
struct Relation {
    enum Form {
        case function(Expr, zero: String)        // y = f(x), and the equation f(x) = 0 in the words typed, for the solver
        case implicit(Expr, Expr)                // left = right, both in x and y
    }

    let form: Form
    let name: String       // y, or f in f(x) = …
    let variable: String   // x, or t in f(t) = …
    var equation: Math     // as it is printed
    var named = false      // written with its name and variable, f(x) = …
    var ofAngle = false    // in an angle, as sin(θ) = x: its axes are known by its own letters
    var restriction: Restriction? = nil   // y = x sin x, −3 ≤ x ≤ 3: only that part of the curve is the relation

    // The part of the x-axis a function is wanted on, each end open or closed.
    struct Restriction {
        var lower: (value: Double, closed: Bool)?
        var upper: (value: Double, closed: Bool)?
        var name: String

        func contains(_ x: Double) -> Bool {
            if let (lo, closed) = lower, closed ? x < lo - 1e-12 * max(1, abs(lo)) : x <= lo { return false }
            if let (hi, closed) = upper, closed ? x > hi + 1e-12 * max(1, abs(hi)) : x >= hi { return false }
            return true
        }
        // Where to look for what the curve does: its own bounds, and 50 either side where it has none.
        func window(_ fallback: ClosedRange<Double>) -> ClosedRange<Double> {
            let lo = lower?.value ?? fallback.lowerBound, hi = upper?.value ?? fallback.upperBound
            return lo <= hi ? lo...hi : fallback
        }
        var text: String {
            switch (lower, upper) {
            case (let lo?, let hi?): return "\(decimal(lo.value)) \(lo.closed ? "≤" : "<") \(name) \(hi.closed ? "≤" : "<") \(decimal(hi.value))"
            case (let lo?, nil): return "\(name) \(lo.closed ? "≥" : ">") \(decimal(lo.value))"
            case (nil, let hi?): return "\(name) \(hi.closed ? "≤" : "<") \(decimal(hi.value))"
            default: return ""
            }
        }
    }

    // y = x sin x, {−3 ≤ x ≤ 3}: a function with the range of x it is wanted on, after a comma and in braces or
    // not, or after for / where / on. Only a function of x, with the range on its own variable.
    static func restricted(_ input: String) -> Relation? {
        let parts = LinearSystem.parts(input)
        guard parts.count == 2, parts[0].filter({ $0 == "=" }).count == 1 else { return nil }
        var clause = parts[1]
        // Braces arrive as brackets, the way they are read for LaTeX.
        if let first = clause.first, let last = clause.last, ["{}", "()"].contains(String([first, last])) { clause = String(clause.dropFirst().dropLast()) }
        clause = clause.replacingOccurrences(of: "^\\s*(?:for|where|when|on|if|domain)\\s+", with: "", options: [.regularExpression, .caseInsensitive])
        guard let range = Domain.bounds(clause), !range.degrees, range.lower != nil || range.upper != nil,
              var relation = parse(parts[0]), case .function = relation.form, relation.variable == range.name else { return nil }
        relation.restriction = Restriction(lower: range.lower.map { ($0.value, $0.closed) }, upper: range.upper.map { ($0.value, $0.closed) }, name: range.name)
        relation.equation = row(relation.equation, t(",   " + relation.restriction!.text))
        return relation
    }

    // MARK: - Reading

    static func parse(_ input: String) -> Relation? {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard text.filter({ $0 == "=" }).count == 1, !text.contains(","), !text.contains("?") else { return nil }
        let sides = text.split(separator: "=", omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: .whitespaces) }
        guard sides.count == 2, !sides[0].isEmpty, !sides[1].isEmpty else { return nil }

        // f(x) = …: a name of one letter, its variable another, θ as well as x, and nothing on the right but the variable.
        if let m = sides[0].range(of: "^[A-Za-z]\\s*\\(\\s*[^()\\s]+\\s*\\)$", options: .regularExpression), m == sides[0].startIndex..<sides[0].endIndex,
           let variable = letter(sides[0].drop { $0 != "(" }.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)) {
            let name = String(sides[0].first!)
            guard name != variable, letters(sides[1]) == [variable], let f = expression(sides[1], unknown: variable, bound: []) else { return nil }
            return Relation(form: .function(f, zero: sides[1] + " = 0"), name: name, variable: variable,
                            equation: row(t("\(name)(\(variable)) = "), typeset(f, variable)), named: true)
        }
        guard let left = letters(sides[0]), let right = letters(sides[1]) else { return nil }
        guard left.union(right) == ["x", "y"] else { return angular(sides, left, right) }
        // y = …, with no y on the right, or the same the other way round: y as a function of x.
        for (value, other, its) in [(sides[0], sides[1], right), (sides[1], sides[0], left)] where value == "y" && its == ["x"] {
            guard let f = expression(other, unknown: "x", bound: []) else { continue }
            let typed = value == sides[0] ? row(t("y = "), typeset(f, "x")) : row(typeset(f, "x"), t(" = y"))
            return Relation(form: .function(f, zero: other + " = 0"), name: "y", variable: "x", equation: typed)
        }
        guard let l = expression(sides[0], unknown: "", bound: ["x", "y"]), let r = expression(sides[1], unknown: "", bound: ["x", "y"]) else { return nil }
        return Relation(form: .implicit(l, r), name: "y", variable: "x", equation: row(typeset(l, ""), t(" = "), typeset(r, "")))
    }

    // sin x by itself: y = sin x. A polynomial, x² + 1, is not drawn unless y is written;
    // of a letter other than x, only an angle is, sin θ. A run of letters with no function in
    // it, as xx, is no expression, and a function's name run on into a letter but x or θ, as tank, is a word.
    static func alone(_ input: String) -> Relation? {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !text.contains(where: { "=<>≤≥≠,?".contains($0) }), let tokens = try? Parser.tokenize(text),
              let its = letters(text), its.count == 1, let name = its.first, name != "i", Roles.constants(among: its).isEmpty,
              tokens.contains(where: { if case .letter(name) = $0 { false } else { true } }), !runOn(text),
              let f = expression(text, unknown: name, bound: []), f.hasUnknown else { return nil }
        if case .call("deg", _) = f { return nil }   // x deg, an angle and not yet a sine of one
        if case .call("rad", _) = f { return nil }
        guard poly(f) == nil, name == "x" || onlyAngle(f) else { return nil }
        let up = name == "y" ? "x" : "y"
        return Relation(form: .function(f, zero: "(\(text)) = 0"), name: up, variable: name, equation: row(t("\(up) = "), typeset(f, name)), ofAngle: name != "x")
    }

    // Whether a function's name runs on into a letter, but x or a Greek one by name.
    static func runOn(_ input: String) -> Bool {
        let greek = Greek.names.keys.joined(separator: "|")
        let names = Functions.names.filter { $0.allSatisfy(\.isLetter) }.joined(separator: "|")
        return input.range(of: "(sin|cos|tan|sec|csc|cot)(?!h)(?!x)(?!\(greek))(?!\(names))[A-Za-z]", options: .regularExpression) != nil
    }

    // sin(θ) = x, r = 2 cos(θ) + 1, csc(t) = x/2: a letter by itself on one side, in the first degree,
    // and on the other a letter that is only ever an angle, inside sin, cos and tan. Such an angle is
    // told from the letters of a formula, and the other letter is a function of it. A letter that is
    // a constant, or e or i, is neither.
    private static func angular(_ sides: [String], _ left: Set<String>, _ right: Set<String>) -> Relation? {
        guard left.count == 1, right.count == 1, left != right, let l = left.first, let r = right.first,
              Roles.constants(among: [l, r]).isEmpty, l != "i", r != "i" else { return nil }
        for (angle, side, value, other) in [(r, sides[1], l, sides[0]), (l, sides[0], r, sides[1])] {
            guard let f = expression(side, unknown: angle, bound: []), onlyAngle(f),
                  let v = expression(other, unknown: value, bound: []), let p = poly(v).map(trim), p.count == 2 else { continue }
            let equation = side == sides[1] ? row(typeset(v, value), t(" = "), typeset(f, angle)) : row(typeset(f, angle), t(" = "), typeset(v, value))
            var whole = f
            if p[0] != 0 { whole = .op("-", whole, .num(p[0])) }
            if p[1] != 1 { whole = .op("/", whole, .num(p[1])) }
            let zero = side + " = " + (p[0] == 0 ? "0" : String(format: "%.12g", p[0]))
            return Relation(form: .function(whole, zero: zero), name: value, variable: angle, equation: equation, ofAngle: true)
        }
        return nil
    }

    // Whether the unknown stands only inside sin, cos and tan (csc, sec and cot being one over them), and there at all.
    private static func onlyAngle(_ e: Expr) -> Bool {
        func outside(_ e: Expr) -> Bool {
            switch e {
            case .unknown: return true
            case .num, .constant, .index: return false
            case .neg(let a): return outside(a)
            case .op(_, let a, let b): return outside(a) || outside(b)
            case .call(let f, let a): return Angle.functions.contains(f.replacingOccurrences(of: "°", with: "")) ? false : outside(a)
            case .apply(_, let args): return args.contains(where: outside)
            case .sum: return e.hasUnknown
            }
        }
        return e.hasUnknown && !outside(e)
    }

    // Whether it has a sine of something but a multiple of the unknown, and a number: sin(x²) has no
    // end of zeros, closer and closer, and all of them are not looked for while typing.
    private static func quickens(_ e: Expr) -> Bool {
        switch e {
        case .call(let f, let a):
            if Angle.functions.contains(f.replacingOccurrences(of: "°", with: "")), a.hasUnknown, poly(a).map(trim)?.count != 2 { return true }
            return quickens(a)
        case .neg(let a): return quickens(a)
        case .op(_, let a, let b): return quickens(a) || quickens(b)
        case .apply(_, let args): return args.contains(where: quickens)
        default: return false
        }
    }

    // Whether its sines are of degrees, and so a turn 360 across and not 2π.
    private static func inDegrees(_ e: Expr) -> Bool {
        switch e {
        case .call(let f, let a): return f.hasSuffix("°") || inDegrees(a)
        case .neg(let a): return inDegrees(a)
        case .op(_, let a, let b): return inDegrees(a) || inDegrees(b)
        case .apply(_, let args): return args.contains(where: inDegrees)
        default: return false
        }
    }

    // The one letter that a text is, θ where it is typed theta; nil where it is anything else.
    private static func letter(_ text: String) -> String? {
        guard let tokens = try? Parser.tokenize(text), tokens.count == 1, case .letter(let l) = tokens[0], l.count == 1, l != "e", l != "i" else { return nil }
        return l
    }

    // The letters of a side, e left out as Euler's number; nil where it cannot be read.
    private static func letters(_ side: String) -> Set<String>? {
        guard let tokens = try? Parser.tokenize(side) else { return nil }
        return Set(tokens.compactMap { if case .letter(let l) = $0 { l } else { nil } }).subtracting(["e"])
    }

    private static func expression(_ side: String, unknown: String, bound: [String]) -> Expr? {
        guard var tokens = try? Parser.tokenize(side) else { return nil }
        tokens = tokens.map { $0 == .letter("e") ? .constant(M_E) : $0 }
        var p = Parser.State(tokens: tokens, unknown: unknown, constants: [], bound: bound)
        guard let e = try? p.expression(), p.at == tokens.count else { return nil }
        return e
    }

    // MARK: - The curve

    // Where it is zero: g(x, y) = left − right.
    var g: (Double, Double) -> Double {
        switch form {
        case .function(let f, _): return { [restriction] x, y in restriction?.contains(x) == false ? .nan : y - f.eval(x) }
        case .implicit(let l, let r): return { x, y in l.eval(0, ["x": x, "y": y]) - r.eval(0, ["x": x, "y": y]) }
        }
    }

    // A function's own value, where it is one.
    var f: ((Double) -> Double)? {
        if case .function(let e, _) = form { return { [restriction] x in restriction?.contains(x) == false ? .nan : e.eval(x) } }
        return nil
    }

    // What kind of curve it is, read from the equation: for a function, its polynomial's degree; for
    // any equation of at most the second degree in x and y, the conic it is.
    enum Shape {
        case line(gradient: Double, intercept: Double)
        case vertical(Double)
        case parabola(vertex: (Double, Double), upwards: Bool)
        case sideways(vertex: (Double, Double), rightwards: Bool)   // x = ay² + by + c
        case circle(centre: (Double, Double), radius: Double)
        case ellipse(centre: (Double, Double), semiAxes: (Double, Double)?)
        case hyperbola(centre: (Double, Double))
        case curve
    }

    var shape: Shape {
        if case .function(let e, _) = form {
            guard let p = poly(e).map(trim) else { return .curve }
            if p.count == 2 { return .line(gradient: p[1], intercept: p[0]) }
            if p.count == 3 {
                let h = -p[1] / (2 * p[2])
                return .parabola(vertex: (h, p[0] + p[1] * h + p[2] * h * h), upwards: p[2] > 0)
            }
            return .curve
        }
        guard let fitted = Relation.conic(g) else { return .curve }
        // Noise from the fit taken off, so that a centre at the origin is at the origin.
        let snapped = [fitted.a, fitted.b, fitted.c, fitted.d, fitted.e, fitted.f].map(Relation.tidy)
        let c = (a: snapped[0], b: snapped[1], c: snapped[2], d: snapped[3], e: snapped[4], f: snapped[5])
        let scale = [c.a, c.b, c.c, c.d, c.e, c.f].map(abs).max() ?? 1, tiny = 1e-9 * max(scale, 1)
        if abs(c.a) < tiny, abs(c.b) < tiny, abs(c.c) < tiny {
            if abs(c.e) > tiny { return .line(gradient: -c.d / c.e, intercept: -c.f / c.e) }
            return abs(c.d) > tiny ? .vertical(-c.f / c.d) : .curve
        }
        let discriminant = c.b * c.b - 4 * c.a * c.c
        if abs(discriminant) < tiny {
            // y = ax² + bx + c turned about: y in the square only, or x in the square only.
            if abs(c.c) < tiny, abs(c.e) > tiny {
                let (a, b, k) = (-c.a / c.e, -c.d / c.e, -c.f / c.e), h = -b / (2 * a)
                return .parabola(vertex: (Relation.tidy(h), Relation.tidy(k + b * h + a * h * h)), upwards: a > 0)
            }
            if abs(c.a) < tiny, abs(c.d) > tiny {
                let (a, b, k) = (-c.c / c.d, -c.e / c.d, -c.f / c.d), h = -b / (2 * a)
                return .sideways(vertex: (Relation.tidy(k + b * h + a * h * h), Relation.tidy(h)), rightwards: a > 0)
            }
            return .curve
        }
        // The centre, where both partial derivatives are zero.
        let det = 4 * c.a * c.c - c.b * c.b
        let centre = (Relation.tidy((c.b * c.e - 2 * c.c * c.d) / det), Relation.tidy((c.b * c.d - 2 * c.a * c.e) / det))
        if abs(c.b) < tiny, abs(c.a - c.c) < tiny {
            let r2 = centre.0 * centre.0 + centre.1 * centre.1 - c.f / c.a
            return r2 > tiny ? .circle(centre: centre, radius: Relation.tidy(r2.squareRoot())) : .curve
        }
        if discriminant < 0 {
            // a(x − h)² + c(y − k)² = K, its axes along the axes: the half-lengths of those axes.
            let k = -(c.a * centre.0 * centre.0 + c.b * centre.0 * centre.1 + c.c * centre.1 * centre.1 + c.d * centre.0 + c.e * centre.1 + c.f)
            let axes = abs(c.b) < tiny && k / c.a > 0 && k / c.c > 0 ? (Relation.tidy((k / c.a).squareRoot()), Relation.tidy((k / c.c).squareRoot())) : nil
            return .ellipse(centre: centre, semiAxes: axes)
        }
        return .hyperbola(centre: centre)
    }

    // g as ax² + bxy + cy² + dx + ey + f, where it is that exactly: fitted at a dozen points and checked at others.
    static func conic(_ g: (Double, Double) -> Double) -> (a: Double, b: Double, c: Double, d: Double, e: Double, f: Double)? {
        func terms(_ x: Double, _ y: Double) -> [Double] { [x * x, x * y, y * y, x, y, 1] }
        let fit: [(Double, Double)] = [(0, 0), (1, 0), (0, 1), (-1, 0), (0, -1), (1, 1), (2, -1), (-1, 2), (1.5, 0.5), (-2, -1.5), (0.7, -2.2), (3, 1)]
        // The normal equations of the least squares fit.
        var m = [[Double]](repeating: [Double](repeating: 0, count: 7), count: 6)
        for (x, y) in fit {
            let v = g(x, y), row = terms(x, y)
            guard v.isFinite else { return nil }
            for i in 0..<6 {
                for j in 0..<6 { m[i][j] += row[i] * row[j] }
                m[i][6] += row[i] * v
            }
        }
        for col in 0..<6 {
            guard let pivot = (col..<6).max(by: { abs(m[$0][col]) < abs(m[$1][col]) }), abs(m[pivot][col]) > 1e-12 else { return nil }
            m.swapAt(col, pivot)
            for r in 0..<6 where r != col {
                let k = m[r][col] / m[col][col]
                for j in col..<7 { m[r][j] -= k * m[col][j] }
            }
        }
        let c = (0..<6).map { m[$0][6] / m[$0][$0] }
        for (x, y) in [(0.3, 0.9), (-1.7, 0.4), (2.5, -3.1), (-0.6, -0.8), (4, 2)] {
            let v = g(x, y), fitted = zip(terms(x, y), c).map(*).reduce(0, +)
            guard v.isFinite, abs(v - fitted) <= 1e-7 * max(1, abs(v)) else { return nil }
        }
        return (c[0], c[1], c[2], c[3], c[4], c[5])
    }

    // MARK: - Where it crosses the axes, and turns

    // Zeros of h on the range: each change of sign, closed in on, and each point where it only
    // touches zero, as x² does.
    static func zeros(_ h: (Double) -> Double, in range: ClosedRange<Double> = -50...50, steps: Int = 4000) -> [Double] {
        var found: [Double] = []
        let dx = (range.upperBound - range.lowerBound) / Double(steps)
        var x0 = range.lowerBound, y0 = h(x0), level = 0
        for i in 1...steps {
            let x1 = range.lowerBound + Double(i) * dx, y1 = h(x1)
            defer { (x0, y0) = (x1, y1) }
            guard y0.isFinite, y1.isFinite else { continue }
            // Nought for a tenth of the way together, as x³ over a number too large to hold is: it lies along the axis,
            // and has no points on it to name. Each of thousands was worked on for seconds.
            level = y0 == 0 ? level + 1 : 0
            if level > steps / 10 { return [] }
            if y0 == 0 { found.append(x0); continue }
            guard (y0 < 0) != (y1 < 0), y1 != 0 else { continue }
            // Not across a jump, as 1/x is at 0.
            guard abs(y0) + abs(y1) < 1e3 * max(1, dx * 100) else { continue }
            var (a, b, ya) = (x0, x1, y0)
            for _ in 0..<80 {
                let mid = (a + b) / 2
                if mid == a || mid == b { break }   // no number is left between them
                let ym = h(mid)
                if (ym < 0) == (ya < 0) { (a, ya) = (mid, ym) } else { b = mid }
            }
            // A zero, and not a jump from one side of zero to the other, as csc x makes at π.
            let x = (a + b) / 2, y = h(x)
            guard y.isFinite, abs(y) <= 1e-6 * max(1, abs(y0) + abs(y1)) else { continue }
            found.append(x)
        }
        // Touching zero without crossing: a minimum of |h| that is zero.
        for i in 1..<steps {
            let x = range.lowerBound + Double(i) * dx
            let (l, m, r) = (abs(h(x - dx)), abs(h(x)), abs(h(x + dx)))
            guard m.isFinite, m <= l, m <= r, m < 1e-6 else { continue }
            let refined = refineMinimum({ abs(h($0)) }, x - dx, x + dx)
            if abs(h(refined)) < 1e-10, !found.contains(where: { abs($0 - refined) < dx }) { found.append(refined) }
        }
        return found.map(tidy).sorted().reduce(into: []) { out, x in if out.last.map({ abs($0 - x) > 1e-7 }) ?? true { out.append(x) } }
    }

    // Where the function turns, each a minimum or a maximum, on the part of it in view. most: how many of them are any
    // use, one more than which is enough to know that there are too many: sin 212x turns thousands of times.
    static func turningPoints(_ f: (Double) -> Double, in range: ClosedRange<Double> = -20...20, where counts: (Double) -> Bool = { _ in true }, most: Int) -> [(x: Double, y: Double, minimum: Bool)] {
        let steps = 4000, dx = (range.upperBound - range.lowerBound) / Double(steps)
        var out: [(x: Double, y: Double, minimum: Bool)] = []
        for i in 1..<steps {
            let x = range.lowerBound + Double(i) * dx
            let (l, m, r) = (f(x - dx), f(x), f(x + dx))
            // Not where it runs off to infinity, as 1/x does at 0, which can look like a dip.
            guard l.isFinite, m.isFinite, r.isFinite, max(abs(l), abs(m), abs(r)) < 1e6 else { continue }
            let minimum = m < l && m <= r, maximum = m > l && m >= r
            guard minimum || maximum else { continue }
            let at = tidy(refineMinimum({ minimum ? f($0) : -f($0) }, x - dx, x + dx)), y = f(at)
            guard y.isFinite, abs(y - m) <= abs(l - m) + abs(r - m) + 1e-9 else { continue }
            guard counts(at) else { continue }
            out.append((at, tidy(y), minimum))
            if out.count > most { break }
        }
        return out
    }

    private static func refineMinimum(_ h: (Double) -> Double, _ lo: Double, _ hi: Double) -> Double {
        var (a, b) = (lo, hi)
        let ratio = (5.0.squareRoot() - 1) / 2
        for _ in 0..<100 {
            let c = b - ratio * (b - a), d = a + ratio * (b - a), before = (a, b)
            if h(c) < h(d) { b = d } else { a = c }
            if (a, b) == before { break }   // as near as numbers go
        }
        return (a + b) / 2
    }

    // Rounding noise taken off: 1.9999999999 is 2, and 1e-13 is 0; anything else is left as it is.
    static func tidy(_ x: Double) -> Double {
        if abs(x) < 1e-9 { return 0 }
        return abs(x - x.rounded()) < 1e-9 * max(1, abs(x)) ? x.rounded() : x
    }

    // MARK: - The card and the working

    // Exactly where that is sure: 3/2, 1 + √2, and π/2 or 2π, a multiple of π being the x-intercept of a sine.
    static func value(_ x: Double) -> Math {
        if x != 0, let (p, q) = rational(x / Double.pi, upTo: 12), abs(p) <= 48, abs(Double(p) / Double(q) * Double.pi - x) < 1e-10 {
            let top = abs(p) == 1 ? "π" : "\(abs(p))π"
            return t((p < 0 ? "−" : "") + (q == 1 ? top : top + "/\(q)"))
        }
        return closedForm(x)
    }
    private static func point(_ p: (Double, Double)) -> Math { row(t("("), value(p.0), t(", "), value(p.1), t(")")) }
    private static func list(_ xs: [Double]) -> Math {
        var parts: [Math] = []
        for (i, x) in xs.enumerated() { if i > 0 { parts.append(t(", ")) }; parts.append(value(x)) }
        return .row(parts)
    }

    // The nearest of them to zero, in order, with … where there are more: a periodic curve meets an axis without end.
    private static func nearest(_ xs: [Double], _ count: Int) -> [Double] { Array(xs.sorted { (abs($0), $0) < (abs($1), $1) }.prefix(count)).sorted() }
    private static func shortened(_ xs: [Double]) -> Math {
        xs.count <= 7 ? list(xs) : row(t("…, "), list(nearest(xs, 7)), t(", …"))
    }

    // Zeros of an angle, each once: one the curve only touches is found to fewer figures, and from
    // both sides. It is the twelfth part of π, or the whole degrees, beside it where that is as near to zero.
    private static func settled(_ roots: [Double], _ f: (Double, [String: Double]) -> Double) -> [Double] {
        roots.map { x in
            for part in [Double.pi / 12, 1] {
                let y = (x / part).rounded() * part
                if abs(y - x) < 1e-5, abs(f(y, [:])) <= max(abs(f(x, [:])), 1e-12) { return y }
            }
            return x
        }.sorted().reduce(into: []) { out, x in if out.last.map({ abs($0 - x) > 1e-6 }) ?? true { out.append(x) } }
    }

    // The names of the two axes in what is said: x and y, but for an angle its own letters.
    private var across: String {
        if case .function(let e, _) = form, ofAngle || (named && Relation.onlyAngle(e)) { return variable }
        return "x"
    }
    private var up: String { ofAngle ? name : "y" }

    // The x-intercepts: for a function, the solutions of f(x) = 0 as the solver gives them, exactly;
    // otherwise where the curve meets y = 0.
    private var xIntercepts: (shown: Math?, values: [Double]) {
        let found = xCrossings
        // Along a stretch of the axis, as floor x lies from 0 to 1, there are no points to name.
        let flat = zip(found.values, found.values.dropFirst()).contains { a, b in
            [0.21, 0.5, 0.83].allSatisfy { abs(g(a + (b - a) * $0, 0)) < 1e-300 }
        }
        return flat ? (nil, []) : found
    }
    private var xCrossings: (shown: Math?, values: [Double]) {
        // On a range, the zeros in it and no others, found over the range itself.
        if let restriction {
            let found = Relation.zeros({ self.g($0, 0) }, in: restriction.window(-50...50)).filter(restriction.contains)
            return (found.isEmpty ? nil : row(t("\(variable) = "), Relation.shortened(found)), found)
        }
        if case .function(let e, let zero) = form, variable == "x" || Relation.onlyAngle(e), !Relation.quickens(e), let d = Solver.details(zero, real: true), d.name == variable, !d.solutions.isEmpty,
           !d.solutions.contains(where: { $0.plain.contains("No") || $0.plain.contains("ℝ") }) {
            let values = d.roots.isEmpty ? Relation.zeros({ self.g($0, 0) }) : Relation.onlyAngle(e) ? Relation.settled(d.roots, e.eval) : d.roots
            // Where the solver could only approximate, the values found, exactly where they can be: −√3, not ≈ −1.73205.
            if d.solutions.contains(where: { $0.plain.contains("≈") }), !values.isEmpty {
                return (row(t("\(variable) = "), Relation.shortened(values)), values)
            }
            return (.row(d.solutions.enumerated().flatMap { i, s in i == 0 ? [s] : [t(";  "), s] }), values)
        }
        let values = Relation.zeros({ self.g($0, 0) })
        return (values.isEmpty ? nil : row(t("\(variable) = "), Relation.shortened(values)), values)
    }

    private var yIntercepts: [Double] {
        if let f { let y = f(0); return y.isFinite ? [Relation.tidy(y)] : [] }
        return Relation.zeros({ self.g(0, $0) })
    }

    // The card's line: what the curve is.
    var headline: String {
        let plain = unrestrictedHeadline
        return restriction.map { plain + ", for \($0.text)" } ?? plain
    }

    private var unrestrictedHeadline: String {
        switch shape {
        case .line(let m, let c): return "Straight line with gradient \(Relation.value(m).plain) and y-intercept \(Relation.value(c).plain)"
        case .vertical(let a): return "Vertical line x = \(Relation.value(a).plain)"
        case .parabola(let v, let up): return "Parabola with vertex \(Relation.point(v).plain), opening \(up ? "upwards" : "downwards")"
        case .circle(let c, let r): return "Circle with centre \(Relation.point(c).plain) and radius \(Relation.value(r).plain)"
        case .sideways(let v, let right): return "Parabola with vertex \(Relation.point(v).plain), opening to the \(right ? "right" : "left")"
        case .ellipse(let c, let axes):
            guard let axes else { return "Ellipse centred at \(Relation.point(c).plain)" }
            return "Ellipse centred at \(Relation.point(c).plain), with semi-axes \(Relation.value(axes.0).plain) and \(Relation.value(axes.1).plain)"
        case .hyperbola(let c): return "Hyperbola centred at \(Relation.point(c).plain)"
        case .curve:
            guard let f else { return "Curve in x and y" }
            // A curve is told by its turning points, where it has a few, and otherwise by where it meets the y-axis.
            let turns = turns(f, most: 2)
            if (1...2).contains(turns.count) {
                let said = turns.map { ($0.minimum ? "minimum" : "maximum", Relation.point(($0.x, $0.y)).plain) }
                let whole = "Curve with " + said.map { "a \($0.0) at \($0.1)" }.joined(separator: " and "), bare = said.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
                // As much as is read at a glance: the points themselves under it, where they are long (turnsBeneath).
                if whole.count <= 48 { return whole }
                if bare.count <= 42 { return bare.prefix(1).uppercased() + bare.dropFirst() }
                return turns.count == 2 && turns[0].minimum == turns[1].minimum ? "Curve with two \(turns[0].minimum ? "minima" : "maxima")" : "Curve with " + said.map { "a \($0.0)" }.joined(separator: " and ")
            }
            let y = f(0)
            return y.isFinite ? "Curve through \(Relation.point((0, Relation.tidy(y))).plain)" : "Curve not meeting the \(up)-axis"
        }
    }

    // Of a curve that is y in terms of x, over all of it.
    private var asymptotes: Asymptotes? {
        guard restriction == nil, across == "x", up == "y", case .curve = shape, case .function(let e, _) = form, let f else { return nil }
        let found = Asymptotes(e, f)
        return found.isEmpty && found.holes.isEmpty ? nil : found
    }

    // The turning points, each where the derivative is zero to the last figure, so that 1 − √2 can be told for what it is.
    // More than most of them, and they are not all here.
    private func turns(_ f: @escaping (Double) -> Double, most: Int) -> [(x: Double, y: Double, minimum: Bool)] {
        let found = Relation.turningPoints(f, in: restriction?.window(-20...20) ?? -20...20, where: { restriction?.contains($0) ?? true }, most: most)
        guard case .function(let e, _) = form, let slope = Algebra.differentiated(e).map(Algebra.cleaned) else { return found.map { ($0.x, $0.y, $0.minimum) } }
        return found.map { p in
            var (a, b) = (p.x - 1e-4, p.x + 1e-4)
            let (sa, sb) = (slope.eval(a), slope.eval(b))
            guard sa.isFinite, sb.isFinite, (sa < 0) != (sb < 0) else { return (p.x, p.y, p.minimum) }
            for _ in 0..<70 { let c = (a + b) / 2; if c == a || c == b { break }; if (slope.eval(c) < 0) == (sa < 0) { a = c } else { b = c } }
            let x = Relation.tidy((a + b) / 2), y = f(x)
            return y.isFinite ? (x, Relation.tidy(y), p.minimum) : (p.x, p.y, p.minimum)
        }
    }

    var solution: Solution {
        var facts: [String] = []
        let xs = xIntercepts.values, ys = yIntercepts, headline = headline
        // The turning points not said above, to three places; exactly in the working.
        if case .curve = shape, let f, headline.hasPrefix("Curve with"), !headline.contains("(") {
            func short(_ v: Double) -> String { abs(v) >= 0.01 && abs(v) < 1e5 ? decimal((v * 1000).rounded() / 1000) : decimal(v) }
            facts.append(turns(f, most: 2).map { "\($0.minimum ? "minimum" : "maximum") (\(short($0.x)), \(short($0.y)))" }.joined(separator: ", "))
        }
        if !xs.isEmpty, xs.count <= 4 { facts.append("\(across)-intercept\(xs.count == 1 ? "" : "s") " + Relation.list(xs).plain) }
        if !ys.isEmpty, ys.count <= 4 { facts.append("\(up)-intercept\(ys.count == 1 ? "" : "s") " + Relation.list(ys).plain) }
        if case .circle(_, let r) = shape, abs(r - r.rounded()) > 1e-9 { facts.insert("radius ≈ " + decimal(r), at: 0) }
        return Solution(exact: headline, approx: facts.isEmpty ? nil : facts.joined(separator: "; "))
    }

    var details: Details {
        var steps: [Step] = [], features: [Math] = [], marks: [CGPoint] = []
        let x = variable, label = named ? "\(name)(\(x))" : name

        if let restriction {
            steps.append(Step(label: "Restricting the domain", math: t(restriction.text), note: "Only the part of the curve with \(restriction.text) is drawn."))
            // A closed end belongs to the curve, and is marked where the curve stops.
            for end in [restriction.lower, restriction.upper] {
                guard let (at, closed) = end, closed, let y = f?(at), y.isFinite else { continue }
                features.append(row(t("Endpoint: "), Relation.point((at, Relation.tidy(y)))))
                marks.append(CGPoint(x: at, y: Relation.tidy(y)))
            }
        }

        switch shape {
        case .line(let m, let c):
            steps.append(Step(label: "Writing it as y = mx + c", math: row(t("y = "), Relation.value(m), t(x), t(" + "), Relation.value(c)),
                              note: "The gradient is m and the y-intercept is c."))
            features.append(row(t("Gradient: "), Relation.value(m)))
        case .parabola(let v, let up):
            steps.append(Step(label: "Locating the vertex", math: row(t("x = "), Relation.value(v.0), t(",  y = "), Relation.value(v.1)),
                              note: "The vertex lies where the gradient is zero."))
            features.append(row(t(up ? "Minimum (vertex): " : "Maximum (vertex): "), Relation.point(v)))
            marks.append(CGPoint(x: v.0, y: v.1))
        case .circle(let c, let r):
            let square: (String, Double) -> Math = { letter, k in
                k == 0 ? row(t(letter), .power(t(""), t("2"))) : row(t("("), t(letter), t(k > 0 ? " − " : " + "), Relation.value(abs(k)), t(")"), .power(t(""), t("2")))
            }
            steps.append(Step(label: "Completing the square", math: row(square("x", c.0), t(" + "), square("y", c.1), t(" = "), Relation.value(r * r)),
                              note: "This is (x − a)² + (y − b)² = r², a circle with centre (a, b) and radius r."))
            features.append(row(t("Centre: "), Relation.point(c)))
            features.append(row(t("Radius: "), Relation.value(r)))
            marks.append(CGPoint(x: c.0, y: c.1))
        case .sideways(let v, _):
            features.append(row(t("Vertex: "), Relation.point(v)))
            marks.append(CGPoint(x: v.0, y: v.1))
        case .ellipse(let c, let axes):
            features.append(row(t("Centre: "), Relation.point(c)))
            if let axes { features.append(row(t("Semi-axes: "), Relation.value(axes.0), t(" along x, "), Relation.value(axes.1), t(" along y"))) }
            marks.append(CGPoint(x: c.0, y: c.1))
        case .hyperbola(let c):
            features.append(row(t("Centre: "), Relation.point(c)))
        default: break
        }

        let (shownX, xs) = xIntercepts
        if let shownX, !xs.isEmpty || f == nil {
            steps.append(Step(label: "Finding the \(across)-intercepts", math: shownX, note: "These are the points where \(label) = 0."))
            features.append(row(t("\(across)-intercept\(xs.count == 1 ? "" : "s"): "), Relation.shortened(xs)))
            marks += Relation.nearest(xs, 8).map { CGPoint(x: $0, y: 0) }
        }
        let ys = yIntercepts
        if !ys.isEmpty {
            steps.append(Step(label: "Finding the \(up)-intercept\(ys.count == 1 ? "" : "s")",
                              math: named ? row(t("\(name)(0) = "), Relation.list(ys)) : row(t(f != nil ? "\(x) = 0:  \(name) = " : "y = "), Relation.shortened(ys)),
                              note: "These are the points where \(across) = 0."))
            features.append(row(t("\(up)-intercept\(ys.count == 1 ? "" : "s"): "), Relation.shortened(ys)))
            marks += Relation.nearest(ys, 8).map { CGPoint(x: 0, y: $0) }
        }
        let asymptotes = asymptotes
        if let asymptotes { steps += asymptotes.steps(x) }
        if let f, case .curve = shape {
            let turns = turns(f, most: 6)
            if !turns.isEmpty, turns.count <= 6 {
                let shown: [Math] = turns.enumerated().flatMap { i, p -> [Math] in
                    (i == 0 ? [] : [t(";  ")]) + [Relation.point((p.x, p.y)), t(p.minimum ? " minimum" : " maximum")]
                }
                steps.append(Step(label: "Locating the turning points", math: .row(shown),
                                  note: "These are where the gradient is zero and changes sign, for \(restriction?.text ?? "−20 ≤ \(x) ≤ 20")."))
                for p in turns {
                    features.append(row(t(p.minimum ? "Local minimum: " : "Local maximum: "), Relation.point((p.x, p.y))))
                    marks.append(CGPoint(x: p.x, y: p.y))
                }
            }
        }

        if let asymptotes { features += asymptotes.features(x) }

        // One mark for a point reached twice, as the origin is both intercepts of y = x².
        var points: [CGPoint] = []
        for p in marks where !points.contains(where: { hypot($0.x - p.x, $0.y - p.y) < 1e-9 }) { points.append(p) }
        let curve: Graph.Curve
        if let f {
            curve = Graph.Curve(shape: .function(f), label: equation)
        } else if case .vertical(let a) = shape {
            curve = Graph.Curve(shape: .vertical(a), label: equation)
        } else {
            curve = Graph.Curve(shape: .implicit(g), label: equation)
        }
        var d = Details(name: x, equation: equation, steps: steps, solutions: features.isEmpty ? [t(headline)] : features,
                        note: nil, f: f ?? { _ in .nan }, roots: [])
        d.title = "Features"
        d.graph = Graph(xName: x, yName: label, curves: [curve] + (asymptotes?.curves(x) ?? []), points: points.filter { abs($0.x) < 1e6 && abs($0.y) < 1e6 })
        // Named where they are not x and y: x may be up, in sin(θ) = x.
        if across != "x" || up != "y" { d.graph?.titles = (across, label) }
        // A curve that turns opens on its turning points and intercepts, with room round them, and not
        // on the far larger values it reaches beside them: y = x³ − 3x between −4 and 4, not −40 and 40.
        if f != nil, case .curve = shape, points.count >= 2, let lowY = points.map(\.y).min(), let highY = points.map(\.y).max(), highY - lowY > 1e-9 {
            let lowX = points.map(\.x).min()!, highX = points.map(\.x).max()!
            let padX = max(1, 0.4 * (highX - lowX)), padY = max(1, 0.6 * (highY - lowY))
            d.graph?.frame = ((Double(lowX) - padX)...(Double(highX) + padX), (Double(lowY) - padY)...(Double(highY) + padY))
        }
        // With asymptotes, on more of it either way, for the curve to be seen nearing them.
        if let asymptotes, !asymptotes.isEmpty {
            let across = points.map { Double($0.x) } + asymptotes.upright, low = across.min() ?? 0, high = across.max() ?? 0
            let reach = max(5, 0.8 * (high - low)), (a, b) = (low - reach, high + reach)
            var heights = points.map { Double($0.y) }
            if let f { heights += [a, b, a + reach / 2, b - reach / 2].map(f).filter { $0.isFinite && abs($0) < 60 } }
            heights += asymptotes.lines.flatMap { l in [l.side == "x → ∞" ? l.c : l.m * a + l.c, l.side == "x → −∞" ? l.c : l.m * b + l.c] }
            if let least = heights.min(), let most = heights.max() {
                let pad = max(1.5, 0.15 * (most - least)); d.graph?.frame = (a...b, (least - pad)...(most + pad))
            }
        }
        // A range with both its ends: the graph opens on it, as tall as the curve is over it.
        if let restriction, let f, let lo = restriction.lower?.value, let hi = restriction.upper?.value, hi > lo {
            let values = (0...400).map { f(lo + (hi - lo) * Double($0) / 400) }.filter(\.isFinite)
            if let low = values.min(), let high = values.max() {
                let padX = 0.15 * (hi - lo), padY = high - low > 1e-9 ? 0.2 * (high - low) : 1
                d.graph?.frame = ((lo - padX)...(hi + padX), (low - padY)...(high + padY))
            }
        }
        // One with nothing marked on it, as csc x, opens on a turn either side, as tall as most of the curve.
        if d.graph?.frame == nil, points.count < 2, let f, case .function(let e, _) = form, Relation.onlyAngle(e) {
            let turn = Relation.inDegrees(e) ? 360 : 2 * Double.pi
            let values = (0...400).map { f(-turn + turn * Double($0) / 200) }.filter(\.isFinite).sorted()
            if values.count > 100 {
                let low = values[values.count / 12], high = values[values.count * 11 / 12], pad = high - low > 1e-9 ? 0.2 * (high - low) : 1
                d.graph?.frame = ((-turn)...turn, (low - pad)...(high + pad))
            }
        }
        return d
    }

    // Copying gives the curve's equation, as it was understood.
    var copyText: String { equation.plain }
}
