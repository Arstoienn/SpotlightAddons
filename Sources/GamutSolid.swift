import SwiftUI

// The chromaticity diagram stood up. The flat diagram says which colour, and not how light: a red and a dark
// red are one point on it. Here the diagram lies on the ground and its third measure, the luminance Y, is the
// height above it, so that the two stand one over the other; and all that a screen can show is a solid, the
// cube of its red, green and blue as it lies there, wide at the foot and drawn in to white at the top.
//
// Seen from straight above it is the flat diagram, point for point: the one tips over into the other.
struct GamutSolid {
    // Where it is seen from: degrees round it, and degrees up from the ground, 90 being from above.
    struct Pose: Equatable {
        var turn = 0.0, tilt = 90.0, zoom = 1.0
        static let above = Pose(), standing = Pose(turn: -32, tilt: 20)
        static func between(_ a: Pose, _ b: Pose, _ e: Double) -> Pose {
            Pose(turn: a.turn + (b.turn - a.turn) * e, tilt: a.tilt + (b.tilt - a.tilt) * e, zoom: a.zoom + (b.zoom - a.zoom) * e)
        }
        // Turned by a drag of so many points; never seen from under the ground.
        func turned(_ by: CGSize) -> Pose { Pose(turn: turn + by.width * 0.45, tilt: min(90, max(4, tilt + by.height * 0.35)), zoom: zoom) }
    }

    static let height = 0.72        // of Y = 1, as long as so much of x or y

    // x, y and Y to the page, and how far away. The ground is a plane seen at a slant, so what is flat on it,
    // the horseshoe and its colours, is drawn as a picture put through the same slant.
    struct Projection {
        let size: CGSize, pose: Pose
        private let middle = (x: 0.375, y: 0.43)
        private var unit: Double {
            let flat = Double(size.height) / 0.94, up = min(flat * 0.98, Double(size.width) / 1.12), e = pow(max(0, (pose.tilt - 20) / 70), 2)
            return (up + (flat - up) * min(1, e)) * pose.zoom
        }
        func callAsFunction(_ x: Double, _ y: Double, _ Y: Double) -> (at: CGPoint, depth: Double) {
            let a = pose.turn * .pi / 180, e = pose.tilt * .pi / 180, (u, v) = (x - middle.x, y - middle.y)
            let across = u * cos(a) - v * sin(a), away = u * sin(a) + v * cos(a), up = Y * GamutSolid.height
            let lift = GamutSolid.height * 0.34
            return (CGPoint(x: Double(size.width) / 2 + unit * across, y: Double(size.height) / 2 - unit * (away * sin(e) + (up - lift) * cos(e))),
                    away * cos(e) - up * sin(e))
        }
        // The slant of the ground, for a picture whose corners are at x and y.
        func ground(_ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>) -> CGAffineTransform {
            let o = self(xs.lowerBound, ys.upperBound, 0).at, p = self(xs.upperBound, ys.upperBound, 0).at, q = self(xs.lowerBound, ys.lowerBound, 0).at
            return CGAffineTransform(a: p.x - o.x, b: p.y - o.y, c: q.x - o.x, d: q.y - o.y, tx: o.x, ty: o.y)
        }
    }

    // MARK: The solid

    struct Face { let corners: [(Double, Double, Double)], colour: Color }
    struct Mesh { let faces: [Face], edges: [[(Double, Double, Double)]] }
    nonisolated(unsafe) private static var kept: [Gamut: Mesh] = [:]

