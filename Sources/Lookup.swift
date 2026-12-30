import Foundation

// What is looked up and not worked out: text in base 64 and out of it, a time as a computer counts it, what a
// character is, and this Mac's address on the network. Only for what is plainly asked, as a word by itself or
// a long number is as likely something to search for.
struct Lookup {
    var asked: String
    var symbol: String
    var solution: Solution
    var steps: [Step] = []
    var lines: [String]             // all of it, in the panel
    var title: String? = nil
    var whole: String? = nil        // what any of those lines copies, where they are one thing on several
    var copyText: String? = nil
    var note: String? = nil
    var verbatim = false            // a command, set on the card as one
    var sheets: [Sheet] = []
    var draft: CommandDraft? = nil

    var details: Details {
        var d = Details(name: "", equation: t(asked), steps: steps, solutions: lines.map { t($0) }, note: note, f: { _ in .nan }, roots: [])
        d.title = title
        d.whole = whole
        d.sheets = sheets
        d.draft = draft
        return d
    }

    static func parse(_ typed: String) -> Lookup? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 1000 else { return nil }
        return Brew.parse(typed) ?? base64(text) ?? unixTime(text) ?? character(text) ?? address(text) ?? Activity.lookup(typed) ?? Country.parse(typed)?.lookup(Moment.now())
    }

    private static func groups(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: "^(?:" + pattern + ")$", options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
    // Out of its quotation marks, if it is in them.
    private static func unquoted(_ s: String) -> String {
        for (a, b) in [("\"", "\""), ("'", "'"), ("“", "”"), ("‘", "’")] where s.count >= 2 && s.hasPrefix(a) && s.hasSuffix(b) { return String(s.dropFirst().dropLast()) }
        return s
    }
    // The start of what is too long for the card.
    private static func start(_ s: String) -> String {
        let line = s.replacingOccurrences(of: "\n", with: " ")
        return line.count <= 32 ? line : line.prefix(28) + "…"
    }
    private static func chunks(_ s: String, _ n: Int) -> [String] {
        let c = Array(s)
        return c.isEmpty ? [] : stride(from: 0, to: c.count, by: n).map { String(c[$0..<min($0 + n, c.count)]) }
    }
    private static func hex(_ bytes: some Collection<UInt8>, most: Int = 16) -> String {
        bytes.prefix(most).map { String(format: "%02X", $0) }.joined(separator: " ") + (bytes.count > most ? " …" : "")
    }
    private static func bits(_ v: Int, _ n: Int) -> String { let b = String(v, radix: 2); return String(repeating: "0", count: max(0, n - b.count)) + b }
    private static func count(_ n: Int, _ one: String) -> String { "\(n) \(one)\(n == 1 ? "" : "s")" }

    // MARK: Base 64

    private static func base64(_ text: String) -> Lookup? {
        // Out of it: unbase64(aGVsbG8=), base64 decode aGVsbG8=, aGVsbG8= from base64.
        if let g = groups("(?:unbase64|base64[ -]?decode|decode[ -]?base64|debase64)\\s*\\((.*)\\)", text) ?? groups("(?:unbase64|base64[ -]?decode|decode[ -]?base64)\\s+(\\S+)", text)
            ?? groups("(\\S+)\\s+(?:from|decode(?:d)?)\\s+base ?64", text) { return decoded(unquoted(g[0].trimmingCharacters(in: .whitespaces))) }
        // Into it: base64(hello), base64 hello, hello to base64.
        if let g = groups("(?:base64|base64[ -]?encode)\\s*\\((.*)\\)", text) ?? groups("(.+?)\\s+(?:to|in|as)\\s+base ?64", text) { return encoded(unquoted(g[0].trimmingCharacters(in: .whitespaces))) }
        if let g = groups("base64(?:[ -]?encode)?\\s+(.+)", text), groups("(?:en|de)cod(?:e|er|ing)\\b.*|online.*|string|image|to .*", g[0]) == nil { return encoded(unquoted(g[0])) }
        return nil
    }

    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

    private static func encoded(_ message: String) -> Lookup? {
        let bytes = Array(message.utf8), out = Data(bytes).base64EncodedString()
        guard !bytes.isEmpty else { return nil }
        var steps = [Step(label: "Encoding the text as UTF-8", math: t(hex(bytes)), note: "\(count(bytes.count, "byte")), written here in hexadecimal.")]
        // The first three bytes, as four sixes.
        let three = Array(bytes.prefix(3)), joined = three.map { bits(Int($0), 8) }.joined(), padded = joined + String(repeating: "0", count: (6 - joined.count % 6) % 6)
        let sixes = chunks(padded, 6)
        steps.append(Step(label: "Dividing the bits into groups of six", math: t(sixes.joined(separator: " ") + (bytes.count > 3 ? " …" : "")), note: "Three bytes are 24 bits, and so four groups; a last group that falls short is filled with zeros."))
        steps.append(Step(label: "Writing each group as a character", math: t(sixes.map { "\(Int($0, radix: 2)!) → \(letters[Int($0, radix: 2)!])" }.joined(separator: ",  ") + (bytes.count > 3 ? ", …" : "")),
                          note: "0 to 25 are A to Z, 26 to 51 a to z, 52 to 61 the digits, 62 is + and 63 is /." + (out.hasSuffix("=") ? " Each = at the end stands for a byte that was wanting to make three." : "")))
        return Lookup(asked: "base64(\"\(start(message))\")", symbol: "textformat", solution: Solution(exact: start(out), approx: "Base 64 of \(count(bytes.count, "byte"))"),
                      steps: steps, lines: chunks(out, 44), title: "Base 64", whole: out.count > 44 ? out : nil, copyText: out)
    }

    private static func decoded(_ given: String) -> Lookup? {
        let asked = "unbase64(\"\(start(given))\")"
        // As it is written in addresses, with - and _, and without its = or with them.
        var s = given.filter { !$0.isWhitespace }.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.hasSuffix("=") { s.removeLast() }
        guard !s.isEmpty else { return nil }
        guard s.allSatisfy({ letters.contains($0) }), s.count % 4 != 1, let data = Data(base64Encoded: s + String(repeating: "=", count: (4 - s.count % 4) % 4)) else {
            let odd = s.first { !letters.contains($0) }
            let why = odd.map { "“\($0)” is none of its 64 characters." } ?? "Four characters encode three bytes; a single remaining character encodes none."
            return Lookup(asked: asked, symbol: "textformat", solution: Solution(exact: "Not base 64", approx: why), steps: [Step(label: "Identifying the error", math: nil, note: why)], lines: ["Not base 64"])
        }
        let bytes = Array(data), sixes = s.prefix(4).map { bits(letters.firstIndex(of: $0)!, 6) }
        var steps = [Step(label: "Reading each character as six bits", math: t(sixes.joined(separator: " ") + (s.count > 4 ? " …" : "")), note: "A to Z are 0 to 25, a to z 26 to 51, the digits 52 to 61, + is 62 and / is 63."),
                     Step(label: "Dividing the bits into bytes", math: t(hex(bytes)), note: "\(count(bytes.count, "byte")), written here in hexadecimal.")]
        let readable = String(data: data, encoding: .utf8).flatMap { text in text.unicodeScalars.contains { $0.value < 32 && ![9, 10, 13].contains($0.value) } ? nil : text }
        guard let text = readable else {
            let whole = bytes.map { String(format: "%02x", $0) }.joined()
            steps.append(Step(label: "Reading the bytes as UTF-8", math: nil, note: "The bytes are not valid text and are given in hexadecimal."))
            return Lookup(asked: asked, symbol: "textformat", solution: Solution(exact: start(whole), approx: "\(count(bytes.count, "byte")) that are not text, in hexadecimal"), steps: steps,
                          lines: chunks(whole, 40), title: "Bytes", whole: whole.count > 40 ? whole : nil, copyText: whole)
        }
        steps.append(Step(label: "Reading the bytes as UTF-8", math: t(start(text))))
        let rows = text.components(separatedBy: "\n").flatMap { $0.isEmpty ? [" "] : chunks($0, 48) }
        return Lookup(asked: asked, symbol: "textformat", solution: Solution(exact: start(text), approx: "\(count(bytes.count, "byte")) of text"), steps: steps,
                      lines: Array(rows.prefix(24)), title: "Text", whole: rows.count > 1 ? text : nil, copyText: text)
    }

    // MARK: Unix time

    private static func calendar(_ zone: TimeZone) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; c.locale = Locale(identifier: "en_GB"); return c }
    private static func written(_ date: Date, _ zone: TimeZone, _ format: String = "EEEE d MMMM yyyy, HH:mm:ss") -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB"); f.calendar = calendar(zone); f.timeZone = zone; f.dateFormat = format
        return f.string(from: date)
    }
    private static func offset(_ zone: TimeZone, _ date: Date) -> String {
        let s = zone.secondsFromGMT(for: date), m = abs(s) / 60
        return s == 0 ? "UTC" : "UTC" + (s < 0 ? "−" : "+") + "\(m / 60)" + (m % 60 == 0 ? "" : String(format: ":%02d", m % 60))
    }

    private static func unixTime(_ text: String) -> Lookup? {
        let zone = Moment.zone()
        // Now, or a day and a time, as seconds.
        if groups("(?:current\\s+)?(?:unix|epoch)(?:\\s*(?:time|timestamp|now))*|(?:now|today)\\s+(?:to|in|as)\\s+(?:unix|epoch)(?:\\s*(?:time|timestamp))?|(?:current\\s+)?timestamp(?:\\s+now)?", text) != nil { return seconds(Moment.now(), "now", zone) }
        let day = "([0-9]{4})-([0-9]{1,2})-([0-9]{1,2})(?:[ T]+([0-9]{1,2}):([0-9]{2})(?::([0-9]{2}))?)?\\s*(Z|UTC)?"
        if let g = groups(day + "\\s+(?:to|in|as)\\s+(?:unix|epoch|timestamp)(?:\\s*(?:time|timestamp))?", text) ?? groups("(?:unix|epoch|timestamp)(?:\\s*(?:time|timestamp))?\\s+(?:of\\s+)?" + day, text) {
            let n = g.prefix(6).map { Int($0) ?? 0 }, zone = g[6].isEmpty ? zone : TimeZone(secondsFromGMT: 0)!, calendar = calendar(zone)
            let c = DateComponents(year: n[0], month: n[1], day: n[2], hour: n[3], minute: n[4], second: n[5])
            guard let date = calendar.date(from: c), calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date) == c else { return nil }   // no 31 April, nor 25:00
            return seconds(date, written(date, zone, "d MMMM yyyy, HH:mm:ss"), zone)
        }
        guard let g = groups("(?:unix|epoch|timestamp)(?:\\s*(?:time|timestamp))?\\s*\\(?\\s*(-?[0-9]{1,17})(\\.[0-9]+)?\\s*\\)?", text)
                ?? groups("(-?[0-9]{1,17})(\\.[0-9]+)?\\s+(?:(?:unix|epoch)\\s+)?(?:to|as|in)\\s+(?:a\\s+)?(?:date|time|datetime|utc)", text), let n = Int(g[0]) else { return nil }
        // Thirteen figures are thousandths of a second, as JavaScript counts, and sixteen millionths.
        let size = String(abs(n)).count, (per, unit): (Int, String) = size >= 15 ? (1_000_000, "microseconds") : size >= 12 ? (1000, "milliseconds") : (1, "seconds")
        let whole = Int((Double(n) / Double(per)).rounded(.down)), date = Date(timeIntervalSince1970: TimeInterval(whole)), utc = TimeZone(secondsFromGMT: 0)!
        guard (-62_135_596_800...253_402_300_799).contains(whole) else { return nil }     // the years 1 to 9999
        var steps: [Step] = []
        if per > 1 { steps.append(Step(label: "Converting \(unit) to seconds", math: t("\(minus(n)) ÷ \(per) = \(minus(whole)) s"), note: "The number is too large to be in seconds, which would lie thousands of years in the future.")) }
        steps += split(whole, date)
        steps.append(Step(label: "Applying the offset of the time zone", math: t("\(offset(zone, date)): \(written(date, zone))"), note: zone.identifier == "GMT" ? nil : "Local time, \(zone.identifier.replacingOccurrences(of: "_", with: " ")), at that date."))
        let here = written(date, zone)
        return Lookup(asked: "Unix time \(minus(n))", symbol: "clock", solution: Solution(exact: written(date, zone, "d MMMM yyyy, HH:mm:ss"), approx: "\(written(date, zone, "EEEE")), \(offset(zone, date)); \(written(date, utc, "d MMMM, HH:mm:ss")) UTC"),
                      steps: steps, lines: ["\(here) (\(offset(zone, date)))", "\(written(date, utc)) (UTC)", written(date, utc, "yyyy-MM-dd'T'HH:mm:ss'Z'")], title: "Date and time", copyText: written(date, zone, "yyyy-MM-dd HH:mm:ss"))
    }

    // So many days since 1 January 1970, and what is left of a day.
    private static func split(_ whole: Int, _ date: Date) -> [Step] {
        let days = Int((Double(whole) / 86400).rounded(.down)), rest = whole - days * 86400, utc = TimeZone(secondsFromGMT: 0)!
        return [Step(label: "Dividing into days", math: t("\(minus(whole)) = \(minus(days)) × 86400 + \(rest)"), note: "A day has 86 400 seconds; leap seconds are not counted."),
                Step(label: "Counting the days from 1 January 1970", math: t(written(date, utc, "d MMMM yyyy")), note: "\(count(abs(days), "day")) \(days < 0 ? "before" : "after") it."),
                Step(label: "Writing the remainder as a time", math: t("\(rest) s = \(String(format: "%02d:%02d:%02d", rest / 3600, rest / 60 % 60, rest % 60)) UTC"))]
    }

    private static func seconds(_ date: Date, _ said: String, _ zone: TimeZone) -> Lookup {
        let whole = Int(date.timeIntervalSince1970.rounded(.down)), utc = TimeZone(secondsFromGMT: 0)!
        let days = Int((Double(whole) / 86400).rounded(.down)), rest = whole - days * 86400
        let steps = [Step(label: "Writing it in UTC", math: t(written(date, utc)), note: zone.secondsFromGMT(for: date) == 0 ? nil : "Local time: \(offset(zone, date))."),
                     Step(label: "Counting the days from 1 January 1970", math: t("\(minus(days)) × 86400 = \(minus(days * 86400)) s")),
                     Step(label: "Adding the seconds of the day", math: t("\(minus(days * 86400)) + \(rest) = \(minus(whole))"))]
        return Lookup(asked: "Unix time of \(said)", symbol: "clock", solution: Solution(exact: minus(whole), approx: "Seconds since 1 January 1970, UTC"), steps: steps,
                      lines: ["\(minus(whole)) s", "\(minus(whole * 1000)) ms"], title: "Unix time", copyText: String(whole))
    }

    // MARK: Characters

    private static func character(_ text: String) -> Lookup? {
        if let g = groups("(?:unicode\\s*\\(?\\s*)?(?:U\\+|\\\\u\\{|\\\\u|0x|&#x)([0-9A-F]{1,6})[};)]*", text), !text.lowercased().hasPrefix("0x"), text.lowercased().hasPrefix("u") || text.hasPrefix("\\") || text.hasPrefix("&") {
            guard let v = UInt32(g[0], radix: 16) else { return nil }
            guard let scalar = Unicode.Scalar(v) else {
                let why = v > 0x10FFFF ? "Code points end at U+10FFFF." : "U+D800 to U+DFFF are reserved for UTF-16 surrogate pairs and are not characters."
                return Lookup(asked: point(v), symbol: "character", solution: Solution(exact: "No character", approx: why), steps: [Step(label: "Identifying the reason", math: nil, note: why)], lines: ["No character"])
            }
            return described(String(scalar), point(v))
        }
        guard let g = groups("(?:unicode|code ?point)(?:\\s+(?:of|for))?\\s*\\((.+)\\)", text) ?? groups("(?:unicode|code ?point)(?:\\s+(?:of|for))?\\s+(.+)", text) else { return nil }
        // One character, or one that is made of several, as a family or a flag is.
        let s = unquoted(g[0].trimmingCharacters(in: .whitespaces))
        guard s.count == 1 else { return nil }
        return described(s, "unicode(\(s))")
    }

    private static func point(_ v: UInt32) -> String { "U+" + String(format: "%04X", v) }
    private static func name(_ s: Unicode.Scalar) -> String {
        s.properties.name ?? s.properties.nameAlias ?? ((0xE000...0xF8FF).contains(s.value) || s.value >= 0xF0000 ? "PRIVATE USE" : s.properties.generalCategory == .control ? "CONTROL CHARACTER" : "UNASSIGNED")
    }

    private static func described(_ s: String, _ asked: String) -> Lookup {
        let scalars = Array(s.unicodeScalars), first = scalars[0], utf8 = Array(s.utf8), utf16 = Array(s.utf16)
        let points = scalars.map { point($0.value) }.joined(separator: " ")
        let seen = !(first.properties.generalCategory == .control || first.properties.generalCategory == .unassigned || first.properties.generalCategory == .format || first.properties.isWhitespace && scalars.count == 1)
        var steps: [Step] = []
        if scalars.count == 1 {
            steps.append(Step(label: "Writing the code point in decimal", math: t("\(points) = \(first.value)")))
            if first.value < 0x80 {
                steps.append(Step(label: "Encoding it in UTF-8", math: t(hex(utf8)), note: "A code point below U+0080 is one byte, the same as in ASCII."))
            } else {
                steps.append(Step(label: "Dividing its bits for UTF-8", math: t(utf8.enumerated().map { i, b in i == 0 ? bits(Int(b), 8).prefix(utf8.count + 1) + "|" + bits(Int(b), 8).suffix(7 - utf8.count) : "10|" + bits(Int(b), 8).suffix(6) }.joined(separator: "  ")),
                                  note: "The first byte begins with as many ones as there are bytes, \(utf8.count), and each after it with 10; the bits of the code point follow the bars."))
                steps.append(Step(label: "Encoding it in UTF-8", math: t(hex(utf8))))
            }
            if first.value > 0xFFFF {
                let v = Int(first.value) - 0x10000
                steps.append(Step(label: "Encoding it in UTF-16", math: t("D800 + \(String(v >> 10, radix: 16, uppercase: true)) = \(String(format: "%04X", utf16[0])),  DC00 + \(String(v & 0x3FF, radix: 16, uppercase: true)) = \(String(format: "%04X", utf16[1]))"),
                                  note: "Beyond U+FFFF it takes a pair: 10000 is subtracted from it, and the upper and lower ten bits are assigned to one unit each."))
            }
        } else {
            steps.append(Step(label: "Identifying its code points", math: t(points), note: "One visible character, composed of \(scalars.count) code points: " + scalars.map { name($0).lowercased() }.joined(separator: ", ") + "."))
            steps.append(Step(label: "Encoding it in UTF-8", math: t(hex(utf8, most: 32))))
        }
        // As an app or a page would have it written.
        var lines = seen ? [s] : []
        lines += [points, "UTF-8: " + hex(utf8, most: 32), "UTF-16: " + utf16.map { String(format: "%04X", $0) }.joined(separator: " "), "HTML: " + scalars.map { "&#x" + String($0.value, radix: 16, uppercase: true) + ";" }.joined()]
        let called = scalars.count == 1 ? name(first) : "\(scalars.count) code points: " + scalars.filter { $0.value != 0x200D && !(0xFE00...0xFE0F).contains($0.value) }.map { name($0).lowercased() }.joined(separator: ", ")
        return Lookup(asked: asked, symbol: "character", solution: Solution(exact: seen ? (scalars.count == 1 && !asked.hasPrefix("U+") ? "\(s)  \(points)" : s) : called.prefix(1) + called.dropFirst().lowercased(),
                                                                            approx: seen ? called : points),
                      steps: steps, lines: lines, title: "Character", copyText: seen && asked.hasPrefix("U+") ? s : points)
    }

    // MARK: Addresses

    private static func address(_ text: String) -> Lookup? {
        if groups("(?:what(?:'s| is)\\s+)?(?:my\\s+)?(?:public|external|wan)\\s+ip(?:\\s*address)?\\??", text) != nil { return outside() }
        guard groups("(?:what(?:'s| is)\\s+)?(?:(?:my|current|local|private|lan)\\s+)*ip(?:\\s*address(?:es)?)?\\??", text) != nil else { return nil }
        return Addresses.interfaces().isEmpty ? Lookup(asked: "IP address", symbol: "network", solution: Solution(exact: "Not connected", approx: "No network this Mac is on has given it an address."), steps: [Step(label: "Reading the addresses of this Mac", math: nil, note: "Only loopback addresses were found.")], lines: ["Not connected"], title: "Address") : inside()
    }

    private static func inside() -> Lookup {
        let all = Addresses.interfaces(), (four, six) = Addresses.used()
        // The one it would send from comes first; a VPN, where there is one, is that one.
        let main = all.first { $0.addresses.contains { $0.text == four || $0.text == six } } ?? all[0]
        let v4 = main.addresses.first { $0.text == four } ?? main.addresses.first { !$0.six }, v6 = main.addresses.first { $0.text == six } ?? main.addresses.first { $0.six && !$0.linkLocal }
        var rows: [Sheet.Row] = []
        for i in [main] + all.filter({ $0.name != main.name }) {
            // IPv4 first, and of several the one in use.
            for a in i.addresses.filter({ !$0.linkLocal }).sorted(by: { ($0.six ? 1 : 0, [four, six].contains($0.text) ? 0 : 1) < ($1.six ? 1 : 0, [four, six].contains($1.text) ? 0 : 1) }) {
                rows.append(.init("\(i.title), \(a.six ? "IPv6" : "IPv4")" + (a.text == four || a.text == six ? ", in use" : ""), code: a.text))
            }
        }
        let shown = v4 ?? v6 ?? main.addresses[0]
        var l = Lookup(asked: "IP address", symbol: "network", solution: Solution(exact: shown.text, approx: "\(main.title)" + (v4 != nil && v6 != nil ? "; IPv6 \(v6!.text)" : v4 != nil ? ", IPv4 only" : ", IPv6 only")),
                       lines: rows.map { "\($0.label): \($0.text)" }, title: "Addresses", copyText: shown.text)
        l.sheets = [Sheet(title: "Public address", rows: [], look: .map), Sheet(title: "This Mac", rows: rows, note: v4?.isPrivate == true ? "\(v4!.text) is private to this network. Others see the public address above." : nil)]
        return l
    }

    private static func outside() -> Lookup {
        Addresses.ask()
        let state = Addresses.outside, both = state.four != nil && state.six != nil
        let solution = !state.done ? Solution(exact: "Retrieving the address", approx: "The card is updated when it arrives.")
            : (state.four ?? state.six).map { Solution(exact: $0, approx: both ? "IPv6 \(state.six!)" : state.four != nil ? "IPv4 only: this connection has no IPv6" : "IPv6 only: this connection has no IPv4") }
            ?? Solution(exact: "No response", approx: "There is no connection, or this network blocks the request.")
        var l = Lookup(asked: "Public IP address", symbol: "network", solution: solution, lines: [solution.exact], title: "Address", copyText: state.four ?? state.six)
        l.sheets = [Sheet(title: "Public address", rows: [], look: .map)]
        return l
    }
}
