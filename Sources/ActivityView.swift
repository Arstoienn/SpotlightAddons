import SwiftUI

// The card for top: how much is in use, and the busiest under it, each second anew.
struct ActivityFace: View {
    let order: Activity.Order
    let hint: String
    private let feed = ActivityFeed.shared
    let rows: Int
    static let most = 6, rowHeight: CGFloat = 28
    static func height(_ rows: Int) -> CGFloat { 10 + 26 + CGFloat(rows) * rowHeight + 24 + 6 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Image(systemName: "gauge.with.dots.needle.33percent").font(.system(size: 15, weight: .medium)).foregroundStyle(CardText.quiet).frame(width: 24, alignment: .leading)
                Text(feed.now.map(summary) ?? "Measuring").font(.system(size: 13)).foregroundStyle(CardText.quiet)
                Spacer(minLength: 8)
                heading("CPU", .cpu, 62)
                heading("Memory", .memory, 78)
            }
            .frame(height: 26)
            VStack(spacing: 0) {
                ForEach(feed.now?.busiest(order, rows) ?? []) { row($0).transition(.opacity) }
            }
            .animation(Motion.reduced ? nil : .easeOut(duration: 0.25), value: feed.now?.busiest(order, rows).map(\.id))
            .frame(height: CGFloat(rows) * ActivityFace.rowHeight, alignment: .top)
            Text(hint).font(.system(size: 11)).foregroundStyle(CardText.quiet).frame(height: 24)
        }
        .padding(.top, 10).padding(.bottom, 6).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func summary(_ a: Activity) -> String {
        "\(Int(a.cpu.rounded()))% of the processor, \(size(a.used)) of \(size(Double(ProcessInfo.processInfo.physicalMemory))) in use"
    }
    private func heading(_ text: String, _ of: Activity.Order, _ width: CGFloat) -> some View {
        Text(text).font(.system(size: 11, weight: of == order ? .semibold : .regular)).foregroundStyle(of == order ? AnyShapeStyle(.primary) : CardText.quiet).frame(width: width, alignment: .trailing)
    }
    private func size(_ b: Double) -> String {
        b >= 1000 * 1_048_576 ? String(format: b >= 10_737_418_240 ? "%.0f GB" : "%.1f GB", b / 1_073_741_824) : String(format: "%.0f MB", b / 1_048_576)
    }
    private func row(_ p: Activity.Program) -> some View {
        HStack(spacing: 0) {
            Group {
                if let app = p.app { Image(nsImage: Icons.of(app)).resizable().frame(width: 18, height: 18) }
                else { Image(systemName: "gearshape").font(.system(size: 12)).foregroundStyle(CardText.quiet) }
            }
            .frame(width: 24, alignment: .leading)
            Text(verbatim: p.name).font(.system(size: 14)).lineLimit(1).truncationMode(.middle)
            if p.processes > 1 { Text("\(p.processes) processes").font(.system(size: 11)).foregroundStyle(CardText.quiet).lineLimit(1).padding(.leading, 8) }
            Spacer(minLength: 8)
            Text(String(format: "%.1f%%", p.cpu)).foregroundStyle(order == .cpu ? AnyShapeStyle(.primary) : CardText.quiet).frame(width: 62, alignment: .trailing)
            Text(size(p.memory)).foregroundStyle(order == .memory ? AnyShapeStyle(.primary) : CardText.quiet).frame(width: 78, alignment: .trailing)
        }
        .font(.system(size: 13).monospacedDigit())
        .frame(height: ActivityFace.rowHeight)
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
