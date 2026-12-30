import Foundation
import Observation

// How a program is used, as briefly as it can be said: its form, and the options people do use, with a line on each,
// to be switched on and off into a command. Nothing here is written of any program. Which options matter, and what is
// given to them, is from tldr-pages; what each does is from whoever says it shortest: the completions a package
// brings for the shell, those fish has, those macOS has for zsh, the program's manual; and of one that is installed
// and has none of these, its own --help, for which it is shut in (Shut.swift). One not installed that nobody has
// written of has at least the command Homebrew tries it with.
struct Guide {
    struct Use: Equatable { var says: String, command: String }
    // An option as it is listed: how it is shown, what it does, and what it puts in the command.
    struct Flag: Equatable {
        var name: String, says: String, write: String
        var value: String? = nil          // what is given to it: path/to/file, or copy
        var joined = false                // --name=value, and not --name value
        var essential = false             // in every example there is, as ffmpeg's -i
    }
    // An option as it is described somewhere: every name it has, -c and --count, and whether anything is given to it,
    // where that is said.
    struct Option: Equatable { var names: [String], says: String, takes: Bool? = nil, value: String? = nil }

    var name: String
    var usage: String?
    var tried = false                     // usage is only what Homebrew tries it with
    var flags: [Flag] = []
    var operands: [String] = []           // what comes last: path/to/output
    var commands: [Use] = []              // of git and the like, whose every use is of a subcommand
    var isEmpty: Bool { usage == nil && flags.isEmpty && commands.isEmpty }

    // A part of a command: written by an option that is on, or to be put in by whoever uses it.
    struct Part: Equatable { var text: String, lit = false }
    func command(_ on: Set<Int>) -> [Part] {
        [Part(text: name)] + flags.indices.filter(on.contains).map { i in
            let f = flags[i]
            return Part(text: f.write + (f.value.map { (f.joined ? "=" : " ") + $0 } ?? ""), lit: true)
        } + operands.map { Part(text: $0) }
    }

    // MARK: Having it

    static let changed = Notification.Name("SpotlightAddonsUsesHad")
    nonisolated(unsafe) private static var had: [String: Guide] = [:]
    nonisolated(unsafe) private static var waiting: String?
    // Set by the tests, which ask nothing of the network and nothing of what is on the Mac they are run on.
    nonisolated(unsafe) static var folder: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appending(path: "SpotlightAddons/tldr")
    nonisolated(unsafe) static var transport: (URLRequest, @escaping (_ status: Int?, Data?) -> Void) -> Void = { request, done in
        URLSession.shared.dataTask(with: request) { data, response, _ in done((response as? HTTPURLResponse)?.statusCode, data) }.resume()
    }
    nonisolated(unsafe) static var systemCompletions = "/usr/share/zsh"
    nonisolated(unsafe) static var manual: (String) -> String? = { rendered($0) }
    nonisolated(unsafe) static var help: (String) -> String? = { Shut.help($0) }
    static func forget() { had = [:]; waiting = nil }
    // Whether it has been looked for, and no option of it found.
    static func searched(_ names: [String]) -> Bool { names.first.flatMap { had[$0] }.map { $0.flags.isEmpty && $0.commands.isEmpty } ?? false }

    // The names it may be found under: the package's own, without any version, and its programs where they are few.
    static func names(_ p: Brew.Package) -> [String] {
        let bare = p.name.components(separatedBy: "@")[0]
        var out = [bare]
        // magick is likelier what imagemagick is used by than import is.
        func kin(_ s: String) -> Int { s.count > 2 && (bare.contains(s) || s.contains(bare)) ? 0 : 1 }
        if !p.programs.contains(bare) { out += p.programs.sorted { (kin($0), $0.count, $0) < (kin($1), $1.count, $1) }.prefix(3) }
        return out.filter { $0.range(of: "^[A-Za-z0-9][A-Za-z0-9+._-]*$", options: .regularExpression) != nil }
    }

    // It, where it has been put together already; and otherwise it is, once typing has rested on the name for half a
    // second. roots: where the package that has the program is installed, if it is.
    static func of(_ names: [String], roots: [String], package: String? = nil) -> Guide? {
        guard let first = names.first else { return nil }
        if let known = had[first] { return known.isEmpty ? nil : known }
        waiting = first
        // At once, or nearly, where its page is kept: there is nothing then to ask of anyone.
        let kept = folder.map { f in names.contains { FileManager.default.fileExists(atPath: f.appending(path: "tldr-pages_tldr_main_pages_common_\($0.lowercased()).md").path) } } ?? false
        DispatchQueue.main.asyncAfter(deadline: .now() + (kept ? 0.05 : 0.5)) {
            guard waiting == first, had[first] == nil else { return }
            waiting = nil
            make(names, first, roots, package ?? first)
        }
        return nil
    }

