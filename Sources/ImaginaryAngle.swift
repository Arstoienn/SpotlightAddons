import Foundation

// The sine of an angle that is not real, sin 2i: what it is in functions of real numbers, i sinh 2, and the curve it is on.
struct ImaginaryAngle {
    let name: String           // sin, cos, tan, sinh or cosh
    let call: Expr, angle: Expr   // as typed; and the angle in radians
    let z: Complex, value: Complex
    private let exact: Surd?

    private static let functions = ["sin", "cos", "tan", "sinh", "cosh"]

    // Every one of them in an expression, each once. Of one within another, only the inner: it is where the working begins.
    static func all(_ e: Expr) -> [ImaginaryAngle] {
        func look(_ e: Expr) -> [ImaginaryAngle] {
            switch e {
            case .neg(let a): return look(a)
            case .op(_, let a, let b): return look(a) + look(b)
            case .call(let f, let a):
                let inner = look(a)
                return inner.isEmpty ? ImaginaryAngle(f, a).map { [$0] } ?? [] : inner
            default: return []
            }
        }
        return look(e).reduce(into: []) { out, one in if !out.contains(where: { $0.call == one.call }) { out.append(one) } }
    }

    private init?(_ f: String, _ a: Expr) {
        name = f.replacingOccurrences(of: "°", with: "")
        (call, angle) = (.call(f, a), f.hasSuffix("°") ? .call("deg", a) : a)
        guard ImaginaryAngle.functions.contains(name), let z = ComplexValue.evaluate(angle).map(ComplexValue.snapped), z.isFinite, z.im != 0,
              let value = ComplexValue.evaluate(call).map(ComplexValue.snapped), value.isFinite else { return nil }
        (self.z, self.value) = (z, value)
        exact = Options.exact ? Surd(angle).flatMap { $0.isPresentable && ($0.value - z).modulus <= 1e-12 * max(1, z.modulus) ? $0 : nil } : nil
    }

    var isImaginary: Bool { z.re == 0 }

    // A part of the angle as it is written, π/90 where it is that, and whether that is all of it.
    private func part(_ x: Surd?, _ v: Double) -> (math: Math, whole: Bool) {
        if let x { return (typeset(x.expression, ""), true) }
        let s = ComplexValue.part(v)
        return (t(s), s.contains("/") || shownWhole(v))
    }

