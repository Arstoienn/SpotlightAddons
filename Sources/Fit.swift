import Foundation

// The line of best fit through points, by least squares, with R², the uncertainties of its gradient
// and intercept, and the points drawn with the line through them. Beside it, the simplest curve that
// passes through every point exactly (ExactFit), of whatever kind it is, which exact fit (1,1), (2,4), (3,9) asks for first.
//
// fit (1,2), (2,4.1), (3,6.2); three points or more by themselves; two lists, fit [1,2,3], [2,4,6];
// or two columns as a spreadsheet pastes them, fit 1 2 2 4.1 3 6.2, read in pairs. A table with its headings,
// in columns, x y 1 2 2 4.1 3 6.2, or in rows, x 1 2 3 y 2 4.1 6.2, needs no word before it.
//
// Asked for by its word, one whose values are not all there yet is answered with what is wanting: fit 1,2,3 has an
// x and no y to go with it. What is only begun, a comma with nothing after it, takes nothing from what is before it.
struct Fit {
    let x: [Double]
    let y: [Double]
    let gradient: Double
    let intercept: Double
    let sxx: Double, sxy: Double, syy: Double
    let exact: ExactFit?
    var names: (x: String, y: String)? = nil     // the headings of a table, where they are not x and y
    var wantsExact = false     // exact fit …: the curve through every point is the answer, and the line stands beside it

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
        exact = sxx > 0 ? ExactFit.of(x, y) : nil
    }

    // Read one way only, and once read not taken apart again (?>…). Where 4848 can be 4 and 848, or 48 and 48, a
    // list that turns out not to be one is tried in every way its digits can be shared out, which doubles with
    // each number added: half a line of them held the whole app still.
    private static let number = "(?>[-+]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?)"

    enum Outcome { case fit(Fit), wanting(Wanting) }

    static func parse(_ typed: String) -> Fit? { if case .fit(let fit)? = read(typed) { fit } else { nil } }

    static func read(_ typed: String) -> Outcome? {
        let exact = "^\\s*(?:(?:exact|absolute|perfect)\\s+(?=fit(?![A-Za-z])))"
        if let word = typed.range(of: exact, options: [.regularExpression, .caseInsensitive]) {
            let found = read(String(typed[word.upperBound...]))
            guard case .fit(var fit)? = found else { return found }
            fit.wantsExact = true
            return .fit(fit)
        }
        var text = typed.replacingOccurrences(of: "−", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        let asked = text.range(of: "^(?:line of best fit|best fit line|best fit|linear fit|linear regression|regression|trend ?line|fit|linreg)(?![A-Za-z])\\s*(?:of|for|through|to)?\\s*:?\\s*",
                               options: [.regularExpression, .caseInsensitive])
        if let asked { text.removeSubrange(asked) }
        // linreg([…],[…]), its brackets.
        if asked != nil, text.hasPrefix("(["), text.hasSuffix("])") { text = String(text.dropFirst().dropLast()) }
        // Still being typed: the comma, sign or bracket after which nothing has come, and the bracket not closed yet.
        var begun = false
        if asked != nil {
            if let end = text.range(of: "(?<![\\s,;])[\\s,;]++[(\\[]?[-+]?$", options: .regularExpression) { text.removeSubrange(end); begun = true }
            for (open, close) in [("(", ")"), ("[", "]")] where text.hasPrefix(open) {
                if let last = text.lastIndex(where: { "()[]".contains($0) }), String(text[last]) == open { text += close }
            }
        }
        func outcome(_ x: [Double], _ y: [Double], names: (x: String, y: String)? = nil, listed: Bool = false) -> Outcome? {
            if x.count == y.count, x.count >= (asked == nil ? 3 : 2) {
                guard var fit = Fit(x, y) else { return nil }
                fit.names = names
                return .fit(fit)
            }
            guard asked != nil, (x + y).allSatisfy(\.isFinite) else { return nil }
            return .wanting(Wanting(x: x, y: y, listed: listed))
        }
        func pairs(_ all: [Double]) -> (x: [Double], y: [Double]) {
            (stride(from: 0, to: all.count, by: 2).map { all[$0] }, stride(from: 1, to: all.count, by: 2).map { all[$0] })
        }
        func numbers(_ s: String) -> [Double]? {
            guard s.range(of: "^\\s*+\(number)(?:(?>\\s*[,;]\\s*|\\s+)\(number))*+\\s*$", options: .regularExpression) != nil else { return nil }
            return s.split(whereSeparator: { ",; \t\n".contains($0) }).compactMap { Double($0) }
        }
        // Points in brackets, and nothing between them but commas and spaces.
        let point = "\\(\\s*(\(number))\\s*[,;]\\s*(\(number))\\s*\\)"
        var half: [Double] = []   // the last point, with its x alone
        if asked != nil, let last = text.range(of: "[\\s,;]*+\\(\\s*+\(number)\\s*+\\)$", options: .regularExpression) {
            half = numbers(text[last].filter { !"(),;".contains($0) }) ?? []
            text.removeSubrange(last)
            if text.isEmpty { return outcome(half, []) }
        }
        if text.range(of: "^\(point)(?:[\\s,;]*\(point))*$", options: .regularExpression) != nil, let find = try? NSRegularExpression(pattern: point) {
            let found = find.matches(in: text, range: NSRange(text.startIndex..., in: text))
            func at(_ i: Int) -> [Double] { found.compactMap { Range($0.range(at: i), in: text).flatMap { Double(text[$0]) } } }
            return outcome(at(1) + half, at(2))
        }
        guard half.isEmpty else { return nil }
        if let table = table(text) { return outcome(table.x, table.y, names: table.names, listed: table.inRows) }
        guard asked != nil else { return nil }
        if text.hasPrefix("["), text.hasSuffix("]") {
            let lists = text.dropFirst().dropLast().components(separatedBy: "]")
            if lists.count == 1, let x = numbers(lists[0]) { return outcome(x, [], listed: true) }
            guard lists.count == 2, let open = lists[1].firstIndex(of: "["), lists[1][..<open].allSatisfy({ ", ;".contains($0) }),
                  let x = numbers(lists[0]), let y = numbers(String(lists[1][lists[1].index(after: open)...])) else { return nil }
            return outcome(x, y, listed: true)
        }
        // One number by itself is as likely part of a name, Honda Fit 2024.
        guard let all = numbers(text), all.count > 1 || begun else { return nil }
        return outcome(pairs(all).x, pairs(all).y)
    }

    // Two headings and the numbers beneath them, or beside them, however the lines were run together: Spotlight
    // makes one line of a table, a space for each new line, and keeps the tabs. Whether the second heading follows
    // the first or comes after its numbers says which way the table runs.
    private static func table(_ text: String) -> (x: [Double], y: [Double], names: (x: String, y: String)?, inRows: Bool)? {
        // Between tabs a heading may be any words, Time (s); without them only a letter and its unit, t / s, for
        // words with numbers after them are seldom a table.
        let heading = text.contains("\t") ? "([^\\s0-9+\\-.,;()\\[\\]=][^\\t\\n=]*?)" : "(\\p{L}[₀-₉]?(?:\\s*/\\s*[^\\s0-9=]+|\\s*\\([^()0-9=]*\\))?)"
        let gap = "[\\s,;]++", list = "(\(number)(?:\(gap)\(number))++)"
        func parts(_ pattern: String) -> [String]? {
            guard let find = try? NSRegularExpression(pattern: "^\(pattern)$"), let m = find.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (1..<m.numberOfRanges).compactMap { Range(m.range(at: $0), in: text).map { String(text[$0]) } }
        }
        func numbers(_ s: String) -> [Double] { s.split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == ";" }).compactMap { Double($0) } }
        var x: [Double], y: [Double], names: (x: String, y: String), inRows = false
        if let p = parts(heading + gap + heading + gap + list) {
            let all = numbers(p[2])
            names = (p[0], p[1])
            x = stride(from: 0, to: all.count, by: 2).map { all[$0] }; y = stride(from: 1, to: all.count, by: 2).map { all[$0] }
        } else if let p = parts(heading + gap + list + gap + heading + gap + list) {
            (names, x, y, inRows) = ((p[0], p[2]), numbers(p[1]), numbers(p[3]), true)
        } else { return nil }
        // y written first is still y.
        if names.x.lowercased() == "y", names.y.lowercased() == "x" { (names, x, y) = ((names.y, names.x), y, x) }
        return (x, y, names.x.lowercased() != "x" || names.y.lowercased() != "y" ? names : nil, inRows)
    }

    // Values with no line through them yet: an x with no y to go with it, or one point alone.
    struct Wanting {
        let x: [Double], y: [Double]
        let listed: Bool   // all the x values and then all the y values, and not in pairs

        var wanted: String {
            if x.count == y.count { return "At least two points are required." }
            if y.isEmpty, listed { return "The y values are required." }
            if x.count == y.count + 1 { return "A y value is required for x = \(decimal(x.last!))." }
            if y.count == x.count + 1 { return "An x value is required for y = \(decimal(y.last!))." }
            return "\(x.count) x value\(x.count == 1 ? "" : "s") and \(y.count) y value\(y.count == 1 ? "" : "s") are given; as many of each are required."
        }

        var solution: Solution { Solution(exact: "Insufficient information", approx: wanted) }

        var details: Details {
            let points = (0..<max(x.count, y.count)).map { "(\($0 < x.count ? decimal(x[$0]) : "?"), \($0 < y.count ? decimal(y[$0]) : "?"))" }
            func column(_ name: String, _ v: [Double]) -> String {
                v.isEmpty ? "\(name): none" : "\(name): " + (v.count > 6 ? v.prefix(3).map(decimal) + ["…"] + v.suffix(2).map(decimal) : v.map(decimal)).joined(separator: ", ")
            }
            let step = x.count == y.count
                ? Step(label: "Counting the points", math: t("1 point"), note: "Infinitely many lines pass through one point; two points determine a line.")
                : Step(label: "Pairing the values", math: t(column("x", x) + ";  " + column("y", y)),
                       note: (listed ? "The first list gives the x values, and the second the y values." : "The values are read in pairs, x and then y.") + " Each point requires both.")
            return Details(name: "", equation: t((points.count > 6 ? points.prefix(3) + ["…"] + points.suffix(2) : points[...]).joined(separator: ", ")), steps: [step],
                           solutions: [t("Insufficient information")], note: wanted, f: { _ in .nan }, roots: [])
        }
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
        if wantsExact {
            guard let exact else { return Solution(exact: "No exact fit", approx: noExact) }
            return Solution(exact: exact.equation.plain, approx: "The simplest curve through \(x.count == 2 ? "both" : "all \(x.count)") points: \(exact.kind)")
        }
        // The curve through every point, in full where there is room for it, and otherwise by its kind.
        if let exact, !exact.isLine, let r2 {
            let written = exact.equation.plain
            return Solution(exact: line, approx: "R² = \(shown(r2)) · exact fit: \(written.count <= 24 ? written : exact.kind)")
        }
        return Solution(exact: line, approx: r2.map { "R² = \(shown($0)) · \(x.count) points" } ?? "\(x.count) points")
    }

    var copyText: String {
        guard sxx > 0, !wantsExact || exact != nil else { return "" }
        return (wantsExact ? exact!.equation.plain : line).replacingOccurrences(of: "−", with: "-")
    }

    // Why no curve passes through every point, or why it is not written.
    private var noExact: String {
        let points = Dictionary(grouping: zip(x, y), by: \.0)
        if let shared = points.filter({ Set($0.value.map(\.1)).count > 1 }).keys.min() { return "Two points share x = \(decimal(shared)), so no function passes through both." }
        return "The simplest curve through all \(x.count) points is too long to be written."
    }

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
        if let exact {
            if wantsExact {
                d.title = "Exact fit"
                d.steps = exact.steps
                d.solutions = [exact.equation]
                if !exact.isLine { d.solutions.append(t("Line of best fit: \(line)")) }
                d.note = nil
            } else if !exact.isLine {
                d.steps += exact.steps
                d.solutions.insert(row(t("Exact fit: "), exact.equation), at: 1)
            } else {
                d.solutions.insert(t("The line passes through every point exactly."), at: 1)
            }
            // A curve that would have passed through them wherever they were.
            if let k = exact.degree, k > 1, k == Set(x).count - 1 {
                let any = k < 6 ? "A \(exact.kind) curve" : "A curve of \(exact.kind)"
                d.note = [d.note, "\(any) can be put through any \(k + 1) points, so this one may say little about what lies between them."].compactMap { $0 }.joined(separator: " ")
            }
        } else {
            d.note = [d.note, noExact].compactMap { $0 }.joined(separator: " ")
            if wantsExact {
                d.title = "Exact fit"
                d.steps = [Step(label: "Why there is no exact fit", math: nil, note: noExact)]
                d.solutions = [t("No exact fit"), t("Line of best fit: \(line)")]
                d.note = nil
            }
        }
        let (m, c) = (gradient, intercept)
        var graph = Graph(xName: "x", yName: "y", curves: [Graph.Curve(shape: .function({ m * $0 + c }), label: t(line))],
                          points: zip(x, y).map { CGPoint(x: $0, y: $1) })
        func room(_ v: [Double]) -> ClosedRange<Double> {
            let lo = v.min()!, hi = v.max()!, pad = hi > lo ? (hi - lo) * 0.12 : max(1, abs(lo) * 0.1)
            return (lo - pad)...(hi + pad)
        }
        var heights = y + x.map { m * $0 + c }
        if let exact, !exact.isLine {
            let written = exact.equation.plain
            graph.curves.append(Graph.Curve(shape: .function(exact.value), label: t(written.count <= 24 ? written : exact.kind)))
            // Its turns between the points are in view too, short of those that would flatten the points.
            let lo = heights.min()!, hi = heights.max()!, across = (x.min()!, x.max()!)
            heights += (0...200).map { exact.value(across.0 + (across.1 - across.0) * Double($0) / 200) }.filter(\.isFinite).map { min(max($0, lo - (hi - lo)), hi + (hi - lo)) }
        }
        graph.frame = (room(x), room(heights))
        if let names {
            graph.titles = names
            d.note = ["Here x is \(names.x), and y is \(names.y).", d.note].compactMap { $0 }.joined(separator: " ")
        }
        d.graph = graph
        return d
    }
}

