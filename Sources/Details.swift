import Foundation

// What the card opens into: the equation typeset, the key steps to the answer, every solution,
// and the function to plot with its roots marked.

struct Step {
    var label: String       // "Factorising"
    var math: Math?         // (2n + 1)(n + 1) = 0
    var note: String? = nil // a sentence, where the step is a method rather than a line of algebra
}

struct Details {
    var name: String
    var equation: Math
    var steps: [Step]
    var solutions: [Math]
    var note: String?           // "A further 306 solutions lie in the interval −1000 ≤ n ≤ 1000."
    var f: (Double) -> Double   // left side minus right side
    var roots: [Double]         // the solutions listed, to mark on the plot
    var graph: Graph? = nil      // none for a value worked out, which has nothing to plot
    var whole: String? = nil     // what copying any line of the solutions gives, where they are one value over several lines
    var title: String? = nil     // the heading of the solutions where they are not solutions: a curve's Features
    var bishop: (picture: String, fingerprint: String)? = nil    // a digest as ssh-keygen draws one, and the line above it
    var draft: CommandDraft? = nil          // the command its options are switched on into
    var sheets: [Sheet] = []                // rows of words and commands: a package's, and how it is used
    var truthTable: TruthTable? = nil       // a logic circuit's every row
    var circuit: CircuitLayout? = nil       // and its gates, drawn
    var probe: CircuitProbe? = nil          // the row they are both looking at
    var argand: Argand? = nil               // a complex number, on the plane
    var unitCircle: UnitCircle? = nil       // the angle of a sine whose value is known exactly, on the circle
    var chromaticity: Chromaticity? = nil   // a colour's place on the CIE 1931 diagram, drawn in place of the graph
    var diagram: AstroDiagram? = nil        // an orbit, a star on the H–R diagram, a black hole, a spectrum, drawn above the graph
    var astronomyWorking: AstronomyWorking? = nil

    struct Presentation {
        var steps: [Step]
        var solutionTitle: String
        var solutionNote: String?
    }

    // An operation that reaches the answer belongs to the answer row. Keep its explanation,
    // without drawing the same long expression once under Working and again under Solution.
    var presentation: Presentation {
        var visible = steps
        var title = solutions.count == 1 ? "Solution" : "Solutions"
        var note: String?
        let alternativeForms = solutions.count == 2 && roots.count <= 1 &&
            solutions.last.map { $0.plain.hasPrefix("= ") || $0.plain.hasPrefix("≈ ") } == true
        if solutions.count == 1 || alternativeForms {
            if let last = visible.last, let math = last.math,
               solutions.contains(where: { $0.plain == math.plain }) {
                visible.removeLast()
                title = last.label == "Hence" ? "Solution" : "Solution (\(last.label))"
                note = last.note
            }
        }
        return Presentation(steps: visible, solutionTitle: self.title ?? title, solutionNote: note)
    }
}

// Lines and curves in the plane, and the points where they cross. One equation is drawn as its
// two sides, y = left and y = right; a system as one line per equation.
struct Graph {
    let id = UUID()       // told from another by it: a curve is a function, and two of those are not compared
    struct Curve {
        enum Shape {
            case function((Double) -> Double)   // y as a function of x
            case vertical(Double)               // x = a constant
            case implicit((Double, Double) -> Double)   // where g(x, y) = 0: a circle, say
            case samples([CGPoint])             // measured or computed points joined in order: a light curve, an orbit
        }
        var shape: Shape
        var label: Math
        var asymptote = false               // drawn fainter, as what the curve nears and not a curve asked for
    }
    var xName: String
    var yName: String
    var curves: [Curve]
    var points: [CGPoint]
    // The window to open on, where the curve's own scale would leave the point lost: an orbit
    // measured in astronomical units against years, a spectrum in nanometres.
    var frame: (x: ClosedRange<Double>, y: ClosedRange<Double>)? = nil
    // Axis titles with their units, where the axes are quantities: Time / days, Relative flux.
    var titles: (x: String, y: String)? = nil
    // A unit across as long as a unit up, however the points lie: an orbit stays round.
    var equalScale = false
}

extension Expr {
    // π or e on its own, or a physical constant: a value with a name and nothing to work out.
    var isNamedConstant: Bool {
        switch self {
        case .constant: return true
        case .num(let v): return v == Double.pi || v == M_E
        default: return false
        }
    }
}

extension Solver {
    // Drop a bare "Hence" that repeats the answer, while keeping the operation that obtained it.
    static func details(_ typed: String, real: Bool = false) -> Details? {
        guard let found = answer(typed, real: real), var d = found.details else { return nil }
        // Keep a step that explains an operation, even if it reaches the final answer. Removing
        // it used to hide an entire one-step integral, or the division that solves an equation.
        if let last = d.steps.last, last.label == "Hence", last.math?.plain == d.solutions.first?.plain { d.steps.removeLast() }
        if d.steps.count > 1, let last = d.steps.last?.math?.plain, last == d.steps[d.steps.count - 2].math?.plain { d.steps.removeLast() }
        // (0 = 0) = 0 was read as 1 = 0: the working says so first.
        if !found.judged.isEmpty {
            d.steps.insert(Step(label: found.judged.count == 1 ? "Taking the statement in brackets as a number" : "Taking each statement in brackets as a number",
                                math: nil, note: found.judged.joined(separator: "; ") + ". A true statement counts as 1, and a false one as 0."), at: 0)
        }
        return d
    }

    static func details(of eq: Equation) -> Details {
        let n = eq.unknown
        let (leftMath, rightMath) = (typeset(eq.left, n), typeset(eq.right, n))
        let header = row(leftMath, t(" = "), rightMath)
        let f = { (x: Double) in eq.left.eval(x) - eq.right.eval(x) }
        // With a physical constant in it, the equation is worked on with the value written in,
        // and in decimals: the constant is only a few figures itself.
        let constants = eq.constants
        let worked = Equation(left: eq.left.withValues, right: eq.right.withValues, unknown: n)
        let written = constants.isEmpty ? header : row(typeset(worked.left, n), t(" = "), typeset(worked.right, n))
        var d: Details
        if let lost = eq.left.lostPart ?? eq.right.lostPart {
            let unsolved = lost.unsolved(n)
            return Details(name: n, equation: header, steps: [Step(label: "Why it is not solved", math: nil, note: unsolved.approx)],
                           solutions: [t(unsolved.exact)], note: nil, f: f, roots: [])
        } else if let counting = CountingEquation(worked) {
            d = counting.details(written, f: f)
            // Whole numbers tried one by one have no curve between them to draw.
            if counting.tried != nil { return d }
        } else if constants.isEmpty, let solved = strategic(worked) {
            d = Details(name: n, equation: written, steps: solved.steps, solutions: solved.lines(n), note: solved.note, f: f, roots: solved.roots.map { $0.eval(0) })
        } else if let l = poly(worked.left), let r = poly(worked.right) {
            d = polynomialDetails(trim(sub(l, r)), n, written, f, exact: constants.isEmpty && Options.exact, original: constants.isEmpty ? worked : nil)
            if constants.isEmpty, let steps = Working.linear(worked) { d.steps = steps }
            // (x + 1)² = 9, with x in it once: worked from the outside in, a root taken of each side.
            if constants.isEmpty, let steps = Strategy.once(worked) { d.steps = steps }
        } else if let rational = RationalEquation.parse(worked), rational.solution != nil {
            d = rational.details(written, f: f)
        } else {
            d = numericDetails(worked, n, written, f)
        }
        if !constants.isEmpty {
            d.equation = header
            d.steps.insert(Step(label: "Substituting " + Constants.values(constants), math: written), at: 0)
        }
        // x_1 = 10 is its own answer, shown for the sake of its subscript: there is no working.
        if case .unknown = eq.left, case .num = eq.right { d.steps = [] }
        // A height that is only rounding noise is marked as zero. Nothing is drawn at all round
        // the mass of the Earth or the charge on an electron: there is no scale to draw it to.
        let points = d.roots.map { x in
            let y = eq.left.eval(x)
            return CGPoint(x: x, y: abs(y) < 1e-12 ? 0 : y)
        }
        if points.allSatisfy({ ($0.x == 0 || abs($0.x) > 1e-9) && abs($0.x) < 1e12 && !(abs($0.y) >= 1e12) }) {
            d.graph = Graph(xName: n, yName: "y",
                            curves: [Graph.Curve(shape: .function { eq.left.eval($0) }, label: row(t("y = "), leftMath)),
                                     Graph.Curve(shape: .function { eq.right.eval($0) }, label: row(t("y = "), rightMath))],
                            points: points)
        }
        return d
    }
}

// MARK: - Values worked out

// "(20/3)" and "(1 + 2)", not "(1 + 2)(3 + 4)": the first bracket closes at the very end.
func wholly(bracketed s: String) -> Bool {
    let text = s.trimmingCharacters(in: .whitespaces)
    guard text.first == "(", text.last == ")" else { return false }
    var depth = 0
    for (i, c) in text.enumerated() {
        if c == "(" { depth += 1 } else if c == ")" { depth -= 1 }
        if depth == 0 && i < text.count - 1 { return false }
    }
    return depth == 0
}

// Arithmetic done the way it is on paper: every operation whose inputs are already numbers is
// done at once, and the expression written out again, until one number is left. The nested
// fractions of a PES calculation come down subtraction, then division, then division.
func evaluationDetails(_ ev: Evaluation) -> Details {
    var d = worked(ev)
    // tan(π/2): there is nothing to be worked out on the way to there being no value.
    if ev.solution?.exact == "Undefined", let why = ev.expr.undefinedReason, why.hasPrefix("The tangent") { d.steps = [Step(label: "Why there is no value", math: nil, note: why)] }
    Trigonometry.draw(ev.expr, in: &d)
    return d
}

