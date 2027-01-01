import Foundation

// A cast, as C and the languages after it write one: (int) 7/2 is 3. The cast is of the 7 alone, before anything
// is divided, and a whole number divided by a whole number is a whole number, its fraction dropped; so the whole
// line is worked by those rules, each value with its type, and not only the part the cast stands before.
// (int) 7.9/2.0 is 7/2.0, and 3.5; (float) 7/2 is 3.5 as well; and (int)(7.9/2.0) is 3.
struct Cast {
    enum Kind: Int {
        case int, long, float, double
        var isWhole: Bool { self == .int || self == .long }
        var name: String { ["int", "long", "float", "double"][rawValue] }
        var article: String { self == .int ? "an int" : "a \(name)" }
    }
    // A whole number is kept as one: a long has more figures than a decimal can hold.
    enum Value {
        case whole(Int, Kind), real(Double, Kind)
        var kind: Kind { switch self { case .whole(_, let k), .real(_, let k): k } }
        var double: Double { switch self { case .whole(let n, _): Double(n); case .real(let v, _): v } }
        var text: String {
            switch self {
            case .whole(let n, _): return (n < 0 ? "−" : "") + String(n.magnitude)
            // 7.0, so that it is seen not to be a whole number to C.
            case .real(let v, _): let s = decimal(v); return v == v.rounded() && !s.contains("×") ? s + ".0" : s
            }
        }
    }
    private enum Operation: String {
        case add = "+", subtract = "−", multiply = "×", divide = "/", remainder = "%", power = "^"
        var label: String {
            switch self {
            case .add: "Adding"
            case .subtract: "Subtracting"
            case .multiply: "Multiplying"
            case .divide: "Dividing"
            case .remainder: "Finding the remainder"
            case .power: "Raising to the power"
            }
        }
    }
    private struct Trouble: Error { let why: String }      // read, but C has no answer for it
    private struct Unread: Error {}

    private(set) var value: Value? = nil
    private(set) var trouble: String? = nil
    private(set) var steps: [Step] = []
    private var heading: Math = t("")
    private var dropped: String? = nil
    private var powers = false

    private static let type = "(?:(?:signed\\s+)?(?:int|long\\s+long(?:\\s+int)?|long(?:\\s+int)?)|float|double)"
    static func parse(_ typed: String) -> Cast? {
        guard typed.range(of: "\\(\\s*\(type)\\s*\\)", options: .regularExpression) != nil else { return nil }
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        // int x = (int) 7/2; is that value, whatever it is kept in; and the = and the ; at the end say nothing.
        for noise in ["^(?:\(type)\\s+)?[A-Za-z_]\\w*\\s*=(?!=)", "[;=\\s]+$"] { text = text.replacingOccurrences(of: noise, with: "", options: .regularExpression) }
        var cast = Cast()
        var reader = Reader(text)
        do {
            let (v, m) = try cast.sum(&reader)
            guard reader.atEnd else { return nil }
            cast.value = v; cast.heading = m
        } catch let t as Trouble {
            // The rest is not read past what has no answer: shown as it was typed.
            cast.trouble = t.why; cast.heading = .text(text)
        } catch { return nil }
        return cast
    }

    // MARK: Reading

    private struct Reader {
        private let s: [Character]
        private var i = 0
        init(_ text: String) { s = Array(text) }
        mutating func skip() { while i < s.count, s[i].isWhitespace { i += 1 } }
        var atEnd: Bool { mutating get { skip(); return i == s.count } }
        mutating func take(_ set: String) -> Character? {
            skip()
            guard i < s.count, set.contains(s[i]) else { return nil }
            defer { i += 1 }
            return s[i]
        }
        // What the pattern matches here, and past it.
        mutating func match(_ pattern: String) -> String? {
            skip()
            let rest = String(s[i...])
            guard let r = rest.range(of: "^(?:\(pattern))", options: .regularExpression), !r.isEmpty else { return nil }
            i += rest[r].count
            return String(rest[r])
        }
    }

    private mutating func sum(_ r: inout Reader) throws -> (Value, Math) {
        var (a, m) = try product(&r)
        while let o = r.take("+-−") {
            let (b, n) = try product(&r), sign: Operation = o == "+" ? .add : .subtract
            a = try work(a, sign, b)
            m = row(m, t(" \(sign.rawValue) "), n)
        }
        return (a, m)
    }

    private mutating func product(_ r: inout Reader) throws -> (Value, Math) {
        var (a, m) = try single(&r)
        while let o = r.take("*×·/÷%") {
            let (b, n) = try single(&r), sign: Operation = "/÷".contains(o) ? .divide : o == "%" ? .remainder : .multiply
            a = try work(a, sign, b)
            m = sign == .divide ? .fraction(m, n) : row(m, t(" \(sign.rawValue) "), n)
        }
        return (a, m)
    }