// The simplest curve through every point: the one with the fewest constants to choose. A line has two, and so
// have y = abˣ, y = axⁿ, y = a log x + b and y = a/x + b; a quadratic has three, and so has y = abˣ + c; and
// after those a cubic and upwards. Each is settled by as many points as it has constants, and is the answer
// where it meets all the others too. Worked in fractions, so that it passes through them exactly, and not to
// within a rounding.
struct ExactFit {
    let equation: Math
    let kind: String
    var degree: Int? = nil                // of a polynomial
    let steps: [Step]
    let value: (Double) -> Double
    var isLine: Bool { degree == 1 }

    private typealias Point = (x: Rational, y: Rational)
    private static let passes = "It passes through every point, and none of the simpler curves does."

    // Nil where two points stand one above another, and where the fractions would not fit.
    static func of(_ x: [Double], _ y: [Double]) -> ExactFit? {
        var points: [Point] = []
        for (a, b) in zip(x, y) {
            guard let a = Rational(decimal: a), let b = Rational(decimal: b) else { return nil }
            if let same = points.first(where: { $0.x == a }) { if same.y != b { return nil } } else { points.append((a, b)) }
        }
        guard points.count >= 2 else { return nil }
        let form = Form(whole: points.allSatisfy { $0.x.isWhole && $0.y.isWhole }), inOrder = points.sorted { $0.x.double < $1.x.double }
        var build = Polynomial(points, form)
        guard build.extend() else { return nil }
        if build.missed == nil { return build.fit }
        if let found = exponential(inOrder, form) ?? power(inOrder, form) ?? logarithmic(inOrder, form) ?? reciprocal(inOrder, form) {
            return ExactFit(equation: found.equation, kind: found.kind, steps: build.steps + found.steps, value: found.value)
        }
        build.steps.append(Step(label: "Testing the other curves with two constants", math: row(t("y = a"), .power(t("b"), t("x")), t(",  y = a"), .power(t("x"), t("n")), t(",  y = a ln x + b,  y = "), .fraction(t("a"), t("x")), t(" + b")),
                                note: "None of them passes through every point."))
        guard build.extend() else { return nil }
        if build.missed == nil { return build.fit }
        if let found = shifted(inOrder, form) {
            return ExactFit(equation: found.equation, kind: found.kind, steps: build.steps + found.steps, value: found.value)
        }
        while build.missed != nil { guard build.extend() else { return nil } }
        return build.fit
    }

