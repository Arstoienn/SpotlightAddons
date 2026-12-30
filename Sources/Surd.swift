import Foundation

// Numbers kept exactly whatever they are put together from: fractions, square roots, i, π, e and
// logarithms, added, multiplied and divided in any combination. √12 + √27 is 5√3, and
// (√2 + √6 i)/(2 − 2√3 i) is −√2/4 + √6 i/4. A value is a sum of terms, each a fraction times the root
// of a whole number with no square in it, times i or not, times powers of π, e, ln 2, ln 3 and so on.
//
// nil is what has no such form, sin 1 or ∛2, or would take numbers past what a whole number holds;
// the rest of the app then works in decimals as it does for anything else.
struct Surd: Equatable {
    struct Kind: Hashable {
        var root = 1                      // the 3 of √3; 1 for none
        var i = false
        var symbols: [String: Int] = [:]  // π, e, ln 2, and to what power
        var isRational: Bool { root == 1 && !i && symbols.isEmpty }
    }
    var terms: [Kind: Rational]

    init(_ terms: [Kind: Rational]) { self.terms = terms.filter { $0.value.top != 0 } }
    init(_ r: Rational) { self.init([Kind(): r]) }
    init(_ n: Int) { self.init(Rational(n)!) }

    static let i = Surd([Kind(i: true): .one])
    static func symbol(_ name: String, _ power: Int = 1) -> Surd { Surd([Kind(symbols: [name: power]): .one]) }
    static let pi = symbol("π")

    var isZero: Bool { terms.isEmpty }
    var rational: Rational? { terms.isEmpty ? Rational(0) : terms.count == 1 && terms.first!.key.isRational ? terms.first!.value : nil }
    var isReal: Bool { !terms.keys.contains { $0.i } }
    var isSingle: Bool { terms.count <= 1 }
    var real: Surd { Surd(terms.filter { !$0.key.i }) }
    var imaginary: Surd { Surd(Dictionary(uniqueKeysWithValues: terms.filter { $0.key.i }.map { k, v in (Kind(root: k.root, symbols: k.symbols), v) })) }

    var value: Complex {
        var z = Complex(0)
        for (k, c) in terms {
            var x = c.double * Double(k.root).squareRoot()
            for (s, p) in k.symbols { x *= Foundation.pow(Surd.size(s), Double(p)) }
            z = z + (k.i ? Complex(0, x) : Complex(x))
        }
        return z
    }
    private static func size(_ s: String) -> Double {
        s == "π" ? .pi : s == "e" ? M_E : Foundation.log(Double(s.dropFirst(3)) ?? 1)
    }

    // MARK: Arithmetic

    static func + (a: Surd, b: Surd) -> Surd? {
        var out = a.terms
        for (k, v) in b.terms {
            guard let sum = (out[k] ?? Rational(0)!) + v else { return nil }
            out[k] = sum
        }
        return Surd(out)
    }
    static prefix func - (a: Surd) -> Surd { Surd(a.terms.mapValues { -$0 }) }
    static func - (a: Surd, b: Surd) -> Surd? { a + (-b) }

    static func * (a: Surd, b: Surd) -> Surd? {
        guard a.terms.count * b.terms.count <= 400 else { return nil }
        var out = Surd([:])
        for (j, u) in a.terms { for (k, v) in b.terms {
            guard let p = product((j, u), (k, v)), let sum = out + p else { return nil }
            out = sum
        } }
        return out
    }
    private static func product(_ a: (Kind, Rational), _ b: (Kind, Rational)) -> Surd? {
        let g = gcd(a.0.root, b.0.root)
        let (root, over) = (a.0.root / g).multipliedReportingOverflow(by: b.0.root / g)
        guard !over, let c = a.1 * b.1, let whole = Rational(g), var v = c * whole else { return nil }
        if a.0.i, b.0.i { v = -v }
        var symbols = a.0.symbols
        for (s, p) in b.0.symbols { symbols[s, default: 0] += p }
        return Surd([Kind(root: root, i: a.0.i != b.0.i, symbols: symbols.filter { $0.value != 0 }): v])
    }