private func worked(_ ev: Evaluation) -> Details {
    // With no name the sum stands by itself, and each line of working begins with its "=".
    let lead = ev.name.map { "\($0) = " } ?? "= "
    var d = Details(name: ev.name ?? "", equation: row(t(ev.name == nil ? "" : lead), typeset(ev.expr, "")), steps: [], solutions: [],
                    note: nil, f: { _ in .nan }, roots: [])
    // A sum on its own is written out term by term, each term worked out, then added up.
    if case .sum(let k, let from, let to, let body, let product) = ev.expr,
       let range = Expr.range(from.eval(0), to.eval(0)), !range.isEmpty {
        let all = Array(range)
        let shown: [Int?] = all.count <= 6 ? all : Array(all.prefix(3)) + [nil] + Array(all.suffix(2))
        func line(_ term: (Int) -> Math) -> Math {
            var parts: [Math] = [t(lead)]
            for (i, n) in shown.enumerated() {
                if i > 0 { parts.append(t(product ? " × " : " + ")) }
                parts.append(n.map(term) ?? t("…"))
            }
            return .row(parts)
        }
        d.steps.append(Step(label: product ? "Writing out the factors" : "Writing out the terms", math: line { termMath(body.setting(k, to: Double($0))) }))
        if case .index = body {} else {
            d.steps.append(Step(label: product ? "Evaluating each factor" : "Evaluating each term", math: line { t(decimal(body.setting(k, to: Double($0)).eval(0))) }))
        }
        d.steps.append(Step(label: product ? "Multiplying the factors" : "Adding the terms", math: t(lead + decimal(ev.value))))
        d.solutions = evaluationSolutions(ev)
        return d
    }

    if let steps = listSteps(ev.expr, lead: lead) ?? geometricSteps(ev.expr, lead: lead) ?? ExactWorking.takenOut(ev.expr)?.steps {
        d.steps = steps
        d.solutions = evaluationSolutions(ev)
        return d
    }

    var e = ev.expr
    // A physical constant is first written in as its value.
    let constants = e.constants
    if !constants.isEmpty {
        e = e.withValues
        d.steps.append(Step(label: "Substituting " + Constants.values(constants), math: row(t(lead), typeset(e, ""))))
    }
    if let steps = choiceSteps(e, lead: lead, solution: ev.solution) {
        d.steps += steps
        d.solutions = evaluationSolutions(ev)
        return d
    }
    // Whatever has a root, a sine or π in it and an exact value: worked to it a round at a time (ExactWorking.swift).
    if ev.surd != nil || (constants.isEmpty && Options.exact && ExactWorking.applies(e)), !ev.isLost, let (steps, value) = ExactWorking.steps(e, lead: lead), value.isReal {
        d.steps += steps
        // √2 and 2π are in their simplest form as typed: what is left is the decimal.
        if d.steps.isEmpty, let line = ev.solution, line.exact.contains("≈") { d.steps.append(Step(label: "Evaluating as a decimal", math: t(line.exact))) }
        d.solutions = evaluationSolutions(ev)
        return d
    }
    if constants.isEmpty, !ev.isLost, let steps = Working.arithmetic(e, lead: lead) {
        d.steps += steps
        d.solutions = evaluationSolutions(ev)
        return d
    }
    var folds = 0
    // With a part beyond what can be held, 10⁻⁴⁰⁰, the working would end in a 0 that is not its value.
    while !ev.isLost {
        // Forty rounds are as many as anyone reads; a sum of hundreds of terms is finished at once,
        // rather than taking seconds a round at a time.
        if d.steps.count >= 40 {
            d.steps.append(Step(label: "Working out the rest", math: nil, note: "What is left is worked in the same way, a round at a time."))
            break
        }
        let factorials = readyFactorials(e)
        let (next, done) = reduceOnce(e)
        // A minus on a number is folded in without a step of its own, and the round after it may
        // have an operation to do: -11-50 is -11 less 50, not a sum with nothing in it to do.
        if done.isEmpty, folds < 8, String(describing: next) != String(describing: e) { e = next; folds += 1; continue }
        e = next
        guard !done.isEmpty, !e.hasNonFinite else { break }
        d.steps.append(Step(label: reductionLabel(done, factorials: factorials), math: row(t(lead), typeset(e, ""))))
    }
    // Where nothing was left to do on paper, what the value is, or why there is none.
    if d.steps.isEmpty, let line = ev.solution {
        if ["Undefined", "Too large", "Too small", "Too much to work out"].contains(line.exact) {
            d.steps.append(Step(label: line.exact == "Undefined" ? "Why there is no value" : "Why it is not shown", math: nil, note: line.approx))
        } else if !ev.value.isFinite {
            d.steps += ComplexValue.inverseSteps(ev.expr) ?? ImaginaryAngle.steps(ev.expr) ?? [Step(label: "Using i² = −1", math: t(line.exact), note: line.approx)]
            d.graph = ImaginaryAngle.graph(ev.expr)
        } else if ev.expr.isNamedConstant {
            d.steps.append(Step(label: "Evaluating the constant", math: t(line.exact)))
        }
    }
    d.solutions = evaluationSolutions(ev)
    return d
}

// The value, and its decimal where the card gives one. What was taken for a constant is in the
// working, not among the answers.
// The mean of a list, its median, and its spread, as they are worked on paper and in fractions.
private func listSteps(_ e: Expr, lead: String) -> [Step]? {
    guard case .apply(let f, let args) = e, ["mean", "average", "avg", "median", "var", "variance", "varp", "stdev", "stdevp"].contains(f), (2...20).contains(args.count),
          case let v = args.compactMap({ a -> Rational? in if case .exact(let r)? = a.number { r } else { nil } }), v.count == args.count else { return nil }
    func s(_ r: Rational) -> String { r.terminatingDecimal.map { $0.count <= 6 ? $0 : r.description } ?? r.description }
    func b(_ r: Rational) -> String { r.isNegative || s(r).contains("/") ? "(\(s(r)))" : s(r) }
    func add(_ xs: [Rational]) -> Rational? { xs.reduce(Rational(0)) { a, x in a.flatMap { $0 + x } } }
    if f == "median" {
        let sorted = v.sorted { $0.double < $1.double }, k = sorted.count
        var steps = [Step(label: "Ordering the values", math: t(sorted.map(s).joined(separator: ", ")))]
        if k % 2 == 1 { steps.append(Step(label: "Taking the middle value", math: t(lead + s(sorted[k / 2])), note: "It is number \(k / 2 + 1) of \(k).")) }
        else if let sum = sorted[k / 2 - 1] + sorted[k / 2], let half = sum / Rational(2)! {
            steps.append(Step(label: "Taking the mean of the middle two", math: row(t(lead), .fraction(t("\(s(sorted[k / 2 - 1])) + \(b(sorted[k / 2]))"), t("2")), t(" = \(s(half))"))))
        }
        return steps
    }
    guard let total = add(v), let n = Rational(v.count), let mean = total / n else { return nil }
    let first = Step(label: "Finding the mean", math: row(t("x̄ = "), .fraction(t(v.enumerated().map { $0.offset == 0 ? s($0.element) : " + " + b($0.element) }.joined()), t("\(v.count)")), t(" = "), .fraction(t(s(total)), t("\(v.count)")), t(mean.isWhole || s(mean) != mean.description ? " = \(s(mean))" : "")))
    if ["mean", "average", "avg"].contains(f) {
        return [Step(label: "Adding the values", math: t("Σx = \(v.enumerated().map { $0.offset == 0 ? s($0.element) : " + " + b($0.element) }.joined()) = \(s(total))")),
                Step(label: "Dividing by how many there are", math: row(t("x̄ = "), .fraction(t(s(total)), t("\(v.count)")), t(" = \(s(mean))")))]
    }
    let away = v.compactMap { ($0 - mean).flatMap { $0 * $0 } }
    guard away.count == v.count, let squares = add(away) else { return nil }
    let sample = ["var", "variance", "stdev"].contains(f), below = sample ? v.count - 1 : v.count
    guard let d = Rational(below), let variance = squares / d else { return nil }
    var steps = [first,
                 Step(label: "Squaring each distance from the mean", math: t("Σ(x − x̄)² = " + away.enumerated().map { ($0.offset == 0 ? "" : " + ") + s($0.element) }.joined() + " = \(s(squares))")),
                 Step(label: sample ? "Dividing by n − 1" : "Dividing by n", math: row(t("σ² = "), .fraction(t(s(squares)), t("\(below)")), t(" = \(s(variance))")), note: sample ? "For a sample, one less than the number of values." : nil)]
    if f.hasPrefix("stdev"), let root = Surd(variance).squareRoot {
        steps.append(Step(label: "Taking the square root", math: row(t("σ = "), .root(t(s(variance))), t(" = "), typeset(root.expression, ""))))
    }
    return steps
}

