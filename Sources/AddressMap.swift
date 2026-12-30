import MapKit
import Metal
import SwiftUI

// Where this Mac's public address is, as near as is known without telling one more company of it: Cloudflare, in
// answering what the address is, says too what country it is of and at which of its data centres the question came
// in, named as airports are, TPE. That is a place near by, mostly; where it is in another country it is not taken,
// and the country alone is shown.
@Observable final class Whereabouts {
    static let shared = Whereabouts()
    private(set) var state = Addresses.Outside()
    private(set) var place: Place?
    @ObservationIgnored private var watching: NSObjectProtocol?
    @ObservationIgnored private var located: String?

    // Asked for as the map comes on screen, and not before.
    func look() {
        if watching == nil {
            watching = NotificationCenter.default.addObserver(forName: Addresses.changed, object: nil, queue: .main) { [weak self] _ in self?.take() }
        }
        Addresses.ask()
        take()
    }

    private func take() {
        state = Addresses.outside
        guard state.done, let country = state.country, located != country + (state.centre ?? "") else { return }
        located = country + (state.centre ?? "")
        guard let code = state.centre else { return whole(country) }
        let ask = MKLocalSearch.Request()
        ask.naturalLanguageQuery = code + " airport"
        ask.resultTypes = .pointOfInterest
        ask.pointOfInterestFilter = MKPointOfInterestFilter(including: [.airport])
        ask.region = MKCoordinateRegion(.world)
        MKLocalSearch(request: ask).start { [weak self] answer, _ in
            guard let found = answer?.mapItems.first, found.placemark.countryCode == country else { self?.whole(country); return }
            let at = found.placemark.coordinate
            self?.place = Place(centre: at, region: MKCoordinateRegion(center: at, latitudinalMeters: 540_000, longitudinalMeters: 900_000), near: code)
        }
    }
    private func whole(_ country: String) {
        Countries.shared.find(country) { [weak self] in self?.place = $0 }
    }
}

// Somewhere on the map: where the mark goes, and what is shown about it.
struct Place { var centre: CLLocationCoordinate2D, region: MKCoordinateRegion, near: String? = nil }

// Where each country is, and how far it extends, as Apple's Maps has it; kept, once found.
@Observable final class Countries {
    static let shared = Countries()
    private(set) var places: [String: Place] = [:]
    private(set) var missing: Set<String> = []

    func find(_ code: String, _ done: @escaping (Place) -> Void = { _ in }) {
        if let had = places[code] { return done(had) }
        missing.remove(code)
        let ask = MKLocalSearch.Request()
        ask.naturalLanguageQuery = Country(code: code).name
        ask.resultTypes = .address
        ask.addressFilter = MKAddressFilter(including: [.country])
        ask.region = MKCoordinateRegion(.world)
        MKLocalSearch(request: ask).start { [weak self] answer, _ in
            guard let self else { return }
            guard let answer, let found = answer.mapItems.first(where: { $0.placemark.countryCode == code }) else { return roughly(code, done) }
            // A little more than all of it; and of the least of them, enough to see what is about it.
            var region = answer.boundingRegion
            region.span = MKCoordinateSpan(latitudeDelta: min(150, max(0.05, region.span.latitudeDelta * 1.25)), longitudeDelta: min(340, max(0.08, region.span.longitudeDelta * 1.25)))
            let place = Place(centre: found.placemark.coordinate, region: region)
            places[code] = place
            done(place)
        }
    }
    // Some territories are no country to Maps' search, but have a place all the same.
    private func roughly(_ code: String, _ done: @escaping (Place) -> Void) {
        // Puerto Rico is there as a part of the United States: so by its name too.
        let name = Country(code: code).name
        CLGeocoder().geocodeAddressString(name) { [weak self] found, _ in
            guard let p = found?.first(where: { $0.isoCountryCode == code || $0.name.map(Country.key) == Country.key(name) }), let c = p.location?.coordinate else { self?.missing.insert(code); return }
            let across = max(20_000, min(6_000_000, ((p.region as? CLCircularRegion)?.radius ?? 200_000) * 2.4))
            let place = Place(centre: c, region: MKCoordinateRegion(center: c, latitudinalMeters: across * 0.6, longitudinalMeters: across))
            self?.places[code] = place
            done(place)
        }
    }
}

