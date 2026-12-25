import AppKit
import CoreGraphics
import IOKit.pwr_mgt
import ServiceManagement

// MARK: - Animated menu bar icon: steaming coffee cup (template images, pre-rendered frames)
enum CupIcon {
    static let size = NSSize(width: 22, height: 22)   // full menu bar height → room for tall rising steam
    static let frameCount = 16                        // 16 frames @ 8 fps = 2 s loop
    static let fps: Double = 8

    /// phase 0..<1 loop. nudgeT: seconds since the last mouse nudge (nil = none). paused: static.
    static func draw(phase: CGFloat, nudgeT: CGFloat?, paused: Bool) -> NSImage {
        let img = NSImage(size: size, flipped: false) { _ in
            // ---- Nudge reaction envelope (pronounced) ----
            var hop: CGFloat = 0, squash: CGFloat = 0, steamBoost: CGFloat = 0
            if let t = nudgeT, t >= 0, t < 1.1 {
                // damped double hop: |sin| with exponential decay
                let env = exp(-t * 2.6)
                hop = abs(sin(t * .pi * 2.2)) * 3.4 * env
                squash = sin(t * .pi * 2.2) * 0.10 * env
                steamBoost = env
            }
            // ---- Idle cup motion: gentle wobble + bob ----
            let wobbleDeg: CGFloat = paused ? 0 : sin(phase * 2 * .pi) * 7
            let bob: CGFloat = paused ? 0 : (0.5 - 0.5 * cos(phase * 4 * .pi)) * 0.9   // twice per loop

            // Cup + saucer (pivot at bottom center of the saucer)
            NSGraphicsContext.current?.saveGraphicsState()
            let pivot = NSPoint(x: 9.0, y: 1.0)
            let tr = NSAffineTransform()
            tr.translateX(by: pivot.x, yBy: pivot.y + bob + hop)
            tr.rotate(byDegrees: wobbleDeg)
            tr.scaleX(by: 1 + squash, yBy: 1 - squash)
            tr.translateX(by: -pivot.x, yBy: -pivot.y)
            tr.concat()
            NSColor.black.setFill(); NSColor.black.setStroke()
            let body = NSBezierPath()
            body.move(to: NSPoint(x: 2.4, y: 10.2))
            body.line(to: NSPoint(x: 13.0, y: 10.2))
            body.line(to: NSPoint(x: 12.2, y: 4.4))
            body.curve(to: NSPoint(x: 10.4, y: 3.0), controlPoint1: NSPoint(x: 12.0, y: 3.4), controlPoint2: NSPoint(x: 11.4, y: 3.0))
            body.line(to: NSPoint(x: 5.0, y: 3.0))
            body.curve(to: NSPoint(x: 3.2, y: 4.4), controlPoint1: NSPoint(x: 4.0, y: 3.0), controlPoint2: NSPoint(x: 3.4, y: 3.4))
            body.close()
            body.fill()
            let handle = NSBezierPath()
            handle.appendOval(in: NSRect(x: 12.0, y: 4.6, width: 5.2, height: 4.6))
            handle.lineWidth = 1.4
            handle.stroke()
            let saucer = NSBezierPath(roundedRect: NSRect(x: 0.8, y: 1.0, width: 16.2, height: 1.4), xRadius: 0.7, yRadius: 0.7)
            saucer.fill()
            NSGraphicsContext.current?.restoreGraphicsState()

            // Steam: two bold curling ribbons rooted at the cup rim. The curl pattern scrolls upward
            // continuously, so the steam visibly rises and swirls.
            if !paused {
                drawRibbon(baseX: 5.6, phase: phase, dir: 1, boost: steamBoost)
                drawRibbon(baseX: 10.2, phase: (phase + 0.5).truncatingRemainder(dividingBy: 1), dir: -1, boost: steamBoost)
            }
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = paused ? "Keep Awake (paused)" : "Keep Awake"
        return img
    }

    private static func drawRibbon(baseX: CGFloat, phase: CGFloat, dir: CGFloat, boost: CGFloat) {
        let rim: CGFloat = 10.6
        let top: CGFloat = 21.4
        let amp: CGFloat = 2.1 + boost * 0.9          // sideways swirl
        let waves: CGFloat = 1.35                     // curls along the ribbon
        let n = 28
        var pts: [NSPoint] = []
        for i in 0...n {
            let t = CGFloat(i) / CGFloat(n)
            let y = rim + t * (top - rim)
            // "- phase" makes the wave travel upward as phase increases
            let sway = dir * sin((t * waves - phase) * 2 * .pi) * amp * (0.35 + 0.65 * t)
            pts.append(NSPoint(x: baseX + sway, y: y))
        }
        for i in 0..<n {
            let a = pts[i], b = pts[i + 1]
            let t = (CGFloat(i) + 0.5) / CGFloat(n)
            // alpha envelope along height: solid near cup, fades toward the top
            let envelope = t < 0.12 ? (0.6 + 0.4 * t / 0.12) : pow(1 - (t - 0.12) / 0.88, 1.1)
            // traveling brightness pulse moving upward (adds a visible "rising" shimmer)
            let pulse = 0.75 + 0.25 * cos((t * waves - phase) * 2 * .pi)
            let alpha = max(0, min(1, envelope * pulse * (1 + boost * 0.15)))
            let seg = NSBezierPath()
            seg.move(to: a); seg.line(to: b)
            seg.lineWidth = 1.7 - 0.5 * t
            seg.lineCapStyle = .round
            NSColor.black.withAlphaComponent(alpha).setStroke()
            seg.stroke()
        }
    }
}


// MARK: - Screens-off mode: black shield windows covering every display until Command + Escape

/// Borderless black window that can take keyboard focus (borderless windows refuse by default).
final class ShieldWindow: NSWindow {
    var onKey: ((NSEvent) -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func keyDown(with event: NSEvent) { onKey?(event) }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Catch combos such as ⌘Esc before AppKit turns them into key equivalents / menu shortcuts.
        if event.type == .keyDown, let onKey = onKey { onKey(event); return true }
        return super.performKeyEquivalent(with: event)
    }
    override func cancelOperation(_ sender: Any?) {}
}

/// Pure black view; always draws a very dim hint in the center.
final class ShieldView: NSView {
    static let hintText = "Press ⌘ + Esc to wake screens"