// a + ar + ar² + …, to infinity: a/(1 − r).
private func geometricSteps(_ e: Expr, lead: String) -> [Step]? {
    guard case .sum(let k, let from, let to, let body, false) = e, to.eval(0) == .infinity, let start = Rational(decimal: from.eval(0)), start.isWhole else { return nil }
    let terms = (0..<5).map { body.setting(k, to: Double(start.top + $0)).eval(0) }
    guard terms.allSatisfy({ $0.isFinite && $0 != 0 }), let (ap, aq) = rational(terms[0]), let (rp, rq) = rational(terms[1] / terms[0]), let a = Rational(ap, aq), let r = Rational(rp, rq), abs(r.double) < 1,
          zip(terms, terms.dropFirst()).allSatisfy({ abs($1 / $0 - r.double) < 1e-9 }), let one = Rational.one - r, let sum = a / one else { return nil }
    func m(_ r: Rational) -> Math { typeset(Surd(r).expression, "") }
    return [Step(label: "Identifying the geometric series", math: row(t("a = "), m(a), t(",  r = "), m(r)), note: "Each term is the one before multiplied by r, and |r| < 1, so the sum converges."),
            Step(label: "Applying the formula for the sum to infinity", math: row(t("S = "), .fraction(t("a"), t("1 − r")), t(" = "), .fraction(m(a), row(t("1 − "), r.isNegative ? .group(m(r)) : m(r))))),
            Step(label: "Simplifying", math: row(t(lead), m(sum)))]
}

private func evaluationSolutions(_ ev: Evaluation) -> [Math] {
    guard let solution = ev.solution else { return [] }
    guard solution.approx != nil, ev.expr.constants.isEmpty else { return [t(solution.exact)] }
    return answerLines(solution)
}

// The answer's lines in the panel: the answer, and beneath it its other form where it has one, 5/2
// under 2.5 or FF under 255. Not a sentence saying why there is no answer, or how it was found, It
// has no real value.: that is no second result, and the card and the working say it already.
func answerLines(_ s: Solution) -> [Math] {
    guard let other = s.approx, !other.hasSuffix(".") else { return [t(s.exact)] }
    return [t(s.exact), t(other)]
}

// C(5, 2) and P(5, 2) worked out by the formula, as on paper: the larger factorial below the line
// cancels into the one above, and what is left is multiplied out and divided.
private func choiceSteps(_ e: Expr, lead: String, solution: Solution?) -> [Step]? {
    // Its two numbers as they work out exactly, C(1/2, 3) as well as C(5, 2).
    guard case .op(let o, let ea, let eb) = e, o == "⒞" || o == "⒫", let solution,
          case .exact(let ra)? = ea.number, case .exact(let rb)? = eb.number else { return nil }
    let (a, b) = (ra.double, rb.double)
    guard rb.isWhole, b >= 0, b <= 1000 else { return nil }
    let combination = o == "⒞"
    // n not a whole number, or below r: the factorials do not apply, and the r factors of
    // n(n − 1)⋯(n − r + 1) are multiplied out instead, C(1/2, 3) being (1/2·(−1/2)·(−3/2))/3!.
    guard ra.isWhole, a >= b, a <= 1000 else { return fallingSteps(ra, Int(b), combination: combination, lead: lead, solution: solution) }
    let (n, r) = (Int(a), Int(b))
    func fact(_ k: Int) -> Math { t("\(k)!") }
    // 5·4, and 100·99·…·51 where it would be long.
    func product(_ factors: [Int]) -> Math {
        let shown = factors.count <= 6 ? factors.map(String.init) : factors.prefix(2).map(String.init) + ["…", String(factors.last!)]
        return t(shown.joined(separator: "·"))
    }
    let general: Math = combination ? .fraction(t("n!"), row(t("r!"), .group(t("n − r")), t("!"))) : .fraction(t("n!"), row(.group(t("n − r")), t("!")))
    let applied: Math = combination ? .fraction(fact(n), row(fact(r), t("·"), fact(n - r))) : .fraction(fact(n), fact(n - r))
    var steps = [Step(label: "Applying the formula", math: row(t(combination ? "C(n, r) = " : "P(n, r) = "), general, t(" = "), applied))]
    let answer = t(solution.exact)
    // What is left above the line once the larger factorial below it has cancelled: n down to
    // one more than it; and below the line, for C, the smaller factorial.
    let big = combination ? max(r, n - r) : n - r
    let k = n - big
    let above = Array(stride(from: n, to: big, by: -1))
    if k == 0 {
        steps.append(Step(label: big == 0 ? "Using 0! = 1" : "Cancelling \(big)!" + (combination ? ", as 0! = 1" : ""), math: answer))
        return steps
    }
    if big == 0, !combination {
        steps.append(Step(label: "Using 0! = 1", math: row(t(lead), fact(n))))
        steps.append(Step(label: "Evaluating the factorial", math: answer))
        return steps
    }
    let below = combination ? Array(stride(from: k, through: 1, by: -1)) : []
    if k == 1 {
        steps.append(Step(label: "Cancelling \(big)!", math: answer))
        return steps
    }
    let left: Math = below.isEmpty ? product(above) : .fraction(product(above), k > 6 ? fact(k) : product(below))
    steps.append(Step(label: "Cancelling \(big)!", math: row(t(lead), left)))
    // Multiplied out where the numbers stay short; the value straight away where they would not.
    guard k <= 6 else { steps.append(Step(label: "Hence", math: answer)); return steps }
    let top = above.reduce(1, *), bottom = below.reduce(1, *)
    if below.isEmpty {
        steps.append(Step(label: "Multiplying", math: answer))
    } else {
        steps.append(Step(label: "Multiplying", math: row(t(lead), .fraction(t("\(top)"), t("\(bottom)")))))
        steps.append(Step(label: "Dividing", math: answer))
    }
    return steps
}

// C(n, r) and P(n, r) for an n that is not a whole number, or is less than r: the r factors
// n, n − 1, … written out, multiplied, and for C divided by r!.
private func fallingSteps(_ n: Rational, _ r: Int, combination: Bool, lead: String, solution: Solution) -> [Step]? {
    guard r <= 12 else { return nil }
    let name = combination ? "C" : "P"
    let answer = t(solution.exact)
    guard r > 0 else { return [Step(label: "Using \(name)(n, 0) = 1", math: answer)] }
    // −1/2 in brackets where it is one of several factors.
    func factor(_ x: Rational) -> Math {
        let m = x.isWhole ? t(minus(x.top)) : fractionMath(x.top, x.bottom)
        return x.isNegative ? .group(m) : m
    }
    let factors = (0..<r).compactMap { n - Rational($0)! }
    guard factors.count == r, case .exact(let product) = Number.falling(.exact(n), r) else { return nil }
    let written = Math.row(factors.enumerated().flatMap { i, x in (i == 0 ? [] : [t("·")]) + [factor(x)] })
    let general: Math = combination ? .fraction(t("n(n − 1)⋯(n − r + 1)"), t("r!")) : t("n(n − 1)⋯(n − r + 1)")
    let applied: Math = combination ? .fraction(written, t("\(r)!")) : written
    var steps = [Step(label: "Applying the formula", math: row(t("\(name)(n, r) = "), general, t(" = "), applied))]
    let value: Math = product.isWhole ? t(minus(product.top)) : fractionMath(product.top, product.bottom)
    if combination, r > 1 {
        steps.append(Step(label: "Multiplying", math: row(t(lead), .fraction(value, t("\(Int(factorial(Double(r))))")))))
        steps.append(Step(label: "Dividing", math: answer))
    } else {
        steps.append(Step(label: "Multiplying", math: answer))
    }
    return steps
}

// What a round of reduceOnce did, as the title of its step: "Multiplying", or "Simplifying" where
// it did more than one kind of thing.
func reductionLabel(_ done: Set<Character>, factorials: Int) -> String {
    let names: [Character: String] = ["+": "Adding", "-": "Subtracting", "*": "Multiplying", "/": "Dividing", "^": "Evaluating the power",
                                      "f": "Evaluating the function", "!": "Evaluating the factorial", "s": "Evaluating the sum",
                                      "°": "Converting to radians", "%": "Taking the remainder"]
    if done == ["!"], factorials > 1 { return "Evaluating the factorials" }
    if done == ["⒞"] { return "Evaluating the combination" }
    if done == ["⒫"] { return "Evaluating the permutation" }
    if done.count == 1, let one = done.first, Binary.table[one] != nil, one != "%" { return "Evaluating the function" }
    return done.count == 1 ? names[done.first!] ?? "Simplifying" : "Simplifying"
}

// One round: every operation on numbers alone is replaced by its result. Returns which kinds of
// operation were done ("f" for a function, "!" for a factorial); a lone minus on a number is
// folded in silently.
func reduceOnce(_ e: Expr) -> (Expr, Set<Character>) {
    switch e {
    case .num, .unknown, .index, .constant:
        return (e, [])
    case .sum:
        return e.hasUnknown ? (e, []) : (.num(e.eval(0)), ["s"])
    case .neg(let a):
        if case .num(let v) = a { return (.num(-v), []) }
        let (r, done) = reduceOnce(a)
        if case .num(let v) = r, done.isEmpty { return (.num(-v), []) }
        return (.neg(r), done)
    case .op(let o, let a, let b):
        if case .num = a, case .num = b { return (.num(e.eval(0)), [o]) }
        let (l, dl) = reduceOnce(a), (r, dr) = reduceOnce(b)
        return (.op(o, l, r), dl.union(dr))
    case .call(let f, let a):
        if case .num = a { return (.num(e.eval(0)), [f == "fact" ? "!" : f == "deg" ? "°" : "f"]) }
        let (r, done) = reduceOnce(a)
        return (.call(f, r), done)
    case .apply(let f, let args):
        if args.allSatisfy({ if case .num = $0 { true } else { false } }) { return (.num(e.eval(0)), ["f"]) }
        let steps = args.map(reduceOnce)
        return (.apply(f, steps.map(\.0)), steps.reduce(into: Set<Character>()) { $0.formUnion($1.1) })
    }
}

// How many factorials are of plain numbers, to be worked out in the next round.
func readyFactorials(_ e: Expr) -> Int {
    switch e {
    case .call("fact", .num): return 1
    case .neg(let a), .call(_, let a): return readyFactorials(a)
    case .op(_, let a, let b): return readyFactorials(a) + readyFactorials(b)
    default: return 0
    }
}

