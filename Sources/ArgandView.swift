import SwiftUI

extension GraphicsContext {
    // Typeset as in the working, fractions stacked, with its middle at the point.
    func write(_ m: Math, _ p: CGPoint, _ size: CGFloat, _ colour: NSColor) {
        let box = Typesetter.box(m, size), corner = CGPoint(x: p.x - box.width / 2, y: p.y + (box.ascent - box.descent) / 2)
        withCGContext { c in
            c.saveGState()
            c.textMatrix = .identity
            c.translateBy(x: corner.x, y: corner.y)
            c.scaleBy(x: 1, y: -1)
            c.setFillColor(colour.cgColor); c.setStrokeColor(colour.cgColor)
            box.draw(c, .zero)
            c.restoreGState()
        }
    }
    func line(_ a: CGPoint, _ b: CGPoint, _ shade: Shading, _ width: CGFloat, _ dash: [CGFloat] = []) {
        stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: shade, style: StrokeStyle(lineWidth: width, lineCap: dash.isEmpty ? .round : .butt, dash: dash))
    }
    func dot(_ p: CGPoint) {
        fill(Path(ellipseIn: CGRect(origin: p, size: .zero).insetBy(dx: -6.5, dy: -6.5)), with: .style(.background))
        fill(Path(ellipseIn: CGRect(origin: p, size: .zero).insetBy(dx: -4.5, dy: -4.5)), with: .color(.primary))
    }
    // What letters are drawn in: that of the text, and of what was asked for.
    var ink: NSColor { environment.colorScheme == .dark ? .white : .black }
    var accentInk: NSColor { NSColor.controlAccentColor.blended(withFraction: 0.25, of: ink) ?? .controlAccentColor }
}

