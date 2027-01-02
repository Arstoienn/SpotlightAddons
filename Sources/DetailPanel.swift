import AppKit
import SwiftUI

// The card, grown: resting the pointer on it opens the working in a glass panel that starts as
// the card and expands downwards over Spotlight; moving the pointer off shrinks it back into the
// card. It never takes the keyboard, so Spotlight stays open underneath and typing goes on
// reaching it.
//
// The window is full size from the start and never resized: resizing a window every frame makes
// AppKit lay out and redraw everything in it each time, and the animation stutters. Instead the
// working is laid out once, at full size, and only the glass shape over it grows and shrinks,
// which SwiftUI animates on the render server like Spotlight's own glass.
final class DetailPanel {
    private var panel: NSPanel?
    private var tracker: ExitTracker?
    private var model: DetailModel?
    private var onCollapsed: () -> Void = {}
    private var pinches: PinchForwarder?
    private let margin = Chrome.shadowRoom
    private var card = NSRect.zero      // the card it grew from
    private var room: CGFloat = 0       // as tall as the screen lets it be
    private var fitting: CGFloat = 0    // as tall as the working is, the page of it that is shown
    private var foot: CGFloat?          // Spotlight's bottom edge, when it is known
    private var least: CGFloat = 360    // over a Spotlight of its field alone, with no list to reach down to
    private var closing = false  // on its way back to the card
    private var opened = Date()  // when it last began to open
    private let leaving = Poise(), returning = Poise()
    private var resizes = 0
    private var turns = 0        // counts each start one way or the other, so that one overtaken does not finish
    var isOpen: Bool { panel != nil }

    // All of it that takes time, made before it is wanted: while the pointer is still coming to a stop on the card.
    private struct Made {
        let panel: NSPanel, model: DetailModel
        let place: Place
        let room: CGFloat, fitting: CGFloat, least: CGFloat
    }
    // What it is made to fit; with any of it changed, it is made again.
    private struct Place: Equatable { let card: NSRect, foot: CGFloat?, level: NSWindow.Level, pill: Bool }
    private var ready: (text: String, answer: CardText, details: Details, made: Made)?

    func prepare(_ text: String, _ answer: CardText, _ details: Details, from card: NSRect, spotlightBottom: CGFloat?, level: NSWindow.Level) {
        guard !isOpen else { return }
        ready = (text, answer, details, make(answer, details, Place(card: card, foot: spotlightBottom, level: level, pill: Chrome.pill)))
    }
    func prepared(_ text: String) -> (answer: CardText, details: Details)? { ready.flatMap { $0.text == text ? ($0.answer, $0.details) : nil } }
    func unprepare() { ready = nil }

    // onCovered: the panel is on screen, drawn, over the card, which can now be put away. Until
    // then both are up, so there is never a frame with neither.
    // spotlightBottom is the bottom edge of Spotlight's panel, in screen coordinates, when it is known.
    // text: what was typed, where it may have been prepared.
    func show(_ answer: CardText, _ details: Details, for text: String? = nil, from card: NSRect, spotlightBottom: CGFloat?, level: NSWindow.Level,
              onCovered: @escaping () -> Void, onCollapsed: @escaping () -> Void) {
        close(animated: false)
        self.onCollapsed = onCollapsed
        let place = Place(card: card, foot: spotlightBottom, level: level, pill: Chrome.pill)
        let made = ready.flatMap { $0.text == text && $0.made.place == place ? $0.made : nil } ?? make(answer, details, place)
        ready = nil
        (self.card, foot, room, fitting, least) = (card, spotlightBottom, made.room, made.fitting, made.least)
        let (panel, model) = (made.panel, made.model)
        model.contentChanged = { [weak self] in self?.fit(content: $0) }

        let tracker = ExitTracker { [weak self] in self?.left() }
        tracker.onReturn = { [weak self] in self?.returned() }
        self.tracker = tracker
        self.model = model
        self.panel = panel
        watchPointer()
        pinches = PinchForwarder(panel) { [weak self] in self?.glass.contains($0) ?? false }
        panel.orderFrontRegardless()
        guard !Motion.reduced else { return appear(panel, model, onCovered) }
        DispatchQueue.main.async { [weak self] in
            onCovered()
            self?.grow()
        }
    }

    private func make(_ answer: CardText, _ details: Details, _ place: Place) -> Made {
        let card = place.card, width = card.width
        let measure = NSHostingView(rootView: DetailContent(answer: answer, d: details, expanded: true).frame(width: width))
        let screen = NSScreen.screens.first { $0.frame.intersects(card) } ?? NSScreen.main
        let room = card.maxY - (screen?.visibleFrame.minY ?? 0) - 24
        // Down to Spotlight's bottom edge, whatever the working: none of Spotlight's list shows from
        // under the panel, and none of the panel hangs below Spotlight; a longer working scrolls
        // within it. Only where Spotlight is hardly taller than its field, which would leave the
        // working a slit, does the panel go on past it, as far as the working or the screen allows.
        // With the card below Spotlight there is nothing under the panel to cover.
        let fitting = measure.fittingSize.height
        // Tall enough for a drawing to be seen whole, with its title and the buttons under it, once scrolled to.
        // Astronomy's pages are each a drawing, or a list, by itself.
        let least: CGFloat = answer.isAstronomy || details.chromaticity != nil || details.sheets.contains(where: \.look.isMap) ? 600 : details.graph != nil || details.unitCircle != nil || details.argand != nil || details.diagram != nil || details.circuit != nil || details.bishop != nil ? 460 : 360
        let (height, onSpotlight) = DetailPanel.size(card, place.foot, room: room, fitting: fitting, least: least)
        let target = NSRect(x: card.minX, y: card.maxY - height, width: width, height: height)

        // Room round the glass for the shadow drawn by hand.
        let panel = NSPanel(contentRect: target.insetBy(dx: -margin, dy: -margin),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = place.level
        panel.backgroundColor = .clear
        panel.appearance = Chrome.appearance
        panel.isOpaque = false
        // It draws its own (PanelShadow), which moves with the glass and is the card's own when it is closed: the
        // system's would have to be worked out again at every frame, and could not become Spotlight's on the way.
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let model = DetailModel(cardHeight: card.height)
        model.height = height
        model.onSpotlight = onSpotlight
        let host = FirstMouseHostingView(rootView: ZStack(alignment: .topLeading) {
            // Above Spotlight: the card, and the gap of 8 points between it and Spotlight's top edge.
            PanelShadow(above: card.height + 8, margin: margin, width: card.width, model: model)
            ExpandingDetail(answer: answer, d: details, model: model).padding(margin)
        })
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        return Made(panel: panel, model: model, place: place, room: room, fitting: fitting, least: least)
    }

    // How tall it is open, and whether that is down to Spotlight's bottom edge, on which it then lies edge
    // for edge: its own shadow would fall on Spotlight's, darker where they meet and off at the corners.
    private func size(_ spotlightBottom: CGFloat?) -> (height: CGFloat, onSpotlight: Bool) {
        DetailPanel.size(card, spotlightBottom, room: room, fitting: fitting, least: least)
    }
    private static func size(_ card: NSRect, _ spotlightBottom: CGFloat?, room: CGFloat, fitting: CGFloat, least: CGFloat) -> (height: CGFloat, onSpotlight: Bool) {
        guard let spotlightBottom else { return (min(fitting, room), false) }
        let reach = card.maxY - spotlightBottom
        let height = min(max(reach, min(fitting, least)), room)
        return (height, height == reach)
    }

    // The glass open, on the screen: the window may for a moment be larger, as it grows or shrinks.
    private var glass: NSRect { NSRect(x: card.minX, y: card.maxY - (model?.height ?? 0), width: card.width, height: model?.height ?? 0) }

    // Spotlight's list has grown or shrunk under the open panel, as it does when its results come in after
    // the panel has opened: down to its new bottom edge, or back up to it. The window is as large as the
    // larger of the two while the glass moves, and only the glass moves.
    func follow(spotlightBottom: CGFloat?) {
        guard let panel, let model, !closing else { return }
        foot = spotlightBottom
        let (height, onSpotlight) = size(spotlightBottom)
        guard abs(height - model.height) > 1 || onSpotlight != model.onSpotlight else { return }
        func fit(_ height: CGFloat) {
            panel.setFrame(NSRect(x: card.minX, y: card.maxY - height, width: card.width, height: height).insetBy(dx: -margin, dy: -margin), display: true)
        }
        resizes += 1
        let mine = resizes, held = glass.contains(RowTargetView.pointer())
        fit(max(height, model.height))
        withAnimation(Motion.reduced ? nil : Motion.open) {
            model.height = height
            model.onSpotlight = onSpotlight
        }
        watchPointer()
        // Drawn in from under the pointer, it has been left, though no edge was crossed for AppKit to tell of. Not
        // where the pointer was never on it, as when Return opened it.
        if held { left() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2 * Motion.opening) { [weak self] in
            if let self, mine == resizes, self.panel === panel { fit(height) }
        }
    }

    // What is in it has become taller or shorter, as when another of its pages is chosen: the panel with it, by
    // the same rule as when it opened. But never drawn in from under the pointer, which would close it.
    private func fit(content: CGFloat) {
        guard let model, model.settled, !closing, abs(content - fitting) > 1 else { return }
        let before = fitting
        fitting = content
        let height = size(foot).height
        if height < model.height, RowTargetView.pointer().y < card.maxY - height + 12 { fitting = before } else { follow(spotlightBottom: foot) }
    }

    // The pointer is watched over the glass, and not the room about it.
    private func watchPointer() {
        guard let host = panel?.contentView, let tracker, let model else { return }
        for area in host.trackingAreas where area.owner === tracker { host.removeTrackingArea(area) }
        let top = host.isFlipped ? margin : host.bounds.height - margin - model.height
        host.addTrackingArea(NSTrackingArea(rect: NSRect(x: margin, y: top, width: card.width, height: model.height),
                                            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways], owner: tracker, userInfo: nil))
    }

    // Open from wherever it is: from the card, or from part of the way back to it.
    private func grow() {
        guard let model else { return }
        closing = false
        opened = Date()
        returning.stop()
        turns += 1
        let mine = turns
        withAnimation(Motion.open) {
            model.expanded = true
        } completion: { [weak self] in
            guard let self, mine == turns else { return }
            // Only now, at full size, does a scroller mean the working is longer than the panel.
            model.settled = true
            model.handsOver = false
        }
    }

    // With motion reduced, nothing grows: the panel is at its full size, and fades in over the card.
    private func appear(_ panel: NSPanel, _ model: DetailModel, _ onCovered: @escaping () -> Void) {
        panel.alphaValue = 0
        opened = Date()
        model.expanded = true
        model.settled = true
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.18 * Motion.share; panel.animator().alphaValue = 1 }, completionHandler: { [weak self] in
            // Not if it has been left or closed meanwhile: the card is then what is to be seen.
            if self?.panel === panel, self?.closing == false { onCovered() }
        })
    }

    // The way it came: back up into the card's shape, whose top it never stopped showing, so the
    // card can take over without a seam. It is still open until it is there: the pointer brought back
    // to it turns it round where it is, at the speed it has (returned).
    private func collapse() {
        guard let panel, let model, !closing else { return }
        closing = true
        leaving.stop()
        turns += 1
        let mine = turns
        model.settled = false
        guard !Motion.reduced else {
            onCollapsed()
            return close(animated: true)
        }
        let shrink = { [weak self] in
            guard let self, mine == turns else { return }
            withAnimation(Motion.close) { model.expanded = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + Motion.closed) { [weak self] in
                guard let self, mine == turns else { return }
                // The one for the other, at once: they are alike to the shadow, and nothing is seen to change. Faded
                // from one to the other, for as long as both were up there was glass on glass, and the whole flashed.
                onCollapsed()
                panel.alphaValue = 0
                forget()
                panel.orderOut(nil)
            }
        }
        // The card has to be there, unseen, before it can fade in.
        if model.scrolled {
            model.handsOver = true
            DispatchQueue.main.async(execute: shrink)
        } else {
            shrink()
        }
    }

    // The pointer over its edge: gone once it has slowed somewhere else (Pace), and until then the panel has not
    // stirred; nor does it turn back halfway through opening. Asked too when a pointer has opened it, which may have gone while
    // it was being made ready, before there was an edge to cross.
    func left() {
        guard panel != nil, !closing, !leaving.isWatching else { return }
        leaving.whenGone(beyond: { [weak self] p in
            guard let glass = self?.glass else { return 0 }
            return glass.contains(p) ? 0 : max(hypot(max(glass.minX - p.x, p.x - glass.maxX, 0), max(glass.minY - p.y, p.y - glass.maxY, 0)), 0.5)
        }, ready: { [weak self] in self.map { Date().timeIntervalSince($0.opened) > Motion.opening } ?? true }) { [weak self] in self?.collapse() }
    }

    // The pointer back over the panel while it closes: slowed on the card, which is what there is left to point at,
    // it opens again, and only passing over it does not.
    private func returned() {
        guard closing, !Motion.reduced, !returning.isWatching else { return }
        returning.whenSlowed(inside: { [weak self] pointer in
            guard let self, closing, let model else { return false }
            return glass.contains(pointer) && pointer.y > glass.maxY - model.cardHeight
        }, { [weak self] in self?.grow() })
    }

    private func forget() {
        turns += 1
        closing = false
        leaving.stop()
        returning.stop()
        panel = nil
        model = nil
        tracker = nil
        pinches = nil
    }

    // When Spotlight goes or moves, or what was typed changes, the panel goes too, without shrinking.
    func close(animated: Bool) {
        guard let panel else { return }
        forget()
        guard animated else { return panel.orderOut(nil) }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15 * Motion.share
            panel.animator().alphaValue = 0
        }, completionHandler: { panel.orderOut(nil) })
    }
}