    // MARK: How its numbers are written

    // As the points were typed: 0.35 beside decimals, 7/20 beside whole numbers; and a fraction where the decimal
    // does not end soon.
    private struct Form {
        let whole: Bool

        func ends(_ r: Rational) -> String? {
            r.isWhole ? r.description : whole ? nil : r.terminatingDecimal.flatMap { ($0.split(separator: ".").dropFirst().first?.count ?? 0) <= 4 ? $0 : nil }
        }
        func number(_ r: Rational) -> Math {
            if let decimal = ends(r) { return t(decimal) }
            return r.bottom > 1000 ? t(decimal(r.double)) : row(t(r.isNegative ? "−" : ""), .fraction(t("\(abs(r.top))"), t("\(r.bottom)")))
        }
        func text(_ r: Rational) -> String { number(r).plain }
        func inBrackets(_ r: Rational) -> String { r.isNegative || text(r).contains("/") ? "(\(text(r)))" : text(r) }
        // As the base of a power or beside another number: 2, (1/2), (−3).
        func base(_ r: Rational) -> Math { r.isNegative || ends(r) == nil ? .group(number(r)) : number(r) }
        func point(_ p: Point) -> String { "(\(text(p.x)), \(text(p.y)))" }
        // " + 3", " − 3", or nothing for 0.
        func added(_ r: Rational) -> Math { r.top == 0 ? t("") : row(t(r.isNegative ? " − " : " + "), number(r.isNegative ? -r : r)) }
        // a in front of something: nothing for 1, a sign for −1.
        func times(_ a: Rational, _ m: Math, dot: Bool) -> Math {
            a == .one ? m : a == -Rational.one ? row(t("−"), m) : row(number(a), t(dot || ends(a) == nil ? "·" : ""), m)
        }
        // rx/q, with its own sign: x, −x, x/2, 3x/2.
        func multiple(_ r: Rational, _ name: String) -> Math {
            let top = abs(r.top) == 1 ? name : "\(abs(r.top))\(name)"
            return row(t(r.isNegative ? "−" : ""), r.isWhole ? t(top) : .fraction(t(top), t("\(r.bottom)")))
        }

