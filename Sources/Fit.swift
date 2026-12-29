import Foundation

// The line of best fit through points, by least squares, with R², the uncertainties of its gradient
// and intercept, and the points drawn with the line through them.
//
// fit (1,2), (2,4.1), (3,6.2); three points or more by themselves; two lists, fit [1,2,3], [2,4,6];
// or two columns as a spreadsheet pastes them, fit 1 2 2 4.1 3 6.2, read in pairs.
struct Fit {
    let x: [Double]
    let y: [Double]
    let gradient: Double
    let intercept: Double
    let sxx: Double, sxy: Double, syy: Double

    init?(_ x: [Double], _ y: [Double]) {
        guard x.count == y.count, x.count >= 2, (x + y).allSatisfy(\.isFinite) else { return nil }
        self.x = x; self.y = y
        let n = Double(x.count), mx = x.reduce(0, +) / n, my = y.reduce(0, +) / n
        sxx = x.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        syy = y.reduce(0) { $0 + ($1 - my) * ($1 - my) }
        sxy = zip(x, y).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        gradient = sxx > 0 ? sxy / sxx : .nan
        let c = my - gradient * mx
        intercept = abs(c) < 1e-12 * max(1, abs(my)) ? 0 : c
    }

    private static let number = "[-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?"

    static func parse(_ typed: String) -> Fit? {
        var text = typed.replacingOccurrences(of: "−", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        let asked = text.range(of: "^(?:line of best fit|best fit line|best fit|linear fit|linear regression|regression|trend ?line|fit|linreg)(?![A-Za-z])\\s*(?:of|for|through|to)?\\s*:?\\s*",
                               options: [.regularExpression, .caseInsensitive])
        if let asked { text.removeSubrange(asked) }
        // linreg([…],[…]), its brackets.
        if asked != nil, text.hasPrefix("(["), text.hasSuffix("])") { text = String(text.dropFirst().dropLast()) }
        func numbers(_ s: String) -> [Double]? {
            guard s.range(of: "^\\s*\(number)(?:(?:\\s*[,;]\\s*|\\s+)\(number))*\\s*$", options: .regularExpression) != nil else { return nil }
            return s.split(whereSeparator: { ",; \t\n".contains($0) }).compactMap { Double($0) }
        }
        // Points in brackets, and nothing between them but commas and spaces.
        let point = "\\(\\s*(\(number))\\s*[,;]\\s*(\(number))\\s*\\)"
        if text.range(of: "^\(point)(?:[\\s,;]*\(point))*$", options: .regularExpression) != nil, let find = try? NSRegularExpression(pattern: point) {
            let found = find.matches(in: text, range: NSRange(text.startIndex..., in: text))
            func at(_ i: Int) -> [Double] { found.compactMap { Range($0.range(at: i), in: text).flatMap { Double(text[$0]) } } }
            guard found.count >= (asked == nil ? 3 : 2) else { return nil }
            return Fit(at(1), at(2))
        }
        guard asked != nil else { return nil }
        if text.hasPrefix("["), text.hasSuffix("]") {
            let lists = text.dropFirst().dropLast().components(separatedBy: "]")
            guard lists.count == 2, let open = lists[1].firstIndex(of: "["), lists[1][..<open].allSatisfy({ ", ;".contains($0) }),
                  let x = numbers(lists[0]), let y = numbers(String(lists[1][lists[1].index(after: open)...])) else { return nil }
            return Fit(x, y)
        }
        guard let all = numbers(text), all.count >= 4, all.count.isMultiple(of: 2) else { return nil }
        return Fit(stride(from: 0, to: all.count, by: 2).map { all[$0] }, stride(from: 1, to: all.count, by: 2).map { all[$0] })
    }

    var line: String {
        let m = gradient == 1 ? "" : gradient == -1 ? "−" : decimal(gradient)
        if gradient == 0 { return "y = \(decimal(intercept))" }
        return "y = \(m)x" + (intercept == 0 ? "" : " \(intercept < 0 ? "−" : "+") \(decimal(abs(intercept)))")
    }

    // How much of the spread of y the line accounts for; none to account for where y does not vary.
    var r2: Double? { syy > 0 && sxx > 0 ? min(1, sxy * sxy / (sxx * syy)) : nil }

    // The standard errors of the gradient and the intercept, from three points up.
    var errors: (gradient: Double, intercept: Double)? {
        guard x.count > 2, sxx > 0 else { return nil }
        let left = zip(x, y).reduce(0) { let d = $1.1 - gradient * $1.0 - intercept; return $0 + d * d }
        let n = Double(x.count), m = (left / (n - 2) / sxx).squareRoot()
        return (m, m * (x.reduce(0) { $0 + $1 * $1 } / n).squareRoot())
    }

    // 0.99985, and not 1, where the fit is close and not perfect.
    private func shown(_ r: Double) -> String {
        guard r < 1 - 1e-12 else { return "1" }
        let nines = max(4, Int(ceil(-log10(1 - r))) + 1)
        return String(format: "%.\(min(12, nines))f", r)
    }

    var solution: Solution {
        guard sxx > 0 else { return Solution(exact: "Undefined", approx: "The x values are all the same.") }
        return Solution(exact: line, approx: r2.map { "R² = \(shown($0)) · \(x.count) points" } ?? "\(x.count) points")
    }

    var copyText: String { sxx > 0 ? line.replacingOccurrences(of: "−", with: "-") : "" }

    var details: Details {
        let heading = t((x.count > 6 ? Array(zip(x, y).prefix(5)) : Array(zip(x, y))).map { "(\(decimal($0)), \(decimal($1)))" }.joined(separator: ", ")
                        + (x.count > 6 ? ", … \(x.count) points" : ""))
        guard sxx > 0 else {
            return Details(name: "", equation: heading, steps: [Step(label: "Why there is no line", math: nil, note: "The x values are all the same, so the points lie one above another.")],
                           solutions: [t("Undefined")], note: nil, f: { _ in .nan }, roots: [])
        }
        let n = Double(x.count), mx = x.reduce(0, +) / n, my = y.reduce(0, +) / n
        func q(_ v: Double) -> String { v < 0 ? "(\(decimal(v)))" : decimal(v) }
        var steps = [
            Step(label: "Finding the means", math: t("x̄ = \(decimal(mx)),  ȳ = \(decimal(my))"), note: "The line of best fit always passes through (x̄, ȳ)."),
            Step(label: "Summing the products of the deviations", math: t("Σ(x − x̄)(y − ȳ) = \(decimal(sxy))")),
            Step(label: "Summing the squares of the deviations in x", math: t("Σ(x − x̄)² = \(decimal(sxx))")),
            Step(label: "Dividing for the gradient", math: row(t("m = "), .fraction(t(decimal(sxy)), t(decimal(sxx))), t(" = \(decimal(gradient))"))),
            Step(label: "Finding the intercept", math: t("c = ȳ − mx̄ = \(decimal(my)) − \(q(gradient)) × \(q(mx)) = \(decimal(intercept))")),
        ]
        var features = [t(line), t("Gradient: \(decimal(gradient))"), t("Intercept: \(decimal(intercept))")]
        if let r2 {
            steps.append(Step(label: "Finding how close the fit is", math: row(t("R² = "), .fraction(t("\(q(sxy))²"), t("\(decimal(sxx)) × \(decimal(syy))")), t(" = \(shown(r2))")),
                              note: "R² is the share of the variation in y that the line accounts for: 1 where every point is on it."))
            features.append(t("R² = \(shown(r2)),  r = \(sxy < 0 ? "−" : "")\(shown(r2.squareRoot()))"))
        }
        if let errors, errors.gradient > 1e-12 * abs(gradient) {
            features[1] = t("Gradient: \(Uncertain.written(gradient, errors.gradient))")
            features[2] = t("Intercept: \(Uncertain.written(intercept, errors.intercept))")
        }
        var d = Details(name: "x", equation: heading, steps: steps, solutions: features,
                        note: errors.map { $0.gradient > 1e-12 * abs(gradient) } == true ? "The uncertainties are standard errors, from how far the points lie from the line." : nil,
                        f: { _ in .nan }, roots: [])
        d.title = "Line of best fit"
        let (m, c) = (gradient, intercept)
        var graph = Graph(xName: "x", yName: "y", curves: [Graph.Curve(shape: .function({ m * $0 + c }), label: t(line))],
                          points: zip(x, y).map { CGPoint(x: $0, y: $1) })
        func room(_ v: [Double]) -> ClosedRange<Double> {
            let lo = v.min()!, hi = v.max()!, pad = hi > lo ? (hi - lo) * 0.12 : max(1, abs(lo) * 0.1)
            return (lo - pad)...(hi + pad)
        }
        graph.frame = (room(x), room(y + x.map { m * $0 + c }))
        d.graph = graph
        return d
    }
}