    override var isOpaque: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 22, weight: .medium),
            .foregroundColor: NSColor(white: 0.20, alpha: 1.0),
        ]
        let s = NSAttributedString(string: ShieldView.hintText, attributes: attrs)
        let sz = s.size()
        s.draw(at: NSPoint(x: bounds.midX - sz.width / 2, y: bounds.midY - sz.height / 2))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var toggleItem: NSMenuItem!
    private var screensOffItem: NSMenuItem!
    private var statusLine: NSMenuItem!
    private var durationMenu: NSMenu!
    private var durationItems: [NSMenuItem] = []
    private var mouseNudgeItem: NSMenuItem!
    private var animateIconItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var cycleTimer: Timer?
    private var stepTimer: Timer?
    private var paused = false
    private var displayAssertion: IOPMAssertionID = 0
    private var systemAssertion: IOPMAssertionID = 0
    private var promptedAccessibility = false

    // Preferences (persisted)
    private enum Keys {
        static let animateIcon = "com.al0dan.keepawake.animateIcon"
        static let mouseNudge = "com.al0dan.keepawake.mouseNudge"
    }
    private var animateIcon = true
    private var mouseNudgeEnabled = true

    // Duration timer ("Keep Awake For")
    /// Durations offered in the submenu, in seconds. 0 = indefinitely.
    private let durationChoices: [(title: String, seconds: TimeInterval)] = [
        ("Indefinitely", 0), ("1 Hour", 3600), ("2 Hours", 7200), ("4 Hours", 14400),
    ]
    private var durationTimer: Timer?
    private var durationEnd: Date?
    /// Set when the duration expires while the black screens are up; applied when they wake.
    private var pauseAfterScreensOff = false

    // Screens-off state
    private(set) var screensOff = false
    private var pausedBeforeScreensOff = false
    private var shields: [ShieldWindow] = []
    private var keyMonitor: Any?
    private var cursorHidden = false
    private var sessionInactive = false

    // Icon animation (pre-rendered frames swapped by an 8 fps timer)
    private var iconTimer: Timer?
    private var frameIndex = 0
    private var nudgeAnimStart: Date?
    private lazy var idleFrames: [NSImage] = (0..<CupIcon.frameCount).map {
        CupIcon.draw(phase: CGFloat($0) / CGFloat(CupIcon.frameCount), nudgeT: nil, paused: false)
    }
    private lazy var pausedFrame: NSImage = CupIcon.draw(phase: 0, nudgeT: nil, paused: true)
    /// Static, non-dimmed cup with steam: shown while active when "Animate Icon" is off.
    private lazy var staticActiveFrame: NSImage = CupIcon.draw(phase: 0.25, nudgeT: nil, paused: false)
    private let nudgeAnimDuration: TimeInterval = 1.1

    // Tuning: one gentle nudge every cycleInterval seconds; each nudge takes steps * stepInterval seconds each way.
    private let cycleInterval: TimeInterval = 30
    private let distance: CGFloat = 8
    private let steps = 20
    private let stepInterval: TimeInterval = 0.06

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let defaults = UserDefaults.standard
        defaults.register(defaults: [Keys.animateIcon: true, Keys.mouseNudge: true])
        animateIcon = defaults.bool(forKey: Keys.animateIcon)
        mouseNudgeEnabled = defaults.bool(forKey: Keys.mouseNudge)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageOnly
        buildMenu()

        let wsnc = NSWorkspace.shared.notificationCenter
        wsnc.addObserver(self, selector: #selector(sessionResigned(_:)), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        wsnc.addObserver(self, selector: #selector(sessionBecameActive(_:)), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screenParametersChanged(_:)),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)

        createAssertions()
        startCycleTimer()
        updateUI()
        // First gentle nudge a few seconds after launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.nudge() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if screensOff { exitScreensOff() }
        releaseAssertions()
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())

        toggleItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "p")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let durationRoot = NSMenuItem(title: "Keep Awake For", action: nil, keyEquivalent: "")
        durationMenu = NSMenu(title: "Keep Awake For")
        durationMenu.autoenablesItems = false
        for (i, choice) in durationChoices.enumerated() {
            let item = NSMenuItem(title: choice.title, action: #selector(chooseDuration(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            durationMenu.addItem(item)
            durationItems.append(item)
        }
        durationRoot.submenu = durationMenu
        menu.addItem(durationRoot)

        screensOffItem = NSMenuItem(title: "Turn Off Screens (⌘ + Esc to Wake)", action: #selector(turnOffScreens), keyEquivalent: "")
        screensOffItem.target = self
        menu.addItem(screensOffItem)
        menu.addItem(.separator())

        mouseNudgeItem = NSMenuItem(title: "Mouse Nudge", action: #selector(toggleMouseNudge), keyEquivalent: "")
        mouseNudgeItem.target = self
        menu.addItem(mouseNudgeItem)

        animateIconItem = NSMenuItem(title: "Animate Icon", action: #selector(toggleAnimateIcon), keyEquivalent: "")
        animateIconItem.target = self
        menu.addItem(animateIconItem)

        loginItem = NSMenuItem(title: "Start at Login", action: #selector(toggleStartAtLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())

        let credit = NSMenuItem(title: "Made by al0dan", action: #selector(openMadeBy), keyEquivalent: "")
        credit.target = self
        menu.addItem(credit)

        let quit = NSMenuItem(title: "Quit Keep Awake", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
    }

    // MARK: Menu
    func menuWillOpen(_ menu: NSMenu) { updateUI() }

    private func accessibilityOK() -> Bool { AXIsProcessTrusted() }

    private func remainingText() -> String? {
        guard let end = durationEnd else { return nil }
        let left = max(0, end.timeIntervalSinceNow)
        let totalMinutes = Int(ceil(left / 60))
        let h = totalMinutes / 60, m = totalMinutes % 60
        if h > 0 { return "\(h)h \(m)m left" }
        if totalMinutes > 0 { return "\(m)m left" }
        return "less than 1m left"
    }

    private func updateUI() {
        let remaining = remainingText()
        if screensOff {
            statusLine.title = "Keep Awake: screens off (⌘ + Esc to wake)"
        } else if paused {
            statusLine.title = "Keep Awake: paused"
        } else {
            var parts: [String] = []
            if let r = remaining { parts.append(r) }
            if mouseNudgeEnabled && !accessibilityOK() { parts.append("mouse needs Accessibility permission") }
            statusLine.title = parts.isEmpty ? "Keep Awake: on" : "Keep Awake: on (\(parts.joined(separator: ", ")))"
        }
        toggleItem.title = paused ? "Resume" : "Pause"
        toggleItem.isEnabled = !screensOff
        screensOffItem.isEnabled = !screensOff

        let activeIndex = durationEnd == nil ? 0 : currentDurationIndex
        for (i, item) in durationItems.enumerated() {
            item.state = (i == activeIndex) ? .on : .off
            item.isEnabled = !screensOff
        }

        mouseNudgeItem.state = mouseNudgeEnabled ? .on : .off
        animateIconItem.state = animateIcon ? .on : .off
        syncLoginItem()

        statusItem.button?.appearsDisabled = paused || screensOff
        if paused || screensOff || !animateIcon { stopIconAnimation() } else { startIconAnimation() }
        renderIcon()
    }

    private var currentDurationIndex = 0

    @objc private func togglePause() {
        guard !screensOff else { return }
        paused.toggle()
        if paused {
            cancelDuration()
            stopNudgeTimers()
            releaseAssertions()
        } else {
            createAssertions()
            startCycleTimer()
            nudge()
        }
        updateUI()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func openMadeBy() {
        if let url = URL(string: "https://github.com/al0dan") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Options
    @objc private func toggleMouseNudge() {
        mouseNudgeEnabled.toggle()
        UserDefaults.standard.set(mouseNudgeEnabled, forKey: Keys.mouseNudge)
        if !mouseNudgeEnabled {
            stopNudgeTimers()
        } else if !paused && !screensOff {
            startCycleTimer()
            nudge()
        }
        updateUI()
    }

    @objc private func toggleAnimateIcon() {
        animateIcon.toggle()
        UserDefaults.standard.set(animateIcon, forKey: Keys.animateIcon)
        updateUI()
    }

    @objc private func toggleStartAtLogin() {
        if #available(macOS 13.0, *) {
            let service = SMAppService.mainApp
            do {
                if service.status == .enabled {
                    try service.unregister()
                } else {
                    try service.register()
                }
            } catch {
                NSLog("Keep Awake: could not change Start at Login: \(error.localizedDescription)")
                let alert = NSAlert()
                alert.messageText = "Couldn't change Start at Login"
                alert.informativeText = error.localizedDescription
                alert.alertStyle = .warning
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
            if service.status == .requiresApproval {
                NSLog("Keep Awake: Start at Login needs approval in System Settings › General › Login Items")
            }
        }
        updateUI()
    }

    private func syncLoginItem() {
        if #available(macOS 13.0, *) {
            loginItem.isEnabled = true
            loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        } else {
            loginItem.isEnabled = false
            loginItem.state = .off
        }
    }

    // MARK: Duration timer
    @objc private func chooseDuration(_ sender: NSMenuItem) {
        guard !screensOff else { return }
        let i = sender.tag
        guard i >= 0 && i < durationChoices.count else { return }
        cancelDuration()
        let seconds = durationChoices[i].seconds
        if seconds > 0 {
            // Starting a timed session resumes Keep Awake if it was paused.
            if paused {
                paused = false
                createAssertions()
                startCycleTimer()
                nudge()
            }
            currentDurationIndex = i
            durationEnd = Date().addingTimeInterval(seconds)
            let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in self?.durationExpired() }
            t.tolerance = 1
            RunLoop.main.add(t, forMode: .common)
            durationTimer = t
        }
        updateUI()
    }

    private func cancelDuration() {
        durationTimer?.invalidate(); durationTimer = nil
        durationEnd = nil
        currentDurationIndex = 0
        pauseAfterScreensOff = false
    }

    private func durationExpired() {
        durationTimer = nil
        durationEnd = nil
        currentDurationIndex = 0
        if screensOff {
            // Don't release the assertions while the black screens rely on them; pause on wake.
            pauseAfterScreensOff = true
            pausedBeforeScreensOff = true
        } else if !paused {
            paused = true
            stopNudgeTimers()
            releaseAssertions()
        }
        updateUI()
    }

    // MARK: Sleep prevention
    private func createAssertions() {
        createSystemAssertion()
        createDisplayAssertion()
    }

    private func createSystemAssertion() {
        if systemAssertion == 0 {
            let reason = "Keep Awake is keeping this Mac awake" as CFString
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &systemAssertion)
        }
    }

    private func createDisplayAssertion() {
        if displayAssertion == 0 {
            let reason = "Keep Awake is keeping this Mac awake" as CFString
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &displayAssertion)
        }
    }

    private func releaseDisplayAssertion() {
        if displayAssertion != 0 { IOPMAssertionRelease(displayAssertion); displayAssertion = 0 }
    }

    private func releaseAssertions() {
        releaseDisplayAssertion()
        if systemAssertion != 0 { IOPMAssertionRelease(systemAssertion); systemAssertion = 0 }
    }

    // MARK: Screens-off mode
    @objc private func turnOffScreens() {
        guard !screensOff else { return }
        screensOff = true
        pausedBeforeScreensOff = paused
        pauseAfterScreensOff = false

        // Pause the mouse nudge; keep BOTH the system and display awake assertions so the
        // displays stay powered on and simply show the black shield with the hint.
        stopNudgeTimers()
        createAssertions()

        sessionInactive = false
        buildShields()
        installKeyMonitor()
        focusShields()
        updateUI()
    }

    /// Closes and releases every shield window so its fullscreen backing store is freed.
    private func releaseShields() {
        for w in shields {
            w.onKey = nil
            w.contentView = nil
            w.orderOut(nil)
            w.isReleasedWhenClosed = false
            w.close()
        }
        shields.removeAll(keepingCapacity: false)
    }

    private func buildShields() {
        releaseShields()
        let level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        for screen in NSScreen.screens {
            let w = ShieldWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.onKey = { [weak self] e in self?.handleKey(e) }
            w.level = level
            w.backgroundColor = .black
            w.isOpaque = true
            w.hasShadow = false
            w.ignoresMouseEvents = false
            w.acceptsMouseMovedEvents = true
            w.isReleasedWhenClosed = false
            w.animationBehavior = .none
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            let v = ShieldView(frame: NSRect(origin: .zero, size: screen.frame.size))
            w.contentView = v
            w.setFrame(screen.frame, display: false)
            w.orderFrontRegardless()
            shields.append(w)
        }
        if !cursorHidden { NSCursor.hide(); cursorHidden = true }
    }

    private func primaryShield() -> ShieldWindow? {
        // NSScreen.screens.first is the screen with the menu bar.
        return shields.first
    }

    private func focusShields() {
        guard screensOff, !sessionInactive else { return }
        NSApp.activate(ignoringOtherApps: true)
        primaryShield()?.makeKeyAndOrderFront(nil)
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self = self, self.screensOff else { return event }
            self.handleKey(event)
            return nil   // swallow every key while the screens are off
        }
    }

    private func removeKeyMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
    }

    /// Command + Escape (and nothing else held) ends screens-off mode. ⌘⌥Esc (Force Quit) is left alone.
    static func isWakeCombo(_ e: NSEvent) -> Bool {
        guard e.keyCode == 53 else { return false }   // 53 = Escape
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return mods.contains(.command) && !mods.contains(.option) && !mods.contains(.control)
    }

    private var lastHandledKeyCode: UInt16 = .max
    private var lastHandledKeyAt = Date.distantPast

    func handleKey(_ e: NSEvent) {
        guard screensOff else { return }
        // The same key press can arrive through both the local monitor and the window; handle it once.
        let now = Date()
        if e.keyCode == lastHandledKeyCode && now.timeIntervalSince(lastHandledKeyAt) < 0.03 { return }
        lastHandledKeyCode = e.keyCode
        lastHandledKeyAt = now

        if AppDelegate.isWakeCombo(e) {
            exitScreensOff()
        } else {
            strayInput()
        }
    }

    /// Called by the shield views for mouse activity.
    func shieldMouseActivity() {
        guard screensOff else { return }
        strayInput()
    }

    /// Any input other than ⌘ + Esc: keep the black shields up; nothing else changes.
    private func strayInput() {
        guard screensOff else { return }
        if !NSApp.isActive { focusShields() }
    }

    private func exitScreensOff() {
        guard screensOff else { return }
        screensOff = false
        removeKeyMonitor()
        releaseShields()
        if cursorHidden { NSCursor.unhide(); cursorHidden = false }

        // Restore whatever state Keep Awake was in before (or paused, if the duration ran out meanwhile).
        if pauseAfterScreensOff { pausedBeforeScreensOff = true }
        pauseAfterScreensOff = false
        if pausedBeforeScreensOff {
            paused = true
            releaseAssertions()
        } else {
            paused = false
            createAssertions()
            startCycleTimer()
        }
        updateUI()
        NSApp.deactivate()
    }

    @objc private func sessionResigned(_ n: Notification) {
        sessionInactive = true
    }

    @objc private func sessionBecameActive(_ n: Notification) {
        sessionInactive = false
        guard screensOff else { return }
        for w in shields { w.orderFrontRegardless() }
        focusShields()
    }

    @objc private func screenParametersChanged(_ n: Notification) {
        guard screensOff else { return }
        buildShields()
        focusShields()
    }

    // MARK: Mouse nudging
    private func stopNudgeTimers() {
        stepTimer?.invalidate(); stepTimer = nil
        cycleTimer?.invalidate(); cycleTimer = nil
    }

    private func startCycleTimer() {
        cycleTimer?.invalidate(); cycleTimer = nil
        guard mouseNudgeEnabled else { return }
        let t = Timer(timeInterval: cycleInterval, repeats: true) { [weak self] _ in self?.nudge() }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        cycleTimer = t
    }

    private func cursorLocation() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func postMove(_ p: CGPoint) {
        if let e = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left) {
            e.post(tap: .cghidEventTap)
        }
    }

    private func desktopBounds() -> CGRect {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        var union = CGRect.null
        for id in ids { union = union.union(CGDisplayBounds(id)) }
        return union.isNull ? CGRect(x: 0, y: 0, width: 1000, height: 1000) : union
    }

    private func nudge() {
        guard mouseNudgeEnabled, !paused, !screensOff, stepTimer == nil else { return }
        if !accessibilityOK() {
            // Ask once, politely, via the system prompt.
            if !promptedAccessibility {
                promptedAccessibility = true
                let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(opts)
            }
            return
        }
        // The hop reaction is only drawn while the icon animation is enabled (no new images otherwise).
        if animateIcon { nudgeAnimStart = Date() }
        let start = cursorLocation()
        let bounds = desktopBounds()
        var dx = distance
        if start.x + dx > bounds.maxX - 2 { dx = -distance }

        // Build smooth out-and-back path with smoothstep easing.
        var path: [CGPoint] = []
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let e = t * t * (3 - 2 * t)
            path.append(CGPoint(x: start.x + dx * e, y: start.y))
        }
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let e = t * t * (3 - 2 * t)
            path.append(CGPoint(x: start.x + dx * (1 - e), y: start.y))
        }

        var idx = 0
        var expected = start
        let timer = Timer(timeInterval: stepInterval, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            // If the user moved the mouse themselves, stop so we don't fight them.
            let now = self.cursorLocation()
            if abs(now.x - expected.x) > 3 || abs(now.y - expected.y) > 3 {
                t.invalidate(); self.stepTimer = nil; return
            }
            if idx >= path.count {
                t.invalidate(); self.stepTimer = nil; return
            }
            let p = path[idx]; idx += 1
            self.postMove(p)
            expected = p
        }
        RunLoop.main.add(timer, forMode: .common)
        stepTimer = timer
    }

    // MARK: Menu bar icon animation
    private func startIconAnimation() {
        guard animateIcon, iconTimer == nil else { return }
        let t = Timer(timeInterval: 1.0 / CupIcon.fps, repeats: true) { [weak self] _ in self?.tickIcon() }
        t.tolerance = 0.02
        RunLoop.main.add(t, forMode: .common)
        iconTimer = t
    }

    private func stopIconAnimation() {
        iconTimer?.invalidate(); iconTimer = nil
        nudgeAnimStart = nil
    }

    private func tickIcon() {
        if nudgeAnimStart == nil {
            frameIndex = (frameIndex + 1) % idleFrames.count
        }
        renderIcon()
    }

    private func renderIcon() {
        guard let button = statusItem.button else { return }
        if paused || screensOff { button.image = pausedFrame; return }
        guard animateIcon else { button.image = staticActiveFrame; return }
        if let start = nudgeAnimStart {
            let e = Date().timeIntervalSince(start)
            if e < nudgeAnimDuration {
                // Draw the reaction live (only ~9 frames), steam keeps its loop position.
                let phase = CGFloat(frameIndex) / CGFloat(idleFrames.count)
                button.image = CupIcon.draw(phase: phase, nudgeT: CGFloat(e), paused: false)
                frameIndex = (frameIndex + 1) % idleFrames.count
                return
            }
            nudgeAnimStart = nil
        }
        button.image = idleFrames[frameIndex]
    }

}

// Forward mouse activity on the shields to the delegate.
extension ShieldView {
    override func mouseDown(with event: NSEvent) { (NSApp.delegate as? AppDelegate)?.shieldMouseActivity() }
    override func rightMouseDown(with event: NSEvent) { (NSApp.delegate as? AppDelegate)?.shieldMouseActivity() }
    override func otherMouseDown(with event: NSEvent) { (NSApp.delegate as? AppDelegate)?.shieldMouseActivity() }
    override func mouseMoved(with event: NSEvent) { (NSApp.delegate as? AppDelegate)?.shieldMouseActivity() }
    override func mouseDragged(with event: NSEvent) { (NSApp.delegate as? AppDelegate)?.shieldMouseActivity() }
    override func scrollWheel(with event: NSEvent) { (NSApp.delegate as? AppDelegate)?.shieldMouseActivity() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
