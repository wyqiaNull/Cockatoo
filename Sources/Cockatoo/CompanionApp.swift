import AppKit
import CockatooCore
import CoreGraphics

/// 管理一只鹦鹉、它所在的显示器，以及桌面窗口和输入事件的生命周期。
@MainActor
final class CompanionApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: BirdPanel!
    private var view: BirdView!
    private var bird: Bird?
    private let settingsFile: FlightSettingsFile
    private lazy var flightSettings = FlightSettingsWindow(file: settingsFile) { [weak self] settings in
        guard let self else { return }
        advanceClock()
        bird?.settings = settings
        if visible { present() }
    }
    private var displayID: CGDirectDisplayID?
    private var statusItem: NSStatusItem!
    private let visibilityItem = NSMenuItem()
    private var pointerMonitors: [Any] = []
    private var windowTimer: Timer?
    private var frameTimer: Timer?
    private var lastStep: TimeInterval = 0
    private var animationStart: TimeInterval = 0
    private var lastVisualChange: TimeInterval = 0
    private var nextCrest: TimeInterval = 0
    private var userHidden = false
    private var screenLocked = false
    private var sessionInactive = false
    private var displayAsleep = false
    private var desktopAvailable: Bool { !screenLocked && !sessionInactive && !displayAsleep }
    private var visible: Bool { desktopAvailable && !userHidden }
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init(settingsFile: FlightSettingsFile = .standard) {
        self.settingsFile = settingsFile
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do { view = try BirdView() } catch {
            NSLog("Cockatoo 无法加载动作图集：%@", error.localizedDescription); NSApp.terminate(nil); return
        }
        panel = BirdPanel()
        panel.contentView = view
        panel.delegate = self
        view.clickBird = { [weak self] in self?.takeControl() }
        view.dragBird = { [weak self] point in
            guard let self else { return }
            bird?.drag(to: point)
            present()
        }
        view.endBirdDrag = { [weak self] in self?.finishBirdPress() }
        view.showSettings = { [weak self] in self?.flightSettings.show() }
        view.press = { [weak self] key, down in self?.change(key, down: down) }
        view.escape = { [weak self] in self?.giveUpControl(returnToMenuBarOwner: true) }
        setupMenu()
        observeDesktop()

        // 启动时取鼠标所在屏幕。后续更新只根据显示器编号定位。
        let screens = NSScreen.screens
        displayID = (screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? screens.first)?.displayID
        if let displayID { displayAsleep = CGDisplayIsAsleep(displayID) != 0 }
        if let session = CGSessionCopyCurrentDictionary() as? [String: Any] {
            sessionInactive =
                session[kCGSessionOnConsoleKey as String] as? Bool == false
                || session[kCGSessionLoginDoneKey as String] as? Bool == false
            screenLocked = session["CGSSessionScreenIsLocked"] as? Bool == true
        }
        refreshVisibility()
        takeControl()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard desktopAvailable else { return false }
        // 再次打开时恢复原来的鸟。手动隐藏过的面板要先显示，才能接收键盘输入。
        if userHidden {
            userHidden = false
            refreshVisibility()
        }
        takeControl()
        return false
    }

    private func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = statusItem.button
        button?.image = NSImage(systemSymbolName: "bird.fill", accessibilityDescription: "Cockatoo")
        button?.toolTip = "Cockatoo · 葵花凤头鹦鹉"
        let menu = NSMenu()
        menu.autoenablesItems = false
        for title in [
            "Cockatoo", "打开即可操控，点击鸟身可恢复",
            "A / D 移动，空格飞行，S 跳下平台", "按住 Shift 加速，Esc 退出操控",
        ] {
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").isEnabled = false
        }
        menu.addItem(.separator())
        visibilityItem.target = self
        visibilityItem.action = #selector(toggleVisibility)
        menu.addItem(visibilityItem)
        let quit = menu.addItem(withTitle: "退出 Cockatoo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        statusItem.menu = menu
    }

    private func observeDesktop() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(
            self, selector: #selector(sessionAway), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        ws.addObserver(
            self, selector: #selector(sessionBack), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        ws.addObserver(self, selector: #selector(sleepDisplay), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(wakeDisplay), name: NSWorkspace.screensDidWakeNotification, object: nil)
        ws.addObserver(
            self, selector: #selector(pollDesktop), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(pollDesktop), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let dist = DistributedNotificationCenter.default()
        dist.addObserver(self, selector: #selector(lockScreen), name: .init("com.apple.screenIsLocked"), object: nil)
        dist.addObserver(self, selector: #selector(unlockScreen), name: .init("com.apple.screenIsUnlocked"), object: nil)

        // 鼠标移过透明空白时，整扇面板让点击穿过。这里只观察鼠标，不注册全局键盘监听。
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, clicks],
            handler: { [weak self] event in
                guard let self, self.visible else { return }
                if event.type == .mouseMoved || event.type == .leftMouseDragged {
                    self.updateHitRegion()
                } else if self.bird?.controlled == true {
                    self.giveUpControl()
                }
            })
        {
            pointerMonitors.append(m)
        }
        if let m = NSEvent.addLocalMonitorForEvents(
            matching: .mouseMoved,
            handler: { [weak self] event in
                self?.updateHitRegion()
                return event
            })
        {
            pointerMonitors.append(m)
        }
    }

    @objc private func toggleVisibility() { userHidden.toggle(); refreshVisibility() }
    @objc private func lockScreen() { screenLocked = true; refreshVisibility() }
    @objc private func unlockScreen() { screenLocked = false; refreshVisibility() }
    @objc private func sessionAway() { sessionInactive = true; refreshVisibility() }
    @objc private func sessionBack() { sessionInactive = false; refreshVisibility() }
    @objc private func sleepDisplay() { displayAsleep = true; refreshVisibility() }
    @objc private func wakeDisplay() { displayAsleep = false; refreshVisibility() }

    private func refreshVisibility() {
        visibilityItem.title = userHidden ? "显示 Cockatoo" : "隐藏 Cockatoo"
        guard visible else {
            releaseInput()
            panel.orderOut(nil)
            pauseFrames()
            windowTimer?.invalidate(); windowTimer = nil
            return
        }
        // 重新显示时先读新窗口位置。解锁不会改变用户手动隐藏的选择。
        lastStep = now
        nextCrest = now + Double.random(in: 7...14)
        lastVisualChange = now
        view.isPaused = false
        pollDesktop()
        if bird != nil { panel.orderFrontRegardless() }
        if windowTimer == nil {
            let timer = Timer(
                timeInterval: 0.10, target: self, selector: #selector(pollDesktop), userInfo: nil, repeats: true)
            timer.tolerance = 0.015
            RunLoop.main.add(timer, forMode: .common)
            windowTimer = timer
        }
    }

    @objc private func pollDesktop() {
        guard visible else { return }
        advanceClock()
        updateDesktop()
        if panel.isVisible { present() }
    }

    private func updateDesktop() {
        let screens = NSScreen.screens
        guard let primary = screens.first else { panel.orderOut(nil); return }
        let screen = screens.first { $0.displayID == displayID } ?? primary
        // 按住鸟身时由鼠标决定位置。松手时再按最新的桌面判断支撑。
        if view.isHoldingBird && displayID == screen.displayID { return }
        let windows = DesktopReader.windows(on: screen, primaryTop: primary.frame.maxY, near: bird?.position)
        if displayID != screen.displayID || bird == nil {
            // 目标屏断开时才改选主屏，从新地面中央开始。
            giveUpControl()
            displayID = screen.displayID
            let desktop = DesktopReader.desktop(on: screen, windows: windows ?? [], ignoringPanel: panel.windowNumber)
            bird = Bird(desktop: desktop, settings: flightSettings.settings)
        } else if let previous = bird?.desktop, windows != nil || previous.screen != screen.frame {
            // 即使窗口矩形不变，窗内的透明区域也可能移动。每次成功读取后复查脚下。
            let desktop = DesktopReader.desktop(on: screen, windows: windows ?? previous.windows, ignoringPanel: panel.windowNumber)
            bird?.updateDesktop(desktop)
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func finishBirdPress() {
        if bird?.motion == .dragging {
            // 松手时读取落点处最新的窗沿和程序坞，再决定站稳或缓降。
            updateDesktop()
            bird?.endDrag()
        }
        lastStep = now
        present()
    }

    private func advanceClock() {
        let t = now
        // 从菜单跟踪或睡眠返回时不补跑积压的时间。按键之间仍按实际间隔积分。
        if !view.isHoldingBird { bird?.advance(min(0.12, max(0, t - lastStep))) }
        lastStep = t
    }

    @objc private func stepFrame() { advanceClock(); present() }

    private func pauseFrames() {
        frameTimer?.invalidate()
        frameTimer = nil
        view.isPaused = true
    }

    private func present() {
        guard let bird else { return }
        let origin = CGPoint(x: bird.position.x - BirdAnimation.size.width / 2, y: bird.position.y)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        // 抓住时保留按下那一帧的姿势，移动面板也不会把翼尖换成透明像素。
        if view.isHoldingBird {
            pauseFrames()
            updateHitRegion()
            return
        }
        let t = now
        var action = bird.animation
        if action == .rest {
            if view.action == .crest {
                if t - animationStart < Double(BirdAnimation.crest.frames) / BirdAnimation.crest.fps {
                    action = .crest
                } else {
                    nextCrest = t + Double.random(in: 9...23)
                }
            } else if view.action != .rest {
                nextCrest = t + Double.random(in: 9...23)
            } else if t >= nextCrest {
                action = .crest
            }
        }
        if action != view.action {
            // 同一次上飞中转向，沿用当前翼拍的进度。
            let turningInFlight = (action == .flap && view.action == .frontFlap)
                || (action == .frontFlap && view.action == .flap)
            if !turningInFlight { animationStart = t }
        }
        let frame = Int(max(0, t - animationStart) * action.fps) % action.frames
        if action != view.action || frame != view.index || bird.facing != view.facing {
            view.isPaused = false
            view.display(action, frame: frame, facing: bird.facing)
            lastVisualChange = t
        }
        updateHitRegion()

        // 停稳后留出最后一帧的显示时间，然后暂停 SpriteKit 和动作时钟，保留低频窗沿检测。
        if action != .rest || t - lastVisualChange < 0.08 {
            if frameTimer == nil {
                let timer = Timer(
                    timeInterval: 1.0 / 60, target: self, selector: #selector(stepFrame), userInfo: nil, repeats: true)
                RunLoop.main.add(timer, forMode: .common)
                frameTimer = timer
            }
        } else {
            pauseFrames()
        }
    }

    private func updateHitRegion() {
        guard visible, panel.isVisible else { return }
        let local = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
        let ignore = !view.isHoldingBird && !view.containsBird(at: local)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }

    private func takeControl() {
        guard visible, bird != nil, panel.isVisible else { return }
        advanceClock()
        panel.acceptsControl = true
        panel.makeKey()
        if panel.isKeyWindow, panel.makeFirstResponder(view) { bird?.takeControl() } else { panel.acceptsControl = false }
        present()
    }

    private func change(_ key: BirdKey, down: Bool) {
        guard bird?.controlled == true else { return }
        advanceClock()
        if down { bird?.keyDown(key) } else { bird?.keyUp(key) }
        present()
    }

    private func releaseInput() {
        advanceClock()
        view.cancelBirdPress()
        bird?.releaseControl()
        panel.acceptsControl = false
    }

    private func giveUpControl(returnToMenuBarOwner: Bool = false) {
        guard bird?.controlled == true || view.isHoldingBird else { return }
        releaseInput()
        // 非激活面板收起时 AppKit 把键盘还给原应用，再只显示、不取焦点。
        if panel.isKeyWindow { panel.orderOut(nil); if visible { panel.orderFrontRegardless() } }
        if visible { present() }

        // 系统重新打开 Cockatoo 时可能激活整个应用。Esc 把前台交回仍拥有菜单栏的应用。
        if returnToMenuBarOwner, NSRunningApplication.current.isActive,
           let owner = NSWorkspace.shared.menuBarOwningApplication, owner != .current {
            NSApp.yieldActivation(to: owner)
            owner.activate(options: [])
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // 点击其他应用时不调整窗口顺序，避免重新抢走刚交还的焦点。
        if bird?.controlled == true || view.isHoldingBird {
            releaseInput()
            if visible { present() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        for monitor in pointerMonitors { NSEvent.removeMonitor(monitor) }
        windowTimer?.invalidate()
        frameTimer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }
}
