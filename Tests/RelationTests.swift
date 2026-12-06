import Foundation

// Curves to draw: an equation in x and y alone, or f(x) = …, is drawn and its shape described, and a
// formula in other letters is still turned round. Run from Tests/main.swift.
func relationTests() {
    expect("y=x^2", "Parabola with vertex (0, 0), opening upwards", "x-intercept 0; y-intercept 0")
    expect("f(x)=x", "Straight line with gradient 1 and y-intercept 0", "x-intercept 0; y-intercept 0")
    expect("f(x)=x^2-1", "Parabola with vertex (0, −1), opening upwards", "x-intercepts −1, 1; y-intercept −1")
    expect("g(t)=t^2-4t", "Parabola with vertex (2, −4), opening upwards", "x-intercepts 0, 4; y-intercept 0")
    expect("y=2x+1", "Straight line with gradient 2 and y-intercept 1", "x-intercept −1/2; y-intercept 1")
    expect("x+y=5", "Straight line with gradient −1 and y-intercept 5", "x-intercept 5; y-intercept 5")
    expect("x^2+y^2=5", "Circle with centre (0, 0) and radius √5", "radius ≈ 2.23607; x-intercepts −√5, √5; y-intercepts −√5, √5")
    expect("(x-1)^2+(y+2)^2=9", "Circle with centre (1, −2) and radius 3", "x-intercepts 1 − √5, 1 + √5; y-intercepts −2 − 2√2, −2 + 2√2")
    expect("x^2/4+y^2=1", "Ellipse centred at (0, 0), with semi-axes 2 and 1", "x-intercepts −2, 2; y-intercepts −1, 1")
    expect("y^2=x", "Parabola with vertex (0, 0), opening to the right", "x-intercept 0; y-intercept 0")
    expect("x^2-y^2=1", "Hyperbola centred at (0, 0)", "x-intercepts −1, 1")
    expect("y=x^3-3x", "Curve with a maximum at (−1, 2) and a minimum at (1, −2)", "x-intercepts −√3, 0, √3; y-intercept 0")
    expect("y=sin x", "Curve through (0, 0)", "x-intercepts 0, π, 2π; y-intercept 0")
    expect("y=e^x", "Curve through (0, 1)", "y-intercept 1")
    expect("y=1/x", "Curve not meeting the y-axis", nil)
    for input in ["y=x^2", "f(x)=x", "x^2+y^2=5", "y=sin x", "xy=1", "y=1/x"] {
        let d = Solver.details(input)
        workingCheck(d?.graph != nil, "\(input) was not drawn")
        workingCheck(d?.presentation.solutionTitle == "Features", "\(input) did not head its findings Features")
    }
    // A circle is drawn as the circle, its centre and the axes' crossings marked.
    workingCheck(Solver.details("x^2+y^2=5")?.graph?.points.count == 5, "the circle's centre and four intercepts were not all marked")
    // Values given to a formula that leave a curve: the formula, as before, and its graph.
    expect("y=mx+c, m=2, c=21", "y = 2x + 21", "Taking m = 2, c = 21")
    workingCheck(Solver.details("y=mx+c, m=2, c=21")?.graph != nil, "the line left by y = mx + c with m and c given was not drawn")
    // A letter asked for: the equation turned round to give it, not drawn.
    expect("x+y=3, y=?", "y = 3 − x")
    // Letters besides x and y: a formula, turned round as before, and no curve.
    workingCheck(Solver.answer("v=u+at").map { !$0.solution.exact.hasPrefix("Straight") } ?? true, "a formula was taken for a curve")
    workingCheck(Solver.answer("x^2-5x+6=0")?.solution.exact == "x = 2, 3", "an equation in x alone was no longer solved")

    // The same the other way round, and intercepts that are no more than asymptotes left out.
    expect("sin(x)=y", "Curve through (0, 0)", "x-intercepts 0, π, 2π; y-intercept 0")
    expect("x^2=y", "Parabola with vertex (0, 0), opening upwards", "x-intercept 0; y-intercept 0")
    for input in ["y=csc(x)", "csc(x)=y"] {
        expect(input, "Curve not meeting the y-axis", nil)
        workingCheck(Solver.details(input)?.graph?.points.isEmpty == true, "\(input) was marked where it does not meet the x-axis")
    }
    expect("sec(x)=y", "Curve through (0, 1)", "y-intercept 1")
    workingCheck(Solver.details("x=sin(y)")?.solutions.map(\.plain).contains("y-intercepts: …, −3π, −2π, −π, 0, π, 2π, 3π, …") == true, "the intercepts nearest zero were not the ones given")

    // An angle, and a letter that is a function of it: turned round where it is for x, and drawn.
    expect("csc(theta)=x", "x = 1/sin(θ)")
    expect("sin(theta)=x", "x = sin(θ)")
    expect("csc(t)=x/2", "x = 2/sin(t)")
    expect("x=sin(theta)", "Curve through (0, 0)", "θ-intercepts 0, π, 2π; x-intercept 0")
    expect("r=2cos(theta)+1", "Curve through (0, 3)", "θ-intercepts 2π/3, 4π/3; r-intercept 3")
    expect("r=sin(theta)+cos(2theta)", "Curve through (0, 1)", "θ-intercepts π/2, 7π/6, 11π/6; r-intercept 1")
    expect("f(theta)=sin(theta)", "Curve through (0, 0)", "θ-intercepts 0, π, 2π; y-intercept 0")
    for (input, x, value) in [("csc(theta)=x", 0.5, 1 / sin(0.5)), ("sin(theta)=x", 0.5, sin(0.5)), ("\\csc\\theta = x", 0.5, 1 / sin(0.5)),
                              ("csc(t)=x/2", 0.5, 2 / sin(0.5)), ("sin(theta)=x+1", 0.5, sin(0.5) - 1), ("sin(theta°)=x", 30, 0.5),
                              ("r=sin(theta)", 0.5, sin(0.5)), ("f(theta)=csc(theta)", 0.5, 1 / sin(0.5))] {
        let graph = Solver.details(input)?.graph
        var drawn = Double.nan
        if case .function(let f)? = graph?.curves.first?.shape { drawn = f(x) }
        workingCheck(abs(drawn - value) < 1e-12, "\(input) was not drawn, or not as it is")
    }
    workingCheck(Solver.details("csc(theta)=x")?.graph?.xName == "θ", "the angle was not across")
    workingCheck(Solver.details("sin(theta°)=x")?.graph.map { $0.points.contains { abs($0.x - 180) < 1e-9 } || ($0.frame?.x.upperBound ?? 0) >= 360 } == true,
                 "an angle in degrees was not drawn over a turn")
    // Not an angle alone, a constant, or a word: as before.
    expect("x=theta*sin(theta)", nil)
    expect("tank=a", nil)
    expect("sin(theta)=0.5", "θ = π/6, 5π/6", "≈ 0.524, 2.618 = 30°, 150°, for 0 ≤ θ ≤ 2π")
    expect("12=1.8+4vcos(theta)", "v cos(θ) = 51/20", "≈ 2.55")
    // Typed by itself: drawn, where there is nothing else to say of it.
    for input in ["sinx", "sin x", "sin(x)", "\\sin x"] { expect(input, "Curve through (0, 0)", "x-intercepts 0, π, 2π; y-intercept 0") }
    expect("y=sinx", "Curve through (0, 0)", "x-intercepts 0, π, 2π; y-intercept 0")
    expect("sinx=0", "x = 0, π, 2π", "≈ 0, 3.142, 6.283 = 0°, 180°, 360°, for 0 ≤ x ≤ 2π")
    expect("cscx", "Curve not meeting the y-axis", nil)
    expect("sintheta", "Curve through (0, 0)", "θ-intercepts 0, π, 2π; y-intercept 0")
    expect("sinx/cosx", "= tan(x)", "By a trigonometric identity")
    expect("x^2-1", "= (x + 1)(x − 1)", "Factorised")
    for input in ["x", "xx", "x+1", "tank", "cost", "sint", "cosy", "sin", "sinh", "cost=90", "t^2", "x^2", "x^2+1", "x deg", "x rad", "sinx+", "sin("] {
        workingCheck(Solver.answer(input).map { !$0.solution.exact.hasPrefix("Curve") } ?? true, "\(input) was drawn")
    }
    traceTests()
    dashTests()
    shadingTests()
}

