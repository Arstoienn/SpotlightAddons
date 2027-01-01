import CoreGraphics
import Foundation

// What is drawn beside the value of a sine, a cosine or a tangent: for the angles whose values are known exactly,
// π/4 or 75°, the unit circle with the angle on it; for any other, sin(1/2), the curve with the point on it. One of another,
// 2 sin(tan 4), has the curve of the whole, y = 2 sin(tan x), with the point where x is 4.

struct UnitCircle {
    struct Mark {
        let angle: Double          // in radians, as typed: −π/6 is that, and not 11π/6
        let name: Math             // as it is measured, π/4 or 45°
        let part: Rational         // of π
        let x: Math, y: Math       // the point there, exactly
        var asked: [String]        // what was asked of this one: sin, cos, tan …, or asin where it was found
    }
    var marks: [Mark]
    var inDegrees: Bool

    // What there is to see, for one angle; and the point of each, for more.
    var caption: String {
        guard marks.count == 1, let m = marks.first else {
            return "The points on the circle are " + marks.map { "(\($0.x.plain), \($0.y.plain)) at \($0.name.plain)" }.joined(separator: ", ") + "."
        }
        let point = "At \(m.name.plain), the point on the circle is (\(m.x.plain), \(m.y.plain)). "
        return point + m.asked.map { f in
            switch f {
            case "sin": return "Its vertical coordinate, \(m.y.plain), is the sine."
            case "cos": return "Its horizontal coordinate, \(m.x.plain), is the cosine."
            case "tan":
                guard let t = tangent(m) else { return "The radius is parallel to the line x = 1 and never meets it, so the tangent is undefined." }
                return "The radius, extended, meets the line x = 1 at a height of \(t.plain), which is the tangent."
            case "sec": return "The secant is the reciprocal of its horizontal coordinate, the cosine."
            case "csc": return "The cosecant is the reciprocal of its vertical coordinate, the sine."
            case "cot": return "The cotangent is its horizontal coordinate divided by its vertical one."
            case "asin": return "It is the angle from \(inDegrees ? "−90° to 90°" : "−π/2 to π/2") whose sine is \(m.y.plain)."
            case "acos": return "It is the angle from \(inDegrees ? "0° to 180°" : "0 to π") whose cosine is \(m.x.plain)."
            default: return "It is the angle between \(inDegrees ? "−90° and 90°" : "−π/2 and π/2") whose tangent is \(tangent(m)?.plain ?? "")."
            }
        }.joined(separator: " ")
    }
    func tangent(_ m: Mark) -> Math? { Surd.function("tan", Surd.pi * Surd(m.part) ?? Surd(0)).map { typeset($0.expression, "") } }
}

enum Trigonometry {
    private static let direct = ["sin", "cos", "tan", "sec", "csc", "cot"], inverse = ["asin", "acos", "atan"]

    // Every one of them there is of a number, with the angle or the number it is of.
    private static func calls(_ e: Expr) -> [(name: String, degrees: Bool, of: Expr)] {
        switch e {
        case .neg(let a): return calls(a)
        // A secant is read as one over a cosine, and is one here again.
        case .op("/", .num(1), .call(let f, let a)) where ["sin", "cos", "tan"].contains(f.replacingOccurrences(of: "°", with: "")):
            let over = calls(.call(f, a)), name = ["sin": "csc", "cos": "sec", "tan": "cot"]
            return over.map { (name[$0.name] ?? $0.name, $0.degrees, $0.of) }
        case .op(_, let a, let b): return calls(a) + calls(b)
        case .call(let f, let a):
            let name = f.hasSuffix("°") ? String(f.dropLast()) : f
            guard direct.contains(name) || inverse.contains(name) else { return calls(a) }
            // sec(60°) has its degrees inside it.
            if case .call("deg", let inner) = a { return [(name, true, inner)] }
            if case .call("rad", let inner) = a { return [(name, false, inner)] }
            return [(name, name != f, a)]
        default: return []
        }
    }

    static func draw(_ e: Expr, in d: inout Details) {
        guard d.graph == nil, !e.hasUnknown else { return }
        let found = calls(e)
        if found.count == 1, !calls(found[0].of).isEmpty { d.graph = nested(e); return }
        guard (1...4).contains(found.count), found.allSatisfy({ $0.of.eval(0).isFinite && calls($0.of).isEmpty }) else { return }
        if let circle = circle(found) { d.unitCircle = circle } else { d.graph = wave(found) }
    }

    private static func circle(_ found: [(name: String, degrees: Bool, of: Expr)]) -> UnitCircle? {
        var marks: [UnitCircle.Mark] = []
        for f in found {
            let v = f.of.eval(0), given = inverse.contains(f.name)
            let angle = given ? Expr.call(f.name, f.of).eval(0) : f.degrees ? v * .pi / 180 : v
            // A fifteenth of a degree of doubt is far more than there can be, and far less than between two of them.
            let twelfths = angle * 12 / .pi
            guard twelfths.isFinite, abs(twelfths) < 1_000, abs(twelfths - twelfths.rounded()) < 1e-9 * max(1, abs(twelfths)), let part = Rational(Int(twelfths.rounded()), 12),
                  let x = Surd.cosine(part), let y = Surd.cosine(part - Rational(1, 2)!) else { return nil }
            if let i = marks.firstIndex(where: { $0.part == part }) {
                if !marks[i].asked.contains(f.name) { marks[i].asked.append(f.name) }
                continue
            }
            let degrees = f.degrees || (given && Options.degrees)
            marks.append(.init(angle: angle, name: degrees ? t(degreesText(angle * 180 / .pi)) : piFraction(angle) ?? t("0"), part: part, x: typeset(x.expression, ""), y: typeset(y.expression, ""), asked: [f.name]))
        }
        guard marks.count <= 3 else { return nil }
        return UnitCircle(marks: marks, inDegrees: found.contains { $0.degrees } || (Options.degrees && inverse.contains(found[0].name)))
    }

