import CoreGraphics
import Foundation

// A function's curve over a view as the branches it is drawn in, each a run of points across. It is
// sampled evenly, and then more closely wherever it climbs, so that what is drawn is the curve and
// not where the samples happened to fall: beside an asymptote a branch runs on until it is off the
// view, the same height however the graph is moved, and nothing joins it to the branch on the other
// side. A jump, as floor x makes, is a break too, and an end, as √x has at 0, is found exactly.
// Between one sample and the next, less than a point apart, sin(1/x) may go up and down without end: followed for so
// long and no longer, it is drawn there as what is seen of it, one stroke from the lowest it reached to the highest.
struct Trace {
    struct Branch {
        var points: [CGPoint]     // held just off the view where the curve leaves it
        var values: [Double]      // the curve's own value at each
        var startsAtBreak: Bool   // where it begins, or ends, at a break in the curve and not the edge of the view
        var endsAtBreak: Bool
    }

    private let f: (Double) -> Double
    private let low: Double, high: Double   // just off the view, where the curve is held
    private let fine: Double                // a climb that is drawn as one straight piece
    private var budget = 120_000             // values worked out at most, for a curve with more asymptotes than points across
    private static let most = 400           // and between two samples: a climb to an asymptote and back takes half of it
    private var allowance = Trace.most
    private var reached: (low: Double, high: Double)?   // the lowest and the highest since the last sample
    private var branches: [Branch] = []
    private var current: [CGPoint] = [], values: [Double] = []
    private var atBreak = false

    static func branches(_ f: @escaping (Double) -> Double, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>, samples: Int) -> [Branch] {
        var trace = Trace(f, ys)
        trace.run(xs, samples)
        return trace.branches
    }

    private init(_ f: @escaping (Double) -> Double, _ ys: ClosedRange<Double>) {
        self.f = f
        let height = ys.upperBound - ys.lowerBound
        (low, high, fine) = (ys.lowerBound - height * 0.1, ys.upperBound + height * 0.1, height / 40)
    }

    private func held(_ y: Double) -> Double { min(max(y, low), high) }
    private mutating func value(_ x: Double) -> Double {
        budget -= 1; allowance -= 1
        let y = f(x)
        if y.isFinite { reached = (min(reached?.low ?? y, y), max(reached?.high ?? y, y)) }
        return y
    }

    private mutating func add(_ p: (x: Double, y: Double)) { current.append(CGPoint(x: p.x, y: held(p.y))); values.append(p.y) }

    private mutating func close(atBreak broken: Bool) {
        if !current.isEmpty { branches.append(Branch(points: current, values: values, startsAtBreak: atBreak, endsAtBreak: broken)) }
        (current, values) = ([], [])
        atBreak = broken
    }

    private mutating func run(_ xs: ClosedRange<Double>, _ samples: Int) {
        let width = xs.upperBound - xs.lowerBound
        var knots: [(x: Double, y: Double)] = (0...samples).map { i in
            let x = xs.lowerBound + width * Double(i) / Double(samples)
            return (x, f(x))
        }
        knots = peaked(knots)
        for i in knots.indices {
            let p = knots[i]
            guard i > 0 else { if p.y.isFinite { add(p) } else { atBreak = true }; continue }
            let before = knots[i - 1]
            (allowance, reached) = (Trace.most, nil)
            let start = (branches: branches.count, points: current.count, atBreak: atBreak)
            defer { if allowance <= 0, before.y.isFinite, p.y.isFinite { stroke(from: start, before, p) } }
            // Growing to either side of a change of sign: an asymptote between, however flat it looks from here.
            if before.y.isFinite, p.y.isFinite, (before.y < 0) != (p.y < 0),
               // Beyond the edge of the view where that is where the point either side is.
               abs(i >= 2 ? knots[i - 2].y : value(2 * before.x - p.x)) < abs(before.y),
               abs(i + 1 < knots.count ? knots[i + 1].y : value(2 * p.x - before.x)) < abs(p.y), let (a, b) = asymptote(before, p) {
                join(before, a, 44)
                close(atBreak: true)
                add(b)
                join(b, p, 44)
                continue
            }
            step(before, p, 44)
        }
        close(atBreak: false)
    }