        // y = x³/6 − 2x + 1, highest power first: in decimals if they all end, and otherwise in fractions, or
        // rounded, with ≈, where one of those is too long to be read.
        func polynomial(_ curve: [Rational]) -> Math {
            let decimals = curve.allSatisfy { ends($0) != nil }, long = !decimals && curve.contains { $0.bottom > 1000 }
            var parts: [Math] = []
            for (k, c) in curve.enumerated().reversed() where c.top != 0 {
                parts.append(t(parts.isEmpty ? (c.isNegative ? "−" : "") : c.isNegative ? " − " : " + "))
                let size = c.isNegative ? -c : c
                let x: [Math] = k == 0 ? [] : k == 1 ? [t("x")] : [.power(t("x"), t("\(k)"))]
                func times(_ n: String) -> Math { k > 0 && n == "1" ? .row(x) : .row([t(n)] + x) }
                if decimals || size.isWhole { parts.append(times(ends(size)!)) }
                else if long { parts.append(times(decimal(size.double))) }
                else { parts.append(.fraction(times("\(size.top)"), t("\(size.bottom)"))) }
            }
            return .row([t(long ? "y ≈ " : "y = ")] + (parts.isEmpty ? [t("0")] : parts))
        }
    }

    // MARK: A line, a quadratic, and upwards

