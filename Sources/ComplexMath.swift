import Foundation

// Arithmetic with i: (1+2i)(3−i), i², e^(iπ), |3+4i|, and a root of a negative number inside a
// larger sum. Taken only when i stands by itself in the sum, or a real answer is not to be had.
struct Complex: Equatable {
    var re: Double, im: Double
    init(_ re: Double, _ im: Double = 0) { (self.re, self.im) = (re, im) }

    static func + (a: Complex, b: Complex) -> Complex { Complex(a.re + b.re, a.im + b.im) }
    static func - (a: Complex, b: Complex) -> Complex { Complex(a.re - b.re + 0, a.im - b.im + 0) }
    static func * (a: Complex, b: Complex) -> Complex { Complex(a.re * b.re - a.im * b.im, a.re * b.im + a.im * b.re) }
    static func / (a: Complex, b: Complex) -> Complex {
        let d = b.re * b.re + b.im * b.im, size = max(abs(b.re), abs(b.im))
        // Its square more or less than can be held: divided by its size first, and by what is left of it after.
        if d.isInfinite || d < 1e-290, size.isFinite, size > 0, size != 1 {
            let c = a / Complex(b.re / size, b.im / size)
            return Complex(c.re / size, c.im / size)
        }
        return Complex((a.re * b.re + a.im * b.im) / d, (a.im * b.re - a.re * b.im) / d)
    }
    var modulus: Double { hypot(re, im) }
    var argument: Double { atan2(im, re) }
    var isFinite: Bool { re.isFinite && im.isFinite }

    static func exp(_ z: Complex) -> Complex { Complex(Foundation.exp(z.re) * cos(z.im), Foundation.exp(z.re) * sin(z.im)) }
    static func log(_ z: Complex) -> Complex { Complex(Foundation.log(z.modulus), z.argument) }
    static func pow(_ a: Complex, _ b: Complex) -> Complex {
        if a.re == 0, a.im == 0 {
            if b.re == 0 && b.im == 0 { return Complex(1) }
            return b.im == 0 && b.re > 0 ? Complex(0) : Complex(.nan, .nan)
        }
        // A whole power is repeated multiplication, which is exact where the polar form is not.
        if b.im == 0, b.re == b.re.rounded(), abs(b.re) <= 64 {
            var r = Complex(1)
            for _ in 0..<Int(abs(b.re)) { r = r * a }
            return b.re < 0 ? Complex(1) / r : r
        }
        return exp(b * log(a))
    }
    static func sqrt(_ z: Complex) -> Complex {
        if z.re == 0 && z.im == 0 { return Complex(0) }
        let m = z.modulus
        // Halve before adding to avoid overflow; derive the small component by division to
        // avoid subtracting nearly equal magnitudes. The real component is non-negative.
        let large = (m / 2 + abs(z.re) / 2).squareRoot()
        if z.re >= 0 { return Complex(large, z.im / (2 * large)) }
        return Complex(abs(z.im) / (2 * large), z.im < 0 ? -large : large)
    }

    // arcsin z = −i ln(iz + √(1 − z²)), so that arcsin 2 is π/2 − 1.31696i. It is odd, and is taken of whichever of z and
    // −z has the two added and not all but cancelling.
    static func asin(_ z: Complex) -> Complex {
        if z.im == 0, abs(z.re) <= 1 { return Complex(Foundation.asin(z.re)) }
        if z.im > 0 || z.im == 0 && z.re < 0 { let w = asin(Complex(0 - z.re, 0 - z.im)); return Complex(0 - w.re, 0 - w.im) }
        let turned = Complex(0 - z.im, z.re)
        // Of a z so large that 1 is nothing beside its square, which may be more than can be held, √(1 − z²) is iz.
        let w = z.modulus > 1e9 ? log(turned) + Complex(M_LN2) : log(turned + sqrt(Complex(1) - z * z))
        return Complex(w.im, 0 - w.re)
    }
    static func acos(_ z: Complex) -> Complex {
        z.im == 0 && abs(z.re) <= 1 ? Complex(Foundation.acos(z.re)) : Complex(.pi / 2) - asin(z)
    }
    // arctan z = (i/2)(ln(1 − iz) − ln(1 + iz)); of i and −i there is none.
    static func atan(_ z: Complex) -> Complex {
        if z.im == 0 { return Complex(Foundation.atan(z.re)) }
        let w = log(Complex(1 + z.im, 0 - z.re)) - log(Complex(1 - z.im, z.re))
        return Complex(0 - w.im / 2, w.re / 2)
    }
}

struct ComplexValue {
    var value: Complex
    var expr: Expr

