import Foundation

// Dates counted between and added to, and the time in one place told in another. Only for what is
// plainly asked, days until 2027-05-01, today + 90 days, 3pm London in Taipei: a date by itself is
// left alone, as a file's name or a day looked for is no question.
struct Moment {
    var asked: Math
    var solution: Solution
    var steps: [Step]
    var copyText: String
    var value: Double? = nil
    var note: String? = nil

    var details: Details {
        Details(name: "", equation: asked, steps: steps, solutions: [t(solution.exact)], note: note, f: { _ in .nan }, roots: [])
    }

    // The clock and where it is, which the tests fix.
    static var now: () -> Date = { Date() }
    static var zone: () -> TimeZone = { .current }

    static func parse(_ typed: String) -> Moment? {
        guard typed.count <= 90, typed.contains(where: \.isLetter) || typed.contains(where: \.isNumber) else { return nil }
        var text = typed.lowercased().replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ?."))
        text = text.replacingOccurrences(of: "^(?:how many|what is|what's|what was|when is) ", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "^(day|week|month|year)s? (?:are there |is it |left )", with: "$1s ", options: .regularExpression)
        return counting(text) ?? adding(text) ?? weekday(text) ?? clock(text)
    }

    // MARK: - Days

    // Days are worked with at noon, Greenwich, where none is lost or doubled as the clocks change.
    private static let days: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        c.locale = Locale(identifier: "en_GB")
        return c
    }()

    private static func day(_ y: Int, _ m: Int, _ d: Int) -> Date? {
        guard (1...9999).contains(y), (1...12).contains(m), (1...31).contains(d),
              let date = days.date(from: DateComponents(year: y, month: m, day: d, hour: 12)) else { return nil }
        return days.component(.day, from: date) == d ? date : nil   // no 31 April
    }

    private static func today() -> Date {
        var here = Calendar(identifier: .gregorian)
        here.timeZone = zone()
        let c = here.dateComponents([.year, .month, .day], from: now())
        return day(c.year!, c.month!, c.day!)!
    }

    private static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
    private static func month(_ s: String) -> Int? {
        s.count >= 3 ? months.firstIndex { $0 == s || $0.prefix(3) == s || s == "sept" && $0 == "september" }.map { $0 + 1 } : nil
    }

    private static func groups(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: "^" + pattern + "$"),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    private enum Year { case this, next, last }   // the year of a date given without one

    private static func date(_ s: String, _ year: Year = .this) -> Date? {
        let s = s.trimmingCharacters(in: .whitespaces), today = today()
        func yearless(_ m: Int, _ d: Int) -> Date? {
            let y = days.component(.year, from: today)
            let tried = year == .this ? [y] : year == .next ? Array(y...(y + 8)) : Array(((y - 8)...y).reversed())
            return tried.lazy.compactMap { day($0, m, d) }.first { year == .this || (year == .next ? $0 >= today : $0 <= today) }
        }
        switch s {
        case "today", "now": return today
        case "tomorrow": return days.date(byAdding: .day, value: 1, to: today)
        case "yesterday": return days.date(byAdding: .day, value: -1, to: today)
        case "christmas", "christmas day", "xmas": return yearless(12, 25)
        case "new year", "new years", "new year's", "new year's day", "new years day": return yearless(1, 1)
        default: break
        }
        if let g = groups("([0-9]{4})[-/]([0-9]{1,2})[-/]([0-9]{1,2})", s) { return day(Int(g[0])!, Int(g[1])!, Int(g[2])!) }
        if let g = groups("([0-9]{1,2})(?:st|nd|rd|th)? (?:of )?([a-z]+),?(?: ([0-9]{4}))?", s), let m = month(g[1]) {
            return g[2].isEmpty ? yearless(m, Int(g[0])!) : day(Int(g[2])!, m, Int(g[0])!)
        }
        if let g = groups("([a-z]+) ([0-9]{1,2})(?:st|nd|rd|th)?,?(?: ([0-9]{4}))?", s), let m = month(g[0]) {
            return g[2].isEmpty ? yearless(m, Int(g[1])!) : day(Int(g[2])!, m, Int(g[1])!)
        }
        return nil
    }

    private static func format(_ date: Date, _ pattern: String, _ zone: TimeZone = TimeZone(secondsFromGMT: 0)!) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone
        f.dateFormat = pattern
        return f.string(from: date)
    }
    private static func long(_ date: Date) -> String { format(date, "d MMMM yyyy") }
    private static func full(_ date: Date) -> String { format(date, "EEEE d MMMM yyyy") }
    private static func count(_ n: Int, _ unit: String) -> String { "\(n) \(unit)\(abs(n) == 1 ? "" : "s")" }

    private static func counting(_ text: String) -> Moment? {
        let units = "(days?|weeks?|months?|years?|how long|time)"
        if let g = groups("\(units) (?:until|till|to|before) (.+)", text), let end = date(g[1], .next) { return between(today(), end, g[0]) }
        if let g = groups("\(units) since (.+)", text), let start = date(g[1], .last) { return between(start, today(), g[0]) }
        if let g = groups("\(units) (?:between|from) (.+?) (?:and|to|until) (.+)", text), let a = date(g[1]), let b = date(g[2]) { return between(a, b, g[0]) }
        // One date taken from another, both written in full.
        if let g = groups("([0-9]{4}[-/][0-9]{1,2}[-/][0-9]{1,2}) ?(?:-|to) ?([0-9]{4}[-/][0-9]{1,2}[-/][0-9]{1,2})", text), let a = date(g[0]), let b = date(g[1]) {
            return between(min(a, b), max(a, b), "days")
        }
        return nil
    }

    private static func between(_ start: Date, _ end: Date, _ asked: String) -> Moment? {
        let n = days.dateComponents([.day], from: start, to: end).day!
        let (a, b) = n < 0 ? (end, start) : (start, end), size = abs(n)
        let parts = days.dateComponents([.year, .month, .day], from: a, to: b)
        let whole = [(parts.year!, "year"), (parts.month!, "month"), (parts.day!, "day")].filter { $0.0 != 0 }.map { count($0.0, $0.1) }
        let calendar = whole.isEmpty ? "0 days" : whole.joined(separator: ", ")
        let weeks = size % 7 == 0 ? count(size / 7, "week") : size < 7 ? count(size, "day") : "\(count(size / 7, "week")), \(count(size % 7, "day"))"
        let exact: String, other: String
        if asked.hasPrefix("week") { (exact, other) = (weeks, count(size, "day")) }
        else if asked.hasPrefix("month") || asked.hasPrefix("year") { (exact, other) = (calendar, count(size, "day")) }
        else { (exact, other) = (count(size, "day"), size >= 60 ? calendar : weeks) }

        var steps: [Step] = []
        let first = days.dateComponents([.year, .month, .day], from: a), last = days.dateComponents([.year, .month, .day], from: b)
        let span = (last.year! - first.year!) * 12 + last.month! - first.month!
        if span == 0 {
            steps.append(Step(label: "Subtracting within the month", math: t("\(last.day!) − \(first.day!) = \(size)")))
        } else if span <= 12 {
            // The rest of the first month, each whole one, and as far as the date in the last.
            var each: [(String, Int)] = []
            for k in 0...span {
                let month = days.date(byAdding: .month, value: k, to: day(first.year!, first.month!, 1)!)!
                let length = days.range(of: .day, in: .month, for: month)!.count
                each.append((format(month, "MMMM"), k == 0 ? length - first.day! : k == span ? last.day! : length))
            }
            steps.append(Step(label: "Counting the days in each month", math: t(each.map { "\($0.0) \($0.1)" }.joined(separator: ",  ")),
                              note: "\(each[0].0) has \(each[0].1) left after the \(first.day!)\(ordinal(first.day!))."))
            steps.append(Step(label: "Adding", math: t(each.map { String($0.1) }.joined(separator: " + ") + " = \(size)")))
        } else {
            steps.append(Step(label: "Counting in years, months and days", math: t(calendar)))
        }
        if asked.hasPrefix("week") { steps.append(Step(label: "Dividing by 7", math: t("\(size) ÷ 7 = \(weeks)"))) }
        return Moment(asked: t("\(full(a))  →  \(full(b))"), solution: Solution(exact: exact, approx: other == exact ? nil : other), steps: steps,
                      copyText: asked.hasPrefix("week") || asked.hasPrefix("month") || asked.hasPrefix("year") ? exact : String(size), value: Double(size),
                      note: (n < 0 ? "The second date is before the first. " : "") + "The first day is not counted, and the last is.")
    }

    private static func ordinal(_ n: Int) -> String {
        (11...13).contains(n % 100) ? "th" : n % 10 == 1 ? "st" : n % 10 == 2 ? "nd" : n % 10 == 3 ? "rd" : "th"
    }

    private static func adding(_ text: String) -> Moment? {
        let amount = "([0-9]{1,6}) (days?|weeks?|fortnights?|months?|years?)"
        func moved(_ start: Date, _ n: String, _ unit: String, back: Bool) -> Moment? {
            guard var k = Int(n) else { return nil }
            if back { k = -k }
            let part: Calendar.Component = unit.hasPrefix("month") ? .month : unit.hasPrefix("year") ? .year : .day
            let by = unit.hasPrefix("week") ? 7 * k : unit.hasPrefix("fortnight") ? 14 * k : k
            guard let end = days.date(byAdding: part, value: by, to: start), (1...9999).contains(days.component(.year, from: end)) else { return nil }
            let name = unit.hasSuffix("s") ? String(unit.dropLast()) : unit
            var steps: [Step] = []
            if part == .day, by != k { steps.append(Step(label: "Changing to days", math: t("\(abs(k)) × \(abs(by / k)) = \(count(abs(by), "day"))"))) }
            steps.append(Step(label: back ? "Counting back" : "Counting on", math: t("\(long(start)) \(back ? "−" : "+") \(part == .day ? count(abs(by), "day") : count(abs(k), name)) = \(long(end))")))
            let short = part != .day && days.component(.day, from: end) != days.component(.day, from: start)
            let away = days.dateComponents([.day], from: today(), to: end).day!
            return Moment(asked: t("\(full(start)) \(back ? "−" : "+") \(count(abs(k), name))"),
                          solution: Solution(exact: full(end), approx: away == 0 ? "Today" : away > 0 ? "\(count(away, "day")) from today" : "\(count(-away, "day")) ago"),
                          steps: steps, copyText: format(end, "yyyy-MM-dd"),
                          note: short ? "The month has no \(days.component(.day, from: start))\(ordinal(days.component(.day, from: start))), so its last day is taken." : nil)
        }
        if let g = groups("(.+?) ?([-+]) ?\(amount)", text), let start = date(g[0]) { return moved(start, g[2], g[3], back: g[1] == "-") }
        if let g = groups("\(amount) (after|from|before) (.+)", text), let start = date(g[3]) { return moved(start, g[0], g[1], back: g[2] == "before") }
        if let g = groups("\(amount) ago", text) { return moved(today(), g[0], g[1], back: true) }
        return nil
    }

    private static func weekday(_ text: String) -> Moment? {
        guard let g = groups("(?:what )?(?:day of the week|week ?day|day) (?:is |was |will be |of |on |for )?(.+)", text), let asked = date(g[0]) else { return nil }
        let away = days.dateComponents([.day], from: today(), to: asked).day!
        let rest = ((away % 7) + 7) % 7
        return Moment(asked: t(long(asked)), solution: Solution(exact: format(asked, "EEEE"), approx: long(asked)),
                      steps: [Step(label: "Counting from today", math: t("\(abs(away)) = 7 × \(abs(away) / 7) + \(abs(away) % 7)"),
                                   note: "Today is \(format(today(), "EEEE")), and \(long(asked)) is \(count(abs(away), "day")) \(away < 0 ? "ago" : "away"): whole weeks change nothing, which leaves \(rest == 0 ? "the same day" : "\(count(abs(away) % 7, "day")) \(away < 0 ? "back" : "on")").")],
                      copyText: format(asked, "EEEE"))
    }

    // MARK: - The time elsewhere

    // A city, a country with one time, a zone by its letters, or here.
    private static func place(_ s: String) -> (name: String, zone: TimeZone)? {
        let s = s.trimmingCharacters(in: .whitespaces)
        if ["here", "local", "local time", "my time"].contains(s) { return ("here", zone()) }
        let letters = ["utc": "UTC", "gmt": "UTC", "bst": "Europe/London", "cet": "Europe/Paris", "est": "America/New_York", "edt": "America/New_York", "et": "America/New_York",
                       "pst": "America/Los_Angeles", "pdt": "America/Los_Angeles", "pt": "America/Los_Angeles", "jst": "Asia/Tokyo", "kst": "Asia/Seoul",
                       "hkt": "Asia/Hong_Kong", "sgt": "Asia/Singapore", "ist": "Asia/Kolkata", "aest": "Australia/Sydney"]
        if let id = letters[s], let z = TimeZone(identifier: id) { return (s.uppercased(), z) }
        let places = AstronomyEngine.places
        if let p = places.first(where: { $0.name.lowercased() == s || $0.keys.contains(s) }), let z = TimeZone(identifier: p.zone) { return (p.name, z) }
        let country = places.filter { $0.country.lowercased() == s || s == "uk" && $0.country == "United Kingdom" }
        if let p = country.first, country.allSatisfy({ $0.zone == p.zone }), let z = TimeZone(identifier: p.zone) { return (p.country, z) }
        return nil
    }

    private static func hour(_ s: String) -> (Int, Int)? {
        if s == "noon" { return (12, 0) }
        if s == "midnight" { return (0, 0) }
        guard let g = groups("([0-9]{1,2})(?::([0-9]{2}))? ?(am|pm)?", s), !(g[1].isEmpty && g[2].isEmpty), var h = Int(g[0]) else { return nil }
        let m = Int(g[1]) ?? 0
        guard m < 60, g[2].isEmpty ? h < 24 : (1...12).contains(h) else { return nil }
        if g[2] == "pm", h < 12 { h += 12 } else if g[2] == "am", h == 12 { h = 0 }
        return (h, m)
    }

    private static func offset(_ zone: TimeZone, _ at: Date) -> String {
        let s = zone.secondsFromGMT(for: at), m = abs(s) / 60
        return "UTC" + (s == 0 ? "" : (s < 0 ? "−" : "+") + "\(m / 60)" + (m % 60 == 0 ? "" : String(format: ":%02d", m % 60)))
    }

    private static func clock(_ text: String) -> Moment? {
        let time = "(now|noon|midnight|[0-9]{1,2}(?::[0-9]{2})? ?(?:am|pm)|[0-9]{1,2}:[0-9]{2})"
        if let g = groups("(?:time|current time|time is it|time now|now) in (.+)", text) ?? groups("(.+) time(?: now)?", text), let there = place(g[0]), there.name != "here" {
            return told(now(), from: ("here", zone()), to: there, current: true)
        }
        var text = text, on = Date?.none
        if let g = groups("(.+) (?:on )?(\\S+)", text), ["tomorrow", "yesterday", "today"].contains(g[1]) { text = g[0]; on = date(g[1]) }
        else if let g = groups("(.+) on (.+)", text), let d = date(g[1]) { text = g[0]; on = d }
        guard let g = groups("\(time) (?:in )?(.+)", text) else { return nil }
        // 3pm London in Taipei; 3pm in Tokyo is what that is here.
        var pair: ((name: String, zone: TimeZone), (name: String, zone: TimeZone))?
        for word in [" in ", " to "] where pair == nil {
            let sides = g[1].components(separatedBy: word)
            if sides.count == 2, let a = place(sides[0]), let b = place(sides[1]) { pair = (a, b) }
        }
        if pair == nil, let a = place(g[1]), a.name != "here" { pair = (a, ("here", zone())) }
        guard let (from, to) = pair else { return nil }
        if g[0] == "now" { return told(now(), from: from, to: to, current: true) }
        guard let (h, m) = hour(g[0]) else { return nil }
        var there = Calendar(identifier: .gregorian)
        there.timeZone = from.zone
        // On the day given, or today as it is in the place the time is given for.
        var c = on.map { days.dateComponents([.year, .month, .day], from: $0) } ?? there.dateComponents([.year, .month, .day], from: now())
        c.hour = h; c.minute = m
        guard let at = there.date(from: c), there.component(.hour, from: at) == h else { return nil }
        return told(at, from: from, to: to, current: false)
    }

    private static func told(_ at: Date, from: (name: String, zone: TimeZone), to: (name: String, zone: TimeZone), current: Bool) -> Moment {
        func time(_ z: TimeZone) -> String { format(at, "HH:mm", z) }
        func date(_ z: TimeZone) -> String { format(at, "EEEE d MMMM", z) }
        func named(_ p: (name: String, zone: TimeZone)) -> String { p.name == "here" ? "here" : "in \(p.name)" }
        let utc = TimeZone(secondsFromGMT: 0)!
        let ahead = to.zone.secondsFromGMT(for: at) - from.zone.secondsFromGMT(for: at), m = abs(ahead) / 60
        let gap = (m / 60 > 0 ? count(m / 60, "hour") : "") + (m % 60 > 0 ? (m >= 60 ? " " : "") + count(m % 60, "minute") : "")
        let relation = ahead == 0 ? "The same time as \(named(from))" : "\(gap) \(ahead > 0 ? "ahead of" : "behind") \(from.name)"
        return Moment(asked: t("\(time(from.zone)) \(named(from)), \(date(from.zone))"),
                      solution: Solution(exact: "\(time(to.zone)) \(named(to))", approx: "\(date(to.zone)) · \(relation)"),
                      steps: [Step(label: "Changing to UTC", math: t("\(time(from.zone)) \(offset(from.zone, at)) = \(time(utc)) UTC")),
                              Step(label: "Changing to the time \(named(to))", math: t("\(time(utc)) UTC = \(time(to.zone)) \(offset(to.zone, at))"))],
                      copyText: time(to.zone), note: current ? "The time when this was typed." : "Summer time is allowed for on that date.")
    }
}
