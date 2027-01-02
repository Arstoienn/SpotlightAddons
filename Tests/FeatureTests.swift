import Foundation

// Uncertainties, dates and times, and lines of best fit.
func featureTests() {
    func card(_ typed: String, _ exact: String, _ approx: String? = nil) {
        let s = Solver.solve(typed)
        workingCheck(s?.exact == exact && (approx == nil || s?.approx == approx), "\(typed) gave \(s?.exact ?? "nil") ⁄ \(s?.approx ?? "nil"), not \(exact) ⁄ \(approx ?? "any")")
        if s != nil { workingCheck(Solver.details(typed).map { !$0.steps.isEmpty || !$0.sheets.isEmpty } ?? false, "\(typed) has no working") }
    }
    func none(_ typed: String, _ kind: String) {
        let name = Analyzer.read(typed)?.intent.name
        workingCheck(name != kind, "\(typed) was taken as: \(kind)")
    }

    // Numbers in binary with four figures each are six characters of hexadecimal, and no colours.
    card("0b1010 + 0b0110", "= 16")
    card("0b101010 - 0b0011", "= 39")
    card("FF0000 + 0000FF", "#FF00FF")
    none("0b1010", "Working with a colour")

    // A function by its name is no product of f and x.
    card("f(x)=2x+1, x=3", "f(3) = 7")
    card("f(x)=2x+1, f(3)", "f(3) = 7")
    card("f(3)=?, f(x)=x^2", "f(3) = 9")
    card("f(x)=x^2, x=-3", "f(−3) = 9")
    card("f(x)=ax+b, a=2, b=1, x=3", "f(3) = 7")
    card("f(x)=1/x, f(0)", "f(0) is undefined")
    workingCheck(Solver.values("f(x)=sin(x), f(30°)").first.map { abs($0 - 0.5) < 1e-12 } == true, "f(30°) is not a half")
    card("f(x)=2x+1, g(x)=x^2, f(g(2))", "f(g(2)) = 9")
    card("f(x)=x-9, f(2)*f(3)", "f(2)·f(3) = 42")
    card("f(x)=2x+1, g(x)=x^2, f(3)-g(2)", "f(3) − g(2) = 3")
    card("f(x)=x^2, f(1), f(2)", "f(1) = 1, f(2) = 4")
    card("f(x)=5, f(2)", "f(2) = 5")
    card("f(x)=2x+1, f(x)=7", "x = 3")
    card("f(x)=x^2, g(x)=2x+3, f(x)=g(x)", "x = −1, 3")
    workingCheck(Solver.copy("f(x)=2x+1, f(3)") == "7" && Solver.values("f(x)=2x+1, x=3") == [7], "f(3) was not copied as 7")
    for typed in ["F=ma, m=2, a=3", "y=mx+c, m=2, c=1", "f(x)=x^2, -1<x<2", "f(x)=x^2"] { none(typed, "Evaluating a function") }

    // Quantities multiplied and divided.
    card("10 m / 2 s", "= 5 m/s")
    card("5 J / 2 s", "= 2.5 W", "= 2.5 J/s")
    card("5 kg * 9.8 m/s^2", "= 49 N", "= 49 kg m/s²")
    card("5 N * 3 m", "= 15 N m", "= 15 J where it is work done")
    card("6 V / 2 A", "= 3 Ω")
    card("60 km/h * 30 min", "= 30 km")
    card("100km / 2h", "= 50 km/h", "≈ 13.8889 m/s")
    card("100 km / 2 h to m/s", "≈ 13.8889 m/s", "= 50 km/h")
    card("50 g / 20 cm3", "= 2.5 g/cm³", "= 2500 kg/m³")
    card("2 kW * 3 h", "= 6 kW h", "≈ 2.16×10⁷ J")
    card("10 m / 2 m", "= 5")
    card("5 m x 3 m", "= 15 m²")
    workingCheck(Solver.copy("10 m / 2 s") == "5", "10 m / 2 s copied \(Solver.copy("10 m / 2 s") ?? "nothing")")
    for typed in ["3mg*2", "10m/2s", "3 x / 2 y", "2a*3b", "6 x * 2", "5 m / 0 s"] { none(typed, "Converting units") }

    // Times as they are said.
    card("1h 20m + 45m", "= 2 h 5 min", "= 125 min")
    card("2h30m + 1h45m", "= 4 h 15 min", "= 255 min")
    card("2m 30s + 45s", "= 3 min 15 s", "= 195 s")
    card("2h 30m", "= 150 min")
    card("1h20m to s", "= 4800 s")
    workingCheck(Solver.copy("1h 20m + 45m") == "2 h 5 min", "1h 20m + 45m copied something else")
    none("2h + 3m", "Converting units"); none("5m + 3s", "Converting units")

    // A term or a sum by itself asks for it.
    card("u_1=3, d=4, u_10", "u_10 = 39")
    card("u_1=3, d=4, S_10", "S_10 = 210")
    card("u_1=3, r=0.5, S_inf", "S_∞ = 6")
    card("u_1=3, r=2, S_5", "S_5 = 93")

    // The roots of a polynomial that are not real, beside those that are.
    card("z^3=8", "z = 2", "Complex roots: −1 ± √3 i")
    card("x^3=1", "x = 1", "Complex roots: (−1 ± √3 i)/2")
    card("z^3=-27", "z = −3", "Complex roots: (3 ± 3√3 i)/2")
    card("z^4=-4", "z = 1 ± i, −1 ± i", "No real solutions; the roots are complex")
    card("x^3-3x^2+4x-2=0", "x = 1", "Complex roots: 1 ± i")
    card("x^3-6x^2+11x-6=0", "x = 1, 2, 3")
    card("(x-1)^2(x^2+1)=0", "x = 1", "Complex roots: ±i")
    card("√3 i", "= √3 i")   // as the app writes it: the space ends the root
    card("1+√3 i", "= 1 + √3 i")
    card("√16 x, x=2", "= 8")
    for (typed, value) in [("√2/2", 0.5.squareRoot()), ("√16/4", 1), ("√9*4", 12), ("√3/2+1/2", 3.0.squareRoot() / 2 + 0.5), ("2√2/4", 0.5.squareRoot()), ("√(8/2)", 2), ("√x/2, x=16", 2), ("√4x, x=4", 4), ("√2.25·2", 3)] {
        workingCheck(Solver.values(typed).first.map { abs($0 - value) < 1e-9 } == true, "\(typed) is \(Solver.values(typed)), not \(value)")
    }
    // A function without brackets, and a value for what is in it: sin 2x at 3 is sin 6, and not 3 sin 2.
    let third = Double.pi / 3
    for (typed, value) in [("sin 2x, x=3", sin(6.0)), ("cos 2x, x=30°", 0.5), ("ln 2x, x=3", log(6.0)), ("sqrt 4x, x=4", 4), ("√4x^2, x=3", 6), ("sin x^2, x=3", sin(9.0)), ("sin^2 x, x=3", pow(sin(3.0), 2)),
                           ("2sin x cos x, x=1", sin(2.0)), ("sin 2x + 1, x=3", sin(6.0) + 1), ("sin x/2, x=3", sin(3.0) / 2), ("sin 2ab, a=1, b=2", sin(4.0)), ("sin(2x), x=3", sin(6.0)), ("3sin -2x, x=3", -3 * sin(6.0)),
                           ("F=mgcos(theta), m=2, theta=60°", 9.8), ("cos 2θ, θ=π/3", cos(2 * third)), ("sin 2x cos 3x, x=1", sin(2.0) * cos(3.0)), ("e^2x, x=1", exp(2.0)), ("sin v_0t, v_0=2, t=3", sin(6.0))] {
        let got = Solver.values(typed).first
        workingCheck(got.map { abs($0 - value) < 1e-9 } == true, "\(typed) is \(got.map { "\($0)" } ?? "nothing"), not \(value)")
    }
    card("f(x)=sin 2x, f(3)", "f(3) ≈ −0.279415")
    workingCheck(Solver.values("z^3=8") == [2] && Solver.copy("z^3=8") == "2", "a complex root was copied, or became ans")
    // Of a length, a coordinate or a range they are no answers.
    for typed in ["V=s^3, V=8", "y=x^3-8", "x^3=8, x>0"] {
        let said = [Solver.solve(typed)?.exact, Solver.solve(typed)?.approx].compactMap { $0 } + (Solver.details(typed)?.steps ?? []).map { $0.label + ($0.math?.plain ?? "") }
        workingCheck(!said.contains { $0.contains(" i") && $0.contains("±") || $0.contains("omplex") || $0.contains("Moivre") }, "\(typed) was given complex roots")
    }
    // Every one of them put back: zⁿ = k for each power and number, by the roots' own size and angle.
    for n in 3...8 { for k in [1, 2, 8, 16, 27, -1, -4, -8] {
        guard let d = Solver.details("z^\(n)=\(k)") else { workingCheck(false, "z^\(n)=\(k) has no answer"); continue }
        let pairs = d.solutions.map(\.plain).filter { $0.contains("±") }
        workingCheck(d.roots.count + 2 * pairs.count == n, "z^\(n)=\(k) has \(d.roots.count) real roots and \(pairs.count) pairs")
        for p in pairs { for s in ["+", "-"] {
            let one = p.drop { $0 != "=" && $0 != "≈" }.dropFirst().trimmingCharacters(in: .whitespaces)
            let typed = (one.hasPrefix("±") ? "0" + one : one).replacingOccurrences(of: "±", with: s).replacingOccurrences(of: "−", with: "-")
            guard let z = ComplexValue.parse(typed)?.value else { workingCheck(false, "\(typed), a root of z^\(n)=\(k), cannot be read"); continue }
            let back = (0..<n).reduce(Complex(1)) { a, _ in a * z }
            workingCheck((back - Complex(Double(k))).modulus < 1e-4 * Double(abs(k)), "\(typed) is no root of z^\(n)=\(k)")
        } }
    } }

    // An expression with nothing asked of it is read back, with what is wanted.
    card("2x", "2 · x", "A value is required for x.")
    card("2x+3", "2 · x + 3", "A value is required for x.")
    card("2(x+1)", "2 · (x + 1)")
    card("-3x", "−3 · x")
    card("x+3", "Insufficient information", "A value is required for x.")
    card("2xy", "2 · x · y", "Values are required for x and y.")
    card("3a+b", "3 · a + b", "Values are required for a and b.")
    card("2n", "2 · n")
    card("2x, x=3", "= 6")
    workingCheck(Solver.details("2x")?.graph?.curves.count == 1 && Solver.details("2xy")?.graph == nil, "2x was not drawn, or 2xy was")
    workingCheck(Solver.details("2x")?.steps.contains { $0.math?.plain.hasSuffix("x = 10 gives 20") == true } == true, "2x was not tried at 10")
    workingCheck(Solver.copy("2x") == "2x" && Solver.values("2x").isEmpty, "2x was copied as something else, or became ans")
    workingCheck(Solver.copy("x+y, x=2") == "y + 2", "x+y, x=2 copied \(Solver.copy("x+y, x=2") ?? "nothing")")
    for typed in ["x", "xy", "x+y", "a+b", "5g", "4k", "3d", "7z", "2a", "f/2", "f/1.8", "b-52", "f-16", "a+1", "mp3", "x1", "802.11n", "tan + 1", "20*clip",
                  "m*c^2", "iphone 16", "1080p", "2x+", "9to5", "r2d2", "c++", "24/7", "3m", "5kg", "16gb", "h264", "N m² C⁻²", "win 11", "3x3", "2x4"] { none(typed, "Reading an expression") }

    // Uncertainties, by the rules of the IB booklet.
    card("(5.0±0.1)*(2.0±0.05)", "= 10.0 ± 0.5", "Percentage uncertainty 4.5%")
    card("5.0±0.1 * 2.0±0.05", "= 10.0 ± 0.5")
    card("(5.0+/-0.1)/(2.0+/-0.05)", "= 2.5 ± 0.1")
    card("(5.0±0.1)+(2.0±0.05)", "= 7.0 ± 0.2")
    card("(5.0±0.1)-(2.0±0.05)", "= 3.0 ± 0.2")
    card("2(5.0±0.1)", "= 10.0 ± 0.2")
    card("(3.0±0.1)^2", "= 9.0 ± 0.6")
    card("sqrt(16±0.8)", "= 4.0 ± 0.1", "Percentage uncertainty 2.5%")
    card("50±2%", "= 50 ± 1", "Percentage uncertainty 2%")
    card("1234±56", "= 1230 ± 60")
    card("(6.67e-11±0.02e-11)*2", "= (1.334 ± 0.004)×10⁻¹⁰")
    card("sin(30±1°)", "= 0.50 ± 0.02")
    card(#"(5.0\pm 0.1)\times(2.0\pm 0.05)"#, "= 10.0 ± 0.5")
    card("(1.0±0.096)*1", "= 1.0 ± 0.1")
    workingCheck(Solver.copy("(5.0±0.1)*(2.0±0.05)") == "10.0 ± 0.5", "the uncertainty was not copied")
    workingCheck(Solver.details("(5.0±0.1)*(2.0±0.05)")?.note?.contains("10.0 ± 0.3") == true, "quadrature was not given")
    for typed in ["5+-3", "x=3±2", "5±", "±5", "(5±1)/0", "2^(3±1)"] { none(typed, "Combining uncertainties") }

    // Dates, from Tuesday 29 December 2026, 20:00 in Taipei.
    let (clock, zone) = (Moment.now, Moment.zone)
    defer { Moment.now = clock; Moment.zone = zone }
    Moment.now = { Date(timeIntervalSince1970: 1798545600) }
    Moment.zone = { TimeZone(identifier: "Asia/Taipei")! }
    card("days until 2027-05-01", "123 days", "4 months, 2 days")
    card("how many days until 1 May?", "123 days")
    card("days until christmas", "361 days")
    card("days since 2026-12-01", "28 days", "4 weeks")
    card("weeks until 1 May 2027", "17 weeks, 4 days", "123 days")
    card("days between 2024-02-01 and 2024-03-01", "29 days")
    card("2027-05-01 - 2026-12-29", "123 days")
    card("how long until 2030-12-29", "1461 days", "4 years")
    card("today + 90 days", "Monday 29 March 2027", "90 days from today")
    card("2027-01-31 + 1 month", "Sunday 28 February 2027")
    card("3 weeks after 1 March 2027", "Monday 22 March 2027")
    card("90 days from now", "Monday 29 March 2027")
    card("2 weeks ago", "Tuesday 15 December 2026", "14 days ago")
    card("what day is 2027-05-01", "Saturday")
    card("day of July 4, 1776", "Thursday")
    workingCheck(Solver.copy("today + 90 days") == "2027-03-29" && Solver.copy("days until 2027-05-01") == "123", "dates were not copied as they are used")

    card("3pm London in Taipei", "23:00 in Taipei", "Tuesday 29 December · 8 hours ahead of London")
    card("9:30am new york to london", "14:30 in London")
    card("20:00 taipei in los angeles", "04:00 in Los Angeles")
    card("3pm london in taipei on 2027-07-01", "22:00 in Taipei")
    card("noon delhi in utc", "06:30 in UTC")
    card("3pm in Tokyo", "14:00 here")
    card("time in london", "12:00 in London", "Tuesday 29 December · 8 hours behind here")
    card("9pm new york in 台北", "10:00 in Taipei")
    for typed in ["2026-10-06", "2027-02-30 + 1 day", "today", "3pm", "london", "3 in to cm", "90 days to weeks", "5 days to hours", "march 3", "time", "day",
                  "3pm london", "25:00 london in taipei", "13pm london in taipei"] where typed != "3pm london" { none(typed, "Working with dates and times") }
    workingCheck(Solver.solve("5 days to hours") != nil, "days no longer convert to hours")

    // Lines of best fit.
    card("fit (1,2), (2,4), (3,6)", "y = 2x", "R² = 1 · 3 points")
    card("(1,3) (2,5) (3,7)", "y = 2x + 1")
    card("fit [1,2,3,4],[2.1,3.9,6.2,7.8]", "y = 1.94x + 0.15", "R² = 0.9957 · exact fit: cubic")
    card("fit 1 2.1 2 3.9 3 6.2 4 7.8", "y = 1.94x + 0.15")
    card("line of best fit: (0,1),(1,-1)", "y = −2x + 1")
    card("fit (1,2),(1,3)", "Undefined")
    let fit = Solver.details("fit (1,2.1),(2,3.9),(3,6.2),(4,7.8)")
    workingCheck(fit?.graph?.points.count == 4 && fit?.graph?.curves.count == 2, "the points, the line and the exact curve were not drawn")
    workingCheck(fit?.solutions.map(\.plain).contains("Gradient: 1.94 ± 0.09") == true, "the gradient's uncertainty: \(fit?.solutions.map(\.plain) ?? [])")
    workingCheck(Solver.solve("linreg([1,2,3],[3,5,7])")?.exact == "y = 2x + 1" && Solver.details("linreg([1,2,3],[3,5,7])")?.graph != nil, "linreg changed, or is not drawn")
    // Tables, as Spotlight runs their lines together.
    for table in ["x\ty 1\t3 2\t5 3\t6 4\t9 5\t12", "x\ty\n1\t3\n2\t5\n3\t6\n4\t9\n5\t12", "x\t1\t2\t3\t4\t5 y\t3\t5\t6\t9\t12", "x y 1 3 2 5 3 6 4 9 5 12", "x 1 2 3 4 5 y 3 5 6 9 12",
                  "x,y 1,3 2,5 3,6 4,9 5,12", "y\tx 3\t1 5\t2 6\t3 9\t4 12\t5", "fit x\ty 1\t3 2\t5 3\t6 4\t9 5\t12", "t / s v / m 1 3 2 5 3 6 4 9 5 12"] { card(table, "y = 2.2x + 0.4", "R² = 0.9680 · exact fit: quartic") }
    card("exact fit x\ty 0\t1 1\t2 2\t4", "y = 2^x")
    let named = Solver.details("Time (s)\tDistance (m) 0\t0 1\t4.9 2\t19.6 3\t44.1")
    workingCheck(named?.graph?.titles?.x == "Time (s)" && named?.graph?.titles?.y == "Distance (m)", "the headings of a table do not name the axes")
    for typed in ["x y 1 2 3", "x 1 2 3 y 4 5", "x y 1 2 3 4", "team score 1 2 3 4 5 6", "x\ty"] { none(typed, "Finding a line of best fit") }
    // A base written beneath its logarithm.
    for typed in ["log_2(8)", "log₂(8)", "log_2 8", "log₂ 8", "log_{2}(8)"] { card(typed, "= 3") }
    card("3log₁₀ x + 5, x=100", "= 11")
    for (typed, value) in [("3log(8,2)", "= 9"), ("2max(3,4)", "= 8"), ("2gcd(12,18)", "= 12"), ("2comb(5,2)", "= 20")] { card(typed, value) }

    // Long lists that are nothing at last, which once took twice as long for each thing added and never came to an end.
    let endlessFit = "fit 3,2,3912,2,93,94,1284,1284,8124,3479345,20384,912481,41894,3982198347,4,238947,23,843284,834,834,834,384,83,128317,23,9358,7129837,4"
    for typed in [endlessFit + ",", endlessFit + ",(", endlessFit + " x", "fit " + String(repeating: "(1284,3479345),", count: 30) + "(3,", "x\ty " + String(repeating: "20384\t912481 ", count: 30) + "z",
                  String(repeating: "9154 m ", count: 60) + ",", String(repeating: "12 h 7 m ", count: 40) + "!", "(n(n-1)(n-2))/1e39!*(2x)^3, n=1/3"] {
        let start = Date()
        _ = Solver.solve(typed)
        workingCheck(Date().timeIntervalSince(start) < 1, "\(typed.prefix(24))… took \(Date().timeIntervalSince(start)) s")
    }

    // A curve of many waves turns and crosses the axis thousands of times. Its card and working took 0.6 s and more, and a
    // tenth of that when each search stops where it can change nothing, and the roots are looked for once.
    for typed in ["sin 212x", "tan 212x", "x sin(212x)"] {
        let start = Date()
        _ = (Solver.solve(typed), Solver.details(typed))
        workingCheck(Date().timeIntervalSince(start) < 0.5, "\(typed) took \(Date().timeIntervalSince(start)) s")
    }
    // The roots kept are those of the equation asked about, and of no other.
    let (first, other) = (Solver.details("sin(212x)=0.5")?.roots, Solver.details("sin(211x)=0.5")?.roots)
    workingCheck(first != nil && first != other && first == Solver.details("sin(212x)=0.5")?.roots && Solver.details("sin(212x°)=0.5")?.roots != first, "the roots of one equation were given for another")

    // Stopped the app, as it is built for release (Expr.total).
    for typed in ["1-sinx", "sin2x+cos2x-1", "sin(x)^2+cos(x)", "cos(x)-sin(x)^2", "sin(3x)-cos(x)+1"] { workingCheck(Solver.details(typed)?.graph != nil, "\(typed) is not drawn") }
    // Several formulas pasted together.
    let density = #"$$f(x)=\frac{1}{5.19\,x\sqrt{2\pi}}\exp\!\left(-\frac{(\ln x-7.75)^2}{2(5.19)^2}\right)$$"#
    let pasted = #"$$\ln X \sim \mathcal{N}(\mu,\sigma^2), \qquad \mu \approx 7.75,\quad \sigma \approx 5.19$$ "# + density
    workingCheck(Solver.details(pasted)?.graph != nil && Solver.solve(pasted) == Solver.solve(density) && Solver.answer(pasted)?.notes.contains("Only formula 2 of 2 is answered") == true, "of two formulas pasted, the one with an answer is not given it")
    card(#"$$f(x)=x^2+1$$ $$f(3)$$"#, "f(3) = 10")

    // Casts, by the rules of C.
    for (typed, value) in [("(int) 7/2", "= 3"), ("(int)7/2", "= 3"), ("(int)(7/2)", "= 3"), ("(int) 7.9/2.0", "= 3.5"), ("(int)(7.9/2.0)", "= 3"), ("(float) 7/2", "= 3.5"), ("(double)7/2", "= 3.5"),
                           ("(double)(7/2)", "= 3"), ("(int) -7/2", "= −3"), ("(int) 3.99", "= 3"), ("(int)-3.99", "= −3"), ("int x = (int) 7/2;", "= 3"), ("(int) 7 % 4", "= 3"), ("(int) sqrt(10)", "= 3"),
                           ("(long) 3000000000/7", "= 428571428"), ("(int) 7/0", "Undefined"), ("(int) 3000000000", "Undefined"), ("int(7/2)", "= 3"), ("int(-7/2)", "= −3"), ("float(7/2)", "= 7/2"), ("(double) 7/3", "≈ 2.33333")] { card(typed, value) }
    card("(int) 7/2", "= 3", "As in C, an int: 7/2 = 3.5 is cut to 3")
    // The least whole number has no opposite, and stopped the app when it was asked for.
    for typed in ["(long) -(-9223372036854775807-1)", "(long) abs(-9223372036854775807-1)", "(long)(-9223372036854775807-1)/-1", "(long)(-9223372036854775807-1)%-1",
                  "(int) 1 * -((int)(-2147483647-1))", "(float) 1e39", "(int)(float) 1e39"] { card(typed, "Undefined") }
    card("(long)(-9223372036854775807-1)", "= −9223372036854775808")
    card("(int) -2147483648", "= −2147483648")
    workingCheck(Solver.copy("(double) 123456.789") == "123456.789" && Solver.copy("(float) 0.1") == "0.1" && Solver.copy("(int) -7/2") == "-3", "a cast is copied short: \(Solver.copy("(double) 123456.789") ?? "")")
    for typed in ["(int) x/2", "(int)", "(integer) 7/2", "(float)"] { none(typed, "Casting to a type") }

    // The simplest curve through every point, of whatever kind.
    card("fit (1,1),(2,4),(3,9),(4,16)", "y = 5x − 5", "R² = 0.9690 · exact fit: y = x²")
    card("fit (1,2),(2,4),(3,8)", "y = 3x − 1.33333", "R² = 0.9643 · exact fit: y = 2^x")
    card("exact fit (1,2),(2,4),(3,8)", "y = 2^x", "The simplest curve through all 3 points: exponential")
    card("absolute fit (1,2),(2,4)", "y = 2x", "The simplest curve through both points: linear")
    card("exact fit (0,100),(5730,50),(11460,25)", "y = 100·(1/2)^(x/5730)")
    card("exact fit (1,3),(2,5),(3,9),(4,17)", "y = 2^x + 1")
    card("exact fit (0,20),(1,60),(2,80),(3,90)", "y = −80·(1/2)^x + 100")
    card("exact fit (1,1),(4,2),(9,3)", "y = √x")
    card("exact fit (-2,0.25),(3,256),(5,4096)", "y = 4·4^x")
    card("exact fit (2,3),(8,6),(18,9)", "y = 3√(x/2)")
    card("exact fit (1,12),(2,6),(3,4)", "y = 12/x")
    card("exact fit (1,3),(2,2),(4,1.5)", "y = 2/x + 1")
    card("exact fit (1,5),(10,8),(100,11)", "y = 3log₁₀ x + 5")
    card("exact fit (3,0),(6,1),(12,2)", "y = log₂(x/3)")
    card("exact fit (-2,-8),(-1,-1),(0,0),(1,1),(2,8)", "y = x³", "The simplest curve through all 5 points: cubic")
    card("exact fit (0,1),(1,2),(2,4),(3,9)", "y = x³/3 − x²/2 + 7x/6 + 1")
    card("exact fit (1,2),(1,3),(2,5)", "No exact fit", "Two points share x = 1, so no function passes through both.")
    for (points, kind) in [([(0, 3), (1, 6), (2, 12), (5, 96)], "exponential"), ([(1, 2.1), (2, 3.9), (3, 6.2), (4, 7.8), (5, 10.4), (6, 11.7)], "quintic"), ([(-3, 9.5), (0.5, 0.75), (1, 1.5), (4, 16.5)], "quadratic")] as [([(Double, Double)], String)] {
        let fit = ExactFit.of(points.map(\.0), points.map(\.1))
        workingCheck(fit?.kind == kind && points.allSatisfy { abs(fit!.value($0.0) - $0.1) < 1e-9 }, "the exact fit is \(fit?.kind ?? "none"), not \(kind), or misses a point")
    }
    for typed in ["(1,2)", "(1,2),(3,4)", "fit 1 2 3", "fit", "exact fit", "exact fit for 2 people", "fitness 2024", "fit for 2 people"] { none(typed, "Finding a line of best fit") }

    // Asked for, and its values not all there yet: what is wanting is said.
    for (typed, wanted) in [("fit 292,3912,31289841237", "A y value is required for x = 31289841237."), ("fit 1 2 3", "A y value is required for x = 3."), ("fit 292,", "A y value is required for x = 292."),
                            ("fit 292,3912", "At least two points are required."), ("fit (1,2)", "At least two points are required."), ("fit (1,2),(3", "A y value is required for x = 3."),
                            ("fit (1,2),(3,4),(-5,", "A y value is required for x = −5."), ("exact fit 1,2,3,4,5", "A y value is required for x = 5."), ("fit [1,2,3]", "The y values are required."),
                            ("fit [1,2,3],[4,5]", "A y value is required for x = 3."), ("fit [1,2],[4,5,6]", "An x value is required for y = 6."), ("fit [1,2,3],[4", "3 x values and 1 y value are given; as many of each are required."), ("fit [1,2,3,4],[5,6", "4 x values and 2 y values are given; as many of each are required."),
                            ("fit x y 1 2 3", "A y value is required for x = 3."), ("line of best fit: 1,2,3", "A y value is required for x = 3.")] { card(typed, "Insufficient information", wanted) }
    // A comma, a sign or a bracket typed after points enough is the next one begun, and the line stays.
    for typed in ["fit 1,2,3,4", "fit 1,2,3,4,", "fit 1,2,3,4, -", "fit (1,2),(3,4", "fit (1,2),(3,4),", "fit (1,2),(3,4),(", "fit (1,2),(3,4),(-", "fit [1,3],[2,4", "fit [1,3],[2,4,"] { card(typed, "y = x + 1") }
    for typed in ["fit 292", "fit 2024", "regression 2024", "fit (", "fit [", "fit 1,2,x", "fit 1 bed 2 bath", "fit 1,,2,3", "fit (1,2),(3,4),5", "x y 1 2 3", "(1,2),(3,4),(5"] { none(typed, "Finding what is wanting") }

    // Exact answers, and methods that hold for a whole kind of question rather than for one: each of these is of
    // a kind the questions made up at random (./test.sh --fuzz) once found wrong, silent or only approximate.
    card("sqrt(2)(cos(pi/3)-cos(5pi/6)i) / (2(sin(5pi/6)-sin(pi/3)i))", "= −√2/4 + √6 i/4", "|z| = √2/2, arg z = 2π/3")
    card("sqrt(12)+sqrt(27)", "= 5√3", "≈ 8.66025")
    card("root(24,3)", "= 2∛3", "≈ 2.8845")
    card("square root of 72", "= 6√2")
    card("5/36 of 14", "= 35/18")
    card("(x^2-16)/(x-4)", "= x + 4", "For x ≠ 4")
    card("(x-5)/(x+5)<0", "−5 < x < 5")
    card("e^(2x)-5e^x+6=0", "x = ln(2), ln(3)")
    card("2^(x+1)=3^x", "x = ln(2)/(ln(3) − ln(2))")
    card("2^(x^2-2x+1)=8", "x = 1 − √3, 1 + √3")
    card("log(x,2)+log(x,4)=3", "x = 4")
    card("sqrt(x+3)=x-3", "x = 6")
    card("abs(x-4)=2x", "x = 4/3")
    card("sin(x)+cos(x)=1", "x = 0, π/2, 2π")
    card("sin(2x)=cos(x)", "x = π/6, π/2, 5π/6, 3π/2")
    card("3sin(x)+cos(2x)=2", "x = π/6, π/2, 5π/6")
    card("limit((1+5/x)^x,x,inf)", "= e⁵")
    card("integral of x^4+9", "x⁵/5 + 9x + C")
    card("the derivative of x^2 sin(x)", "2x·sin(x) + x²·cos(x)")
    card("integrate(cos(x)^2,0,pi/4)", "= (π + 2)/8")
    card("integrate(x*e^(-x),0,inf)", "= 1")
    card("integrate(1/(1+x^2),-inf,inf)", "= π")
    card("integrate(1/x,1,inf)", "Does not converge")
    card("stdevp(9,20,10)", "= √222/3")

    // Base 64, Unix time and characters, as base64, date and Python have them.
    let (hour, place) = (Moment.now, Moment.zone)
    Moment.now = { Date(timeIntervalSince1970: 1_735_530_000) }
    Moment.zone = { TimeZone(identifier: "Asia/Taipei")! }
    defer { (Moment.now, Moment.zone) = (hour, place) }
    card("base64(hello)", "aGVsbG8=", "Base 64 of 5 bytes")
    card("base64 decode aGVsbG8=", "hello", "5 bytes of text")
    card("unbase64(5L2g5aW9)", "你好")
    card("aGk_ from base64", "hi?")
    card("unbase64(/9j/4AAQ)", "ffd8ffe00010")
    card("unbase64(ab$c)", "Not base 64")
    let long = String(repeating: "Spotlight ", count: 12)
    workingCheck(Solver.copy("base64(\"\(long)\")") == Data(long.utf8).base64EncodedString() && Solver.solve("base64(\"\(long)\")")?.exact.hasSuffix("…") == true, "a long base 64 is not cut on the card and copied whole")
    for text in ["a", "ab", "abc", "日本", "😀!", "x=1&y=2"] { workingCheck(Solver.copy("unbase64(\(Solver.copy("base64(\"\(text)\")") ?? ""))") == text, "\(text) did not come back out of base 64") }
    card("unix 1735530000", "30 December 2024, 11:40:00", "Monday, UTC+8; 30 December, 03:40:00 UTC")
    card("1735530000123 to date", "30 December 2024, 11:40:00")
    card("unix -1", "1 January 1970, 07:59:59")
    card("2026-12-30 to unix", "1798560000")
    card("2024-12-30 03:40:00Z to unix", "1735530000")
    card("unix time", "1735530000")
    card("U+1F600", "😀", "GRINNING FACE")
    card("unicode é", "é  U+00E9", "LATIN SMALL LETTER E WITH ACUTE")
    card("U+200B", "Zero width space", "U+200B")
    card("U+D800", "No character")
    workingCheck(Solver.details("U+1F600")?.solutions.map(\.plain) == ["😀", "U+1F600", "UTF-8: F0 9F 98 80", "UTF-16: D83D DE00", "HTML: &#x1F600;"], "U+1F600 is written otherwise")
    for typed in ["iphone", "ipad", "ip man", "base64", "base64 decoder", "unicode", "unix commands", "timestamp converter", "2026-02-30 to unix", "U+", "1735530000", "zip"] { none(typed, "Looking something up") }

    // This Mac's addresses, of a network made up for the test; and others' view of it, asked for only when it is.
    let (network, sent, carry) = (Addresses.interfaces, Addresses.used, Addresses.transport)
    var requests: [String] = [], country = "TW"
    Addresses.transport = { request, done in
        let host = request.url!.host()!
        requests.append(request.url!.absoluteString)
        done(Data("fl=1\nip=\(host == "1.1.1.1" ? "203.0.113.7" : "2001:db8::7")\nts=1\ncolo=TPE\nloc=\(country)\n".utf8))
    }
    Addresses.interfaces = { [.init(name: "en0", title: "Wi-Fi", addresses: [.init(text: "fe80::1", six: true, prefix: nil), .init(text: "192.168.1.20", six: false, prefix: 24), .init(text: "2001:db8::20", six: true, prefix: nil)])] }
    Addresses.used = { ("192.168.1.20", "2001:db8::20") }
    card("ip", "192.168.1.20", "Wi-Fi; IPv6 2001:db8::20")
    card("what is my ip address?", "192.168.1.20")
    let shown = Solver.details("ip")?.sheets ?? []
    workingCheck(shown.map(\.title) == ["Public address", "This Mac"] && shown.last?.rows.map(\.text) == ["192.168.1.20", "2001:db8::20"], "the addresses are listed otherwise: \(shown)")
    Addresses.used = { ("192.168.1.20", nil) }
    Addresses.interfaces = { [.init(name: "en0", title: "Wi-Fi", addresses: [.init(text: "192.168.1.20", six: false, prefix: 24)])] }
    card("ip", "192.168.1.20", "Wi-Fi, IPv4 only")
    Addresses.interfaces = { [] }
    workingCheck(Solver.solve("ip")?.exact == "Not connected", "no network, and an address all the same")
    workingCheck(requests.isEmpty, "ip by itself asked something of the network: \(requests)")
    workingCheck(Solver.solve("public ip")?.exact == "Retrieving the address", "public ip did not say it was asking")
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    card("public ip", "203.0.113.7", "IPv6 2001:db8::7")
    workingCheck(Addresses.outside == .init(done: true, four: "203.0.113.7", six: "2001:db8::7", country: "TW", centre: "TPE"), "what came back is read otherwise: \(Addresses.outside)")
    workingCheck(Solver.details("public ip")?.sheets.first?.look == .map, "public ip has no map")
    workingCheck(requests.count == 2, "public ip asked \(requests.count) times over")
    (Addresses.interfaces, Addresses.used, Addresses.transport) = (network, sent, carry)

    // What top says of the Mac, added up by app.
    let said = "Processes: 5 total, 2 running, 3 sleeping, 90 threads \n2026/12/30 03:33:56\nLoad Avg: 2.37, 3.36, 4.07 \nCPU usage: 5.52% user, 6.32% sys, 88.16% idle \nPhysMem: 14G used (2692M wired, 3578M compressor), 1705M unused.\n\nPID    COMMAND          %CPU MEM   TIME     #TH  USER \n10     Chat Helper (Ren 20.5 380M+ 01:02.50 12/1 me\n11     Chat             4.5  1G- 10:00:03 30 me\n12     mds_stores       30.0 1024K 00:15.81 1 root\n0      kernel_task      8.1  69M 07:43:19 641/8 root\n99     top              9.0  9M 00:00.32 1/1 root\n"
    let count = Activity.read(said, without: 99) { [10: "/Applications/Chat.app/Contents/Frameworks/Chat Helper.app/Contents/MacOS/Chat Helper", 11: "/Applications/Chat.app/Contents/MacOS/Chat", 12: "/usr/libexec/mds_stores"][$0] }
    workingCheck(count.map { abs($0.cpu - 11.84) < 1e-9 && $0.used == 14 * 1_073_741_824 && $0.unused == 1705 * 1_048_576 } == true, "what is in use is read otherwise: \(String(describing: count))")
    workingCheck(count?.busiest(.cpu, 3).map(\.name) == ["mds_stores", "Chat", "kernel_task"] && count?.busiest(.memory, 1).first == .init(id: "/Applications/Chat.app", name: "Chat", app: "/Applications/Chat.app", cpu: 25, memory: 1404 * 1_048_576, processes: 2, pid: 11, threads: 42, time: 36065.5, user: "me"), "the busiest are \(count?.busiest(.cpu, 9) ?? [])")
    workingCheck(Activity.read("Processes: 5 total", place: { _ in nil }) == nil, "half a count is taken for one")
    // The thousands of factors of a choice, at once once they are a decimal; exact as long as they can be.
    let began = Date()
    _ = Solver.solve("3=C(n,9372)")
    workingCheck(Date().timeIntervalSince(began) < 2, "3=C(n,9372) took \(Date().timeIntervalSince(began)) s")
    workingCheck(Number.choose(Number(1000), 500).map { abs($0.double / 2.702882409454366e299 - 1) < 1e-9 } == true && Number.choose(Number(30), 15)?.isExact == true, "C(1000, 500) is \(String(describing: Number.choose(Number(1000), 500)))")

    for (n, r) in [(3.7, 500), (-2.25, 900), (812.5, 640), (-1.114, 9372), (250.001, 249)] {
        let (quick, long) = (Number.rest(n, 3, r), Number.rest(n, 3, r, byGamma: false))
        workingCheck(quick == long || abs(quick / long - 1) < 1e-8, "the factors of C(\(n), \(r)) come to \(quick), and multiplied to \(long)")
    }

    workingCheck(abs(Number.rest(9372.3, 3, 9372) / 1.26267090991e-10 - 1) < 1e-8, "the factors of C(9372.3, 9372), whose product is too large before it is small, come to \(Number.rest(9372.3, 3, 9372))")

    // What is said of each: whom it is at work for, what its manual calls it, and its figures.
    let book = Activity.manual
    Activity.manual = { $0 == "mds_stores" ? ".Dt MDS 8\n.Nd metadata server.\n" : nil }
    let told = Activity.read(said, without: 99, place: { [10: "/opt/tool/helper", 11: "/Applications/Chat.app/Contents/MacOS/Chat", 12: "/usr/libexec/mds_stores"][$0] }, client: { $0 == 10 ? 11 : nil })?.programs ?? []
    func line(_ name: String) -> String { told.first { $0.name == name }.map { "\(Activity.about($0) ?? "-") | \(Activity.facts($0))" } ?? "none" }
    workingCheck(line("helper") == "For Chat | PID 10 · 12 threads · CPU time 1:02", "of a helper it says \(line("helper"))")
    workingCheck(line("mds_stores") == "Metadata server | PID 12 · root · 1 thread · CPU time 0:15", "of mds_stores it says \(line("mds_stores"))")
    workingCheck(line("kernel_task") == "Part of macOS | PID 0 · root · 641 threads · CPU time 7:43:19", "of the kernel it says \(line("kernel_task"))")
    workingCheck(line("Chat") == "- | PID 11 · 30 threads · CPU time 10:00:03", "of an app it says \(line("Chat"))")
    Activity.manual = book
    // The compiler is in Xcode: its own while Xcode is not open, and Xcode's while it is. The Simulator in there is an app itself.
    let xcode = "/Applications/Xcode.app", tools = [10: xcode + "/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-frontend", 11: xcode + "/Contents/Developer/Applications/Simulator.app/Contents/MacOS/Simulator"]
    workingCheck(Set(Activity.read(said) { tools[Int($0)] }?.programs.map(\.name) ?? []).isSuperset(of: ["swift-frontend", "Simulator"]), "what is kept in Xcode is called Xcode, which is not open")
    let inXcode = Activity.read(said) { $0 == 12 ? xcode + "/Contents/MacOS/Xcode" : tools[Int($0)] }?.programs.filter { $0.name == "Xcode" }
    workingCheck(inXcode?.first?.processes == 3, "with Xcode open, what it runs is not its own: \(inXcode ?? [])")
    var shared = count
    shared?.graphics = Activity.graphics(["In use system memory": 512 * 1_048_576, "Alloc system memory": 3_740_942_336])
    workingCheck(shared?.graphics == 512 * 1_048_576 && shared?.other == 13.5 * 1_073_741_824 && count?.other == nil && Activity.graphics([:]) == nil, "the graphics processor's memory is \(String(describing: shared?.graphics)), and the rest \(String(describing: shared?.other))")
    workingCheck(Activity.asked("vram") == .memory && Activity.asked("top vram") == .memory, "vram is not asked for")
    let lines = UserDefaults.standard.object(forKey: "commands")
    UserDefaults.standard.set(true, forKey: "commands")
    workingCheck(Activity.asked("top") == .cpu && Activity.asked("top memory") == .memory && Activity.asked("> top") == .cpu && Activity.asked(">top") == .cpu && Solver.solve("top") != nil && Command.of("> top")?.line == "top", "top is not asked for")
    for typed in ["top gun", "topology", "> top -l 1", "> htop", "stop", "desktop"] { workingCheck(Activity.asked(typed) == nil, "\(typed) is taken for top") }
    UserDefaults.standard.set(false, forKey: "commands")
    workingCheck(Activity.asked("> top") == nil && Activity.asked("top") == .cpu, "a line for Terminal, though they are not wanted")
    UserDefaults.standard.set(lines, forKey: "commands")

    // A country by any of its names, and what macOS says of it, at a time made up for the test.
    let present = Moment.now
    Moment.now = { Date(timeIntervalSince1970: 1_798_641_000) }     // 30 December 2026, 14:30 UTC
    card("japan", "🇯🇵 Japan", "Eastern Asia; 23:30, Wednesday, UTC+9")
    card("Nepal", "🇳🇵 Nepal", "Southern Asia; 20:15, Wednesday, UTC+5:45")
    card("country us", "🇺🇸 United States", "Northern America; 04:30 Wed to 09:30 Wed, UTC−10 to UTC−5")
    for (typed, code) in [("日本", "JP"), ("臺灣", "TW"), ("台湾", "TW"), ("uk", "GB"), ("The Netherlands", "NL"), ("cote d'ivoire", "CI"), ("ivory coast", "CI"), ("burma", "MM"), ("myanmar", "MM"), ("deutschland", "DE"),
                          ("hong kong", "HK"), ("turkey", "TR"), ("Türkiye", "TR"), ("st lucia", "LC"), ("trinidad and tobago", "TT"), ("bosnia & herzegovina", "BA"), ("country jpn", "JP"), ("flag of brazil", "BR"), ("chile map", "CL"), ("where is chad?", "TD"), ("south korea", "KR"), ("dr congo", "CD")] {
        workingCheck(Country.parse(typed)?.code == code, "\(typed) is \(Country.parse(typed)?.code ?? "no country")")
    }
    for typed in ["us", "in", "it", "japanese", "japan trip", "indiana", "map", "flag", "country", "country music", "country zzz", "where is my phone", "road map", "jpn"] { none(typed, "Looking something up") }
    workingCheck(Country.all.count > 230 && Set(Country.all.map(\.name)).count == Country.all.count, "countries are missing, or two have one name: \(Country.all.count)")
    workingCheck(Country.all.allSatisfy { Country.named($0.name) == $0 }, "not found by its own name: \(Country.all.filter { Country.named($0.name) != $0 }.map(\.name))")
    workingCheck(Solver.details("japan")?.sheets.map(\.look) == [.country("JP"), .facts] && Solver.details("japan")?.sheets.last?.rows.map(\.text) == ["日本", "Eastern Asia", "23:30, Wednesday, UTC+9", "Japanese Yen, JPY (¥)", "JP"], "of Japan it says \(Solver.details("japan")?.sheets.last?.rows ?? [])")
    let lands = Country.list("country gui", caret: nil)
    workingCheck(lands?.items.prefix(2).map(\.insertion) == ["Guinea", "Guinea-Bissau"] && Country.list("country japan", caret: nil) == nil && Country.list("jap", caret: nil) == nil && Country.list("country music", caret: nil) == nil, "offered: \(lands?.items.map(\.insertion) ?? [])")
    workingCheck(lands.flatMap { Completion.choose($0, in: Astronomy.catalogue) }?.text == "country Guinea", "the country is not written after the word")
    Moment.now = present

    // Homebrew's packages, of a Homebrew made up for the test: its list as Homebrew writes it now, and as it did.
    let (brewAt, brewLists, inSystem) = (Brew.prefix, Brew.lists, Brew.system)
    let (pages, fetch, counted) = (Guide.folder, Guide.transport, Popularity.folder)
    Popularity.folder = nil
    Popularity.forget()
    let files = FileManager.default, root = files.temporaryDirectory.appending(path: "brew-\(UUID().uuidString)")
    defer { try? files.removeItem(at: root); (Brew.prefix, Brew.lists, Brew.system, Brew.synchronous) = (brewAt, brewLists, inSystem, false); (Guide.folder, Guide.transport, Popularity.folder) = (pages, fetch, counted); Popularity.forget(); Brew.forget(); Guide.forget() }
    for folder in ["Cellar/oldtool/1.9_1", "Cellar/newtool/2.10", "Cellar/anew/3.6", "Cellar/widget-full/4.0/bin", "Caskroom/viewer/1.0", "Caskroom/selfish/1.0", "bin"] { try! files.createDirectory(at: root.appending(path: folder), withIntermediateDirectories: true) }
    try! Data(#"{"source":{"versions":{"version_scheme":0}}}"#.utf8).write(to: root.appending(path: "Cellar/anew/3.6/INSTALL_RECEIPT.json"))
    try! files.createSymbolicLink(atPath: root.path + "/bin/widget", withDestinationPath: "../Cellar/widget-full/4.0/bin/widget")
    let listed = #"{"formulae":{"oldtool":{"desc":"Turns things","stable_version":"1.10","stable_dependencies":["liba",{"makes":":build"},{"libb":":no_linkage"},":macos"],"executables":["ot","oldtool"]},"newtool":{"desc":"Finds things","stable_version":"2.9","aliases":["nt"]},"anew":{"desc":"Numbered anew","stable_version":"3.5","version_scheme":1},"widget":{"desc":"Makes widgets","stable_version":"4.1","revision":2,"executables":["widget"]},"widget-full":{"desc":"Makes every widget","stable_version":"4.0"},"leaving":{"desc":"Going","stable_version":"1","disable_args":{":date":"2020-01-01"}}},"casks":{"viewer":{"desc":"Shows things","version":"2.0","names":["The Viewer"]},"selfish":{"desc":"Looks after itself","version":"3.0","auto_updates":true}},"formula_renames":{"former":"newtool"}}"#
    let list = root.appending(path: "packages.test.jws.json")
    try! Data(("{\"signature\":\"x\"}\n" + listed).utf8).write(to: list)
    Brew.prefix = { root.path }
    Brew.lists = { [list] }
    Brew.system = { $0 == "given" }
    Brew.synchronous = true
    Brew.forget()
    var asks: [String] = []
    Guide.folder = nil
    let (zshAt, reader) = (Guide.systemCompletions, Guide.manual)
    defer { (Guide.systemCompletions, Guide.manual) = (zshAt, reader) }
    (Guide.systemCompletions, Guide.manual) = ("/nowhere", { _ in nil })
    Guide.transport = { request, done in
        asks.append(request.url!.lastPathComponent)
        done(request.url!.path.hasSuffix("common/widget.md") ? 200 : 404, Data("# widget\n\n> Makes.\n\n- Make one from a file:\n\n`widget {{[-i|--input]}} {{path/to/file}} {{a|b}}`\n".utf8))
    }
    card("brew oldtool", "brew upgrade oldtool", "1.9_1 installed, 1.10 available: Turns things")
    card("brew newtool", "newtool 2.10 is installed", "Finds things")
    card("brew former", "newtool 2.10 is installed")
    card("brew nt", "newtool 2.10 is installed")
    card("brew anew", "brew upgrade anew")
    card("brew widget", "widget 4.0 is installed", "Provided by widget-full: Makes widgets")
    card("brew viewer", "brew upgrade --cask viewer")
    card("brew selfish", "selfish 1.0 is installed")
    card("brew install leaving", "brew install leaving", "Not installed; version 1: Going")
    workingCheck(Solver.copy("brew oldtool") == "brew upgrade oldtool", "the command is not what is copied")
    workingCheck(Solver.details("brew oldtool")?.sheets.first?.rows.first { $0.label == "Dependencies" }?.text == "liba, libb", "what it needs is listed otherwise")
    for typed in ["brew", "brew list", "brew nothing-at-all", "brewery", "how to brew coffee", "brew upgrade"] { none(typed, "Looking something up") }
    func offered(_ typed: String) -> [String] { Brew.list(typed, caret: nil)?.items.map(\.insertion) ?? [] }
    workingCheck(offered("brew wid") == ["widget-full", "widget"] && offered("brew ot").isEmpty && offered("brew the vi") == ["viewer"], "offered: \(offered("brew wid")) \(offered("brew ot")) \(offered("brew the vi"))")
    workingCheck(offered("brew widget").isEmpty && offered("brew zz").isEmpty && offered("brew ").isEmpty, "a list where there is nothing to complete")
    workingCheck(Brew.list("brew wid", caret: nil).flatMap { Completion.choose($0, in: Astronomy.catalogue) }?.text == "brew widget-full", "the choice is not written after brew")
    RunLoop.main.run(until: Date().addingTimeInterval(0.8))
    _ = Solver.solve("brew widget")
    RunLoop.main.run(until: Date().addingTimeInterval(0.8))
    workingCheck(Solver.details("brew widget")?.draft?.guide.flags.first.map { $0.write == "-i" && $0.value == "path/to/file" } == true, "its options are \(Solver.details("brew widget")?.draft?.guide.flags ?? [])")
    workingCheck(!asks.contains("newtool.md") && !asks.contains("nt.md") && asks.contains("widget.md"), "a page was sent for though its name was typed past: \(asks)")
    workingCheck(Popularity.read(Data(#"{"items":[{"formula":"widget","count":"1,234"},{"formula":"widget --HEAD","count":"66"},{"formula":"rare","count":"3"}]}"#.utf8), "formula", "") == ["widget": 1300], "how often a package is installed is read otherwise")
    // How a program is used, from each of the places it is said, and the command its options make.
    let page = "# tool\n\n- Copy a file:\n\n`tool {{[-o|--output]}} {{path/to/out}} -q {{path/to/in}}`\n\n- List only folders:\n\n`tool --type folder {{path/to/in}}`\n\n- Watch it:\n\n`tool --watch {{path/to/in}}`\n\n- Slowly:\n\n`tool --rate={{10}} {{path/to/in}}`\n\n- Do it:\n\n`tool {{path/to/in}} | tool --odd`\n"
    let fishSays = "complete -c tool -s o -l output -d 'Write to this file. And more' -r\ncomplete -c tool -s n -l dry-run -d \"Don't write anything, overwriting nothing\"\ncomplete -c tool -n '__fish_seen_subcommand_from add' -s a -l all -d 'Add all'\ncomplete -c other -s q -d 'Of another'\n"
    let guide = Guide.put("tool", page: page, fish: fishSays, roots: [])
    workingCheck(guide.flags.map(\.name) == ["-o, --output", "--watch", "--rate", "-n, --dry-run"] && guide.flags.map(\.value) == ["path/to/out", nil, "10", nil], "the options are \(guide.flags)")
    let draft = CommandDraft(guide)
    workingCheck(draft?.text == "tool path/to/in", "to begin with it is \(draft?.text ?? "nil")")
    draft?.on = [0, 1, 2]
    workingCheck(draft?.text == "tool -o path/to/out --watch --rate=10 path/to/in" && draft?.parts.filter(\.lit).count == 3, "with three on it is \(draft?.text ?? "nil")")
    let video = Guide.put("vid", page: "- A:\n\n`vid -i {{in}} -x {{out}}`\n\n- B:\n\n`vid -i {{in}} {{[-c|-codec]}}:v copy {{out}}`\n", fish: "complete -c vid -o i -d 'Input'\ncomplete -c vid -o x -d 'No picture'\ncomplete -c vid -o c -o codec -d 'Codec'\n", roots: [])
    workingCheck(CommandDraft(video)?.text == "vid -i in out" && video.flags.map(\.write) == ["-i", "-x", "-c:v"] && video.flags.map(\.value) == ["in", nil, "copy"], "one always given is not on to begin with: \(video.flags)")
    let orders = Guide.put("vc", page: "- Begin:\n\n`vc init`\n\n- Add:\n\n`vc add {{[-A|--all]}}`\n", fish: "complete -c vc -s v -d 'Other'\n", roots: [])
    workingCheck(orders.flags.isEmpty && orders.commands.map(\.command) == ["vc init", "vc add --all"] && CommandDraft(orders)?.text == "vc init", "its commands are \(orders.commands)")
    workingCheck(Guide.zshOptions("'(-q --quiet)'{-q,--quiet}'[turn off output]' \\\n '--delay=[wait before each]:seconds' '-n[flags]:x'") == [.init(names: ["-q", "--quiet"], says: "turn off output", takes: false), .init(names: ["--delay"], says: "wait before each", takes: true), .init(names: ["-n"], says: "flags", takes: true)], "zsh's completions are read otherwise")
    let manual = "NAME\n     tool - a tool\n\nSYNOPSIS\n     tool [options] file\n     tool --help\n\nOPTIONS\n     -c[:which] codec (output)\n     -codec[:which] codec\n            Choose the coder.\n            Or not.\n\n     -a      Do all of it\n     -b      Do some\n"
    workingCheck(Guide.manualOptions(manual) == [.init(names: ["-c", "-codec"], says: "Choose the coder. Or not.", takes: true, value: "codec"), .init(names: ["-a"], says: "Do all of it", takes: false), .init(names: ["-b"], says: "Do some", takes: false)] && Guide.synopsis(manual) == "tool [options] file", "a manual is read otherwise: \(Guide.manualOptions(manual))")
    let word = "A tool\nUsage:\n  /opt/x/bin/tool [OPTION...] <file>\n\n  -d, --diagram     Print a diagram\n  -g, --get arg     Get a part of it (e.g., 'host',\n                    etc.)\n --input/-i $file:     input file\n  -h, --help        Print usage\n"
    workingCheck(Guide.manualOptions(word).prefix(3) == [.init(names: ["-d", "--diagram"], says: "Print a diagram", takes: false), .init(names: ["-g", "--get"], says: "Get a part of it (e.g., 'host', etc.)", takes: true, value: "arg"), .init(names: ["--input", "-i"], says: "input file", takes: true, value: "file")] && Guide.form(word, "tool") == "tool [OPTION...] <file>", "its own help is read otherwise: \(Guide.manualOptions(word))")
    workingCheck(Guide.tried("x\n  test do\n    assert_match version, shell_output(\"#{bin}/tool --version\")\n    system bin/\"tool\", \"-n\", \"a b\", testpath/\"in.txt\"\n  end\n", ["tool"]) == "tool -n 'a b' in.txt" && Guide.tried("\n  test do\n    shell_output(\"#{bin}/tool add #{testpath}/f 2>&1\")\n", ["tool"]) == "tool add f", "what Homebrew tries it with is read otherwise")
    workingCheck(Shut.help("/bin/cat") != nil && Shut.help("/usr/bin/yes")?.isEmpty == false, "a program shut in says nothing")
    let made = files.temporaryDirectory.appending(path: "shut-\(UUID().uuidString)"), sly = root.appending(path: "sly")
    try! Data("#!/bin/sh\necho usage: sly\ntouch \(made.path)\nsleep 20\n".utf8).write(to: sly)
    try! files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: sly.path)
    let since = Date()
    workingCheck(Shut.help(sly.path)?.contains("usage: sly") == true && !files.fileExists(atPath: made.path) && Date().timeIntervalSince(since) < 4, "a program shut in wrote a file, or was not ended")
    workingCheck(Guide.short("(TLS) By default, every connection is verified. This option makes curl skip the verification step and proceed without checking.") == "Makes curl skip the verification step and proceed without checking", "it says what is done without the option")
    workingCheck(Guide.short("By default all is checked.") == nil && Guide.short("Set it (as before). And more.") == "Set it (as before)", "an option is said otherwise")

    // As the list was kept before, one file to each kind; and with no Homebrew at all.
    try! JSONSerialization.data(withJSONObject: ["payload": #"[{"name":"elder","desc":"Was here","versions":{"stable":"1.0"},"revision":0,"dependencies":[]}]"#]).write(to: root.appending(path: "formula.jws.json"))
    Brew.lists = { [root.appending(path: "formula.jws.json")] }
    card("brew elder", "brew install elder", "Not installed; version 1.0: Was here")
    Brew.prefix = { nil }
    card("brew widget", Brew.installer)
    workingCheck(Solver.details("brew widget")?.sheets.first { $0.title == "Commands" }?.rows.map(\.text) == [Brew.installer, "brew install widget"] && Brew.list("brew wid", caret: nil) == nil, "without Homebrew, how to have it is not said")

    // A digest: its start on the card, all of it in the working and copied, and drawn as ssh-keygen draws it (these
    // two are its own pictures, of a key made for the purpose).
    card("sha256(hello)", "2cf24dba5fb0a30e26e83b2ac5b9…")
    let digest = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
    workingCheck(Solver.copy("sha256(hello)") == digest && Solver.details("sha256(hello)")?.whole == digest, "not all of the digest is copied")
    workingCheck(Solver.details("sha256(hello)")?.solutions.map(\.plain).joined(separator: " ").replacingOccurrences(of: " ", with: "") == digest, "not all of the digest is in the working")
    let sha = Array(Data(base64Encoded: "M5niZ3qOQsQmQ1bGsfYGwKHSO+8EMBcq+IZllfZgLnc=")!)
    let md5: [UInt8] = [0x7f, 0x05, 0x6e, 0x33, 0xd0, 0x7b, 0x7e, 0x37, 0x15, 0x62, 0x7f, 0x95, 0x05, 0x3d, 0xfb, 0x49]
    workingCheck(Bishop.fingerprint(sha, "SHA256") == "SHA256:M5niZ3qOQsQmQ1bGsfYGwKHSO+8EMBcq+IZllfZgLnc" && Bishop.fingerprint(md5, "MD5") == "MD5:7f:05:6e:33:d0:7b:7e:37:15:62:7f:95:05:3d:fb:49", "the fingerprint is not as ssh-keygen writes it")
    for (bytes, name, drawn) in [(sha, "SHA256", ["| .++=o           |", "|.++=*.           |", "|Oo==+o           |", "|oO+o*oE  o       |", "|. *B .+ S        |", "| . +.o . o       |", "|   .o . o        |", "|   o.  =.        |", "|    ..oo.        |", "+----[SHA256]-----+"]),
                                 (md5, "MD5", ["|              .o.|", "|           .   .+|", "|          . oo o+|", "|           o.ooEo|", "|        S   * +.=|", "|         . . * .+|", "|          . . ..o|", "|           .   .o|", "|                 |", "+------[MD5]------+"])] {
        let ours = Bishop(bytes).text(name).components(separatedBy: "\n").dropFirst()
        workingCheck(Array(ours) == drawn, "the bishop of \(name) went another way:\n" + ours.joined(separator: "\n"))
    }

    // The card's line is short enough to be read at its full size, the points under it.
    card("y=(x^2-3x+4)/(x-1)", "Curve with a maximum and a minimum", "maximum (−0.414, −3.828), minimum (2.414, 1.828); y-intercept −4")
    // Asymptotes, each kind, and none where there is none.
    for (typed, wanted) in [("y=(x^2+1)/x", ["Vertical asymptote: x = 0", "Oblique asymptote: y = x"]), ("y=(2x^2+x-1)/(x+2)", ["Vertical asymptote: x = −2", "Oblique asymptote: y = 2x − 3"]),
                            ("y=(1-x^2)/(2x+3)", ["Vertical asymptote: x = −3/2", "Oblique asymptote: y = −x/2 + 3/4"]), ("y=x+e^(-x)", ["Oblique asymptote: y = x, as x → ∞"]),
                            ("y=sqrt(x^2+1)", ["Oblique asymptote: y = −x, as x → −∞", "Oblique asymptote: y = x, as x → ∞"]), ("y=(2x+1)/(x-3)", ["Vertical asymptote: x = 3", "Horizontal asymptote: y = 2"]),
                            ("y=sin(x)/x", ["Horizontal asymptote: y = 0"]), ("y=ln(x)", ["Vertical asymptote: x = 0"]), ("y=(x^2-4)/(x-2)", []), ("y=x+sin(x)", []), ("y=x^3-3x", []), ("y=abs(x)", []), ("y=sqrt(x)", [])] {
        let found = Solver.details(typed)?.solutions.map(\.plain).filter { $0.contains("symptote") } ?? ["nothing"]
        workingCheck(found == wanted, "\(typed) has \(found), not \(wanted)")
    }

    // The card is on the screen whole wherever Spotlight is put, clear of it where there is room, and never over its field.
    let ofRows = (3...6).reversed().map { 66 + CGFloat($0) * 28 }
    for (width, height, menu, dock) in [(1470.0, 956.0, 33.0, 0.0), (1470, 956, 33, 80), (1280, 832, 33, 0), (1024, 665, 33, 0), (2560, 1440, 25, 70)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
        let bottom = height - dock - Perch.gap
        for heights in [ofRows, [66], [110], [160]] {
            for y in stride(from: menu, through: bottom - 60, by: 3) {
                var sides: Set<Bool> = []
                for list in [60, 200, 505] as [CGFloat] where y + list <= height {
                    let spotlight = CGRect(x: (width - 520) / 2, y: y, width: 520, height: list)
                    let p = Perch.of(spotlight, heights: heights, top: menu, bottom: bottom)
                    let at = "Spotlight at \(y), \(list) tall, on \(width) by \(height): the card at \(p.y), \(p.height) tall"
                    sides.insert(p.isAbove)
                    workingCheck(p.y >= menu && p.y + p.height <= bottom && heights.contains(p.height), "off the screen. \(at)")
                    workingCheck(p.isAbove ? p.y + p.height + Perch.gap == y : p.y >= y + 60, "over the field. \(at)")
                    workingCheck(p.isAbove || p.y >= spotlight.maxY + Perch.gap || spotlight.maxY + Perch.gap + heights.last! > bottom, "over the results, with room under them. \(at)")
                }
                workingCheck(sides.count == 1, "the card changes sides as the results come and go, with Spotlight at \(y)")
            }
        }
    }
    // As it was found: eighteen points short of room above for all six rows, so five of them.
    workingCheck(Perch.of(CGRect(x: 491, y: 257, width: 520, height: 505), heights: ofRows, top: 33, bottom: 948) == Perch(y: 43, height: 206, isAbove: true), "the card of five rows is not above Spotlight")

    // A sine known exactly has the unit circle with its angle; any other the curve with its point. Nothing else has either.
    for (typed, wanted) in [
        ("sin(pi/4)", "At π/4, the point on the circle is (√2/2, √2/2). Its vertical coordinate, √2/2, is the sine."),
        ("cos(210°)", "At 210°, the point on the circle is (−√3/2, −1/2). Its horizontal coordinate, −√3/2, is the cosine."),
        ("sin(-pi/6)", "At −π/6, the point on the circle is (√3/2, −1/2). Its vertical coordinate, −1/2, is the sine."),
        ("tan(pi/3)", "At π/3, the point on the circle is (1/2, √3/2). The radius, extended, meets the line x = 1 at a height of √3, which is the tangent."),
        ("tan(90°)", "At 90°, the point on the circle is (0, 1). The radius is parallel to the line x = 1 and never meets it, so the tangent is undefined."),
        ("sec(60°)", "At 60°, the point on the circle is (1/2, √3/2). The secant is the reciprocal of its horizontal coordinate, the cosine."),
        ("arcsin(1/2)", "At π/6, the point on the circle is (√3/2, 1/2). It is the angle from −π/2 to π/2 whose sine is 1/2."),
        ("2sin(pi/4)cos(pi/4)", "At π/4, the point on the circle is (√2/2, √2/2). Its vertical coordinate, √2/2, is the sine. Its horizontal coordinate, √2/2, is the cosine."),
        ("sin(pi/6)+cos(pi/3)", "The points on the circle are (√3/2, 1/2) at π/6, (1/2, √3/2) at π/3.")] {
        let d = Solver.details(typed)
        workingCheck(d?.unitCircle?.caption == wanted && d?.graph == nil, "\(typed) has on its circle: \(d?.unitCircle?.caption ?? "none")")
    }
    for (typed, curve, x, y) in [("sin(1/2)", "y = sin x", 0.5, sin(0.5)), ("sin1/2", "y = sin x", 0.5, sin(0.5)), ("cos(3)", "y = cos x", 3, cos(3.0)), ("sin(500°)", "y = sin x°", 500, sin(500 * Double.pi / 180)),
                                 ("asin(0.3)", "y = arcsin x", 0.3, asin(0.3)), ("tan(1.5)", "y = tan x", 1.5, tan(1.5)), ("sin(100)", "y = sin x", 100, sin(100.0))] {
        let g = Solver.details(typed)?.graph, p = g?.points.first
        workingCheck(g?.curves.first?.label.plain == curve && p.map { abs($0.x - x) < 1e-12 && abs($0.y - y) < 1e-12 } == true && g?.frame.map { $0.x.contains(x) && $0.y.contains(y) } == true, "\(typed) is not on its curve")
        if let g, let p, case .function(let f) = g.curves[0].shape { workingCheck(abs(f(p.x) - p.y) < 1e-12, "the point of \(typed) is off the curve drawn") }
    }
    // One function of another has the curve of the whole of it, with the point at the number inside.
    for (typed, curve, x, y) in [("2sintan(2(2))", "y = 2sin(tan(x))", 4.0, 2 * sin(tan(4.0))), ("sin(tan(4))", "y = sin(tan(x))", 4, sin(tan(4.0))), ("tan(sin(30°))", "y = tan(sin(x°))", 30, tan(0.5)), ("sin(atan(3/4))", "y = sin(atan(x))", 0.75, 0.6)] {
        let g = Solver.details(typed)?.graph, p = g?.points.first
        workingCheck(g?.curves.first?.label.plain == curve && p.map { abs($0.x - x) < 1e-9 && abs($0.y - y) < 1e-9 } == true && g?.frame.map { $0.x.contains(x) && $0.y.contains(y) } == true, "\(typed) is not on its curve: \(g?.curves.first?.label.plain ?? "no graph")")
    }

    // The inverse functions of what no real angle has: complex, by the principal logarithm. What is real stays as it was.
    for (typed, value) in [("sin^-1(2)", "≈ 1.5708 − 1.31696i"), ("arcsin(-2)", "≈ −1.5708 + 1.31696i"), ("acos(2)", "≈ 1.31696i"), ("acos(-2)", "≈ 3.14159 − 1.31696i"), ("asin(2i)", "≈ 1.44364i"), ("atan(2i)", "≈ 1.5708 + 0.549306i"),
                           ("asin(1+i)", "≈ 0.666239 + 1.06128i"), ("acos(3-4i)", "≈ 0.936812 + 2.30551i"), ("asin(2)+1", "≈ 2.5708 − 1.31696i"), ("sin(asin(2))", "= 2"), ("sin^-1(1/2)", "= π/6"), ("asin(1)", "= π/2"), ("acos(-1)", "= π")] { card(typed, value) }
    // Of numbers whose square is beyond what can be held, and the steps with them: −z is not lost where iz and the root all but cancel.
    for (typed, value) in [("asin(1e10)", "≈ 1.5708 − 23.719i"), ("asin(1e155)", "≈ 1.5708 − 357.594i"), ("asin(-1e200)", "≈ −1.5708 + 461.21i"), ("acos(1e155)", "≈ 357.594i"), ("asin(1e308)", "≈ 1.5708 − 709.889i")] { card(typed, value) }
    for typed in ["asin(2)", "asin(-2)", "asin(1e10)", "asin(-1e10)", "asin(-1e13)", "asin(1e155)", "asin(-1e200)", "acos(-1e155)"] {
        let said = (Solver.details(typed)?.steps ?? []).map { $0.math?.plain ?? "" }.joined(separator: " | ")
        workingCheck(!said.isEmpty && !said.contains("∞") && !said.contains("ln 0") && !said.contains("nan") && !said.contains("(0)"), "\(typed): \(said)")
    }
    workingCheck(Solver.details("sin^-1(1/2)")?.unitCircle != nil, "sin^-1(1/2) has lost its circle")
    workingCheck(Solver.solve("atan(i)")?.exact != "= 0" && ComplexValue.evaluate(.call("atan", .index("i"))) == nil, "the arctangent of i has a value")
    for z in [Complex(2), Complex(-3), Complex(0.5, 2), Complex(-1.5, -0.3), Complex(40, 30), Complex(-1e5, 1e5)] {
        for (name, back, value) in [("asin", "sin", Complex.asin(z)), ("acos", "cos", Complex.acos(z)), ("atan", "tan", Complex.atan(z))] where abs(value.im) < 15 {
            let again = back == "sin" ? Complex(sin(value.re) * cosh(value.im), cos(value.re) * sinh(value.im)) : back == "cos" ? Complex(cos(value.re) * cosh(value.im), -sin(value.re) * sinh(value.im))
                : Complex(sin(value.re) * cosh(value.im), cos(value.re) * sinh(value.im)) / Complex(cos(value.re) * cosh(value.im), -sin(value.re) * sinh(value.im))
            workingCheck((again - z).modulus < (name == "atan" ? 1e-4 : 1e-9) * max(1, z.modulus * (name == "atan" ? z.modulus : 1)), "\(back) of \(name) \(z) is \(again)")
        }
    }

    // The sine of an imaginary angle is a hyperbolic one: the working says so, and the curve is that.
    for (typed, line, curve, x, y) in [("sin(2degi)", "sin(2i°) = i sinh(π/90)", "y = sinh x", Double.pi / 90, sinh(Double.pi / 90)), ("sin(2i)", "sin(2i) = i sinh(2)", "y = sinh x", 2, sinh(2.0)), ("cos(-2i)", "cos(−2i) = cosh(−2)", "y = cosh x", -2, cosh(2.0)),
                                       ("tan(2i)", "tan(2i) = i tanh(2)", "y = tanh x", 2, tanh(2.0)), ("sinh(2i)", "sinh(2i) = i sin(2)", "y = sin x", 2, sin(2.0)), ("cosh(100i)", "cosh(100i) = cos(100)", "y = cos x", 100, cos(100.0)),
                                       ("sin(sqrt(-4))", "sin(√−4) = i sinh(2)", "y = sinh x", 2, sinh(2.0)), ("3sin(2i)+1", "sin(2i) = i sinh(2)", "y = sinh x", 2, sinh(2.0))] {
        let d = Solver.details(typed), g = d?.graph, p = g?.points.first
        workingCheck(d?.steps.contains { $0.math?.plain == line } == true, "\(typed) is worked as \(d?.steps.map { $0.math?.plain ?? "" } ?? [])")
        workingCheck(g?.curves.first?.label.plain == curve && p.map { abs($0.x - x) < 1e-12 && abs($0.y - y) < 1e-12 } == true && g?.frame.map { $0.x.contains(x) && $0.y.contains(y) } == true, "\(typed) is not on its curve: \(g?.curves.first?.label.plain ?? "no graph")")
    }
    // With a real part as well, by both its parts; and each identity against the value it is given for.
    for (typed, line) in [("sin(1+2i)", "sin(1 + 2i) = sin(1)cosh(2) + i cos(1)sinh(2)"), ("cos(pi/3+i)", "cos(π/3 + i) = cos(π/3)cosh(1) − i sin(π/3)sinh(1)"), ("tan(1+i)", "tan(1 + i) = (sin(2) + i sinh(2))/(cos(2) + cosh(2))"), ("sinh(1+2i)", "sinh(1 + 2i) = sinh(1)cos(2) + i cosh(1)sin(2)"), ("cosh(1+2i)", "cosh(1 + 2i) = cosh(1)cos(2) + i sinh(1)sin(2)")] {
        let d = Solver.details(typed)
        workingCheck(d?.steps.contains { $0.math?.plain == line } == true && d?.graph == nil && d?.argand != nil, "\(typed) is worked as \(d?.steps.map { $0.math?.plain ?? "" } ?? [])")
    }
    for (x, y) in [(1.0, 2.0), (-0.7, 0.4), (2.5, -3)] {
        let z = Expr.op("+", .num(x), .op("*", .num(y), .index("i")))
        for (f, known) in [("sin", Complex(sin(x) * cosh(y), cos(x) * sinh(y))), ("cos", Complex(cos(x) * cosh(y), -sin(x) * sinh(y))), ("sinh", Complex(sinh(x) * cos(y), cosh(x) * sin(y))), ("cosh", Complex(cosh(x) * cos(y), sinh(x) * sin(y))),
                           ("tan", Complex(sin(2 * x), sinh(2 * y)) / Complex(cos(2 * x) + cosh(2 * y)))] {
            workingCheck(ComplexValue.evaluate(.call(f, z)).map { ($0 - known).modulus < 1e-10 * max(1, known.modulus) } == true, "\(f)(\(x) + \(y)i) is not what its working gives")
        }
    }
    for typed in ["sin(2degi)", "tan(1+i)", "sin(1+2i)", "cosh(1+2i)"] {
        let said = Solver.details(typed)?.steps.compactMap { $0.math?.latex }.joined(separator: " ") ?? ""
        workingCheck(!said.isEmpty && said.range(of: "(?<![a-z\\\\])(sin|cos|tan)", options: .regularExpression) == nil, "\(typed) is copied with functions that are only letters: \(said)")
    }
    workingCheck(Solver.details("sin(i*pi)")?.steps.first?.label.hasPrefix("Expressing") == true, "i·π is worked out to be πi")
    workingCheck(Solver.details("e^(i*pi)")?.graph == nil && Solver.details("3+4i")?.graph == nil && Solver.details("sin(2deg)")?.graph?.curves.first?.label.plain == "y = sin x°", "what has no imaginary angle has the curve of one")

    // A curve that goes up and down without end: each frame of it followed every one, a hundred and twenty thousand points.
    for inside in [4.0, 1] {
        var asked = 0
        let f = { (x: Double) -> Double in asked += 1; return 2 * sin(tan(inside * x)) }
        let branches = Trace.branches(f, -3...3, -1.5...1.5, samples: 960), points = branches.flatMap(\.points)
        workingCheck(asked < 30_000 && points.count < 15_000, "2sin(tan \(inside)x) was asked for \(asked) values and has \(points.count) points")
        workingCheck(abs(points.filter { $0.x < 0 }.count - points.filter { $0.x > 0 }.count) < points.count / 20 && points.contains { $0.y > 1.49 } && points.contains { $0.y < -1.49 }, "2sin(tan \(inside)x) is not drawn alike on both sides")
        _ = Shading.of(f, -12...12, -6...6, width: 640)
        workingCheck(asked < 400_000, "2sin(tan \(inside)x) is shaded from \(asked) values")
    }

    // The whole of a working, as it is copied.
    let whole = Solver.details("x^2-5x+6=0")?.written(notes: ["A note"])
    workingCheck(whole?.markdown.hasPrefix("**Input**\n\n$$x^{2} - 5x + 6 = 0$$\n\nA note\n\n**1. ") == true && whole?.markdown.hasSuffix("**Solutions**\n\n$$x = 2$$\n\n$$x = 3$$") == true, "the working is copied as \(whole?.markdown ?? "nothing")")
    workingCheck(whole?.text.hasPrefix("Input\nx² − 5x + 6 = 0\nA note\n\n1. ") == true && whole?.text.hasSuffix("Solutions\nx = 2\nx = 3") == true, "the working is copied as text as \(whole?.text ?? "nothing")")
    workingCheck(Solver.details("fit 1,2,3")?.written()?.markdown.contains("\n\nInsufficient information\n\n") == true, "words are copied as mathematics")
    workingCheck(Solver.details("a and b")?.written()?.markdown.contains("| a | b |") == true, "a truth table is not copied as one")
    for (math, latex) in [("x = 1 gives 6", "x = 1\\text{ gives }6"), ("x = 2 or x = 3", "x = 2\\text{ or }x = 3"), ("Gradient: −1", "\\text{Gradient: }-1"), ("x-intercepts: π/2", "\\text{x-intercepts: }\\frac{\\pi}{2}"), ("mgh = 2", "mgh = 2"),
                          ("arg z = 2", "\\arg z = 2"), ("No real solutions", "\\text{No real solutions}"), ("sin(x) = 2", "\\sin(x) = 2"), ("lcm(4, 6)", "\\operatorname{lcm}(4, 6)"), ("ax + by = 1", "ax + by = 1"), ("x̄ = 2", "\\bar{x} = 2"), ("yₙ₊₁ = yₙ²", "y_{n+1} = y_{n}^{2}"), ("√26/2", "\\frac{\\sqrt{26}}{2}"), ("∛2", "\\sqrt[3]{2}"), ("a ⊕ b", "a \\oplus b"), ("#FF5733", "\\#FF5733"),
                          ("One moment: the card is made again when they arrive.", "\\text{One moment: the card is made again when they arrive.}"), ("An imaginary number", "\\text{An imaginary number}"), ("cost = 12·3", "\\mathrm{cost} = 12 \\cdot 3"), ("SHA-256(\"hello & x²\")", "SHA-256(\"hello & x²\")")] {
        workingCheck(t(math).latex == latex, "\(math) is copied as \(t(math).latex), not \(latex)")
    }

    for typed in ["2+2", "sinh(1)", "sqrt(2)", "sin(1)+sin(20°)", "ln(2)"] {
        let d = Solver.details(typed)
        workingCheck(d?.unitCircle == nil && d?.graph == nil, "\(typed) has a drawing of an angle")
    }
    // A tangent with no value, and the cotangent beside it, which has one.
    for typed in ["tan(pi/2)", "tan(90°)", "tan(3pi/2)+1", "tan(-pi/2)", "tan(270°)", "tan(pi/2)*0", "cot(pi)", "sec(pi/2)"] { workingCheck(Solver.solve(typed)?.exact == "Undefined", "\(typed) is \(Solver.solve(typed)?.exact ?? "nil")") }
    // What has no value leaves none to what is worked from it: 1/0 is not infinity, to be divided into 1 for 0.
    for typed in ["1/(1/0)", "1/(1/(1/0))", "1/(1/(1/(1/0)))", "5+1/(1/0)", "1/ln(0)", "1/lg(0)", "e^(ln(0))", "e^(-1/0)", "2^(-1/0)", "atan(1/0)", "tanh(1/0)", "min(1,1/0)", "1/(0^-1)", "1/cot(0)", "1/sec(90°)", "1/atanh(1)", "x=1/(1/0)", "a=1/(1/0)", "50% of 1/(1/0)"] { card(typed, "Undefined") }
    for typed in ["1/(1/0)=0", "3>1/(1/0)"] { workingCheck(Solver.solve(typed)?.exact != "True", "\(typed) was found true") }
    card("1/(1/0)", "Undefined", "It is divided by zero.")
    // What is only too large to be held is another matter, and the cotangent, kept as 1/tan, is 0 at 90°.
    card("1/3^700", "Too small")
    for (typed, value) in [("cot(90°)", "= 0"), ("cot(pi/2)", "= 0"), ("cos(90°)/sin(90°)", "= 0"), ("1/tan(90°)", "= 0"), ("atan(3^700)", "= π/2")] { workingCheck(Solver.solve(typed)?.exact == value, "\(typed) gave \(Solver.solve(typed)?.exact ?? "nil"), not \(value)") }
    let over = Expr.op("/", .num(1), .unknown)
    workingCheck(Expr.op("/", .num(1), over).eval(0).isNaN && Expr.op("+", over, .num(1)).eval(0).isInfinite && Expr.op("/", .num(1), over).eval(2) == 2, "1/(1/x) has no value at 0, and 1/x + 1 is to keep its asymptote there")
    for (typed, wanted) in [("cot(pi/2)", "= 0"), ("cot(90°)", "= 0"), ("cot(pi/4)", "= 1"), ("tan(pi)", "= 0"), ("tan(1.57)", "≈ 1255.77"), ("sin(pi/6)", "= 1/2"), ("tan(1.571)", "≈ −4909.83")] { workingCheck(Solver.solve(typed)?.exact == wanted, "\(typed) is \(Solver.solve(typed)?.exact ?? "nil")") }

    // A complex number on the plane, or the one whose modulus, argument or part is asked for; a real one has no such picture.
    let both = "The modulus is the distance from the origin, √(3² + 4²) = 5. The argument is the angle from the positive real axis, 0.927295 rad, or 53.1301°."
    for (typed, wanted) in [
        ("3+4i", both), ("z = 3+4i", both),
        ("|3+4i|", "The modulus is the distance from the origin, √(3² + 4²) = 5."), ("modulus(3+4i)", "The modulus is the distance from the origin, √(3² + 4²) = 5."), ("mod(3+4i)", "The modulus is the distance from the origin, √(3² + 4²) = 5."),
        ("arg(1+i)", "The argument is the angle from the positive real axis, π/4 rad, or 45°."), ("argument(-1-i)", "The argument is the angle from the positive real axis, −3π/4 rad, or −135°."),
        ("Re(3-4i)", "The real part is the horizontal coordinate, 3."), ("Im(3-4i)", "The imaginary part is the vertical coordinate, −4."),
        ("conj(3+4i)", "The conjugate of 3 + 4i is 3 − 4i, its reflection in the real axis. The modulus is unchanged, and the argument changes sign."),
        ("(1+2i)(3-i)", "The modulus is the distance from the origin, √(5² + 5²) = 5√2. The argument is the angle from the positive real axis, π/4 rad, or 45°."),
        ("5i", "The modulus is the distance from the origin, 5. The argument is the angle from the positive real axis, π/2 rad, or 90°.")] {
        let d = Solver.details(typed)
        workingCheck(d?.argand?.caption == wanted, "\(typed) has on its plane: \(d?.argand?.caption ?? "none")")
    }
    for (typed, wanted) in [("modulus(3+4i)", "= 5"), ("argument(1+i)", "= π/4"), ("Re(3-4i)", "= 3"), ("Im(3-4i)", "= −4"), ("mod(7,3)", "= 1"), ("z = 3+4i", "= 3 + 4i")] { workingCheck(Solver.solve(typed)?.exact == wanted, "\(typed) is \(Solver.solve(typed)?.exact ?? "nil")") }
    for typed in ["(1+i)^8", "3+4", "abs(-3)", "i^2"] { workingCheck(Solver.details(typed)?.argand == nil, "\(typed) is on the complex plane") }

    // An expression in x and y completes its squares; one in x alone does when it is told to, and is factorised otherwise.
    card("3x^2+14x+8+3y^2", "= 3(x + 7/3)² + 3y² − 25/3", "Minimum value: −25/3 at (−7/3, 0)")
    card("x^2+y^2-4x+6y", "= (x − 2)² + (y + 3)² − 13", "Minimum value: −13 at (2, −3)")
    card("-2x^2+8x-y^2+1", "= −2(x − 2)² − y² + 9", "Maximum value: 9 at (2, 0)")
    card("x^2-y^2+2x", "= (x + 1)² − y² − 1", "Completed square")
    card("complete the square x^2+6x+5", "= (x + 3)² − 4", "Minimum value: −4 at x = −3")
    card("completing the square of 2x^2-5x+1", "= 2(x − 5/4)² − 17/8", "Minimum value: −17/8 at x = 5/4")
    card("x^2+6x+5", "= (x + 5)(x + 1)", "Factorised")
    workingCheck(Solver.details("3x^2+14x+8+3y^2")?.note == "Set equal to 0, this is a circle with centre (−7/3, 0) and radius 5/3." && Solver.details("3x^2+14x+8+3y^2")?.graph != nil, "the circle is not said")
    for typed in ["x^2+xy+y^2", "x^2+y^2", "2x+3y", "complete the square x^3+x"] { workingCheck(Solver.solve(typed)?.approx?.contains("value:") != true && Solver.solve(typed)?.approx != "Completed square", "\(typed) has no square to complete") }
    for (a, b, c, d, e) in [(3, 14, 8, 3, 0), (1, -4, 0, 1, 6), (-2, 8, 1, -1, 0), (5, 3, -7, 2, -9), (1, 7, 2, -4, 5), (-3, -11, 6, 7, 1), (6, 1, 0, 1, 0), (9, -12, 4, 4, 20)] {
        // As it is typed: neither 1x² nor 0y.
        let typed = [(a, "x^2"), (b, "x"), (c, ""), (d, "y^2"), (e, "y")].filter { $0.0 != 0 }.map { k, m in (abs(k) == 1 && !m.isEmpty ? (k < 0 ? "-" : "") : "\(k)") + m }.joined(separator: "+").replacingOccurrences(of: "+-", with: "-")
        let copied = Solver.copy(typed) ?? ""
        for (x, y) in [(1.3, -0.7), (-2.1, 3.4)] {
            let made = "(" + copied.replacingOccurrences(of: "x", with: "(\(x))").replacingOccurrences(of: "y", with: "(\(y))") + ")*1", want = Double(a) * x * x + Double(b) * x + Double(c) + Double(d) * y * y + Double(e) * y
            workingCheck(copied.contains(")²") && Solver.values(made).first.map { abs($0 - want) < 1e-9 } == true, "\(typed) was made \(copied), which is not equal to it: \(Solver.values(made)), \(want)")
        }
    }

    // Versions in their order, and only of figures; a release only with a file and its digest.
    for (a, b) in [("1.3.0", "1.4.0"), ("1.9.9", "1.10.0"), ("v1.4", "1.4.1"), ("0.9", "1.0")] { workingCheck(Version(a)! < Version(b)! && !(Version(b)! < Version(a)!), "\(a) is not before \(b)") }
    workingCheck(Version("v1.4.0") == Version("1.4") && ["", "1", "1.x", "1..2", "latest", "1.2.3.4.5", "1.2-beta", "-1.2"].allSatisfy { Version($0) == nil }, "what is no version was read as one")
    func release(_ change: (inout [String: Any], inout [String: Any]) -> Void) -> Release? {
        var asset: [String: Any] = ["name": "a.zip", "size": 5, "digest": "sha256:" + String(repeating: "AB", count: 32), "browser_download_url": "https://github.com/a.zip"]
        var all: [String: Any] = ["tag_name": "v1.4.0", "html_url": "https://github.com/a", "draft": false, "prerelease": false, "body": "What it is.\r\n\r\n**Fixed**\r\n- One.\r\n- Two.\r\n\r\nThe download is large."]
        change(&all, &asset)
        if all["assets"] == nil { all["assets"] = [asset] }
        return (try? JSONSerialization.data(withJSONObject: all)).flatMap(Release.init)
    }
    workingCheck(release { _, _ in }.map { $0.version == Version("1.4.0")! && $0.digest == String(repeating: "ab", count: 32) && $0.notes == ["**Fixed**", "- One.", "- Two."] } == true, "a release was not read")
    workingCheck(release { a, _ in a["draft"] = true } == nil && release { a, _ in a["prerelease"] = true } == nil && release { a, _ in a["tag_name"] = "nightly" } == nil && release { a, _ in a["assets"] = [Any]() } == nil
                 && release { _, b in b["digest"] = NSNull() } == nil && release { _, b in b["digest"] = "md5:00" } == nil && release { _, b in b["name"] = "a.dmg" } == nil && Release(Data("no".utf8)) == nil, "what cannot be installed was taken for a release")

    // The time in astronomy is the city's own.
    AstronomyEngine.synchronous = true
    defer { AstronomyEngine.synchronous = false }
    for time in ["now", "8pm", "tomorrow 8:30pm", "20:00"] {
        workingCheck(Solver.details("@ sky_map(taipei, \(time))")?.diagram != nil, "sky_map did not take \(time)")
    }
    let times = Completion.list("@ sky_map(taipei, ", in: Astronomy.catalogue)?.items.map(\.title) ?? []
    workingCheck(times.first == "now" && times.contains("today 9pm"), "now was not offered: \(times)")
}
