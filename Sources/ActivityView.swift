import SwiftUI

// The card for top: how much is in use, and the busiest under it, each second anew. Opened, it is the same card: its rows
// stay where they are and each gains a line with what there is to say of it, and more of them follow.
struct ActivityFace: View {
    let order: Activity.Order
    let hint: String?            // what Return does, where it does anything
    private let feed = ActivityFeed.shared
    let rows: Int
    var open = false
    var panel = false            // in the panel, open or about to be
    static let most = 6, listed = 20, rowHeight: CGFloat = 28, openHeight: CGFloat = 44, barHeight: CGFloat = 8, headHeight: CGFloat = 28
    static func height(_ rows: Int, hint: Bool) -> CGFloat { 10 + 26 + 2 + barHeight + headHeight + CGFloat(rows) * rowHeight + (hint ? 24 : 4) + 6 }

    var body: some View {
        let count = panel ? ActivityFace.listed : rows, each = open ? ActivityFace.openHeight : ActivityFace.rowHeight
        VStack(alignment: .leading, spacing: 0) {
            Group {
                HStack(spacing: 0) {
                    Image(systemName: "gauge.with.dots.needle.33percent").font(.system(size: 15, weight: .medium)).foregroundStyle(CardText.quiet).frame(width: 24, alignment: .leading)
                    Text(feed.now.map(summary) ?? "Measuring").font(.system(size: 13)).foregroundStyle(CardText.quiet)
                }
                .frame(height: 26)
                bar.frame(height: ActivityFace.barHeight).padding(.top, 2)
                // What its parts are, and on the same line the headings, next to the columns they are of.
                HStack(spacing: 0) {
                    key
                    Spacer(minLength: 8)
                    heading("CPU", .cpu, ActivityRow.cpuWidth)
                    heading("Memory", .memory, ActivityRow.memoryWidth)
                }
                .frame(height: ActivityFace.headHeight)
            }
            .padding(.horizontal, 18)
            VStack(spacing: 0) {
                ForEach(Array((feed.now?.busiest(order, count) ?? []).enumerated()), id: \.element.id) { i, p in
                    ActivityRow(program: p, order: order, open: open, panel: panel)
                        .frame(height: each)
                        .opacity(i < rows || open ? 1 : 0)
                        .transition(.opacity)
                }
            }
            .animation(Motion.reduced ? nil : .easeOut(duration: 0.25), value: feed.now?.busiest(order, count).map(\.id))
            .frame(height: CGFloat(count) * each, alignment: .top)
            .overlay(alignment: .top) {
                if let hint { foot(hint).frame(height: 24).offset(y: CGFloat(rows) * each).opacity(open ? 0 : 1).animation(.easeOut(duration: 0.08), value: open) }
            }
            .padding(.horizontal, 8)
            if panel {
                foot("Grouped by application. A CPU figure of 100% equals one of the \(ProcessInfo.processInfo.activeProcessorCount) cores.").padding(.horizontal, 8).padding(.top, 8).opacity(open ? 1 : 0)
            }
        }
        .padding(.top, 10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .animation(Motion.reduced ? nil : Motion.open, value: open)
    }

    private func foot(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(CardText.quiet).padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func summary(_ a: Activity) -> String {
        "Processor \(Int(a.cpu.rounded()))%, memory \(ActivityRow.size(a.used)) of \(ActivityRow.size(Double(ProcessInfo.processInfo.physicalMemory)))"
    }
    // The one memory there is, as a rectangle cut where one use of it ends and the next begins.
    private struct Part: Identifiable { var id: String, bytes: Double, fill: AnyShapeStyle }
    private var parts: [Part] {
        guard let a = feed.now else { return [] }
        let rest = Part(id: "Free", bytes: a.unused, fill: AnyShapeStyle(.primary.opacity(0.1)))
        guard let graphics = a.graphics, let other = a.other else { return [Part(id: "In use", bytes: a.used, fill: AnyShapeStyle(.primary.opacity(0.42))), rest] }
        return [Part(id: "Graphics", bytes: graphics, fill: AnyShapeStyle(Color.accentColor)), Part(id: "Other", bytes: other, fill: AnyShapeStyle(.primary.opacity(0.42))), rest]
    }
    private var bar: some View {
        let parts = parts, whole = max(1, parts.map(\.bytes).reduce(0, +)), gap: CGFloat = 2
        return GeometryReader { space in
            let room = space.size.width - gap * CGFloat(max(0, parts.count - 1))
            HStack(spacing: gap) {
                ForEach(parts) { p in Rectangle().fill(p.fill).frame(width: max(0, room * p.bytes / whole)) }
            }
            .animation(Motion.reduced ? nil : .easeOut(duration: 0.25), value: parts.map(\.bytes))
        }
        .background { if parts.isEmpty { Rectangle().fill(.primary.opacity(0.1)) } }
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
    }
    private var key: some View {
        HStack(spacing: 14) {
            ForEach(parts) { p in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(p.fill).frame(width: 8, height: 8)
                    Text(p.id).foregroundStyle(CardText.quiet)
                    Text(ActivityRow.size(p.bytes)).monospacedDigit()
                }
                .lineLimit(1).fixedSize()
            }
        }
        .font(.system(size: 11))
    }
    private func heading(_ text: String, _ of: Activity.Order, _ width: CGFloat) -> some View {
        Text(text).font(.system(size: 11, weight: of == order ? .semibold : .regular)).foregroundStyle(of == order ? AnyShapeStyle(.primary) : CardText.quiet).frame(width: width, alignment: .trailing)
    }
}

// A program: its name and what it uses, and opened, what it is and its figures. As a line of any working is, it is lit
// under the pointer, and a click copies it: here the PID, which is what a program is named by to anything else.
private struct ActivityRow: View {
    let program: Activity.Program
    let order: Activity.Order
    let open: Bool
    let panel: Bool              // what is said of it is there before it is open, unseen, and so moves with the row it is of
    static let cpuWidth: CGFloat = 58, memoryWidth: CGFloat = 66
    @State private var hovering = false
    @State private var pressed = false
    @State private var copied = false
    @State private var generation = 0