    // A line through two of the points, and then for the first point it misses one more term, which is zero at
    // each point already met; until none is missed. Only one curve of a given degree passes through so many
    // points, so that where one of that degree passes through them all, this is it.
    private struct Polynomial {
        let points: [Point], form: Form
        var curve: [Rational], product = [Rational.one], used: [Point], steps: [Step] = []
        var terms: [Double], missed: Point?

        init(_ points: [Point], _ form: Form) {
            (self.points, self.form) = (points, form)
            curve = [points[0].y]; used = [points[0]]; terms = [points[0].y.double]; missed = points[1]
        }

        private func at(_ x: Rational) -> Rational? {
            curve.reversed().reduce(Rational.zero as Rational?) { sum, c in sum.flatMap { $0 * x }.flatMap { $0 + c } }
        }

        // False where the numbers would not fit.
        mutating func extend() -> Bool {
            let k = used.count
            guard let p = missed, k <= 10, let here = at(p.x), let short = p.y - here,
                  let below = used.reduce(Rational.one as Rational?, { product, q in product.flatMap { a in (p.x - q.x).flatMap { a * $0 } } }),
                  let a = short / below else { return false }
            // (x − x₀)(x − x₁)…, multiplied out one bracket further, and a of it added.
            var longer = [Rational](repeating: .zero, count: k + 1)
            for (i, c) in product.enumerated() {
                guard let up = longer[i + 1] + c, let across = c * -used[k - 1].x, let same = longer[i] + across else { return false }
                longer[i + 1] = up; longer[i] = same
            }
            product = longer
            curve += [Rational](repeating: .zero, count: k + 1 - curve.count)
            for i in curve.indices { guard let c = product[i] * a, let sum = curve[i] + c else { return false }; curve[i] = sum }
            let brackets = used.map { $0.x.top == 0 ? "x" : "(x \($0.x.isNegative ? "+" : "−") \(form.text($0.x.isNegative ? -$0.x : $0.x)))" }.joined()
            used.append(p); terms.append(a.double)

            missed = nil
            var given = Rational.zero
            for q in points { guard let v = at(q.x) else { return false }; if v != q.y { missed = q; given = v; break } }
            let written = form.polynomial(curve)
            if k == 1, missed == nil {
                steps.append(Step(label: "Finding the gradient", math: row(t("m = "), .fraction(t("\(form.text(p.y)) − \(form.inBrackets(points[0].y))"), t("\(form.text(p.x)) − \(form.inBrackets(points[0].x))")), t(" = "), form.number(a))))
            }
            if k > 1, k <= 4 {
                let under = used.dropLast().map { "(\(form.text(p.x)) − \(form.inBrackets($0.x)))" }.joined()
                steps.append(Step(label: "Adding a\(brackets) to meet \(form.point(p))", math: row(t("a = "), .fraction(t("\(form.text(p.y)) − \(form.inBrackets(here))"), t(under)), t(" = "), form.number(a)),
                                  note: k == 2 ? "The term is zero at each point already met, so the curve still passes through those." : nil))
            }
            if k <= 4 {
                let verdict = missed.map { "At x = \(form.text($0.x)) it gives \(form.text(given)) and not \(form.text($0.y)), so no \(k == 1 ? "line" : "\(ExactFit.kind(k)) curve") passes through every point." }
                steps.append(Step(label: k == 1 ? "Testing the line through \(form.point(points[0])) and \(form.point(p))" : "Testing the \(ExactFit.kind(k))", math: written, note: verdict ?? (k == 1 ? "It passes through every point." : ExactFit.passes)))
            } else if missed == nil {
                steps.append(Step(label: "Continuing in the same way to degree \(k)", math: written, note: ExactFit.passes))
            }
            return true
        }

