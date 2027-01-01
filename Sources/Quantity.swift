import Foundation

// Quantities multiplied and divided, each with its unit: 10 m / 2 s is 5 m/s, and no product of the letters
// m and s; 5 kg * 9.8 m/s^2 is 49 N; 100 km / 2 h is 50 km/h. The units are kept as they were typed, those of
// one kind made the same, and named together where they have a name.
//
// A letter straight after a number is algebra, 10m/2s, unless something in it can only be a unit, 5kg or 100km.
struct Quantity {
    struct Part { var unit: Units.Unit; var name: String; var power: Int }
    struct Factor { var amount: Double; var parts: [Part]; var text: String; var divides: Bool }

    // Units that no one would take for letters multiplied, as mg and ms might be.
    private static let plain: Set<String> = ["km", "cm", "mm", "kg", "kJ", "kW", "MW", "kWh", "Hz", "kHz", "MHz", "GHz", "kPa", "MPa", "Pa", "kN", "min", "hr", "eV", "mph", "kV", "mA", "kΩ", "Ω", "ohm", "ohms"]
    // Letters met in algebra far more often than as a tonne, a bit, a day, a litre or a byte.
    private static let doubtful: Set<String> = ["t", "b", "d", "l", "B", "h"]

    static func parse(_ text: String) -> Conversion? {
        guard text.count <= 80, text.contains(where: \.isNumber), !text.contains(where: { "=,;<>()[]{}|&!?%$#'\"±".contains($0) }) else { return nil }
        // 100 km / 2 h to m/s: what is wanted is after the last connector.
        if let r = text.range(of: "\\s+(?:to|in|into|as)\\s+(?=[^0-9\\s])", options: [.regularExpression, .backwards, .caseInsensitive]),
           case let target = String(text[r.upperBound...]).trimmingCharacters(in: .whitespaces), target.count <= 24,
           let factors = factors(String(text[..<r.lowerBound])) { return worked(factors, typed: text, target: target) }
        return factors(text).flatMap { worked($0, typed: text, target: nil) }
    }

    // MARK: Reading

    private static let number = try! NSRegularExpression(pattern: "^\\s*(-?[0-9]+(?:\\.[0-9]+)?(?:[eE][-+]?[0-9]+)?)(\\s*)")
    private static let unit = try! NSRegularExpression(pattern: "^[A-Za-zµΩ°]+(?:\\^?-?[0-9]+|[⁻⁰¹²³⁴⁵⁶⁷⁸⁹]+)?(?:(?:\\s*/\\s*|\\s*·\\s*|\\s+)[A-Za-zµΩ°]+(?:\\^?-?[0-9]+|[⁻⁰¹²³⁴⁵⁶⁷⁸⁹]+)?)*")
    private static let sign = try! NSRegularExpression(pattern: "^\\s*([*×·/÷])\\s*(?=-?[0-9])")

