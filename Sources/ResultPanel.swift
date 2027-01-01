import AppKit
import SwiftUI

// The answer, on a glass card by Spotlight and as wide as it, so it reads as part of
// Spotlight without covering what is typed. It never becomes key, so typing carries on
// going to Spotlight; resting the pointer on it opens the working.
final class ResultPanel {
    var onHover: () -> Void = {}
    var onApproach: () -> Void = {}   // the pointer has come onto it, and may be about to stop
    var onPassed: () -> Void = {}     // and has gone again without
    private var panel: NSPanel!
    private let face = NSHostingView(rootView: CardView(answer: CardText(solution: Solution(exact: "", approx: nil))))
    private var card = CardText(solution: Solution(exact: "", approx: nil))
    private var heights: [(rows: Int?, height: CGFloat)] = []   // every height it can be, the tallest first
    private var seat = CGRect.zero   // Spotlight's panel as the card was last placed by it
    private var shorter: Date?       // since when Spotlight has been shorter than that
    private(set) var isBelow = false
    private(set) var isVisible = false
    var frame: NSRect { panel.frame }
    var level: NSWindow.Level { panel.level }

    init() { panel = makePanel() }

    // A new window each time the card comes up. One kept from before can lose its place on every
    // Space, as after the Mac has hibernated, and be left on a single desktop: there it is put up
    // unseen whenever Spotlight is opened anywhere else, over an app in full screen above all, and
    // neither ordering it in again nor setting its behaviour again brings it back. A new window
    // takes a few milliseconds.
    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)))  // above Spotlight's
        panel.backgroundColor = .clear
        panel.isOpaque = false
        // The window's own shadow, which falls outside the window and so never catches a click
        // meant for Spotlight's search bar just below.
        panel.hasShadow = true
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let content = ClickView()
        content.onEnter = { [weak self] in self?.onHover() }
        content.onApproach = { [weak self] in self?.onApproach() }
        content.onPassed = { [weak self] in self?.onPassed() }
        panel.contentView = content
        face.removeFromSuperview()
        face.frame = content.bounds
        face.autoresizingMask = [.width, .height]
        content.addSubview(face)
        return panel
    }

    // window is Spotlight's panel, in points from the top left of the main display.
    func show(_ card: CardText, window: CGRect) {
        self.card = card
        heights = card.heights
        face.rootView = CardView(answer: card)
        if isVisible {
            panel.appearance = Chrome.appearance
            place(window)
            panel.alphaValue = 1   // in case it was concealed under the detail panel
        } else {
            panel.orderOut(nil)    // the last window, perhaps still fading out
            panel = makePanel()
            panel.appearance = Chrome.appearance
            place(window)
            isVisible = true
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            let panel = panel!
            NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
        }
    }

    // By the rule in Perch. Called every frame while the card is under Spotlight's results, which it follows.
    func place(_ window: CGRect) {
        let window = steadied(window)
        let primary = NSScreen.screens.first?.frame ?? .zero
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: window.midX, y: primary.height - window.minY - 1)) }
        let free = screen?.visibleFrame ?? primary
        let perch = Perch.of(window, heights: heights.map(\.height), top: primary.height - free.maxY, bottom: primary.height - free.minY - Perch.gap)
        isBelow = !perch.isAbove
        let rows = heights.first { $0.height == perch.height }?.rows
        if rows != card.rows {
            card.rows = rows
            face.rootView = CardView(answer: card)
        }
        let frame = NSRect(x: window.minX, y: primary.height - perch.y - perch.height, width: window.width, height: perch.height)
        guard panel.frame != frame else { return }
        // Moving only, as while Spotlight is dragged, needs no redraw of the glass.
        if panel.frame.size == frame.size { panel.setFrameOrigin(frame.origin) } else { panel.setFrame(frame, display: true) }
    }

    // Spotlight's list goes for a moment at nearly every key, and is back with the next results: a card
    // under it stays where it is until the list has been shorter for a while, rather than leap up and back.
    private func steadied(_ window: CGRect) -> CGRect {
        var window = window
        if isVisible, window.origin == seat.origin, window.maxY < seat.maxY - 1 {
            let since = shorter ?? Date()
            shorter = since
            if Date().timeIntervalSince(since) < 0.4 { window.size.height = seat.height } else { shorter = nil }
        } else { shorter = nil }
        seat = window
        return window
    }

    // Out of sight while the detail panel, which starts as an exact copy of the card, is over it;
    // back in the place of the panel, shrunk into it, in one step.
    func conceal() { setSeen(false) }
    func reveal() {
        guard isVisible else { return }
        setSeen(true)
        // The pointer may have come back to it already, while the panel was still over it.
        if panel.frame.contains(RowTargetView.pointer()) { (panel.contentView as? ClickView)?.watch() }
    }
    // Through the animator too, so that a fade under way is overtaken and does not finish after it.
    private func setSeen(_ on: Bool) {
        NSAnimationContext.runAnimationGroup { $0.duration = 0; panel.animator().alphaValue = on ? 1 : 0 }
        panel.alphaValue = on ? 1 : 0
    }

    // Spotlight is being dragged: the card steps aside rather than trail behind it, and comes back
    // where Spotlight is put down.
    func vanish() {
        guard isVisible else { return }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.08; panel.animator().alphaValue = 0 }
    }

    func reappear() {
        guard isVisible else { return }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.16; panel.animator().alphaValue = 1 }
    }

    func hide(fade: TimeInterval = 0.1) {
        guard isVisible else { return }
        isVisible = false
        // This window, which the card coming up again before the fade is over will have replaced.
        let panel = panel!
        NSAnimationContext.runAnimationGroup({ $0.duration = fade; panel.animator().alphaValue = 0 }) { panel.orderOut(nil) }
    }
}

