import AppKit
import ApplicationServices

// Follows what is typed into Spotlight's search field, through the Accessibility API.
//
// Spotlight posts a value-changed notification for every element it updates, hundreds per
// keystroke as its results redraw, so the search field is remembered when it takes focus and
// everything else is ignored by identity, without asking Spotlight anything.
final class SpotlightWatcher {
    var onChange: (String) -> Void = { _ in }

    private var observer: AXObserver?
    private var app: AXUIElement?
    private var pid: pid_t = 0 { didSet { Self.followed = pid } }   // the Spotlight followed, 0 for none
    private var field: AXUIElement?
    private var lastLook = Date.distantPast
    private var running: NSKeyValueObservation?

    // The apps that can hold Spotlight's search field, the first one running being followed. Up to
    // macOS 26 it is Spotlight itself; from macOS 27, where the new Siri is on, macOS keeps Spotlight
    // from starting and the same panel and field belong to the Siri app, whose windows are named Siri.
    private static let siri = "com.apple.campo"
    private static let hosts = ["com.apple.Spotlight", siri]
    private static func host() -> NSRunningApplication? {
        // Asked once of each: a lazy search asks again for what it has found, and Spotlight can be gone from the list
        // in between, which ended the app.
        for id in hosts { if let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first { return app } }
        return nil
    }
    private static var followed: pid_t = 0   // the process whose windows are Spotlight's, 0 for none
    private var inSiri = false   // whether the one followed is the Siri app

