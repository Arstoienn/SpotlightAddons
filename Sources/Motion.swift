import AppKit
import SwiftUI

// How things move, kept in one place so that they move alike. Nothing overshoots: a panel that opens
// for a pointer come to rest was not thrown. Only a drawing let go of while it is still being dragged
// or pinched carries on, as anything thrown does.
enum Motion {
    // As the Mac is set, in System Settings › Accessibility, asked each time.
    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    static let opening: TimeInterval = 0.32
    static let open = Animation.spring(duration: opening, bounce: 0)
    static let close = Animation.spring(duration: 0.24, bounce: 0)
    // When it has closed to within a fifth of a point. SwiftUI calls a spring complete at its duration,
    // when this one still has six points to go, and what is put in its place then is seen to jump.
    static let closed: TimeInterval = 0.4
    // A shade under the pointer: there at once, as the pointer is, and gone a little more slowly.
    static func shade(_ on: Bool) -> Animation? { on ? nil : .easeOut(duration: 0.16) }
}

// Watches the pointer for as long as there is something to decide, and does nothing until it has been (Pace).
final class Poise {
    private var timer: Timer?
    var isWatching: Bool { timer != nil }

    func stop() { timer?.invalidate(); timer = nil }
    // The run loop keeps the timer whether or not there is anything left for it to tell.
    deinit { timer?.invalidate() }

    // Once the pointer has slowed inside.
    func whenSlowed(inside: @escaping () -> Bool, _ act: @escaping () -> Void) {
        var arrival = Pace.Arrival()
        watch(act) { arrival.look(RowTargetView.pointer(), inside: inside(), held: NSEvent.pressedMouseButtons != 0, at: $0) }
    }

    // Once the pointer has gone. beyond: how far outside it is. ready: whether what is under way has come to its end,
    // which is waited for.
    func whenGone(beyond: @escaping () -> CGFloat, ready: @escaping () -> Bool, _ act: @escaping () -> Void) {
        var departure = Pace.Departure()
        watch(act) { departure.look(RowTargetView.pointer(), beyond: beyond(), held: NSEvent.pressedMouseButtons != 0, ready: ready(), at: $0) }
    }

    private func watch(_ act: @escaping () -> Void, _ look: @escaping (TimeInterval) -> Pace.Verdict) {
        stop()
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
            // Let go of while it was watching.
            guard let self else { return timer.invalidate() }
            let verdict = look(ProcessInfo.processInfo.systemUptime)
            if verdict != .wait { stop() }
            if verdict == .act { act() }
        }
        RunLoop.main.add(timer, forMode: .common)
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