    // In place of all that was followed since the sample before: straight from the lowest to the highest.
    private mutating func stroke(from start: (branches: Int, points: Int, atBreak: Bool), _ p: (x: Double, y: Double), _ q: (x: Double, y: Double)) {
        guard let reached else { return }
        if branches.count > start.branches {
            (current, values) = (branches[start.branches].points, branches[start.branches].values)
            branches.removeSubrange(start.branches...)
        }
        current.removeSubrange(start.points...); values.removeSubrange(start.points...)
        atBreak = start.atBreak
        // From whichever of the two the curve is nearer as it comes in.
        let ends = abs(p.y - reached.low) < abs(p.y - reached.high) ? [reached.low, reached.high] : [reached.high, reached.low]
        for (i, y) in ends.enumerated() { add((p.x + (q.x - p.x) * Double(i + 1) / 3, y)) }
        add(q)
    }

    // A sharp peak between samples, as 1/x² has at 0, is a point of the curve like any other.
    private mutating func peaked(_ knots: [(x: Double, y: Double)]) -> [(x: Double, y: Double)] {
        var out: [(x: Double, y: Double)] = []
        for i in knots.indices {
            let p = knots[i]
            guard i > 0, i + 1 < knots.count, p.y.isFinite, knots[i - 1].y.isFinite, knots[i + 1].y.isFinite,
                  case let (l, m, r) = (abs(knots[i - 1].y), abs(p.y), abs(knots[i + 1].y)), m >= l, m >= r, m > 2 * min(l, r),
                  (knots[i - 1].y < 0) == (p.y < 0), (knots[i + 1].y < 0) == (p.y < 0), budget > 0 else { out.append(p); continue }
            var (a, b) = (knots[i - 1].x, knots[i + 1].x)
            let ratio = (5.0.squareRoot() - 1) / 2
            for _ in 0..<48 {
                let c = b - ratio * (b - a), d = a + ratio * (b - a)
                if abs(value(c)) > abs(value(d)) { b = d } else { a = c }
            }
            let x = (a + b) / 2, y = f(x)
            guard !(abs(y) <= m), x != p.x else { out.append(p); continue }
            out += x < p.x ? [(x, y), p] : [p, (x, y)]
        }
        return out
    }

    // The two sides of a jump from one sign to the other, closed in on; nil where it crosses zero between.
    private mutating func asymptote(_ p: (x: Double, y: Double), _ q: (x: Double, y: Double)) -> ((x: Double, y: Double), (x: Double, y: Double))? {
        var (a, b) = (p, q)
        for _ in 0..<44 {
            let x = (a.x + b.x) / 2
            guard x > a.x, x < b.x else { break }
            let y = value(x)
            guard y.isFinite else { break }
            if (y < 0) == (a.y < 0) { a = (x, y) } else { b = (x, y) }
        }
        return abs(a.y) > abs(p.y) && abs(b.y) > abs(q.y) ? (a, b) : nil
    }

    // From one point to the next, either of which may be where the curve is undefined.
    private mutating func step(_ p: (x: Double, y: Double), _ q: (x: Double, y: Double), _ depth: Int) {
        switch (p.y.isFinite, q.y.isFinite) {
        case (true, true): join(p, q, depth)
        case (true, false):
            let end = edge(from: p, to: q.x)
            if end.x != p.x { join(p, end, depth) }
            close(atBreak: true)
        case (false, true):
            close(atBreak: true)
            let start = edge(from: q, to: p.x)
            add(start)
            if start.x != q.x { join(start, q, depth) }
        case (false, false): break
        }
    }

    // As far as the curve is defined, towards where it is not.
    private mutating func edge(from p: (x: Double, y: Double), to x: Double) -> (x: Double, y: Double) {
        var (good, bad) = (p, x)
        for _ in 0..<44 {
            let mid = (good.x + bad) / 2
            guard mid != good.x, mid != bad, budget > 0 else { break }
            let y = value(mid)
            if y.isFinite { good = (mid, y) } else { bad = mid }
        }
        return good
    }