// MARK: - Polynomials

private let negativeSquare = "The square of a real number is never negative; the equation therefore has no real solution."
private let negativeDiscriminant = "The discriminant is negative; the equation therefore has no real solution."

// exact: whole-number coefficients are worked in fractions and surds. Without it, as when a
// physical constant has gone in, everything is in decimals.
func polynomialDetails(_ p: Poly, _ n: String, _ header: Math, _ f: @escaping (Double) -> Double, exact: Bool = true, original: Equation? = nil) -> Details {
    var d = Details(name: n, equation: header, steps: [], solutions: [], note: nil, f: f, roots: [])
    switch p.count {
    case 0:
        d.steps = [Step(label: "Simplifying", math: t("0 = 0"), note: "This holds for every real value of \(n).")]
        d.solutions = [t("\(n) ∈ ℝ")]
        return d
    case 1:
        d.steps = [Step(label: "Simplifying", math: t("\(decimal(p[0])) = 0"), note: "This is a contradiction; no value of \(n) satisfies the equation.")]
        d.solutions = [t("No solution")]
        return d
    default:
        break
    }

    guard exact, var c = integerCoefficients(p), c.count <= 3 else {
        let p = p.last! < 0 ? p.map { -$0 } : p
        let roots = realRoots(p).sorted()
        let standard = row(polyMath(p, n), t(" = 0"))
        // A linear equation is rearranged straight away, as on paper: 3.4641v = 10.2.
        if standard.plain != header.plain, p.count > 2 {
            d.steps += original.map { Working.standardForm($0, target: p) } ?? [Step(label: "Writing in standard form", math: standard)]
        }
        // axⁿ + c = 0, a power and a number only: xⁿ by itself, then its nth root, as x² is square-rooted.
        let degree = p.count - 1
        if p.count > 3, p.dropFirst().dropLast().allSatisfy({ $0 == 0 }) {
            let value = -p[0] / p[degree]
            let power = Math.power(t(n), t("\(degree)"))
            d.steps.append(Step(label: "Isolating " + power.plain, math: row(power, t(" = "), closedForm(value))))
            let even = degree % 2 == 0
            if even && value < 0 {
                d.steps.append(Step(label: "Hence", math: row(power, t(" < 0")), note: "An even power of a real number is never negative, so there is no real solution."))
                d.solutions = [t("No real solutions")]
                return d
            }
            let root = (value < 0 ? -1.0 : 1.0) * pow(abs(value), 1 / Double(degree))
            let ordinal = [3: "cube", 4: "fourth", 5: "fifth", 6: "sixth"][degree] ?? "\(degree)th"
            // ≈ where the root is only rounded, 1.25992 for ∛2.
            let exactly = !closedForm(abs(root)).plain.contains(".")
            let relation = exactly ? " = " : " ≈ "
            let shown = even && root != 0 ? row(t("\(n)\(relation)±"), closedForm(abs(root))) : row(t("\(n)\(relation)"), closedForm(root))
            d.steps.append(Step(label: "Taking the \(ordinal) root", math: shown,
                                note: even ? "An even power has two real roots, equal and opposite." : nil))
            d.roots = even && root != 0 ? [-abs(root), abs(root)] : [root]
            d.solutions = d.roots.map { row(t("\(n)\(relation)"), closedForm($0)) }
            return d
        }
        if p.count <= 3 {
            d.steps += decimalSteps(p, n)
        } else if let factored = rationalFactors(p, roots, n) {
            d.steps.append(Step(label: "Factorising", math: row(factored, t(" = 0"))))
        } else {
            d.steps.append(Step(label: "Solving numerically", math: nil,
                                note: "This polynomial of degree \(p.count - 1) is not readily factorised; its real roots are therefore determined numerically."))
        }
        d.roots = roots
        d.solutions = roots.isEmpty ? [t("No real solutions")] : roots.map { solutionLine(n, $0) }
        return d
    }
    if c.last! < 0 { c = c.map { -$0 } }
    // A linear equation whose numbers are short decimals is rearranged as it stands, 4x = 10.2, and
    // not first multiplied up to whole numbers, 20x − 51 = 0.
    let oriented = p.last! < 0 ? p.map { -$0 } : p
    if c.count == 2, oriented.allSatisfy({ abs((Double(decimal($0).replacingOccurrences(of: "−", with: "-")) ?? .nan) - $0) <= 1e-12 * max(1, abs($0)) }), oriented.contains(where: { $0 != $0.rounded() }) {
        let (b, a) = (oriented[0], oriented[1])
        let root = fractionMath(-c[0], c[1])
        let term = a == 1 ? n : "\(decimal(a))\(n)"
        d.steps.append(Step(label: "Rearranging", math: t("\(term) = \(decimal(-b))")))
        if a != 1 { d.steps.append(Step(label: "Dividing by \(decimal(a))", math: row(t("\(n) = "), root))) }
        d.roots = [-b / a]
        d.solutions = [exactLine(n, root, d.roots[0])]
        return d
    }
    let standard = row(polyMath(c.map(Double.init), n), t(" = 0"))
    if standard.plain != header.plain {
        d.steps += original.map { Working.standardForm($0, target: c.map(Double.init)) } ?? [Step(label: "Writing in standard form", math: standard)]
    }

    if c.count == 2 {
        let (b, a) = (c[0], c[1])
        let root = fractionMath(-b, a)
        if a == 1 {
            d.steps.append(Step(label: "Hence", math: row(t("\(n) = "), root)))
        } else {
            d.steps.append(Step(label: "Rearranging", math: t("\(a)\(n) = \(minus(-b))")))
            d.steps.append(Step(label: "Dividing by \(a)", math: row(t("\(n) = "), root)))
        }
        d.roots = [-Double(b) / Double(a)]
        d.solutions = [exactLine(n, root, d.roots[0])]
        return d
    }

    let (cc, b, a) = (c[0], c[1], c[2])
    let disc = b * b - 4 * a * cc
    let (k, m) = disc > 0 ? squareFactor(disc) : (0, disc == 0 ? 1 : 0)   // a double root counts as rational

    if disc >= 0, m == 1 {
        // Rational roots p/q: the polynomial is (q₁x − p₁)(q₂x − p₂).
        let r1 = reduced(-b - k, 2 * a), r2 = reduced(-b + k, 2 * a)
        if cc != 0 {
            let (working, _) = Algebra.acSteps(c, [r1, r2], n)
            d.steps += working.enumerated().map { i, step in
                var step = step
                if i > 0, let math = step.math { step.math = row(math, t(" = 0")) }
                return step
            }
        }
        let factored: Math = disc == 0 ? .power(t(linearFactor(r1, n)), t("2")) : t(linearFactor(r1, n) + linearFactor(r2, n))
        d.steps.append(Step(label: "Factorising", math: row(factored, t(" = 0"))))
        let factors = disc == 0 ? [r1] : [r1, r2]
        d.steps.append(Step(label: "Zero-product property", math: .row(factors.enumerated().flatMap { i, r in
            [t(i == 0 ? "" : " or "), polyMath([-Double(r.0), Double(r.1)], n), t(" = 0")]
        }), note: "A product is zero if and only if at least one factor is zero."))
        func value(_ r: (Int, Int)) -> Double { Double(r.0) / Double(r.1) }
        let values: [(Int, Int)] = disc == 0 ? [r1] : (value(r1) < value(r2) ? [r1, r2] : [r2, r1])
        var answer: [Math] = []
        for (i, v) in values.enumerated() {
            answer += [t((i == 0 ? "" : " or ") + "\(n) = "), fractionMath(v.0, v.1)]
        }
        d.steps.append(Step(label: "Solving each linear factor", math: .row(answer)))
        d.roots = values.map(value)
        d.solutions = zip(values, d.roots).map { exactLine(n, fractionMath($0.0, $0.1), $1) }
        return d
    }

    if b == 0 {
        // ax² + c = 0: x² = −c/a, then a square root.
        d.steps.append(Step(label: "Isolating \(n)²", math: row(squared(n), t(" = "), fractionMath(-cc, a))))
        guard disc > 0 else {
            d.steps.append(Step(label: "Hence", math: row(squared(n), t(" < 0")),
                                note: negativeSquare))
            d.solutions = [t("\(n) = \(complexQuadratic(a, 0, disc).exact)"), t("No real solutions")]
            return d
        }
        let (_, kk, _, den) = radicalForm(a, 0, disc)
        let radical = radicalMath(kk, m)
        let root: Math = den == 1 ? radical : .fraction(radical, t("\(den)"))
        d.steps.append(Step(label: "Taking the square root", math: row(t("\(n) = ±"), root)))
        let v = Double(disc).squareRoot() / Double(2 * a)
        d.roots = [-v, v]
        d.solutions = [row(t("\(n) = −"), root, t(" ≈ \(decimal(-v))")), row(t("\(n) = "), root, t(" ≈ \(decimal(v))"))]
        return d
    }

    d.steps.append(Step(label: "Identifying the quadratic coefficients", math: t("a = \(minus(a)),  b = \(minus(b)),  c = \(minus(cc))")))
    d.steps.append(Step(label: "Evaluating the discriminant",
                        math: row(squared("b"), t(" − 4ac = "), .power(t(paren(b)), t("2")),
                                  t(" − 4·\(paren(a))·\(paren(cc)) = \(minus(disc))"))))
    guard disc > 0 else {
        d.steps.append(Step(label: "Hence", math: row(squared("b"), t(" − 4ac < 0")),
                            note: negativeDiscriminant))
        let complex = complexQuadratic(a, b, disc)
        d.solutions = [t("\(n) = \(complex.exact)" + (complex.exact.contains("√") || complex.exact.contains("/") ? " ≈ \(complex.decimals)" : "")), t("No real solutions")]
        return d
    }
    let (bb, kk, _, den) = radicalForm(a, b, disc)
    let radical = radicalMath(kk, m)
    func over(_ sign: String) -> Math {
        let top = row(t("\(minus(bb)) \(sign) "), radical)
        return den == 1 ? top : .fraction(top, t("\(den)"))
    }
    let formula = Math.fraction(row(t("−b ± "), .root(row(squared("b"), t(" − 4ac")))), t("2a"))
    d.steps.append(Step(label: "Quadratic formula", math: row(t("\(n) = "), formula)))
    let substituted = Math.fraction(row(t("\(minus(-b)) ± "), .root(t(minus(disc)))), t("\(2 * a)"))
    d.steps.append(Step(label: "Substituting the coefficients and discriminant", math: row(t("\(n) = "), substituted)))
    if substituted.plain != over("±").plain {
        d.steps.append(Step(label: "Simplifying the radical and fraction", math: row(t("\(n) = "), over("±"))))
    }
    let s = Double(disc).squareRoot()
    let values = [(-Double(b) - s) / Double(2 * a), (-Double(b) + s) / Double(2 * a)]
    d.roots = values.sorted()
    d.solutions = zip([over("−"), over("+")], values).sorted { $0.1 < $1.1 }
        .map { row(t("\(n) = "), $0.0, t(" ≈ \(decimal($0.1))")) }
    return d
}