    // What the denominator is multiplied by to rid it of a root or of i; nil where it has neither, or
    // has a sum with π in it, which nothing rids of it.
    var conjugate: Surd? {
        if isSingle {
            guard let k = terms.first?.key, k.root > 1 || k.i else { return nil }
            return Surd([Kind(root: k.root, i: k.i): .one])
        }
        if !isReal { return Surd(Dictionary(uniqueKeysWithValues: terms.map { k, v in (k, k.i ? -v : v) })) }
        guard let p = terms.keys.flatMap({ NumberFacts.factors($0.root).map(\.prime) }).max() else { return nil }
        let turned = Surd(Dictionary(uniqueKeysWithValues: terms.map { k, v in (k, k.root % p == 0 ? -v : v) }))
        // √2 + √3 by √3 − √2 and not −√3 + √2: whichever is positive.
        return turned.value.re < 0 ? -turned : turned
    }

    var inverse: Surd? {
        if isZero { return nil }
        if isSingle, let (k, v) = terms.first {
            guard let r = Rational(k.root), let d = v * r, let one = Rational.one / d else { return nil }
            return Surd([Kind(root: k.root, i: k.i, symbols: k.symbols.mapValues { -$0 }): k.i ? -one : one])
        }
        var top = Surd(1), bottom = self
        for _ in 0..<8 {
            if bottom.isSingle { return bottom.inverse.flatMap { top * $0 } }
            guard let c = bottom.conjugate, let t = top * c, let b = bottom * c else { return nil }
            (top, bottom) = (t, b)
        }
        return nil
    }
    static func / (a: Surd, b: Surd) -> Surd? {
        // One a multiple of the other: ln 8 ÷ ln 2, (2 + 2π) ÷ (1 + π).
        if let (k, v) = b.terms.first, !b.isSingle, let u = a.terms[k], let r = u / v, b * Surd(r) == a { return Surd(r) }
        return b.inverse.flatMap { a * $0 }
    }

    func power(_ n: Int) -> Surd? {
        guard abs(n) <= 200 else { return nil }
        if n < 0 { return power(-n)?.inverse }
        var out: Surd? = Surd(1), base: Surd? = self, n = n
        while n > 0 {
            if n & 1 == 1 { out = out.flatMap { o in base.flatMap { o * $0 } } }
            n >>= 1
            if n > 0 { base = base.flatMap { $0 * $0 } }
            if out == nil || base == nil { return nil }
        }
        return out
    }

    // MARK: Roots

    // √n as a whole number times the root of one with no square in it: 12 as 2√3.
    static func root(of n: Int) -> Surd? {
        guard n >= 0, n <= 1_000_000_000_000 else { return nil }
        if n == 0 { return Surd(0) }
        var outside = 1, inside = 1
        for (p, k) in NumberFacts.factors(n) {
            for _ in 0..<(k / 2) { outside *= p }
            if k % 2 == 1 { inside *= p }
        }
        return Rational(outside).map { Surd([Kind(root: inside): $0]) }
    }

    var squareRoot: Surd? {
        if isZero { return self }
        if let q = rational {
            // √(p/q) = √(pq)/q.
            let (n, over) = abs(q.top).multipliedReportingOverflow(by: q.bottom)
            guard !over, let r = Surd.root(of: n), let d = Rational(1, q.bottom), let v = r * Surd(d) else { return nil }
            return q.top < 0 ? v * Surd.i : v
        }
        if isSingle, let (k, v) = terms.first, k.root == 1, !k.i, v.top > 0, k.symbols.values.allSatisfy({ $0 % 2 == 0 }) {
            return Surd(v).squareRoot.flatMap { $0 * Surd([Kind(symbols: k.symbols.mapValues { $0 / 2 }): .one]) }
        }
        if !isReal {
            // √(a + bi) = √((m + a)/2) ± i√((m − a)/2), m being the modulus.
            guard let m = modulus, let half = Rational(1, 2),
                  let x = (m + real).flatMap({ $0 * Surd(half) })?.squareRoot, let y = (m - real).flatMap({ $0 * Surd(half) })?.squareRoot,
                  x.isReal, y.isReal, let iy = y * Surd.i else { return nil }
            return imaginary.value.re < 0 ? x - iy : x + iy
        }
        // √(a + b√c) = √((a + s)/2) ± √((a − s)/2), where a² − b²c is the square of a fraction s.
        guard terms.count == 2, let a = terms[Kind()], let (k, b) = terms.first(where: { !$0.key.isRational }), k.symbols.isEmpty, value.re > 0,
              let bb = b * b, let c = Rational(k.root), let bbc = bb * c, let aa = a * a, let d = aa - bbc, d.top >= 0,
              let s = Surd(d).squareRoot?.rational, let half = Rational(1, 2),
              let u = (a + s).flatMap({ $0 * half }), let w = (a - s).flatMap({ $0 * half }), u.top >= 0, w.top >= 0,
              let x = Surd(u).squareRoot, let y = Surd(w).squareRoot else { return nil }
        return b.top < 0 ? x - y : x + y
    }