    // From one point to another, more closely while it climbs. A climb that never closes is a break.
    private mutating func join(_ p: (x: Double, y: Double), _ q: (x: Double, y: Double), _ depth: Int) {
        let climb = abs(held(q.y) - held(p.y))
        if climb <= fine { return add(q) }
        let x = (p.x + q.x) / 2
        guard depth > 0, x > p.x, x < q.x else {
            close(atBreak: true)
            return add(q)
        }
        guard budget > 0, allowance > 0 else {
            if climb > fine * 20 { close(atBreak: true) }
            return add(q)
        }
        let middle = (x: x, y: value(x))
        step(p, middle, depth - 1)
        step(middle, q, depth - 1)
    }
}

// Where a curve goes to and fro too often for its lines to be told apart, as csc x does from far off,
// lines drawn one by one are nothing but where the samples fell, and flicker as the graph is moved.
// The nearer they are together, the fainter they are drawn, and the values the curve takes there are
// shaded instead: above 1 and below −1 for csc x, between −1 and 1 for sin x. Everything is looked at
// on a grid that is fixed to the curve and not to the view, so that what is drawn moves with it.
struct Shading {
    struct Stretch { var xs: ClosedRange<Double>, lines: Double }      // how strongly the lines are drawn there, from 0 to 1
    struct Column { var x: Double, bands: [(low: Double, high: Double)] }   // the values taken about one x

    var stretches: [Stretch] = []
    var columns: [Column] = []

    // Turnings four points apart are drawn as they are, and a point and a half apart not at all.
    private static let (close, apart) = (1.5, 4.0)
    private static let samples = 48, around = 3

    // Nil where every line can be told from the next, which is nearly always.
    static func of(_ f: (Double) -> Double, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>, width: Double) -> Shading? {
        let span = xs.upperBound - xs.lowerBound, unit = width / span
        guard span > 0, width > 0, unit.isFinite else { return nil }
        let cell = pow(2, log2(16 / unit).rounded(.down))
        let first = (xs.lowerBound / cell).rounded(.down), last = (xs.upperBound / cell).rounded(.down)
        guard last - first < 400, abs(first) < 1e12, abs(last) < 1e12 else { return nil }
        let low = Int(first), high = Int(last)
        // Turnings to the cell, then about each cell, and so how far apart they are in points.
        let turnings = ((low - around)...(high + around)).map { Shading.turnings(f, Double($0) * cell, Double($0 + 1) * cell, samples) }
        // As many everywhere, as a periodic curve has: one strength for all of it, and not one that comes and goes.
        let mean = Double(turnings.reduce(0, +)) / Double(turnings.count)
        let groups = stride(from: 0, to: turnings.count - 7, by: 4).map { Double(turnings[$0..<($0 + 8)].reduce(0, +)) / 8 }
        let even = mean >= 1 && groups.allSatisfy { abs($0 - mean) < 0.3 * mean }
        let lines: [Double] = (low...high).map { k in
            let i = k - low, weights = (0...(2 * around)).map { around + 1 - abs($0 - around) }   // the nearest counting the most
            let near = zip(weights, turnings[i...(i + 2 * around)]).reduce(0) { $0 + $1.0 * $1.1 }
            guard even || near >= 6 else { return 1 }
            let spacing = even ? cell * unit / mean : Double(weights.reduce(0, +)) * cell * unit / Double(near)
            let t = min(max((spacing - close) / (apart - close), 0), 1)
            return (t * t * (3 - 2 * t) * 16).rounded() / 16
        }
        guard lines.contains(where: { $0 < 1 }) else { return nil }
        var out = Shading()
        for (i, w) in lines.enumerated() {
            let x = Double(low + i) * cell
            if let previous = out.stretches.last, previous.lines == w { out.stretches[out.stretches.count - 1].xs = previous.xs.lowerBound...(x + cell) }
            else { out.stretches.append(Stretch(xs: x...(x + cell), lines: w)) }
        }
        // A column to every cell, and one beyond each edge: no wider than a cell, so that where the
        // curve's size changes along it, as x sin x does, the shading follows it down to a point at 0.
        for k in (low - 1)...(high + 1) {
            let x = (Double(k) + 0.5) * cell, i = min(max(k - low, 0), lines.count - 1)
            let nearby = lines[max(0, i - 4)...min(lines.count - 1, i + 4)]
            if nearby.contains(where: { $0 < 1 }) { out.columns.append(Column(x: x, bands: bands(f, x, cell / 2, ys))) }
        }
        return out
    }