// The card and the panel share their glass and its corners, and both windows draw the system's
// shadow round it.
enum Chrome {
    static let margin: CGFloat = 0
    // Whether Spotlight is in the look the new Siri gives it, a dark clear pill with its list apart from
    // it; the card and the panel are then of the same glass.
    static var pill: Bool {
        switch Prefs.look {
        case .automatic: found
        case .classic: false
        case .siri: true
        }
    }
    static var found = false     // so measured of Spotlight itself (SpotlightWatcher)
    static var radius: CGFloat { pill ? 33 : 26 }
    // The corners of what sits inside the panel, twelve points in from its edge: concentric with its own.
    static var inner: CGFloat { radius - 12 }
    // The glass: in the pill's look the card is round right round its ends, as Siri's field is, up to that
    // field's own 43 points.
    static func corner(_ height: CGFloat) -> CGFloat { pill ? min(43, height / 2) : radius }
    // Siri's look is dark on a light Mac as well, and so are the card and the panel in it.
    static var appearance: NSAppearance? { pill ? NSAppearance(named: .darkAqua) : nil }
    // height: the card's. Open, the panel keeps the card's own corners at the top, for its top never moves and is to
    // be the same edge before and after; at the foot it has those of Spotlight's list, on which it lies.
    static func shape(open: Bool, height: CGFloat) -> UnevenRoundedRectangle {
        let top = corner(height), foot = open ? radius : top
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: foot, bottomTrailingRadius: foot, topTrailingRadius: top, style: pill ? .circular : .continuous)
    }
    // Glass 64 points high or less is taken for a small control and turns dark over a dark page
    // behind it, light mode or not, where Spotlight's own glass keeps to the system's appearance.
    // A point or two more and the card keeps to it too.
    static let cardHeight: CGFloat = 66
    // Room round the glass for a shadow drawn by hand: until nothing of it is left, for where the window
    // ends it would be cut off in a line, seen on a white page.
    static let shadowRoom: CGFloat = 104
}

// The panel's shadow, drawn by hand. Closed, and open with nothing under it, it is the one the system draws round the
// card, so that where the card takes over from the panel nothing is seen to change; and it grows with the glass, a
// picture stretched across its middle. Where the open panel lies on Spotlight it is Spotlight's, wide and dark, round
// the part above Spotlight only: none of it falls inside the glass, and it fades out past Spotlight's top corners,
// where Spotlight's own carries on.
//
// Each is drawn once and kept: a blur this wide is slow, and the panel opens in a third of a second.
struct PanelShadow: View {
    let above: CGFloat       // from the top of the glass to Spotlight's top edge
    let margin: CGFloat
    let width: CGFloat
    let model: DetailModel

    var body: some View {
        let joined = model.expanded && model.onSpotlight
        ZStack(alignment: .top) {
            if let image = picture(joined: false) {
                let cap = margin + floor((model.cardHeight - 1) / 2), side = floor((image.size.width - 1) / 2)
                Image(nsImage: image).resizable(capInsets: EdgeInsets(top: cap, leading: side, bottom: cap, trailing: side), resizingMode: .stretch)
                    .frame(width: image.size.width, height: (model.expanded && !model.onSpotlight ? model.height : model.cardHeight) + 2 * margin)
                    .opacity(joined ? 0 : 1)
            }
            if let image = picture(joined: true) { Image(nsImage: image).opacity(joined ? 1 : 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }

    private func picture(joined: Bool) -> NSImage? {
        CastShadow.picture(CastShadow(joined: joined, above: above, margin: margin, width: width, card: model.cardHeight))
    }
}

private struct CastShadow: View {
    let joined: Bool         // to Spotlight's, and not the card's
    let above: CGFloat
    let margin: CGFloat
    let width: CGFloat       // of the glass
    let card: CGFloat

    @MainActor private static var kept: [String: NSImage] = [:]
    @MainActor static func picture(_ shadow: CastShadow) -> NSImage? {
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        let name = "\(shadow.joined) \(shadow.above) \(shadow.margin) \(shadow.width) \(shadow.card) \(scale) \(Chrome.pill)"
        if let image = kept[name] { return image }
        if kept.count > 12 { kept = [:] }
        let renderer = ImageRenderer(content: shadow)
        renderer.scale = scale
        kept[name] = renderer.nsImage
        return kept[name]
    }

    // Each a black of so much, blurred by so much, and so far down. The card's is as measured from the system's own
    // round it, which is the same on a light Mac and a dark one, and round a card and a panel; Spotlight's falls
    // further, and is dark enough to be seen over a dark page.
    private var falls: [(opacity: Double, radius: CGFloat, down: CGFloat)] {
        joined ? [(0.35, 1, 0), (0.2, 16, 4), (0.5, 44, 10)] : [(0.29, 8.2, 4)]
    }
    // Joined, no further than it has faded out by.
    private var height: CGFloat { joined ? margin + above + 1.5 * Chrome.radius : card + 2 * margin }

    var body: some View {
        Canvas { context, _ in
            let shape = Path(roundedRect: CGRect(x: margin, y: margin, width: width, height: joined ? above + 4 * Chrome.radius : card),
                             cornerRadius: Chrome.corner(card), style: Chrome.pill ? .circular : .continuous)
            // A shadow is gone at about its radius from the glass.
            for (opacity, radius, down) in falls {
                var shadow = context
                shadow.addFilter(.shadow(color: .black.opacity(opacity), radius: radius, x: 0, y: down))
                shadow.fill(shape, with: .color(.black))
            }
            context.blendMode = .destinationOut
            context.fill(shape, with: .color(.black))
        }
        .frame(width: width + 2 * margin, height: height)
        // Joined, it fades out down the round of Spotlight's corner, where Spotlight's own shadow comes in:
        // stopped at its top edge, it would leave a pale notch between the two.
        .mask {
            LinearGradient(stops: joined ? [.init(color: .black, location: 0), .init(color: .black, location: (margin + above) / height), .init(color: .clear, location: 1)]
                                       : [.init(color: .black, location: 0), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
        }
    }
}

extension View {
    // open: the panel, whose glass is thick enough to read the working through; the card's own is clear.
    // height: the card's, for its ends are round all the way.
    func spotlightGlass(open: Bool = false, height: CGFloat = Chrome.cardHeight, full: CGFloat = 0) -> some View {
        modifier(SpotlightGlass(open: open, height: height, full: full, pill: Chrome.pill))
    }
}

// Spotlight's own glass: frosted, or, in the look of the new Siri, obsidian.
private struct SpotlightGlass: ViewModifier {
    let open: Bool
    let height: CGFloat      // closed
    let full: CGFloat        // open
    let pill: Bool
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = Chrome.shape(open: open, height: height)
        glass(content, shape)
            // With contrast increased, an edge that can be seen on any page.
            .overlay { if contrast == .increased { shape.strokeBorder(Color.primary.opacity(0.6), lineWidth: 1).allowsHitTesting(false) } }
    }

    @ViewBuilder private func glass(_ content: Content, _ shape: UnevenRoundedRectangle) -> some View {
        if solid {
            // Nothing seen through it, with transparency reduced.
            content.background(pill ? Color(white: 0.11) : Color(nsColor: .windowBackgroundColor), in: shape)
        } else if pill {
            content
                .background(ObsidianShade(open: open).clipShape(shape))
                .glassEffect(open ? .regular : .clear, in: shape)
                .overlay(ObsidianEdge(open: open, height: height, full: full))
        } else {
            content.glassEffect(.regular, in: shape)
        }
    }
}

// The dark within the glass, as measured from Siri's own search field over a dark page and a white one:
// black at the top, letting through steadily more of the page below, to half of it at the bottom. Open,
// it is even, as Siri's list is.
struct ObsidianShade: View {
    let open: Bool

    var body: some View {
        ZStack {
            LinearGradient(stops: [(0, 1), (0.25, 0.86), (0.5, 0.72), (0.75, 0.58), (1, 0.47)].map { .init(color: .black.opacity($0.1), location: $0.0) },
                           startPoint: .top, endPoint: .bottom)
                .opacity(open ? 0 : 1)
            Color.black.opacity(open ? 0.45 : 0)
        }
    }
}

// The light on its edge. The card is lit from below: a bright line along the bottom, gone by the time
// the edge has turned upwards, with a glow just inside it, and at the top no line at all, the glass's
// own being covered. The open panel is lit along its top, as Siri's list is. It is one light, and as the panel opens
// it runs from the one place to the other: parted at the middle of the foot, up both sides, and met again at the middle
// of the top; and back the same way as it closes. It is only ever on the edge there is, never across what is in the
// panel, and never lower than the card's foot: once the panel has grown past that the foot has no light, and there is
// none on it again until it is back.
//
// At rest each look is a picture drawn once and kept, whose middle is stretched, its corners left as they are: drawn
// afresh at every step of the panel's opening, six gradients the size of the panel, it held the opening to a
// dozen steps a second. On its way the light is a few plain lines, which cost next to nothing.
struct ObsidianEdge: View {
    let open: Bool
    let height: CGFloat      // the card's
    let full: CGFloat        // the panel's
    var body: some View {
        EdgeLight(way: open ? 1 : 0, height: height, full: full)
            .clipped()
            .allowsHitTesting(false)
    }
}

private struct EdgeLight: View, Animatable {
    var way: Double          // how far the light has gone: 0 along the foot, 1 along the top
    let height: CGFloat      // the card's
    let full: CGFloat        // the panel's
    var animatableData: Double { get { way } set { way = newValue } }

    var body: some View {
        // How far the panel's foot is below the card's, and how much of the light that leaves there. Reckoned from how far
        // the glass has come, which goes by the same spring: asked how tall it is, SwiftUI says how tall it will be.
        // The last half point is the slowest, and no more than a pixel: it is taken as there, where the card will have it.
        let still = max(0, full - height) * max(0, way), below = still < 0.5 ? 0 : still, left = max(0, 1 - below / EdgeLight.gone), shown = height + min(below, EdgeLight.gone)
        // The picture it sets out from and the one it comes to, each given up for the lines, which there look the same.
        let foot = max(0, 1 - below), top = max(0, (way - 0.94) / 0.06)
        // Each laid over the same room by itself: side by side in a stack, the taller of the two, which cannot be
        // less than its corners, stretched the other past the card's top and bottom.
        Color.clear
            .overlay(alignment: .top) { picture(.closed).opacity(1 - way) }
            .overlay(alignment: .top) { picture(.open).opacity(way) }
            .overlay(alignment: .top) { picture(.foot).frame(height: height + below).opacity(foot) }
            .overlay(alignment: .top) { picture(.top).opacity(top) }
            .overlay(alignment: .top) {
                if way > 0, top < 1 {
                    lines(left).frame(height: height + below)
                        .frame(height: shown, alignment: .top)
                        .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.6), .init(color: .black.opacity(left), location: height / shown)],
                                               startPoint: .top, endPoint: .bottom) }
                        .opacity(1 - max(foot, top))
                        .transition(.identity)
                }
            }
    }
    private static let gone: CGFloat = 3      // by when the foot has none: drawn off it to the two sides, and back on from them

    @ViewBuilder private func picture(_ part: EdgePicture.Part) -> some View {
        if let image = EdgePicture.of(part, height: part.isOpen ? 140 : height, card: height) {
            let cap = min(56, floor((image.size.height - 1) / 2)), side = floor((image.size.width - 1) / 2)
            Image(nsImage: image).resizable(capInsets: EdgeInsets(top: cap, leading: side, bottom: cap, trailing: side), resizingMode: .stretch)
        }
    }

    // The line, of so many laid over one another, each stopping a little sooner round the turn, for it to fade; and the
    // glow inside it, of three.
    private func lines(_ left: CGFloat) -> some View {
        let corner = Chrome.corner(height), layers = EdgePicture.fade(turning: corner)
        return ZStack {
            ForEach(layers.indices, id: \.self) { run(layers[$0].past, 1, corner, left).foregroundStyle(.white.opacity(layers[$0].opacity)) }
            ForEach([1.5, 3, 5], id: \.self) { run(corner * 0.7, $0, corner, left).foregroundStyle(.white.opacity(0.05)) }
        }
    }
    private func run(_ past: CGFloat, _ width: CGFloat, _ corner: CGFloat, _ left: CGFloat) -> some View {
        EdgeRun(way: way, past: past, width: width, corner: corner, card: height, left: left).stroke(style: StrokeStyle(lineWidth: width))
    }
}

// The part of the edge the light is on, both sides of it alike.
private struct EdgeRun: Shape {
    let way: Double
    let past: CGFloat        // how far beyond the turn it reaches, along the edge
    let width: CGFloat
    let corner: CGFloat
    let card: CGFloat        // its height
    let left: CGFloat        // how much of the foot has light, from its two ends inwards

    nonisolated func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: width / 2, dy: width / 2), round = min(corner - width / 2, r.height / 2)
        guard round > 0, r.width > 2 * round else { return Path() }
        // From the middle of the top, by the right, to the middle of the foot.
        var side = Path()
        side.move(to: CGPoint(x: r.midX, y: r.minY))
        side.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.midY), radius: round)
        side.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.midX, y: r.maxY), radius: round)
        side.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        let along = r.width / 2 - round, length = 2 * along + round * .pi + (r.height - 2 * round)
        // Its two ends, measured from the top as they are on the card, however far down the panel goes.
        let whole = length - (rect.height - card), upper = (whole - along) * (1 - way) - past, lower = along + past + (whole - along) * (1 - way)
        let part = side.trimmedPath(from: min(1, max(0, upper / length)), to: min(lower, length - along * (1 - left)) / length)
        return Path { $0.addPath(part); $0.addPath(part, transform: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * r.midX, ty: 0)) }
    }
}