    var modulus: Surd? {
        if isReal { return value.re < 0 ? -self : self }
        guard let a = real * real, let b = imaginary * imaginary, let sum = a + b else { return nil }
        return sum.squareRoot
    }

    // The argument, where it is a simple part of π.
    var argument: Surd? {
        guard !isZero else { return nil }
        let turn = value.argument / .pi * 12
        guard abs(turn - turn.rounded()) < 1e-9, let r = Rational(Int(turn.rounded()), 12), let angle = Surd.pi * Surd(r), let m = modulus,
              let c = Surd.cosine(r), let s = Surd.cosine(r - Rational(1, 2)!), let re = m * c, let im = (m * s).flatMap({ $0 * Surd.i }),
              re + im == self else { return nil }
        return angle
    }

    // MARK: Functions

    // cos of a part of π, exactly, for twelfths and fifths of it.
    static func cosine(_ part: Rational?) -> Surd? {
        guard let part else { return nil }
        // Between 0 and 2, and then between 0 and a half, with its sign.
        let n = part.bottom
        guard n <= 60 else { return nil }
        var p = ((part.top % (2 * n)) + 2 * n) % (2 * n), sign = 1
        if p > n { p = 2 * n - p }
        if 2 * p > n { p = n - p; sign = -1 }
        func over(_ d: Int, _ parts: [(Int, Int)]) -> Surd? {
            var out: Surd? = Surd(0)
            for (c, r) in parts { out = out.flatMap { o in Rational(c * sign, d).flatMap { o + Surd([Kind(root: r): $0]) } } }
            return out
        }
        switch Rational(p, n) {
        case Rational(0): return over(1, [(1, 1)])
        case Rational(1, 12): return over(4, [(1, 6), (1, 2)])
        case Rational(1, 6): return over(2, [(1, 3)])
        case Rational(1, 5): return over(4, [(1, 1), (1, 5)])
        case Rational(1, 4): return over(2, [(1, 2)])
        case Rational(1, 3): return over(2, [(1, 1)])
        case Rational(2, 5): return over(4, [(-1, 1), (1, 5)])
        case Rational(5, 12): return over(4, [(1, 6), (-1, 2)])
        case Rational(1, 2): return Surd(0)
        default: return nil
        }
    }

    // What part of π it is, where it is one.
    var partOfPi: Rational? {
        if isZero { return Rational(0) }
        return terms.count == 1 && terms.first!.key == Kind(symbols: ["π": 1]) ? terms.first!.value : nil
    }

    var logarithm: Surd? {
        if isSingle, let (k, v) = terms.first, !k.i, v.top < 0 { return (-self).logarithm.flatMap { l in (Surd.pi * Surd.i).flatMap { l + $0 } } }   // ln(−1) = πi
        guard isSingle, let (k, v) = terms.first, !k.i, v.top > 0, k.symbols.keys.allSatisfy({ $0 == "e" }) else { return nil }
        var out: Surd? = Surd(k.symbols["e"] ?? 0)
        func add(_ n: Int, _ share: Rational?) {
            guard n <= 1_000_000_000 else { out = nil; return }
            for (p, m) in NumberFacts.factors(n) {
                out = out.flatMap { o in share.flatMap { s in Rational(m).flatMap { $0 * s } }.flatMap { o + Surd([Kind(symbols: ["ln \(p)": 1]): $0]) } }
            }
        }
        add(v.top, .one); add(v.bottom, Rational(-1)); add(k.root, Rational(1, 2))
        return out
    }

