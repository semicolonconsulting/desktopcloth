// The cloth: one borderless window per display, just above the desktop icons and below every other window.
// It draws the display's wallpaper, so the desktop looks empty, or a plain cloth when the wallpaper can't be read.
// The windows stay drawn and up to date while hidden, so covering only has to fade them in.
// That window is on every Space. While covered, each desktop Space also gets a copy of its own, which slides in and
// out with the desktop the way the icons do (see pinToDesktop).
import AppKit
import os

private let log = Logger(subsystem: "com.semicolonc.desktopcloth", category: "cover")

enum CoverStyle: String {
    case wallpaper, cloth
}

final class Covers {
    private(set) var isShown = false
    private var windows: [NSWindow] = []   // one per display, on every Space
    private var pinned: [NSWindow] = []    // while covered: one per display on each desktop Space it has been to
    private var displays = "" // the screens the windows were made for

    var style: CoverStyle {
        get { CoverStyle(rawValue: UserDefaults.standard.string(forKey: "coverStyle") ?? "") ?? .wallpaper }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "coverStyle"); redraw() }
    }

    // True when the wallpaper style is chosen but some display's wallpaper file couldn't be read.
    var wallpaperUnreadable: Bool {
        style == .wallpaper && views.contains { $0.wallpaperUnreadable }
    }

    private var allWindows: [NSWindow] { windows + pinned }
    private var views: [CoverView] { allWindows.compactMap { $0.contentView as? CoverView } }

    init() {
        let center = NotificationCenter.default, workspace = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.redraw()
        }
        // Each Space can have its own wallpaper.
        workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            redraw()
            if isShown { pinToDesktop() }
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.redraw()
        }
        // macOS doesn't announce wallpaper changes, and dynamic wallpapers change through the day, so check now and then.
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.redraw() }
        // The first drawing waits until after launch, when access to the wallpaper folders has been restored.
        DispatchQueue.main.async { [weak self] in self?.redraw() }
    }

    func show() {
        isShown = true
        redraw()
        for window in windows where !window.isVisible {
            window.alphaValue = 0
            window.orderFrontRegardless()
        }
        pinToDesktop()
        fade(allWindows, to: 1)
    }

    func hide() {
        isShown = false
        fade(allWindows, to: 0) { [weak self] in
            // Unless it was covered again during the fade-out.
            guard let self, !self.isShown else { return }
            self.windows.forEach { $0.orderOut(nil) }
            self.unpin()
        }
    }

    // The window on every Space doesn't always keep up with a swipe back to the desktop. Leaving some full-screen
    // apps (Ctx Calendar, for one), macOS leaves it behind on the full-screen Space until the desktop has finished
    // sliding in and only then moves it over, so the icons show for a moment. A window that belongs to the desktop
    // Space itself is never moved: it slides in with the desktop, like the icons. So the first time the cloth is
    // on a desktop Space, it gets a copy of its own there, which stays until the icons are uncovered.
    private func pinToDesktop() {
        let alpha = windows.first?.alphaValue ?? 1
        for screen in NSScreen.screens where showsDesktopIcons(screen) {
            guard !pinned.contains(where: { $0.isOnActiveSpace && $0.frame == screen.frame }) else { continue }
            // Without canJoinAllSpaces the window joins the Space it's first shown on, and stays there.
            let panel = makeWindow(for: screen, behavior: [.stationary, .ignoresCycle])
            (panel.contentView as? CoverView)?.update(style: style)
            panel.displayIfNeeded()
            panel.alphaValue = alpha
            panel.orderFrontRegardless()
            pinned.append(panel)
        }
    }

    private func unpin() {
        pinned.forEach { $0.orderOut(nil) }
        pinned = []
    }

    // Whether the screen shows a desktop with its icons now, not a full-screen app: Finder's icon window is on it.
    private func showsDesktopIcons(_ screen: NSScreen) -> Bool {
        guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        else { return false }
        let bounds = CGDisplayBounds(number.uint32Value)
        let level = Int(CGWindowLevelForKey(.desktopIconWindow))
        return list.contains { window in
            (window[kCGWindowOwnerPID as String] as? Int).map(pid_t.init) == finder.processIdentifier
                && window[kCGWindowLayer as String] as? Int == level
                && (window[kCGWindowBounds as String] as? NSDictionary)
                    .flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) } == bounds
        }
    }

    // Fades the cloth in or out, much as macOS fades desktop icons, or switches at once with Reduce Motion on.
    private func fade(_ windows: [NSWindow], to alpha: CGFloat, then done: @escaping () -> Void = {}) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            windows.forEach { $0.alphaValue = alpha }
            return done()
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            windows.forEach { $0.animator().alphaValue = alpha }
        }, completionHandler: done)
    }

    // Makes sure each display has a window, drawn with the current wallpaper or cloth.
    func redraw() {
        let displays = NSScreen.screens.map { "\($0.frame) \($0.backingScaleFactor)" }.joined(separator: ", ")
        if displays != self.displays {
            self.displays = displays
            rebuild()
        }
        views.forEach { $0.update(style: style) }
        // Draw now, even while hidden, so the heavy work is done before any fade starts.
        allWindows.forEach { $0.displayIfNeeded() }
    }

    private func rebuild() {
        windows.forEach { $0.orderOut(nil) }
        unpin()
        windows = NSScreen.screens.map { screen in
            // On every Space, staying put while Spaces slide. Full-screen apps get Spaces of their own, which an
            // all-Spaces window normally skips; it then only comes back once the swipe out of the full-screen app has
            // ended, so the icons show while the desktop slides in. Joining those Spaces too keeps it there throughout,
            // out of sight behind the full-screen app.
            makeWindow(for: screen, behavior: [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle])
        }
        if isShown {
            windows.forEach { $0.orderFrontRegardless() }
            pinToDesktop()
        }
        log.info("cloth ready for \(self.windows.count, privacy: .public) display(s)")
    }

    private func makeWindow(for screen: NSScreen, behavior: NSWindow.CollectionBehavior) -> NSWindow {
        // A non-activating panel: clicking the cloth doesn't bring desktopcloth to the front.
        let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.setFrame(screen.frame, display: false)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = behavior
        panel.isOpaque = true
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = CoverView(screen: screen)
        return panel
    }
}