private struct EdgePicture: View {
    // closed and open: what is there whatever the light does. foot and top: the light, at the one place and the other.
    enum Part { case closed, open, foot, top
        var isOpen: Bool { self == .open || self == .top }
    }
    let part: Part
    let height: CGFloat      // of the picture
    let card: CGFloat        // of the card, whose corners the top has

    @MainActor private static var kept: [String: NSImage] = [:]
    @MainActor static func of(_ part: Part, height: CGFloat, card: CGFloat) -> NSImage? {
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2, name = "\(part) \(height) \(card) \(scale) \(Chrome.pill)"
        if let image = kept[name] { return image }
        let renderer = ImageRenderer(content: EdgePicture(part: part, height: height, card: card).frame(width: 121, height: height))
        renderer.scale = scale
        kept[name] = renderer.nsImage
        return kept[name]
    }

    // How bright the line is so many points in from the lit edge.
    private static let line: [(CGFloat, Double)] = [(0, 0.46), (3, 0.36), (10, 0.12), (22, 0.02), (34, 0)]

    // The same, for a light that runs along the edge: how far past the start of the turn each of its layers goes, and
    // how much each adds, laid over those that go further.
    static func fade(turning corner: CGFloat) -> [(past: CGFloat, opacity: Double)] {
        func bright(_ y: CGFloat) -> Double {
            guard let k = line.indices.dropFirst().first(where: { line[$0].0 >= y }) else { return 0 }
            let (a, b) = (line[k - 1], line[k])
            return a.1 + (b.1 - a.1) * Double((y - a.0) / (b.0 - a.0))
        }
        let ends: [CGFloat] = [34, 22, 15, 10, 6, 3, 0]
        return zip(ends, ends.dropFirst()).map { far, near in
            (corner * acos(1 - min((far + near) / 2, corner) / corner), (bright(near) - bright(far)) / (1 - bright(far)))
        }
    }

    // Light from the lit edge inwards, as far as each point, in points.
    private func fading(_ stops: [(CGFloat, Double)]) -> LinearGradient {
        LinearGradient(stops: stops.map { .init(color: .white.opacity($0.1), location: min(1, $0.0 / height)) },
                       startPoint: part.isOpen ? .top : .bottom, endPoint: part.isOpen ? .bottom : .top)
    }

    var body: some View {
        let shape = Chrome.shape(open: part.isOpen, height: card)
        ZStack {
            switch part {
            case .closed:
                shape.strokeBorder(Color.black, lineWidth: 1.5)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.45), .init(color: .clear, location: 0.75)],
                                         startPoint: .top, endPoint: .bottom))
            case .open:
                shape.strokeBorder(fading([(0, 0), (22, 0), (34, 0.06)]), lineWidth: 1)
            case .foot, .top:
                // The glow: lines laid over one another, each a point further in.
                ForEach(1..<6) { shape.strokeBorder(fading([(0, 0.035), (6, 0.03), (16, 0)]), lineWidth: CGFloat($0)) }
                shape.strokeBorder(fading(EdgePicture.line), lineWidth: 1)
            }
        }
    }
}

// How far open the panel is. expanded drives the glass; settled says the opening has finished.
@Observable final class DetailModel {
    let cardHeight: CGFloat
    var height: CGFloat = 0        // of the glass, open
    var onSpotlight = false        // down to Spotlight's bottom edge, and drawn with the shadow above it only
    var expanded = false
    var settled = false
    // Whether the working is scrolled away from its top, where the card is; and, as the panel closes from
    // there, that the card is to come in over it.
    @ObservationIgnored var scrolled = false
    @ObservationIgnored var contentChanged: (CGFloat) -> Void = { _ in }   // how tall all that is in it is
    var handsOver = false
    init(cardHeight: CGFloat) { self.cardHeight = cardHeight }
}

// The working at its full size, behind glass that is the card's height when closed and the
// panel's when open; everything outside the glass is clipped away.
struct ExpandingDetail: View {
    let answer: CardText
    let d: Details
    let model: DetailModel

    var body: some View {
        GeometryReader { geometry in
            DetailView(answer: answer, d: d, model: model, fill: model.height)
                .frame(width: geometry.size.width, height: model.height, alignment: .top)
                // Open, the glass is thickened, so that Spotlight's list under it does not show through
                // (glass on glass); closed, it is the card's own.
                .background(.background.opacity(model.expanded ? 0.55 : 0))
                .frame(height: model.expanded ? model.height : model.cardHeight, alignment: .top)
                .clipShape(Chrome.shape(open: model.expanded, height: model.cardHeight))
                .spotlightGlass(open: model.expanded, height: model.cardHeight, full: model.height)
                .overlay(WindowRim(shape: Chrome.shape(open: model.expanded, height: model.cardHeight), joined: model.expanded && model.onSpotlight))
        }
    }
}

// What the system draws along the edge of a window that it draws a shadow round, as the card's is: a faint light just
// inside it, and just outside it a fine dark line. The panel draws its own shadow, and so these with it: without them
// the card's edge changed as it took the panel's place.
private struct WindowRim: View {
    let shape: UnevenRoundedRectangle
    let joined: Bool         // to Spotlight, whose shadow has a line of its own
    var body: some View {
        shape.strokeBorder(.white.opacity(0.066), lineWidth: 1)
            .overlay(shape.strokeBorder(.white.opacity(0.016), lineWidth: 1.5))
            .overlay(shape.inset(by: -0.5).strokeBorder(.black.opacity(joined ? 0 : 0.73), lineWidth: 0.5))
            .overlay(shape.inset(by: -1).strokeBorder(.black.opacity(joined ? 0 : 0.17), lineWidth: 0.5))
            .allowsHitTesting(false)
    }
}

// The panel is never key, so without this the first click of a drag on the graph would be spent
// making it so.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class ExitTracker: NSResponder {
    let onExit: () -> Void
    init(_ onExit: @escaping () -> Void) {
        self.onExit = onExit
        super.init()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func mouseExited(with event: NSEvent) { onExit() }
    override func mouseEntered(with event: NSEvent) { onReturn() }
    override func mouseMoved(with event: NSEvent) { onReturn() }

    var onReturn: () -> Void = {}
}

// The graph's mouse and trackpad, taken in AppKit, where they arrive even though the panel is
// never the key window: drag, pinch, double-click. Only a pinch zooms: the wheel and two-finger
// scrolling go on to the panel, which scrolls past the graph as it does past everything else.
struct GraphInput: NSViewRepresentable {
    var onDrag: (CGSize) -> Void
    var onDragEnd: () -> Void
    var onZoom: (Double, CGPoint) -> Void   // factor (under 1 zooms in) and where, from the top left
    var onReset: () -> Void
    var onGrab: () -> Void = {}             // pressed, before it is known to be a drag: whatever is moving stops
    var onFling: (CGSize) -> Void = { _ in }   // let go of while moving, at so many points a second
    var onClick: (CGPoint) -> Void = { _ in }  // pressed and let go of in one place

    func makeNSView(context: Context) -> GraphInputView { GraphInputView() }
    func updateNSView(_ view: GraphInputView, context: Context) { view.input = self }
}

final class GraphInputView: PinchedView {
    var input: GraphInput?
    private var start: NSPoint?
    private var dragged = false
    private var track: [(at: TimeInterval, place: NSPoint)] = []

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        input?.onGrab()
        start = point(event)
        dragged = false
        track = []
        NSCursor.closedHand.push()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let p = point(event)
        track = track.suffix(20) + [(event.timestamp, p)]
        // A hand that only clicks trembles by a point or so.
        guard dragged || hypot(p.x - start.x, p.y - start.y) > 2 else { return }
        dragged = true
        input?.onDrag(CGSize(width: p.x - start.x, height: p.y - start.y))
    }

    override func mouseUp(with event: NSEvent) {
        guard start != nil else { return }
        start = nil
        NSCursor.pop()
        input?.onDragEnd()
        // Two clicks go back to the first view, told when the second is let go: one drag straight after another
        // is counted as a second click too, and is a drag all the same.
        if dragged { input?.onFling(Momentum.velocity(track, ending: event.timestamp)) } else if event.clickCount == 2 { input?.onReset() } else { input?.onClick(point(event)) }
    }

    // A drag that is on, which counts from where it began, begins again from here.
    override func zoom(_ factor: Double, about point: CGPoint) {
        input?.onZoom(factor, point)
        if dragged, start != nil, let last = track.last { input?.onDragEnd(); start = last.place }
    }
}

// A drawing that zooms when pinched, and goes on zooming for a moment at the speed it had when the fingers leave
// the trackpad, as it goes on moving when it is thrown. Two fingers laid on it, or a press, stop it.
//
// A pinch on the trackpad goes only to the app in front, which while the panel is open is Spotlight, not this
// one; so the panel listens for pinches everywhere and hands them on (PinchForwarder).
class PinchedView: NSView {
    private let coast = Momentum()
    private var track: [(at: TimeInterval, place: NSPoint)] = []
    private var spread: CGFloat = 0   // how far this pinch has gone, in points: so many for each e times nearer
    private static let each: CGFloat = 300

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    func point(_ event: NSEvent) -> NSPoint { convert(event.locationInWindow, from: nil) }

    // factor: under 1 is nearer. The point is from the top left.
    func zoom(_ factor: Double, about point: CGPoint) {}

    // Where the pointer is not on the drawing, it is about the middle of it.
    func pinch(_ magnification: CGFloat, _ phase: NSEvent.Phase, at windowPoint: NSPoint, time: TimeInterval) {
        coast.stop()
        let p = convert(windowPoint, from: nil), about = bounds.contains(p) ? p : CGPoint(x: bounds.midX, y: bounds.midY)
        if phase.contains(.began) { (track, spread) = ([], 0) }
        if magnification != 0, magnification > -0.9 {
            spread += log(1 + magnification) * PinchedView.each
            track = track.suffix(20) + [(time, NSPoint(x: spread, y: 0))]
            zoom(1 / (1 + Double(magnification)), about: about)
        }
        guard phase.contains(.ended) else { return }
        var gone: CGFloat = 0
        coast.start(Momentum.velocity(track, ending: time)) { [weak self] now in
            guard let self, window != nil, NSEvent.pressedMouseButtons == 0 else { self?.coast.stop(); return }
            zoom(exp(-Double((now.width - gone) / PinchedView.each)), about: about)
            gone = now.width
        }
        track = []
    }

    override func mouseDown(with event: NSEvent) { coast.stop() }
    override func scrollWheel(with event: NSEvent) {
        if event.phase.contains(.mayBegin) { coast.stop() }
        super.scrollWheel(with: event)
    }
}

// While the panel is open: each pinch made with the pointer on it, though sent to Spotlight, zooms a drawing
// in it: the one under the pointer, or else the nearest that is in view, since the pointer that opened the panel
// is still where the card was. It is the same drawing from the start of a pinch to its end. The pinches
// are read from a listening event tap, which only looks: Spotlight still gets each one. (A global NSEvent
// monitor does not see them.)
final class PinchForwarder {
    private weak var panel: NSPanel?
    private let isOver: (NSPoint) -> Bool   // on the glass, and not in the room round it for the shadow
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private weak var target: PinchedView?

    init(_ panel: NSPanel, isOver: @escaping (NSPoint) -> Bool) {
        self.panel = panel
        self.isOver = isOver
        let mask = CGEventMask(1) << 29   // gestures, of which a pinch is one
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<PinchForwarder>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            } else if let pinch = NSEvent(cgEvent: event), pinch.type == .magnify {
                me.hand(pinch.magnification, pinch.phase, pinch.timestamp)
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                          eventsOfInterest: mask, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            Log.note("no event tap for pinches: Accessibility is not granted")
            return
        }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func hand(_ magnification: CGFloat, _ phase: NSEvent.Phase, _ time: TimeInterval) {
        guard let panel, panel.isVisible else { return }
        let point = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
        if phase.contains(.began) || target == nil {
            target = isOver(NSEvent.mouseLocation) ? drawing(at: point) : nil
            if phase.contains(.began) { Log.note(target == nil ? "pinched: no drawing to zoom" : "pinched") }
        }
        target?.pinch(magnification, phase, at: point, time: time)
        if phase.contains(.ended) || phase.contains(.cancelled) { target = nil }
    }

    private func drawing(at point: NSPoint) -> PinchedView? {
        guard let content = panel?.contentView else { return nil }
        // hitTest is asked in the coordinates of what the view is in, which here run up and not down as the view's
        // own do: asked in those, a pinch went to whatever was as far from the other end of the panel.
        var view = content.hitTest(content.superview?.convert(point, from: nil) ?? point)
        while let v = view, !(v is PinchedView) { view = v.superview }
        if let under = view as? PinchedView { return under }
        func all(_ v: NSView) -> [PinchedView] { (v as? PinchedView).map { [$0] } ?? v.subviews.flatMap(all) }
        // How far the part of it that is in view is from the pointer, up or down.
        func away(_ v: PinchedView) -> CGFloat { let r = v.convert(v.visibleRect, to: nil); return max(r.minY - point.y, point.y - r.maxY, 0) }
        return all(content).filter { $0.visibleRect.height > 60 }.min { away($0) < away($1) }
    }

    deinit {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    }
}

// MARK: - Content