    // e to it: whole powers of e, whole multiples of logarithms, and turns of a simple part of π.
    var exponential: Surd? {
        var out: Surd? = Surd(1)
        for (k, v) in terms {
            var part: Surd?
            if k.isRational, v.isWhole { part = Surd.symbol("e", v.top) }
            else if k == Kind(i: true, symbols: ["π": 1]) {
                guard let c = Surd.cosine(v), let s = Surd.cosine(v - Rational(1, 2)!) else { return nil }
                part = (s * Surd.i).flatMap { c + $0 }
            } else if k.root == 1, !k.i, k.symbols.count == 1, let (s, p) = k.symbols.first, p == 1, s.hasPrefix("ln "), let n = Int(s.dropFirst(3)) {
                if v.isWhole { part = Surd(n).power(v.top) }
                else if v.bottom == 2 { part = Surd(n).squareRoot.flatMap { $0.power(v.top) } }
            }
            guard let part else { return nil }
            out = out.flatMap { $0 * part }
        }
        return out
    }

    static func function(_ f: String, _ x: Surd) -> Surd? {
        let half = Rational(1, 2)!
        func cos() -> Surd? { x.partOfPi.flatMap { cosine($0) } }
        func sin() -> Surd? { x.partOfPi.flatMap { cosine($0 - half) } }
        func over(_ a: Surd?, _ b: Surd?) -> Surd? { a.flatMap { a in b.flatMap { $0.isZero ? nil : a / $0 } } }
        // An angle with this sine, cosine or tangent, among the twelfths of π.
        if f.hasSuffix("°") {
            let name = String(f.dropLast())
            if Angle.functions.contains(name) { return function("deg", x).flatMap { function(name, $0) } }
            return function(name, x)?.partOfPi.flatMap { $0 * Rational(180)! }.map { Surd($0) }
        }
        func angle(_ from: Int, _ to: Int, _ g: (Rational) -> Surd?) -> Surd? {
            guard x.isReal else { return nil }
            for k in from...to { if let r = Rational(k, 12), g(r) == x { return pi * Surd(r) } }
            return nil
        }
        switch f {
        case "sqrt": return x.squareRoot
        case "abs": return x.modulus
        case "conj": return x.real - (x.imaginary * i ?? Surd(0))
        case "real": return x.real
        case "imag": return x.imaginary
        case "arg": return x.argument
        case "deg": return Rational(1, 180).flatMap { x * Surd($0) }.flatMap { $0 * pi }
        case "rad": return x
        case "cos": return cos()
        case "sin": return sin()
        case "tan": return over(sin(), cos())
        case "sec": return over(Surd(1), cos())
        case "csc": return over(Surd(1), sin())
        case "cot": return over(cos(), sin())
        case "asin": return angle(-6, 6) { cosine($0 - half) }
        case "acos": return angle(0, 12) { cosine($0) }
        case "atan": return angle(-5, 5) { r in over(cosine(r - half), cosine(r)) }
        case "ln": return x.logarithm
        case "log": return x.logarithm.flatMap { l in Surd(10).logarithm.flatMap { ten in (l / ten).flatMap { $0.rational != nil ? $0 : nil } } }
        case "exp": return x.exponential
        case "cis": return (x * i)?.exponential
        default: return nil
        }
    }