// Lines too close together to be told apart are shaded, the same however the view is moved, and fade steadily as it is zoomed.
func shadingTests() {
    let ys = -10.0...10.0, width = 560.0
    func at(_ f: (Double) -> Double, _ span: Double, _ start: Double) -> Shading? { Shading.of(f, start...(start + span), ys, width: width) }
    let csc: (Double) -> Double = { Functions.apply("csc", $0) }
    let curves: [(String, (Double) -> Double, [(Double, Double)])] = [
        ("csc x", csc, [(-.infinity, -1), (1, .infinity)]), ("sin x", { Functions.apply("sin", $0) }, [(-1, 1)]),
        ("tan x", { Functions.apply("tan", $0) }, [(-.infinity, .infinity)]), ("sin² x + 2", { sin($0) * sin($0) + 2 }, [(2, 3)])]
    for (name, f, want) in curves {
        // Every scale from crowded on, whatever it has in common with the samples.
        scales: for k in 0..<220 {
            let span = 1400 * pow(1.037, Double(k)), start = -span * (0.5 + 0.003 * Double(k))
            guard let shading = at(f, span, start) else { workingCheck(false, "\(name) over \(span) was drawn line by line"); break }
            workingCheck(shading.stretches.allSatisfy { $0.lines < 0.2 }, "\(name) over \(span) kept its lines: \(shading.stretches.map(\.lines))")
            for column in shading.columns {
                let right = column.bands.count == want.count && zip(column.bands, want).allSatisfy { b, w in
                    (w.0.isInfinite ? b.low < -1e3 : abs(b.low - w.0) < 0.03) && (w.1.isInfinite ? b.high > 1e3 : abs(b.high - w.1) < 0.03)
                }
                if !right { workingCheck(false, "\(name) over \(span) was shaded over \(column.bands) at \(column.x)"); break scales }
            }
        }
        // Moved by any part of a point, the strength of its lines is much the same.
        for k in 0..<40 {
            let span = 60 * pow(1.085, Double(k))
            let strengths = (0..<12).map { i in
                at(f, span, -span / 2 + 0.0173 * Double(i) * span).map { $0.stretches.map(\.lines).reduce(0, +) / Double($0.stretches.count) } ?? 1
            }
            workingCheck(strengths.max()! - strengths.min()! < 0.2, "\(name) over \(span) flickered: \(strengths)")
        }
        workingCheck(at(f, 12, -5) == nil, "\(name) was shaded where its lines are apart")
    }
    let plain: [(String, (Double) -> Double)] = [("x²", { $0 * $0 }), ("1/x", { 1 / $0 }), ("√x", { $0.squareRoot() }), ("floor x", { $0.rounded(.down) }),
                                                 ("eˣ", { exp($0) }), ("3", { _ in 3 }), ("x³ − 3x", { $0 * $0 * $0 - 3 * $0 })]
    for (name, f) in plain {
        for k in 0..<60 { workingCheck(at(f, 0.01 * pow(1.4, Double(k)), -0.004 * pow(1.4, Double(k))) == nil, "\(name) was shaded") }
    }
    // Where only part of it is crowded, only that part is.
    let chirp = at({ sin($0 * $0) }, 80, -40)
    workingCheck(chirp?.stretches.contains { $0.lines > 0.8 && $0.xs.contains(1) } == true && chirp?.stretches.first?.lines == 0,
                 "sin(x²) was not shaded at the edges alone")
}