    // Whether the input is for this: i stands alone in it, and nothing else is a letter.
    static func parse(_ typed: String, force: Bool = false) -> ComplexValue? {
        // As they are written by hand: mod z, Re z, and z = 3 + 4i, which asks after z.
        var input = typed.replacingOccurrences(of: "^\\s*[zw]\\s*=(?=.*i)", with: "", options: .regularExpression)
        for (name, ours) in [("modulus|mod", "abs"), ("argument", "arg"), ("re", "real"), ("im", "imag")] {
            input = input.replacingOccurrences(of: "(?<![a-z])(?:\(name))\\s*\\((?!.*,)", with: ours + "(", options: [.regularExpression, .caseInsensitive])
        }
        guard Options.arithmetic, !input.contains("="), !input.contains(",") else { return nil }
        guard var tokens = try? Parser.tokenize(input), !tokens.isEmpty else { return nil }
        let hasI = tokens.contains(.letter("i"))
        let hasCis = tokens.contains(.function("cis"))
        guard hasI || hasCis || force else { return nil }
        tokens = tokens.map { $0 == .letter("e") ? .constant(M_E) : $0 }
        guard !tokens.contains(where: { if case .letter(let s) = $0 { s != "i" } else { false } }),
              !tokens.contains(where: { if case .named = $0 { true } else { false } }) || true else { return nil }
        var state = Parser.State(tokens: tokens, unknown: "", bound: hasI ? ["i"] : [])
        guard let expr = try? state.expression(), state.at == tokens.count, !expr.hasUnknown else { return nil }
        // At least a digit or an operator: i alone, or ii, is no sum.
        guard input.contains(where: { $0.isNumber || "+-*/^()".contains($0) }) else { return nil }
        guard let z = evaluate(expr), z.isFinite else { return nil }
        // Nothing complex in it, and a real answer: the ordinary path has it.
        if !hasI, !hasCis, abs(z.im) < 1e-12 { return nil }
        return ComplexValue(value: snapped(z), expr: expr)
    }

    // What has no real value. An angle that is complex is measured in radians, whatever the settings measure angles in.
    static func of(_ expr: Expr) -> ComplexValue? {
        var e = expr
        if case .call(let f, let a) = expr, f.hasSuffix("°"), Angle.givesAngle(f) != nil { e = .call(String(f.dropLast()), a) }
        return evaluate(e).flatMap { $0.isFinite ? ComplexValue(value: snapped($0), expr: expr) : nil }
    }

    // The working of arcsin 2: by the logarithm that it is, a step to each operation.
    static func inverseSteps(_ expr: Expr) -> [Step]? {
        guard case .call(let called, let a) = expr, Angle.givesAngle(called) != nil, let z = evaluate(a), let found = of(expr), found.value.im != 0 else { return nil }
        let name = called.replacingOccurrences(of: "°", with: "")
        func written(_ z: Complex) -> String { ComplexValue(value: snapped(z), expr: .num(0)).text }
        func bracketed(_ z: Complex) -> String { let s = written(z); return s.contains(" ") || s.hasPrefix("−") ? "(\(s))" : s }
        let i = Complex(0, 1), one = Complex(1), function = name == "asin" ? "sine" : "cosine"
        let last = Step(label: "Multiplying out", math: t("≈ " + written(found.value)), note: "A complex angle is measured in radians.")
        if name == "atan" {
            let (p, q) = (one - i * z, one + i * z)
            return [Step(label: "Writing the arctangent with logarithms", math: row(t("arctan z = "), .fraction(t("i"), t("2")), t("(ln(1 − iz) − ln(1 + iz))")), note: nil),
                    Step(label: "Substituting z = \(written(z))", math: row(t("= "), .fraction(t("i"), t("2")), t("(ln \(bracketed(p)) − ln \(bracketed(q)))"))),
                    Step(label: "Taking the logarithms", math: row(t("= "), .fraction(t("i"), t("2")), t("(\(written(Complex.log(p))) − \(bracketed(Complex.log(q))))"))), last]
        }
        // The square root is added to iz, or where the two all but cancel, as for z = −2, divided into 1 with iz taken from
        // it, which is the same. Of a z whose square is too large to be held, the root is iz itself, or −iz.
        let adds = z.im < 0 || z.im == 0 && z.re > 0, under = one - z * z
        let root = z.modulus > 1e9 ? (adds ? i * z : Complex(0) - i * z) : Complex.sqrt(under)
        let sum = adds ? i * z + root : one / (root - i * z), log = Complex.log(sum), half = name == "acos"
        let inside = under.isFinite ? written(under) : "1 − \(written(z).contains("×") || z.im != 0 || z.re < 0 ? "(\(written(z)))" : written(z))²"
        // What is small beside the rest of it, and not what is small in itself: of 5×10⁻¹⁴i nothing is to be dropped.
        func clean(_ x: Double) -> Double { abs(x) < 1e-12 * sum.modulus ? 0 : x }
        let (re, im) = (clean(sum.re), clean(sum.im)), tiny = [re == 0 ? nil : decimal(re), im == 0 ? nil : decimal(im) + "i"].compactMap { $0 }
        let added = sum.modulus < 1e-6 ? tiny.joined(separator: " + ").replacingOccurrences(of: "+ −", with: "− ") : ComplexValue(value: Complex(re, im), expr: .num(0)).text
        func whole(_ s: Math) -> Math { half ? row(t("= "), .fraction(t("π"), t("2")), t(" + i"), s) : row(t("= −i"), s) }
        return [Step(label: half ? "Writing the arccosine with a logarithm" : "Writing the arcsine as a logarithm",
                     math: half ? row(t("arccos z = "), .fraction(t("π"), t("2")), t(" + i ln(iz + "), .root(t("1 − z²")), t(")")) : row(t("arcsin z = −i ln(iz + "), .root(t("1 − z²")), t(")")),
                     note: z.im == 0 ? "No real angle has a \(function) of \(written(z)), since a \(function) lies from −1 to 1. The logarithm gives a complex one." : nil),
                Step(label: "Substituting z = \(written(z))", math: whole(row(t(" ln(\(written(i * z)) + "), .root(t(inside)), t(")")))),
                Step(label: "Adding the square root", math: whole(t(" ln \(added.contains(" ") || added.hasPrefix("−") ? "(\(added))" : added)"))),
                Step(label: "Taking the logarithm", math: whole(t("(\(written(log)))"))), last]
    }