    private mutating func single(_ r: inout Reader) throws -> (Value, Math) {
        if r.take("+") != nil { return try single(&r) }
        if r.take("-−") != nil {
            let (v, m) = try single(&r)
            switch v {
            case .whole(let n, let k): return (.whole(try opposite(n, k), k), row(t("−"), m))
            case .real(let x, let k): return (.real(-x, k), row(t("−"), m))
            }
        }
        if let written = r.match("\\(\\s*\(Cast.type)\\s*\\)") {
            let kind: Kind = written.contains("float") ? .float : written.contains("double") ? .double : written.contains("long") ? .long : .int
            let (v, m) = try single(&r), to = try converted(v, to: kind, cast: true), before = v.text.hasPrefix("−") ? "(\(v.text))" : v.text
            let loses = kind.isWhole && !v.kind.isWhole && v.double != to.double
            steps.append(Step(label: "Casting \(v.text) to \(kind.article)", math: t("(\(kind.name)) \(before) = \(to.text)"),
                              note: loses ? "The fraction is dropped, toward zero, and not rounded." : steps.isEmpty ? "A cast applies to what stands straight after it, before anything is multiplied or divided." : nil))
            if loses { dropped = "\(v.text) is cut to \(to.text)" }
            return (to, row(t("(\(kind.name)) "), m))
        }
        let (base, m) = try primary(&r)
        guard r.take("^") != nil else { return (base, m) }
        let (e, n) = try single(&r)
        powers = true
        return (try work(base, .power, e), .power(m, n))
    }

    private mutating func primary(_ r: inout Reader) throws -> (Value, Math) {
        if r.take("(") != nil {
            let (v, m) = try sum(&r)
            guard r.take(")") != nil else { throw Unread() }
            return (v, .group(m))
        }
        if let written = r.match("(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?[fFlL]?(?![A-Za-z0-9_.])") {
            let digits = written.trimmingCharacters(in: CharacterSet(charactersIn: "fFlL")), end = written.last!
            if digits.allSatisfy(\.isNumber), !"fF".contains(end) {
                guard let n = Int(digits) else { throw Trouble(why: "\(digits) is too large for a long.") }
                return (.whole(n, "lL".contains(end) || n > Int(Int32.max) ? .long : .int), t(digits))
            }
            guard let v = Double(digits), v.isFinite else { throw Unread() }
            return (try converted(.real(v, .double), to: "fF".contains(end) ? .float : .double, cast: false), t(digits))
        }
        if r.match("(?:pi|M_PI|π)(?![A-Za-z0-9_])") != nil { return (.real(.pi, .double), t("π")) }
        guard let name = r.match("(?:sqrt|cbrt|floor|ceil|round|trunc|fabs|abs)(?=\\s*\\()"), r.take("(") != nil else { throw Unread() }
        let (v, m) = try sum(&r)
        guard r.take(")") != nil else { throw Unread() }
        // abs of a whole number is one; each of the others gives a double, floor and round with them.
        if name == "abs", case .whole(let n, let k) = v { return (.whole(n < 0 ? try opposite(n, k) : n, k), row(t("|"), m, t("|"))) }
        let x = v.double
        guard name != "sqrt" || x >= 0 else { throw Trouble(why: "The square root of \(v.text) is not a real number.") }
        let result: Value = .real(name == "sqrt" ? x.squareRoot() : name == "cbrt" ? Foundation.cbrt(x) : name == "floor" ? x.rounded(.down) : name == "ceil" ? x.rounded(.up)
                                  : name == "round" ? x.rounded() : name == "trunc" ? x.rounded(.towardZero) : Swift.abs(x), .double)
        let shown: Math = name == "sqrt" ? .root(m) : row(t(name), .group(m))
        steps.append(Step(label: "Finding \(name)(\(v.text))", math: row(shown, t(" \(Cast.shown(result.double))")), note: "It is a double."))
        return (result, shown)
    }

    // MARK: Working

    // = where the figures shown are all there are, 3.5, and ≈ where there are more, 2.33333.
    private static func shown(_ v: Double) -> String {
        let s = decimal(v)
        return (s.contains("×") ? v == v.rounded() : Double(s.replacingOccurrences(of: "−", with: "-")) == v) ? "= \(s)" : "≈ \(s)"
    }

    private func converted(_ v: Value, to kind: Kind, cast: Bool) throws -> Value {
        switch v {
        case .whole(let n, _) where kind.isWhole:
            return .whole(try fitting(n, kind), kind)
        default:
            let x = v.double
            guard kind.isWhole else {
                guard kind == .float else { return .real(x, kind) }
                guard Float(x).isFinite else { throw Trouble(why: "\(v.text) does not fit in a float, which stops at 3.4×10³⁸.") }
                return .real(Double(String(Float(x))) ?? x, kind)
            }
            guard let n = Int(fitting: x.rounded(.towardZero)) else { throw Trouble(why: "\(v.text) does not fit in \(kind.article).") }
            return .whole(try fitting(n, kind), kind)
        }
    }

