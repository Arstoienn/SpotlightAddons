import Foundation

// The roots of a polynomial that are not real, beside those that are: x³ = 8 has 2, and −1 ± √3 i as well. A
// quadratic has always had both. They are found where they can be had surely: xⁿ = k by de Moivre's theorem,
// and the quadratic left when the real roots are divided out.
struct ComplexRoots {
    struct Pair { let text: String; let z: Complex; let isExact: Bool }   // −1 ± √3 i

    private let name: String
    private let pairs: [Pair]
    private let steps: [Step]
    private let hasReal: Bool

    init?(_ eq: Equation) {
        guard let left = poly(eq.left), let right = poly(eq.right), case let p = trim(sub(left, right)), (4...13).contains(p.count),
              let c = integerCoefficients(p) else { return nil }
        name = eq.unknown
        let n = c.count - 1
        if c.dropFirst().dropLast().allSatisfy({ $0 == 0 }) {
            guard c[0] != 0 else { return nil }
            let value = -Double(c[0]) / Double(c[n]), size = pow(abs(value), 1 / Double(n))
            // The angles are (θ + 2πk)/n, θ being 0 for a positive number and π for a negative one.
            let halves = (0..<n).map { value > 0 ? 2 * $0 : 2 * $0 + 1 }.filter { $0 > 0 && $0 < n }   // in parts π/n, the upper half
            pairs = halves.map { ComplexRoots.pair(size: size, part: $0, of: n) }
            let radius = closedForm(size).plain, rounded = radius.contains(".")
            let modulus = !rounded ? t(size == 1 ? "" : radius) : t((n == 3 ? "∛" : n == 4 ? "∜" : superscript(n) + "√") + (closedForm(abs(value)).plain.contains("/") ? "(\(closedForm(abs(value)).plain))" : closedForm(abs(value)).plain) + " ")
            let angle = value > 0 ? "2πk/\(n)" : "(π + 2πk)/\(n)"
            let counted = n <= 4 ? (0..<n).map(String.init).joined(separator: ", ") : "0, 1, …, \(n - 1)"
            steps = [Step(label: "Applying de Moivre's theorem", math: row(t("\(name) = "), modulus, t((size == 1 ? "cos(\(angle)) + i sin(\(angle))" : "(cos(\(angle)) + i sin(\(angle)))") + ",   k = \(counted)")),
                          note: "In the complex numbers there are \(n) roots, equally spaced about a circle of radius \(rounded ? "about " : "")\(radius).")]
            hasReal = n % 2 == 1 || value > 0
            return
        }
        // The real roots divided out, exactly where they are fractions; a cubic's one real root to all its figures.
        let real = realRoots(p)
        guard !real.isEmpty else { return nil }
        var rest = c.map(Double.init), exact = true
        for r in real {
            let fraction = rational(r).flatMap { a, b in b <= 1000 && abs(Double(a) / Double(b) - r) <= 1e-9 * max(1, abs(r)) ? (a, b) : nil }
            guard fraction != nil || n == 3 else { return nil }
            if fraction == nil { exact = false }
            let x = fraction.map { Double($0.0) / Double($0.1) } ?? r
            while rest.count > 3 || rest.count == 3 && real.count > 1 {
                var out = [Double](repeating: 0, count: rest.count - 1), carry = 0.0
                for k in stride(from: rest.count - 1, through: 1, by: -1) { carry = rest[k] + carry * x; out[k - 1] = carry }
                let left = rest[0] + carry * x
                guard abs(left) <= 1e-7 * max(1, rest.map(abs).max()!) else { break }
                rest = out
                if rest.count == 3, rest[1] * rest[1] - 4 * rest[2] * rest[0] < 0 { break }
            }
        }
        guard rest.count == 3, case let d = rest[1] * rest[1] - 4 * rest[2] * rest[0], d < -1e-9 * max(1, rest[1] * rest[1]) else { return nil }
        let z = Complex(-rest[1] / (2 * rest[2]), (-d).squareRoot() / (2 * abs(rest[2])))
        hasReal = true
        if exact, let q = integerCoefficients(rest), case let disc = q[1] * q[1] - 4 * q[2] * q[0], disc < 0 {
            pairs = [Pair(text: complexQuadratic(q[2], q[1], disc).exact, z: z, isExact: true)]
            steps = [Step(label: "Solving the remaining quadratic factor", math: row(polyMath(q.map(Double.init), name), t(" = 0,   \(name) = \(pairs[0].text)")), note: "Its discriminant is \(minus(disc)), which is negative, so its two roots are complex.")]
        } else {
            pairs = [Pair(text: ComplexRoots.decimals(z), z: z, isExact: false)]
            steps = [Step(label: "Solving the remaining quadratic factor", math: t("\(name) ≈ \(pairs[0].text)"), note: "Dividing by the factor of the real root leaves a quadratic with a negative discriminant, so its two roots are complex.")]
        }
    }

