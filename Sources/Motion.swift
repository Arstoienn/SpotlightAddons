import AppKit
import SwiftUI

// How things move, kept in one place so that they move alike. Nothing overshoots: a panel that opens
// for a pointer come to rest was not thrown. Only a drawing let go of while it is still being dragged
// or pinched carries on, as anything thrown does.
enum Motion {
    // As the Mac is set, in System Settings › Accessibility, asked each time.
    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // What part of their time here opening and closing take, as chosen in the settings; everything belonging to them
    // keeps to it, so that quick or slow they are the same movement.
    static var share: Double { Pace.share(Prefs.speed) }
    static var opening: TimeInterval { 0.32 * share }
    static var open: Animation { .spring(duration: opening, bounce: 0) }
    static var close: Animation { .spring(duration: 0.24 * share, bounce: 0) }
    // When it has closed to within a fifth of a point. SwiftUI calls a spring complete at its duration,
    // when this one still has six points to go, and what is put in its place then is seen to jump.
    static var closed: TimeInterval { 0.4 * share }
    // A shade under the pointer: there at once, as the pointer is, and gone a little more slowly.
    static func shade(_ on: Bool) -> Animation? { on ? nil : .easeOut(duration: 0.16) }
}

// Watches the pointer for as long as there is something to decide, and does nothing until it has been (Pace). It is looked
// at from a thread of its own, so that no look is missed while the main one is making the panel ready: with a gap in what
// was seen, a pointer that turned round in it would seem to have stopped.
final class Poise {
    private struct Look { let at: TimeInterval, place: NSPoint, held: Bool }
    private static let queue = DispatchQueue(label: "Pointer", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var watches = 0      // counts each, so that looks still on their way from one that is over go for nothing
    var isWatching: Bool { timer != nil }

    func stop() { timer?.cancel(); timer = nil; watches += 1 }
    // The queue keeps the timer whether or not there is anything left for it to tell.
    deinit { timer?.cancel() }

    // Once the pointer has slowed inside. otherwise: it has gone without.
    func whenSlowed(inside: @escaping (NSPoint) -> Bool, _ act: @escaping () -> Void, otherwise: @escaping () -> Void = {}) {
        var arrival = Pace.Arrival()
        watch(act, otherwise) { arrival.look($0.place, inside: inside($0.place), held: $0.held, at: $0.at) }
    }

    // Once the pointer has gone. beyond: how far outside it is. ready: whether what is under way has come to its end,
    // which is waited for.
    func whenGone(beyond: @escaping (NSPoint) -> CGFloat, ready: @escaping () -> Bool, _ act: @escaping () -> Void) {
        var departure = Pace.Departure(share: Motion.share)
        watch(act, {}) { departure.look($0.place, beyond: beyond($0.place), held: $0.held, ready: ready(), at: $0.at) }
    }

    private func watch(_ act: @escaping () -> Void, _ otherwise: @escaping () -> Void, _ decide: @escaping (Look) -> Pace.Verdict) {
        stop()
        let mine = watches
        let take = { [weak self] (look: Look) in
            guard let self, mine == watches else { return }
            let verdict = decide(look)
            if verdict != .wait { stop() }
            if verdict == .act { act() } else if verdict == .stop { otherwise() }
        }
        let timer = DispatchSource.makeTimerSource(queue: Poise.queue)
        timer.schedule(deadline: .now(), repeating: 1.0 / 120, leeway: .milliseconds(1))
        timer.setEventHandler {
            let look = Look(at: ProcessInfo.processInfo.systemUptime, place: RowTargetView.pointer(), held: NSEvent.pressedMouseButtons != 0)
            DispatchQueue.main.async { take(look) }
        }
        timer.resume()
        self.timer = timer
    }
}

// What was being dragged when it was let go, carried on at the speed it had and slowing to a stop.
// step is given how far it has gone since. Anything done to it meanwhile takes it over: stop() first.
final class Momentum {
    private var timer: Timer?
    private static let drag = 5.5            // the speed falls to a third in under a fifth of a second
    static let least: CGFloat = 90           // points a second; slower than this it was put down, not thrown

    func stop() { timer?.invalidate(); timer = nil }
    deinit { timer?.invalidate() }

    func start(_ velocity: CGSize, _ step: @escaping (CGSize) -> Void) {
        stop()
        guard !Motion.reduced, hypot(velocity.width, velocity.height) > Momentum.least else { return }
        let from = Date()
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            let gone = Momentum.gone(Date().timeIntervalSince(from))
            step(CGSize(width: velocity.width * gone.distance, height: velocity.height * gone.distance))
            if hypot(velocity.width, velocity.height) * gone.speed < 6 { self?.stop() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // After so long, how far for each point a second it had, and what part of that speed is left.
    static func gone(_ t: TimeInterval) -> (distance: CGFloat, speed: CGFloat) {
        let left = exp(-drag * t)
        return ((1 - left) / drag, left)
    }

    // The speed at the end of a drag, over its last tenth of a second; none if the pointer had stopped.
    static func velocity(_ track: [(at: TimeInterval, place: NSPoint)], ending now: TimeInterval) -> CGSize {
        let recent = track.filter { now - $0.at < 0.1 }
        guard let first = recent.first, let last = recent.last, now - last.at < 0.05, last.at - first.at > 0.008 else { return .zero }
        let t = last.at - first.at
        return CGSize(width: (last.place.x - first.place.x) / t, height: (last.place.y - first.place.y) / t)
    }
}