    // Where the samples go within a cell: one to each equal part of it, but anywhere in that part, so
    // that a curve keeping time with them is not taken for one that stands still.
    private static func place(_ i: Int, _ n: Int) -> Double {
        let wander = (Double(i) * 0.6180339887498949 + 0.31).truncatingRemainder(dividingBy: 1)
        return (Double(i) + wander) / Double(n)
    }

    // How many times the curve turns from rising to falling or back, between two values of x.
    private static func turnings(_ f: (Double) -> Double, _ a: Double, _ b: Double, _ n: Int) -> Int {
        let values = (0..<n).map { f(a + (b - a) * place($0, n)) }.filter(\.isFinite)
        guard !values.isEmpty else { return 0 }
        // Rounding is no turning.
        let least = 1e-9 * values.map(abs).sorted()[values.count / 2]
        var count = 0, direction = 0.0, last = values[0]
        for y in values.dropFirst() where abs(y - last) > least {
            let d = y > last ? 1.0 : -1
            if direction != 0, d != direction { count += 1 }
            (direction, last) = (d, y)
        }
        return count
    }

    // The values taken about an x: over a piece of the curve short enough to be followed, a few turnings long.
    private static func bands(_ f: (Double) -> Double, _ x: Double, _ reach: Double, _ ys: ClosedRange<Double>) -> [(low: Double, high: Double)] {
        var h = reach
        while h > 1e-9 * max(abs(x), reach), turnings(f, x - h, x + h, 64) > 12 { h /= 2 }
        var out: [(low: Double, high: Double)] = []
        let pieces = withoutActuallyEscaping(f) { Trace.branches($0, (x - h)...(x + h), ys, samples: 240) }
        for piece in pieces.map({ ($0.values.min()!, $0.values.max()!) }).sorted(by: { $0.0 < $1.0 }) {
            if let last = out.last, piece.0 <= last.high { out[out.count - 1].high = max(last.high, piece.1) } else { out.append((piece.0, piece.1)) }
        }
        return out
    }

    // The shaded region, as outlines: from column to column where they have as many bands, and
    // otherwise each to half way.
    func outlines(_ ys: ClosedRange<Double>, least: Double) -> [[CGPoint]] {
        let height = ys.upperBound - ys.lowerBound, low = ys.lowerBound - height, high = ys.upperBound + height
        func edges(_ band: (low: Double, high: Double)) -> (Double, Double) {
            var (a, b) = (min(max(band.low, low), high), min(max(band.high, low), high))
            if b - a < least { let m = (a + b) / 2; (a, b) = (m - least / 2, m + least / 2) }
            return (a, b)
        }
        var out: [[CGPoint]] = []
        func add(_ x0: Double, _ p: (Double, Double), _ x1: Double, _ q: (Double, Double)) {
            out.append([CGPoint(x: x0, y: p.0), CGPoint(x: x1, y: q.0), CGPoint(x: x1, y: q.1), CGPoint(x: x0, y: p.1)])
        }
        for (a, b) in zip(columns, columns.dropFirst()) {
            if a.bands.count == b.bands.count {
                for (p, q) in zip(a.bands, b.bands) { add(a.x, edges(p), b.x, edges(q)) }
            } else {
                let middle = (a.x + b.x) / 2
                for p in a.bands { add(a.x, edges(p), middle, edges(p)) }
                for q in b.bands { add(middle, edges(q), b.x, edges(q)) }
            }
        }
        return out
    }