// Notices the pointer slowing on the card (Pace), even though the card is never key. A pointer
// passing over it in a hurry, however often, or arriving with a button held (dragging Spotlight, say), opens
// nothing. Nor does one that has not moved: a card that comes up under a pointer left where it was,
// as it does at every key while typing, is not the pointer brought to it. Moved on the card, it opens.
private final class ClickView: NSView {
    var onEnter: () -> Void = {}, onApproach: () -> Void = {}, onPassed: () -> Void = {}
    private let poise = Poise()

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func watch() {
        guard !poise.isWatching else { return }
        poise.whenSlowed(inside: { [weak self] in self?.window?.frame.contains($0) == true }, { [weak self] in self?.onEnter() }, otherwise: { [weak self] in self?.onPassed() })
        onApproach()
    }

    override func mouseEntered(with event: NSEvent) { watch() }
    override func mouseMoved(with event: NSEvent) { watch() }
    override func mouseExited(with event: NSEvent) {
        poise.stop()
        // One going to and fro is soon back, and what has been made ready for it is kept so long.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            if let self, !poise.isWatching { onPassed() }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
}

// The card: its face on the same glass the detail panel uses.
struct CardView: View {
    let answer: CardText

    var body: some View {
        CardFace(answer: answer)
            .frame(maxWidth: .infinity)
            .spotlightGlass(height: answer.height)
    }
}

// "F_n = 6.55" with the n smaller and below the line, for text outside the typeset maths.
func subscripted(_ s: String, size: CGFloat) -> AttributedString {
    var out = AttributedString()
    for run in subscriptRuns(s) {
        var piece = AttributedString(run.text)
        if run.lowered {
            piece.font = .system(size: size * 0.66)
            piece.baselineOffset = -size * 0.2
        }
        out += piece
    }
    return out
}

// What the card shows, and what the detail panel shows at its top, drawn by the same view so the
// panel opening out of the card does not move or redraw a single character. Line the icon up
// with Spotlight's magnifying glass and the answer with what was typed: 20 and 60 points in from
// the panel's edge, as drawn. (Accessibility puts the search field about 40 points right of
// where it is drawn, so its frame cannot be used for this.)
// The middle of the answer's line, which the card's sign and its button line up with: not the
// middle of the card, which, with what was typed above the answer and a note below it, is not
// beside the answer at all.
extension VerticalAlignment {
    private struct AnswerLine: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d[VerticalAlignment.center] }
    }
    static let answerLine = VerticalAlignment(AnswerLine.self)
}

struct CardFace: View {
    let answer: CardText
    // false as the detail panel opens: the input above the answer shrinks away, the working below
    // beginning with it, and grows back as the panel closes into the card.
    var showInput = true