    static func snapped(_ z: Complex) -> Complex {
        func s(_ x: Double) -> Double {
            if abs(x) < 1e-12 { return 0 }
            let r = x.rounded()
            return abs(x - r) <= 1e-12 * max(1, abs(x)) ? r : x
        }
        return Complex(s(z.re), s(z.im))
    }

    static func evaluate(_ e: Expr) -> Complex? {
        switch e {
        case .num(let v), .constant(_, let v): return Complex(v)
        case .index(let k): return k == "i" ? Complex(0, 1) : nil
        case .unknown, .sum, .apply: return nil
        case .neg(let a): return evaluate(a).map { Complex(0 - $0.re, 0 - $0.im) }
        case .op(let o, let a, let b):
            guard let x = evaluate(a), let y = evaluate(b) else { return nil }
            switch o {
            case "+": return x + y
            case "-": return x - y
            case "*": return x * y
            case "/": return y.re == 0 && y.im == 0 ? nil : x / y
            case "^": return Complex.pow(x, y)
            default: return nil
            }
        case .call(let f, let a):
            guard let z = evaluate(a) else { return nil }
            // sin° takes degrees and asin° gives them, as for a real number (Functions.apply).
            if f.utf8.last == 0xB0, f.hasSuffix("°") {
                let name = String(f.dropLast()), unit = Complex(.pi / 180)
                if Angle.functions.contains(name) { return evaluate(.call(name, .op("*", a, .num(.pi / 180)))) }
                return evaluate(.call(name, a)).map { $0 / unit }
            }
            switch f {
            case "asin": return Complex.asin(z)
            case "acos": return Complex.acos(z)
            case "atan": return z.re == 0 && abs(z.im) == 1 ? nil : Complex.atan(z)
            case "sqrt": return Complex.sqrt(z)
            case "exp": return Complex.exp(z)
            case "cis": return Complex.exp(Complex(0, 1) * z)
            case "ln": return z.re == 0 && z.im == 0 ? nil : Complex.log(z)
            case "log": return z.re == 0 && z.im == 0 ? nil : Complex.log(z) / Complex(Foundation.log(10))
            case "abs": return Complex(z.modulus)
            case "conj": return Complex(z.re, -z.im)
            case "arg": return Complex(z.argument)
            case "real": return Complex(z.re)
            case "imag": return Complex(z.im)
            case "sin": return Complex(sin(z.re) * cosh(z.im), cos(z.re) * sinh(z.im))
            case "cos": return Complex(cos(z.re) * cosh(z.im), -sin(z.re) * sinh(z.im))
            case "sinh": return Complex(sinh(z.re) * cos(z.im), cosh(z.re) * sin(z.im))
            case "cosh": return Complex(cosh(z.re) * cos(z.im), sinh(z.re) * sin(z.im))
            case "tan":
                guard let s = evaluate(.call("sin", a)), let c = evaluate(.call("cos", a)) else { return nil }
                return s / c
            case "deg": return Complex(z.re * .pi / 180, z.im * .pi / 180)
            case "rad": return z
            default: return nil
            }
        }
    }