    // The stretches with lines to be drawn, joined where they meet.
    var lined: [ClosedRange<Double>] {
        stretches.filter { $0.lines > 0 }.reduce(into: []) { out, s in
            if let last = out.last, last.upperBound == s.xs.lowerBound { out[out.count - 1] = last.lowerBound...s.xs.upperBound } else { out.append(s.xs) }
        }
    }
}

// Where the dashes of a curve begin: measured along it from a point that is the same whatever the
// view, so that the dashes are fixed to the curve.
enum Dashes {
    typealias Run = (points: [CGPoint], offset: CGFloat)   // in screen points, and how far along the curve from its fixed point it begins

    // How many times its length a dash is drawn: in step with the zoom, between 0.7 and 1.4.
    static func size(_ unit: Double) -> CGFloat {
        guard unit > 0, unit.isFinite else { return 1 }
        return CGFloat(unit / pow(2, log2(unit).rounded()))
    }

    // The roundest number between two: 0, then the whole number nearest it, then the one of fewest
    // binary places. It stays the same however far apart the two are moved, until it is no longer between them.
    static func roundest(_ a: Double, _ b: Double) -> Double? {
        guard a <= b, a.isFinite, b.isFinite else { return nil }
        if a <= 0, b >= 0 { return 0 }
        if b < 0 { return roundest(-b, -a).map { -$0 } }
        if a.rounded(.up) <= b { return a.rounded(.up) }
        var step = 0.5
        for _ in 0..<80 {
            let c = (b / step).rounded(.down) * step
            if c >= a, c > 0 { return c }
            step /= 2
        }
        return nil
    }
    // How round it is, the rounder the greater.
    private static func roundness(_ c: Double) -> Double {
        if c == 0 { return .infinity }
        return c == c.rounded() ? 1e9 / (abs(c) + 1) : Double(Int(c.exponent) - c.significandWidth)
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    // A function's pieces in view. It is traced a width beyond the view on each side, so that the
    // point a branch is measured from may be out of view.
    static func runs(_ f: @escaping (Double) -> Double, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>, samples: Int,
                     beyond: Double = 1, at: (Double, Double) -> CGPoint) -> [Run] {
        let width = xs.upperBound - xs.lowerBound
        let wide = (xs.lowerBound - width * beyond)...(xs.upperBound + width * beyond)
        return Trace.branches(f, wide, ys, samples: Int(Double(samples) * (1 + 2 * beyond))).flatMap { branch -> [Run] in
            guard branch.points.count > 1, let first = branch.points.first, let last = branch.points.last,
                  Double(last.x) >= xs.lowerBound, Double(first.x) <= xs.upperBound else { return [] }
            let points = zip(branch.points, branch.values).map { at(Double($0.x), $1) }
            let n = points.count
            // How far along each point is from the fixed one, reckoned outwards from it.
            var along = [CGFloat](repeating: 0, count: n)
            if !branch.startsAtBreak, !branch.endsAtBreak, first.x > 0 || last.x < 0, let start = fromZero(f, Double(first.x), width / Double(samples), at) {
                along[0] = start
                for i in 1..<n { along[i] = along[i - 1] + distance(points[i - 1], points[i]) }
            } else {
                // Not at a break itself, which is only found to the last figure.
                let a = Double(first.x) + (branch.startsAtBreak ? 1e-9 * max(1, abs(Double(first.x))) : 0)
                let b = Double(last.x) - (branch.endsAtBreak ? 1e-9 * max(1, abs(Double(last.x))) : 0)
                let x = roundest(a, b) ?? Double(first.x)
                let y = f(x), fixed = y.isFinite ? at(x, y) : points[0]
                let k = min(branch.points.firstIndex { Double($0.x) >= x } ?? n - 1, n - 1)
                along[k] = distance(fixed, points[k])
                for i in stride(from: k + 1, to: n, by: 1) { along[i] = along[i - 1] + distance(points[i - 1], points[i]) }
                if k > 0 {
                    along[k - 1] = -distance(fixed, points[k - 1])
                    for i in stride(from: k - 2, through: 0, by: -1) { along[i] = along[i + 1] - distance(points[i], points[i + 1]) }
                }
            }
            // Where it is in view, and one point beyond at each end.
            var out: [Run] = [], i = 0
            func held(_ i: Int) -> Bool { Double(branch.points[i].y) != branch.values[i] }
            func drawn(_ i: Int) -> CGPoint { at(Double(branch.points[i].x), Double(branch.points[i].y)) }
            while i < n {
                if held(i) { i += 1; continue }
                var j = i
                while j + 1 < n, !held(j + 1) { j += 1 }
                var run = Array(points[i...j]), offset = along[i]
                if i > 0 { run.insert(drawn(i - 1), at: 0); offset -= distance(run[0], points[i]) }
                if j + 1 < n { run.append(drawn(j + 1)) }
                out.append((run, offset))
                i = j + 1
            }
            return out
        }
    }

    // From x = 0 along the curve, by steps that are the same however the view is moved.
    private static func fromZero(_ f: (Double) -> Double, _ x: Double, _ spacing: Double, _ at: (Double, Double) -> CGPoint) -> CGFloat? {
        let step = pow(2, log2(spacing).rounded(.down)) * (x < 0 ? -1 : 1)
        guard abs(x / step) < 20_000 else { return nil }
        var length: CGFloat = 0, last = at(0, f(0)), k = 1.0
        guard f(0).isFinite else { return nil }
        while true {
            let next = abs(k * step) < abs(x) ? k * step : x, y = f(next)
            guard y.isFinite else { return nil }
            let p = at(next, y)
            length += distance(last, p)
            last = p
            if next == x { break }
            k += 1
        }
        return x < 0 ? -length : length
    }

    // A contour, from where it crosses the roundest line across or up, in the direction that line is crossed.
    static func run(_ line: [CGPoint], at: (Double, Double) -> CGPoint) -> Run {
        var best: (segment: Int, point: CGPoint, rank: (Double, Int, Double), forward: Bool)?
        for i in 0..<max(0, line.count - 1) {
            let (p, q) = (line[i], line[i + 1])
            let (px, py, qx, qy) = (Double(p.x), Double(p.y), Double(q.x), Double(q.y))
            if px != qx, let c = roundest(min(px, qx), max(px, qx)) {
                let y = py + (c - px) / (qx - px) * (qy - py), rank = (roundness(c), 1, y)
                if best.map({ $0.rank < rank }) ?? true { best = (i, CGPoint(x: c, y: y), rank, qx > px) }
            }
            if py != qy, let c = roundest(min(py, qy), max(py, qy)) {
                let x = px + (c - py) / (qy - py) * (qx - px), rank = (roundness(c), 0, x)
                if best.map({ $0.rank < rank }) ?? true { best = (i, CGPoint(x: x, y: c), rank, qy > py) }
            }
        }
        func screen(_ p: CGPoint) -> CGPoint { at(Double(p.x), Double(p.y)) }
        guard let best else { return (line.map(screen), 0) }
        var before = Array(line[...best.segment]), after = Array(line[(best.segment + 1)...])
        if line.first == line.last, line.count > 2 {
            // A loop begins and ends there.
            var round = [best.point] + after + before.dropFirst() + [best.point]
            if !best.forward { round.reverse() }
            return (round.map(screen), 0)
        }
        if !best.forward { (before, after) = (after.reversed(), before.reversed()) }
        let points = (before + [best.point] + after).map(screen)
        let start = zip(points[..<before.count], points[1...before.count]).reduce(0) { $0 + distance($1.0, $1.1) }
        return (points, -start)
    }
}

// Traces g(x, y) = 0 across a rectangle by marching squares: g is sampled on a grid, the curve
// crosses each cell edge whose ends differ in sign, at the point found by interpolating, and the
// crossings in a cell are joined. Neighbouring cells share their edges, so the pieces join up
// into whole lines, which keeps a dashed line's dashes even.
enum Contour {
    // The grid for a view: some two hundred columns and half as many rows, its lines where they are
    // whatever the view, so that the curve is the same curve as it is moved.
    static func grid(_ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>) -> (xs: ClosedRange<Double>, ys: ClosedRange<Double>, columns: Int, rows: Int) {
        func aligned(_ r: ClosedRange<Double>, _ count: Double) -> (ClosedRange<Double>, Int) {
            let step = pow(2, (2 * log2((r.upperBound - r.lowerBound) / count)).rounded(.down) / 2)
            let low = (r.lowerBound / step).rounded(.down), high = (r.upperBound / step).rounded(.up)
            guard high - low < 1000, high > low else { return (r, Int(count)) }
            return ((low * step)...(high * step), Int(high - low))
        }
        let (x, columns) = aligned(xs, 160), (y, rows) = aligned(ys, 100)
        return (x, y, columns, rows)
    }

