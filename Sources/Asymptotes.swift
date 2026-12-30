import Foundation

// The lines a curve y = f(x) comes ever nearer to: upright where f grows without bound, level or oblique as x
// itself does. For a fraction of polynomials they are found as on paper, by its denominator's zeros and by
// dividing it out; for anything else by where it is seen to settle.
struct Asymptotes {
    struct Line {
        var m: Double, c: Double
        var side: String? = nil     // "x → ∞" where it is approached that way only
        var kind: String { m == 0 ? "Horizontal" : "Oblique" }
    }
    var upright: [Double] = []
    var lines: [Line] = []
    var holes: [Double] = []        // where a factor cancels, and there is a point missing and no asymptote
    var division: (top: Poly, bottom: Poly, quotient: Poly, rest: Poly)?
    var isEmpty: Bool { upright.isEmpty && lines.isEmpty }

    init(_ e: Expr, _ f: (Double) -> Double) {
        guard poly(e) == nil else { return }
        if let q = RationalEquation.fractionOf(e), case let (top, bottom) = (trim(q.top), trim(q.bottom)), bottom.count > 1, bottom.count < 9, top.count < 9, !top.isEmpty, (top + bottom).allSatisfy(\.isFinite) {
            // Each to the last figure, for (1 + √21)/2 to be told for what it is.
            func polished(_ r: Double) -> Double {
                var r = r
                for _ in 0..<4 {
                    let (v, d) = bottom.reversed().reduce((0.0, 0.0)) { ($0.0 * r + $1, $0.1 * r + $0.0) }
                    guard abs(d) > 1e-6, (v / d).isFinite, abs(v / d) < 1e-3 else { break }
                    r -= v / d
                }
                return Relation.tidy(r)
            }
            for r in realRoots(bottom).map(polished) { if Asymptotes.unbounded(f, r) { upright.append(r) } else { holes.append(r) } }
            let (quotient, rest) = Asymptotes.divided(top, bottom)
            division = (top, bottom, quotient, rest)
            if quotient.count <= 2, !rest.isEmpty { lines = [Line(m: quotient.count > 1 ? quotient[1] : 0, c: quotient.first ?? 0)] }
            if rest.isEmpty { upright = [] }
            upright.sort(); holes.sort()
            return
        }
        // Not a fraction: the zeros of what is in a logarithm, and wherever else it is unbounded near the origin.
        var places = Algebra.poles(f, -20, 20)
        func look(_ e: Expr) {
            switch e {
            case .call(let g, let a):
                if ["ln", "log"].contains(g), let p = poly(a).map(trim), p.count > 1 { places += realRoots(p).filter { Asymptotes.creeps(f, $0) } }
                look(a)
            case .neg(let a): look(a)
            case .op(_, let a, let b): look(a); look(b)
            default: break
            }
        }
        look(e)
        upright = places.map { Relation.tidy((($0 * 1e7).rounded()) / 1e7) }.sorted().reduce(into: []) { if $1 - ($0.last ?? -.infinity) > 1e-5 { $0.append($1) } }
        if upright.count > 4 { upright = [] }     // tan x, which has them without end
        let right = Asymptotes.settles(f, 1), left = Asymptotes.settles(f, -1)
        if let r = right, let l = left, abs(r.m - l.m) < 1e-9, abs(r.c - l.c) < 1e-7 { lines = [r] } else {
            if var l = left { l.side = "x → −∞"; lines.append(l) }
            if var r = right { r.side = "x → ∞"; lines.append(r) }
        }
    }