    private static func factors(_ typed: String) -> [Factor]? {
        // × typed as a letter between two quantities, 5 m x 3 m.
        var rest = typed.replacingOccurrences(of: "\\s[xX]\\s+(?=[0-9])", with: " * ", options: .regularExpression).replacingOccurrences(of: " per ", with: "/")
        func take(_ pattern: NSRegularExpression) -> [String]? {
            let ns = rest as NSString
            guard let m = pattern.firstMatch(in: rest, range: NSRange(location: 0, length: ns.length)) else { return nil }
            let groups = (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
            rest = ns.substring(from: m.range.length)
            return groups
        }
        var out: [Factor] = [], divides = false, spaced = true
        while true {
            guard let n = take(number), let amount = Double(n[1]) else { return nil }
            var parts: [Part] = []
            if let u = take(unit) {
                guard let read = Quantity.parts(u[0]) else { return nil }
                parts = read
                if n[2].isEmpty { spaced = false }
            }
            out.append(Factor(amount: amount, parts: parts, text: decimal(amount) + (parts.isEmpty ? "" : " " + name(parts)), divides: divides))
            if rest.trimmingCharacters(in: .whitespaces).isEmpty { break }
            guard let s = take(sign) else { return nil }
            divides = s[1] == "/" || s[1] == "÷"
        }
        guard (2...8).contains(out.count) else { return nil }
        let names = out.flatMap { $0.parts.map(\.name) }, withUnits = out.filter { !$0.parts.isEmpty }.count
        guard withUnits > 0 else { return nil }
        let certain = names.contains { plain.contains($0) }
        guard certain || spaced && (withUnits > 1 && !names.allSatisfy(doubtful.contains) || names.contains { $0.count > 1 }) else { return nil }
        return out
    }

    // km/h, m s^-2, kg·m²: each unit with its power, a mile an hour as two units.
    private static func parts(_ typed: String) -> [Part]? {
        var out: [Part] = [], below = false
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-"]
        let text = String(typed.map { raised[$0] ?? $0 })
        let pattern = try! NSRegularExpression(pattern: "(/)|([A-Za-zµΩ°]+)\\^?(-?[0-9]+)?")
        let ns = text as NSString
        for m in pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if m.range(at: 1).location != NSNotFound { if below { return nil }; below = true; continue }
            let name = ns.substring(with: m.range(at: 2))
            guard let power = m.range(at: 3).location == NSNotFound ? 1 : Int(ns.substring(with: m.range(at: 3))), power != 0, abs(power) <= 9 else { return nil }
            let run: [(String, Int)] = ["mph": [("mi", 1), ("h", -1)], "kph": [("km", 1), ("h", -1)], "kmh": [("km", 1), ("h", -1)], "kmph": [("km", 1), ("h", -1)], "mps": [("m", 1), ("s", -1)]][name] ?? [(name, 1)]
            for (one, p) in run {
                guard let unit = Units.named(one), unit.kind != .temperature else { return nil }
                out.append(Part(unit: unit, name: Units.short(one, unit), power: p * power * (below ? -1 : 1)))
            }
        }
        return out.isEmpty ? nil : out
    }

    // MARK: Working

    // m/s, kg/m³; with more than one below, kg m s⁻².
    static func name(_ parts: [Part]) -> String {
        let above = parts.filter { $0.power > 0 }, below = parts.filter { $0.power < 0 }
        func written(_ p: Part, _ power: Int) -> String { p.name + (power == 1 ? "" : Units.raised(power)) }
        if above.count >= 1, below.count == 1 { return above.map { written($0, $0.power) }.joined(separator: " ") + "/" + written(below[0], -below[0].power) }
        return (above + below).map { written($0, $0.power) }.joined(separator: " ")
    }

    private static func rounded(_ v: Double) -> Double { Double(String(format: "%.12g", v)) ?? v }
    private static func line(_ v: Double, _ unit: String) -> String { "\(shownWhole(v) ? "=" : "≈") \(decimal(v))\(unit.isEmpty ? "" : " " + unit)" }

