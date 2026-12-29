import Foundation

// Measurements with their uncertainties, 5.0 ± 0.1, worked out as a report of an experiment has it:
// absolute uncertainties add where values are added or taken away, percentage ones where they are
// multiplied or divided, a power multiplies the percentage, and any other function takes half its
// range. The answer has its uncertainty to one significant figure, and is given to the same place.
//
// (5.0±0.1)*(2.0±0.05), 5.0+/-0.1, 9.81±2%, \pm. The ± holds more tightly than any operation, so
// that 5.0±0.1 * 2.0±0.05 is a product of two measurements. 5+-3 stays 2.
struct Uncertain {
    let typeset: Math
    let result: Quantity
    let steps: [Step]
    let measurements: Int

    struct Quantity {
        var value: Double
        var error: Double                  // absolute
        var parts: [Int: Double] = [:]     // what each measurement, by its place, adds to it: ∂f/∂x · Δx
        var math: Math
        var single = true                  // needs no brackets
        var isExact: Bool { error == 0 }
        var share: Double { abs(error / value) }
    }

    static func parse(_ typed: String) -> Uncertain? {
        var text = typed.replacingOccurrences(of: "\\pm", with: "±").replacingOccurrences(of: "+/-", with: "±").replacingOccurrences(of: "+/−", with: "±")
        guard text.contains("±") else { return nil }
        if text.contains("\\") { text = Latex.plain(text) }
        text = text.trimmingCharacters(in: .whitespaces)
        text = text.replacingOccurrences(of: "\\s*=\\s*\\??$", with: "", options: .regularExpression)
        var reader = Reader(text)
        guard let result = reader.all(), reader.measured > 0, result.value.isFinite, result.error.isFinite else { return nil }
        return Uncertain(typeset: result.math, result: result, steps: reader.steps, measurements: reader.measured)
    }

    // Four significant figures, for what is on the way to the answer.
    private static func short(_ x: Double) -> String { decimal(Double(String(format: "%.4g", x)) ?? x) }
    private static func bracketed(_ x: Double) -> String { x < 0 ? "(\(short(x)))" : short(x) }
    private static func percent(_ share: Double) -> String { short(share * 100) + "%" }

    // 10.0 ± 0.5: the uncertainty to one figure and the value to the same place; 1230 ± 50;
    // (6.67 ± 0.02)×10⁻¹¹ where it would be a row of noughts.
    static func written(_ value: Double, _ error: Double) -> String {
        guard error > 0 else { return decimal(value) }
        let size = max(abs(value), error), power = Int(floor(log10(size) + 1e-12))
        if power >= 6 || power <= -4 {
            let scale = pow(10, Double(power))
            return "(\(written(value / scale, error / scale)))×10\(power < 0 ? "⁻" : "")\(superscript(abs(power)))"
        }
        var place = Int(floor(log10(error) + 1e-12))
        var unit = pow(10, Double(place))
        let rounded = (error / unit + 1e-9).rounded() * unit
        if rounded >= 10 * unit * (1 - 1e-9) { place += 1; unit *= 10 }
        let shown = (value / unit).rounded() * unit, places = max(0, -place)
        func fixed(_ x: Double) -> String { String(format: "%.\(places)f", x == 0 ? 0 : x).replacingOccurrences(of: "-", with: "−") }
        return "\(fixed(shown)) ± \(fixed(rounded))"
    }

    var answer: String { Uncertain.written(result.value, result.error) }

    var solution: Solution {
        guard result.value != 0 else { return Solution(exact: "= " + answer, approx: nil) }
        return Solution(exact: "= " + answer, approx: "Percentage uncertainty \(Uncertain.percent(result.share))")
    }

    var copyText: String { answer.replacingOccurrences(of: "−", with: "-") }

    var details: Details {
        var all = steps
        let final = t("= " + answer)
        all.append(Step(label: "Rounding the uncertainty to one significant figure", math: final,
                        note: "The value is \(Uncertain.short(result.value)) and its uncertainty \(Uncertain.short(result.error)); the value is given to the same place as its uncertainty."))
        var note: String?
        let quadrature = result.parts.values.reduce(0) { $0 + $1 * $1 }.squareRoot()
        if measurements > 1, quadrature > 0, quadrature.isFinite {
            note = "This is the greatest the uncertainty can be. Were the errors independent and random, they might be combined in quadrature instead, which gives \(Uncertain.written(result.value, quadrature))."
        }
        return Details(name: "", equation: typeset, steps: all, solutions: [final], note: note, f: { _ in .nan }, roots: [])
    }

    // Reads and works out together, writing a step for each operation on something uncertain.
    private struct Reader {
        private let chars: [Character]
        private var at = 0
        var steps: [Step] = []
        var measured = 0

        init(_ text: String) {
            var s = text
            for (from, to) in [("−", "-"), ("×", "*"), ("·", "*"), ("⋅", "*"), ("÷", "/"), ("**", "^"), ("（", "("), ("）", ")"), ("²", "^2"), ("³", "^3"), ("√", "sqrt"), ("π", "pi")] {
                s = s.replacingOccurrences(of: from, with: to)
            }
            chars = Array(s)
        }

