import SwiftUI

// The drunken bishop, the picture ssh-keygen draws of a key: a digest is hard to tell from another by reading
// it, and two pictures are told apart at a glance. A bishop starts from the middle of a board of 17 squares by
// 9 and takes a step along a diagonal for every two bits, along the wall where one is in the way; what is
// drawn on a square says how often he has stood on it.
struct Bishop: Equatable {
    static let width = 17, height = 9
    static let marks = Array(" .o+=*BOX@%&#/^")
    let visits: [[Int]]                 // by row, from the top
    let start: (x: Int, y: Int), end: (x: Int, y: Int)

    static func == (a: Bishop, b: Bishop) -> Bool { a.visits == b.visits && a.end == b.end }

    init(_ digest: [UInt8]) {
        var visits = [[Int]](repeating: [Int](repeating: 0, count: Bishop.width), count: Bishop.height)
        var (x, y) = (Bishop.width / 2, Bishop.height / 2)
        start = (x, y)
        for byte in digest {
            // The lowest two bits of the byte first: one says left or right, the other up or down.
            for pair in 0..<4 {
                let bits = byte >> (2 * pair)
                x = min(max(x + (bits & 1 == 1 ? 1 : -1), 0), Bishop.width - 1)
                y = min(max(y + (bits & 2 == 2 ? 1 : -1), 0), Bishop.height - 1)
                visits[y][x] += 1
            }
        }
        self.visits = visits
        end = (x, y)
    }

    func mark(_ x: Int, _ y: Int) -> Character {
        // Where he ends is said over where he started, as ssh-keygen has it.
        if (x, y) == end { return "E" }
        if (x, y) == start { return "S" }
        return Bishop.marks[min(visits[y][x], Bishop.marks.count - 1)]
    }

    // The line ssh-keygen writes above it: SHA256: and the digest in base 64, without the = at its end, or MD5: and
    // its bytes with colons between.
    static func fingerprint(_ digest: [UInt8], _ name: String) -> String {
        name + ":" + (name == "MD5" ? digest.map { String(format: "%02x", $0) }.joined(separator: ":")
                                    : Data(digest).base64EncodedString().replacingOccurrences(of: "=", with: ""))
    }

    // As ssh-keygen writes it: the name of the digest in the lower edge.
    func text(_ name: String) -> String {
        let name = "[" + name + "]", left = (Bishop.width - name.count) / 2
        let foot = "+" + String(repeating: "-", count: left) + name + String(repeating: "-", count: Bishop.width - left - name.count) + "+"
        let rows = (0..<Bishop.height).map { y in "|" + String((0..<Bishop.width).map { mark($0, y) }) + "|" }
        return (["+" + String(repeating: "-", count: Bishop.width) + "+"] + rows + [foot]).joined(separator: "\n")
    }
}

// As a terminal shows it, letter for letter and in a terminal's proportions, for that is where the other one is
// that it is held against: any redrawing of it, however much tidier, could not be compared with that by eye.
struct BishopView: View {
    let fingerprint: String
    let picture: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: fingerprint).font(.system(size: 12, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.6)
            Text(verbatim: picture).font(.system(size: 17, design: .monospaced)).lineSpacing(0).fixedSize()
                .accessibilityLabel("The drunken bishop's picture of the digest")
        }
        .foregroundStyle(.primary)
    }
}