// The complex plane, in the manner of the unit circle: the number, the line to it from nought, the angle of that, and its real
// and imaginary parts as the sides under it. What was asked for is in colour; the rest is grey.
struct ArgandView: View {
    let argand: Argand

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZoomableDiagram { Canvas { context, size in draw(&context, size) } }.frame(height: 360)
            Text(argand.caption).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(argand.caption)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let all = argand.points.map(\.z), largest = all.map(\.modulus).max() ?? 1
        // Nought and every point in view, a unit across as long as a unit up, with a margin for what is written round them.
        let (l, r) = (min(0, all.map(\.re).min()!), max(0, all.map(\.re).max()!)), (b, u) = (min(0, all.map(\.im).min()!), max(0, all.map(\.im).max()!))
        let (across, up) = (max(r - l, largest * 0.35), max(u - b, largest * 0.35)), (mx, my) = (CGFloat(92), CGFloat(48))
        let k = min((size.width - 2 * mx) / across, (size.height - 2 * my) / up)
        let O = CGPoint(x: size.width / 2 - (l + r) / 2 * k, y: size.height / 2 + (b + u) / 2 * k)
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: O.x + x * k, y: O.y - y * k) }
        let ink = context.ink, accent = context.accentInk, quiet = ink.withAlphaComponent(0.75)

        // Squares of 1, 2 or 5 of some power of ten, and the axes with their names.
        let rough = 44 / Double(k), ten = pow(10, floor(log10(rough))), step = [1, 2, 5, 10].map { $0 * ten }.first { $0 >= rough } ?? 10 * ten
        var grid = Path()
        for i in Int((Double(-O.x / k) / step).rounded(.up))...Int((Double((size.width - O.x) / k) / step).rounded(.down)) { let x = O.x + Double(i) * step * k; grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
        for i in Int((Double((O.y - size.height) / k) / step).rounded(.up))...Int((Double(O.y / k) / step).rounded(.down)) { let y = O.y - Double(i) * step * k; grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)) }
        context.stroke(grid, with: .color(.primary.opacity(0.08)), lineWidth: 0.5)
        context.line(CGPoint(x: 0, y: O.y), CGPoint(x: size.width, y: O.y), .color(.primary.opacity(0.4)), 1)
        context.line(CGPoint(x: O.x, y: 0), CGPoint(x: O.x, y: size.height), .color(.primary.opacity(0.4)), 1)
        // The axes' names, on the side of each that has less on it; and not where a short side is named across the axis.
        let short = argand.points.count == 1 && all[0].re > 0 && all[0].im != 0 && abs(all[0].im) * k < 45
        let above = (u >= -b) != short
        context.write(t("Re"), CGPoint(x: size.width - 16, y: O.y + (above ? 13 : -13)), 13, ink.withAlphaComponent(0.6))
        context.write(t("Im"), CGPoint(x: O.x + (r >= -l ? -15 : 15), y: 12), 13, ink.withAlphaComponent(0.6))

        for (i, p) in argand.points.enumerated() {
            let z = p.z, end = at(z.re, z.im), foot = at(z.re, 0), reach = hypot(end.x - O.x, end.y - O.y), reflected = argand.isConjugate && i == 1, whole = argand.points.count == 1
            func asked(_ f: String) -> Bool { argand.asked.contains(f) }
            func side(_ a: CGPoint, _ b: CGPoint, _ on: Bool) { context.line(a, b, on ? .color(.accentColor) : .color(.primary.opacity(0.5)), on ? 3 : 1.5, on ? [] : [4, 3]) }
            if z.im != 0, z.re != 0 || asked("imag") { side(foot, end, asked("imag")) }
            if z.re != 0, z.im != 0 || asked("real") { side(O, foot, asked("real")) }
            // The angle, the short way round, from −π to π.
            let angle = z.argument, radius = min(reach * 0.26, 38)
            if angle != 0, !reflected {
                context.stroke(Path { path in for n in 0...60 { let a = angle * Double(n) / 60, q = CGPoint(x: O.x + radius * cos(a), y: O.y - radius * sin(a)); if n == 0 { path.move(to: q) } else { path.addLine(to: q) } } },
                               with: asked("arg") ? .color(.accentColor) : .color(.primary.opacity(0.7)), lineWidth: asked("arg") ? 3 : 1.5)
            }
            let straight = z.im == 0 && asked("real") || z.re == 0 && asked("imag")   // the part is then the line itself
            if !straight || asked("abs") { context.line(O, end, asked("abs") || reflected && asked("conj") ? .color(.accentColor) : .color(.primary), asked("abs") ? 3 : 2.5) }
            context.dot(end)

            // The number beyond its point, kept on the page.
            func box(_ m: Math, _ s: CGFloat) -> CGSize { let b = Typesetter.box(m, s); return CGSize(width: b.width, height: b.ascent + b.descent) }
            let name = box(p.name, 17), out = CGVector(dx: (end.x - O.x) / max(reach, 1), dy: (end.y - O.y) / max(reach, 1))
            // One on an axis goes to the side of it, clear of what the axis is called.
            context.write(p.name, z.re == 0 ? CGPoint(x: end.x + name.width / 2 + 13, y: end.y) : CGPoint(x: min(max(end.x + out.dx * (name.width / 2 + 12), name.width / 2 + 4), size.width - name.width / 2 - 4),
                                          y: min(max(end.y + out.dy * (name.height / 2 + 12), name.height / 2 + 2), size.height - name.height / 2 - 2)), 17, reflected ? accent : ink)
            guard whole else { continue }

            // Its length beside the line, on the side away from the triangle; its parts under the sides; the angle within it.
            let length = row(t("|z| = "), p.modulus), l = box(length, 15), middle = CGPoint(x: (O.x + end.x) / 2, y: (O.y + end.y) / 2)
            var normal = CGVector(dx: out.dy, dy: -out.dx)
            if normal.dx * (foot.x - middle.x) + normal.dy * (O.y - middle.y) > 0 || (z.im == 0 && normal.dy > 0) || (z.re == 0 && normal.dx > 0) { normal = CGVector(dx: -normal.dx, dy: -normal.dy) }
            let off = abs(normal.dx) * l.width / 2 + abs(normal.dy) * l.height / 2 + 9
            context.write(length, CGPoint(x: middle.x + normal.dx * off, y: middle.y + normal.dy * off), 15, asked("abs") ? accent : quiet)
            let below: CGFloat = z.im < 0 ? -1 : 1, right: CGFloat = z.re < 0 ? -1 : 1
            if z.re != 0 { let m = row(t("Re = "), p.re), s = box(m, 15); context.write(m, CGPoint(x: (O.x + foot.x) / 2, y: O.y + below * (s.height / 2 + 9)), 15, asked("real") ? accent : quiet) }
            if z.im != 0 { let m = row(t("Im = "), p.im), s = box(m, 15), low = abs(foot.y - end.y) < s.height + 22   // too short a side to have it beside it: across the axis
                context.write(m, CGPoint(x: foot.x + right * (s.width / 2 + 9), y: low ? O.y + below * (s.height / 2 + 9) : (foot.y + end.y) / 2), 15, asked("imag") ? accent : quiet) }
            if angle != 0 {
                // On the line that halves it, far enough out to be clear of both its sides; or beyond nought, where it is too narrow for that.
                // As near as is read off a drawing: what is under it has the rest.
                let argument = p.argument.plain.contains("π") || p.argument.plain.contains("/") ? p.argument : t(String(format: "%.3g", angle).replacingOccurrences(of: "-", with: "−"))
                let s = box(argument, 15), half = angle / 2, wide = abs(cos(half)) * s.width / 2 + abs(sin(half)) * s.height / 2
                let far = max(radius + 7 + wide, abs(angle) < .pi / 2 ? (s.height / 2 + 5) / CGFloat(tan(abs(half))) + s.width / 2 : 0)
                let fits = far + wide < reach * 0.8
                context.write(argument, fits ? CGPoint(x: O.x + far * cos(half), y: O.y - far * sin(half)) : CGPoint(x: O.x - right * (s.width / 2 + 12), y: O.y - below * (s.height / 2 + 9)), 15, asked("arg") ? accent : quiet)
            }
        }
    }
}