    // The value of an expression with no unknown in it; nil where it has no exact form here.
    init?(_ e: Expr) {
        func whole(_ v: Double) -> Surd? {
            if v == .pi { return .pi }
            if v == M_E { return .symbol("e") }
            return v == v.rounded() && abs(v) < 1e15 ? Rational(Int(v)).map { Surd($0) } : nil
        }
        let found: Surd?
        switch e {
        case .num(let v): found = whole(v)
        case .index("i"): found = .i
        case .neg(let a): found = Surd(a).map { -$0 }
        case .op("^", .num(M_E), let b): found = Surd(b)?.exponential
        case .op(let o, let a, let b):
            let halves: Surd? = { if o == "^", case .num(let k) = b, k != k.rounded(), 2 * k == (2 * k).rounded(), abs(k) < 100 { return Rational(Int(2 * k), 2).map { Surd($0) } }; return nil }()
            guard let x = Surd(a), let y = halves ?? Surd(b) else { return nil }
            switch o {
            case "+": found = x + y
            case "-": found = x - y
            case "*": found = x * y
            case "/": found = y.isZero ? nil : x / y
            case "^":
                guard let k = y.rational else { return nil }
                if k.isWhole { found = x.isZero && k.top <= 0 ? nil : x.power(k.top) }
                else if k.bottom == 2, x.isReal, x.value.re > 0 { found = x.squareRoot?.power(k.top) }
                else if let r = x.rational, r.top > 0, let root = r.root(k.bottom) { found = Surd(root).power(k.top) }
                else { found = nil }
            // log of √10 to the base 10: where one logarithm is a fraction of the other.
            case "⒧": found = x.logarithm.flatMap { l in y.logarithm.flatMap { l / $0 } }.flatMap { $0.rational != nil ? $0 : nil }
            default: found = nil
            }
        case .call(let f, let a):
            if let x = Surd(a), let v = Surd.function(f, x) { found = v }
            else if !Surd.named.contains(f), case .exact(let r)? = e.number { found = Surd(r) }
            else { found = nil }
        case .apply("root", let args) where args.count == 2:
            guard let x = Surd(args[0]), let k = Surd(args[1])?.rational, k.isWhole, k.top >= 2 else { return nil }
            found = k.top == 2 ? x.squareRoot : x.rational.flatMap { r in r.top < 0 && k.top % 2 == 0 ? nil : r.root(k.top) }.map { Surd($0) }
        // A standard deviation is the root of a fraction: √62/3.
        case .apply(let f, let args) where ["stdev", "stdevp"].contains(f):
            let v = args.compactMap { a -> Rational? in if case .exact(let r)? = a.number { r } else { nil } }
            func total(_ xs: [Rational?]) -> Rational? { xs.reduce(Rational(0)) { a, x in a.flatMap { a in x.flatMap { a + $0 } } } }
            guard v.count == args.count, v.count > 1, let n = Rational(v.count), let below = Rational(f == "stdev" ? v.count - 1 : v.count), let sum = total(v), let mean = sum / n,
                  let squares = total(v.map { ($0 - mean).flatMap { $0 * $0 } }), let r = squares / below else { return nil }
            found = Surd(r).squareRoot
        case .sum, .apply: if case .exact(let r)? = e.number { found = Surd(r) } else { found = nil }
        default: found = nil
        }
        guard let found else { return nil }
        self = found
    }
    private static let named: Set<String> = ["sqrt", "abs", "conj", "real", "imag", "arg", "deg", "rad", "cos", "sin", "tan", "sec", "csc", "cot",
                                             "asin", "acos", "atan", "ln", "log", "exp", "cis"]

    // MARK: Writing

    // In the order it is written: the real part, then the imaginary; plain numbers before roots, and small roots before large.
    private var ordered: [(Kind, Rational)] {
        terms.sorted { a, b in
            if a.key.i != b.key.i { return !a.key.i }
            let (x, y) = (a.key.symbols.values.reduce(0) { $0 + abs($1) }, b.key.symbols.values.reduce(0) { $0 + abs($1) })
            if x != y { return x > y }
            let (s, u) = (a.key.symbols.keys.sorted().joined(), b.key.symbols.keys.sorted().joined())
            if s != u { return s < u }
            return a.key.root < b.key.root
        }.map { ($0.key, $0.value) }
    }

    private static func number(_ n: Int) -> Expr { .num(Double(n)) }

    // One term without its sign: 3√2 i/4, and with the parts of its denominator below the line.
    private static func term(_ k: Kind, _ v: Rational, over: Int? = nil) -> Expr {
        var above: [Expr] = [], below: [Expr] = []
        let top = over.map { abs(v.top) * ($0 / v.bottom) } ?? abs(v.top), bottom = over == nil ? v.bottom : 1
        if bottom != 1 { below.append(number(bottom)) }
        for (s, p) in k.symbols.sorted(by: { $0.key > $1.key }) {
            let base: Expr = s == "π" ? .num(.pi) : s == "e" ? .num(M_E) : .call("ln", number(Int(s.dropFirst(3)) ?? 1))
            let powered: Expr = abs(p) == 1 ? base : .op("^", base, number(abs(p)))
            if p > 0 { above.append(powered) } else { below.append(powered) }
        }
        if k.root > 1 { above.append(.call("sqrt", number(k.root))) }
        if k.i { above.append(.index("i")) }
        if top != 1 || above.isEmpty { above.insert(number(top), at: 0) }
        func product(_ f: [Expr]) -> Expr { f.dropFirst().reduce(f[0]) { .op("*", $0, $1) } }
        return below.isEmpty ? product(above) : .op("/", product(above), product(below))
    }