    // alone: nothing is done to it after, so that its value is the answer.
    func steps(alone: Bool) -> [Step] {
        let typed = typeset(call, ""), (x, y) = (part(exact?.real, z.re), part(exact?.imaginary, z.im)), sign = x.whole && y.whole ? "= " : "≈ "
        var out: [Step] = []
        // 2i°, or √−4, before anything is done with it; but not where it is only put in another order, i·π.
        func letters(_ m: Math) -> [Character] { m.plain.filter { !"·() ".contains($0) }.sorted() }
        let given = typeset(angle, ""), found = exact.map { typeset($0.expression, "") } ?? t(ComplexValue(value: z, expr: angle).text)
        if letters(given) != letters(found) {
            out.append(Step(label: given.plain.contains("°") ? "Converting the angle to radians" : "Evaluating the angle", math: row(given, t(" " + sign), found)))
        }
        func of(_ f: String, _ m: Math) -> Math { row(t(f + "("), m, t(")")) }
        let word = ["sin": "sine", "cos": "cosine", "tan": "tangent", "sinh": "hyperbolic sine", "cosh": "hyperbolic cosine"][name]!
        let by = ["sin": "sinh", "cos": "cosh", "tan": "tanh", "sinh": "sin", "cosh": "cos"][name]!, turned = ["sin", "tan", "sinh"].contains(name)
        let note = ["sin": "Here sinh y = (eʸ − e⁻ʸ)/2.", "cos": "Here cosh y = (eʸ + e⁻ʸ)/2.", "tan": "Here tanh y = sinh y/cosh y."][name]
        if isImaginary {
            out.append(Step(label: "Expressing the \(word) of an imaginary angle with a real function", math: t("\(name)(iy) = \(turned ? "i " : "")\(by)(y)"), note: note))
            out.append(Step(label: "Substituting the value of y", math: row(typed, t(" \(sign)\(turned ? "i " : "")"), of(by, y.math))))
        } else {
            let identity: String, line: Math
            switch name {
            case "sin": (identity, line) = ("sin(x)cosh(y) + i cos(x)sinh(y)", row(of("sin", x.math), of("cosh", y.math), t(" + i "), of("cos", x.math), of("sinh", y.math)))
            case "cos": (identity, line) = ("cos(x)cosh(y) − i sin(x)sinh(y)", row(of("cos", x.math), of("cosh", y.math), t(" − i "), of("sin", x.math), of("sinh", y.math)))
            case "sinh": (identity, line) = ("sinh(x)cos(y) + i cosh(x)sin(y)", row(of("sinh", x.math), of("cos", y.math), t(" + i "), of("cosh", x.math), of("sin", y.math)))
            case "cosh": (identity, line) = ("cosh(x)cos(y) + i sinh(x)sin(y)", row(of("cosh", x.math), of("cos", y.math), t(" + i "), of("sinh", x.math), of("sin", y.math)))
            default:
                let (p, q) = (part(exact.flatMap { $0.real * Surd(2) }, 2 * z.re).math, part(exact.flatMap { $0.imaginary * Surd(2) }, 2 * z.im).math)
                identity = ""
                line = .fraction(row(of("sin", p), t(" + i "), of("sinh", q)), row(of("cos", p), t(" + "), of("cosh", q)))
            }
            let rule = name == "tan" ? row(t("tan(x + iy) = "), .fraction(t("sin(2x) + i sinh(2y)"), t("cos(2x) + cosh(2y)"))) : t("\(name)(x + iy) = \(identity)")
            out.append(Step(label: "Separating the real and imaginary parts of the \(word)", math: rule))
            out.append(Step(label: "Substituting the values of x and y", math: row(typed, t(" " + sign), line)))
        }
        let answer = ComplexValue(value: value, expr: call)
        out.append(Step(label: "Evaluating", math: alone ? t(answer.signed) : row(typed, t(" " + answer.signed))))
        return out
    }

    // The working of an expression with one in it, or as many as three.
    static func steps(_ e: Expr) -> [Step]? {
        let found = all(e)
        guard (1...3).contains(found.count), let whole = ComplexValue.evaluate(e), whole.isFinite else { return nil }
        if found.count == 1, found[0].call == e { return found[0].steps(alone: true) }
        return found.flatMap { $0.steps(alone: false) } + [Step(label: "Substituting into the expression", math: t(ComplexValue(value: ComplexValue.snapped(whole), expr: e).signed))]
    }

    // Against the imaginary part of the angle, what is asked for is a curve: y = sinh x, with the point on it. Of an angle
    // with a real part too there is none, and the number itself is on its diagram.
    static func graph(_ e: Expr) -> Graph? {
        let found = all(e)
        guard (1...3).contains(found.count), let name = found.first?.name, found.allSatisfy({ $0.isImaginary && $0.name == name }) else { return nil }
        let (by, f): (String, (Double) -> Double) = switch name {
        case "sin": ("sinh", { sinh($0) })
        case "cos": ("cosh", { cosh($0) })
        case "tan": ("tanh", { tanh($0) })
        case "sinh": ("sin", { sin($0) })
        default: ("cos", { cos($0) })
        }
        let xs = found.map(\.z.im), ys = xs.map(f), far = xs.map(abs).max()!, high = ys.map(abs).max()!
        guard far < 1e6, high < 1e4 else { return nil }
        var g = Graph(xName: "x", yName: "y", curves: [Graph.Curve(shape: .function(f), label: t("y = \(by) x"))], points: zip(xs, ys).map { CGPoint(x: $0, y: $1) })
        let waves = ["sinh", "cosh"].contains(name), wide = max(waves ? 2 * .pi : 3, far * 1.25), tall = name == "tan" || waves ? 1.7 : max(4, high * 1.3)
        // Of one far along, the turn it is in, and not all those before it.
        g.frame = (waves && far > 4 * .pi ? (xs.min()! - .pi * 1.2)...(xs.max()! + .pi * 1.2) : -wide...wide, (name == "cos" ? -tall * 0.15 : -tall)...tall)
        g.titles = ("y / rad", "\(by) y")   // as they are named in the working
        return g
    }
}