    private static func make(_ names: [String], _ first: String, _ roots: [String], _ package: String) {
        let formula = "Homebrew/homebrew-core/HEAD/Formula/\(first.hasPrefix("lib") ? "lib" : String(first.prefix(1)))/\(package).rb"
        fetch(names.flatMap { n in ["common", "osx"].map { (n, "tldr-pages/tldr/main/pages/\($0)/\(n.lowercased()).md", ".md") } }[...]) { page, reached in
            let program = page?.name ?? names.first(where: { n in roots.contains { FileManager.default.fileExists(atPath: $0 + "/bin/" + n) } }) ?? first
            fetch([(program, "fish-shell/fish-shell/master/share/completions/\(program).fish", ".fish")][...]) { fish, _ in
                DispatchQueue.global(qos: .userInitiated).async {
                    let made = put(program, page: page?.text, fish: fish?.text, roots: roots)
                    func finish(_ g: Guide, _ reached: Bool) {
                        guard reached || !g.isEmpty else { return }       // no connection, and nothing here: tried again another time
                        had[first] = g
                        if !g.isEmpty { NotificationCenter.default.post(name: changed, object: nil) }
                    }
                    DispatchQueue.main.async {
                        guard made.isEmpty, reached else { return finish(made, reached) }
                        fetch([(program, formula, ".rb")][...]) { rb, reached in
                            var g = made
                            g.usage = rb.flatMap { tried($0.text, names) }
                            g.tried = g.usage != nil
                            finish(g, reached)
                        }
                    }
                }
            }
        }
    }

    // The first there is of several files on GitHub, each kept once it has been had; and that there is none, as an empty one.
    private static func fetch(_ left: ArraySlice<(name: String, path: String, kind: String)>, _ done: @escaping ((name: String, text: String)?, _ reached: Bool) -> Void) {
        guard let (name, path, kind) = left.first else { return done(nil, true) }
        let kept = folder?.appending(path: path.replacingOccurrences(of: "/", with: "_"))
        if let kept, let text = try? String(contentsOf: kept, encoding: .utf8) { return text.isEmpty ? fetch(left.dropFirst(), done) : done((name, text), true) }
        transport(URLRequest(url: URL(string: "https://raw.githubusercontent.com/\(path)")!, timeoutInterval: 6)) { status, data in
            DispatchQueue.main.async {
                guard let status else { return done(nil, false) }
                let text = status == 200 ? data.flatMap { String(data: $0, encoding: .utf8) } ?? "" : ""
                if let folder, let kept, status == 200 || status == 404 {
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try? Data(text.utf8).write(to: kept)
                }
                text.isEmpty ? fetch(left.dropFirst(), done) : done((name, text), true)
            }
        }
    }

    // MARK: Putting it together

