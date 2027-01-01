import Foundation

// Units made of others, converted where both sides are of the same dimensions; letters run together
// read whichever way fits the other side. Run from Tests/main.swift.
func compoundUnitTests() {
    expect("17cms^-1 to ms^-1", "= 0.17 m s⁻¹", "17 cm s⁻¹")
    expect("17 cm s^-1 to m s^-1", "= 0.17 m s⁻¹", "17 cm s⁻¹")
    expect("17 cm/s to m/s", "= 0.17 m/s", "17 cm/s")
    expect("3 m s⁻¹ to km h⁻¹", "= 10.8 km h⁻¹", "3 m s⁻¹")
    expect("9.8 ms^-2 to cms^-2", "= 980 cm s⁻²", "9.8 m s⁻²")
    expect("1000 kg m^-3 to g/cm3", "= 1 g/cm3", "1000 kg m⁻³")
    // ms alone is still a millisecond, and a unit of another kind is still no conversion.
    expect("5 ms to s", "= 0.005 s", "5 ms")
    expect("60 km/h to m/s", "= 16.6667 m/s", "60 km/h")
    workingCheck(Units.compound("kg", "m") == nil, "a mass was converted to a length")
}

// A sum to a power that is not a whole number of nought or more: its binomial series, to the fourth
// term, with when it holds; and the name of the operation after what it works on. Letters with a minus
// between them are algebra, but for the few words written so.
func seriesAndLetterTests() {
    expect("(1+qx)^-1 expand", "1 − qx + q²x² − q³x³ + …", "Valid for |qx| < 1.")
    expect("(1+qx)^-1) expand", "1 − qx + q²x² − q³x³ + …", "Valid for |qx| < 1.")
    expect("expand((1+x)^-2)", "1 − 2x + 3x² − 4x³ + …", "Valid for |x| < 1.")
    expect("(4-x)^(1/2) expand", "2 − x/4 − x²/64 − x³/512 + …", "Valid for |x/4| < 1.")
    expect("(2+3x)^-1 expand", "1/2 − 3x/4 + 9x²/8 − 27x³/16 + …", "Valid for |3x/2| < 1.")
    expect("(1+x)^3 expand", "x³ + 3x² + 3x + 1")
    expect("px-qx", "= x(p − q)")
    expect("x-qx", "= x(1 − q)")
    expect("wi-fi", nil)
    expect("x-ray", nil)
    expect("ls -la", nil)
    expect("px - qx", "= x(p − q)")
}