    var body: some View {
        let p = program
        HStack(spacing: 0) {
            Group {
                if let app = p.app { Image(nsImage: Icons.of(app)).resizable() }
                else { Image(systemName: "gearshape").resizable().scaledToFit().foregroundStyle(CardText.quiet).padding(open ? 4 : 2) }
            }
            .frame(width: open ? 26 : 18, height: open ? 26 : 18)
            .frame(width: open ? 36 : 26, alignment: .leading)
            VStack(alignment: .leading, spacing: open ? 1 : 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: p.name).font(.system(size: 14)).lineLimit(1).truncationMode(.middle).layoutPriority(1)
                    if panel, let about = Activity.about(p) {
                        // What its manual says may be a long sentence: where there is no room for it, less is said, and it is not cut.
                        ViewThatFits(in: .horizontal) {
                            Text(verbatim: about).fixedSize()
                            Text(verbatim: p.clients.isEmpty ? Activity.ofSystem : about)
                        }
                        .font(.system(size: 11)).foregroundStyle(CardText.quiet).lineLimit(1).opacity(open ? 1 : 0)
                    }
                }
                if panel {
                    ViewThatFits(in: .horizontal) {
                        Text(verbatim: copied ? "PID \(p.pid) copied" : Activity.facts(p)).fixedSize()
                        Text(verbatim: Activity.facts(p, user: false))
                    }
                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(CardText.quiet).lineLimit(1)
                    .frame(height: open ? 14 : 0, alignment: .top).opacity(open ? 1 : 0)
                }
            }
            Spacer(minLength: 8)
            Text(String(format: "%.1f%%", p.cpu)).foregroundStyle(order == .cpu ? AnyShapeStyle(.primary) : CardText.quiet).frame(width: ActivityRow.cpuWidth, alignment: .trailing)
            Text(ActivityRow.size(p.memory)).foregroundStyle(order == .memory ? AnyShapeStyle(.primary) : CardText.quiet).frame(width: ActivityRow.memoryWidth, alignment: .trailing)
        }
        .font(.system(size: 13).monospacedDigit())
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(.quaternary).opacity(open && hovering ? 1 : 0)
                .overlay { RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(Color.primary.opacity(open && pressed ? 0.1 : 0)) }
        }
        .overlay { if open { RowTarget(copy: LineCopy(t(""), whole: String(p.pid)), hovering: $hovering, pressed: $pressed, copied: didCopy) } }
        .animation(Motion.shade(hovering), value: hovering)
        .animation(Motion.shade(pressed), value: pressed)
    }

    private func didCopy() {
        copied = true
        generation += 1
        let mine = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { if generation == mine { copied = false } }
    }
    static func size(_ b: Double) -> String {
        b >= 1000 * 1_048_576 ? String(format: b >= 10_737_418_240 ? "%.0f GB" : "%.1f GB", b / 1_073_741_824) : String(format: "%.0f MB", b / 1_048_576)
    }

    private enum Icons {
        private static var had: [String: NSImage] = [:]
        static func of(_ app: String) -> NSImage {
            if let i = had[app] { return i }
            let i = NSWorkspace.shared.icon(forFile: app)
            had[app] = i
            return i
        }
    }
}