// The public address on the map.
struct AddressMap: View {
    let whereabouts: Whereabouts
    var body: some View {
        let state = whereabouts.state, address = state.four ?? state.six
        PlaceMap(place: address == nil ? nil : whereabouts.place, mark: Country.flag(state.country ?? "") + "  " + (address ?? ""), said: said,
                 waiting: !state.done ? "Retrieving the address" : address == nil ? "No connection" : "Locating")
            .onAppear { whereabouts.look() }
    }
    private var said: String {
        guard let country = whereabouts.state.country else { return "Location of the public address" }
        return Country(code: country).name + (whereabouts.place?.near.map { ". The mark is at \($0), the responding data centre; the place is approximate." } ?? "; no nearer place is known.")
    }
}

// A country on the map, all of it.
struct CountryMap: View {
    let country: Country
    private let countries = Countries.shared
    init(code: String) { country = Country(code: code) }
    var body: some View {
        PlaceMap(place: countries.places[country.code], mark: country.flag + "  " + country.name, said: [country.name, country.part].compactMap { $0 }.joined(separator: ", "),
                 waiting: countries.missing.contains(country.code) ? "Location unavailable" : "Locating")
            .onAppear { countries.find(country.code) }
    }
}

// macOS's own map, in the grey of the glass, and moved about as a graph is: dragged, pinched, or with the buttons
// under it, and back to where it began by a double-click.
struct PlaceMap: View {
    let place: Place?, mark: String, said: String, waiting: String
    private var map: QuietMap { .shared }
    @State private var moved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                MapBox(map: map)
                GraphInput(onDrag: { moved = place != nil; map.drag($0) },
                           onDragEnd: { map.letGo() },
                           onZoom: { factor, point in moved = place != nil; map.zoom(factor, about: point) },
                           onReset: { home() },
                           onGrab: { map.hold() },
                           onFling: { map.fling($0) })
                if place == nil {
                    Text(waiting).font(.system(size: 13, weight: .medium)).padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(.regularMaterial)).allowsHitTesting(false)
                }
            }
            .frame(height: 300)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: Chrome.inner, topTrailingRadius: Chrome.inner, style: .continuous))

            HStack(alignment: .center, spacing: 12) {
                Text(said).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                ZoomControls(moved: moved, zoomIn: { moved = place != nil; map.zoom(0.5) }, zoomOut: { moved = place != nil; map.zoom(2) }, reset: { home() })
            }
            .padding(.leading, 14).padding(.trailing, 10).padding(.bottom, 10)
        }
        .background(RoundedRectangle(cornerRadius: Chrome.inner, style: .continuous).fill(.quaternary.opacity(0.5)))
        .onAppear { put() }
        .onDisappear { map.hold() }
        .onChange(of: place?.centre.latitude) { put() }
        .onChange(of: mark) { put() }
    }

    // The one map is used for every place: until this one is found it has no mark, and not that of the last.
    private func put() {
        guard let place else { return map.unmark() }
        map.mark(place.centre, mark)
        if !moved { map.show(place.region, animated: false) }
    }
    private func home() {
        moved = false
        if let place { map.show(place.region, animated: !Motion.reduced) }
    }
}

private struct MapBox: NSViewRepresentable {
    let map: QuietMap
    func makeNSView(context: Context) -> QuietMap { map }
    func updateNSView(_ view: QuietMap, context: Context) {}
}

final class QuietMap: MKMapView, MKMapViewDelegate {
    // One, kept: a map takes a while to make and a good deal of memory, and only one panel is open at a time.
    static let shared = QuietMap(frame: NSRect(x: 0, y: 0, width: 576, height: 300))