// A linear or quadratic equation with decimal coefficients, the leading one positive: worked as
// one with whole numbers is, in decimals throughout.
func decimalSteps(_ p: Poly, _ n: String) -> [Step] {
    // 3×10⁸ is bracketed where it is squared or multiplied, and not run together with a letter.
    func bracketed(_ v: Double) -> String {
        let text = decimal(v)
        return v < 0 || text.contains("×") ? "(\(text))" : text
    }
    func times(_ v: Double) -> String {
        let text = decimal(v)
        return text.contains("×") ? text + "·" : text
    }

    if p.count == 2 {
        let (b, a) = (p[0], p[1])
        let answer = t("\(n) \(approxOrEqual(-b / a))")
        if a == 1 { return [Step(label: "Hence", math: answer)] }
        return [Step(label: "Rearranging", math: t("\(times(a))\(n) = \(decimal(-b))")),
                Step(label: "Dividing by \(decimal(a))", math: answer)]
    }

    let (c, b, a) = (p[0], p[1], p[2])
    if b == 0 {
        let square = -c / a
        let isolated = Step(label: "Isolating \(n)²", math: row(squared(n), t(" = \(decimal(square))")))
        guard square >= 0 else {
            return [isolated, Step(label: "Hence", math: row(squared(n), t(" < 0")), note: negativeSquare)]
        }
        let root = square.squareRoot()
        return [isolated, Step(label: "Taking the square root",
                               math: t("\(n) \(isExact(root) ? "=" : "≈") \(root == 0 ? "" : "±")\(decimal(root))"))]
    }

    let disc = added(b * b, -4 * a * c)
    let discriminant = Step(label: "Evaluating the discriminant",
                            math: row(squared("b"), t(" − 4ac = "), .power(t(bracketed(b)), t("2")),
                                      t(" − 4·\(bracketed(a))·\(bracketed(c)) = \(decimal(disc))")))
    guard disc >= 0 else {
        return [discriminant, Step(label: "Hence", math: row(squared("b"), t(" − 4ac < 0")), note: negativeDiscriminant)]
    }
    let formula = Math.fraction(row(t("−b ± "), .root(row(squared("b"), t(" − 4ac")))), t("2a"))
    let values = Math.fraction(row(t("\(decimal(-b)) ± "), .root(t(decimal(disc)))), t(decimal(2 * a)))
    return [discriminant, Step(label: "Applying the quadratic formula", math: row(t("\(n) = "), formula, t(" = "), values))]
}

// p/q in lowest terms with q > 0.
func reduced(_ p: Int, _ q: Int) -> (Int, Int) {
    let g = max(gcd(p, q), 1)
    return q < 0 ? (-p / g, -q / g) : (p / g, q / g)
}

// The factor that is zero at p/q: qx − p, written (2n + 1), (n − 3) or n.
func linearFactor(_ r: (Int, Int), _ n: String) -> String {
    let (p, q) = r
    if p == 0 { return q == 1 ? n : "\(q)\(n)" }
    return "(\(q == 1 ? "" : "\(q)")\(n) \(p < 0 ? "+" : "−") \(abs(p)))"
}

func radicalMath(_ k: Int, _ m: Int) -> Math { k == 1 ? .root(t("\(m)")) : row(t("\(k)"), .root(t("\(m)"))) }

// For degree three and up: (x − 1)(x − 2)(x − 3) when every root is rational and they account
// for the whole degree.
func rationalFactors(_ p: Poly, _ roots: [Double], _ n: String) -> Math? {
    guard roots.count == p.count - 1 else { return nil }
    var factors: [(Int, Int)] = []
    var product: Poly = [1]
    for r in roots {
        guard let (num, den) = rational(r), den <= 100 else { return nil }
        factors.append((num, den))
        product = mul(product, [-Double(num), Double(den)])
    }
    // What is left over is a constant, the same for every coefficient.
    let scale = p.last! / product.last!
    guard zip(p, product).allSatisfy({ abs($0 - $1 * scale) <= 1e-9 * max(1, abs($0)) }) else { return nil }
    let lead = scale == 1 ? "" : scale == -1 ? "−" : decimal(scale)
    return t(lead + factors.map { linearFactor($0, n) }.joined())
}

func imaginary(_ a: Int, _ disc: Int) -> String {
    let v = Double(-disc).squareRoot() / Double(2 * abs(a))
    return (v == 1 ? "" : decimal(v)) + "i"
}

func paren(_ n: Int) -> String { n < 0 ? "(\(minus(n)))" : "\(n)" }

func exactLine(_ n: String, _ exact: Math, _ value: Double) -> Math {
    exact.hasFraction ? row(t("\(n) = "), exact, t(" ≈ \(decimal(value))")) : row(t("\(n) = "), exact)
}

func solutionLine(_ n: String, _ x: Double) -> Math {
    t(isExact(x) ? "\(n) = \(decimal(x))" : "\(n) ≈ \(decimal(x))")
}

// MARK: - Everything else

func numericDetails(_ eq: Equation, _ n: String, _ header: Math, _ f: @escaping (Double) -> Double) -> Details {
    var d = Details(name: n, equation: header, steps: [], solutions: [], note: nil, f: f, roots: [])
    // The two sides equal at every value tried: so for every value, or every one where it is defined.
    if closedRoot(eq) == nil, let every = identity(eq, n) {
        // Proved step by step where it is an identity in sines and cosines; otherwise, as found by trying values.
        d.steps = TrigProof.prove(eq)?.steps(n) ?? [Step(label: "Numerical check of the two sides", math: nil,
                        note: "The two sides agree at the sampled values where both are defined. This is numerical evidence, not a symbolic proof of an identity.")]
        d.solutions = [t(every.exact)]
        return d
    }
    d.steps += closedForm(eq, n)
    if let trig = trigEquation(eq) { d.steps += trigSteps(trig, n, header) }
    if d.steps.isEmpty {
        let rightIsZero = poly(eq.right).map(trim)?.isEmpty == true
        let difference = typeset(rightIsZero ? eq.left : .op("-", eq.left, eq.right), n)
        d.steps = [Step(label: "Solving numerically", math: row(difference, t(" = 0")),
                        note: "Each root is located by a change of sign and thereafter refined by bisection.")]
    }

    // b^x = c, ln x = c, log x = c and √x = c have the one solution the working has just found.
    if let root = closedRoot(eq) {
        if root.value.isFinite, root.value != 0 || root.power == nil {
            d.roots = [root.value]
            d.solutions = [solutionLine(n, root.value)]
            return d
        }
        if let power = root.power {
            d.solutions = [row(t("\(n) = "), power)]
            d.note = "This is too \(root.value == 0 ? "small" : "large") to be written out as a decimal."
            return d
        }
    }

    let roots = numericRoots(eq) ?? []
    guard !roots.isEmpty else {
        d.solutions = [t("No real solutions in the interval −1000 ≤ \(n) ≤ 1000")]
        return d
    }
    // An angle is given for one turn from zero, in degrees and in radians; the general solution
    // has the rest.
    let unit = angleUnit(eq)
    let turn = unit.map { unit in roots.filter { $0 >= 0 && $0 <= unit.turn * (1 + 1e-12) }.sorted() } ?? []
    if let unit, !turn.isEmpty {
        d.roots = Array(turn.prefix(12))
        d.solutions = d.roots.map { angleLine(n, $0, unit) }
        if turn.count > 12 {
            d.note = "The first twelve of the \(turn.count) solutions for \(unit.range(n)) are shown."
        } else if roots.count > turn.count {
            d.note = "These are the solutions for \(unit.range(n)); further solutions lie outside this interval."
        }
        return d
    }
    // Up to twelve, nearest zero first; the rest are counted.
    let shown = Array(roots.sorted { abs($0) < abs($1) }.prefix(12)).sorted()
    d.roots = shown
    d.solutions = shown.map { x in unit.map { angleLine(n, x, $0) } ?? solutionLine(n, x) }
    if roots.count > shown.count {
        let more = roots.count - shown.count
        d.note = (more == 1 ? "One further solution lies" : "A further \(more) solutions lie") + " in the interval −1000 ≤ \(n) ≤ 1000."
    }
    return d
}

