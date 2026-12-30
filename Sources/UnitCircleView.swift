import SwiftUI

// The unit circle: the angles everyone learns round it, the one asked about with its radius, and the sine and the cosine
// as the sides of the triangle under it. What was asked for is in colour; the rest is grey.
struct UnitCircleView: View {
    let circle: UnitCircle

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZoomableDiagram { Canvas { context, size in draw(&context, size) } }.frame(height: 400)
            Text(circle.caption).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(circle.caption)
    }

    private static let ring = [0, 2, 3, 4, 6, 8, 9, 10, 12, 14, 15, 16, 18, 20, 21, 22]   // twelfths of π

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let asked = circle.marks.flatMap(\.asked), one = circle.marks.count == 1 ? circle.marks[0] : nil
        let rise = one.flatMap { m in asked.contains { ["tan", "atan"].contains($0) } ? tan(m.angle) : nil }.flatMap { abs($0) < 2.2 ? $0 : nil }   // the tangent, where there is room for it
        let zoom = max(1, size.height / 362)   // ZoomableDiagram draws it larger, not enlarged: its letters stay the size they are
        let R = min((size.height / 2 - 50), size.width / 2 - 60, rise.map { (size.height / 2 - 18) / max(1.2, abs($0) + 0.08) } ?? .infinity)
        let O = CGPoint(x: size.width / 2, y: size.height / 2)
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: O.x + x * R, y: O.y - y * R) }
        let ink = context.ink, accent = context.accentInk
        // The axes and the circle.
        let reach = 1 + 5 / Double(R)
        context.line(at(-reach, 0), at(reach, 0), .color(.primary.opacity(0.35)), 1)
        context.line(at(0, -reach), at(0, reach), .color(.primary.opacity(0.35)), 1)
        context.stroke(Path(ellipseIn: CGRect(x: O.x - R, y: O.y - R, width: 2 * R, height: 2 * R)), with: .color(.primary.opacity(0.55)), lineWidth: 1.5)

        // The angles round it, but where one asked about is, or beside it, or the tangent's line runs.
        let chosen = circle.marks.map { m in (m, twelfth: ((Int((m.angle * 12 / .pi).rounded()) % 24) + 24) % 24) }
        let tangent = asked.contains { ["tan", "atan"].contains($0) } && one != nil
        for k in UnitCircleView.ring {
            let a = Double(k) * .pi / 12
            context.fill(Path(ellipseIn: CGRect(origin: at(cos(a), sin(a)), size: .zero).insetBy(dx: -2, dy: -2)), with: .color(.primary.opacity(0.55)))
            guard !chosen.contains(where: { min(abs($0.twelfth - k), 24 - abs($0.twelfth - k)) < (R < 130 ? 2 : 1) }), !(tangent && (k <= 2 || k >= 22)) else { continue }
            name(circle.inDegrees ? t("\(k * 15)°") : piFraction(a) ?? t("0"), a, 11 * min(1.4, sqrt(zoom)), ink.withAlphaComponent(0.5))
        }
        func name(_ m: Math, _ a: Double, _ s: CGFloat, _ colour: NSColor) {
            let box = Typesetter.box(m, s), out = 11 + abs(cos(a)) * box.width / 2 + abs(sin(a)) * (box.ascent + box.descent) / 2
            context.write(m, CGPoint(x: O.x + cos(a) * (R + out), y: O.y - sin(a) * (R + out)), s, colour)
        }

        for (m, _) in chosen {
            let asked = m.asked
            let (c, s) = (cos(m.angle), sin(m.angle)), p = at(c, s), foot = at(c, 0)
            // The triangle, and in colour the side that was asked for.
            let ofSine = asked.contains { ["sin", "csc", "cot"].contains($0) }, ofCosine = asked.contains { ["cos", "sec", "cot"].contains($0) }
            if abs(s) > 1e-9 { context.line(foot, p, ofSine ? .color(.accentColor) : .color(.primary.opacity(0.5)), ofSine ? 3 : 1.5, ofSine ? [] : [4, 3]) }
            if abs(c) > 1e-9 { context.line(O, foot, ofCosine ? .color(.accentColor) : .color(.primary.opacity(0.5)), ofCosine ? 3 : 1.5, ofCosine ? [] : [4, 3]) }
            // The angle itself, from nought and as far round as it goes.
            let found = asked.contains { ["asin", "acos", "atan"].contains($0) }, turn = max(-2 * .pi, min(2 * .pi, m.angle)), r = min(R * 0.2, 30)
            if abs(turn) > 1e-9 {
                context.stroke(Path { path in for k in 0...60 { let a = turn * Double(k) / 60, q = CGPoint(x: O.x + r * cos(a), y: O.y - r * sin(a)); if k == 0 { path.move(to: q) } else { path.addLine(to: q) } } },
                               with: found ? .color(.accentColor) : .color(.primary.opacity(0.7)), lineWidth: found ? 3 : 1.5)
            }
            if tangent {
                let up = Double((size.height / 2 - 6) / R)
                context.line(at(1, -up), at(1, up), .color(.primary.opacity(0.3)), 1)
                if let rise {
                    context.line(c > 0 ? p : O, at(1, rise), .color(.primary.opacity(0.6)), 1.5, [4, 3])
                    if asked.contains("tan"), abs(rise) > 1e-9 { context.line(at(1, 0), at(1, rise), .color(.accentColor), 3) }
                    if let value = circle.tangent(m), abs(rise) > 1e-9 { let w = Typesetter.box(value, 15).width; context.write(value, CGPoint(x: at(1, 0).x + 10 + w / 2, y: at(1, rise / 2).y), 15, asked.contains("tan") ? accent : ink) }
                } else { context.line(at(-c, -s), at(c, s), .color(.primary.opacity(0.6)), 1.5, [4, 3]) }
            }
            context.line(O, p, .color(.primary), 2.5)
            context.dot(p)
            if !(tangent && abs(s) < 0.6 && c > 0) { name(m.name, m.angle + (rise.map { $0 * c > 0 ? 0.26 : -0.26 } ?? 0), 17, found ? accent : ink) }
            // How long each side is, where there is one angle: the height on whichever side of it has the more room.
            guard one != nil, !tangent else { continue }
            if abs(s) > 1e-9 {
                let box = Typesetter.box(m.y, 15), beyond = (1 - s * s / 4).squareRoot() - abs(c) > abs(c) / 2
                context.write(m.y, CGPoint(x: p.x + (c < -1e-9 ? -1 : 1) * (beyond ? 1 : -1) * (box.width / 2 + 8), y: (foot.y + p.y) / 2 + (beyond ? 0 : (s > 0 ? 1 : -1) * abs(foot.y - p.y) * 0.16)), 15, ofSine ? accent : ink.withAlphaComponent(0.75))
            }
            if abs(c) > 1e-9 {
                let box = Typesetter.box(m.x, 15)
                context.write(m.x, CGPoint(x: (O.x + foot.x) / 2, y: O.y + (s < -1e-9 ? -1 : 1) * ((box.ascent + box.descent) / 2 + 8)), 15, ofCosine ? accent : ink.withAlphaComponent(0.75))
            }
        }
    }
}