    // The six sides of the cube, each in squares, and its twelve edges, as they lie in x, y and Y.
    static func mesh(_ gamut: Gamut) -> Mesh {
        if let mesh = kept[gamut] { return mesh }
        func place(_ c: [Double]) -> (Double, Double, Double) {
            let l = c.map(gamut.decode), (X, Y, Z) = gamut.toXYZ((l[0], l[1], l[2])), sum = X + Y + Z
            return sum > 1e-9 ? (X / sum, Y / sum, Y) : (ChromaticityDiagram.white.0, ChromaticityDiagram.white.1, 0)
        }
        func colour(_ c: [Double]) -> Color {
            if gamut == .srgb { return Color(.sRGB, red: c[0], green: c[1], blue: c[2]) }
            let l = c.map(gamut.decode)
            return RGBA(xyz: gamut.toXYZ((l[0], l[1], l[2]))).shown
        }
        let n = 13
        var faces: [Face] = [], edges: [[(Double, Double, Double)]] = []
        for axis in 0..<3 {
            for end in [0.0, 1.0] {
                // Black has no place on the ground: the sides that meet there begin a hair from it.
                func at(_ i: Double, _ j: Double) -> [Double] {
                    var c = [0.0, 0, 0]
                    c[axis] = end; c[(axis + 1) % 3] = i / Double(n); c[(axis + 2) % 3] = j / Double(n)
                    if c.max()! < 0.02 { c[(axis + 1) % 3] = 0.02; c[(axis + 2) % 3] = 0.02 }
                    return c
                }
                for i in 0..<n { for j in 0..<n {
                    let (p, q) = (Double(i), Double(j))
                    faces.append(Face(corners: [at(p, q), at(p + 1, q), at(p + 1, q + 1), at(p, q + 1)].map(place), colour: colour(at(p + 0.5, q + 0.5))))
                } }
            }
            for i in [0.0, 1.0] { for j in [0.0, 1.0] {
                edges.append((0...24).map { k in
                    var c = [0.0, 0, 0]
                    c[axis] = max(Double(k) / 24, i + j == 0 ? 0.02 : 0); c[(axis + 1) % 3] = i; c[(axis + 2) % 3] = j
                    return place(c)
                })
            } }
        }
        kept[gamut] = Mesh(faces: faces, edges: edges)
        return kept[gamut]!
    }

    // The smallest of the three whose triangle every colour here lies in, however light it is; the largest, where one lies in none.
    static func gamut(of colours: [RGBA]) -> Gamut {
        Gamut.allCases.first { g in colours.allSatisfy { c in let l = g.fromXYZ(c.xyz); return [l.0, l.1, l.2].allSatisfy { $0 > -1e-4 } } } ?? .rec2020
    }

    // MARK: Drawing