        var fit: ExactFit {
            // From the terms it was built of, which lose less to rounding than its powers of x.
            let nodes = used.map(\.x.double), terms = terms, k = used.count - 1
            return ExactFit(equation: form.polynomial(curve), kind: ExactFit.kind(k), degree: k, steps: steps,
                            value: { x in terms.indices.reversed().reduce(0) { $0 * (x - nodes[$1]) + terms[$1] } })
        }
    }

    private static func kind(_ k: Int) -> String { k < 6 ? ["", "linear", "quadratic", "cubic", "quartic", "quintic"][k] : "degree \(k)" }

    // MARK: The curves that are not polynomials

    // r to a power that need not be whole, where that is a fraction too: 8 to the 2/3 is 4. r is above zero.
    private static func raise(_ r: Rational, _ e: Rational) -> Rational? { abs(e.top) < 400 && e.bottom < 60 ? r.power(e.top)?.root(e.bottom) : nil }
    // Whether v = r^e, asked of whole powers of both, where nothing is rounded.
    private static func equals(_ v: Rational, _ r: Rational, _ e: Rational) -> Bool {
        guard abs(e.top) < 400, e.bottom < 400, let left = v.power(e.bottom), let right = r.power(e.top) else { return false }
        return left == right
    }

    // The two neighbours nearest by this measure put first, then the rest: the ratio between those is the smallest,
    // and its powers are the last to outgrow what a fraction can hold.
    private static func nearestFirst(_ p: [Point], _ apart: (Point, Point) -> Double) -> [Point] {
        guard p.count > 2, let i = (0..<p.count - 1).min(by: { apart(p[$0], p[$0 + 1]) < apart(p[$1], p[$1 + 1]) }) else { return p }
        return [p[i], p[i + 1]] + p[..<i] + p[(i + 2)...]
    }

    // y = abˣ: from one point to the next y is multiplied by r while x goes up by d, so that y = y₀ r^((x − x₀)/d).
    private static func exponential(_ all: [Point], _ form: Form, above c: Rational = .zero) -> ExactFit? {
        let p = nearestFirst(all) { $1.x.double - $0.x.double }
        guard p.count > 2, let y0 = p[0].y - c, let y1 = p[1].y - c, y0.top != 0, y1.top != 0, let r = y1 / y0, !r.isNegative, r != .one, let d = p[1].x - p[0].x else { return nil }
        for q in p.dropFirst(2) {
            guard let y = q.y - c, let v = y / y0, !v.isNegative, v.top != 0, let e = (q.x - p[0].x).flatMap({ $0 / d }), equals(v, r, e) else { return nil }
        }
        let x = t("x"), above = form.added(c), left = c.top == 0 ? "" : c.isNegative ? "y + \(form.text(-c))" : "y − \(form.text(c))"
        func body(_ a: Rational, _ base: Rational, _ e: Math) -> Math { row(form.times(a, .power(form.base(base), e), dot: true), above) }
        let ratio = row(.fraction(t(form.text(y1)), t(form.text(y0))), t(" = "), form.number(r))
        var steps = [Step(label: "Finding the base, for y = ab\u{02E3}" + (c.top == 0 ? "" : " + c"), math: d == .one ? row(t("b = "), ratio) : row(.power(t("b"), t(form.text(d))), t(" = "), ratio),
                          note: "From x = \(form.text(p[0].x)) to x = \(form.text(p[1].x)), \(left.isEmpty ? "y" : left) is multiplied by \(form.text(r)).")]
        let (a0, r0, x0, d0, c0) = (y0.double, r.double, p[0].x.double, d.double, c.double)
        let value: (Double) -> Double = { a0 * pow(r0, ($0 - x0) / d0) + c0 }
        // In the base b itself where that is a fraction, 2ˣ, and otherwise in r, 2^(x/3).
        let inverse = Rational.one / d, b = inverse.flatMap { raise(r, $0) }, equation: Math
        if let start = p[0].x / d, let scale = raise(r, start), let a = y0 / scale, let inverse {
            if x0 != 0 { steps.append(Step(label: "Finding a from \(form.point(p[0]))", math: row(t("a = "), .fraction(t(form.text(y0)), .power(form.base(b ?? r), b == nil ? form.number(start) : t(form.text(p[0].x)))), t(" = "), form.number(a)))) }
            equation = row(t("y = "), body(a, b ?? r, b == nil ? form.multiple(inverse, "x") : x))
        } else {
            let moved = p[0].x.isNegative ? "x + \(form.text(-p[0].x))" : "x − \(form.text(p[0].x))"
            equation = row(t("y = "), body(y0, r, d == .one ? t(moved) : .fraction(t(moved), t(form.text(d)))))
        }
        steps.append(Step(label: "Testing the exponential", math: equation, note: passes))
        return ExactFit(equation: equation, kind: "exponential", steps: steps, value: value)
    }