// An expression with the one equation that settles a letter in it: the equation solved, its value put
// into the expression. And a power with only a number beside it, solved by its root, exactly.
func conditionedTests() {
    expect(#"\[ \binom{11}{4}x^7k^4 \],330k^4=1320"#, "k = ±√2", "Hence 1320x⁷")
    expect("x^2+3x, x^2=4", "x = ±2", "Hence x = −2 gives −2;  x = 2 gives 10")
    expect("2a+b, a+1=3", "a = 2", "Hence b + 4")
    // Values given are still values given, and two equations still a system.
    expect("v=u+at, u=2, a=3", "v = 3t + 2", "Taking u = 2, a = 3")
    expect("330k^4=1320", "k = ±√2", "≈ ±1.41421, and two complex roots")
    expect("x^3=-8", "x = −2", "Complex roots: 1 ± √3 i")
    expect("x^4=-1", "x = √2/2 ± √2 i/2, −√2/2 ± √2 i/2", "No real solutions; the roots are complex")
    expect("x^4=16", "x = ±2", "Complex roots: ±2i")
    workingCheck(Solver.details("330k^4=1320")?.steps.map(\.label).contains("Taking the fourth root of both sides") == true, "a fourth power was not solved by its root")
}

// A number over a number and a letter, 84/21a⁶, is (84/21)a⁶, as 1/2x is; the reading is said, with what
// the other reading, two fractions, gives. Roots that are simple fractions are written as fractions.
func twoReadingsTests() {
    expect("84/21a^6=8/7a^5", "a = 0, 2/7", "≈ 0, 0.285714")
    workingCheck(Analyzer.read("84/21a^6=8/7a^5")?.notes == ["84/21a⁶ is read as (84/21)·a⁶; written 84/(21a⁶) = 8/(7a⁵), it gives a = 7/2."],
                 "the other reading was not given: \(Analyzer.read("84/21a^6=8/7a^5")?.notes ?? [])")
    expect("84/(21a^6)=8/(7a^5)", "a = 7/2", "≈ 3.5")
    expect("2x^4-x^3=0", "x = 0, 1/2", "≈ 0, 0.5")
}

// From the hardening report of 2026-11-11: work that would run for minutes is given up at once and
// said so; an order of derivative is what was typed or refused; a colour is only numbers; a translucent
// colour is laid over what it is seen on, and mixed as Sass mixes it.
func robustnessTests() {
    func quick(_ input: String, _ seconds: Double = 2) -> Solution? {
        let start = Date()
        let answer = Solver.answer(input)?.solution
        workingCheck(Date().timeIntervalSince(start) < seconds, "\(input) took \(Date().timeIntervalSince(start)) s")
        return answer
    }
    workingCheck(quick("sum(k,1,100000,sum(j,1,100000,k+j))")?.exact == "Too much to work out", "nested sums were not given up")
    workingCheck(quick("sum(k,1,1000,sum(j,1,1000,k+j))")?.exact == "= 1.001×10⁹", "a nested sum within the budget was given up")
    workingCheck(quick("d1000000000/dx1000000000 x^2")?.exact == "0", "a derivative was taken a thousand million times")
    workingCheck(quick("d100/dx100 sin(exp(x))")?.exact == "Too large to write out", "a growing derivative was not given up")
    workingCheck(quick("integrate(sin(1000000000*x^2),0,1)")?.exact == "Too much to work out", "an integral that cannot settle was not given up")
    workingCheck(quick(String(repeating: "2^", count: 32) + "1")?.exact == "Too large", "a tower of powers was not answered quickly")
    workingCheck(quick("d999999999999999999999/dx999999999999999999999 x^2")?.exact == "Order too large", "an order too large for a number was taken as 1")
    workingCheck(quick("d0/dx0 x^2")?.exact == "x²", "the derivative of order 0 was not the function itself")
    for input in ["color(display-p3 1e300 0 0)", "lab(50,1e300,0)", "xyY(0.3,0.3,1e308)"] {
        workingCheck(Solver.answer(input)?.solution.exact == "Not a colour", "\(input) was shown as a colour")
    }
    for input in ["hsl(nan,50%,50%)", "hsl(1e309,50%,50%)"] {
        workingCheck(Solver.answer(input).map { $0.solution.exact == "Not a colour" } ?? true, "\(input) was shown as a colour")
    }
    expect("contrast(rgba(0,0,0,0),white)", "1 : 1", "Contrast ratio. Fails every WCAG level for text.")
    expect("contrast(rgba(0,0,0,0.5),white)", "3.98 : 1", "Contrast ratio. Meets AA for large text only.")
    expect("contrast(black,white)", "21 : 1", "Contrast ratio. Meets AAA for all text.")
    expect("mix(rgba(255,0,0,0),blue,0.5)", "#0000FF80", "50% and 50% mixed: rgba(0, 0, 255, 0.5), which is blue")
    expect("mix(red,blue)", "#800080", "50% and 50% mixed: rgb(128, 0, 128), which is purple")
}

// Statements about whole numbers proved, by contradiction or directly, or shown false by an example.
func proofTests() {
    expect("p^2-8q-11=0 has no integer solutions", "No integer solutions", "Proved by contradiction, modulo 4")
    expect("prove p^2-8q-11=0, p,q ∈ ℤ", "No integer solutions", "Proved by contradiction, modulo 4")
    expect("x^2+y^2=3 has no integer solutions", "No integer solutions", "Proved by contradiction, modulo 4")
    expect("x^2-2y^2=1 has no integer solutions", "False", "x = 1, y = 0 is a solution")
    expect("n^3-n is divisible by 6", "6 | n³ − n", "Proved directly, by cases on n modulo 6")
    expect("n^2+n is even", "n² + n is even", "Proved directly, by cases on n modulo 2")
    expect("prove (2a+1)+(2b+1) is even", "2a + 1 + 2b + 1 is even", "Proved directly")
    expect("n^2+n+1 is even", "False", "For n = 0, n² + n + 1 = 1, which is odd")
    expect("3 divides n^3+2n", "3 | n³ + 2n", "Proved directly, by cases on n modulo 3")
    expect("prove √2 is irrational", "√2 is irrational", "Proved by contradiction")
    expect("sqrt(12) is irrational", "√12 is irrational", "Proved by contradiction")
    expect("sqrt(9) is irrational", "False", "√9 = 3, a whole number")
    // What the panel copies, as LaTeX and as text, read back gives the same verdict.
    for input in ["p^2-8q-11=0 has no integer solutions", "x^2-2y^2=1 has no integer solutions", "n^3-n is divisible by 6",
                  "n^2+n is even", "n^2+n+1 is even", "prove √2 is irrational", "3 divides n^3+2n"] {
        guard let answer = Solver.answer(input), let d = Solver.details(input) else { workingCheck(false, "\(input) was not answered"); continue }
        for line in [d.equation] + d.solutions where !line.plain.hasPrefix("False") {
            for copied in [line.latex, line.plain] {
                workingCheck(Solver.answer(copied)?.solution.exact == answer.solution.exact,
                             "\(copied), copied from \(input), read back as \(Solver.answer(copied)?.solution.exact ?? "nothing")")
            }
        }
    }
    let steps = Solver.details("p^2-8q-11=0 has no integer solutions")?.steps.map(\.label) ?? []
    workingCheck(steps.starts(with: ["Supposing the contrary", "Reducing modulo 4", "Listing every remainder of p", "Reaching a contradiction"]),
                 "the proof by contradiction was not set out in its steps: \(steps)")
}

// A constant marked with !: h is the Planck constant only so; marking one letter leaves the rest
// as they were; marked constants among several equations; and small answers kept on the card.
func markedConstantTests() {
    expect("!h = 0.5g·3²", "False", "6.63×10⁻³⁴ < 44.1")
    expect("h = 0.5g·3²", "h ≈ 44.1", "Taking g = 9.8 m s⁻²")
    expect("!h = 6.63e-34", "True", "6.63×10⁻³⁴ = 6.63×10⁻³⁴")
    expect("E = !h*5e14", "E = 3.315×10⁻¹⁹", "Taking h = 6.63×10⁻³⁴ J s")
    expect("!h = 0.5g t^2", "t ≈ ±1.16321×10⁻¹⁷", "Taking h = 6.63×10⁻³⁴ J s, g = 9.8 m s⁻²")
    expect("E=!hf, f=5e14", "E = 3.315×10⁻¹⁹", "Taking f = 5×10¹⁴, h = 6.63×10⁻³⁴ J s")
    expect("x=!cf, f=2", "f = 2, x = 6×10⁸", "Taking c = 3.00×10⁸ m s⁻¹")
    expect("c = 2·!g", "g = 1.5×10⁸", "Taking c = 3.00×10⁸ m s⁻¹")
    expect("9e16 = !c^2", "True", "9×10¹⁶ = 9×10¹⁶")
    expectDetails("E=!hf, f=5e14", "E = hf", [("Substituting f = 5×10¹⁴, h = 6.63×10⁻³⁴ J s", "E = 6.63×10⁻³⁴·5×10¹⁴")])
    expect("6.62607015e-34 = 0.5g·3²", "g ≈ 1.47246×10⁻³⁴")
    expect("1e-13 = 4.5x", "x ≈ 2.22222×10⁻¹⁴")
    expect("x^2 = 2e-14x", "x = 0, 2×10⁻¹⁴")
    expect("x^2-3x=0", "x = 0, 3")
}

// C and P with letters in them, of either case: written out by their definitions, and an equation with
// the unknown in one solved where both its numbers are whole, nought or more, and no more is taken than
// there are; with the unknown below, each whole number is tried. Two calls of one function are both read.
func countingTests() {
    expect("c(5,2)", "= 10")
    expect("p(5,2)", "= 20")
    expect("c(r,r+1)", "= 0", "for r ∈ ℕ")
    expect("C(r,r+1)", "= 0", "for r ∈ ℕ")
    expect("p(r,r+1)", "= 0", "for r ∈ ℕ")
    expect("nCr(n,2)", "= (n(n − 1))/2")
    expect("c(n,3)", "= (n(n − 1)(n − 2))/6")
    expect("P(n,3)", "= n(n − 1)(n − 2)")
    expect("nC2", "= (n(n − 1))/2")
    expect("nP2", "= n(n − 1)")
    expect("C(n,n-2)", "= (n(n − 1))/2", "for n ∈ ℕ")
    expect("P(n,n)", "= n!", "for n ∈ ℕ")
    expect("P(n,n-2)", "= n!/2", "for n ∈ ℕ")
    expect("C(n,r)", "= n!/(r!(n − r)!)", "for n, r ∈ ℕ")
    expect("nCr", "= n!/(r!(n − r)!)", "for n, r ∈ ℕ")
    expect("C(n+1,2)+C(n,2)", "= n²")
    expect("C(n,2)+n", "= n²/2 + n/2")
    expectDetails("c(r,r+1)", "C(r, r + 1)", [("Applying the formula", "C(n, r) = (n(n − 1)⋯(n − r + 1))/r! = (r(r − 1)⋯0)/(r + 1)!")], ["= 0"], note: "Here r ∈ ℕ.")
    expectDetails("nCr(n,2)", "C(n, 2)", [("Applying the formula", "C(n, r) = (n(n − 1)⋯(n − r + 1))/r! = (n(n − 1))/(2!)"),
                                          ("Evaluating the factorial", "= (n(n − 1))/2"), ("Multiplying out", "= n²/2 − n/2")])
    // Equations: a root that counts nothing is rejected, and said to be.
    expect("nCr(n,2)=10", "n = 5", "n = −4 is rejected.")
    expect("nPr(n,2)=20", "n = 5", "n = −4 is rejected.")
    expect("3C(n,2)=2P(n,2)-12", "No solution", "n = −4.42443 and n = 5.42443 are rejected.")
    expect("C(n,3)=C(n,2)", "n = 5", "n = 0 and n = 1 are rejected.")
    expect("C(n,n-2)=10", "n = 5", "n = −4 is rejected.")
    expect("C(n+2,4)=15", "n = 4", "n = −5 is rejected.")
    expect("P(n,n)=120", "n = 5")
    expect("C(n,1)=5", "n = 5")
    expect("C(n,2)=0", "No solution", "n = 0 and n = 1 are rejected.")
    let labels = Solver.details("nCr(n,2)=10")?.steps.map(\.label) ?? []
    workingCheck(labels.prefix(3) == ["Applying the formula", "Evaluating the factorial", "Multiplying both sides by 2"] && labels.last == "Rejecting n = −4",
                 "C(n, 2) = 10 was not worked as on paper: \(labels)")
    workingCheck(Solver.details("nCr(n,2)=10")?.solutions.map(\.plain) == ["n = 5"], "n = −4 was left among the solutions")
    // No root a whole number at all: the binomial coefficient for any n, as in an expansion.
    expect("c(n,2)=-1/8", "n = 1/2", "≈ 0.5")
    // The unknown below: each whole number tried.
    expect("nCr(10,r)=45", "r = 2, 8", "for r ∈ ℕ")
    expect("P(5,r)=20", "r = 2", "for r ∈ ℕ")
    expect("C(2n,n)=20", "n = 3", "for n ∈ ℕ")
    expect("C(10,r)=1000", "No solution", "No whole number r from 0 to 10 satisfies the equation.")
    // Two calls of one function are both read, and one inside another.
    expect("nCr(5,2)+nCr(6,3)", "= 30")
    expect("max(1,2)+max(3,4)", "= 6")
    expect("log(8,2)+log(9,3)", "= 5")
    expect("nCr(nCr(4,2),2)", "= 15")
    // Not a C or a P: a function of two letters defined, a probability, a pressure, an activity.
    expect("p(x,y)=x+y", nil)
    for typed in ["P(X=2)", "P(A∩B)", "101 kPa to atm", "1013 hPa", "5 mCi"] {
        workingCheck(!Prose.tidy(typed).contains("⒫") && !Prose.tidy(typed).contains("⒞"), "\(typed) was read as a choice: \(Prose.tidy(typed))")
    }
}

// What the pointer means by how fast it goes (Pace): each movement played at 120 looks a second.
func paceTests() {
    typealias Move = (seconds: Double, speed: CGFloat)
    // Along a line, from x at the first; the card or the panel is the part of it from 0 to 600. When it was acted on, if it was.
    func arrives(from x: CGFloat, _ moves: [Move], held: Bool = false) -> Double? {
        var arrival = Pace.Arrival(), x = x, t = 0.0
        for move in moves { for _ in 0..<Int((move.seconds * 120).rounded()) {
            x += move.speed / 120; t += 1.0 / 120
            if arrival.look(CGPoint(x: x, y: 0), inside: (0...600).contains(x), held: held, at: t) == .act { return t }
        } }
        return nil
    }
    func leaves(from x: CGFloat, _ moves: [Move], held: Bool = false) -> Double? {
        var departure = Pace.Departure(), x = x, t = 0.0
        for move in moves { for _ in 0..<Int((move.seconds * 120).rounded()) {
            x += move.speed / 120; t += 1.0 / 120
            if departure.look(CGPoint(x: x, y: 0), beyond: max(x - 600, -x, 0), held: held, ready: true, at: t) == .act { return t }
        } }
        return nil
    }
    workingCheck(arrives(from: -300, [(1, 1500)]) == nil, "a pointer crossing the card in a hurry opened it")
    workingCheck(arrives(from: 0, Array(repeating: [(0.3, 1500), (0.3, -1500)], count: 4).flatMap { $0 }) == nil, "a pointer going to and fro over the card in a hurry opened it")
    let stopped = arrives(from: -300, [(0.4, 1500), (0.5, 0)])
    workingCheck(stopped.map { $0 > 0.4 && $0 < 0.5 } == true, "a pointer come to a stop on the card opened it at \(stopped ?? -1) s, and not within 0.1 s of stopping")
    let slowed = arrives(from: -30, [(0.4, 150)])
    workingCheck(slowed.map { $0 < 0.3 } == true, "a pointer going slowly over the card did not open it: \(slowed ?? -1)")
    workingCheck(arrives(from: 300, [(0.5, 0)], held: true) == nil, "a pointer with its button held opened the card")
    workingCheck(leaves(from: 500, [(0.15, 1800), (0.15, -1800), (0.4, 0)]) == nil, "a pointer out of the panel and back in a hurry closed it")
    let gone = leaves(from: 560, [(0.1, 1800), (0.5, 0)])
    workingCheck(gone.map { $0 < 0.2 } == true, "a pointer stopped outside the panel closed it at \(gone ?? -1) s, and not within 0.1 s of stopping")
    let running = leaves(from: 590, [(1, 1500)])
    workingCheck(running.map { $0 > 0.25 && $0 < 0.35 } == true, "a pointer gone for good in a hurry closed the panel at \(running ?? -1) s")
    workingCheck(leaves(from: 598, [(0.05, 120), (0.15, 0), (0.05, -120), (0.5, 0)]) == nil, "a pointer that slipped over the edge and back closed the panel")
    workingCheck(leaves(from: 590, [(1, 400)], held: true) == nil, "a drawing dragged past the edge closed the panel")
    // The speed chosen in the settings: a quarter is the usual time, and faster is always shorter.
    let shares = [0, 0.25, 0.5, 0.75, 1].map { Pace.share($0) }
    workingCheck(zip(shares, shares.dropFirst()).allSatisfy { $0 > $1 } && abs(shares[1] - 1) < 0.01 && Pace.share(9) == shares[4] && Pace.share(-9) == shares[0], "the speeds of opening are \(shares)")
    func closes(_ share: Double) -> Double? {
        var departure = Pace.Departure(share: share)
        return (1...120).map { Double($0) / 120 }.first { departure.look(CGPoint(x: 700, y: 0), beyond: 100, held: false, ready: true, at: $0) == .act }
    }
    workingCheck((closes(0.45) ?? 1) < 0.11 && (closes(1) ?? 0) > 0.15, "a pointer gone closed the panel at \(closes(0.45) ?? -1) s fast and \(closes(1) ?? -1) s as usual")
    // Thrown to and fro as a hand does it, slowing to nothing at each turn: from the middle of the card to a place well above it.
    func turning(_ times: Double, _ look: (CGPoint, Bool, Double) -> Pace.Verdict) -> Double? {
        for i in 0..<480 {
            let t = Double(i) / 120, y = 95 * (1 - cos(t * times * 2 * .pi))
            if look(CGPoint(x: 0, y: y), y <= 30, t) == .act { return t }
        }
        return nil
    }
    for times in [4.0, 3, 2, 1.4, 1] {
        var arrival = Pace.Arrival()
        let opened = turning(times) { arrival.look($0, inside: $1, held: false, at: $2) }
        workingCheck(opened == nil, "a pointer thrown up and down over the card \(times) times a second opened it as it turned, at \(opened ?? -1) s")
    }
    for times in [4.0, 3, 2] {   // slower than that, it is outside for long enough to have gone
        var departure = Pace.Departure()
        let closed = turning(times) { departure.look($0, beyond: $1 ? 0 : $0.y - 30, held: false, ready: true, at: $2) }
        workingCheck(closed == nil || times == 2 && closed! >= Pace.Departure.long, "a pointer thrown out of the panel and back \(times) times a second closed it as it turned, at \(closed ?? -1) s")
    }
    // Brought to the card, slowing all the way to a stop at 0.25 s: it opens as the hand arrives, and does not wait for a rest.
    var arrival = Pace.Arrival(), arrived: Double?
    for i in 0..<120 where arrived == nil {
        let t = Double(i) / 120, y = 190 * pow(1 - min(1, t / 0.25), 3)
        if arrival.look(CGPoint(x: 0, y: y), inside: y <= 30, held: false, at: t) == .act { arrived = t }
    }
    workingCheck(arrived.map { $0 < 0.3 } == true, "a pointer brought to the card opened it at \(arrived ?? -1) s, and not within 0.05 s of arriving")
}
