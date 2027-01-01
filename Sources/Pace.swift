import Foundation

// What the pointer means by where it is, told from how it is going. In a hurry it is on its way somewhere else, and
// whatever it crosses is nothing to it: the card does not open under it, nor the panel close behind it. Where it slows
// is where it was going, and is answered at once: there is no waiting for it to stand still.
// But one thrown to and fro is slow as well, each time that it turns round. It is so only in passing: nowhere does its
// speed change faster than there, while a hand that arrives comes in more and more gently. So it must be steady too.
struct Pace {
    static let slow: CGFloat = 250          // points a second; one crossing the card on its way does over a thousand
    static let steady: CGFloat = 1200       // points a second, each second; one turning round once a second does over three thousand
    static let span: TimeInterval = 0.03    // the last of these is compared with the one before it
    private var trail: [(at: TimeInterval, place: CGPoint)] = []

    mutating func forget() { trail = [] }

    // Whether it has slowed, and stays so; false until it has been watched for long enough to tell.
    mutating func settled(_ place: CGPoint, at now: TimeInterval) -> Bool {
        trail.append((now, place))
        while trail.count > 1, now - trail[1].at >= 2 * Pace.span { trail.removeFirst() }
        guard now - trail[0].at >= 2 * Pace.span else { return false }
        let middle = position(at: now - Pace.span), first = trail[0].place
        let last = CGVector(dx: place.x - middle.x, dy: place.y - middle.y)
        let before = CGVector(dx: middle.x - first.x, dy: middle.y - first.y)
        return hypot(last.dx, last.dy) < Pace.slow * Pace.span
            && hypot(last.dx - before.dx, last.dy - before.dy) < Pace.steady * Pace.span * Pace.span
    }

    // Where it was at a time between two looks.
    private func position(at time: TimeInterval) -> CGPoint {
        guard let next = trail.firstIndex(where: { $0.at >= time }), next > 0 else { return trail[0].place }
        let (a, b) = (trail[next - 1], trail[next]), part = (time - a.at) / (b.at - a.at)
        return CGPoint(x: a.place.x + (b.place.x - a.place.x) * part, y: a.place.y + (b.place.y - a.place.y) * part)
    }

    // What part of its usual time a movement takes, for a speed chosen from 0, slow, to 1, fast: each step of a quarter
    // makes it a third shorter. A quarter is the usual time itself.
    static func share(_ speed: Double) -> Double { 1.5 * pow(0.2, min(max(speed, 0), 1)) }

    enum Verdict { case wait, act, stop }

    // On the card: it opens for a pointer that has slowed there, with no button held.
    struct Arrival {
        private var pace = Pace()
        private var seen: TimeInterval?

        mutating func look(_ place: CGPoint, inside: Bool, held: Bool, at now: TimeInterval) -> Verdict {
            guard inside, !held else {
                pace.forget()
                let since = seen ?? now
                seen = since
                return now - since > 1 ? .stop : .wait   // it left without a word
            }
            seen = now
            return pace.settled(place, at: now) ? .act : .wait
        }
    }

    // Off the panel: it closes for a pointer that has slowed somewhere else, or has been gone for a while at whatever
    // speed. One out and back in no time has slipped, and so most likely has one only just over the edge, which is given
    // longer. With a button held it has not left: a drawing is being dragged past the edge.
    struct Departure {
        static let slip: CGFloat = 12            // no further out than this
        static let grace: TimeInterval = 0.25    // for one so near
        static let brief: TimeInterval = 0.16    // for one further out that has slowed
        static let long: TimeInterval = 0.3      // for one still in a hurry
        private let share: Double                // of these, where closing is to be quicker or slower
        private var pace = Pace()
        private var left: TimeInterval?, back: TimeInterval?

        // Never under half: one out and back in less has hardly been anywhere.
        init(share: Double = 1) { self.share = max(share, 0.5) }

        // beyond: how far it is outside, 0 on the panel. ready: whether what is under way has come to its end.
        mutating func look(_ place: CGPoint, beyond: CGFloat, held: Bool, ready: Bool, at now: TimeInterval) -> Verdict {
            let settled = pace.settled(place, at: now)
            guard beyond > 0, !held else {
                left = nil
                let since = back ?? now
                back = since
                return now - since > 0.3 && !held ? .stop : .wait
            }
            back = nil
            let since = left ?? now
            left = since
            let wait = beyond <= Departure.slip ? Departure.grace : settled ? Departure.brief : Departure.long
            return ready && now - since >= wait * share ? .act : .wait
        }
    }
}