    // Logarithms together, ln 6 for ln 2 + ln 3, and the rest as they are.
    private var gathered: (rest: Surd, logs: (share: Rational, of: Rational)?) {
        let logs = terms.filter { k, _ in k.root == 1 && !k.i && k.symbols.count == 1 && k.symbols.first!.value == 1 && k.symbols.first!.key.hasPrefix("ln ") }
        guard logs.count > 1 else { return (self, nil) }
        let bottom = logs.values.reduce(1) { lcm($0, $1.bottom) }
        let tops = logs.map { k, v in (Int(k.symbols.first!.key.dropFirst(3)) ?? 1, v.top * (bottom / v.bottom)) }
        let common = tops.reduce(0) { gcd($0, abs($1.1)) }
        var inside: Rational? = .one
        for (p, c) in tops { inside = inside.flatMap { i in Rational(p)?.power(c / common).flatMap { i * $0 } } }
        guard let inside, inside.top < 1_000_000, inside.bottom < 1_000_000, let share = Rational(common, bottom) else { return (self, nil) }
        return (Surd(terms.filter { logs[$0.key] == nil }), (share, inside))
    }

    // As an expression, for what is written of it: (√6 − √2)/4, −√2/4 + √6 i/4, 5 + 2√6.
    var expression: Expr {
        func sum(_ parts: [(negative: Bool, Expr)]) -> Expr {
            // A positive term first, where there is one: 1 − √2, but √3 − 1 as it comes.
            guard var out = parts.first.map({ $0.negative ? Expr.neg($0.1) : $0.1 }) else { return .num(0) }
            for p in parts.dropFirst() { out = .op(p.negative ? "-" : "+", out, p.1) }
            return out
        }
        func part(_ x: Surd) -> [(negative: Bool, Expr)] {
            var x = x, extra: [(negative: Bool, Expr)] = []
            let g = x.gathered
            if let logs = g.logs {
                x = g.rest
                let turned = logs.of.top < logs.of.bottom, of = turned ? (Rational.one / logs.of) ?? logs.of : logs.of
                let inside: Expr = of.isWhole ? Surd.number(of.top) : .op("/", Surd.number(of.top), Surd.number(of.bottom))
                let ln = Expr.call("ln", inside)
                let above: Expr = logs.share.top == 1 ? ln : .op("*", Surd.number(logs.share.top), ln)
                extra = [(turned, logs.share.bottom == 1 ? above : .op("/", above, Surd.number(logs.share.bottom)))]
            }
            var all = x.ordered
            if let first = all.first, first.1.top < 0, let k = all.firstIndex(where: { $0.1.top > 0 }) { all.insert(all.remove(at: k), at: 0) }
            // Several over one denominator go over it together.
            let bottom = all.reduce(1) { lcm($0, $1.1.bottom) }
            if all.count > 1, bottom > 1, bottom < 1_000_000, extra.isEmpty, all.allSatisfy({ $0.0.symbols.values.allSatisfy { $0 > 0 } }) {
                return [(false, .op("/", sum(all.map { ($0.1.top < 0, Surd.term($0.0, $0.1, over: bottom)) }), Surd.number(bottom)))]
            }
            return all.map { ($0.1.top < 0, Surd.term($0.0, $0.1)) } + extra
        }
        guard !isReal, !real.isZero || imaginary.terms.count > 1 else { return isReal ? sum(part(self)) : sum(part(self)) }
        // a + bi, each part by itself; an imaginary part of several terms in brackets before the i.
        let im = imaginary
        let last: [(negative: Bool, Expr)] = im.isSingle ? part(Surd(terms.filter { $0.key.i })) : [(false, .op("*", im.expression, .index("i")))]
        return sum((real.isZero ? [] : part(real)) + last)
    }

    // Short enough to be an answer, rather than a decimal being plainer.
    var isPresentable: Bool {
        terms.count <= 4 && terms.allSatisfy { abs($0.value.top) < 1_000_000 && $0.value.bottom < 100_000 && $0.key.root < 100_000 }
    }
}