        private mutating func skip() { while at < chars.count, chars[at] == " " { at += 1 } }
        private mutating func peek() -> Character? { skip(); return at < chars.count ? chars[at] : nil }
        private mutating func take(_ c: Character) -> Bool { if peek() == c { at += 1; return true }; return false }

        mutating func all() -> Quantity? {
            guard let q = sum(), peek() == nil else { return nil }
            return q
        }

        private mutating func sum() -> Quantity? {
            guard var left = product() else { return nil }
            while let c = peek(), c == "+" || c == "-" {
                at += 1
                guard let right = product() else { return nil }
                left = added(left, right, minus: c == "-")
            }
            return left
        }

        private mutating func product() -> Quantity? {
            guard var left = signed() else { return nil }
            while let c = peek() {
                if c == "*" || c == "/" {
                    at += 1
                    guard let right = signed(), let q = multiplied(left, right, dividing: c == "/") else { return nil }
                    left = q
                } else if c == "(" || c.isLetter {
                    guard let right = power(), let q = multiplied(left, right, dividing: false) else { return nil }
                    left = q
                } else { break }
            }
            return left
        }

        private mutating func signed() -> Quantity? {
            guard take("-") else { return power() }
            guard var q = signed() else { return nil }
            q.value = -q.value; q.parts = q.parts.mapValues { -$0 }; q.math = row(t("−"), inBrackets(q)); q.single = false
            return q
        }

        private mutating func power() -> Quantity? {
            guard let base = primary() else { return nil }
            guard take("^") else { return base }
            guard let exponent = signed(), exponent.isExact else { return nil }
            return raised(base, to: exponent)
        }

        private mutating func primary() -> Quantity? {
            guard let c = peek() else { return nil }
            if c == "(" {
                at += 1
                guard var q = sum(), take(")") else { return nil }
                if !q.single { q.math = .group(q.math); q.single = true }
                return q
            }
            if c.isASCII, c.isLetter {
                var name = ""
                while at < chars.count, chars[at].isASCII, chars[at].isLetter { name.append(chars[at]); at += 1 }
                if name == "pi" { return Quantity(value: .pi, error: 0, math: t("π")) }
                guard ["sqrt", "sin", "cos", "tan", "asin", "acos", "atan", "ln", "log", "exp"].contains(name), let argument = primary() else { return nil }
                return called(name, argument)
            }
            return measurement()
        }

        private mutating func number() -> (value: Double, text: String)? {
            skip()
            let start = at
            while at < chars.count, chars[at].isASCII, chars[at].isNumber || chars[at] == "." { at += 1 }
            guard at > start else { return nil }
            if at < chars.count, chars[at] == "e" || chars[at] == "E" {
                var end = at + 1
                if end < chars.count, chars[end] == "-" || chars[end] == "+" { end += 1 }
                if end < chars.count, chars[end].isASCII, chars[end].isNumber {
                    while end < chars.count, chars[end].isASCII, chars[end].isNumber { end += 1 }
                    at = end
                }
            }
            let text = String(chars[start..<at])
            return Double(text).map { ($0, text.contains("e") || text.contains("E") ? decimal($0) : text) }
        }

        // 5.0, 5.0 ± 0.1, 5.0 ± 2%, 30 ± 1°.
        private mutating func measurement() -> Quantity? {
            guard let (value, text) = number() else { return nil }
            guard take("±") else {
                let degrees = take("°")
                return Quantity(value: degrees ? value * .pi / 180 : value, error: 0, math: t(text + (degrees ? "°" : "")))
            }
            guard let (error, errorText) = number() else { return nil }
            var absolute = error, mark = ""
            if take("%") { absolute = abs(value) * error / 100; mark = "%" }
            let scale: Double
            if take("°") { scale = .pi / 180; mark += "°" } else { scale = 1 }
            measured += 1
            return Quantity(value: value * scale, error: absolute * scale, parts: [measured: absolute * scale],
                            math: t("\(text) ± \(errorText)\(mark)"), single: false)
        }

        // MARK: The rules

        private func inBrackets(_ q: Quantity) -> Math { q.single ? q.math : .group(q.math) }

        private mutating func added(_ a: Quantity, _ b: Quantity, minus: Bool) -> Quantity {
            let value = minus ? a.value - b.value : a.value + b.value, error = a.error + b.error, sign = minus ? "−" : "+"
            if !a.isExact, !b.isExact {
                steps.append(Step(label: "Adding the absolute uncertainties", math: t("\(short(a.error)) + \(short(b.error)) = \(short(error))"),
                                  note: "The value is \(short(a.value)) \(sign) \(bracketed(b.value)) = \(short(value))." + (minus ? " Uncertainties add even where the values are taken away." : "")))
            } else if !(a.isExact && b.isExact) {
                steps.append(Step(label: minus ? "Subtracting" : "Adding", math: t("\(short(a.value)) \(sign) \(bracketed(b.value)) = \(short(value))"),
                                  note: "An exact number leaves the absolute uncertainty as it was, \(short(error))."))
            }
            return Quantity(value: value, error: error, parts: a.parts.merging(b.parts.mapValues { minus ? -$0 : $0 }, uniquingKeysWith: +),
                            math: row(a.math.isMeasurement ? .group(a.math) : a.math, t(" \(sign) "), inBrackets(b)), single: false)
        }