// Until the panel has finished opening it is shorter than what is in it only because it is still
// growing, and a scroller would come and go for nothing.
struct DetailView: View {
    let answer: CardText
    let d: Details
    let model: DetailModel
    let fill: CGFloat   // the panel's height, which the working is stretched to where it is shorter
    // Whether there is more of the working above what is shown, and below it.
    @State private var more = Edges(above: false, below: false)
    private struct Edges: Equatable { var above: Bool, below: Bool }
    // How high the command along the foot is, which is of more lines the more options are on.
    @State private var bar = CommandBar.room
    private var extra: CGFloat { d.draft == nil ? 0 : max(0, bar - CommandBar.room) }

    var body: some View {
        ScrollView { DetailContent(answer: answer, d: d, expanded: model.expanded, measured: { model.contentChanged($0 + extra) }).padding(.bottom, extra).frame(minHeight: fill, alignment: .top) }
            .scrollIndicators(model.settled ? .automatic : .hidden)
            .scrollDisabled(!model.settled)
            .onScrollGeometryChange(for: Edges.self) {
                Edges(above: $0.contentOffset.y + $0.contentInsets.top > 1, below: $0.visibleRect.maxY < $0.contentSize.height - 1)
            } action: { _, now in
                if model.expanded { model.scrolled = now.above }
                more = now
            }
            // What goes on past the glass fades out at its edge, and is not cut through.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(more.above ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: 20)
                    Color.black
                    // Gone before it is behind the command along the foot, where there is one.
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(more.below || d.draft != nil ? 0 : 1), location: d.draft == nil ? 1 : 0.22)], startPoint: .top, endPoint: .bottom)
                        .frame(height: d.draft == nil ? 20 : max(bar, CommandBar.room) + 14)
                }
                .animation(.easeOut(duration: 0.15), value: more)
            }
            .overlay(alignment: .bottom) {
                if let draft = d.draft { CommandBar(draft: draft).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bar = $0 }.opacity(model.expanded ? 1 : 0) }
            }
            // Closed from further down, the working fades out where it stands and the card fades in at
            // the top, so that what the glass closes on is the card: not the foot of a graph, with the card
            // put in its place all at once at the end.
            .animation(.easeOut(duration: 0.14 * Motion.share)) { $0.opacity(model.handsOver && !model.expanded ? 0 : 1) }
            .overlay(alignment: .top) {
                if model.handsOver {
                    CardFace(answer: answer).allowsHitTesting(false)
                        .animation(.easeOut(duration: 0.2 * Motion.share)) { $0.opacity(model.expanded ? 0 : 1) }
                }
            }
    }
}

// The compact card starts the opening animation. Astronomy expands into a result and its
// supporting data. The standard working keeps the card above its steps, solutions and graph.
struct DetailContent: View {
    let answer: CardText
    let d: Details
    var expanded = true
    var measured: (CGFloat) -> Void = { _ in }   // told how tall it is, without what it is stretched by
    @State private var shown = DetailContent.still
    // Set by the preview tool, which draws the panel once into a picture: everything in place
    // from the start, with nothing left to rise in.
    static var still = false
    // The page of Astronomy's working it opens on, for the preview tool to draw each; the first otherwise.
    static var astronomyPage = 0