    static func put(_ program: String, page: String?, fish: String?, roots: [String]) -> Guide {
        let examples = page.map(examples) ?? []
        // What is said of its options, the shortest sayers first.
        var said: [[Option]] = []
        func read(_ path: String) -> String? { try? String(contentsOfFile: path, encoding: .utf8) }
        for r in roots { if let t = read("\(r)/share/fish/vendor_completions.d/\(program).fish") { said.append(fishOptions(t, program)) } }
        if let fish { said.append(fishOptions(fish, program)) }
        for r in roots { if let t = read("\(r)/share/zsh/site-functions/_\(program)") { said.append(zshOptions(t)) } }
        for version in (try? FileManager.default.contentsOfDirectory(atPath: systemCompletions)) ?? [] {
            if let t = read("\(systemCompletions)/\(version)/functions/_\(program)") { said.append(zshOptions(t)) }
        }
        let book = (roots.map { $0 + "/share/man/man1/\(program).1" } + ["/usr/share/man/man1/\(program).1"]).first { FileManager.default.fileExists(atPath: $0) }.flatMap(manual)
        if let book { said.append(manualOptions(book)) }
        said.removeAll(where: \.isEmpty)
        // Its own word for it, where there is no other.
        let word = said.isEmpty ? roots.lazy.map { $0 + "/bin/" + program }.first { FileManager.default.isExecutableFile(atPath: $0) }.flatMap(help) : nil
        if let word { said = [manualOptions(word)].filter { !$0.isEmpty } }

        var guide = Guide(name: program)
        let read1 = examples.compactMap { words($0.command, program) }, orders = examples.filter { subcommand($0.command, program) }
        // Where most are of a subcommand, git add, git commit, that is what it is used by, and the options listed are as likely theirs.
        if orders.count * 3 > examples.count, !orders.isEmpty {
            guide.usage = book.flatMap(synopsis) ?? word.flatMap { form($0, program) } ?? program + " <command> [options]"
            guide.commands = orders.map { Use(says: $0.says, command: filled($0.command)) }
            return guide
        }

        func about(_ flag: String) -> [Option] { said.compactMap { $0.first { $0.names.contains(flag) } } }
        // Whether a word after it is its own: as is said; and if nobody says, as the examples have it. One that is
        // not the last of them is; the last is where there are more of them than the program is given without options,
        // or, there being no example of that, than it is ever given.
        let bare = read1.filter { $0.allSatisfy { !$0.isOption } }.map(\.count).min() ?? read1.map { $0.filter { !$0.isOption }.count }.min()
        func takes(_ names: [String], _ all: [Word], _ i: Int) -> Bool {
            guard i + 1 < all.count, !all[i + 1].isOption else { return false }
            let known = names.flatMap(about).compactMap(\.takes)
            if known.contains(true) { return true }
            if known.contains(false) { return false }
            let loose = all.indices.filter { !all[$0].isOption }
            return loose.last != i + 1 || bare.map { loose.count > $0 } ?? false
        }
        var taken = Set<String>()
        func add(_ names: [String], _ says: String, write: String?, value: String?, joined: Bool = false, essential: Bool = false) {
            guard !names.contains(where: taken.contains), let line = short(says) else { return }
            taken.formUnion(names)
            // One short and one long, where it has them: -O, --output-document. The one written is of these.
            var brief = names.filter { !$0.hasPrefix("--") }.min { $0.count < $1.count }
            if let write, !write.hasPrefix("--") { brief = write }
            let full = names.first { $0.hasPrefix("--") } ?? names.first { $0 != brief && $0.count > 2 && !$0.contains(":") }
            guide.flags.append(Flag(name: [brief, full].compactMap { $0 }.joined(separator: ", "), says: line, write: write ?? brief ?? full!, value: value, joined: joined, essential: essential))
        }
        let limit = 12
        for (e, all) in zip(examples.filter { words($0.command, program) != nil }, read1) {
            for (i, w) in all.enumerated() where w.isOption && guide.flags.count < limit {
                let names = w.names.flatMap { f in f.contains(":") ? [f, f.components(separatedBy: ":")[0]] : [f] }
                let own = takes(names, all, i), value = w.given ?? (own ? all[i + 1].text : nil)
                let inAll = read1.count > 1 && read1.allSatisfy { $0.contains { !Set($0.names).isDisjoint(with: w.names) } }
                if let o = names.lazy.compactMap({ about($0).first }).first {
                    add(Array(Set(o.names + names)).sorted { ($0.count, $0) < ($1.count, $1) }, o.says, write: w.names[0], value: value, joined: w.given != nil, essential: inAll)
                } else if names.count == 1, names[0].range(of: "^-[A-Za-z]{2,5}$", options: .regularExpression) != nil, case let each = names[0].dropFirst().map({ about("-\($0)").first }), each.allSatisfy({ $0 != nil }) {
                    for (k, o) in each.enumerated() { add(o!.names, o!.says, write: nil, value: k == each.count - 1 ? value : nil) }          // -xzf
                } else if all.filter(\.isOption).count == 1, value == nil || all[min(i + 1, all.count - 1)].blank || w.givenBlank, all.filter({ !$0.isOption }).count >= (bare ?? 0) {
                    // Said by nobody, but the only one of an example, which then says it; not where the example is of one
                    // value of it, --type directory, and says what that does.
                    add(names, e.says, write: w.names[0], value: value, joined: w.given != nil, essential: inAll)
                }
            }
        }
        // Of the rest, first those that say what becomes of files already there, or that nothing is to be done yet,
        // as whoever does not know of them finds out too late; and then the first few that were thought of.
        let none = guide.flags.isEmpty
        let rest = (said.first ?? []).filter { o in
            (none || o.names.contains { $0.count == 2 }) && o.says.range(of: "licen[cs]e|copyright|version|\\bhelp\\b|\\busage\\b|verbos|deprecated", options: [.regularExpression, .caseInsensitive]) == nil
        }
        let careful = rest.filter { $0.says.range(of: "overwrit|dry.?run|without (?:asking|prompting|confirm)", options: [.regularExpression, .caseInsensitive]) != nil }
        let most = none ? 14 : guide.flags.count + 3
        for o in careful.prefix(3) + rest where guide.flags.count < most { 
            let all = o.names.flatMap(about)
            add(o.names, o.says, write: nil, value: all.contains { $0.takes == true } ? all.lazy.compactMap(\.value).first.map { "<\($0)>" } ?? "<value>" : nil)
        }

        // What it is given besides: of the example with the fewest options, whatever is no option's.
        if let plain = read1.min(by: { $0.filter(\.isOption).count < $1.filter(\.isOption).count }) {
            guide.operands = plain.indices.filter { i in !plain[i].isOption && !(i > 0 && plain[i - 1].isOption && takes(plain[i - 1].names, plain, i - 1)) }.map { plain[$0].text }
        }
        guide.usage = book.flatMap(synopsis) ?? word.flatMap { form($0, program) }
        if read1.isEmpty, let usage = guide.usage {
            // <file>, [FILE]... or FILE, in the form it gives itself.
            guide.operands = usage.components(separatedBy: " ").dropFirst().compactMap { w -> String? in
                let bare = w.trimmingCharacters(in: CharacterSet(charactersIn: "[]<>.…*"))
                return bare.count > 1 && !bare.hasPrefix("-") && !bare.contains("|") && bare.range(of: "option|flag|args?$", options: [.regularExpression, .caseInsensitive]) == nil && (w.contains("<") || bare == bare.uppercased() && bare.contains(where: \.isLetter)) ? "<\(bare.lowercased())>" : nil
            }.prefix(2).map { $0 }
        }
        return guide
    }