        private mutating func multiplied(_ a: Quantity, _ b: Quantity, dividing: Bool) -> Quantity? {
            guard !dividing || b.value != 0 else { return nil }
            let value = dividing ? a.value / b.value : a.value * b.value, sign = dividing ? "÷" : "×"
            // From the rule for percentages, multiplied through by the value, so that it holds at 0 too.
            let error = dividing ? (a.error + abs(value) * b.error) / abs(b.value) : abs(b.value) * a.error + abs(a.value) * b.error
            let worked = "\(short(a.value)) \(sign) \(bracketed(b.value)) = \(short(value))"
            if !a.isExact, !b.isExact {
                if value != 0 {
                    steps.append(Step(label: "Adding the percentage uncertainties", math: t("\(percent(a.share)) + \(percent(b.share)) = \(percent(a.share + b.share))"),
                                      note: "\(short(a.error)) in \(short(abs(a.value))) is \(percent(a.share)), and \(short(b.error)) in \(short(abs(b.value))) is \(percent(b.share))."))
                    steps.append(Step(label: "Changing it back to an absolute uncertainty", math: t("\(percent(a.share + b.share)) × \(short(abs(value))) = \(short(error))"), note: "The value is \(worked)."))
                } else {
                    steps.append(Step(label: "Multiplying each uncertainty by the other value", math: t("Δ = \(short(error))"), note: "The value is 0, of which there is no percentage."))
                }
            } else if !(a.isExact && b.isExact) {
                steps.append(Step(label: dividing ? "Dividing" : "Multiplying", math: t(worked), note: value == 0 || dividing && a.isExact
                    ? "The percentage uncertainty is unchanged by an exact number, which makes the absolute uncertainty \(short(error))."
                    : "An exact number multiplies or divides the absolute uncertainty as it does the value: \(short(error))."))
            }
            var parts = a.parts.mapValues { dividing ? $0 / b.value : $0 * b.value }
            parts.merge(b.parts.mapValues { dividing ? -$0 * value / b.value : $0 * a.value }, uniquingKeysWith: +)
            func bare(_ q: Quantity) -> Math { q.math }
            let math = dividing ? Math.fraction(bare(a), bare(b)) : row(inBrackets(a), t(" × "), inBrackets(b))
            return Quantity(value: value, error: error, parts: parts, math: math, single: dividing)
        }

        private mutating func raised(_ a: Quantity, to b: Quantity) -> Quantity? {
            let n = b.value, value = pow(a.value, n)
            guard value.isFinite else { return nil }
            let math = Math.power(inBrackets(a), b.math)
            guard !a.isExact else { return Quantity(value: value, error: 0, math: math) }
            guard a.value != 0 else { return nil }
            return scaled(a, by: n, shown: short(abs(n)), value: value, math: math, label: "Multiplying the percentage uncertainty by the power")
        }

        private mutating func scaled(_ a: Quantity, by n: Double, shown: String, value: Double, math: Math, label: String) -> Quantity {
            let share = abs(n) * a.share, error = share * abs(value)
            steps.append(Step(label: label, math: t("\(shown) × \(percent(a.share)) = \(percent(share))"),
                              note: "The value is \(short(value)), so the absolute uncertainty is \(percent(share)) × \(short(abs(value))) = \(short(error))."))
            return Quantity(value: value, error: error, parts: a.parts.mapValues { $0 * n * value / a.value }, math: math)
        }

        private mutating func called(_ name: String, _ a: Quantity) -> Quantity? {
            let math = name == "sqrt" ? Math.root(a.math) : row(t(name), .group(a.math))
            let f: (Double) -> Double = name == "ln" ? { log($0) } : name == "log" ? { log10($0) } : { Functions.apply(name, $0) }
            let value = f(a.value)
            guard value.isFinite else { return nil }
            guard !a.isExact else { return Quantity(value: value, error: 0, math: math) }
            if name == "sqrt" {
                guard a.value > 0 else { return nil }
                return scaled(a, by: 0.5, shown: "½", value: value, math: math, label: "Halving the percentage uncertainty for the square root")
            }
            let high = f(a.value + a.error), low = f(a.value - a.error), error = abs(high - low) / 2
            guard error.isFinite else { return nil }
            steps.append(Step(label: "Taking half the range of \(name)", math: t("(\(short(max(high, low))) − \(bracketed(min(high, low))))/2 = \(short(error))"),
                              note: "These are \(name) at the two ends of the measurement; at its middle it is \(short(value))."))
            let h = max(abs(a.value), 1) * 1e-6, slope = (f(a.value + h) - f(a.value - h)) / (2 * h)
            return Quantity(value: value, error: error, parts: a.parts.mapValues { $0 * slope }, math: math)
        }
    }
}

private extension Math {
    var isMeasurement: Bool { if case .text(let s) = self { s.contains("±") } else { false } }
}