    var body: some View {
        let foot = 8 + (d.draft == nil ? 0 : CommandBar.room)      // clear of the command along the foot
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if let order = answer.activity {
                    ActivityFace(order: order, hint: answer.solution.approx, rows: answer.shownRows, open: expanded, panel: true)
                } else { CardFace(answer: answer, showInput: !expanded) }
                if answer.activity != nil {
                } else if answer.isAstronomy {
                    if expanded { AstronomyWorkingView(answer: answer, details: d, shown: shown) }
                } else {
                    standardWorking
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured($0 + 14 + SettingsButton.height + foot) }

            Spacer(minLength: 14)
            HStack {
                // Under all that it copies, and in a place of its own: no line of the working is under it.
                if answer.activity == nil, let written = d.written(notes: answer.notes) { WholeCopy(copy: LineCopy(written)) }
                Spacer()
                SettingsButton()
            }
            .opacity(shown ? 1 : 0)
            .padding(.horizontal, 12)
            .padding(.bottom, foot)
        }
        // As it opens, and not as it is made, which is before.
        .onChange(of: expanded, initial: true) { if expanded { shown = true } }
    }

    private var standardWorking: some View {
        let working = d.presentation
        return VStack(alignment: .leading, spacing: 14) {
            // Of what was only looked up there is no working, and what was typed is in the heading already.
            if !working.steps.isEmpty || d.sheets.isEmpty { section("Working", index: 0) {
                CopyRow(copy: LineCopy(d.equation)) {
                    labelled("Input") {
                        MathText(math: d.equation, size: 19)
                        ForEach(answer.notes, id: \.self) { note in
                            Text(note).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                // Each step numbered, so that one can be pointed to: 1. Factorising.
                ForEach(Array(working.steps.enumerated()), id: \.offset) { i, step in
                    CopyRow(copy: step.math.map { LineCopy($0) }) {
                        labelled("\(i + 1). \(step.label)") {
                            if let math = step.math { MathText(math: math, size: 19) }
                            if let note = step.note {
                                Text(subscripted(note, size: 13)).font(.system(size: 13)).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            } }

            if d.sheets.isEmpty { section(working.solutionTitle, index: 1) {
                // A periodic function's dozen go in columns, so the graph stays in view.
                if d.solutions.count > 3, d.whole == nil {
                    // Wide enough for the longest, an angle with its degrees after it.
                    let widest = CGFloat(d.solutions.map(\.plain.count).max() ?? 0) * 11.5
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: max(180, widest)), alignment: .leading)], alignment: .leading, spacing: 0) {
                        ForEach(Array(d.solutions.enumerated()), id: \.offset) { _, solution in
                            CopyRow(copy: LineCopy(solution)) { MathText(math: solution, size: 20) }
                        }
                    }
                } else {
                    // The answer is what the panel is for: larger than the working above it.
                    // One value over several lines is set smaller, so that its lines are all of a
                    // size, and each of them copies the whole.
                    ForEach(Array(d.solutions.enumerated()), id: \.offset) { _, solution in
                        // The answer larger than the working, unless it is a long one, which at that size
                        // would be a term to a line: then the size of the working.
                        let long = Typesetter.box(solution, 26).width > 900
                        let size: CGFloat = d.whole != nil ? 15 : long ? 19 : 26
                        CopyRow(copy: LineCopy(solution, whole: d.whole)) {
                            MathText(math: solution, size: size)
                        }
                    }
                }
                if let note = working.solutionNote {
                    Text(subscripted(note, size: 13)).font(.system(size: 13)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                }
                if let note = d.note {
                    Text(note).font(.system(size: 13)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                }
            } }

            ForEach(Array(d.sheets.enumerated()), id: \.offset) { i, sheet in
                section(sheet.title, index: i) {
                    switch sheet.look {
                    case .about: AboutBlock(rows: sheet.rows)
                    case .map: PublicAddress()
                    case .country(let code): CountryMap(code: code)
                    case .facts: Facts(rows: sheet.rows)
                    case .switches, .choice:
                        if let draft = d.draft {
                            let width = min(176, 14 + 8 * CGFloat(sheet.rows.map(\.label.count).max() ?? 0))
                            ForEach(Array(sheet.rows.enumerated()), id: \.offset) { k, row in SwitchRow(row: row, k: k, choice: sheet.look == .choice, width: width, draft: draft) }
                        }
                    case .rows:
                        ForEach(Array(sheet.rows.enumerated()), id: \.offset) { _, row in
                            CopyRow(copy: LineCopy(t(""), whole: row.text), verticalPadding: 7) {
                                VStack(alignment: .leading, spacing: 4) {
                                    if !row.label.isEmpty { Text(verbatim: row.label).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                                    Text(verbatim: row.text).font(.system(size: row.code ? 13 : 15, design: row.code ? .monospaced : .default)).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    if let note = sheet.note {
                        Text(note).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16).padding(.top, 2)
                    }
                }
            }
            if let (picture, fingerprint) = d.bishop {
                section("As ssh-keygen shows it", index: 2) {
                    CopyRow(copy: LineCopy(t(""), whole: fingerprint + "\n" + picture)) {
                        VStack(alignment: .leading, spacing: 10) {
                            BishopView(fingerprint: fingerprint, picture: picture)
                            Text("The fingerprint, and the drunken bishop’s walk over it: one step along a diagonal for every two bits, from S to E. Of a key, ssh-keygen writes its kind in the upper edge.")
                                .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if let table = d.truthTable {
                section("Truth table", index: 2) {
                    TruthTableView(table: table, probe: d.probe)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(.quaternary.opacity(0.5)))
                }
            }
            if let circuit = d.circuit {
                section("Circuit", index: 3) {
                    CircuitDiagram(layout: circuit, probe: d.probe)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(.quaternary.opacity(0.5)))
                }
            }
            if let chromaticity = d.chromaticity {
                section("CIE 1931 chromaticity", index: 2) {
                    ChromaticityDiagram(diagram: chromaticity)
                }
            }
            if let argand = d.argand {
                section("Argand diagram", index: 3) {
                    ArgandView(argand: argand)
                        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
                        .background(RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(.quaternary.opacity(0.5)))
                }
            }
            if let circle = d.unitCircle {
                section("Unit circle", index: 3) {
                    UnitCircleView(circle: circle)
                        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
                        .background(RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(.quaternary.opacity(0.5)))
                }
            }
            if let graph = d.graph {
                section("Graph", index: 3) {
                    Plot(graph: graph)
                        .background(RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(.quaternary.opacity(0.5)))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)   // the working a step apart from the answer above it
    }

    private func section<Content: View>(_ title: String, index: Int, @ViewBuilder content: () -> Content) -> some View {
        WorkingSection(title: title, index: index, shown: shown, content: content)
    }

    private func labelled<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        Labelled(label, content: content)
    }
}

// An option with its switch, 0 or 1, as an input of a logic circuit has (CircuitView.swift), and worked as one is: a
// click anywhere on it switches it, and what it writes in the command below is lit. Of commands, one is on at a time.
private struct SwitchRow: View {
    let row: Sheet.Row
    let k: Int
    let choice: Bool
    let width: CGFloat
    let draft: CommandDraft
    @State private var pressed = false

    var body: some View {
        let on = choice ? draft.chosen == k : draft.on.contains(k)
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            SwitchBadge(on: on).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
            if choice {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: row.text).font(.system(size: 13, design: .monospaced)).fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: row.label).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(verbatim: row.label).font(.system(size: 13, weight: .medium, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7).frame(width: width, alignment: .leading)
                Text(verbatim: row.text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(pressed ? 0.08 : 0)))
        .contentShape(Rectangle())
        .overlay(ClickTarget(pressed: $pressed) {
            if choice { draft.chosen = k } else if on { draft.on.remove(k) } else { draft.on.insert(k) }
        })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

// The command as it stands, along the foot of the panel however far it is scrolled: what each switch that is on has
// written lit, as a wire that carries 1 is. A click anywhere on it copies it.
private struct CommandBar: View {
    static let room: CGFloat = 74
    let draft: CommandDraft

    var body: some View {
        CopyRow(copy: LineCopy(t(""), whole: draft.text), horizontalPadding: 14, verticalPadding: 11, iconRoom: 42) {
            draft.parts.enumerated().reduce(Text("")) { line, part in
                line + Text(verbatim: (part.offset > 0 ? " " : "") + part.element.text).foregroundStyle(part.element.lit ? Color.accentColor : Color.primary)
            }
            .font(.system(size: 13, weight: .medium, design: .monospaced))
            .fixedSize(horizontal: false, vertical: true)
        }
        // Circular: a continuous corner as large as half the bar draws its border past its ends.
        .background(RoundedRectangle(cornerRadius: 19, style: .circular).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .circular).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .padding(12)
    }
}

// So many facts, each beside what it is a fact of.
private struct Facts: View {
    let rows: [Sheet.Row]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                CopyRow(copy: LineCopy(t(""), whole: row.text), verticalPadding: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.label).font(.system(size: 13)).foregroundStyle(.secondary).frame(width: 84, alignment: .leading)
                        Text(verbatim: row.text).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// The address others see this Mac by, on a map, and each form of it under that to be copied.
private struct PublicAddress: View {
    private let whereabouts = Whereabouts.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            AddressMap(whereabouts: whereabouts)
            ForEach([("IPv4", whereabouts.state.four), ("IPv6", whereabouts.state.six)], id: \.0) { name, address in
                // Room kept for both from the first, so that nothing moves as they come.
                CopyRow(copy: address.map { LineCopy(t(""), whole: $0) }, verticalPadding: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(name).font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 36, alignment: .leading)
                        Text(verbatim: address ?? (whereabouts.state.done ? "None" : "…")).font(.system(size: 13, design: .monospaced)).foregroundStyle(address == nil ? .secondary : .primary)
                    }
                }
            }
        }
    }
}

// What a thing is, in a sentence, and the lesser facts of it small beneath, all one block: a click on the address of
// its page opens it.
private struct AboutBlock: View {
    let rows: [Sheet.Row]
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                if i == 0 { Text(verbatim: row.text).font(.system(size: 17)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 3) }
                else if let url = URL(string: row.text), row.label == "Homepage", url.scheme?.hasPrefix("http") == true {
                    line(row.text).underline().overlay(ClickTarget { NSWorkspace.shared.open(url) }).help("Open in the browser")
                } else { line(row.label.isEmpty ? row.text : row.label + ": " + row.text).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func line(_ s: String) -> Text { Text(verbatim: s).font(.system(size: 12)).foregroundStyle(.secondary) }
}

// A titled section of the working, its rows straight on the glass as Spotlight's results are; each
// one rises a moment after the one above it. Every kind of working is laid out in these.
private struct WorkingSection<Content: View>: View {
    var title: String?
    var index = 0
    let shown: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .opacity(shown ? 1 : 0)
        .offset(y: shown || Motion.reduced ? 0 : 10)
        .animation(Motion.reduced ? nil : .spring(duration: 0.36 * Motion.share, bounce: 0).delay((0.04 + 0.03 * Double(index)) * Motion.share), value: shown)
    }
}

// Copies all of the working at once: clicked, copied in the other form by a right-click, and by Return, as a row is. But
// it is a button at the foot of the panel, as tall as the one at the other end of it, and like that one is underlined under
// the pointer, and not lit, and fainter as it is pressed.
private struct WholeCopy: View {
    let copy: LineCopy
    var body: some View {
        CopyRow(copy: copy, horizontalPadding: 10, verticalPadding: (SettingsButton.height - 18) / 2, iconRoom: 18, isButton: true) {
            Text("Copy Working").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
        }
        .fixedSize()
        .help("Copy the input, every step and the answer")
    }
}

// A line of the working under its small grey name: "2. Splitting the middle term", "Best period".
private struct Labelled<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(subscripted(label, size: 12)).font(.system(size: 12)).foregroundStyle(.secondary)
            content
        }
    }
}

// The card's grey choice of pages, as Spotlight's own pills: the page shown filled in, the others
// plain; grey, as what the pointer chooses is, where what the keyboard chooses is blue. Clicked in
// AppKit, as the panel is never key.
//
// The rule for pages: a working whose parts are different kinds of thing to look at (a result, a
// picture, how it was worked out, where its data come from) has pages, as Astronomy's does; a working
// that reads as one argument from the top down (an equation: its steps, its solutions, its graph) is one
// page.
private struct PageBar<Page: Hashable>: View {
    struct Item: Identifiable {
        let page: Page
        let title: String
        var id: String { title }
    }
    let items: [Item]
    @Binding var selection: Page
    @State private var pressed: String?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let on = item.page == selection
                Text(item.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(on ? .primary : .secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background { Capsule().fill(.quaternary).opacity(on ? 1 : pressed == item.id ? 0.7 : 0) }
                    .contentShape(Capsule())
                    .overlay(ClickTarget(pressed: Binding(get: { pressed == item.id }, set: { pressed = $0 ? item.id : nil })) { selection = item.page })
                    .accessibilityElement()
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(3)
        .background(Capsule().fill(.quaternary.opacity(0.45)))
    }
}

// Astronomy's working, in the same sections and lines as every other: under the card, its pages, so
// that a result with a picture, many values and a long method is never one crowded column. The result
// first, with what was typed above it; then its picture, if it has one; then how it was worked out;
// then the model and where its data come from.
private struct AstronomyWorkingView: View {
    let answer: CardText
    let details: Details
    let shown: Bool
    @State private var page: Page?

    enum Page: Hashable { case result, picture, working, source }

    private var working: AstronomyWorking? { details.astronomyWorking }
    private var results: [AstronomyWorking.Row] { working?.results ?? [] }
    private var picture: AstroDiagram? { details.diagram.flatMap { $0.hasVisual ? $0 : nil } }

    private var pages: [PageBar<Page>.Item] {
        var pages = [PageBar<Page>.Item(page: .result, title: "Result")]
        if let picture { pages.append(.init(page: .picture, title: picture.title)) }
        if working != nil || !details.steps.isEmpty { pages.append(.init(page: .working, title: "Working")) }
        if working != nil || details.note != nil { pages.append(.init(page: .source, title: "Source")) }
        return pages
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let page = self.page ?? pages[min(DetailContent.astronomyPage, pages.count - 1)].page
            if pages.count > 1 {
                PageBar(items: pages, selection: Binding(get: { page }, set: { self.page = $0 }))
                    .padding(.leading, 12)
                    .opacity(shown ? 1 : 0)
                    .animation(.easeOut(duration: 0.2 * Motion.share).delay(0.04 * Motion.share), value: shown)
            }
            VStack(alignment: .leading, spacing: 14) {
                switch page {
                case .result: resultPage
                case .picture: picturePage
                case .working: workingPage
                case .source: sourcePage
                }
            }
            .id(page)
            .transition(.opacity)
        }
        .animation(.easeOut(duration: 0.15), value: page)
        .padding(.horizontal, 12)
    }

    // MARK: Pages

    @ViewBuilder private var resultPage: some View {
        let typed = details.equation.plain
        let shownQuery = typed.count > 280 ? String(typed.prefix(280)) + "…" : typed
        WorkingSection(index: 0, shown: shown) {
            CopyRow(copy: LineCopy(details.equation, whole: typed)) {
                Labelled("Input") {
                    MathText(math: AstronomyWorkingText.call(shownQuery), size: 19)
                }
            }
            if results.isEmpty {
                CopyRow(copy: LineCopy(.text(answer.solution.exact), whole: answer.solution.exact)) {
                    Text(AstronomyWorkingText.shown(answer.solution.exact)).font(.system(size: 26)).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                // The answer larger than the rest where it is one value, as Solutions has it.
                rows(results, size: results.count == 1 ? 26 : 19)
            }
        }
    }

    @ViewBuilder private var picturePage: some View {
        if let picture {
            WorkingSection(index: 0, shown: shown) {
                AstroDiagramView(diagram: picture)
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(.quaternary.opacity(0.5)))
            }
        }
    }

    @ViewBuilder private var workingPage: some View {
        if let working {
            if !working.inputs.isEmpty {
                WorkingSection(title: "Inputs", index: 0, shown: shown) { rows(working.inputs, size: 17) }
            }
            WorkingSection(title: "Method", index: 1, shown: shown) {
                CopyRow(copy: LineCopy(.text(working.formula), whole: working.formula)) {
                    // Typeset where it can be read, t₀ = ∫₀∞ dz/[(1+z)H(z)] with the integral's limits above
                    // and below its sign; a formula that is all words stays as the text it is.
                    Labelled("Formula") {
                        if let math = AstronomyFormula.math(working.formula) {
                            MathText(math: math, size: 19)
                        } else {
                            Text(subscripted(working.formula, size: 19)).font(.system(size: 19)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                substitution(working)
                rows(working.intermediates, size: 17)
            }
            if !working.constants.isEmpty {
                WorkingSection(title: "Constants", index: 2, shown: shown) { rows(working.constants, size: 17) }
            }
        } else if !details.steps.isEmpty {
            WorkingSection(title: "Method", index: 0, shown: shown) {
                ForEach(Array(details.steps.enumerated()), id: \.offset) { i, step in
                    CopyRow(copy: step.math.map { LineCopy($0) }) {
                        Labelled("\(i + 1). \(step.label)") {
                            if case .text(let text)? = step.math {
                                Text(verbatim: text).font(.system(size: 17))
                            } else if let math = step.math {
                                MathText(math: math, size: 19)
                            }
                            if let note = step.note {
                                Text(verbatim: note).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var sourcePage: some View {
        if let working {
            WorkingSection(title: "Model", index: 0, shown: shown) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: AstronomyWorkingText.sentence(working.model)).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(working.notes.enumerated()), id: \.offset) { _, note in
                        Text(verbatim: AstronomyWorkingText.sentence(note)).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            if let url = URL(string: working.source), let host = url.host {
                WorkingSection(title: "Source", index: 1, shown: shown) {
                    Link(host, destination: url)
                        .font(.system(size: 15))
                        .overlay(ClickTarget { NSWorkspace.shared.open(url) })
                        .help(working.source)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
            }
        }
        // The engine's note is mostly the model's own, already given above.
        if let note = details.note, !(working?.notes.contains(note) ?? false) {
            WorkingSection(title: "Notes", index: 2, shown: shown) {
                Text(verbatim: note).font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
        }
    }

    // The numbers the formula was worked with: each value looked up, under what it is, with the letter
    // it stands for where the formula has been worked through; then the formula with them in.
    @ViewBuilder private func substitution(_ working: AstronomyWorking) -> some View {
        let worked = AstronomySubstitution.work(working)
        let shown: [(symbol: String?, used: AstronomyWorking.Used)] = worked.map { $0.assigned.map { (Optional($0.symbol), $0.used) } }
            ?? working.values.map { (nil, $0) }
        ForEach(Array(shown.enumerated()), id: \.offset) { _, entry in
            let number = AstronomySubstitution.written(entry.used.value, figures: 6) + (entry.used.unit.isEmpty ? "" : " " + entry.used.unit)
            let line = (entry.symbol.map { $0 + " = " } ?? "") + number
            CopyRow(copy: LineCopy(.text(line), whole: line)) {
                Labelled(AstronomyWorkingText.label(entry.used.label)) {
                    if let symbol = entry.symbol, let math = AstronomyFormula.math(symbol) {
                        MathText(math: .row([math, .text(" = " + number)]), size: 17)
                    } else {
                        Text(subscripted(line, size: 17)).font(.system(size: 17)).monospacedDigit()
                    }
                }
            }
        }
        if let worked {
            CopyRow(copy: LineCopy(worked.line)) {
                Labelled("Substituting the values") {
                    MathText(math: worked.line, size: 19)
                }
            }
        }
    }

    // MARK: Lines

    // Each value a line of its own under its name, copying the value as the engine gave it.
    private func rows(_ rows: [AstronomyWorking.Row], size: CGFloat) -> some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            CopyRow(copy: LineCopy(.text(row.value), whole: row.value)) {
                Labelled(AstronomyWorkingText.name(row.name)) {
                    Text(AstronomyWorkingText.shown(row.value)).font(.system(size: size)).monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail = row.detail, !detail.isEmpty {
                        Text(AstronomyWorkingText.shown(detail)).font(.system(size: 13)).foregroundStyle(.secondary).monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// What a line of the panel copies: its LaTeX, or the line as it is shown. One value over several
// lines (a digest) has no LaTeX, and each of its lines copies the whole.
struct LineCopy {
    var latex: String?
    var text: String

    init(_ math: Math, whole: String? = nil) {
        latex = whole == nil ? math.latex : nil
        text = whole ?? math.plain
    }

    // All of a working.
    init(_ written: Written) { (latex, text) = (written.markdown, written.text) }
}

// A line of the panel. Maths can't be selected like text, so the line copies itself: it is lit
// while the pointer is on it, as Spotlight lights its rows, with the copy sign at its end; a click
// copies it as chosen on the Clipboard page, and its menu offers either. A line with nothing to
// copy (a step that is only a sentence) is neither lit nor clicked.
private struct CopyRow<Content: View>: View {
    let copy: LineCopy?
    var horizontalPadding: CGFloat = 16
    var verticalPadding: CGFloat = 10
    var iconRoom: CGFloat? = nil   // how wide a place the copy sign has where it is always shown
    var isButton = false           // words to be pressed, and no line of the working: underlined, and not lit
    @ViewBuilder let content: Content
    @State private var hovering = false
    @State private var pressed = false
    @State private var copied = false
    @State private var generation = 0

    var body: some View {
        HStack(spacing: 8) {
            content.buttonLine(isButton && hovering).frame(maxWidth: .infinity, alignment: .leading)
            if copy != nil {
                CopyMark(done: copied)
                .frame(minWidth: iconRoom)
                .opacity(iconRoom != nil || hovering || copied ? 1 : 0)
            }
        }
        .opacity(isButton && pressed ? 0.5 : 1)
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, verticalPadding)
        .background {
            RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous)   // concentric with the panel's corners
                .fill(.quaternary)
                .opacity(hovering && copy != nil && !isButton ? 1 : 0)
                // Darker the moment it is pressed, not once it is let go.
                .overlay { RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(Color.primary.opacity(pressed && !isButton ? 0.1 : 0)) }
        }
        .overlay {
            if let copy { RowTarget(copy: copy, hovering: $hovering, pressed: $pressed, copied: didCopy) }
        }
        .animation(Motion.shade(hovering), value: hovering)
        .animation(Motion.shade(pressed), value: pressed)
        .animation(.easeOut(duration: 0.15), value: copied)
    }

    private func didCopy() {
        copied = true
        generation += 1
        let mine = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { if generation == mine { copied = false } }
    }
}

// The row's pointer and clicks, taken in AppKit: the panel is never key, where SwiftUI would not
// see them.
struct RowTarget: NSViewRepresentable {
    let copy: LineCopy?
    @Binding var hovering: Bool
    @Binding var pressed: Bool
    var copied: () -> Void = {}
    var action: (() -> Void)? = nil   // what a click does, where it is not to copy

    func makeNSView(context: Context) -> RowTargetView { RowTargetView() }
    func updateNSView(_ view: RowTargetView, context: Context) {
        view.copy = copy
        view.onHover = { hovering = $0 }
        view.onPress = { if pressed != $0 { pressed = $0 } }
        view.copied = copied
        view.action = action
    }
}

final class RowTargetView: NSView {
    var copy: LineCopy?
    var onHover: (Bool) -> Void = { _ in }
    var onPress: (Bool) -> Void = { _ in }
    var copied: () -> Void = {}
    var action: (() -> Void)?
    private(set) var inside = false
    private var watching: NSObjectProtocol?
    // Where the pointer is on the screen: the real one, or a test's.
    nonisolated(unsafe) static var pointer: () -> NSPoint = { NSEvent.mouseLocation }

    // The pointer's own place decides, not only its crossing the row's edge, which AppKit tells only
    // when the pointer moves: the working scrolled under a pointer held still takes the shade off every
    // row it is not on, and puts it on the one it is.
    private func hover(_ now: Bool) {
        // There is one pointer, and so one row lit: a row that was never told the pointer had left it,
        // having moved from under it as the panel opened, is put out by the next.
        if now, let other = RowTargetView.lit, other !== self {
            other.inside = false
            other.onHover(false)
        }
        if now { RowTargetView.lit = self } else if RowTargetView.lit === self { RowTargetView.lit = nil }
        guard now != inside else { return }
        inside = now
        onHover(now)
    }
    nonisolated(unsafe) private static weak var lit: RowTargetView?

    // Return copies the row the pointer is on, as a click on it does. False when it is on none.
    static func copyLit() -> Bool {
        lit?.look()
        guard let row = lit, row.copy != nil, row.window?.isVisible == true else { return false }
        row.put(asLatex: Prefs.copyLatex)
        return true
    }

    // On it: inside the row's own box, and where the scroll view shows it. (visibleRect is no help here:
    // inside SwiftUI's scroll view it is the whole of what is shown, row or not.)
    func look() {
        guard let window, !isHiddenOrHasHiddenAncestor else { return hover(false) }
        let screen = RowTargetView.pointer()
        let inWindow = window.convertPoint(fromScreen: screen)
        let shown = enclosingScrollView.map { $0.contentView.bounds.contains($0.contentView.convert(inWindow, from: nil)) } ?? true
        hover(window.frame.contains(screen) && shown && bounds.contains(convert(inWindow, from: nil)))
    }

    // The working's scroll view tells when its content has moved, by the wheel, the trackpad or its
    // momentum, after it has: each row looks again then.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let watching { NotificationCenter.default.removeObserver(watching) }
        watching = nil
        guard window != nil else { return hover(false) }
        guard let clip = enclosingScrollView?.contentView else { return }
        clip.postsBoundsChangedNotifications = true
        watching = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.look() }
        }
    }

    deinit { if let watching { NotificationCenter.default.removeObserver(watching) } }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onPress(true) }
    // Drawn off the row, a press is taken back, and brought back to it, is on again.
    override func mouseDragged(with event: NSEvent) { onPress(bounds.contains(convert(event.locationInWindow, from: nil))) }
    override func mouseUp(with event: NSEvent) {
        onPress(false)
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        if let action { action() } else { put(asLatex: Prefs.copyLatex) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let copy else { return nil }
        let menu = NSMenu()
        if copy.latex != nil { menu.addItem(withTitle: "Copy LaTeX", action: #selector(copyLatex), keyEquivalent: "").target = self }
        menu.addItem(withTitle: copy.latex == nil ? "Copy" : "Copy as Text", action: #selector(copyText), keyEquivalent: "").target = self
        return menu
    }

    @objc private func copyLatex() { put(asLatex: true) }
    @objc private func copyText() { put(asLatex: false) }

    private func put(asLatex: Bool) {
        guard let copy else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString((asLatex ? copy.latex : nil) ?? copy.text, forType: .string)
        copied()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        // The row's own box, and not .inVisibleRect, which here would be all that is shown.
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways], owner: self))
        // Moved or resized, and the area that would have told of the pointer leaving gone with it: looked
        // at again, once SwiftUI has finished laying the panel out.
        DispatchQueue.main.async { [weak self] in self?.look() }
    }

    override func mouseEntered(with event: NSEvent) { look() }
    override func mouseMoved(with event: NSEvent) { look() }
    override func mouseExited(with event: NSEvent) { look() }
}

// Each curve or line in the graph, the first solid, the next dashed, then dotted, crossing at the
// marked points, which are labelled with where they are, over the two axes. As in Desmos: drag
// to move about, pinch to zoom, double-click to go back; scrolling scrolls the panel. Monochrome, in the label
// colour, so it sits in the glass like the text does. Where a curve jumps (tan x, 1/x) its line
// is broken rather than drawn up the asymptote.
struct Plot: View {
    let graph: Graph

    // Drawn again only for another view of it or another size, and not each time it is moved, as it is at every
    // step of the panel's opening.
    private struct Drawing: View, Equatable {
        let key: [Double]
        let graph: UUID
        let draw: (inout GraphicsContext) -> Void
        nonisolated static func == (a: Drawing, b: Drawing) -> Bool { a.key == b.key && a.graph == b.graph }
        var body: some View { Canvas { context, _ in draw(&context) } }
    }

    // Dashes long and dark enough not to be taken for the grid, which is solid and faint.
    private static let styles: [(opacity: Double, dash: [CGFloat])] = [(0.95, []), (0.75, [7, 4]), (0.75, [2.5, 4]), (0.75, [9, 3, 2.5, 3])]
    private func style(_ i: Int) -> (opacity: Double, dash: [CGFloat]) { graph.curves[i].asymptote ? (0.55, [5, 5]) : Plot.styles[i % Plot.styles.count] }

    @State private var view: (x: ClosedRange<Double>, y: ClosedRange<Double>)?
    @State private var gestureStart: (x: ClosedRange<Double>, y: ClosedRange<Double>)?
    // The plot's height over its width, as drawn, so that a unit across and a unit up are the same.
    @State private var aspect: Double = 0.5

    var body: some View {
        let (xs, ys) = view ?? initial()
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                    let plot = CGRect(origin: .zero, size: geometry.size)
                    // Every curve drawn here, each as whole paths in screen points, so that a dash is the
                    // same length at any zoom and runs on unbroken along the curve; and drawn from the same
                    // view as the axes at every frame, so that they never part, moving or still.
                    Drawing(key: [xs.lowerBound, xs.upperBound, ys.lowerBound, ys.upperBound, Double(plot.width), Double(plot.height)], graph: graph.id) { context in
                        var written = axes(context, plot, xs, ys), drawn = [[CGPoint]](repeating: [], count: graph.curves.count)
                        // Dashes grow and shrink with the curve, so that each stays on the same stretch of it
                        // as the graph is zoomed, and are halved or doubled in number when that would
                        // make them half as long again as they should be, or too short.
                        let unit = Double(plot.width) / span(xs), size = Dashes.size(unit)
                        for (i, curve) in graph.curves.enumerated() {
                            let dash = style(i).dash.map { $0 * size }, opacity = style(i).opacity
                            func stroke(_ context: GraphicsContext, _ paths: [(path: Path, phase: CGFloat)], _ strength: Double) {
                                for (path, phase) in paths {
                                    do { path.forEach { if case .move(let p) = $0 { drawn[i].append(p) } else if case .line(let p) = $0 { drawn[i].append(p) } } }
                                    context.stroke(path, with: .color(Color.primary.opacity(opacity * strength)),
                                                   style: StrokeStyle(lineWidth: curve.asymptote ? 1.25 : 2.5, lineCap: .butt, lineJoin: .round, dash: dash, dashPhase: phase.remainder(dividingBy: max(1, dash.reduce(0, +)))))
                                }
                            }
                            // A straight line, and its dashes even from end to end.
                            if curve.asymptote, case .function(let f) = curve.shape {
                                let ends = [xs.lowerBound, xs.upperBound].map { x in f(x).isFinite ? x : 0 }
                                func at(_ x: Double) -> CGPoint { CGPoint(x: plot.minX + (x - xs.lowerBound) / span(xs) * plot.width, y: plot.minY + (ys.upperBound - (f(x).isFinite ? f(x) : f(x - 1e-9 * span(xs)))) / span(ys) * plot.height) }
                                let (p, q, o) = (at(ends[0]), at(ends[1]), at(0))
                                if ends[0] < ends[1] { stroke(context, [(Path { $0.move(to: p); for k in 1...60 { $0.addLine(to: CGPoint(x: p.x + (q.x - p.x) * CGFloat(k) / 60, y: p.y + (q.y - p.y) * CGFloat(k) / 60)) } }, hypot(p.x - o.x, p.y - o.y) * (p.x < o.x ? -1 : 1))], 1) }
                                continue
                            }
                            guard case .function(let f) = curve.shape, let shading = Shading.of(f, xs, ys, width: Double(plot.width)) else {
                                stroke(context, paths(curve.shape, plot, xs, ys, dashed: !dash.isEmpty), 1)
                                continue
                            }
                            // Too close together to be told apart: shaded, the lines fading out (Shading).
                            func across(_ x: Double) -> CGFloat { plot.minX + (x - xs.lowerBound) / span(xs) * plot.width }
                            var region = Path()
                            for outline in shading.outlines(ys, least: 2 * span(ys) / Double(plot.height)) {
                                region.addLines(outline.map { CGPoint(x: across(Double($0.x)), y: plot.minY + (ys.upperBound - Double($0.y)) / span(ys) * plot.height) })
                                region.closeSubpath()
                            }
                            let lined = shading.lined.flatMap { x -> [(path: Path, phase: CGFloat)] in
                                let shown = max(x.lowerBound, xs.lowerBound)...max(min(x.upperBound, xs.upperBound), max(x.lowerBound, xs.lowerBound))
                                return shown.upperBound > shown.lowerBound ? paths(curve.shape, plot, xs, ys, dashed: !dash.isEmpty, only: shown) : []
                            }
                            for stretch in shading.stretches {
                                var part = context
                                let x0 = across(stretch.xs.lowerBound)
                                part.clip(to: Path(CGRect(x: x0, y: plot.minY, width: across(stretch.xs.upperBound) - x0, height: plot.height)))
                                part.fill(region, with: .color(Color.primary.opacity(0.3 * opacity * (1 - stretch.lines))))
                                if stretch.lines > 0 { stroke(part, lined, stretch.lines) }
                            }
                        }
                        dots(context, plot, xs, ys)
                        if graph.points.count <= 4 { written += label(&context, plot, xs, ys, drawn, clearOf: written) }
                        // Nor beside a point where two of them meet, where it would be the name of either.
                        let meetings = graph.points.map { CGRect(x: plot.minX + (Double($0.x) - xs.lowerBound) / span(xs) * plot.width - 18, y: plot.minY + (ys.upperBound - Double($0.y)) / span(ys) * plot.height - 18, width: 36, height: 36) }
                        name(context, plot, drawn, clearOf: written + meetings)
                    }
                    .equatable()
                    .allowsHitTesting(false)
                    GraphInput(
                        onDrag: { translation in
                            let start = gestureStart ?? (xs, ys)
                            gestureStart = start
                            view = (shift(start.x, -translation.width / plot.width * span(start.x)),
                                    shift(start.y, translation.height / plot.height * span(start.y)))
                        },
                        onDragEnd: { gestureStart = nil },
                        onZoom: { factor, point in
                            halt()
                            // About the point under the pointer, which stays where it is, as in Desmos.
                            // From the latest view: pinch events can come faster than redraws.
                            let (cx, cy) = view ?? (xs, ys)
                            let x = cx.lowerBound + (point.x - plot.minX) / plot.width * span(cx)
                            let y = cy.upperBound - (point.y - plot.minY) / plot.height * span(cy)
                            view = (scale(cx, factor, about: x, x: true), scale(cy, factor, about: y, x: false))
                        },
                        onReset: { glide(to: nil) },
                        onGrab: { halt() },
                        onFling: { velocity in
                            let start = view ?? (xs, ys)
                            momentum.start(velocity) { gone in
                                view = (shift(start.x, -gone.width / plot.width * span(start.x)), shift(start.y, gone.height / plot.height * span(start.y)))
                            }
                        })
                    Color.clear
                        .onAppear { if plot.width > 0 { aspect = Double(plot.height / plot.width) } }
                        .onChange(of: plot.size) { _, size in if size.width > 0 { aspect = Double(size.height / size.width) } }
                        .allowsHitTesting(false)
            }
            .frame(height: 320)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: Chrome.inner, topTrailingRadius: Chrome.inner, style: .continuous))

            HStack(spacing: 16) {
                ZoomControls.Hint().opacity(view == nil ? 1 : 0)
                Spacer(minLength: 0)
                ZoomControls(moved: view != nil, zoomIn: { zoom(0.6) }, zoomOut: { zoom(1 / 0.6) }, reset: { glide(to: nil) })
            }
            .padding(.leading, 14)
            .padding(.trailing, 10)
            .padding(.bottom, 10)
        }
    }

    // The grid over the whole of the box, a line to every whole step and a fainter one between, and the
    // numbers along the axes; along the edge, where an axis is out of sight.
    // What is written is given back, for the points' labels to keep clear of; a number a curve runs through is left out.
    private func axes(_ context: GraphicsContext, _ plot: CGRect, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>) -> [CGRect] {
        func across(_ x: Double) -> CGFloat { plot.minX + (x - xs.lowerBound) / span(xs) * plot.width }
        func down(_ y: Double) -> CGFloat { plot.minY + (ys.upperBound - y) / span(ys) * plot.height }
        func line(_ a: CGPoint, _ b: CGPoint) -> Path { Path { $0.move(to: a); $0.addLine(to: b) } }
        func upright(_ x: CGFloat) -> Path { line(CGPoint(x: x, y: plot.minY), CGPoint(x: x, y: plot.maxY)) }
        func level(_ y: CGFloat) -> Path { line(CGPoint(x: plot.minX, y: y), CGPoint(x: plot.maxX, y: y)) }
        let h = Ticks(xs, over: plot.width, apart: 78), v = Ticks(ys, over: plot.height, apart: 58)
        var fine = Path(), whole = Path()
        for x in h.fine { fine.addPath(upright(across(x))) }
        for y in v.fine { fine.addPath(level(down(y))) }
        for x in h.values where x != 0 { whole.addPath(upright(across(x))) }
        for y in v.values where y != 0 { whole.addPath(level(down(y))) }
        context.stroke(fine, with: .color(.primary.opacity(0.045)), lineWidth: 0.5)
        context.stroke(whole, with: .color(.primary.opacity(0.13)), lineWidth: 0.5)
        var both = Path(); both.addPath(upright(across(0))); both.addPath(level(down(0)))
        context.stroke(both, with: .color(.primary.opacity(0.5)), lineWidth: 1)

        func text(_ s: String) -> GraphicsContext.ResolvedText { context.resolve(Text(s).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)) }
        let titled = graph.titles != nil, foot = plot.maxY - (titled ? 38 : 20), row = min(max(down(0) + 4, plot.minY + 6), foot)
        var right = -CGFloat.infinity, written: [CGRect] = []
        func write(_ s: GraphicsContext.ResolvedText, _ r: CGRect) {
            guard !crossed(r.insetBy(dx: -1, dy: 1), plot, xs, ys) else { return }
            context.draw(s, in: r); written.append(r)
        }
        for x in h.values where x != 0 {
            let s = text(h.text(x)), size = s.measure(in: plot.size), at = across(x) - size.width / 2
            guard at > plot.minX + 6, at + size.width < plot.maxX - 6, at > right + 8 else { continue }
            write(s, CGRect(origin: CGPoint(x: at, y: row), size: size)); right = at + size.width
        }
        for y in v.values where y != 0 {
            let s = text(v.text(y)), size = s.measure(in: plot.size), top = down(y) - size.height / 2
            let left = min(max(across(0) - size.width - 6, plot.minX + 14), plot.maxX - size.width - 14)
            // Clear of the corners, the titles, and the numbers across.
            guard top > plot.minY + (titled ? 32 : 12), top + size.height < plot.maxY - 6, down(0) > plot.maxY || down(0) < plot.minY ? abs(top - row) > size.height : true else { continue }
            write(s, CGRect(origin: CGPoint(x: left, y: top), size: size))
        }
        if plot.contains(CGPoint(x: across(0) - 12, y: row + 10)), plot.contains(CGPoint(x: across(0), y: down(0))) {
            let s = text("0"), size = s.measure(in: plot.size)
            write(s, CGRect(origin: CGPoint(x: across(0) - size.width - 6, y: row), size: size))
        }
        if let titles = graph.titles {
            context.draw(text(titles.y), at: CGPoint(x: plot.minX + 16, y: plot.minY + 15), anchor: .topLeading)
            context.draw(text(titles.x), at: CGPoint(x: plot.maxX - 14, y: plot.maxY - 4), anchor: .bottomTrailing)
        }
        return written
    }

    // The marked points, over the curves: a dot with the panel's dark round it, so that it stands off the line.
    private func dots(_ context: GraphicsContext, _ plot: CGRect, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>) {
        for p in graph.points where xs.contains(Double(p.x)) && ys.contains(Double(p.y)) {
            let c = CGPoint(x: plot.minX + (Double(p.x) - xs.lowerBound) / span(xs) * plot.width, y: plot.minY + (ys.upperBound - Double(p.y)) / span(ys) * plot.height)
            context.fill(Path(ellipseIn: CGRect(x: c.x - 6.5, y: c.y - 6.5, width: 13, height: 13)), with: .style(.background))
            context.fill(Path(ellipseIn: CGRect(x: c.x - 4.5, y: c.y - 4.5, width: 9, height: 9)), with: .color(.primary))
        }
    }

    // Whether a curve runs through the rectangle: at one of its points, or from above it to below.
    private func crossed(_ r: CGRect, _ plot: CGRect, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>) -> Bool {
        func place(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: plot.minX + (x - xs.lowerBound) / span(xs) * plot.width, y: plot.minY + (ys.upperBound - y) / span(ys) * plot.height)
        }
        for curve in graph.curves {
            switch curve.shape {
            case .vertical(let x):
                if (r.minX...r.maxX).contains(place(x, 0).x) { return true }
            case .function(let f):
                var above = false, below = false
                for k in 0...12 {
                    let x = xs.lowerBound + (r.minX + r.width * CGFloat(k) / 12 - plot.minX) / plot.width * span(xs)
                    let y = place(x, f(x)).y
                    guard y.isFinite else { continue }
                    if y < r.minY - 2 { above = true } else if y > r.maxY + 2 { below = true } else { return true }
                }
                if above && below { return true }
            case .implicit, .samples:
                break
            }
        }
        return false
    }

    // Each marked point's coordinates beside it: up and to the right for choice, and otherwise
    // whichever corner is clear of the other labels, the other points and the curves, or a line
    // further up. One with nowhere clear to go is left out rather than written over another.
    private func label(_ context: inout GraphicsContext, _ plot: CGRect, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>, _ drawn: [[CGPoint]], clearOf written: [CGRect]) -> [CGRect] {
        func place(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: plot.minX + (x - xs.lowerBound) / span(xs) * plot.width, y: plot.minY + (ys.upperBound - y) / span(ys) * plot.height)
        }
        let marks = graph.points.map { place(Double($0.x), Double($0.y)) }
        var taken = written
        for (i, point) in graph.points.enumerated().sorted(by: { $0.element.x < $1.element.x }) where plot.contains(marks[i]) {
            // To three places, as near as is read off a graph; the working has the rest.
            func short(_ v: Double) -> String { abs(v) >= 0.01 && abs(v) < 1e5 ? decimal((v * 1000).rounded() / 1000) : decimal(v) }
            let text = context.resolve(Text("(" + short(Double(point.x)) + ", " + short(Double(point.y)) + ")")
                .font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(.primary))
            let size = text.measure(in: plot.size), gap: CGFloat = 9, at = marks[i]
            // At a corner of it, then square to a side of it, then the same a little further off. Away from another
            // point close by, whose own it might be taken for.
            let crowded = marks.enumerated().contains { $0.offset != i && $0.element.x > at.x && $0.element.x - at.x < size.width + 2 * gap && abs($0.element.y - at.y) < 40 }
            let (near, far) = crowded ? (at.x - gap - size.width, at.x + gap) : (at.x + gap, at.x - gap - size.width)
            let (above, below, level, middle) = (at.y - gap - size.height, at.y + gap, at.y - size.height / 2, at.x - size.width / 2)
            let first: [(CGFloat, CGFloat)] = [(near, above), (near, below), (far, above), (far, below), (near + (crowded ? -4 : 4), level), (far + (crowded ? 4 : -4), level), (middle, above - 3), (middle, below + 3)]
            let places = (first + first.map { x, y in (x + (x < middle ? -9 : x > middle ? 9 : 0), y + (y < level ? -15 : y > level ? 15 : 0)) }).map { CGRect(origin: CGPoint(x: $0.0, y: $0.1), size: size) }
            let asked = zip(drawn, graph.curves).filter { !$0.1.asymptote }.map(\.0)
            func clear(_ r: CGRect, of curves: [[CGPoint]]) -> Bool {
                plot.contains(r) && !taken.contains { $0.insetBy(dx: -3, dy: -1).intersects(r) }
                    && !marks.enumerated().contains { $0.offset != i && r.insetBy(dx: -7, dy: -7).contains($0.element) }
                    && !Plot.runs(curves, through: r.insetBy(dx: -2, dy: 0))
            }
            guard let rect = places.first(where: { clear($0, of: drawn) }) ?? places.first(where: { clear($0, of: asked) }) ?? places.first(where: { clear($0, of: []) }) else { continue }
            taken.append(rect)
            context.draw(text, in: rect)
        }
        return taken
    }

    // Whether any of the curves, as they were drawn, passes through the rectangle: any stretch between two of its
    // points, cut to the rectangle's sides one after another, that has something left.
    private static func runs(_ drawn: [[CGPoint]], through r: CGRect) -> Bool {
        drawn.contains { line in
            zip(line, line.dropFirst()).contains { a, b in
                let d = CGVector(dx: b.x - a.x, dy: b.y - a.y)
                // From the end of one branch to the start of the next is no part of the curve.
                guard hypot(d.dx, d.dy) < 900, max(a.x, b.x) >= r.minX, min(a.x, b.x) <= r.maxX, max(a.y, b.y) >= r.minY, min(a.y, b.y) <= r.maxY else { return false }
                var (t0, t1) = (CGFloat(0), CGFloat(1))
                for (p, q) in [(-d.dx, a.x - r.minX), (d.dx, r.maxX - a.x), (-d.dy, a.y - r.minY), (d.dy, r.maxY - a.y)] {
                    if p == 0 { if q < 0 { return false } } else if p < 0 { t0 = max(t0, q / p) } else { t1 = min(t1, q / p) }
                }
                return t0 <= t1
            }
        }
    }

    // Each curve's name written beside it, as on a drawing by hand, and not in a key to be looked up; towards the
    // right for choice, and clear of every curve and of what is written already. One alone needs no name: it is
    // what was typed. The x axis, y = 0, has the line itself to say so.
    private func name(_ context: GraphicsContext, _ plot: CGRect, _ drawn: [[CGPoint]], clearOf written: [CGRect]) {
        let several = graph.curves.filter { !$0.asymptote }.count > 1
        var taken = written
        let inside = plot.insetBy(dx: 8, dy: 6)
        for (i, curve) in graph.curves.enumerated() where curve.asymptote || (several && curve.label.plain != "y = 0") {
            let text = context.resolve(Text(curve.label.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.primary.opacity(style(i).opacity)))
            let size = text.measure(in: plot.size), points = drawn[i].filter(inside.contains)
            var upright: CGFloat?
            if case .vertical = curve.shape { upright = drawn[i].first?.x }
            func clear(_ r: CGRect) -> Bool {
                let room = r.insetBy(dx: -4, dy: -2)
                return inside.contains(r) && !taken.contains { $0.intersects(room) } && !Plot.runs(drawn, through: room)
            }
            // From the right end of it inwards, or from the left where it stops short of the right,
            // on whichever side there is room.
            let shares = Array(stride(from: 0.94, through: 0.04, by: -0.06)), short = upright == nil && (points.map(\.x).max() ?? 0) < plot.minX + plot.width * 0.8 && (points.map(\.x).min() ?? 0) < plot.minX + plot.width * 0.1
            search: for share in short ? shares.reversed() : shares {
                guard let p = upright.map({ CGPoint(x: $0, y: plot.minY + plot.height * (1 - share)) }) ?? points.min(by: { abs($0.x - (plot.minX + plot.width * share)) < abs($1.x - (plot.minX + plot.width * share)) }) else { break }
                if upright == nil, abs(p.x - (plot.minX + plot.width * share)) > plot.width * 0.05 { continue }   // no part of it there
                for (dx, dy) in [(-size.width - 9, -size.height - 5), (9, 5), (9, -size.height - 5), (-size.width - 9, 5), (-size.width / 2, -size.height - 9), (-size.width / 2, 9)] {
                    let rect = CGRect(origin: CGPoint(x: p.x + dx, y: p.y + dy), size: size)
                    guard clear(rect) else { continue }
                    context.draw(text, in: rect)
                    taken.append(rect)
                    break search
                }
            }
        }
    }

    // About the middle of what is in view, both ways alike, so the scale across and up is kept.
    private func zoom(_ factor: Double) {
        let (xs, ys) = view ?? initial()
        glide(to: (scale(xs, factor, about: (xs.lowerBound + xs.upperBound) / 2, x: true),
                   scale(ys, factor, about: (ys.lowerBound + ys.upperBound) / 2, x: false)))
    }

    // To another view, or back to the first (nil), over a third of a second, the view itself moved at
    // each frame: everything (axes, curves, points) is drawn from it, so all move together. SwiftUI's own
    // animation would tween the axes and the points while the curves jumped.
    @State private var glides = 0
    @State private var momentum = Momentum()
    // Taken hold of: a glide or a throw under way gives way at once, where it is.
    private func halt() {
        glides += 1
        momentum.stop()
    }
    private func glide(to target: (x: ClosedRange<Double>, y: ClosedRange<Double>)?) {
        let from = view ?? initial(), to = target ?? initial()
        halt()
        guard !Motion.reduced else { view = target; return }
        let mine = glides, start = Date(), duration = 0.3
        func mix(_ a: ClosedRange<Double>, _ b: ClosedRange<Double>, _ e: Double) -> ClosedRange<Double> {
            (a.lowerBound + (b.lowerBound - a.lowerBound) * e)...(a.upperBound + (b.upperBound - a.upperBound) * e)
        }
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { timer in
            guard mine == glides else { return timer.invalidate() }
            let t = min(1, Date().timeIntervalSince(start) / duration), e = 1 - pow(1 - t, 3)
            if t >= 1 { timer.invalidate(); view = target; return }
            view = (mix(from.x, to.x, e), mix(from.y, to.y, e))
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    // A curve as paths on the plot, in screen points, each with where its dash begins. A function is
    // traced as its branches (Trace.swift), broken where it jumps or is undefined. A dash is measured
    // along the curve from a point of it that does not depend on the view (Dashes), so that moving or
    // zooming the graph moves the dashes with it rather than along it. Points given are joined in
    // order, the dash from the first. A vertical line spans the plot.
    private func paths(_ shape: Graph.Curve.Shape, _ plot: CGRect, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>,
                       dashed: Bool, only: ClosedRange<Double>? = nil) -> [(path: Path, phase: CGFloat)] {
        func at(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: plot.minX + (x - xs.lowerBound) / span(xs) * plot.width, y: plot.minY + (ys.upperBound - y) / span(ys) * plot.height)
        }
        func path(_ points: [CGPoint]) -> Path { var path = Path(); path.addLines(points); return path }
        let samples = max(200, Int(plot.width * 1.5))
        switch shape {
        case .function(let f):
            let part = only ?? xs, samples = max(50, Int(Double(samples) * span(part) / span(xs)))
            guard dashed else { return Trace.branches(f, part, ys, samples: samples).map { (path($0.points.map { at($0.x, $0.y) }), 0) } }
            return Dashes.runs(f, part, ys, samples: samples, beyond: only == nil ? 1 : 0.1, at: at).map { (path($0.points), $0.offset) }
        case .samples(let given):
            var paths: [Path] = [], path = Path()
            for p in given {
                guard p.x.isFinite, p.y.isFinite else { if !path.isEmpty { paths.append(path) }; path = Path(); continue }
                let q = at(Double(p.x), Double(p.y))
                if path.isEmpty { path.move(to: q) } else { path.addLine(to: q) }
            }
            if !path.isEmpty { paths.append(path) }
            return paths.map { ($0, 0) }
        case .vertical(let x):
            var path = Path()
            path.move(to: CGPoint(x: at(x, 0).x, y: plot.minY)); path.addLine(to: CGPoint(x: at(x, 0).x, y: plot.maxY))
            return [(path, at(0, ys.upperBound).y - at(0, 0).y)]
        case .implicit(let g):
            let grid = Contour.grid(xs, ys)
            return Contour.lines(g, grid.xs, grid.ys, columns: grid.columns, rows: grid.rows).flatMap { line -> [(path: Path, phase: CGFloat)] in
                guard dashed else { return [(path(line.map { at($0.x, $0.y) }), 0)] }
                let run = Dashes.run(line, at: at)
                return [(path(run.points), run.offset)]
            }
        }
    }

    private func span(_ r: ClosedRange<Double>) -> Double { r.upperBound - r.lowerBound }
    private func shift(_ r: ClosedRange<Double>, _ by: Double) -> ClosedRange<Double> { (r.lowerBound + by)...(r.upperBound + by) }
    // In as far as a millionth of the first view, and out as far as a million times it, on each axis:
    // a strain of 10⁻²¹ zooms as far as a parabola does.
    private func scale(_ r: ClosedRange<Double>, _ k: Double, about c: Double, x: Bool) -> ClosedRange<Double> {
        let lower = c - (c - r.lowerBound) * k, upper = c + (r.upperBound - c) * k
        let first = initial(), base = span(x ? first.0 : first.1)
        guard upper - lower > base * 1e-6, upper - lower < base * 1e6, lower.isFinite, upper.isFinite else { return r }
        return lower...upper
    }

    private var sampled: [CGPoint] {
        graph.curves.flatMap { curve -> [CGPoint] in
            if case .samples(let points) = curve.shape { return points }
            return []
        }.filter { $0.x.isFinite && $0.y.isFinite }
    }

    // Every point in view with a little room round it; for an orbit, the same scale both ways.
    private func framedSamples() -> (ClosedRange<Double>, ClosedRange<Double>) {
        let all = sampled + graph.points
        var lowX = Double(all.map(\.x).min() ?? 0), highX = Double(all.map(\.x).max() ?? 1)
        var lowY = Double(all.map(\.y).min() ?? 0), highY = Double(all.map(\.y).max() ?? 1)
        func widen(_ low: inout Double, _ high: inout Double) {
            let pad = (high - low) * 0.06
            if pad > 0 { low -= pad; high += pad } else { let d = max(abs(low) * 0.05, 1e-300); low -= d; high += d }
        }
        widen(&lowX, &highX); widen(&lowY, &highY)
        guard graph.equalScale else { return (lowX...highX, lowY...highY) }
        let width = max(highX - lowX, (highY - lowY) / aspect), height = width * aspect
        let mx = (lowX + highX) / 2, my = (lowY + highY) / 2
        return ((mx - width / 2)...(mx + width / 2), (my - height / 2)...(my + height / 2))
    }

    // Wide enough for the four solutions nearest zero with room either side (a periodic
    // function's dozen would squash it flat); tall enough for most of both curves, ignoring the
    // far tails, and always showing where they cross.
    private var functions: [(Double) -> Double] {
        graph.curves.compactMap { if case .function(let f) = $0.shape { f } else { nil } }
    }

    // Wide enough for the four marked points nearest the origin, and any vertical lines, with
    // room either side (a periodic function's dozen would squash it flat); tall enough for most
    // of the curves, ignoring the far tails, and always showing the marked points.
    private func initial() -> (ClosedRange<Double>, ClosedRange<Double>) {
        if let frame = graph.frame { return frame }
        if graph.curves.contains(where: { if case .implicit = $0.shape { true } else { false } }) { return framedCurves() }
        if !sampled.isEmpty { return framedSamples() }
        let framed = graph.points.sorted { hypot($0.x, $0.y) < hypot($1.x, $1.y) }.prefix(4)
        let verticals = graph.curves.compactMap { if case .vertical(let x) = $0.shape { x } else { nil } }
        let px = framed.map { Double($0.x) }, py = framed.map { Double($0.y) }
        let xs = px + verticals
        var lo = xs.min() ?? -10, hi = xs.max() ?? 10
        let pad = max(2, (hi - lo) * 0.25)
        lo -= pad
        hi += pad
        var values = (0...200).flatMap { i -> [Double] in
            let x = lo + (hi - lo) * Double(i) / 200
            return functions.map { $0(x) }
        }.filter(\.isFinite).sorted()
        values += py
        guard values.count > 10 else {
            let mid = py.isEmpty ? 0 : (py.min()! + py.max()!) / 2
            return (lo...hi, (mid - (hi - lo) / 3)...(mid + (hi - lo) / 3))
        }
        var bottom = values[values.count / 20], top = values[values.count * 19 / 20]
        for y in py { bottom = min(bottom, y); top = max(top, y) }
        if top - bottom < 1e-9 { bottom -= 1; top += 1 }
        let margin = (top - bottom) * 0.18
        bottom -= margin
        top += margin
        // The same scale across as up, as in Desmos, so that a slope of 1 is at 45° and a circle is
        // round: made wider for it where the curves need not much more height than that, and
        // left to fit them where they would need far more, as y = 100x does.
        let needed = top - bottom, equal = (hi - lo) * aspect, middle = (bottom + top) / 2
        if needed <= equal { return (lo...hi, (middle - equal / 2)...(middle + equal / 2)) }
        if needed <= equal * 2.5 {
            let width = needed / aspect, centre = (lo + hi) / 2
            return ((centre - width / 2)...(centre + width / 2), bottom...top)
        }
        return (lo...hi, bottom...top)
    }

    // For curves given as g(x, y) = 0: the whole of any closed one (a circle, an ellipse) and
    // every marked point, at the same scale across as up, so a circle looks round.
    private func framedCurves() -> (ClosedRange<Double>, ClosedRange<Double>) {
        var box = CGRect.null
        for p in graph.points { box = box.union(CGRect(origin: p, size: .zero)) }
        for curve in graph.curves {
            guard case .implicit(let g) = curve.shape else { continue }
            for line in Contour.lines(g, -20...20, -20...20, columns: 80, rows: 80) where line.count > 2 && line.first == line.last {
                for p in line { box = box.union(CGRect(origin: p, size: .zero)) }
            }
        }
        if box.isNull { box = CGRect(x: -5, y: -5, width: 10, height: 10) }
        let pad = max(1, max(box.width, box.height) * 0.15)
        box = box.insetBy(dx: -pad, dy: -pad)
        let width = max(Double(box.width), Double(box.height) / aspect), height = width * aspect
        return ((Double(box.midX) - width / 2)...(Double(box.midX) + width / 2),
                (Double(box.midY) - height / 2)...(Double(box.midY) + height / 2))
    }
}

// Where the lines of a grid go, and what is written at them: a whole step of 1, 2 or 5 and a power of ten,
// as near as may be to so many points apart, and four or five fainter to each.
struct Ticks {
    let step: Double
    private(set) var values: [Double] = [], fine: [Double] = []

    init(_ r: ClosedRange<Double>, over length: CGFloat, apart: CGFloat) {
        let least = (r.upperBound - r.lowerBound) * Double(apart) / Double(max(length, 1)), ten = pow(10, floor(log10(max(least, .leastNormalMagnitude))))
        let k: Double = least <= ten ? 1 : least <= 2 * ten ? 2 : least <= 5 * ten ? 5 : 10
        step = k * ten
        // Too near together, so far out, for one to be told from the next.
        guard step.isFinite, step > 0, max(abs(r.lowerBound), abs(r.upperBound)) / step < 1e12 else { return }
        let parts: Double = k == 2 ? 4 : 5
        for i in stride(from: ceil(r.lowerBound / step), through: floor(r.upperBound / step), by: 1) { values.append(i * step) }
        for i in stride(from: ceil(r.lowerBound / step * parts), through: floor(r.upperBound / step * parts), by: 1) where i.remainder(dividingBy: parts) != 0 { fine.append(i * step / parts) }
    }

    // All to as many places as the step needs: 0.5, 1.0, 1.5.
    func text(_ v: Double) -> String {
        let places = max(0, Int(-floor(log10(step) + 1e-9)))
        guard abs(v) < 1e6, places <= 6 else { return decimal(v) }
        return String(format: "%.\(places)f", v).replacingOccurrences(of: "-", with: "−")
    }
}

// A drawing that zooms as the graph does: pinched about the pointer or zoomed with + and −, dragged to
// move about, double-clicked back to the whole. It is drawn again at the larger size rather than
// enlarged as a picture, so its lines stay sharp and its labels the size they are; it fills its box,
// and never shows less than the whole of it.
struct ZoomableDiagram<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero     // the drawing's top left from the box's: zero or less
    @State private var dragStart: CGSize?
    @State private var momentum = Momentum()
    @State private var box = CGSize.zero          // as drawn, without the line under it

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                content
                    .frame(width: size.width * zoom, height: size.height * zoom)
                    .offset(offset)
                    .allowsHitTesting(false)
                GraphInput(onDrag: { translation in
                               let start = dragStart ?? offset
                               dragStart = start
                               offset = kept(CGSize(width: start.width + translation.width, height: start.height + translation.height), size, zoom)
                           },
                           onDragEnd: { dragStart = nil },
                           onZoom: { factor, point in zoom(by: 1 / factor, about: point, size) },
                           onReset: { whole() },
                           onGrab: { momentum.stop() },
                           onFling: { velocity in
                               let start = offset
                               momentum.start(velocity) { gone in
                                   offset = kept(CGSize(width: start.width + gone.width, height: start.height + gone.height), size, zoom)
                               }
                           })
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { box = $0 }
        .safeAreaInset(edge: .bottom, spacing: 8) {
            HStack(spacing: 12) {
                ZoomControls.Hint()
                Spacer(minLength: 0)
                ZoomControls(moved: zoom != 1 || offset != .zero, zoomIn: { step(1 / 0.6) }, zoomOut: { step(0.6) }, reset: { whole() })
            }
        }
    }

    // About the middle of what is in view.
    private func step(_ k: CGFloat) {
        withAnimation(Motion.reduced ? nil : .smooth(duration: 0.2)) { zoom(by: k, about: CGPoint(x: box.width / 2, y: box.height / 2), box) }
    }

    private func whole() {
        momentum.stop()
        withAnimation(Motion.reduced ? nil : .smooth(duration: 0.3)) { zoom = 1; offset = .zero }
    }

    // From the whole to eight times it, about the point given, which stays where it is.
    private func zoom(by k: CGFloat, about point: CGPoint, _ size: CGSize) {
        momentum.stop()
        let next = min(max(zoom * k, 1), 8), actual = next / zoom
        let moved = CGSize(width: point.x - (point.x - offset.width) * actual, height: point.y - (point.y - offset.height) * actual)
        zoom = next
        offset = kept(moved, size, next)
    }

    // The drawing kept over the whole box: never dragged so far that an edge of it comes inside.
    private func kept(_ o: CGSize, _ size: CGSize, _ zoom: CGFloat) -> CGSize {
        CGSize(width: min(0, max(o.width, size.width - size.width * zoom)), height: min(0, max(o.height, size.height - size.height * zoom)))
    }

}

// The zoom buttons every graph and drawing has, alike and in the same place on each, under what is
// drawn at the right, where they cover none of it: out, in, and, once it has been moved, back to the first
// view; and beside them the one line saying how to move about. The graph, the colour diagram and Astronomy's drawings all use these, so that each is worked
// the same way.
struct ZoomControls: View {
    var moved = true          // whether there is a first view to go back to
    let zoomIn: () -> Void
    let zoomOut: () -> Void
    let reset: () -> Void

    static let hint = "Drag to move · Pinch to zoom"
    static let short = "Drag · Pinch"

    var body: some View {
        HStack(spacing: 6) {
            if moved { button("arrow.counterclockwise", "Back to the first view (double-click)", reset).background(Capsule().fill(.quaternary)) }
            HStack(spacing: 0) {
                button("minus", "Zoom out", zoomOut)
                button("plus", "Zoom in", zoomIn)
            }
            .background(Capsule().fill(.quaternary))
        }
        .fixedSize()
    }

    private func button(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }.buttonStyle(ZoomButton()).help(help).accessibilityLabel(help)
    }

    private struct ZoomButton: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary)
                .frame(width: 34, height: 28)
                .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.18 : 0)))
                .contentShape(Rectangle())
        }
    }

    // The line saying how, with whatever else a drawing can do before it: Click a colour for its xyY · Drag to move …;
    // in few words where there is no room for it on one line.
    struct Hint: View {
        var before: [String] = []
        var hint = ZoomControls.hint
        var body: some View {
            ViewThatFits(in: .horizontal) {
                line(before + [hint]).lineLimit(1)
                if hint == ZoomControls.hint { line(before + [ZoomControls.short]).lineLimit(1) } else { line([hint]).lineLimit(1) }
                if !before.isEmpty { line(before).lineLimit(1) }
                if before.isEmpty { Color.clear.frame(width: 0, height: 0) } else { line(before + [hint == ZoomControls.hint ? ZoomControls.short : hint]).fixedSize(horizontal: false, vertical: true) }
            }
        }
        private func line(_ parts: [String]) -> some View {
            Text(parts.joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}