    // |f| ten times as large at each hundredth of the distance, from one side or the other.
    private static func unbounded(_ f: (Double) -> Double, _ r: Double) -> Bool {
        let s = max(1, abs(r))
        return [1.0, -1].contains { d in
            let (a, b) = (abs(f(r + d * 1e-4 * s)), abs(f(r + d * 1e-6 * s)))
            return b.isInfinite || (b.isFinite && a.isFinite && b > 10 * a && b > 1)
        }
    }
    // A logarithm goes there too, but slowly: as much again at each step.
    private static func creeps(_ f: (Double) -> Double, _ r: Double) -> Bool {
        [1.0, -1].contains { d in
            let y = [1e-3, 1e-6, 1e-9].map { abs(f(r + d * $0)) }
            return y.allSatisfy(\.isFinite) && y[2] - y[1] > 1 && abs((y[2] - y[1]) - (y[1] - y[0])) < 0.2 * (y[2] - y[1])
        }
    }
    // mx + c, from far out one way: the gradient there, and what is then left, at each ten times further.
    private static func settles(_ f: (Double) -> Double, _ way: Double) -> Line? {
        func near(_ v: Double, _ tol: Double) -> Double {
            if let q = (1...12).first(where: { abs((v * Double($0)).rounded() / Double($0) - v) < tol }) { return (v * Double(q)).rounded() / Double(q) }
            if let q = (1...12).first(where: { abs((v / .pi * Double($0)).rounded() / Double($0) * .pi - v) < tol }) { return (v / .pi * Double(q)).rounded() / Double(q) * .pi }
            return v
        }
        let ys = [1e3, 1e4, 1e5, 2e5].map { f($0 * way) }
        guard ys.allSatisfy(\.isFinite) else { return nil }
        let m = near((ys[3] - ys[2]) / (1e5 * way), 1e-4), cs = zip([1e3, 1e4, 1e5], ys).map { $1 - m * $0 * way }
        guard abs(m) < 1e4, abs(cs[2] - cs[1]) < 1e-2, abs(cs[2] - cs[1]) <= abs(cs[1] - cs[0]) + 1e-9 else { return nil }
        // Falling off as 1/x does, carried on to its end; falling off as a wave, sin x/x, near a whole number.
        var c = near(cs[2] + (cs[2] - cs[1]) / 9, 1e-6)
        if abs(cs[2] - cs[2].rounded()) <= 2 * abs(cs[2] - cs[1]) { c = cs[2].rounded() }
        // The line itself, as |x| is on either side, and nothing that nears it.
        guard [10.0, 57, 1e3].contains(where: { let y = f($0 * way); return y.isFinite && abs(y - (m * $0 * way + c)) > 1e-13 * max(1, abs(y)) }) else { return nil }
        // Not a wave that happens to be small there: it holds between those places as well.
        guard [3.3e4, 5.21e4, 7.77e4].allSatisfy({ abs(f($0 * way) - (m * $0 * way + c)) < 1e-2 }) else { return nil }
        return Line(m: m, c: c)
    }

    static func divided(_ top: Poly, _ bottom: Poly) -> (Poly, Poly) {
        guard top.count >= bottom.count else { return ([], top) }
        var rest = top, quotient = [Double](repeating: 0, count: top.count - bottom.count + 1)
        for k in stride(from: quotient.count - 1, through: 0, by: -1) {
            quotient[k] = rest[k + bottom.count - 1] / bottom.last!
            for (i, b) in bottom.enumerated() { rest[k + i] -= quotient[k] * b }
        }
        let size = top.map(abs).max() ?? 1
        return (quotient.map(Relation.tidy), trim(rest.prefix(bottom.count - 1).map { abs($0) < 1e-10 * size ? 0 : $0 }))
    }

    // MARK: Saying it

    // 2x² − 3x/2 + 1, its coefficients exact.
    static func written(_ p: Poly, _ x: String) -> Math {
        var out: [Math] = []
        for (k, c) in p.enumerated().reversed() where c != 0 {
            out.append(t(out.isEmpty ? (c < 0 ? "−" : "") : (c < 0 ? " − " : " + ")))
            // x/2 and 3x/4, not 1/2x, which might be 1/(2x).
            if k > 0, let (p, q) = rational(abs(c)), q > 1 {
                out.append(.fraction(row(t(p == 1 ? "" : "\(p)"), k == 1 ? t(x) : .power(t(x), t("\(k)"))), t("\(q)")))
                continue
            }
            if k == 0 || abs(c) != 1 { out.append(Relation.value(abs(c))) }
            if k > 0 { out.append(k == 1 ? t(x) : .power(t(x), t("\(k)"))) }
        }
        return out.isEmpty ? t("0") : .row(out)
    }
    static func equation(_ l: Line, _ x: String) -> Math { row(t("y = "), written([l.c, l.m], x)) }