    static func lines(_ g: (Double, Double) -> Double, _ xs: ClosedRange<Double>, _ ys: ClosedRange<Double>,
                      columns: Int = 160, rows: Int = 100) -> [[CGPoint]] {
        let dx = (xs.upperBound - xs.lowerBound) / Double(columns), dy = (ys.upperBound - ys.lowerBound) / Double(rows)
        var v = [[Double]](repeating: [Double](repeating: 0, count: columns + 1), count: rows + 1)
        for j in 0...rows { for i in 0...columns { v[j][i] = g(xs.lowerBound + Double(i) * dx, ys.lowerBound + Double(j) * dy) } }

        // Each crossing is named by its edge: horizontal edges even, vertical odd.
        var at: [Int: CGPoint] = [:]
        var links: [Int: [Int]] = [:]
        func crossing(_ i: Int, _ j: Int, horizontal: Bool) -> Int? {
            let (a, b) = horizontal ? (v[j][i], v[j][i + 1]) : (v[j][i], v[j + 1][i])
            guard a.isFinite, b.isFinite, (a < 0) != (b < 0) else { return nil }
            let id = (j * (columns + 1) + i) * 2 + (horizontal ? 0 : 1)
            if at[id] == nil {
                let f = a / (a - b)
                let x = xs.lowerBound + (Double(i) + (horizontal ? f : 0)) * dx
                let y = ys.lowerBound + (Double(j) + (horizontal ? 0 : f)) * dy
                at[id] = CGPoint(x: x, y: y)
            }
            return id
        }
        func link(_ a: Int, _ b: Int) {
            links[a, default: []].append(b)
            links[b, default: []].append(a)
        }
        for j in 0..<rows {
            for i in 0..<columns {
                let bottom = crossing(i, j, horizontal: true), top = crossing(i, j + 1, horizontal: true)
                let left = crossing(i, j, horizontal: false), right = crossing(i + 1, j, horizontal: false)
                let found = [bottom, right, top, left].compactMap { $0 }
                if found.count == 2 {
                    link(found[0], found[1])
                } else if found.count == 4, let bottom, let right, let top, let left {
                    // A saddle: the value at the middle says which way the two pieces bend.
                    let centre = (v[j][i] + v[j][i + 1] + v[j + 1][i] + v[j + 1][i + 1]) / 4
                    if (centre < 0) == (v[j][i] < 0) { link(bottom, right); link(top, left) } else { link(bottom, left); link(top, right) }
                }
            }
        }

        // Walk the joins: open lines from their ends first, then whatever is left, which is loops.
        var seen: Set<Int> = []
        var out: [[CGPoint]] = []
        let starts = links.keys.filter { links[$0]!.count == 1 } + links.keys.filter { links[$0]!.count != 1 }
        for start in starts where !seen.contains(start) {
            var line: [CGPoint] = []
            var current: Int? = start
            while let c = current, !seen.contains(c) {
                seen.insert(c)
                line.append(at[c]!)
                current = links[c]?.first { !seen.contains($0) }
            }
            if let first = links[start], first.count == 2, let close = at[start], line.count > 2 { line.append(close) }
            if line.count > 1 { out.append(line) }
        }
        return out
    }
}