// One side a function of the unknown alone, the other a constant: b^x = c, ln x = c, √x = c;
// swapped when the unknown was typed on the right.
func isolated(_ eq: Equation) -> (Expr, Double, swapped: Bool)? {
    for (side, other, swapped) in [(eq.left, eq.right, false), (eq.right, eq.left, true)] {
        if let c = poly(other).map(trim), c.count <= 1 { return (side, c.first ?? 0, swapped) }
    }
    return nil
}

// The solution of b^x = c, ln x = c, log x = c or √x = c, worked out directly rather than
// searched for. Where it is beyond what a decimal can hold, as 10⁴⁹⁹ is, the power is the answer.
func closedRoot(_ eq: Equation) -> (value: Double, power: Math?)? {
    guard let (side, c, _) = isolated(eq) else { return nil }
    switch side {
    case .op("^", .num(let b), .unknown) where b > 0 && b != 1 && c > 0: return (log(c) / log(b), nil)
    case .call("ln", .unknown): return (exp(c), .power(t("e"), t(decimal(c))))
    case .call("log", .unknown): return (pow(10, c), .power(t("10"), t(decimal(c))))
    case .call("sqrt", .unknown) where c >= 0: return (c * c, nil)
    default: return nil
    }
}

// What the copy button and Return put on the pasteboard: the answer as another program would
// read it, 2.5 for 10/4 and for 4x = 10, each root of an equation with a comma between, the
// digest of a hash. Nothing for a number typed by itself, which has no answer but itself.
extension Solver {
    static func copy(_ typed: String) -> String? {
        guard let answer = answer(typed) else { return nil }
        // As shown, where that is asked for: the card's own line, without the "x = " before a
        // single answer. Money and digests are copied as they are either way.
        if Options.copyAsShown, Currency.conversion(typed) == nil, Hash.parse(typed) == nil {
            let shown = answer.solution.exact
            if let sign = shown.range(of: "= ") ?? shown.range(of: "≈ "), !shown[sign.upperBound...].contains("=") {
                return String(shown[sign.upperBound...]).replacingOccurrences(of: "−", with: "-")
            }
            return shown.replacingOccurrences(of: "−", with: "-")
        }
        return answer.copy
    }
}

// The numbers an answer is, for ans to be next time: what was worked out, or the roots of an
// equation, as many as it has and in the order they are given. None for anything else.
extension Solver {
    static func values(_ typed: String) -> [Double] { answer(typed)?.values ?? [] }
}

// The working for b^x = c, ln x = c, log x = c and √x = c, as it would be written out: the
// unknown brought to the left first, then one move per line.
func closedForm(_ eq: Equation, _ n: String) -> [Step] {
    guard let (side, c, swapped) = isolated(eq) else { return [] }
    let cText = decimal(c)
    var steps: [Step] = []
    if swapped { steps.append(Step(label: "Interchanging the sides", math: row(typeset(side, n), t(" = \(cText)")))) }

    switch side {
    case .op("^", .num(let b), .unknown) where b > 0 && b != 1 && c > 0:
        return steps + exponentialSteps(b, c, n)
    // e⁸⁰⁰ and 10⁴⁹⁹ are left as they are: there is no decimal to go on to.
    case .call("ln", .unknown):
        let value = exp(c), written = value.isFinite && value != 0
        return steps + [Step(label: "Rewriting in exponential form", math: row(t("\(n) = "), .power(t("e"), t(cText))))]
            + (written ? [Step(label: "Hence", math: t("\(n) \(approxOrEqual(value))"))] : [])
    case .call("log", .unknown):
        let value = pow(10, c), written = value.isFinite && value != 0
        return steps + [Step(label: "Rewriting in exponential form", math: row(t("\(n) = "), .power(t("10"), t(cText))))]
            + (written ? [Step(label: "Hence", math: t("\(n) \(approxOrEqual(value))"))] : [])
    case .call("sqrt", .unknown) where c >= 0:
        return steps + [Step(label: "Squaring both sides", math: row(t("\(n) = "), .power(t(cText), t("2")))),
                        Step(label: "Hence", math: t("\(n) \(approxOrEqual(c * c))"))]
    default:
        return []
    }
}

// bˣ = c. When b and c are both whole powers of one base, as 0.1 = 10⁻¹ and 10 = 10¹ are, the
// exponents are compared directly; otherwise logarithms bring the x down.
func exponentialSteps(_ b: Double, _ c: Double, _ n: String) -> [Step] {
    let bText = decimal(b), cText = decimal(c)
    func power(_ base: String, _ exponent: String) -> Math { .power(t(base), t(exponent)) }

    if let (base, p, q) = commonBase(b, c) {
        let B = "\(base)"
        var steps: [Step] = []
        let left = p == 1 ? power(B, n) : .power(row(t("("), power(B, minus(p)), t(")")), t(n))
        steps.append(Step(label: "Expressing both sides as powers of \(B)", math: row(left, t(" = "), power(B, minus(q)))))
        let exponent = p == 1 ? n : p == -1 ? "−\(n)" : "\(minus(p))\(n)"
        if p != 1 {
            steps.append(Step(label: "Multiplying the exponents", math: row(power(B, exponent), t(" = "), power(B, minus(q)))))
        }
        steps.append(Step(label: "Equating the exponents", math: t("\(exponent) = \(minus(q))")))
        if p != 1 { steps.append(Step(label: "Hence", math: row(t("\(n) = "), fractionMath(q, p)))) }
        return steps
    }

    if b == M_E {
        return [Step(label: "Taking the natural logarithm of both sides", math: row(t("ln("), power("e", n), t(") = ln \(cText)"))),
                Step(label: "Simplifying", math: t("\(n) = ln \(cText)")),
                Step(label: "Hence", math: t("\(n) \(approxOrEqual(log(c)))"))]
    }
    return [Step(label: "Taking the logarithm of both sides", math: row(t("ln("), power(bText, n), t(") = ln \(cText)"))),
            Step(label: "Applying the power rule for logarithms", math: t("\(n)·ln \(bText) = ln \(cText)")),
            Step(label: "Dividing by ln \(bText)", math: row(t("\(n) = "), .fraction(t("ln \(cText)"), t("ln \(bText)")))),
            Step(label: "Hence", math: t("\(n) \(approxOrEqual(log(c) / log(b)))"))]
}

// The smallest whole base B, up to 100, with b = Bᵖ and c = Bᵠ for whole p ≠ 0 and q.
func commonBase(_ b: Double, _ c: Double) -> (Int, Int, Int)? {
    for base in 2...100 {
        let p = log(b) / log(Double(base)), q = log(c) / log(Double(base))
        let (pr, qr) = (p.rounded(), q.rounded())
        guard abs(p - pr) < 1e-9, abs(q - qr) < 1e-9, pr != 0, abs(pr) <= 30, abs(qr) <= 30 else { continue }
        return (base, Int(pr), Int(qr))
    }
    return nil
}

func approxOrEqual(_ x: Double) -> String { isExact(x) ? "= \(decimal(x))" : "≈ \(decimal(x))" }

// MARK: - Angles

enum AngleUnit {
    case degrees, radians

    var turn: Double { self == .degrees ? 360 : 2 * .pi }
    func range(_ n: String) -> String { self == .degrees ? "0° ≤ \(n) ≤ 360°" : "0 ≤ \(n) ≤ 2π" }
}

// sin, cos or tan, whether it works in radians or, as sin°, in degrees.
func trigFunction(_ f: String) -> (name: String, unit: AngleUnit)? {
    let name = f.hasSuffix("°") ? String(f.dropLast()) : f
    return Angle.functions.contains(name) ? (name, f.hasSuffix("°") ? .degrees : .radians) : nil
}

// Whether the unknown is an angle, and in what: it appears only inside sin, cos and tan, as x or
// 2x + 1 and not as x², and in the one unit throughout. Such an equation is answered for one
// turn from zero, in degrees and in radians.
func angleUnit(_ eq: Equation) -> AngleUnit? {
    var units: Set<AngleUnit> = []
    func angular(_ e: Expr) -> Bool {
        switch e {
        case .unknown: return false
        case .num, .index, .constant: return true
        case .neg(let a): return angular(a)
        case .op(_, let a, let b): return angular(a) && angular(b)
        case .call(let f, let a):
            if let (_, unit) = trigFunction(f), poly(a).map(trim)?.count == 2 {
                units.insert(unit)
                return true
            }
            return angular(a)
        case .sum(_, let from, let to, let body, _): return angular(from) && angular(to) && angular(body)
        case .apply(_, let args): return args.allSatisfy(angular)
        }
    }
    guard angular(eq.left), angular(eq.right), units.count == 1 else { return nil }
    return units.first
}

// Degrees first, "x = 30° (π/6)" and "x ≈ 14.6867° (0.256 rad)", where the unknown is in them;
// "x = π/6 ≈ 0.524 (30°)" and "x ≈ 0.256332 (14.6867°)" where it is in radians.
func angleLine(_ n: String, _ x: Double, _ unit: AngleUnit) -> Math {
    guard unit == .degrees else {
        let degrees = "(\(decimal(x * 180 / .pi))°)"
        guard Options.exact, let fraction = piFraction(x), fraction.plain != "0" else {
            return t("\(n) \(isExact(x) ? "=" : "≈") \(decimal(x)) \(degrees)")
        }
        return row(t("\(n) = "), fraction, t(" ≈ \(threePlaces(x)) \(degrees)"))
    }
    let radians = x * .pi / 180, start = "\(n) \(wholeDegrees(x) ? "=" : "≈") \(degreesText(x))"
    if x == 0 { return t(start) }
    guard Options.exact, let fraction = piFraction(radians) else { return t("\(start) (\(threePlaces(radians)) rad)") }
    return row(t("\(start) ("), fraction, t(")"))
}