    private static func worked(_ factors: [Factor], typed: String, target: String?) -> Conversion? {
        var value = 1.0, parts: [Part] = [], steps: [Step] = [], numbers: [(String, Bool)] = [], shownNumbers = true
        for f in factors {
            guard !f.divides || f.amount != 0 else { return nil }
            value = f.divides ? value / f.amount : value * f.amount
            var amount = f.amount
            for p in f.parts {
                let power = f.divides ? -p.power : p.power
                // Of one kind with a unit there already, 60 km/h × 30 min: made the same, and the powers added.
                if let k = parts.firstIndex(where: { $0.unit.kind == p.unit.kind }) {
                    let ratio = p.unit.factor / parts[k].unit.factor
                    if abs(ratio - 1) > 1e-12 {
                        value *= pow(ratio, Double(power))
                        if f.parts.count == 1, p.power == 1 { amount *= ratio } else { shownNumbers = false }
                        let alone = f.parts.count == 1 && p.power == 1, (n, from, to) = alone ? (f.amount * ratio, "\(decimal(f.amount)) \(p.name)", parts[k].name) : ratio < 1 ? (1 / ratio, "1 \(parts[k].name)", p.name) : (ratio, "1 \(p.name)", parts[k].name)
                        let step = Step(label: "Converting \(p.name) to \(parts[k].name)", math: t("\(from) \(shownWhole(rounded(n)) ? "=" : "≈") \(decimal(rounded(n))) \(to)"))
                        if !steps.contains(where: { $0.label == step.label }) { steps.append(step) }
                    }
                    parts[k].power += power
                } else { parts.append(Part(unit: p.unit, name: p.name, power: power)) }
            }
            numbers.append((decimal(rounded(amount)), f.divides))
        }
        parts.removeAll { $0.power == 0 }
        value = rounded(value)
        guard value.isFinite else { return nil }

        // In SI, and what its dimensions are called there.
        var dimension = Units.Dimension(), scale = 1.0
        for p in parts {
            guard let (d, s) = Units.dimension(p.unit.kind) else { return nil }
            dimension = dimension + d * p.power
            scale *= pow(p.unit.factor * s, Double(p.power))
        }
        let written = name(parts), si = rounded(value * scale), coherent = abs(scale - 1) < 1e-12
        let named = parts.count > 1 ? Units.derived(dimension) : nil

        var asked = Math.row([])
        for (k, f) in factors.enumerated() { asked = row(asked, t((k == 0 ? "" : f.divides ? " ÷ " : " × ") + f.text)) }
        func joined(_ words: [(String, Bool)]) -> String { words.enumerated().map { k, w in (k == 0 ? "" : w.1 ? " ÷ " : " × ") + w.0 }.joined() }
        let units = factors.filter { !$0.parts.isEmpty }.map { (name($0.parts), $0.divides) }
        if units.count > 1 || units.first!.1 { steps.append(Step(label: "Combining the units", math: t((units.first!.1 ? "1 ÷ " : "") + joined(units.map { ($0.0.contains("/") || $0.0.contains(" ") ? "(\($0.0))" : $0.0, $0.1) }) + " = " + (parts.isEmpty ? "1" : written)),
                          note: parts.isEmpty ? "The units cancel, and the answer is a number." : nil)) }
        steps.append(Step(label: "Combining the numbers", math: t((shownNumbers ? joined(numbers) + " " : "") + line(value, ""))))

        var answer = (value: value, unit: written), beneath: String?
        if let target {
            guard let to = Units.readings(target).filter({ $0.dimension == dimension }).min(by: { $0.pieces < $1.pieces }), !parts.isEmpty else { return nil }
            answer = (rounded(value * scale / to.factor), target.contains("/") ? target : to.name)
            beneath = line(value, written)
            steps.append(Step(label: "Converting to \(answer.unit)", math: t("1 \(written) \(shownWhole(scale / to.factor) ? "=" : "≈") \(decimal(rounded(scale / to.factor))) \(answer.unit)")))
        } else if let named {
            // A newton metre is a joule only where it is work, and a moment is left in N m.
            let moment = Set(parts.map { "\($0.name)\($0.power)" }) == ["N1", "m1"]
            if coherent, !moment { answer = (value, named); beneath = line(value, written) }
            else { beneath = line(si, named) + (moment ? " where it is work done" : "") }
            steps.append(Step(label: "Naming the unit", math: t("1 \(written) \(shownWhole(rounded(scale)) ? "=" : "≈") \(decimal(rounded(scale))) \(named)")))
        } else if !coherent, parts.count > 1, let base = Units.base(dimension) {
            beneath = line(si, base)
        }
        let shown = line(answer.value, answer.unit)
        steps.append(Step(label: "Hence", math: t(shown)))
        let d = Details(name: "", equation: asked, steps: steps, solutions: [t(shown)] + (beneath.map { [t($0)] } ?? []), note: nil, f: { _ in .nan }, roots: [])
        var c = Conversion(value: answer.value, text: shown, approx: beneath, details: d)
        c.copy = String(format: "%.12g", answer.value)
        return c
    }
}