final class CoverView: NSView {
    private let screen: NSScreen
    private var style = CoverStyle.wallpaper
    private var wallpaperURL: URL?
    private var source: CGImageSource?
    private var dynamic: DynamicWallpaper?
    private var rendered: CGImage? // the wallpaper picture laid out for this display, ready to draw
    private var renderedFor = ""   // the picture and options it was laid out with
    private(set) var wallpaperUnreadable = false

    init(screen: NSScreen) {
        self.screen = screen
        super.init(frame: NSRect(origin: .zero, size: screen.frame.size))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func update(style: CoverStyle) {
        let url = NSWorkspace.shared.desktopImageURL(for: screen)
        let options = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
        if url != wallpaperURL || (rendered == nil && url != nil) {
            wallpaperURL = url
            // In the App Sandbox this fails until the user has allowed access to the wallpaper's folder.
            source = url.flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }
            dynamic = source.flatMap { DynamicWallpaper(source: $0) }
            renderedFor = ""
        }
        // A dynamic wallpaper moves on to another picture as the day goes on, so this is checked every time.
        let index = dynamic?.index(dark: effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua) ?? 0
        let picture = "\(index) \(options.map { "\($0.key.rawValue)=\($0.value)" }.sorted())"
        var changed = style != self.style
        if picture != renderedFor {
            renderedFor = picture
            rendered = source.flatMap { CGImageSourceCreateImageAtIndex($0, index, nil) }.flatMap { render($0, options: options) }
            changed = true
        }
        let unreadable = url != nil && rendered == nil
        if unreadable && !wallpaperUnreadable { log.info("can't read wallpaper \(url?.path ?? "", privacy: .public)") }
        wallpaperUnreadable = unreadable
        self.style = style
        if changed { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard style == .wallpaper, let rendered else { return drawCloth() }
        NSGraphicsContext.current?.cgContext.draw(rendered, in: bounds)
    }

    // Lays the picture out the way macOS does, at the display's resolution and in its colour space. Keeping only this,
    // not the full-size picture, keeps redrawing quick and memory low.
    private func render(_ image: CGImage, options: [NSWorkspace.DesktopImageOptionKey: Any]) -> CGImage? {
        let scale = screen.backingScaleFactor
        let space = screen.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: Int(bounds.width * scale), height: Int(bounds.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.setFillColor((options[.fillColor] as? NSColor ?? .black).cgColor)
        context.fill(bounds)
        context.interpolationQuality = .high
        context.draw(image, in: wallpaperRect(pixels: NSSize(width: image.width, height: image.height), options: options))
        return context.makeImage()
    }

    // Where macOS puts the wallpaper for its scaling options: Fill Screen, Fit to Screen, Stretch or Centre.
    private func wallpaperRect(pixels: NSSize, options: [NSWorkspace.DesktopImageOptionKey: Any]) -> NSRect {
        let scaling = (options[.imageScaling] as? NSNumber).flatMap { NSImageScaling(rawValue: $0.uintValue) }
            ?? .scaleProportionallyUpOrDown
        let clipping = (options[.allowClipping] as? NSNumber)?.boolValue ?? true
        func centred(_ size: NSSize) -> NSRect {
            NSRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
        }
        let fit = min(bounds.width / pixels.width, bounds.height / pixels.height)
        let fill = max(bounds.width / pixels.width, bounds.height / pixels.height)
        switch scaling {
        case .scaleAxesIndependently:
            return bounds
        case .scaleNone:
            return centred(NSSize(width: pixels.width / screen.backingScaleFactor, height: pixels.height / screen.backingScaleFactor))
        case .scaleProportionallyDown:
            let factor = min(fit, 1 / screen.backingScaleFactor)
            return centred(NSSize(width: pixels.width * factor, height: pixels.height * factor))
        default:
            let factor = clipping ? fill : fit
            return centred(NSSize(width: pixels.width * factor, height: pixels.height * factor))
        }
    }

    // A plain teal cloth with a few soft folds, in the app icon's colours.
    private func drawCloth() {
        NSGradient(starting: NSColor(srgbRed: 0.30, green: 0.52, blue: 0.55, alpha: 1),
                   ending: NSColor(srgbRed: 0.16, green: 0.33, blue: 0.37, alpha: 1))!
            .draw(in: bounds, angle: -60)
        let fold = NSBezierPath()
        let step = bounds.height / 4
        for i in 0..<5 {
            let y = CGFloat(i) * step
            fold.move(to: NSPoint(x: 0, y: y))
            fold.curve(to: NSPoint(x: bounds.width, y: y + step * 0.8),
                       controlPoint1: NSPoint(x: bounds.width * 0.35, y: y + step * 0.9),
                       controlPoint2: NSPoint(x: bounds.width * 0.65, y: y - step * 0.2))
        }
        fold.lineWidth = step * 0.35
        NSColor.white.withAlphaComponent(0.035).setStroke()
        fold.stroke()
    }
}

// Sandbox access to wallpaper folders, kept as security-scoped bookmarks the user grants once.
enum WallpaperAccess {
    private static let key = "wallpaperFolders"

    static func restore() {
        for data in UserDefaults.standard.array(forKey: key) as? [Data] ?? [] {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &stale) {
                _ = url.startAccessingSecurityScopedResource()
            }
        }
    }

    // Asks the user to choose the folder their wallpaper is in. Returns true if they allowed it.
    static func request(suggesting wallpaper: URL?) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Allow"
        panel.message = "To lay your wallpaper over the desktop icons, desktopcloth needs to read the folder it's in."
        panel.directoryURL = wallpaper?.deletingLastPathComponent()
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return false }
        _ = url.startAccessingSecurityScopedResource()
        UserDefaults.standard.set((UserDefaults.standard.array(forKey: key) ?? []) + [data], forKey: key)
        return true
    }
}