// 180 is found as 179.9999997 where the curve only touches: that is a whole number of degrees.
func wholeDegrees(_ x: Double) -> Bool { abs(x - x.rounded()) < 1e-6 }
func degreesText(_ x: Double) -> String { decimal(wholeDegrees(x) ? x.rounded() : x) + "°" }

// The card for an angle: the unit it was asked in on the first line, the other underneath.
func angleCard(_ name: String, _ shown: [Double], more: Bool, _ unit: AngleUnit, range: String? = nil) -> Solution {
    let rest = more ? ", …" : ""
    let radians = unit == .degrees ? shown.map { $0 * .pi / 180 } : shown
    let degrees = unit == .degrees ? shown : shown.map { $0 * 180 / .pi }
    // π/6 where every one of them is such a part of π: a list half in π and half in decimals reads badly.
    let fractions = radians.compactMap(piFraction).map(\.plain)
    let inPi = Options.exact && fractions.count == shown.count && fractions.contains { $0 != "0" }
    let whole = degrees.allSatisfy(wholeDegrees)
    let degreeList = "\(whole ? "=" : "≈") \(degrees.map(degreesText).joined(separator: ", "))\(rest)"
    if unit == .degrees {
        let radianList = inPi ? "= \(fractions.joined(separator: ", "))" : "≈ \(radians.map(threePlaces).joined(separator: ", "))"
        return Solution(exact: "\(name) \(degreeList)", approx: "\(radianList)\(rest) rad, for \(range ?? unit.range(name))")
    }
    let values = (inPi ? fractions : shown.map(decimal)).joined(separator: ", ")
    let decimals = inPi ? "≈ \(shown.map(threePlaces).joined(separator: ", "))\(rest) " : ""
    return Solution(exact: "\(name) \(inPi || shown.allSatisfy(isExact) ? "=" : "≈") \(values)\(rest)",
                    approx: "\(decimals)\(degreeList), for \(range ?? unit.range(name))")
}

// An angle found numerically that is π/6, 5π/4 or the like, to as many figures as it was found.
// A whole number of degrees is so many 180ths of π, so 39° is 13π/60.
func piFraction(_ x: Double) -> Math? {
    let fraction = piMath(x, within: 1e-7)
    if fraction.plain.contains("π") || fraction.plain == "0" { return fraction }
    let degrees = x * 180 / .pi
    guard abs(degrees - degrees.rounded()) < 1e-6, abs(degrees) < 1e6 else { return nil }
    return piMultiple(Int(degrees.rounded()), 180)
}

func threePlaces(_ x: Double) -> String { x == 0 ? "0" : String(format: "%.3f", x).replacingOccurrences(of: "-", with: "−") }

// An equation that comes down to sin(ax + b) = c, or the same of cos or tan: there is one such
// function of the unknown in it, and nothing is done to that but multiplying and adding, as in
// 20²·sin(2x)/9.81 = 20.
struct TrigEquation {
    var fn: String       // sin
    var unit: AngleUnit  // what its angle is in
    var call: Expr       // sin(2x)
    var argument: Expr   // 2x
    var a: Double, b: Double, c: Double
}

func trigEquation(_ eq: Equation) -> TrigEquation? {
    // The equation with sin(2x) taken as the unknown, to be solved for it as a linear equation.
    var calls: [(String, Expr)] = []
    var stray = false
    func lifted(_ e: Expr) -> Expr {
        switch e {
        case .unknown:
            stray = true
            return e
        case .num, .index, .constant, .sum: return e
        case .neg(let a): return .neg(lifted(a))
        case .op(let o, let a, let b): return .op(o, lifted(a), lifted(b))
        case .apply(let f, let args): return .apply(f, args.map(lifted))
        case .call(let f, let a):
            guard trigFunction(f) != nil, a.hasUnknown else { return .call(f, lifted(a)) }
            calls.append((f, a))
            return .unknown
        }
    }
    guard !eq.left.hasSum, !eq.right.hasSum else { return nil }
    let (left, right) = (lifted(eq.left), lifted(eq.right))
    guard !stray, calls.count == 1, let (f, argument) = calls.first, let (fn, unit) = trigFunction(f),
          let inner = poly(argument).map(trim), inner.count == 2,
          let l = poly(left), let r = poly(right) else { return nil }
    let line = trim(sub(l, r))
    guard line.count == 2 else { return nil }
    return TrigEquation(fn: fn, unit: unit, call: .call(f, argument), argument: argument, a: inner[1], b: inner[0], c: -line[0] / line[1])
}

// The angles within one period at which the function is c, and the period; none when c is out
// of its range.
func trigAngles(_ fn: String, _ c: Double) -> (angles: [Double], period: Double)? {
    switch fn {
    case "tan":
        return ([atan(c)], .pi)
    case "sin":
        guard abs(c) <= 1 else { return nil }
        if c == 0 { return ([0], .pi) }
        return (abs(c) == 1 ? [asin(c)] : [asin(c), .pi - asin(c)], 2 * .pi)
    default:
        guard abs(c) <= 1 else { return nil }
        if c == 0 { return ([.pi / 2], .pi) }
        return (abs(c) == 1 ? [acos(c)] : [acos(c), -acos(c)], 2 * .pi)
    }
}

// The working: the function isolated, every angle it allows, and, where the angle is 2x rather
// than x, every x that gives.
func trigSteps(_ trig: TrigEquation, _ n: String, _ header: Math) -> [Step] {
    let call = typeset(trig.call, n)
    let isolated = row(call, t(" = \(decimal(trig.c))"))
    var steps: [Step] = []
    if isolated.plain != header.plain { steps.append(Step(label: "Isolating \(call.plain)", math: isolated)) }
    var direct = false
    if case .unknown = trig.argument { direct = true }
    if trig.unit == .degrees {
        // In degrees: x = 30° + 360°k, and for 2x the same halved.
        guard let (angles, period) = trigAngles(trig.fn, trig.c) else {
            return steps + [Step(label: "Stating the general solution", math: t("No solution, since −1 ≤ \(direct ? "\(trig.fn) \(n)" : call.plain) ≤ 1"))]
        }
        let (inDegrees, turn) = (angles.map { $0 * 180 / .pi }, period * 180 / .pi)
        steps.append(Step(label: "Stating the general solution", math: degreeSolution(inDegrees, turn, of: typeset(trig.argument, n))))
        if !direct {
            steps.append(Step(label: "Hence", math: degreeSolution(inDegrees.map { ($0 - trig.b) / trig.a }, turn / abs(trig.a), of: t(n))))
        }
        return steps
    }
    let general = generalSolution(trig.fn, trig.c, of: typeset(trig.argument, n), named: direct ? "\(trig.fn) \(n)" : call.plain)
    steps.append(Step(label: "Stating the general solution", math: general))
    guard !direct, let (angles, period) = trigAngles(trig.fn, trig.c) else { return steps }

    // ax + b = θ + kP gives x = (θ − b)/a + kP/a, for each θ.
    var parts: [Math] = []
    for (i, angle) in angles.enumerated() {
        let start = piMath((angle - trig.b) / trig.a)
        parts.append(t(i == 0 ? "\(n) = " : " or \(n) = "))
        if start.plain != "0" { parts += [start, t(" + ")] }
        parts.append(periodMath(period / abs(trig.a)))
    }
    return steps + [Step(label: "Hence", math: .row(parts + [t(", k ∈ ℤ")]))]
}

// "x = 30° + 360°k or x = 150° + 360°k, k ∈ ℤ": each angle and every turn on from it. A pair
// either side of zero, as a cosine gives, is written ±60°.
func degreeSolution(_ angles: [Double], _ period: Double, of subject: Math) -> Math {
    func degrees(_ x: Double) -> String { degreesText(abs(x - x.rounded()) < 1e-9 ? x.rounded() : x) }
    let turns = "\(degrees(period))k"
    var parts: [Math] = []
    if angles.count == 2, added(angles[0], angles[1]) == 0 {
        parts = [subject, t(" = ±\(degrees(abs(angles[0]))) + \(turns)")]
    } else {
        for (i, angle) in angles.enumerated() {
            if i > 0 { parts.append(t(" or ")) }
            parts += [subject, t(" = " + (abs(angle) < 1e-9 ? turns : "\(degrees(angle)) + \(turns)"))]
        }
    }
    return .row(parts + [t(", k ∈ ℤ")])
}

// sin θ = c, cos θ = c and tan θ = c have every solution in one line.
func generalSolution(_ fn: String, _ c: Double, of angle: Math, named name: String) -> Math {
    let k = t(", k ∈ ℤ")
    let equals = row(angle, t(" = "))
    func plus(_ angle: Double, _ period: String) -> Math {
        let a = piMath(angle)
        return a.plain == "0" ? t(period) : row(a, t(" + \(period)"))
    }
    switch fn {
    case "tan":
        return row(equals, plus(atan(c), "kπ"), k)
    case "sin":
        guard abs(c) <= 1 else { return t("No solution, since −1 ≤ \(name) ≤ 1") }
        if c == 0 { return row(equals, t("kπ"), k) }
        if abs(c) == 1 { return row(equals, plus(asin(c), "2kπ"), k) }
        return row(equals, plus(asin(c), "2kπ"), t(" or "), equals, plus(.pi - asin(c), "2kπ"), k)
    default:
        guard abs(c) <= 1 else { return t("No solution, since −1 ≤ \(name) ≤ 1") }
        if c == 0 { return row(equals, Math.fraction(t("π"), t("2")), t(" + kπ"), k) }
        if abs(c) == 1 { return row(equals, plus(acos(c), "2kπ"), k) }
        return row(equals, t("±"), piMath(acos(c)), t(" + 2kπ"), k)
    }
}