    static func part(_ x: Double) -> String {
        if x == 0 { return "0" }
        if Options.exact, abs(x) < 1e7, let (p, q) = rational(x), q <= 1000, abs(Double(p) / Double(q) - x) <= 1e-12 * max(1, abs(x)) {
            return fraction(p, q)
        }
        return decimal(x)
    }

    // a + bi, with 1 and nothing before an i left out.
    var text: String {
        let z = value
        let (r, i) = (Self.part(z.re), Self.part(z.im))
        if z.im == 0 { return r }
        let magnitude = i.hasPrefix("−") ? String(i.dropFirst()) : i
        var imaginary = (magnitude == "1" ? "" : magnitude) + "i"
        // 5/2 i is written 5i/2.
        if let slash = magnitude.firstIndex(of: "/") {
            let top = String(magnitude[..<slash]), bottom = String(magnitude[magnitude.index(after: slash)...])
            imaginary = (top == "1" ? "i" : "\(top)i") + "/" + bottom
        }
        if z.re == 0 { return (i.hasPrefix("−") ? "−" : "") + imaginary }
        return "\(r) \(i.hasPrefix("−") ? "−" : "+") \(imaginary)"
    }

    // Its exact value (Surd.swift), where it has one short enough to be an answer.
    var surd: Surd? {
        guard Options.exact, ExactWorking.applies(expr), let s = Surd(expr), s.isPresentable else { return nil }
        return (s.value - value).modulus <= 1e-9 * max(1, value.modulus) ? s : nil
    }
    // −0.353553 + 0.612372i.
    private var decimals: String {
        let i = (abs(value.im) == 1 ? "" : decimal(abs(value.im))) + "i"
        if value.im == 0 { return decimal(value.re) }
        return value.re == 0 ? (value.im < 0 ? "−" : "") + i : "\(decimal(value.re)) \(value.im < 0 ? "−" : "+") \(i)"
    }
    // Only fractions in it: written as it always was, −1/5 + 2i/5.
    private var isRational: Bool { surd?.terms.keys.allSatisfy { $0.root == 1 && $0.symbols.isEmpty } ?? true }

    // |z| = √2/2, arg = 2π/3, or in decimals where they are not so simple.
    private var polar: String {
        let m = surd?.modulus.flatMap { $0.isPresentable ? "|z| = " + typeset($0.expression, "").plain : nil } ?? "|z| = \(decimal(value.modulus))"
        let a = surd?.argument.map { "arg z = " + typeset($0.expression, "").plain } ?? "arg z = \(decimal(value.argument)) rad"
        return m + ", " + a
    }

    var solution: Solution {
        let z = value
        if let surd, !isRational { return Solution(exact: "= " + typeset(surd.expression, "").plain, approx: z.im == 0 ? "≈ " + decimals : polar) }
        return Solution(exact: signed, approx: z.im == 0 ? nil : polar)
    }
    // Cut short, it is not equal to it: ≈ 62.7697i.
    var signed: String { (text.contains(".") && !(shownWhole(value.re) && shownWhole(value.im)) ? "≈ " : "= ") + text }

    var details: Details {
        var d = Details(name: "", equation: typeset(expr, ""), steps: [], solutions: [t(signed)], note: nil, f: { _ in .nan }, roots: [])
        if let surd, let (steps, _) = ExactWorking.steps(expr) {
            d.steps = steps
            let line = typeset(surd.expression, "")
            d.solutions = [row(t("= "), line)] + (isRational ? [] : [t("≈ " + decimals)])
        } else {
            d.steps += ComplexValue.inverseSteps(expr) ?? ImaginaryAngle.steps(expr) ?? [Step(label: "Evaluating with i² = −1", math: t(signed))]
        }
        if value.im != 0 {
            d.steps.append(Step(label: "Finding the modulus and the argument", math: t(polar),
                                note: "The modulus is the distance from the origin, and the argument the angle from the positive real axis."))
            d.solutions.append(t(polar))
        }
        d.argand = Argand(self)
        d.graph = ImaginaryAngle.graph(expr)
        return d
    }

    // A real result as a number to full precision; a complex one as a + bi, its parts to twelve figures.
    var copyText: String {
        func figure(_ x: Double) -> String { String(format: "%.12g", x) }
        if value.im == 0 { return figure(value.re) }
        if value.re == 0 { return figure(value.im) + "i" }
        return figure(value.re) + (value.im < 0 ? "-" : "+") + figure(abs(value.im)) + "i"
    }
    var values: [Double] { value.im == 0 ? [value.re] : [] }
}
