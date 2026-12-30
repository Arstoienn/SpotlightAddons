import Foundation

// A country or territory by its name, in English, in Chinese or as it is called there: japan, 日本, country jp, map of
// japan. All of it is macOS's own: the names and currencies from its languages, the clocks from its table of zones.
struct Country: Equatable {
    let code: String                    // JP
    var name: String { Country.tidy(Locale(identifier: "en_GB").localizedString(forRegionCode: code) ?? code) }
    // 🇯🇵 of JP: each letter as the one that flags are made of.
    var flag: String { Country.flag(code) }
    static func flag(_ code: String) -> String {
        code.count == 2 ? String(String.UnicodeScalarView(code.uppercased().unicodeScalars.compactMap { Unicode.Scalar(0x1F1E6 + $0.value - 65) })) : ""
    }

    // Myanmar (Burma) is Myanmar, and is found by Burma too; Hong Kong SAR China is Hong Kong, and China mainland China.
    private static func tidy(_ name: String) -> String {
        name.replacingOccurrences(of: "( SAR China| mainland)$", with: "", options: .regularExpression).replacingOccurrences(of: "\\s*[(（].*[)）]", with: "", options: .regularExpression)
    }

    // The language most spoken there, as macOS takes it to be, for the name it has of itself and for its money.
    private var own: Locale {
        let language = Locale.Language(identifier: Locale.Language(identifier: "und-" + code).maximalIdentifier)
        return Locale(identifier: [language.languageCode?.identifier, language.script?.identifier, code].compactMap { $0 }.joined(separator: "_"))
    }
    var nativeName: String? { own.localizedString(forRegionCode: code).map(Country.tidy).flatMap { Country.key($0) == Country.key(name) ? nil : $0 } }
    var currency: (code: String, name: String, symbol: String?)? {
        guard let c = own.currency?.identifier, c != "XXX", let name = Locale(identifier: "en_GB").localizedString(forCurrencyCode: c) else { return nil }
        let symbol = own.currencySymbol.flatMap { $0 == c || $0.isEmpty ? nil : $0 }
        return (c, name, symbol)
    }
    var part: String? {
        let region = Locale.Region(code), en = Locale(identifier: "en_GB")
        return (region.containingRegion ?? region.continent).flatMap { en.localizedString(forRegionCode: $0.identifier) }
    }

    // MARK: Its clocks

    // Of each country the zones it keeps, from the table every Mac has.
    private static let zones: [String: [TimeZone]] = {
        let table = (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) ?? ""
        var out: [String: [TimeZone]] = [:]
        for line in table.split(separator: "\n") where !line.hasPrefix("#") {
            let part = line.split(separator: "\t")
            if part.count > 2, let zone = TimeZone(identifier: String(part[2])) { out[String(part[0]), default: []].append(zone) }
        }
        return out
    }()
    private static func offset(_ s: Int) -> String {
        let m = abs(s) / 60
        return s == 0 ? "UTC" : "UTC" + (s < 0 ? "−" : "+") + "\(m / 60)" + (m % 60 == 0 ? "" : String(format: ":%02d", m % 60))
    }
    // 03:31, UTC+9; or where there are several, 21:31 to 08:31, UTC−10 to UTC−5.
    func time(_ now: Date) -> String? {
        let offsets = Set((Country.zones[code] ?? []).map { $0.secondsFromGMT(for: now) }).sorted()
        guard let first = offsets.first, let last = offsets.last else { return nil }
        func clock(_ s: Int, _ format: String) -> String {
            let f = DateFormatter()
            (f.locale, f.timeZone, f.dateFormat) = (Locale(identifier: "en_GB"), TimeZone(secondsFromGMT: s), format)
            return f.string(from: now)
        }
        if first == last { return "\(clock(first, "HH:mm, EEEE")), \(Country.offset(first))" }
        return "\(clock(first, "HH:mm EEE")) to \(clock(last, "HH:mm EEE")), \(Country.offset(first)) to \(Country.offset(last))"
    }

    // MARK: Finding one

    private static let en = Locale(identifier: "en_GB")
    // What is no place by itself: groups of them, and codes kept for testing.
    static let all: [Country] = Locale.Region.isoRegions.map(\.identifier)
        .filter { $0.count == 2 && $0.allSatisfy(\.isLetter) && !["AC", "CP", "CQ", "DG", "EA", "EU", "EZ", "IC", "QO", "TA", "UN", "XA", "XB", "ZZ"].contains($0) }
        .filter { en.localizedString(forRegionCode: $0) != nil }.map(Country.init).sorted { $0.name < $1.name }