    func start() {
        // Spotlight is restarted now and then, by itself and by `killall Spotlight`; follow the new
        // one. It has no Dock icon, and NSWorkspace posts no launch notification for an app without
        // one, so the list of running apps is watched instead.
        running = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            DispatchQueue.main.async { self?.follow() }
        }
        attach()
    }

    // Spotlight is no longer the one followed: it has quit, or come back as another process. It can
    // be missing from the list for a moment while it is still running, which is no change.
    private func follow() {
        let now = Self.host()?.processIdentifier ?? 0
        if now == pid || (now == 0 && pid != 0 && kill(pid, 0) == 0) { return }
        attach()
    }

    private func attach() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observer = nil
        field = nil
        pid = 0
        guard let spotlight = Self.host() else { return Log.note("Spotlight is not running") }
        inSiri = spotlight.bundleIdentifier == Self.siri
        inset = nil
        Chrome.found = false

        let pid = spotlight.processIdentifier
        let app = AXUIElementCreateApplication(pid)
        var created: AXObserver?
        let callback: AXObserverCallback = { _, element, notification, refcon in
            Unmanaged<SpotlightWatcher>.fromOpaque(refcon!).takeUnretainedValue().handle(element, notification as String)
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let created else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXValueChangedNotification, kAXFocusedUIElementChangedNotification] {
            // Just started, Spotlight cannot be asked anything for a moment; it is asked again shortly.
            let error = AXObserverAddNotification(created, app, name as CFString, refcon)
            guard error == .success else {
                Log.note("Spotlight is not answering yet (\(error.rawValue))")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.follow() }
                return
            }
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .defaultMode)
        self.app = app
        self.pid = pid
        observer = created
        if let focused = element(app, kAXFocusedUIElementAttribute) { take(focused) }
        Log.note("attached to Spotlight\(inSiri ? " in Siri" : "")\(field == nil ? ", no search field yet" : "")")
    }

    private func handle(_ element: AXUIElement, _ notification: String) {
        if notification == kAXFocusedUIElementChangedNotification {
            take(element)
        } else if let field, CFEqual(element, field) {
            onChange(string(field, kAXValueAttribute) ?? "")
        } else if Date().timeIntervalSince(lastLook) > 0.25 {
            // Something else changed. Now and then, no oftener, see that the field followed is
            // still the one being typed into: Spotlight can make a new one without a word.
            lastLook = Date()
            if let app, let focused = self.element(app, kAXFocusedUIElementAttribute), field.map({ !CFEqual($0, focused) }) ?? true,
               isSearchField(focused) {
                Log.note("the search field was replaced")
                take(focused)
            }
        }
    }

    // What is in the search field at this moment.
    func current() -> String? { field.flatMap { string($0, kAXValueAttribute) } }

    // Whether Spotlight is searching, and not in one of its modes (Applications, Files, Actions,
    // Clipboard), where what is typed only narrows that list and is no question for the card. Each mode
    // puts its own name in the field as its placeholder, with a Back button beside it; searching, the
    // placeholder names Spotlight itself, in every language: Spotlight Search, Spotlight 搜尋.
    // In Siri the placeholder is a space once anything is typed, in a mode or out of one, so there the
    // Back button is looked for instead: it comes before the field in the panel, and only in a mode.
    func searching() -> Bool {
        if inSiri { return !hasBackButton() }
        guard let field, let placeholder = string(field, kAXPlaceholderValueAttribute), !placeholder.isEmpty else { return true }
        return placeholder.localizedCaseInsensitiveContains("Spotlight")
    }

    // The bottom edge of the lowest part of the panel, the field's row and the results under it.
    private func lowest() -> CGFloat? {
        guard let field, let holder = element(field, kAXParentAttribute), let panel = element(holder, kAXParentAttribute),
              let parts = value(panel, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
        return parts.prefix(12).map { frame($0).maxY }.max()
    }

    private func hasBackButton() -> Bool {
        guard let field, let holder = element(field, kAXParentAttribute), let panel = element(holder, kAXParentAttribute),
              let parts = value(panel, kAXChildrenAttribute) as? [AXUIElement] else { return false }
        return parts.prefix { !CFEqual($0, holder) }.contains { string($0, kAXRoleAttribute) == kAXButtonRole }
    }

    // What is selected in the search field, or where the caret is (a selection of nothing), in
    // UTF-16 units; nil where Spotlight does not say.
    func selection() -> NSRange? {
        guard let field, let v = value(field, kAXSelectedTextRangeAttribute), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(v as! AXValue, .cfRange, &range) else { return nil }
        return NSRange(location: range.location, length: range.length)
    }

    // The search field emptied, through Accessibility and not by keys: done once a line typed after
    // > has gone to Terminal, so that Spotlight opens on nothing next time rather than on it.
    func clear() { write("", selecting: NSRange(location: 0, length: 0), why: "emptied") }

    // The search field written through Accessibility, and part of it selected: a completion chosen
    // from the list, with its first placeholder selected to be typed over. The only other change
    // ever made to what is in Spotlight.
    func write(_ text: String, selecting selection: NSRange, why: String = "completed") {
        guard let field else { return Log.note("the search field could not be \(why): none followed") }
        let error = AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, text as CFString)
        guard error == .success else { return Log.note("the search field could not be \(why) (\(error.rawValue))") }
        var range = CFRange(location: selection.location, length: selection.length)
        guard let value = AXValueCreate(.cfRange, &range) else { return }
        let placed = AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, value)
        if placed != .success { Log.note("the selection in the search field could not be set (\(placed.rawValue))") }
    }

    private func element(_ e: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let v = value(e, attribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    // Siri has text fields of its own, for talking to it, which are no search: there the field must
    // be the one named as Spotlight's.
    private func isSearchField(_ element: AXUIElement) -> Bool {
        string(element, kAXRoleAttribute) == kAXTextFieldRole
            && (!inSiri || string(element, kAXIdentifierAttribute) == "SpotlightSearchField")
    }

    // Opening, Spotlight moves focus to its search field and then straight on to its window, so
    // only a text field taking focus replaces the one followed; anything else leaves it be. A
    // closed Spotlight is noticed by its window fading out, not by focus.
    private func take(_ element: AXUIElement) {
        guard isSearchField(element) else { return }
        field = element
        if let observer {
            AXObserverAddNotification(observer, element, kAXSelectedTextChangedNotification as CFString, Unmanaged.passUnretained(self).toOpaque())
        }
        onChange(string(element, kAXValueAttribute) ?? "")
    }

    // Spotlight's panel as drawn and its search field, in points from the top left of the main
    // display. Spotlight's window is sometimes the panel itself and sometimes, the same window
    // resized, the panel with a 40-point margin round it for the shadow; it switches between the
    // two while open. The field sits 59 points in from the panel's edge, so a window whose edge is
    // much further out than that has the margin, and that gives the panel's width, which does not
    // change. Every later frame is measured against that width.
    func geometry() -> (window: CGRect, field: CGRect, placement: Placement)? {
        guard let field else { return nil }
        let fieldFrame = frame(field)
        if inSiri { return siriGeometry(fieldFrame) }
        let containing = Self.windows().filter { $0.layer == Self.panelLayer && $0.bounds.contains(fieldFrame) }
        guard let window = containing.min(by: { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height })
        else { return nil }
        let width = window.bounds.width - (fieldFrame.minX - window.bounds.minX > 80 ? 80 : 0)
        return (Self.panelRect(window.bounds, width), fieldFrame, Placement(window: window.id, width: width))
    }

    // The same in Siri, whose one window is the panel itself while it is still, but fills the screen,
    // the panel drawn somewhere within it, whenever the panel changes size, as it does at nearly every
    // key. Then the panel is found from its field, which keeps its place in it. Where that is, and how
    // wide the panel, is measured while it is still, as it is not the same in every look Siri has (a bar
    // 640 points wide, or a narrower pill with the list apart from it); until it has been, there is no
    // telling, and the card waits the half second. How far down the panel reaches is not known until
    // the window is the panel again, so it is taken as the field's row.
    private var inset: (left: CGFloat, top: CGFloat, width: CGFloat)?

    private func siriGeometry(_ field: CGRect) -> (window: CGRect, field: CGRect, placement: Placement)? {
        guard let window = Self.windows().filter({ $0.layer == Self.panelLayer }).max(by: { $0.alpha < $1.alpha }) else { return nil }
        let settled = !Self.fillsScreen(window.bounds)
        var rect = window.bounds
        if settled {
            // Not where the field has yet to follow the window, nor in a mode, which has a width of its own.
            if rect.contains(field), !hasBackButton() {
                inset = (field.minX - rect.minX, field.minY - rect.minY, rect.width)
                // The pill comes to 86 points measured so, and the bar of the look before it to 80.
                Chrome.found = 2 * (field.minY - rect.minY) + field.height > 82
            }
        } else {
            guard let inset, rect.contains(field) else { return nil }
            rect = CGRect(x: (field.minX - inset.left).rounded(), y: (field.minY - inset.top).rounded(), width: inset.width, height: 2 * inset.top + field.height)
            // Its results say where they are going to be as soon as they are there, a second before the window
            // is the panel again: down to the lowest of them.
            if let bottom = lowest(), bottom > rect.maxY, bottom < window.bounds.maxY { rect.size.height = (bottom - rect.minY).rounded() }
        }
        return (rect, field, Placement(window: window.id, width: rect.width, rect: rect, settled: settled))
    }

    private static func fillsScreen(_ bounds: CGRect) -> Bool {
        NSScreen.screens.contains { abs($0.frame.width - bounds.width) < 1 || abs($0.visibleFrame.width - bounds.width) < 1 }
    }

    // Which of Spotlight's windows holds the panel, and the panel's width.
    struct Placement {
        var window: CGWindowID
        var width: CGFloat
        var rect: CGRect?   // in Siri, where the panel was last seen, which stands while its window fills the screen
        var settled = true   // not measured while the panel was changing size
    }

    // The panel within a window of whichever size it is at the moment.
    static func panelRect(_ bounds: CGRect, _ width: CGFloat) -> CGRect {
        let extra = bounds.width - width
        if abs(extra - 80) < 1 { return bounds.insetBy(dx: 40, dy: 40) }   // the shadow margin, all round
        return CGRect(x: bounds.minX + max(0, extra) / 2, y: bounds.minY, width: width, height: bounds.height)
    }

    // Where the panel is now and how opaque, asked of its one window only: cheap enough to ask
    // every frame, so the card can follow Spotlight while it is dragged. Nil once it is gone.
    // windowWidth: its window's own width, which changes when Spotlight goes into a mode and out of it.
    static func panel(_ p: Placement) -> (rect: CGRect, alpha: Double, windowWidth: CGFloat)? {
        guard let w = (CGWindowListCopyWindowInfo([.optionIncludingWindow], p.window) as? [[String: Any]])?.first,
              w[kCGWindowIsOnscreen as String] as? Bool == true,
              let b = w[kCGWindowBounds as String] as! CFDictionary?, let bounds = CGRect(dictionaryRepresentation: b)
        else { return nil }
        let alpha = w[kCGWindowAlpha as String] as? Double ?? 0
        if let last = p.rect {
            let rect = fillsScreen(bounds) ? last : bounds
            return (rect, alpha, rect.width)
        }
        return (panelRect(bounds, p.width), alpha, bounds.width)
    }

    // How opaque Spotlight's panel is, or nil when it has none on screen. Closing, it fades out in
    // about 0.1 s, then leaves the invisible window up for another 0.7 s.
    static func alpha() -> Double? {
        windows().filter { $0.layer == panelLayer }.map(\.alpha).max()
    }

    private static let panelLayer = 23   // where the panel is, above ordinary windows, such as Siri's own

    static func windows() -> [(id: CGWindowID, bounds: CGRect, alpha: Double, layer: Int)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard followed != 0, (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == followed,
                  let id = (w[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let b = w[kCGWindowBounds as String] as! CFDictionary?, let bounds = CGRect(dictionaryRepresentation: b)
            else { return nil }
            return (id, bounds, w[kCGWindowAlpha as String] as? Double ?? 0, w[kCGWindowLayer as String] as? Int ?? 0)
        }
    }
}

private func value(_ e: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(e, attribute as CFString, &v) == .success ? v : nil
}

private func string(_ e: AXUIElement, _ attribute: String) -> String? { value(e, attribute) as? String }


private func frame(_ e: AXUIElement) -> CGRect {
    var origin = CGPoint.zero, size = CGSize.zero
    if let v = value(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &origin) }
    if let v = value(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
    return CGRect(origin: origin, size: size)
}

// What the card did and why, for finding out when it goes missing: ~/Library/Logs/SpotlightAddons.log.
// Never what was typed, only how long it was.
enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/SpotlightAddons.log")
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    static func note(_ message: String) {
        guard Prefs.log else { return }
        write("\(stamp.string(from: Date())) \(message)")
    }

    // A crash, written whether or not the log is kept, and with the day, as it is read some time later.
    static func always(_ message: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "d MMM yyyy, HH:mm:ss"
        write("\(f.string(from: Date())) \(message)")
    }

    private static func write(_ text: String) {
        let line = Data("\(text)\n".utf8)
        // Started afresh once it has grown, so that it never amounts to much.
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 200_000,
           let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(line)
            try? handle.close()
        } else {
            try? line.write(to: url)
        }
    }
}