    // Its own type has one more below nought than above: the least of them has no opposite in it.
    private func opposite(_ n: Int, _ kind: Kind) throws -> Int {
        let (m, over) = 0.subtractingReportingOverflow(n)
        guard !over else { throw Trouble(why: "The result does not fit in a long.") }
        return try fitting(m, kind)
    }

    private func fitting(_ n: Int, _ kind: Kind) throws -> Int {
        guard kind != .int || Int32(exactly: n) != nil else { throw Trouble(why: "\(Value.whole(n, .long).text) does not fit in an int, which stops at 2147483647.") }
        return n
    }

    // Two values in the wider type of the two, as C takes them; whole numbers give a whole number.
    private mutating func work(_ a: Value, _ o: Operation, _ b: Value) throws -> Value {
        let kind = a.kind.rawValue >= b.kind.rawValue ? a.kind : b.kind
        func side(_ v: Value) -> String { v.text.hasPrefix("−") ? "(\(v.text))" : v.text }
        if case .whole(let x, _) = a, case .whole(let y, _) = b, !(o == .power && y < 0) {
            if o == .divide || o == .remainder, y == 0 { throw Trouble(why: "A whole number cannot be divided by zero.") }
            let (n, over): (Int, Bool)
            switch o {
            case .add: (n, over) = x.addingReportingOverflow(y)
            case .subtract: (n, over) = x.subtractingReportingOverflow(y)
            case .multiply: (n, over) = x.multipliedReportingOverflow(by: y)
            case .divide: (n, over) = x.dividedReportingOverflow(by: y)
            case .remainder: (n, over) = x.remainderReportingOverflow(dividingBy: y)
            case .power:
                guard let p = Rational(x)?.power(y) else { throw Trouble(why: "\(side(a))^\(y) does not fit in a long.") }
                (n, over) = (p.top, false)
            }
            guard !over else { throw Trouble(why: "The result does not fit in a long.") }
            let result = Value.whole(try fitting(n, kind), kind)
            if o == .divide, x % y != 0 {
                let full = Double(x) / Double(y)
                dropped = "\(side(a))/\(side(b)) = \(decimal(full)) is cut to \(result.text)"
                steps.append(Step(label: "Dividing a whole number by a whole number", math: row(.fraction(t(a.text), t(b.text)), t(" \(Cast.shown(full)) → \(result.text)")),
                                  note: "Both are whole, so the quotient is too: its fraction is dropped, toward zero."))
            } else {
                note(o, a, b, result)
            }
            return result
        }
        guard o != .remainder else { throw Trouble(why: "% is for whole numbers only; fmod is for the others.") }
        let p = try converted(a, to: o == .power ? .double : kind, cast: false).double, q = try converted(b, to: o == .power ? .double : kind, cast: false).double
        let v = switch o {
        case .add: p + q
        case .subtract: p - q
        case .multiply: p * q
        case .divide: p / q
        case .power, .remainder: pow(p, q)
        }
        guard v.isFinite else { throw Trouble(why: o == .divide && q == 0 ? "Division by zero is not defined." : "The result is not a finite number.") }
        let result = try converted(.real(v, .double), to: o == .power ? .double : kind, cast: false)
        note(o, a, b, result)
        return result
    }

    private mutating func note(_ o: Operation, _ a: Value, _ b: Value, _ result: Value) {
        func side(_ v: Value) -> String { v.text.hasPrefix("−") ? "(\(v.text))" : v.text }
        let left: Math = o == .divide ? .fraction(t(a.text), t(b.text)) : o == .power ? .power(t(side(a)), t(b.text)) : t("\(a.text) \(o.rawValue) \(side(b))")
        let mixed = a.kind.isWhole != b.kind.isWhole
        steps.append(Step(label: o.label, math: row(left, t(result.kind.isWhole ? " = \(result.text)" : " \(Cast.shown(result.double))")),
                          note: mixed ? "One of them is \(result.kind.article), so the other is taken as one, and the fraction is kept." : nil))
    }

    // MARK: The answer

    private var answer: String {
        guard let value else { return "Undefined" }
        return value.kind.isWhole ? "= \(value.text)" : Cast.shown(value.double)
    }

    var solution: Solution {
        guard let value else { return Solution(exact: "Undefined", approx: trouble) }
        return Solution(exact: answer, approx: "As in C, \(value.kind.article)" + (dropped.map { ": \($0)" } ?? ""))
    }

    var copyText: String {
        switch value {
        case .whole(let n, _): String(n)
        // To twelve figures, as every other answer is copied.
        case .real(let v, _): v == 0 ? "0" : String(format: "%.12g", v)
        case nil: ""
        }
    }

    var values: [Double] { value.map { [$0.double] } ?? [] }

    var details: Details {
        Details(name: "", equation: heading, steps: value == nil ? steps + [Step(label: "Why there is no answer", math: nil, note: trouble)] : steps,
                        solutions: [t(answer)], note: powers ? "Here ^ is a power, as everywhere in this app; in C itself it is exclusive or." : nil, f: { _ in .nan }, roots: [])
    }
}