    // Usage: tool [options] file, as a program says it of itself.
    static func form(_ help: String, _ program: String) -> String? {
        let lines = help.components(separatedBy: "\n")
        guard let i = lines.firstIndex(where: { $0.range(of: "^\\s*usage\\b:?", options: [.regularExpression, .caseInsensitive]) != nil }) else { return nil }
        var s = lines[i].replacingOccurrences(of: "^\\s*usage\\b:?\\s*", with: "", options: [.regularExpression, .caseInsensitive])
        if s.isEmpty { s = lines[(i + 1)...].first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? "" }
        s = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\S*/\(NSRegularExpression.escapedPattern(for: program))(?= |$)", with: program, options: .regularExpression)
        return s.hasPrefix(program) && s.count < 240 ? s : nil
    }

    // The command Homebrew tries a package with: shell_output("#{bin}/tool -d file"), or system bin/"tool", "-d", "file".
    static func tried(_ formula: String, _ names: [String]) -> String? {
        guard let start = formula.range(of: "\n  test do\n") else { return nil }
        for line in formula[start.upperBound...].components(separatedBy: "\n") {
            var found: String?
            if let m = line.range(of: "#\\{bin\\}/[A-Za-z0-9][^\"]*(?=\")", options: .regularExpression) { found = String(line[m].dropFirst(7)) }
            else if let m = line.range(of: "bin/\"[A-Za-z0-9][A-Za-z0-9._+-]*\"(?:, (?:\"[^\"]*\"|[a-z_]+(?:/\"[^\"]*\")?))*", options: .regularExpression) {
                found = String(line[m]).replacingOccurrences(of: "bin/\"", with: "\"").components(separatedBy: ", ").map { p in
                    let inner = p.replacingOccurrences(of: "^testpath/", with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                    return p.hasPrefix("\"") || p.hasPrefix("testpath/") ? (inner.contains(" ") ? "'\(inner)'" : inner) : "<\(p.replacingOccurrences(of: "_", with: " "))>"
                }.joined(separator: " ")
            }
            guard var c = found else { continue }
            c = c.replacingOccurrences(of: "#\\{testpath\\}/", with: "", options: .regularExpression).replacingOccurrences(of: "#\\{[^}]*\\}", with: "<value>", options: .regularExpression)
                .replacingOccurrences(of: "\\s*2>&1.*$|\\s*[|>].*$", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            let parts = c.split(separator: " ")
            if parts.count > 1, c.count < 160, !parts.dropFirst().allSatisfy({ ["--version", "-version", "version", "-v", "-V", "--help", "-h", "help"].contains($0) }) { return c }
        }
        return nil
    }

    // The first sentence, without what is in brackets at its end, cut at a word where it is long.
    static func short(_ s: String) -> String? {
        var t = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        // By default connections are verified. This option makes curl skip that: what it does, and not what is done without
        // it; and where that is not said so, nothing, for the one would be taken for the other.
        if t.range(of: "^(?:\\([^)]*\\) )?(?:By default|If|When|Normally)\\b", options: .regularExpression) != nil {
            if let r = t.range(of: "(?:[Tt]his (?:option|flag)|[Uu]sing this(?: option)?) (?:makes|tells|causes|allows|forces|lets) [^.;]{8,}", options: .regularExpression) {
                t = String(t[r]).replacingOccurrences(of: "^(?:this (?:option|flag)|using this(?: option)?) ", with: "", options: [.regularExpression, .caseInsensitive])
            } else if t.hasPrefix("By default") || t.contains(") By default") || t.hasPrefix("Normally") { return nil }
        }
        if let r = t.range(of: "(?<!e\\.g|i\\.e|etc)[.;](?= )", options: .regularExpression) { t = String(t[..<r.lowerBound]) }
        while let c = t.last, ".:;, ".contains(c) { t.removeLast() }
        guard t.contains(where: \.isLetter) else { return nil }
        // (HTTP FTP) Write the received headers: what it is for before what it does.
        if let r = t.range(of: "^\\([^)]*\\) (?=\\S)", options: .regularExpression) { t = String(t[r.upperBound...]) }
        // Said in as few words as it can be: what is in brackets, or after a comma, only where there is little before it.
        if t.count > 56, let r = t.range(of: " \\(|, |; | - ", options: .regularExpression), t.distance(from: t.startIndex, to: r.lowerBound) > 14 { t = String(t[..<r.lowerBound]) }
        if t.count > 84 { t = String(t.prefix(80)); if let r = t.lastIndex(of: " ") { t = String(t[..<r]) }; while let c = t.last, ",;: ".contains(c) { t.removeLast() }; t += "…" }
        // Not left open: (default: 0, or.
        if t.filter({ $0 == "(" }).count > t.filter({ $0 == ")" }).count, let r = t.range(of: " (", options: .backwards) { t = String(t[..<r.lowerBound]) }
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    // MARK: tldr-pages

    // - What it does:   `program {{path/to/file}}`
    static func examples(_ page: String) -> [Use] {
        var out: [Use] = [], says: String?
        for line in page.components(separatedBy: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("- ") { says = String(line.dropFirst(2)).replacingOccurrences(of: "`", with: "").trimmingCharacters(in: CharacterSet(charactersIn: ": ")) }
            else if line.hasPrefix("`"), line.hasSuffix("`"), line.count > 2, let s = says { out.append(.init(says: s, command: String(line.dropFirst().dropLast()))); says = nil }
        }
        return out
    }

    // Each {{…}} given to a closure, and what it makes put in its place.
    private static func replacing(_ command: String, _ made: (String) -> String) -> String {
        var out = "", rest = command[...]
        while let open = rest.range(of: "{{"), let close = rest.range(of: "}}", range: open.upperBound..<rest.endIndex) {
            out += rest[..<open.lowerBound]
            var end = close          // {{{a}}}: the last pair closes it
            while end.upperBound < rest.endIndex, rest[end.upperBound] == "}" { end = rest.index(after: end.lowerBound)..<rest.index(after: end.upperBound) }
            out += made(String(rest[open.upperBound..<end.lowerBound]))
            rest = rest[end.upperBound...]
        }
        return out + rest
    }
    private static func choices(_ s: String) -> [String]? {
        s.hasPrefix("[") && s.hasSuffix("]") && s.contains("|") ? s.dropFirst().dropLast().components(separatedBy: "|") : nil
    }

    // {{path/to/file}} without its brackets, {{[-c|--count]}} as the longer of the two, and {{a|b}} as the first.
    static func filled(_ command: String) -> String {
        replacing(command) { choices($0)?.last ?? $0.components(separatedBy: "|")[0] }.replacingOccurrences(of: "\\{\\{", with: "{{").replacingOccurrences(of: "\\}\\}", with: "}}")
    }

    // A word of an example after the program's name.
    struct Word: Equatable {
        var text: String, names: [String] = []        // of an option, as it is given there: [-c, --count]
        var given: String? = nil, givenBlank = false  // --name=value
        var blank = false                             // something to be put in, and not written out
        var isOption: Bool { !names.isEmpty }
    }

    // The words of an example, of the part of it that runs the program; nil where that is of a subcommand, git commit
    // -m, whose -m is another's than git's, or there is none.
    static func words(_ command: String, _ program: String) -> [Word]? {
        // What is to be put in is one word, however many it is, and marked as such; so is a choice of names.
        let marked = replacing(command) { inside in
            choices(inside).map { "\u{1}" + $0.joined(separator: "\u{2}").replacingOccurrences(of: " ", with: "\u{3}") + "\u{1}" }
                ?? "\u{4}" + inside.components(separatedBy: "|")[0].replacingOccurrences(of: " ", with: "\u{3}") + "\u{4}"
        }
        func split(_ s: String) -> [[String]] {
            var out: [[String]] = [[]], word = "", quote: Character?
            func end() { if !word.isEmpty { out[out.count - 1].append(word); word = "" } }
            for c in s {
                if let q = quote { word.append(c); if c == q { quote = nil } }
                else if c == "'" || c == "\"" { quote = c; word.append(c) }
                else if c == " " { end() } else if c == "|" || c == ";" || c == "&" { end(); out.append([]) } else { word.append(c) }
            }
            end()
            return out
        }
        func clean(_ s: String) -> String { s.filter { !"\u{1}\u{4}".contains($0) }.replacingOccurrences(of: "\u{3}", with: " ") }
        func option(_ s: String) -> String? { s.range(of: "^--?[A-Za-z0-9][A-Za-z0-9_:.-]*", options: .regularExpression).map { String(s[$0]) }.flatMap { $0.dropFirst().allSatisfy(\.isNumber) ? nil : $0 } }
        for var part in split(marked) {
            if part.first == "sudo" { part.removeFirst() }
            guard part.first == program else { continue }
            if part.count > 1, orders(part[1]) { return nil }
            return part.dropFirst().prefix { !$0.hasPrefix(">") && !$0.hasPrefix("<") && !$0.hasPrefix("2>") }.flatMap { w -> [Word] in
                if w.hasPrefix("\u{1}-"), let close = w.dropFirst().firstIndex(of: "\u{1}") {
                    let given = w[w.index(after: w.startIndex)..<close].components(separatedBy: "\u{2}"), after = String(w[w.index(after: close)...]), longs = given.last!.components(separatedBy: "\u{3}")
                    // -mnp for --mirror --no-parent: a letter or two to each, so each only by its long name.
                    if longs.count > 1 { return longs.compactMap(option).map { Word(text: $0, names: [$0]) } }
                    // [-c, -codec]:v is -c:v.
                    let names = given.compactMap(option).map { after.hasPrefix(":") ? $0 + after : $0 }
                    return [Word(text: names.first ?? "", names: names, given: after.hasPrefix("=") ? clean(String(after.dropFirst())) : nil, givenBlank: after.contains("\u{4}"))]
                }
                if w.hasPrefix("-"), w != "--", let n = option(w) {
                    let after = w.dropFirst(n.count)
                    return [Word(text: n, names: [n], given: after.hasPrefix("=") ? clean(String(after.dropFirst())) : nil, givenBlank: after.contains("\u{4}"))]
                }
                if w.hasPrefix("\u{1}") { return [Word(text: clean(w).components(separatedBy: "\u{2}")[0])] }
                return [Word(text: clean(w), blank: w.contains("\u{4}"))]
            }
        }
        return nil
    }

    // add, of git add, or [new, new-session] of tmux's: a word that is neither an option nor to be put in.
    private static func orders(_ word: String) -> Bool { word.first.map { $0.isLetter } == true || word.hasPrefix("\u{1}") && word.dropFirst().first.map { $0.isLetter } == true }
    static func subcommand(_ command: String, _ program: String) -> Bool {
        let words = replacing(command) { choices($0).map { "\u{1}" + $0[0] } ?? "\u{4}" }.split(separator: " ").map(String.init)
        return words.count > 1 && words[0] == program && orders(words[1])
    }

    // MARK: What is said of options

    // complete -c wget -s O -l output-document -d "Write to a file"
    static func fishOptions(_ text: String, _ program: String) -> [Option] {
        text.replacingOccurrences(of: "\\\n", with: " ").components(separatedBy: "\n").compactMap { line in
            let line = line.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("complete ") else { return nil }
            var words: [String] = [], word = "", quote: Character?, escaped = false, any = false
            for c in line {
                if escaped { word.append(c); escaped = false; any = true; continue }
                if c == "\\" { escaped = true; continue }
                if let q = quote { if c == q { quote = nil } else { word.append(c) }; continue }
                if c == "'" || c == "\"" { quote = c; any = true; continue }
                if c == " " || c == "\t" { if any || !word.isEmpty { words.append(word); word = ""; any = false }; continue }
                if c == "#", word.isEmpty { break }
                word.append(c)
            }
            if any || !word.isEmpty { words.append(word) }
            var names: [String] = [], says = "", of = "", i = 1, takes: Bool?
            while i < words.count {
                var key = words[i], value: String?
                if key.hasPrefix("--"), let e = key.firstIndex(of: "=") { value = String(key[key.index(after: e)...]); key = String(key[..<e]) }
                func next() -> String { if let value { return value }; i += 1; return i < words.count ? words[i] : "" }
                switch key {
                case "-c", "--command": of = next()
                case "-s", "--short-option", "--short": names.append("-" + next())
                case "-l", "--long-option", "--long": names.append("--" + next())
                case "-o", "--old-option", "--old": names.append("-" + next())
                case "-d", "--description": says = next()
                // For one subcommand and not for the program.
                case "-n", "--condition": let when = next(); if when.range(of: "use_subcommand|needs_(?:command|subcommand)|no_subcommand|^not ", options: .regularExpression) == nil { return nil }
                case "-a", "--arguments": _ = next(); takes = true
                // -r, -x, or either run together with others: -xa.
                case "--require-parameter", "--exclusive": takes = true
                default: if key.range(of: "^-[fkrxa]+$", options: .regularExpression) != nil { if key.contains("r") || key.contains("x") || key.contains("a") { takes = true }; if key.hasSuffix("a") { i += 1 } }
                }
                i += 1
            }
            return of == program && !names.isEmpty && !says.isEmpty && !says.hasPrefix("$") && !says.hasPrefix("(") ? Option(names: names, says: says, takes: takes) : nil
        }
    }

    // '(-q --quiet)'{-q,--quiet}'[turn off output]', '--delay=[wait before each]:seconds'
    static func zshOptions(_ text: String) -> [Option] {
        let regex = try! NSRegularExpression(pattern: "(?:\\{(-[^{}\\n]*)\\}['\"]?|(?<![A-Za-z0-9-])(--?[A-Za-z0-9][A-Za-z0-9_:.-]*?)([=+-]{0,2}))\\[((?:[^\\]\\\\\\n]|\\\\.)+)\\](:?)")
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m in
            guard let says = Range(m.range(at: 4), in: text).map({ String(text[$0]) }), let r = Range(m.range(at: 1), in: text) ?? Range(m.range(at: 2), in: text) else { return nil }
            let names = text[r].split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " '\"=+")) }.filter { $0.hasPrefix("-") && $0.count > 1 }
            guard !names.isEmpty, !says.contains("$") else { return nil }
            return Option(names: Array(Set(names)).sorted { ($0.count, $0) < ($1.count, $1) }, says: says.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "''", with: "’"), takes: m.range(at: 5).length > 0 || text[r].contains("=") || m.range(at: 3).length > 0)
        }
    }

    // The manual as it is read in a terminal: an option or two to a line, and under it, set in, what it does; or
    // after it on the line, where it is short.
    static func manualOptions(_ text: String) -> [Option] {
        let lines = text.components(separatedBy: "\n")
        func indent(_ s: String) -> Int { s.prefix { $0 == " " }.count }
        var out: [Option] = [], i = 0
        while i < lines.count {
            let line = lines[i], at = indent(line)
            guard at >= 1, at <= 16, line.dropFirst(at).hasPrefix("-"), line.dropFirst(at + 1).first.map({ $0.isLetter || $0.isNumber || $0 == "-" }) == true else { i += 1; continue }
            var tags = [String(line.dropFirst(at))], says: [String] = []
            i += 1
            while i < lines.count, indent(lines[i]) == at, lines[i].dropFirst(at).hasPrefix("-"), tags.last!.range(of: " {2,}", options: .regularExpression) == nil { tags.append(String(lines[i].dropFirst(at))); i += 1 }
            if let r = tags.last!.range(of: " {2,}", options: .regularExpression) { says.append(String(tags.last![r.upperBound...])); tags[tags.count - 1] = String(tags.last![..<r.lowerBound]) }
            // Down to the next option, which may be set in a little further than this one was.
            while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).isEmpty, indent(lines[i]) > at,
                  lines[i].range(of: "^ {1,8}--?[A-Za-z0-9][^ ]*(?: [^ ]+)* {2,}\\S", options: .regularExpression) == nil { says.append(lines[i].trimmingCharacters(in: .whitespaces)); i += 1 }
            // -g, --get arg and --input/-i $file: the names, and what is after the last of them, which is what it is given.
            var names: [String] = [], value: String?
            for tag in tags {
                var rest = tag[...]
                while let r = rest.range(of: "^(?:, |/| \\| | or |,|\\s)?--?[A-Za-z0-9][A-Za-z0-9_-]*", options: .regularExpression) {
                    names.append(String(rest[r]).trimmingCharacters(in: CharacterSet(charactersIn: ",/| ")).replacingOccurrences(of: "^or ", with: "", options: .regularExpression))
                    rest = rest[r.upperBound...]
                    // -c[:which], and the value again at each name: -o FILE, --output=FILE.
                    if let s = rest.range(of: "^\\[:[^\\]]*\\]", options: .regularExpression) { rest = rest[s.upperBound...] }
                    if let v = rest.range(of: "^(?:=| |\\[=)[<\\[$]*[A-Za-z][A-Za-z0-9_|.-]*[>\\]]*(?=$|[ ,:/])", options: .regularExpression), !rest[v].contains("--") {
                        value = rest[v].trimmingCharacters(in: CharacterSet(charactersIn: "= <>[]$.")); rest = rest[v.upperBound...]
                    }
                }
            }
            let whole = says.reduce("") { $0.isEmpty ? $1 : $0.hasSuffix("-") ? $0 + $1 : $0 + " " + $1 }
            if !names.isEmpty, !whole.isEmpty { out.append(Option(names: names, says: whole, takes: value != nil, value: value)) }
        }
        return out
    }

    static func synopsis(_ text: String) -> String? {
        let lines = text.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "SYNOPSIS" }) else { return nil }
        let body = lines[(start + 1)...].drop { $0.trimmingCharacters(in: .whitespaces).isEmpty }.prefix { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        // The first form, where there are several, each beginning at the same place.
        let first = body.first.map { l in l.prefix { $0 == " " }.count } ?? 0
        let form = [body.first ?? ""] + body.dropFirst().prefix { l in l.prefix { $0 == " " }.count > first || !(l.trimmingCharacters(in: .whitespaces).first?.isLetter ?? false) }
        let s = form.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ")
        return s.isEmpty || s.count > 240 ? nil : s
    }

    // The file set as text by mandoc, macOS's own; only what is in the file is read.
    private static func rendered(_ path: String) -> String? {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/mandoc")
        p.arguments = ["-T", "utf8", "-O", "width=200", path]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        // Bold and underlined are a letter struck over another: a, backspace, a.
        var bytes: [UInt8] = []
        bytes.reserveCapacity(data.count)
        for b in data { if b == 8 { while let l = bytes.popLast(), l & 0xC0 == 0x80 {} } else { bytes.append(b) } }
        return String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: "\u{2010}", with: "-").replacingOccurrences(of: "\u{2212}", with: "-")
    }
}

// The command as it is being made up: which options are on, or which of the commands is chosen. Those in every
// example are on to begin with.
@Observable final class CommandDraft {
    @ObservationIgnored let guide: Guide
    var on: Set<Int>
    var chosen = 0
    init?(_ guide: Guide) {
        guard !guide.flags.isEmpty || !guide.commands.isEmpty else { return nil }
        self.guide = guide
        on = Set(guide.flags.indices.filter { guide.flags[$0].essential })
    }
    var parts: [Guide.Part] { guide.commands.isEmpty ? guide.command(on) : [Guide.Part(text: guide.commands[chosen].command, lit: true)] }
    var text: String { parts.map(\.text).joined(separator: " ") }
}