    // As it is compared: without case, accents, stops or the, and with "and" and "saint" in full.
    static func key(_ s: String) -> String {
        var k = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: en).replacingOccurrences(of: "&", with: " and ").replacingOccurrences(of: "臺", with: "台")
        k = String(k.map { $0.isLetter || $0.isNumber ? $0 : ["'", "’", "."].contains($0) ? "\u{0}" : " " }).replacingOccurrences(of: "\u{0}", with: "")
        var words = k.split(separator: " ").map { $0 == "st" ? "saint" : String($0) }
        if words.count > 1, words[0] == "the" { words.removeFirst() }
        return words.joined(separator: " ")
    }
    // What people call them that macOS does not.
    private static let called = ["uk": "GB", "great britain": "GB", "britain": "GB", "usa": "US", "united states of america": "US", "america": "US", "uae": "AE", "holland": "NL",
                                 "czech republic": "CZ", "ivory coast": "CI", "swaziland": "SZ", "east timor": "TL", "cape verde": "CV", "macedonia": "MK", "korea": "KR",
                                 "republic of korea": "KR", "dprk": "KP", "drc": "CD", "dr congo": "CD", "democratic republic of the congo": "CD", "republic of the congo": "CG", "congo": "CD",
                                 "palestine": "PS", "vatican": "VA", "turkey": "TR", "macau": "MO", "prc": "CN", "republic of ireland": "IE", "burma": "MM"]
    private static let names: [String: Country] = {
        var out: [String: Country] = [:]
        func add(_ name: String?, _ c: Country) { if let k = name.map(key), !k.isEmpty, out[k] == nil { out[k] = c } }
        for (k, code) in called { out[k] = Country(code: code) }
        let tongues = ["en_GB", "en_US", "zh_Hant_TW", "zh_Hans_CN", "zh_Hant_HK"] + Locale.preferredLanguages.prefix(3)
        for tongue in tongues { let l = Locale(identifier: tongue); for c in all { l.localizedString(forRegionCode: c.code).map { add($0, c); add(tidy($0), c) } } }
        for c in all { add(c.nativeName, c) }
        return out
    }()

    static func named(_ name: String) -> Country? { names[key(name)] }

    // Asked for as a country, by a word before or after; or not, and then only by the whole of its name.
    static func asked(_ typed: String) -> (name: String, plainly: Bool, at: Int)? {
        guard typed.count <= 60 else { return nil }
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = typed.range(of: "^\\s*(?:country|flag of|map of|where is)\\s+", options: [.regularExpression, .caseInsensitive]) {
            let name = typed[r.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " ?"))
            return name.isEmpty ? nil : (name, true, typed[..<r.upperBound].utf16.count)
        }
        if let r = text.range(of: "\\s+(?:flag|map)$", options: [.regularExpression, .caseInsensitive]) { return (String(text[..<r.lowerBound]), false, 0) }
        return text.isEmpty ? nil : (text, false, 0)
    }
    static func parse(_ typed: String) -> Country? {
        guard let (name, plainly, _) = asked(typed) else { return nil }
        if let c = named(name) { return c }
        // us, in and it are words before they are codes: only where a country is what is asked for.
        guard plainly else { return nil }
        guard (2...3).contains(name.count), name.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        // Of three letters, JPN, macOS knows it for the JP it is.
        let code = name.count == 2 ? name.uppercased() : String(Locale.identifier(.cldr, from: "und_" + name.uppercased()).suffix(2))
        return all.first { $0.code == code }
    }

    // What fits what has been typed after country, but not once it is one.
    static func list(_ typed: String, caret: Int?) -> Completion.List? {
        guard let (name, plainly, at) = asked(typed), plainly, typed.range(of: "^\\s*country\\s", options: [.regularExpression, .caseInsensitive]) != nil,
              caret.map({ $0 >= (typed as NSString).length }) ?? true, named(name) == nil else { return nil }
        let k = key(name)
        guard !k.isEmpty else { return nil }
        // By the start of its name, then of a later word of it, then of any other name it has.
        var rank: [String: Int] = [:]
        func found(_ c: Country, _ r: Int) { rank[c.code] = min(rank[c.code] ?? 9, r) }
        for c in all { let n = key(c.name); if n.hasPrefix(k) { found(c, 0) } else if n.contains(" " + k) { found(c, 1) } }
        for (n, c) in names where n.hasPrefix(k) { found(c, 2) }
        if name.count == 2, let c = all.first(where: { $0.code == name.uppercased() }) { found(c, 0) }
        let items = all.filter { rank[$0.code] != nil }.sorted { (rank[$0.code]!, $0.name) < (rank[$1.code]!, $1.name) }
            .map { Completion.Item(title: $0.flag + "  " + $0.name, detail: $0.part ?? "", insertion: $0.name) }
        guard !items.isEmpty else { return nil }
        return Completion.List(text: typed, stage: .country, fragment: name, replaced: NSRange(location: at, length: (typed as NSString).length - at), items: items)
    }

    func lookup(_ now: Date) -> Lookup {
        let time = time(now)
        var rows: [Sheet.Row] = []
        if let nativeName { rows.append(.init("Local name", nativeName)) }
        if let part { rows.append(.init("Region", part)) }
        if let time { rows.append(.init("Local time", time)) }
        if let c = currency { rows.append(.init("Currency", c.name + ", " + c.code + (c.symbol.map { " (\($0))" } ?? ""))) }
        rows.append(.init("ISO code", code))
        var l = Lookup(asked: name, symbol: "globe", solution: Solution(exact: flag + " " + name, approx: [part, time].compactMap { $0 }.joined(separator: "; ")),
                       lines: rows.map { "\($0.label): \($0.text)" }, title: "Country", copyText: name)
        l.sheets = [Sheet(title: "Map", rows: [], look: .country(code)), Sheet(title: "About", rows: rows, look: .facts)]
        return l
    }
}