    func steps(_ x: String) -> [Step] {
        var out: [Step] = []
        if !upright.isEmpty {
            out.append(Step(label: "Finding the vertical asymptote\(upright.count == 1 ? "" : "s")", math: .row(upright.enumerated().flatMap { [t($0.offset == 0 ? "\(x) = " : ",  \(x) = "), Relation.value($0.element)] }),
                            note: division != nil ? "The denominator is zero there and the numerator is not, so y grows without bound." : "y grows without bound as \(x) approaches \(upright.count == 1 ? "it" : "each")."))
        }
        if !holes.isEmpty {
            out.append(Step(label: "Finding the missing point\(holes.count == 1 ? "" : "s")", math: .row(holes.enumerated().flatMap { [t($0.offset == 0 ? "\(x) = " : ",  \(x) = "), Relation.value($0.element)] }),
                            note: "The numerator and the denominator are both zero there: the factor cancels, and the curve has a gap of one point and no asymptote."))
        }
        guard let line = lines.first else { return out }
        if let d = division {
            let whole = Math.fraction(Asymptotes.written(d.top, x), Asymptotes.written(d.bottom, x))
            if d.quotient.isEmpty {
                out.append(Step(label: "Comparing the degrees", math: row(whole, t(" → 0")), note: "The denominator is of the higher degree, so y → 0 as \(x) → ±∞."))
            } else {
                let minus = d.rest.last! < 0
                out.append(Step(label: "Dividing the numerator by the denominator", math: row(whole, t(" = "), Asymptotes.written(d.quotient, x), t(minus ? " − " : " + "), .fraction(Asymptotes.written(minus ? d.rest.map { -$0 } : d.rest, x), Asymptotes.written(d.bottom, x))),
                                note: "The last fraction goes to 0 as \(x) → ±∞, so the curve approaches \(Asymptotes.equation(line, x).plain)."))
            }
        } else {
            for l in lines {
                out.append(Step(label: "Finding the \(l.kind.lowercased()) asymptote\(l.side.map { " as \($0.replacingOccurrences(of: "x", with: x))" } ?? "")", math: Asymptotes.equation(l, x),
                                note: l.m == 0 ? "y approaches \(Relation.value(l.c).plain)." : "y/\(x) approaches \(Relation.value(l.m).plain), and y \(l.m < 0 ? "+" : "−") \(abs(l.m) == 1 ? "" : Relation.value(abs(l.m)).plain)\(x) approaches \(Relation.value(l.c).plain)."))
            }
        }
        return out
    }

    func features(_ x: String) -> [Math] {
        upright.map { row(t("Vertical asymptote: \(x) = "), Relation.value($0)) }
            + lines.map { l in row(t("\(l.kind) asymptote: "), Asymptotes.equation(l, x), t(l.side.map { ", as " + $0.replacingOccurrences(of: "x", with: x) } ?? "")) }
    }

    // On the graph, save where an axis is already.
    func curves(_ x: String) -> [Graph.Curve] {
        upright.filter { $0 != 0 }.map { a in Graph.Curve(shape: .vertical(a), label: row(t("\(x) = "), Relation.value(a)), asymptote: true) }
            + lines.filter { $0.m != 0 || $0.c != 0 }.map { l in
                Graph.Curve(shape: .function { v in l.side == nil || (l.side == "x → ∞") == (v >= 0) ? l.m * v + l.c : .nan }, label: Asymptotes.equation(l, x), asymptote: true)
            }
    }
}