    var body: some View {
        if let list = answer.list { CompletionFace(list: list, symbol: answer.symbol, rows: answer.shownRows).frame(height: answer.height) }
        else if let order = answer.activity { ActivityFace(order: order, hint: answer.solution.approx ?? "", rows: answer.shownRows).frame(height: answer.height) } else { face }
    }

    private var face: some View {
        HStack(alignment: .answerLine, spacing: 0) {
            // Close beside the answer it is the sign of, in a box just wide enough for the widest sign.
            Group {
                if let swatch = answer.swatch { SwatchView(swatch: swatch) } else {
                    Image(systemName: answer.symbol)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
                .frame(width: 26, height: 30)
                .padding(.leading, 16)
                .padding(.trailing, 6)
            VStack(alignment: .leading, spacing: 2) {
                // What was typed, as it was understood, first: then the answer to it.
                if let input = answer.input {
                    // How it was read, beside it, where that is worth knowing: x ≠ 2, or 1/ax² taken as (1/a)x².
                    HStack(spacing: 10) {
                        MathText(math: input, size: CardText.inputSize, color: Chrome.pill ? .white.withAlphaComponent(0.66) : .secondaryLabelColor, wraps: false).layoutPriority(1)
                        if !answer.notes.isEmpty {
                            Text(answer.notes.joined(separator: "; ")).font(.system(size: 11)).foregroundStyle(CardText.quiet).lineLimit(1).truncationMode(.tail)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                        // Faded out whole, and a little smaller, sooner than its room closes up,
                        // rather than cut off from below as the room shrinks; back the same way.
                        .scaleEffect(showInput || Motion.reduced ? 1 : 0.9, anchor: .leading)
                        .opacity(showInput ? 1 : 0)
                        .animation(.easeOut(duration: (showInput ? 0.22 : 0.12) * Motion.share), value: showInput)
                        .frame(height: showInput ? answer.inputHeight : 0, alignment: .top)
                }
                Group {
                    if answer.verbatim {
                        // Exactly as typed: not through subscripted(), which would lower the f of ls my_file.
                        Text(verbatim: answer.solution.exact).font(.system(size: 20, design: .monospaced))
                            .truncationMode(.middle).minimumScaleFactor(0.6)
                    } else if answer.isAstronomy {
                        // Set as every other answer in words is: at the answer's size, made smaller rather than cut short.
                        Text(subscripted(AstronomyWorkingText.line(answer.solution.exact), size: CardText.answerSize))
                            .font(.system(size: CardText.answerSize)).minimumScaleFactor(0.55)
                            .lineLimit(showInput && answer.astronomyImage != nil ? 2 : 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if let math = answer.answer {
                        MathText(math: math, size: CardText.answerSize, wraps: false).frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        // A little smaller to stay on its line, and otherwise on two: never so small that it is less to
                        // read than what is written under it. A digest is sixty-four characters.
                        let size = answer.onTwoLines ? CardText.longSize : CardText.answerSize
                        Text(subscripted(answer.broken, size: size)).font(.system(size: size))
                            .lineLimit(answer.onTwoLines ? 2 : 1).minimumScaleFactor(answer.onTwoLines ? 0.7 : 0.75)
                            .fixedSize(horizontal: false, vertical: answer.onTwoLines)
                    }
                }
                .alignmentGuide(.answerLine) { $0[VerticalAlignment.center] }
                if let approx = answer.solution.approx {
                    // A path is as it is written, my_file and all.
                    Text(["folder", "doc"].contains(answer.symbol) ? AttributedString(approx) : subscripted(approx, size: 13))
                        .font(.system(size: 13)).foregroundStyle(CardText.quiet).minimumScaleFactor(0.85).lineLimit(1)
                }
            }
            .lineLimit(1)
            if showInput, let image = answer.astronomyImage {
                AstronomyImagePreview(picture: image)
                    .frame(width: CardText.imageSize, height: CardText.imageSize)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .padding(.horizontal, 12)
            } else {
                Spacer(minLength: 24)
            }
            CopyButton()
        }
        .frame(height: showInput ? answer.height : CardText(solution: answer.solution, answer: answer.answer).height)
    }
}

// A colour where the card's sign would be: a rounded square of it, with a fine edge so that white
// shows on a light card and black on a dark one; text in one colour on another for a contrast; two
// halves for a distance; the stops in a band for a gradient.
struct SwatchView: View {
    let swatch: Swatch

    private func colour(_ x: RGBA) -> Color { x.shown }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Group {
            switch swatch {
            case .solid(let x): shape.fill(colour(x))
            case .text(let fg, let bg):
                shape.fill(colour(bg)).overlay(Text("Aa").font(.system(size: 11, weight: .semibold)).foregroundStyle(colour(fg)))
            case .pair(let a, let b):
                HStack(spacing: 0) { Rectangle().fill(colour(a)); Rectangle().fill(colour(b)) }.clipShape(shape)
            case .gradient(let stops):
                shape.fill(LinearGradient(colors: stops.map(colour), startPoint: .leading, endPoint: .trailing))
            }
        }
        .overlay(shape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.5))
        .frame(width: 24, height: 24)
    }
}

// What the card shows: what was typed as it was understood, typeset, above the answer, itself
// typeset where it is one line of mathematics; and how tall that makes the card.
struct CardText {
    var solution: Solution
    var input: Math? = nil
    var answer: Math? = nil
    var notes: [String] = []
    var verbatim = false   // a line for Terminal: drawn as typed, in monospace, never as mathematics
    var symbol = "function"   // the sign on the card's left, for what kind of answer it is
    var swatch: Swatch?        // a colour, drawn in place of the sign
    var list: Completion.List? // completions offered for what is being typed, shown in place of an answer
    var astronomyImage: AstronomyPicture?
    var activity: Activity.Order? // what the Mac is busy with, as it happens, in place of an answer
    var rows: Int?   // how many rows of either it has room for, where that is fewer than it would show

    static let inputSize: CGFloat = 14, answerSize: CGFloat = 22, longSize: CGFloat = 17
    // What is said beside the answer. On the obsidian glass the system's grey sinks into the black.
    static var quiet: AnyShapeStyle { Chrome.pill ? AnyShapeStyle(Color.white.opacity(0.66)) : AnyShapeStyle(.secondary) }
    // Broken, on two lines, between one solution and the next, and a digest, which has no place to break, in half.
    var broken: String {
        guard onTwoLines else { return solution.exact }
        if let r = solution.exact.range(of: "), (") { return solution.exact.replacingCharacters(in: r, with: "),\n(") }
        guard !solution.exact.contains(" ") else { return solution.exact }
        let half = solution.exact.index(solution.exact.startIndex, offsetBy: (solution.exact.count + 1) / 2)
        return solution.exact[..<half] + "\n" + solution.exact[half...]
    }
    // An answer in words too long for one line at three quarters of its size.
    var onTwoLines: Bool {
        guard answer == nil, list == nil, !verbatim, !isAstronomy else { return false }
        return (solution.exact as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: CardText.answerSize)]).width * 0.78 > 405
    }
    static let imageSize: CGFloat = 80
    var isAstronomy: Bool { symbol == "moon.stars" }

    static func of(_ typed: String) -> CardText? {
        guard let found = Solver.answer(typed) else { return nil }
        if let order = Activity.asked(typed) {
            let line = Command.parse(typed)
            return CardText(solution: Solution(exact: found.solution.exact, approx: line?.solution.approx ?? "By app, updated every second; 100% is one of the \(ProcessInfo.processInfo.activeProcessorCount) cores"), symbol: found.symbol, activity: order)
        }
        if Command.parse(typed) != nil { return CardText(solution: found.solution, verbatim: true, symbol: found.symbol) }
        if let l = Brew.asked(typed) != nil ? Lookup.parse(typed) : nil, l.verbatim { return CardText(solution: l.solution, input: t(l.asked), verbatim: true, symbol: l.symbol) }
        let d = found.details
        if Astronomy.marked(typed) {
            let input = typed.trimmingCharacters(in: .whitespacesAndNewlines)
            let prefix = input.prefix(160)
            let preview = String(prefix) + (prefix.endIndex == input.endIndex ? "" : "…")
            var card = CardText(solution: found.solution, input: AstronomyWorkingText.call(preview), symbol: found.symbol)
            if case .scientific(let picture)? = d?.diagram, picture.data["kind"] as? String == "image" {
                card.astronomyImage = picture
            }
            return card
        }
        // The answer typeset only where the working's one solution is the card's line itself.
        var line = d?.solutions.count == 1 && d?.solutions.first?.plain == found.solution.exact ? d?.solutions.first : nil
        var solution = found.solution
        // A sum too long for the card is its first terms and its last, and how many there are:
        // = 1 + 60x + 1770x² + … + x⁶⁰; the whole is in the working.
        if let whole = line, Typesetter.box(whole, answerSize).width > room, let (short, count) = shortened(whole) {
            line = short
            if solution.approx == nil { solution.approx = "\(count) terms; rest the pointer here for all of them" }
        }
        // 2 < 3 is True, and need not be said to be 2 < 3 again beneath.
        if let approx = solution.approx, let input = found.interpretation?.plain, input.contains(approx) { solution.approx = nil }
        return CardText(solution: solution, input: found.interpretation, answer: line, notes: found.notes, symbol: found.symbol, swatch: found.swatch)
    }

    // The room across the card for the answer, between the icon and the copy button.
    static let room: CGFloat = 500

    static func shortened(_ m: Math) -> (Math, Int)? {
        var segments: [[Math]] = []
        for piece in Typesetter.flattened(m) {
            if case .text(let s) = piece, [" + ", " − "].contains(s), !(segments.last?.isEmpty ?? true) { segments.append([piece]) }
            else if segments.isEmpty { segments.append([piece]) }
            else { segments[segments.count - 1].append(piece) }
        }
        guard segments.count >= 4, let last = segments.last else { return nil }
        // Each segment measured once, and the first terms added while they fit with … and the last.
        let tail = Typesetter.box(.row([t(" + …")] + last), answerSize).width
        var best: Math?, used: CGFloat = 0
        for k in 1..<(segments.count - 1) {
            used += Typesetter.box(.row(segments[k - 1]), answerSize).width
            guard used + tail <= room else { break }
            best = Math.row(segments.prefix(k).flatMap { $0 } + [t(" + …")] + last)
        }
        return best.map { ($0, segments.count) }
    }

    // Spotlight's own height where that is room enough; taller by what the typeset lines need,
    // the input above and a stacked fraction in the answer, with ten points clear above and below.
    private func tall(_ m: Math, _ size: CGFloat) -> CGFloat { let b = Typesetter.box(m, size); return ceil(b.ascent + b.descent + 4) }
    // The input's own line, without the gap under it.
    var inputHeight: CGFloat {
        guard let height = input.map({ tall($0, CardText.inputSize) }) else { return 0 }
        return height > 24 ? height + 5 : height   // a matrix or a fraction stands clear of the answer under it
    }

    // The card for a list of completions: what fits where the caret is, with the chosen one marked.
    static func offering(_ list: Completion.List) -> CardText {
        CardText(solution: Solution(exact: "", approx: nil), symbol: list.stage == .package ? "shippingbox" : list.stage == .country ? "globe" : "moon.stars", list: list)
    }

    // A card of rows can do with fewer, down to three; any other is the one height.
    private var mostRows: Int { list.map { min($0.items.count, CompletionFace.most) } ?? (activity == nil ? 0 : ActivityFace.most) }
    var shownRows: Int { min(rows ?? mostRows, mostRows) }
    var heights: [(rows: Int?, height: CGFloat)] {
        guard mostRows > 3 else { return [(nil, height)] }
        return (3...mostRows).reversed().map { n in
            var card = self
            card.rows = n
            return (n, card.height)
        }
    }

    var height: CGFloat {
        if list != nil { return CompletionFace.height(shownRows) }
        if activity != nil { return ActivityFace.height(shownRows) }
        let inputHeight = input == nil ? 0 : self.inputHeight + 2
        let answerHeight = answer.map { tall($0, CardText.answerSize) } ?? (onTwoLines ? 43 : 27)
        let total = 20 + inputHeight + answerHeight + (solution.approx == nil ? 0 : 19)
        let minimum = astronomyImage == nil ? Chrome.cardHeight : Self.imageSize + 24
        return min(max(minimum, total), 160)
    }
}

// The completions offered as a call after @ is typed: a heading saying what is being chosen, a few
// rows at a time with the chosen one marked as Spotlight marks its own, and the keys that work it.
// The rows scroll with the choice, so the chosen one is always in view.
// The rule for what is chosen, kept everywhere: what the keyboard chooses, as here, is in Spotlight's
// own blue, as Spotlight's list is; what the pointer rests on, and the page shown, are grey.
struct CompletionFace: View {
    let list: Completion.List
    let symbol: String

    let rows: Int
    static let most = 6, rowHeight: CGFloat = 28
    static func height(_ rows: Int) -> CGFloat { 20 + 18 + CGFloat(rows) * rowHeight + 20 }
    // A click on a row chooses it, as Tab does. Set by the app, which keeps the list.
    static var choose: (Int) -> Void = { _ in }

    private var heading: String {
        switch list.stage {
        case .country: return "Countries matching “\(list.fragment)”"
        case .package: return "Homebrew packages matching “\(list.fragment)”"
        case .function: return list.fragment.isEmpty ? "Astronomy: choose a function" : "Functions matching “\(list.fragment)”"
        case .argument(let function, _, let first):
            let parameter = list.parameter ?? first
            return "\(function): \(parameter.name), \(Kind.of(parameter.kind).title)"
        }
    }

    // The whole list in a scroll view of up to six rows, as Spotlight's own list is: the trackpad moves it
    // smoothly, with its momentum, and the wheel a line at a time. The arrows glide the highlight to
    // the next row, and the list along only as far as keeps it in view. The scroll view is the same
    // one from key to key, as the card is only given new contents, so where it was scrolled to stays.
    var body: some View {
        let glide: Animation? = Motion.reduced ? nil : .spring(duration: 0.22, bounce: 0)
        HStack(alignment: .top, spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 30)
                .padding(.leading, 16)
                .padding(.trailing, 6)
            VStack(alignment: .leading, spacing: 0) {
                Text(heading).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                    .frame(height: 18, alignment: .center)
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        VStack(spacing: 0) {
                            ForEach(Array(list.items.enumerated()), id: \.offset) { i, item in
                                row(item, chosen: i == list.selected)
                                    .id(i)
                                    .contentShape(Rectangle())
                                    .overlay(ClickTarget { CompletionFace.choose(i) })
                            }
                        }
                        // One highlight, sliding from row to row rather than leaping.
                        .background(alignment: .top) {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.accentColor)
                                .frame(height: CompletionFace.rowHeight)
                                .offset(y: CGFloat(list.selected) * CompletionFace.rowHeight)
                                .animation(glide, value: list.selected)
                        }
                    }
                    .scrollIndicators(list.items.count > rows ? .automatic : .never)
                    .frame(height: CGFloat(rows) * CompletionFace.rowHeight)
                    .onChange(of: list.selected) { _, chosen in
                        withAnimation(glide) { proxy.scrollTo(chosen) }
                    }
                    // A new list, as each key typed makes, starts from its top.
                    .onChange(of: list.items.map(\.insertion)) { _, _ in proxy.scrollTo(0, anchor: .top) }
                }
                Text(list.stage.isName ? "↑ ↓ or scroll to move · Click or Tab to complete · Esc to close" : "↑ ↓ or scroll to move · Click, Tab or Return to complete · Esc to close")
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    .frame(height: 20, alignment: .center)
            }
            .padding(.trailing, 16)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func row(_ item: Completion.Item, chosen: Bool) -> some View {
        let title = Text(verbatim: item.title).font(.system(size: 15, design: .monospaced)).lineLimit(1).layoutPriority(1)
        // A formula has its subscripts, B_λ; a name of a function in an example is no formula.
        let detail = Text(item.function == nil ? AttributedString(item.detail) : subscripted(item.detail, size: 12)).font(.system(size: 12)).lineLimit(1)
            .foregroundStyle(chosen ? AnyShapeStyle(Color.white.opacity(0.85)) : AnyShapeStyle(.secondary))
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { title; Spacer(minLength: 8); detail.fixedSize() }
            HStack(spacing: 12) { title; Spacer(minLength: 8); detail.truncationMode(.tail).frame(minWidth: 90, idealWidth: 90, alignment: .trailing) }
            // Where all there would be room for is …, nothing.
            HStack(spacing: 0) { title; Spacer(minLength: 0) }
        }
        .foregroundStyle(chosen ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
        .animation(.easeOut(duration: 0.12), value: chosen)
        .padding(.horizontal, 10)
        .frame(height: CompletionFace.rowHeight)
    }
}
