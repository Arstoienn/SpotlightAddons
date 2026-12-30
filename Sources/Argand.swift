import Foundation

// A complex number on the plane of Re and Im: how far it is from nought, its modulus, and which way, its argument.
struct Argand {
    struct Point {
        let z: Complex
        let name: Math             // 3 + 4i
        let re: Math, im: Math, modulus: Math, argument: Math
        let sum: String?           // √(3² + 4²), where that is worth saying
    }
    var points: [Point]
    var asked: [String]            // abs, arg, real, imag or conj; none where it is the number itself that was worked out

    // Of what has one of those taken of it, |3+4i| + 2; and otherwise of the answer, where that is not real.
    init?(_ v: ComplexValue) {
        var inner: [Expr] = [], asked: [String] = []
        func look(_ e: Expr) {
            switch e {
            case .neg(let a): look(a)
            case .op(_, let a, let b): look(a); look(b)
            case .call(let f, let a) where ["abs", "arg", "real", "imag", "conj"].contains(f):
                if !inner.contains(where: { String(describing: $0) == String(describing: a) }) { inner.append(a) }
                if !asked.contains(f) { asked.append(f) }
            case .call(_, let a): look(a)
            default: break
            }
        }
        look(v.expr)
        if inner.isEmpty { guard v.value.im != 0 else { return nil }; inner = [v.expr] }
        let found = inner.compactMap { e in ComplexValue.evaluate(e).flatMap { z in z.isFinite && z.modulus > 1e-9 && z.modulus < 1e9 ? ComplexValue(value: ComplexValue.snapped(z), expr: e) : nil } }
        guard found.count == inner.count, (1...3).contains(found.count) else { return nil }
        points = found.map(Point.init)
        if asked == ["conj"], let z = found.first, z.value.im != 0 { points.append(Point(ComplexValue(value: Complex(z.value.re, -z.value.im), expr: .call("conj", z.expr)))) }
        self.asked = asked
    }

    var isConjugate: Bool { asked == ["conj"] && points.count == 2 }

    var caption: String {
        if isConjugate { return "The conjugate of \(points[0].name.plain) is \(points[1].name.plain), its reflection in the real axis. The modulus is unchanged, and the argument changes sign." }
        guard points.count == 1, let p = points.first else { return "The points are " + points.map { "\($0.name.plain), with modulus \($0.modulus.plain) and argument \($0.argument.plain)" }.joined(separator: "; ") + "." }
        let degrees = degreesText(p.z.argument * 180 / .pi)
        let modulus = "The modulus is the distance from the origin, \(p.sum.map { $0 + " = " } ?? "")\(p.modulus.plain)."
        let argument = "The argument is the angle from the positive real axis, \(p.argument.plain) rad, or \(degrees)."
        let said = ["abs": modulus, "arg": argument, "real": "The real part is the horizontal coordinate, \(p.re.plain).", "imag": "The imaginary part is the vertical coordinate, \(p.im.plain)."]
        let wanted = asked.compactMap { said[$0] }
        return (wanted.isEmpty ? [modulus, argument] : wanted).joined(separator: " ")
    }
}

extension Argand.Point {
    init(_ v: ComplexValue) {
        z = v.value
        let s = v.surd
        func exact(_ x: Surd?, _ value: Double) -> Math { x.flatMap { $0.isPresentable ? typeset($0.expression, "") : nil } ?? t(ComplexValue.part(value)) }
        name = s.map { typeset($0.expression, "") } ?? t(v.text)
        (re, im) = (exact(s?.real, z.re), exact(s?.imaginary, z.im))
        modulus = exact(s?.modulus, z.modulus)
        argument = exact(s?.argument, z.argument)
        let whole = [z.re, z.im].allSatisfy { $0 == $0.rounded() && $0 != 0 && abs($0) < 1000 }
        func squared(_ x: Double) -> String { x < 0 ? "(\(decimal(x)))²" : "\(decimal(x))²" }
        sum = whole ? "√(\(squared(z.re)) + \(squared(z.im)))" : nil
    }
}