    static func draw(_ context: GraphicsContext, _ size: CGSize, _ pose: Pose, _ scene: Chromaticity.Scene, ground: CGImage?, focus: Int?, share: Double) {
        let at = Projection(size: size, pose: pose), standing = min(1, max(0, (90 - pose.tilt) / 45))   // 0 from above, where height is not seen
        func path(_ points: [(Double, Double, Double)], closed: Bool = false) -> Path {
            Path { p in p.addLines(points.map { at($0.0, $0.1, $0.2).at }); if closed { p.closeSubpath() } }
        }

        // The ground: the horseshoe with its colours, dimmed as the solid rises off it.
        let shoe = path(ChromaticityDiagram.smoothLocus.map { ($0.0, $0.1, 0) }, closed: true)
        if let ground {
            context.drawLayer { layer in
                layer.clip(to: shoe)
                layer.opacity = 0.85 - 0.6 * standing
                layer.concatenate(at.ground(ChromaticityDiagram.ground.x, ChromaticityDiagram.ground.y))
                layer.draw(Image(decorative: ground, scale: 1), in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
        }
        context.stroke(shoe, with: .color(.primary.opacity(0.5)), lineWidth: 0.8)
        for point in ChromaticityDiagram.locus where [460, 480, 520, 560, 600, 700].contains(point.0) {
            let (w, p) = (ChromaticityDiagram.white, at(point.1, point.2, 0).at), c = at(w.0, w.1, 0).at, length = max(hypot(p.x - c.x, p.y - c.y), 1)
            context.draw(Text("\(point.0)").font(.system(size: 9)).foregroundStyle(.secondary), at: CGPoint(x: p.x + (p.x - c.x) / length * 14, y: p.y + (p.y - c.y) / length * 10))
        }

        // The solid, furthest first: glass, through which the colours inside it are seen.
        if standing > 0 {
            let gamut = gamut(of: scene.marks.map(\.colour)), mesh = mesh(gamut)
            let faces = mesh.faces.map { f in let c = f.corners.map { at($0.0, $0.1, $0.2) }; return (points: c.map(\.at), depth: c.reduce(0) { $0 + $1.depth }, colour: f.colour) }.sorted { $0.depth > $1.depth }
            context.drawLayer { layer in
                layer.opacity = 0.5 * standing
                for f in faces {
                    let square = Path { p in p.addLines(f.points); p.closeSubpath() }
                    layer.fill(square, with: .color(f.colour))
                    layer.stroke(square, with: .color(f.colour), lineWidth: 0.6)   // no page between one square and the next
                }
            }
            for edge in mesh.edges { context.stroke(path(edge), with: .color(.white.opacity(0.4 * standing)), style: StrokeStyle(lineWidth: 0.8, lineJoin: .round)) }

            // The scale of Y, at whichever corner of the ground is furthest left.
            let corner = [(0.0, 0.0), (0.75, 0.0), (0.0, 0.85), (0.75, 0.85)].min { at($0.0, $0.1, 0).at.x < at($1.0, $1.1, 0).at.x }!
            context.stroke(path([(corner.0, corner.1, 0), (corner.0, corner.1, 1)]), with: .color(.primary.opacity(0.4 * standing)), lineWidth: 1)
            for v in [0, 0.25, 0.5, 0.75, 1] {
                let p = at(corner.0, corner.1, v).at
                context.stroke(Path { $0.move(to: p); $0.addLine(to: CGPoint(x: p.x + 5, y: p.y)) }, with: .color(.primary.opacity(0.4 * standing)), lineWidth: 1)
                guard pose.tilt < 65, v != 0.25, v != 0.75 else { continue }
                context.draw(Text((v == 1 ? "Y = " : "") + decimal(v)).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.secondary), at: CGPoint(x: p.x + 9, y: p.y), anchor: .leading)
            }
            context.draw(Text(gamut.rawValue).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary.opacity(standing)), at: CGPoint(x: size.width - 18, y: 16), anchor: .topTrailing)
        }

        // The answer's colours, each at its height, and a dashed line down to where the flat diagram has it.
        func place(_ c: RGBA) -> (Double, Double, Double) { let v = c.xyY; return (c.xy.0, c.xy.1, min(1.25, max(0, v.2))) }
        let marks = scene.marks.map { place($0.colour) }
        func thread(_ p: Path, _ width: CGFloat = 1.4) {
            context.stroke(p, with: .color(.black.opacity(0.35)), style: StrokeStyle(lineWidth: width + 1.6, lineCap: .round, lineJoin: .round))
            context.stroke(p, with: .color(.white.opacity(0.95)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        for (x, y, Y) in marks where standing > 0 && Y > 0.004 {
            context.stroke(path([(x, y, 0), (x, y, Y)]), with: .color(.primary.opacity(0.75 * standing)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            let p = at(x, y, 0).at
            context.fill(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(.primary.opacity(0.75 * standing)))
        }
        if scene.path.count > 1 { thread(path(scene.path.map(place))) }
        for (a, b) in scene.lines { thread(path([marks[a], marks[b]])) }

        var placed: [CGRect] = []
        for (i, mark) in scene.marks.enumerated().sorted(by: { at(marks[$0.offset].0, marks[$0.offset].1, marks[$0.offset].2).depth > at(marks[$1.offset].0, marks[$1.offset].1, marks[$1.offset].2).depth }) {
            let p = at(marks[i].0, marks[i].1, marks[i].2).at, r: CGFloat = mark.small ? 3.5 : mark.result ? 8 : 6.5
            func ring(_ by: CGFloat) -> Path { Path(ellipseIn: CGRect(x: p.x - r - by, y: p.y - r - by, width: 2 * (r + by), height: 2 * (r + by))) }
            context.fill(ring(0), with: .color(mark.colour.shown))
            context.stroke(ring(0), with: .color(.white), lineWidth: 1.5)
            if i == focus { context.stroke(ring(4), with: .color(.white.opacity(0.85)), lineWidth: 1.5) }
            guard !mark.label.isEmpty else { continue }
            let text = context.resolve(Text(mark.input == nil && !mark.result ? mark.label : ChromaticityDiagram.caption(mark))
                .font(.system(size: 11, weight: mark.result ? .semibold : .medium, design: .monospaced)).foregroundStyle(.white))
            let measure = text.measure(in: CGSize(width: 240, height: 20))
            var plate = CGRect(x: p.x + r + 7, y: p.y - measure.height / 2 - 2, width: measure.width + 12, height: measure.height + 4)
            if plate.maxX > size.width - 6 { plate.origin.x = p.x - r - 7 - plate.width }
            while placed.contains(where: { $0.insetBy(dx: 0, dy: -1).intersects(plate) }) { plate.origin.y += plate.height + 2 }
            placed.append(plate)
            context.fill(Path(roundedRect: plate, cornerRadius: plate.height / 2), with: .color(.black.opacity(0.55)))
            context.draw(text, at: CGPoint(x: plate.midX, y: plate.midY))
        }
    }

    // The colour under the pointer, or near enough to it.
    static func mark(at point: CGPoint, _ size: CGSize, _ pose: Pose, _ scene: Chromaticity.Scene) -> Int? {
        let at = Projection(size: size, pose: pose)
        return scene.marks.indices.map { i -> (Int, CGFloat) in
            let c = scene.marks[i].colour, p = at(c.xy.0, c.xy.1, min(1.25, max(0, c.xyY.2))).at
            return (i, hypot(p.x - point.x, p.y - point.y))
        }.filter { $0.1 < 16 }.min { $0.1 < $1.1 }?.0
    }
}