    // The expression with x in the place of the number inside its innermost function; nil where there are two such.
    private static func opened(_ e: Expr) -> (curve: Expr, at: Double, name: String, degrees: Bool)? {
        switch e {
        case .neg(let a): return opened(a).map { (.neg($0.curve), $0.at, $0.name, $0.degrees) }
        case .op(let o, let a, let b):
            switch (calls(a).isEmpty, calls(b).isEmpty) {
            case (false, true): return opened(a).map { (.op(o, $0.curve, b), $0.at, $0.name, $0.degrees) }
            case (true, false): return opened(b).map { (.op(o, a, $0.curve), $0.at, $0.name, $0.degrees) }
            default: return nil
            }
        case .call(let f, let a):
            guard calls(a).isEmpty else { return opened(a).map { (.call(f, $0.curve), $0.at, $0.name, $0.degrees) } }
            let name = f.replacingOccurrences(of: "°", with: "")
            guard direct.contains(name) || inverse.contains(name) else { return nil }
            if case .call(let unit, let inner) = a, unit == "deg" || unit == "rad" { return (.call(f, .call(unit, .unknown)), inner.eval(0), name, unit == "deg") }
            return (.call(f, .unknown), a.eval(0), name, name != f && direct.contains(name))
        default: return nil
        }
    }

    private static func nested(_ e: Expr) -> Graph? {
        guard let (curve, x, name, degrees) = opened(e), case let y = curve.eval(x), x.isFinite, y.isFinite, abs(x) < 1e6, abs(y) < 1e4 else { return nil }
        let xs = across([x], inverse.contains(name) ? [name] : [], turn: degrees ? 360 : 2 * .pi)
        // As high as most of it goes: what runs off to infinity is not followed there.
        let heights = (0...400).map { abs(curve.eval(xs.lowerBound + (xs.upperBound - xs.lowerBound) * Double($0) / 400)) }.filter(\.isFinite).sorted()
        guard !heights.isEmpty else { return nil }
        let tall = max(heights[heights.count * 4 / 5] * 1.6, abs(y) * 1.3, 1e-3)
        var g = Graph(xName: "x", yName: "y", curves: [Graph.Curve(shape: .function { curve.eval($0) }, label: row(t("y = "), typeset(curve, "x")))], points: [CGPoint(x: x, y: y)])
        g.frame = (xs, -tall...tall)
        return g
    }

    // How much of the axis is shown: of an angle a whole turn, from nought, or for one far from there the turn it is in; of
    // the number an inverse is taken of, what it may be.
    private static func across(_ xs: [Double], _ inverses: [String], turn: Double) -> ClosedRange<Double> {
        if !inverses.isEmpty {
            let wide = inverses == ["atan"] ? max(6, xs.map(abs).max()! * 1.3) : 1.35
            return -wide...wide
        }
        let far = xs.min()! < -turn || xs.max()! > 2 * turn
        return far ? (xs.min()! - 0.6 * turn)...(xs.max()! + 0.6 * turn) : min(-0.1 * turn, xs.min()! - 0.2 * turn)...max(1.05 * turn, xs.max()! + 0.2 * turn)
    }

    private static func wave(_ found: [(name: String, degrees: Bool, of: Expr)]) -> Graph? {
        let names = found.map(\.name).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let given = inverse.contains(names[0]), degrees = found[0].degrees
        // One pair of axes: not an angle and a number on the same one, nor degrees and radians.
        guard names.count <= 2, found.allSatisfy({ inverse.contains($0.name) == given && $0.degrees == degrees }) else { return nil }
        func f(_ name: String) -> (Double) -> Double {
            let e: Expr = degrees && !given && !Angle.functions.contains(name) ? .call(name, .call("deg", .unknown)) : .call(degrees ? name + "°" : name, .unknown)
            return { e.eval($0) }
        }
        let points = found.map { CGPoint(x: $0.of.eval(0), y: f($0.name)($0.of.eval(0))) }
        guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && abs($0.y) < 1e4 && abs($0.x) < 1e6 }) else { return nil }
        let curves = names.map { n in Graph.Curve(shape: .function(f(n)), label: t("y = \(written(n)) x" + (degrees && !given ? "°" : ""))) }
        var g = Graph(xName: "x", yName: "y", curves: curves, points: points)
        let xs = points.map { Double($0.x) }, ys = points.map { Double($0.y) }, high = ys.map(abs).max()!
        let turn = degrees ? 360 : 2 * Double.pi
        let shown = across(xs, given ? names : [], turn: turn)
        if given {
            let tall = (names.contains("acos") ? 1.15 : 0.65) * turn / 2
            g.frame = (shown, (names.contains("acos") ? -0.1 * turn : -tall)...tall)
        } else {
            let tall = names.allSatisfy { ["sin", "cos"].contains($0) } ? 1.7 : max(4, high * 1.3)
            g.frame = (shown, -tall...tall)
        }
        return g
    }
    private static func written(_ name: String) -> String { ["asin": "arcsin", "acos": "arccos", "atan": "arctan"][name] ?? name }
}