extension Units {
    static func named(_ typed: String) -> Unit? { exactly(typed) }
    // metres as m, hours as h: the short name it goes by.
    static func short(_ typed: String, _ unit: Unit) -> String { typed.count <= 4 && typed != "mins" && typed != "hrs" && typed != "secs" ? typed : unit.name }

    // The unit a product comes to, by its dimensions, in SI.
    static func derived(_ d: Dimension) -> String? {
        let names: [(Dimension, String)] = [
            (Dimension(l: 1, m: 1, t: -2), "N"), (Dimension(l: 2, m: 1, t: -2), "J"), (Dimension(l: 2, m: 1, t: -3), "W"), (Dimension(l: -1, m: 1, t: -2), "Pa"),
            (Dimension(l: 2, m: 1, t: -3, i: -1), "V"), (Dimension(l: 2, m: 1, t: -3, i: -2), "Ω"), (Dimension(i: 1), "A"), (Dimension(t: 1, i: 1), "C"),
        ]
        return names.first { $0.0 == d }?.1
    }
    // The same in metres, kilograms, seconds and amperes: m/s, kg/m³.
    static func base(_ d: Dimension) -> String? {
        guard d.a == 0, d.d == 0 else { return nil }
        let parts = [("kg", d.m), ("m", d.l), ("s", d.t), ("A", d.i)].filter { $0.1 != 0 }.compactMap { n, p in named(n).map { Quantity.Part(unit: $0, name: n, power: p) } }
        return parts.isEmpty ? nil : Quantity.name(parts)
    }

    // 1h 20m + 45m: a time as it is said, where m after hours, or before seconds, is minutes. nil where it is no such
    // time: 2h + 3m with nothing side by side may be algebra.
    static func clock(_ text: String) -> String? {
        let term = "([0-9]+(?:\\.[0-9]+)?)\\s*(days?|d|hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)(?![A-Za-z])"
        // The space between two terms is read one way only (?>…): where it could be before the sign or after it, a
        // long list that is no time at last was tried in twice as many ways for each term in it.
        guard text.range(of: "^\\s*[-+]?\\s*\(term)(?:(?>\\s*(?:(?:[-+]|,|and)\\s*)?)\(term))+\\s*$", options: .regularExpression) != nil,
              text.range(of: "[0-9]\\s*(?:(?:d|h|hrs?|hours?)\\s*[0-9.]+\\s*m|m\\s*[0-9.]+\\s*s)(?![a-z])", options: .regularExpression) != nil else { return nil }
        return text.replacingOccurrences(of: "([0-9])\\s*(days?|d|hours?|hrs?|h|minutes?|mins?|seconds?|secs?|m|s)(?=\\s*(?:[-+,0-9]|and|$))\\s*", with: "$1 $2 ", options: .regularExpression)
            .replacingOccurrences(of: " m ", with: " min ").trimmingCharacters(in: .whitespaces)
    }

    // 125 min as 2 h 5 min, and 200 s as 3 min 20 s; days only where days were given.
    static func clock(_ seconds: Double, days: Bool) -> String? {
        guard seconds >= 60, seconds < 1e9, abs(seconds - seconds.rounded()) < 1e-6 else { return nil }
        var rest = Int(seconds.rounded()), out: [String] = []
        for (size, name) in [(86400, "d"), (3600, "h"), (60, "min"), (1, "s")] where size != 86400 || days {
            if rest >= size { out.append("\(rest / size) \(name)"); rest %= size }
        }
        return out.joined(separator: " ")
    }
}