    // size(cos πk/n + i sin πk/n) and its conjugate, in roots where it can be.
    private static func pair(size: Double, part k: Int, of n: Int) -> Pair {
        let angle = Double.pi * Double(k) / Double(n), z = Complex(2 * k == n ? 0 : size * cos(angle), size * sin(angle))
        let near = { (x: Double) -> Int? in abs(x - x.rounded()) <= 1e-9 * max(1, abs(x)) && abs(x) < 1e6 ? Int(x.rounded()) : nil }
        // As the roots of ax² + bx + c where those are whole numbers: (−1 ± √3 i)/2.
        for a in 1...60 {
            if let b = near(-2 * z.re * Double(a)), let c = near(size * size * Double(a)), case let d = b * b - 4 * a * c, d < 0 { return Pair(text: complexQuadratic(a, b, d).exact, z: z, isExact: true) }
        }
        // √2/2 ± √2 i/2: each part a root by itself.
        let turn = Expr.op("/", .op("*", .num(Double(k)), .num(.pi)), .num(Double(n)))
        let whole = near(size * size).map { Expr.call("sqrt", .num(Double($0))) }
        if let whole, let s = Surd(.op("*", whole, .call("cos", turn))), let i = Surd(.op("*", whole, .call("sin", turn))), s.isSingle, i.isSingle, s.isPresentable, i.isPresentable {
            // Of one number, a + bi, written with both its signs.
            if let both = i * .i, let sum = s + both, case let one = typeset(sum.expression, "").plain, one.filter({ $0 == "+" }).count == 1 { return Pair(text: one.replacingOccurrences(of: " + ", with: " ± "), z: z, isExact: true) }
        }
        return Pair(text: decimals(z), z: z, isExact: false)
    }
    private static func decimals(_ z: Complex) -> String { z.re == 0 ? "±\(decimal(z.im))i" : "\(decimal(z.re)) ± \(decimal(z.im))i" }

    private var count: String { ["two", "four", "six", "eight", "ten", "twelve"][pairs.count - 1] }
    private var isExact: Bool { pairs.allSatisfy(\.isExact) }

    // The card: the real roots as they were, and the others beneath; in their place where there are none.
    func beside(_ s: Solution) -> Solution {
        guard !pairs.isEmpty else { return s }
        let all = pairs.map(\.text).joined(separator: ", "), short = pairs.count <= 2 && all.count <= 40
        if !hasReal {
            guard short || pairs.count <= 3 && isExact else { return Solution(exact: "No real solutions", approx: "The \(count) roots are complex.") }
            return Solution(exact: "\(name) \(isExact ? "=" : "≈") \(all)", approx: "No real solutions; the roots are complex")
        }
        guard s.exact.hasPrefix(name) else { return s }
        if let approx = s.approx { return approx.hasPrefix("≈") ? Solution(exact: s.exact, approx: "\(approx), and \(count) complex roots") : s }
        return Solution(exact: s.exact, approx: short ? "Complex roots\(isExact ? ":" : " ≈") \(all)" : "And \(count) complex roots")
    }

    func beside(_ d: Details) -> Details {
        guard !pairs.isEmpty else { return d }
        var d = d
        d.steps += steps
        let lines = pairs.map { t("\(name) \($0.isExact ? "=" : "≈") \($0.text)") }
        d.solutions = hasReal ? d.solutions + lines : lines + d.solutions
        return d
    }
}