// kπ, 2kπ, kπ/2: a period as so many of k.
func periodMath(_ period: Double) -> Math {
    for q in 1...12 {
        let p = (period / .pi * Double(q)).rounded()
        guard p > 0, let whole = Int(fitting: p), abs(p / Double(q) * .pi - period) < 1e-12 else { continue }
        let (num, den) = reduced(whole, q)
        let top = t(num == 1 ? "kπ" : "\(num)kπ")
        return den == 1 ? top : .fraction(top, t("\(den)"))
    }
    return t(period == 1 ? "k" : "\(decimal(period))k")
}

// π/6, 2π/3, −π/2 when x is a simple multiple of π, its decimal otherwise.
func piMath(_ x: Double, within tolerance: Double = 1e-12) -> Math {
    for q in 1...12 {
        let p = (x / .pi * Double(q)).rounded()
        guard let whole = Int(fitting: p), abs(p / Double(q) * .pi - x) < tolerance else { continue }
        return piMultiple(whole, q)
    }
    return t(decimal(x))
}

// p/q of π in lowest terms: π/6, 2π, −5π/4, and 0.
func piMultiple(_ p: Int, _ q: Int) -> Math {
    let (num, den) = reduced(p, q)
    if num == 0 { return t("0") }
    let top = t(abs(num) == 1 ? "π" : "\(abs(num))π")
    let value: Math = den == 1 ? top : .fraction(top, t("\(den)"))
    return num < 0 ? row(t("−"), value) : value
}

// MARK: - Typesetting expressions

// "2n² + 3n + 1": highest power first, with real minus signs.
func polyMath(_ p: Poly, _ n: String) -> Math {
    var parts: [Math] = []
    for k in stride(from: p.count - 1, through: 0, by: -1) where p[k] != 0 {
        let magnitude = abs(p[k])
        var coefficient = magnitude == 1 && k > 0 ? "" : decimal(magnitude)
        if k > 0, coefficient.contains("×") { coefficient += "·" }   // 6.67×10⁻¹¹·x, not run together
        let sign = p[k] < 0 ? (parts.isEmpty ? "−" : " − ") : (parts.isEmpty ? "" : " + ")
        // (v cos(θ))², taken as one unknown, is bracketed.
        let power: Math = k == 0 ? t("") : k == 1 ? t(n) : .power(Grouped.isGroup(n) ? .group(t(n)) : t(n), t("\(k)"))
        parts += [t(sign + coefficient), power]
    }
    return parts.isEmpty ? t("0") : .row(parts)
}

// An expression as it would be written by hand: 2n², 3sin(x), (x + 1)(x − 1), x over 3, √x.
func typeset(_ e: Expr, _ n: String) -> Math { render(e, n).math }

// One term of a sum written out: bracketed when it is itself a sum, so 1 + (0 + 1) stays clear.
// The same in the unknown n: a sum bracketed, as an integrand is before its dx, ∫ (x² + 1) dx.
func termMath(_ e: Expr, _ n: String) -> Math {
    let r = render(e, n)
    return r.level < 2 ? .group(r.math) : r.math
}

func termMath(_ e: Expr) -> Math {
    let r = render(e, "")
    return r.level < 2 ? .group(r.math) : r.math
}

// level: 1 a sum, 2 a product, 3 a power, 4 an atom; a child below what its place needs is
// bracketed. Fractions need no brackets: the bar does their grouping.
private func render(_ e: Expr, _ n: String) -> (math: Math, level: Int) {
    func wrap(_ r: (math: Math, level: Int), _ needed: Int) -> Math { r.level < needed ? .group(r.math) : r.math }
    switch e {
    case .num(let v):
        if v == .pi { return (t("π"), 4) }
        if v == M_E { return (t("e"), 4) }
        // 3×10⁸ is a product: bracketed under a power, and not run together with a letter.
        let text = decimal(v)
        return (t(text), v < 0 ? 1 : text.contains("×") ? 2 : 4)
    case .unknown:
        // v cos(θ), taken as one unknown, is bracketed under a power as a product would be.
        return (t(n), Grouped.isGroup(n) ? 2 : 4)
    case .constant(let name, _):
        return (t(name), 4)
    case .index(let k):
        return (t(k), 4)
    case .sum(let k, let from, let to, let body, let product):
        let sign = Math.bigOperator(product ? "∏" : "∑", lower: row(t("\(k) = "), render(from, n).math), upper: render(to, n).math)
        return (row(sign, wrap(render(body, n), 2)), 2)
    // root(−8, 3) written as it is printed, ∛−8, the bar over it grouping it as brackets would.
    case .apply("root", let args) where args.count == 2:
        return (.radical(render(args[0], n).math, index: render(args[1], n).math), 4)
    case .apply(let f, let args):
        var parts: [Math] = [t(f + "(")]
        for (i, a) in args.enumerated() { parts += (i > 0 ? [t(", ")] : []) + [render(a, n).math] }
        return (.row(parts + [t(")")]), 4)
    case .neg(.num(0)):
        return (t("0"), 4)
    case .neg(let a):
        return (row(t("−"), wrap(render(a, n), 2)), 1)
    case .op("+", let a, let b):
        if case .neg(let inner) = b { return (row(render(a, n).math, t(" − "), wrap(render(inner, n), 2)), 1) }
        if case .num(let v) = b, v < 0 { return (row(render(a, n).math, t(" − \(decimal(-v))")), 1) }
        return (row(render(a, n).math, t(" + "), render(b, n).math), 1)
    case .op("-", let a, let b):
        return (row(render(a, n).math, t(" − "), wrap(render(b, n), 2)), 1)
    case .op("*", let a, let b):
        // −2x is minus 2x, not (−2)·x.
        if case .neg(let inner) = a, case .num = inner { return (row(t("−"), render(.op("*", inner, b), n).math), 1) }
        let l = wrap(render(a, n), 2), r = wrap(render(b, n), 2)
        // √3 i, the i clear of the bar; 2π√3.
        if case .index("i") = b, let last = Math.lastPart(l), case .root = last { return (row(l, t(" i")), 2) }
        if case .call("sqrt", _) = b, l.plain.hasSuffix("π") { return (row(l, r), 2) }
        // Juxtaposed as on paper, 2n and (x + 1)(x − 1); a dot where that would misread, 2·3 and x·x.
        let first = r.plain.first
        if first == "(" { return (row(l, r), 2) }
        // A letter is written straight after what comes before it, 3ab and 6x²y, unless that is
        // the same letter or a number: x·x and x·3 keep their dots.
        var letter: String?
        if case .index(let y) = b { letter = y }
        if case .op("^", .index(let y), _) = b { letter = y }
        if let letter, let last = l.plain.last, (last.isLetter && !letter.hasPrefix(String(last))) || "²³⁴⁵⁶⁷⁸⁹)".contains(last) {
            return (row(l, r), 2)
        }
        if case .num = a, !l.plain.contains("×"), let first, first.isLetter || "√|π".contains(first) { return (row(l, r), 2) }
        return (row(l, t("·"), r), 2)
    case .op("/", let a, let b):
        return (.fraction(render(a, n).math, render(b, n).math), 2)
    case .op("%", let a, let b):
        return (row(wrap(render(a, n), 2), t(" mod "), wrap(render(b, n), 2)), 1)
    case .op(let o, let a, let b) where Binary.table[o] != nil:
        return (row(t("\(Binary.table[o]!.name)("), render(a, n).math, t(", "), render(b, n).math, t(")")), 4)
    // x^(1/3) written as the root it is, ∛x, however it came: root(x, 3), \sqrt[3]{x} or x^(1/3).
    case .op("^", let a, .op("/", .num(1), .num(let k))) where k == k.rounded() && k >= 2 && k <= 99:
        let radicand = render(a, n).math
        return (k == 2 ? .root(radicand) : .radical(radicand, index: t(decimal(k))), 4)
    case .op("^", let a, .num(let k)) where a.hasUnknown && k != k.rounded() && (2 * k) == (2 * k).rounded() && abs(k) < 100:
        return (.power(wrap(render(a, n), 4), t("\(minus(Int(2 * k)))/2")), 3)
    case .op(_, let a, let b):
        return (.power(wrap(render(a, n), 4), render(b, n).math), 3)
    case .call(let f, let a):
        // 5! and (n − 1)!; under a power it is bracketed, (n!)².
        if f == "fact" { return (row(wrap(render(a, n), 4), t("!")), 3) }
        if f == "abs" { return (row(t("|"), render(a, n).math, t("|")), 4) }
        if f == "ln", case .call("abs", let inner) = a { return (row(t("ln|"), render(inner, n).math, t("|")), 3) }
        if f == "deg" { return (row(wrap(render(a, n), 4), t("°")), 3) }
        if f == "rad" { return (row(wrap(render(a, n), 4), t(" rad")), 3) }
        // In degrees: sin(2x°), and asin as it is, its answer being the angle.
        if f.hasSuffix("°") {
            let name = String(f.dropLast())
            if Angle.functions.contains(name) { return (row(t("\(name)("), wrap(render(a, n), 2), t("°)")), 4) }
            return (row(t("\(name)("), render(a, n).math, t(")")), 4)
        }
        let inner = render(a, n).math
        if f == "sqrt" { return (.root(inner), 4) }
        if f == "abs" { return (row(t("|"), inner, t("|")), 4) }
        return (row(t("\(f)("), inner, t(")")), 4)
    }
}