// A dash stays on the same stretch of its curve as the view is moved and zoomed: how far along the
// curve a point of it is from where its dashes are measured, in the graph's own units, is the same in every view.
func dashTests() {
    let views: [(ClosedRange<Double>, ClosedRange<Double>)] = (0..<40).map { i in
        let width = 6 * pow(1.13, Double(i)), x = 1.1 + 0.37 * sin(Double(i) * 1.3) * width * 0.9, y = 1.2 + 0.2 * cos(Double(i)) * width
        return ((x - width / 2)...(x + width / 2), (y - width / 4)...(y + width / 4))
    }
    func along(_ runs: [Dashes.Run], _ p: CGPoint, _ unit: Double) -> Double? {
        for run in runs {
            var s = Double(run.offset)
            for (a, b) in zip(run.points, run.points.dropFirst()) {
                let d = CGPoint(x: b.x - a.x, y: b.y - a.y), l = hypot(d.x, d.y)
                if l > 0 {
                    let u = ((p.x - a.x) * d.x + (p.y - a.y) * d.y) / (l * l), off = abs((p.x - a.x) * d.y - (p.y - a.y) * d.x) / l
                    if u >= 0, u <= 1, off < 0.75 { return (s + Double(u * l)) / unit }
                }
                s += Double(l)
            }
        }
        return nil
    }
    let screen = 560.0
    func check(_ name: String, _ point: (Double, Double), seen: (ClosedRange<Double>, ClosedRange<Double>) -> Bool = { _, _ in true }, _ runs: (ClosedRange<Double>, ClosedRange<Double>, (Double, Double) -> CGPoint) -> [Dashes.Run]) {
        var found: [Double] = []
        for (xs, ys) in views where xs.contains(point.0) && ys.contains(point.1) && seen(xs, ys) {
            let unit = screen / (xs.upperBound - xs.lowerBound)
            let at = { (x: Double, y: Double) in CGPoint(x: (x - xs.lowerBound) * unit, y: (ys.upperBound - y) * unit) }
            guard let s = along(runs(xs, ys, at), at(point.0, point.1), unit) else { workingCheck(false, "\(name) was not drawn through \(point) over \(xs), \(ys)"); continue }
            found.append(s)
            workingCheck(abs(s - found[0]) * unit < 1.5, "the dashes of \(name) slid by \((s - found[0]) * unit) points over \(xs)")
        }
        workingCheck(found.count >= 8, "\(name) was looked at in \(found.count) views only")
    }
    let curves: [(String, (Double) -> Double, Double)] = [("sin x", { sin($0) }, 1), ("x²", { $0 * $0 }, 1.2), ("x", { $0 }, 1.5), ("csc x", { 1 / sin($0) }, 1),
                                                          ("tan x", { tan($0) }, 1), ("x³ − 3x", { $0 * $0 * $0 - 3 * $0 }, 2), ("√x", { $0.squareRoot() }, 2)]
    for (name, f, x) in curves { check(name, (x, f(x))) { Dashes.runs(f, $0, $1, samples: 840, at: $2) } }
    let implicit: [(String, (Double, Double) -> Double, (Double, Double))] = [
        ("a circle", { x, y in x * x + y * y - 4 }, (2 * cos(0.7), 2 * sin(0.7))), ("a hyperbola", { x, y in x * y - 1 }, (0.8, 1.25))]
    for (name, g, p) in implicit {
        // A contour is traced over the view alone: from any that shows where its dashes begin.
        check(name, p, seen: { xs, ys in xs.contains(0) && ys.contains(2) && xs.contains(1) && ys.contains(1) && xs.upperBound - xs.lowerBound < 60 }) { xs, ys, at in
            let grid = Contour.grid(xs, ys)
            return Contour.lines(g, grid.xs, grid.ys, columns: grid.columns, rows: grid.rows).map { Dashes.run($0, at: at) }
        }
    }
    for k in 0..<400 {
        let size = Dashes.size(0.001 * pow(1.07, Double(k)))
        workingCheck(size >= 0.7 && size <= 1.42, "a dash was drawn \(size) times its length")
    }
    workingCheck(Dashes.roundest(-1, 2) == 0 && Dashes.roundest(3.14, 6.28) == 4 && Dashes.roundest(-6.28, -3.14) == -4 && Dashes.roundest(5.1, 5.8) == 5.5 && Dashes.roundest(0.3, 1e6) == 1, "the roundest number between two was wrong")
}