    override init(frame: NSRect) {
        super.init(frame: frame)
        let plain = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        plain.pointOfInterestFilter = .excludingAll
        preferredConfiguration = plain
        // Moved only by what lies over it, which works though the panel is never the key window.
        (isZoomEnabled, isScrollEnabled, isPitchEnabled, isRotateEnabled) = (false, false, false, false)
        (showsCompass, showsZoomControls) = (false, false)
        delegate = self
        layerUsesCoreImageFilters = true
        wash.frame = bounds
        wash.autoresizingMask = [.width, .height]
        wash.wantsLayer = true
        addSubview(wash)
        sign.frame = bounds
        sign.autoresizingMask = [.width, .height]
        addSubview(sign)
        shade()
        visibleMapRect = .world
    }
    required init?(coder: NSCoder) { fatalError() }

    // Grey, as the graphs are, for the mark to be what is seen: a sheet that greys what is behind it, laid between the
    // ground and the mark, since a filter over the whole view would make that grey too. In the dark the sea is
    // all but black, and forest with it: both are raised to the grey of the panel, and land clear of them.
    private let wash = Wash()
    private func shade() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let gain = dark ? 1.5 : 1, least = dark ? 0.012 : 0
        let light = CIVector(x: 0.2126 * gain, y: 0.7152 * gain, z: 0.0722 * gain, w: 0)
        let grey = CIFilter(name: "CIColorMatrix", parameters: ["inputRVector": light, "inputGVector": light, "inputBVector": light, "inputBiasVector": CIVector(x: least, y: least, z: least, w: 0)])
        wash.backgroundFilters = grey.map { [$0] } ?? []
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); shade() }

    // Everything that moves the map does it here, so that no two are ever moving it at once, each putting back what
    // the other has done. Taking hold of it stops whatever is under way; zooming stops it gliding on from a throw;
    // and a zoom asked for while another is still arriving is on top of the whole of that one.
    private let momentum = Momentum()
    private var bound: (now: MKMapRect, to: MKMapRect)?   // on its way: where it is, and where to
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var held: MKMapRect?   // while it is dragged: where it was

    func hold() { momentum.stop(); arrive() }
    func drag(_ by: CGSize) {
        let from = held ?? visibleMapRect
        held = from
        shift(from, by)
    }
    func letGo() { held = nil }
    func fling(_ velocity: CGSize) {
        let from = visibleMapRect
        momentum.start(velocity) { [weak self] in self?.shift(from, $0) }
    }
    func show(_ region: MKCoordinateRegion, animated: Bool) {
        hold()
        letGo()
        let from = visibleMapRect
        setRegion(region, animated: false)
        guard animated else { return }
        // Where that is in this map's shape is for MapKit to say; it is gone back from before anything is drawn.
        let to = visibleMapRect
        visibleMapRect = from
        go(to)
    }
    private func shift(_ from: MKMapRect, _ by: CGSize) {
        guard bounds.width > 0 else { return }
        let each = from.width / Double(bounds.width)
        visibleMapRect = from.offsetBy(dx: -Double(by.width) * each, dy: -Double(by.height) * each)
    }
    // factor: under 1 is nearer. About the point given, from the top left, and at once; or about the middle, in a glide.
    func zoom(_ factor: Double, about point: CGPoint? = nil) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        momentum.stop()
        let (u, v) = point.map { (Double($0.x / bounds.width), Double($0.y / bounds.height)) } ?? (0.5, 0.5)
        func zoomed(_ r: MKMapRect) -> MKMapRect {
            let k = min(max(r.width * factor, 6_000), MKMapRect.world.width) / r.width
            return MKMapRect(x: r.minX + r.width * u * (1 - k), y: r.minY + r.height * v * (1 - k), width: r.width * k, height: r.height * k)
        }
        if point == nil {
            go(zoomed(bound?.to ?? visibleMapRect))
        } else if let b = bound {
            bound = (zoomed(b.now), zoomed(b.to))
            visibleMapRect = zoomed(b.now)
        } else {
            visibleMapRect = zoomed(visibleMapRect)
        }
    }

    // Off at once and slower as it comes there, wherever it is turned to on the way.
    private static let pace = 11.0   // two thirds of what is left, in under a tenth of a second
    private func go(_ to: MKMapRect) {
        guard !Motion.reduced, window != nil else { arrive(); visibleMapRect = to; return }
        bound = (bound?.now ?? visibleMapRect, to)
        guard link == nil else { return }
        last = CACurrentMediaTime()
        link = displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }
    private func arrive() { link?.invalidate(); (link, bound) = (nil, nil) }
    @objc private func step() {
        guard let (now, to) = bound else { return arrive() }
        let time = CACurrentMediaTime(), next = QuietMap.between(now, to, 1 - exp(-QuietMap.pace * min(time - last, 0.05)))
        last = time
        let near = abs(log(next.width / to.width)) < 0.002 && hypot(next.midX - to.midX, next.midY - to.midY) < to.width / 2_000
        if near { arrive() } else { bound = (next, to) }
        visibleMapRect = near ? to : next
    }
    // So much of the way from one view to another: evenly to the eye, each moment as many times nearer as the last,
    // and with the point that is in the same place in both staying where it is.
    static func between(_ a: MKMapRect, _ b: MKMapRect, _ part: Double) -> MKMapRect {
        let width = a.width * pow(b.width / a.width, part)
        let along = abs(b.width / a.width - 1) < 0.001 ? part : (width - a.width) / (b.width - a.width)
        let height = a.height + (b.height - a.height) * along
        return MKMapRect(x: a.midX + (b.midX - a.midX) * along - width / 2, y: a.midY + (b.midY - a.midY) * along - height / 2, width: width, height: height)
    }

    // The mark, over the place it is of. What is drawn over the map as a layer, as MapKit's own annotations are, is on the
    // screen a frame or two before the ground moved with it, which waits its turn as a picture made by the graphics
    // processor. So the mark is a picture of that kind too, made as each of the ground's is and shown with it.
    private let sign = Sign()
    private var place: MKMapPoint?
    private var owed: Date?         // since when the ground has been told to move, and the mark not put with it
    private var watched = false

    func mark(_ place: CLLocationCoordinate2D, _ text: String) {
        sign.write(text, scale: window?.backingScaleFactor ?? 2)
        self.place = MKMapPoint(place)
        put()
    }
    func unmark() { place = nil; sign.clear() }
    fileprivate func put() {
        owed = nil
        guard let place, bounds.width > 0 else { return }
        let r = visibleMapRect
        sign.draw(at: CGPoint(x: (place.x - r.minX) / r.width * bounds.width, y: (place.y - r.minY) / r.height * bounds.height))
    }
    // The layer the ground is drawn in is there only once there is something to draw, and MapKit may put another in its
    // place at any time: so it is looked for at every move. If no picture is told of all the same, the mark is put
    // without one, a frame or so out of step but never left behind.
    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
        for case let ground as CAMetalLayer in layer?.sublayers ?? [] where type(of: ground) == CAMetalLayer.self && ground !== sign.layer {
            object_setClass(ground, Ground.self)
            // Of only two the whole of the panel may wait for one to be free.
            ground.maximumDrawableCount = 3
        }
        if owed == nil { owed = Date() }
        watch()
    }
    // Only when nothing has been drawn for all that time: a mark drawn besides those of the ground's pictures uses up
    // the sheets there are for it, and the whole of the panel then waits for one.
    private static let patience = 0.1
    private func watch() {
        guard !watched, let owed else { return }
        watched = true
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, QuietMap.patience - Date().timeIntervalSince(owed))) { [weak self] in
            guard let self else { return }
            watched = false
            guard let since = self.owed else { return }
            if Date().timeIntervalSince(since) >= QuietMap.patience { put() } else { watch() }
        }
    }
    override func layout() { super.layout(); put() }
}