    // y = abˣ + c: over three points evenly spaced, y − c is multiplied by the same number twice, which gives c.
    private static func shifted(_ p: [Point], _ form: Form) -> ExactFit? {
        guard p.count > 3, p.count <= 40 else { return nil }
        for i in p.indices { for j in p.indices where j > i { for k in p.indices where k > j {
            guard let d = p[j].x - p[i].x, let e = p[k].x - p[j].x, d == e else { continue }
            let (u, v, w) = (p[i].y, p[j].y, p[k].y)
            guard let ends = u * w, let square = v * v, let top = ends - square, let sum = u + w, let twice = v + v, let below = sum - twice, let c = top / below,
                  let found = exponential(p, form, above: c) else { return nil }
            let middle = Step(label: "Finding c from the points at x = \(form.text(p[i].x)), \(form.text(p[j].x)) and \(form.text(p[k].x))",
                              math: row(t("c = "), .fraction(t("\(form.inBrackets(u)) × \(form.inBrackets(w)) − \(form.inBrackets(v))²"), t("\(form.text(u)) + \(form.inBrackets(w)) − 2 × \(form.inBrackets(v))")), t(" = "), form.number(c)),
                              note: "They are evenly spaced, so y − c is multiplied by the same number each time.")
            return ExactFit(equation: found.equation, kind: found.kind, steps: [middle] + found.steps, value: found.value)
        } } }
        return nil
    }

    // y = axⁿ: the logarithms of the ratios give n, and whole powers of them then settle whether it is so.
    private static func power(_ all: [Point], _ form: Form) -> ExactFit? {
        // The origin is on every one of them whose power is above zero, and says no more than that.
        let p = all.filter { $0.x.top != 0 }.sorted { ($0.x.isNegative ? 1 : 0, abs($0.x.double)) < ($1.x.isNegative ? 1 : 0, abs($1.x.double)) }, origin = p.count < all.count
        guard all.count > 2, p.count > 1, all.allSatisfy({ ($0.y.top == 0) == ($0.x.top == 0) }), let y0 = p.first?.y,
              let other = p.dropFirst().first(where: { abs($0.x.double) != abs(p[0].x.double) }), let r = other.x / p[0].x, let v = other.y / y0 else { return nil }
        let slope = log(abs(v.double)) / log(abs(r.double))
        guard let bottom = (1...12).first(where: { abs(slope * Double($0) - (slope * Double($0)).rounded()) < 1e-9 }), let top = Int(fitting: (slope * Double(bottom)).rounded()), let n = Rational(top, bottom),
              n.top != 0, !origin || !n.isNegative, n.isWhole || !p.contains(where: { $0.x.isNegative }) else { return nil }
        for q in p { guard let a = q.y / y0, let b = q.x / p[0].x, equals(a, b, n) else { return nil } }

        let size = n.isNegative ? -n : n, isRoot = size.top == 1 && size.bottom > 1
        func raised(_ m: Math) -> Math { size == .one ? m : isRoot ? (size.bottom == 2 ? .root(m) : .radical(m, index: t("\(size.bottom)"))) : .power(m, size.isWhole ? t("\(size.top)") : form.number(size)) }
        let scale = n.isWhole ? p[0].x.power(n.top) : raise(p[0].x, n), equation: Math
        var steps = [Step(label: "Finding the power, for y = ax\u{207F}", math: row(t("n = "), .fraction(t("ln \(form.inBrackets(v.isNegative ? -v : v))"), t("ln \(form.inBrackets(r.isNegative ? -r : r))")), t(" = "), form.number(n)),
                          note: "From x = \(form.text(p[0].x)) to x = \(form.text(other.x)), x is multiplied by \(form.text(r)) and y by \(form.text(v)).")]
        if let scale, let a = y0 / scale {
            steps.append(p[0].x == .one ? Step(label: "Finding a from \(form.point(p[0]))", math: row(t("a = "), form.number(a)), note: "1 to any power is 1, so a is y where x = 1.")
                         : Step(label: "Finding a from \(form.point(p[0]))", math: row(t("a = "), .fraction(t(form.text(y0)), .power(form.base(p[0].x), form.number(n))), t(" = "), form.number(a))))
            if n.isNegative {
                let under = raised(t("x")), top = abs(a.top)
                equation = row(t("y = " + (a.isNegative ? "−" : "")), form.ends(a).map { .fraction(t($0.replacingOccurrences(of: "−", with: "")), under) } ?? .fraction(t("\(top)"), row(t("\(a.bottom)"), under)))
            } else { equation = row(t("y = "), form.times(a, raised(t("x")), dot: false)) }
        } else {
            let part = Math.fraction(t("x"), t(form.text(p[0].x)))
            equation = row(t("y = "), form.times(y0, isRoot && !n.isNegative ? raised(part) : .power(.group(part), form.number(n)), dot: false))
        }
        // x² is a quadratic, and x³ a cubic, however it was come by.
        let kind = n.isWhole && n.top > 1 ? kind(n.top) : n == -Rational.one ? "reciprocal" : "power"
        steps.append(Step(label: "Testing the power", math: equation, note: passes))
        let (a0, x0, e) = (y0.double, p[0].x.double, n.double)
        return ExactFit(equation: equation, kind: kind, steps: steps, value: { a0 * pow($0 / x0, e) })
    }