// What is drawn is the curve, however the view falls on it: a branch beside an asymptote always runs
// off the view, and never across to the next branch.
func traceTests() {
    func at(_ f: @escaping (Double) -> Double, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>) -> [Trace.Branch] { Trace.branches(f, xs, ys, samples: 900) }
    let curves: [(name: String, f: (Double) -> Double, pole: Double?)] = [
        ("csc x", { Functions.apply("csc", $0) }, 0), ("tan x", { Functions.apply("tan", $0) }, .pi / 2), ("sec x", { Functions.apply("sec", $0) }, .pi / 2)]
    for (name, f, pole) in curves {
        for (width, height) in [(12.0, 8.0), (65, 100), (65, 2000), (3, 4), (30, 1e4)] {
            for shift in 0..<60 {
                let start = -width / 2 + Double(shift) * 0.00731 * width, xs = start...(start + width), ys = (-height / 2)...(height / 2)
                let branches = at(f, xs, ys)
                let expected = Int(((xs.upperBound - pole!) / .pi).rounded(.down)) - Int(((xs.lowerBound - pole!) / .pi).rounded(.down)) + 1
                guard branches.count == expected else {
                    workingCheck(false, "\(name) over \(xs) and \(ys) was drawn in \(branches.count) branches and not \(expected)")
                    break
                }
                for b in branches {
                    let ends = (b.startsAtBreak ? [b.points.first!] : []) + (b.endsAtBreak ? [b.points.last!] : [])
                    workingCheck(ends.allSatisfy { abs($0.y) > height / 2 }, "a branch of \(name) over \(xs) and \(ys) stopped short of the edge")
                }
            }
        }
    }
    // A pole of one sign is off the view too; a jump is a break; an end is found; a smooth steep curve is one branch.
    for shift in 0..<50 {
        let start = -5 + Double(shift) * 0.0137
        let peak = at({ 1 / ($0 * $0) }, start...(start + 10), -100...1e5).flatMap(\.points).map(\.y).max() ?? 0
        workingCheck(peak > 1e5, "1/x² stopped at \(peak)")
        workingCheck(at({ $0.rounded(.down) }, (start + 0.001)...(start + 10.001), -8...8).count == 11, "floor x was not broken at each whole number")
        let root = at({ $0.squareRoot() }, start...(start + 10), -5...5)
        workingCheck(root.count == 1 && abs(root[0].points[0].x) < 1e-9, "√x did not begin at 0")
        workingCheck(at({ 1000 * $0 * $0 * $0 - 5 }, start...(start + 10), -5...5).count == 1, "a steep cubic was broken")
        workingCheck(at({ sin(10 * $0) }, start...(start + 10), -2...2).count == 1, "sin 10x was broken")
    }
}
