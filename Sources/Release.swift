import Foundation

// 1.4.0, and not a word more: what is no version is newer than nothing.
struct Version: Comparable, CustomStringConvertible {
    let parts: [Int]
    init?(_ text: String) {
        let words = (text.hasPrefix("v") ? String(text.dropFirst()) : text).split(separator: ".", omittingEmptySubsequences: false)
        let numbers = words.compactMap { $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) && $0.count < 9 ? Int($0) : nil }
        guard (2...4).contains(words.count), numbers.count == words.count else { return nil }
        parts = numbers
    }
    static func < (a: Version, b: Version) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let (x, y) = (i < a.parts.count ? a.parts[i] : 0, i < b.parts.count ? b.parts[i] : 0)
            if x != y { return x < y }
        }
        return false
    }
    static func == (a: Version, b: Version) -> Bool { !(a < b) && !(b < a) }
    var description: String { parts.map(String.init).joined(separator: ".") }
}

struct Release: Equatable {
    let version: Version
    let notes: [String]     // what is new in it, a line each, as written on its page
    let page: URL
    let file: URL
    let size: Int
    let digest: String      // SHA-256, in hexadecimal

    // As GitHub's interface gives it; nil for one with no app in it to be had, or with no digest to hold it against.
    init?(_ data: Data) {
        guard let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any], d["draft"] as? Bool != true, d["prerelease"] as? Bool != true,
              let version = (d["tag_name"] as? String).flatMap(Version.init), let page = (d["html_url"] as? String).flatMap(URL.init(string:)),
              let asset = (d["assets"] as? [[String: Any]])?.first(where: { ($0["name"] as? String)?.hasSuffix(".zip") == true }),
              let file = (asset["browser_download_url"] as? String).flatMap(URL.init(string:)), let size = asset["size"] as? Int, size > 0,
              let digest = asset["digest"] as? String, digest.hasPrefix("sha256:"), digest.count == 71 else { return nil }
        (self.version, self.page, self.file, self.size, self.digest) = (version, page, file, size, String(digest.dropFirst(7)).lowercased())
        notes = Release.lines(d["body"] as? String ?? "")
    }

    // The headings and the points under them, without what is said of the app before and of the file after.
    static func lines(_ body: String) -> [String] {
        let all = body.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return Array(all.drop { !$0.hasPrefix("**") && !$0.hasPrefix("- ") }.filter { $0.hasPrefix("- ") || ($0.hasPrefix("**") && $0.hasSuffix("**")) }.prefix(40))
    }
}
