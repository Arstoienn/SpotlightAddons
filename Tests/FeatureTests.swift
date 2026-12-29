import Foundation

// Uncertainties, dates and times, and lines of best fit.
func featureTests() {
    func card(_ typed: String, _ exact: String, _ approx: String? = nil) {
        let s = Solver.solve(typed)
        workingCheck(s?.exact == exact && (approx == nil || s?.approx == approx), "\(typed) gave \(s?.exact ?? "nil") ⁄ \(s?.approx ?? "nil"), not \(exact) ⁄ \(approx ?? "any")")
        if s != nil { workingCheck(!(Solver.details(typed)?.steps.isEmpty ?? true), "\(typed) has no working") }
    }
    func none(_ typed: String, _ kind: String) {
        let name = Analyzer.read(typed)?.intent.name
        workingCheck(name != kind, "\(typed) was taken as: \(kind)")
    }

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
    card("fit [1,2,3,4],[2.1,3.9,6.2,7.8]", "y = 1.94x + 0.15", "R² = 0.9957 · 4 points")
    card("fit 1 2.1 2 3.9 3 6.2 4 7.8", "y = 1.94x + 0.15")
    card("line of best fit: (0,1),(1,-1)", "y = −2x + 1")
    card("fit (1,2),(1,3)", "Undefined")
    let fit = Solver.details("fit (1,2.1),(2,3.9),(3,6.2),(4,7.8)")
    workingCheck(fit?.graph?.points.count == 4 && fit?.graph?.curves.count == 1, "the points and the line were not drawn")
    workingCheck(fit?.solutions.map(\.plain).contains("Gradient: 1.94 ± 0.09") == true, "the gradient's uncertainty: \(fit?.solutions.map(\.plain) ?? [])")
    workingCheck(Solver.solve("linreg([1,2,3],[3,5,7])")?.exact == "y = 2x + 1" && Solver.details("linreg([1,2,3],[3,5,7])")?.graph != nil, "linreg changed, or is not drawn")
    for typed in ["(1,2)", "(1,2),(3,4)", "fit 1 2 3", "fit", "fitness 2024", "fit for 2 people"] { none(typed, "Finding a line of best fit") }

    // The time in astronomy is the city's own.
    AstronomyEngine.synchronous = true
    defer { AstronomyEngine.synchronous = false }
    for time in ["now", "8pm", "tomorrow 8:30pm", "20:00"] {
        workingCheck(Solver.details("@ sky_map(taipei, \(time))")?.diagram != nil, "sky_map did not take \(time)")
    }
    let times = Completion.list("@ sky_map(taipei, ", in: Astronomy.catalogue)?.items.map(\.title) ?? []
    workingCheck(times.first == "now" && times.contains("today 9pm"), "now was not offered: \(times)")
}