// The map's own layer, telling the map of each picture as it is begun. It keeps nothing of its own, as it must not to
// be put in the place of the other.
private final class Ground: CAMetalLayer {
    override func nextDrawable() -> (any CAMetalDrawable)? {
        let next = super.nextDrawable()
        if Thread.isMainThread { MainActor.assumeIsolated { (superlayer?.delegate as? QuietMap)?.put() } }
        return next
    }
}

// A clear sheet over the map with the mark on it.
private final class Sign: NSView {
    private let sheet = CAMetalLayer()
    private let queue: (any MTLCommandQueue)?
    private var picture: (any MTLTexture)?
    private var text: String?

    init() {
        let device = MTLCreateSystemDefaultDevice()
        queue = device?.makeCommandQueue()
        super.init(frame: .zero)
        sheet.device = device
        sheet.pixelFormat = .bgra8Unorm
        sheet.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        (sheet.isOpaque, sheet.framebufferOnly, sheet.presentsWithTransaction, sheet.maximumDrawableCount) = (false, false, true, 3)
        layer = sheet
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func write(_ text: String, scale: CGFloat) {
        guard self.text != text || sheet.contentsScale != scale else { return }
        self.text = text
        sheet.contentsScale = scale
        let renderer = ImageRenderer(content: MapMark(text: text))
        renderer.scale = scale
        guard let image = renderer.cgImage, let space = sheet.colorspace,
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: image.width, height: image.height, mipmapped: false)
        picture = queue?.device.makeTexture(descriptor: kind)
        if let data = context.data { picture?.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: data, bytesPerRow: context.bytesPerRow) }
    }

    // The point of the mark at so many points from the top left.
    func draw(at point: CGPoint) {
        let scale = sheet.contentsScale, wide = Int(bounds.width * scale), high = Int(bounds.height * scale)
        guard wide > 0, high > 0 else { return }
        if sheet.drawableSize != CGSize(width: wide, height: high) { sheet.drawableSize = CGSize(width: wide, height: high) }
        guard let next = sheet.nextDrawable(), let work = queue?.makeCommandBuffer() else { return }
        let clear = MTLRenderPassDescriptor()
        clear.colorAttachments[0].texture = next.texture
        clear.colorAttachments[0].loadAction = .clear
        clear.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        clear.colorAttachments[0].storeAction = .store
        work.makeRenderCommandEncoder(descriptor: clear)?.endEncoding()
        defer { work.commit(); work.waitUntilScheduled(); next.present() }
        guard let picture else { return }
        // As much of it as is on the sheet. Far off, it is nowhere near it, and may be too far to be counted.
        let far = CGFloat(wide + high) * 4
        let x = Int(max(-far, min(far, point.x * scale)).rounded()) - picture.width / 2
        let y = Int(max(-far, min(far, (point.y + MapMark.dot / 2 + MapMark.halo) * scale)).rounded()) - picture.height
        let (left, top) = (max(0, -x), max(0, -y)), (w, h) = (min(picture.width, wide - x) - left, min(picture.height, high - y) - top)
        if w > 0, h > 0, let copy = work.makeBlitCommandEncoder() {
            copy.copy(from: picture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: left, y: top, z: 0), sourceSize: MTLSize(width: w, height: h, depth: 1),
                      to: next.texture, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: x + left, y: y + top, z: 0))
            copy.endEncoding()
        }
    }
    func clear() {
        guard picture != nil else { return }
        (picture, text) = (nil, nil)
        draw(at: .zero)
    }
}

private final class Wash: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

// The address over its place: a plate as a colour's is on the colour diagram, and a point under it.
struct MapMark: View {
    static let dot: CGFloat = 12, halo: CGFloat = 8
    let text: String
    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: text).font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(Color.black.opacity(0.78)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
            Circle().fill(Color.accentColor).frame(width: MapMark.dot, height: MapMark.dot)
                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                .padding(MapMark.halo).background(Circle().fill(Color.accentColor.opacity(0.25)))
        }
    }
}