    // y = a log x + b: the exponential the other way about, y going up by d each time x is multiplied by r.
    private static func logarithmic(_ all: [Point], _ form: Form) -> ExactFit? {
        guard all.count > 2, all.allSatisfy({ $0.x.top > 0 }) else { return nil }
        let p = nearestFirst(all) { $1.x.double / $0.x.double }
        guard let r = p[1].x / p[0].x, let d = p[1].y - p[0].y, d.top != 0 else { return nil }
        for q in p.dropFirst(2) {
            guard let v = q.x / p[0].x, let e = (q.y - p[0].y).flatMap({ $0 / d }), equals(v, r, e) else { return nil }
        }
        // In the smallest whole base there is: log₂ and not log₄.
        var base = r, rise = d
        for k in (2...12).reversed() { if let small = r.root(k), let part = d / Rational(k)! { base = small; rise = part; break } }
        let sign = base.isWhole ? form.text(base).map { String(UnicodeScalar(0x2080 + UInt32($0.wholeNumberValue ?? 0))!) }.joined() : ""
        // b is what is left where x₀ is itself a power of the base, and otherwise x is measured in x₀.
        let turns = log(p[0].x.double) / log(base.double), whole = Rational(Int(fitting: turns.rounded()) ?? 0)!
        let settled = equals(p[0].x, base, whole)
        guard let taken = settled ? whole * rise : Rational.zero, let b = p[0].y - taken else { return nil }
        let inside: Math = settled ? t("x") : .group(.fraction(t("x"), t(form.text(p[0].x))))
        let logarithm = base.isWhole ? row(t("log\(sign)" + (settled ? " " : "")), inside) : .fraction(row(t("ln" + (settled ? " " : "")), inside), t("ln \(form.inBrackets(base))"))
        let equation = row(t("y = "), form.times(rise, logarithm, dot: false), form.added(b))
        let steps = [Step(label: "Finding how y rises, for y = a log x + b", math: row(t("a = "), form.number(rise), t(base.isWhole ? ",  to base \(form.text(base))" : ",  over ln \(form.inBrackets(base))")),
                          note: "Each time x is multiplied by \(form.text(base)), y \(rise.isNegative ? "falls" : "rises") by \(form.text(rise.isNegative ? -rise : rise))."),
                     Step(label: "Testing the logarithm", math: equation, note: passes)]
        let (x0, y0, r0, d0) = (p[0].x.double, p[0].y.double, log(r.double), d.double)
        return ExactFit(equation: equation, kind: "logarithmic", steps: steps, value: { y0 + d0 * log($0 / x0) / r0 })
    }

    // y = a/x + b: a line, in 1/x.
    private static func reciprocal(_ p: [Point], _ form: Form) -> ExactFit? {
        guard p.count > 2, p.allSatisfy({ $0.x.top != 0 }), let u0 = Rational.one / p[0].x, let u1 = Rational.one / p[1].x, let run = u1 - u0, let rise = p[1].y - p[0].y, let a = rise / run, a.top != 0,
              let b = (a * u0).flatMap({ p[0].y - $0 }) else { return nil }
        for q in p { guard let y = (a / q.x).flatMap({ $0 + b }), y == q.y else { return nil } }
        let equation = row(t("y = " + (a.isNegative ? "−" : "")), form.ends(a).map { .fraction(t($0.replacingOccurrences(of: "−", with: "")), t("x")) } ?? .fraction(t("\(abs(a.top))"), t("\(a.bottom)x")), form.added(b))
        let steps = [Step(label: "Finding a, for y = a/x + b", math: row(t("a = "), .fraction(t("\(form.text(p[1].y)) − \(form.inBrackets(p[0].y))"), t("1/\(form.inBrackets(p[1].x)) − 1/\(form.inBrackets(p[0].x))")), t(" = "), form.number(a)),
                          note: "It is a line in 1/x, with a for its gradient."),
                     Step(label: "Testing the reciprocal", math: equation, note: passes)]
        let (a0, b0) = (a.double, b.double)
        return ExactFit(equation: equation, kind: "reciprocal", steps: steps, value: { a0 / $0 + b0 })
    }
}
