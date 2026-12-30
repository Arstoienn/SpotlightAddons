import CoreGraphics

// Where the card goes, and how tall it is there, in points from the top left of the main display.
//
// Above Spotlight, whose top edge stays put while its results come and go: so that is asked first, and a
// card that can do with fewer rows gives some up to stay there. Failing that it goes under the results,
// where it moves with them. In neither case does any of it leave the screen: with room on neither side
// it lies over the last of the results, and never over the field being typed in.
struct Perch: Equatable {
    var y: CGFloat
    var height: CGFloat
    var isAbove: Bool

    static let gap: CGFloat = 8

    // heights: every height the card can be, the tallest first. top and bottom: what of the screen is free.
    static func of(_ spotlight: CGRect, heights: [CGFloat], top: CGFloat, bottom: CGFloat) -> Perch {
        if let h = heights.first(where: { $0 <= spotlight.minY - gap - top }) {
            return Perch(y: spotlight.minY - gap - h, height: h, isAbove: true)
        }
        let under = spotlight.maxY + gap
        let h = heights.first { under + $0 <= bottom } ?? heights.last ?? 0
        return Perch(y: min(under, bottom - h), height: h, isAbove: false)
    }
}
