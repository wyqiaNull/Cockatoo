import AppKit
import CockatooCore
import ImageIO
import SpriteKit

/// 在所有空间显示鹦鹉。打开应用或点击鸟身时，面板可以接收键盘焦点。
@MainActor
final class BirdPanel: NSPanel {
    var acceptsControl = false
    override var canBecomeKey: Bool { acceptsControl }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init() {
        super.init(
            contentRect: CGRect(origin: .zero, size: BirdAnimation.size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        canBecomeVisibleWithoutLogin = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none
        isMovable = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        isExcludedFromWindowsMenu = true
        title = "Cockatoo"
    }
}

/// 以固定站立点显示 SpriteKit 纹理。透明像素用于点击穿透，按键只经本窗口的响应链传入。
@MainActor
final class BirdView: SKView {
    var clickBird: (() -> Void)?
    var dragBird: ((CGPoint) -> Void)?
    var endBirdDrag: (() -> Void)?
    var showSettings: (() -> Void)?
    var press: ((BirdKey, Bool) -> Void)?
    var escape: (() -> Void)?
    private var grabOffset: CGPoint?
    private var didDrag = false
    var isHoldingBird: Bool { grabOffset != nil }
    private let sprite = SKSpriteNode()
    private var textures: [[SKTexture]] = []
    private var mask: [UInt8] = []
    private(set) var action: BirdAnimation = .rest
    private(set) var index = 0
    private(set) var facing = BirdFacing.front
    override var acceptsFirstResponder: Bool { true }
    override var needsPanelToBecomeKey: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    static var sheetURL: URL? {
        // 打包应用直接从 Contents/Resources 取图，swift run 使用 SwiftPM 的资源包。
        if Bundle.main.bundleURL.pathExtension == "app" {
            return Bundle.main.url(forResource: "cockatoo", withExtension: "png")
        }
        return Bundle.module.url(forResource: "cockatoo", withExtension: "png")
    }

    init(spriteSheet url: URL? = BirdView.sheetURL) throws {
        let size = BirdAnimation.size
        super.init(frame: CGRect(origin: .zero, size: size))
        allowsTransparency = true
        ignoresSiblingOrder = true
        preferredFramesPerSecond = 60
        let scene = SKScene(size: size)
        scene.backgroundColor = .clear
        scene.scaleMode = .resizeFill
        sprite.size = size
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        sprite.position = CGPoint(x: size.width / 2, y: 0)
        scene.addChild(sprite)

        let cols = BirdAnimation.columns, rows = BirdAnimation.allCases.count
        let mw = Int(size.width) * cols, mh = Int(size.height) * rows
        guard let url,
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let sheet = CGImageSourceCreateImageAtIndex(source, 0, nil),
            sheet.width == mw * BirdAnimation.pixelScale, sheet.height == mh * BirdAnimation.pixelScale
        else { throw CocoaError(.fileReadCorruptFile) }
        let atlas = SKTexture(cgImage: sheet)
        // SpriteKit 纹理坐标从底部开始，原画的行号从顶部开始。
        textures = BirdAnimation.allCases.map { action in
            (0..<action.frames).map { column in
                let tile = CGRect(
                    x: CGFloat(column) / CGFloat(cols), y: CGFloat(rows - 1 - action.rawValue) / CGFloat(rows),
                    width: 1 / CGFloat(cols), height: 1 / CGFloat(rows))
                let texture = SKTexture(rect: tile, in: atlas)
                texture.filteringMode = .linear
                return texture
            }
        }
        let bitmap = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard
            let ctx = CGContext(
                data: nil, width: mw, height: mh, bitsPerComponent: 8, bytesPerRow: mw * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap),
            let pixels = ctx.data?.assumingMemoryBound(to: UInt8.self)
        else { throw CocoaError(.fileReadCorruptFile) }
        ctx.draw(sheet, in: CGRect(x: 0, y: 0, width: mw, height: mh))
        mask = (0..<mw * mh).map { pixels[$0 * 4 + 3] }
        display(.rest, frame: 0, facing: .front)
        presentScene(scene)

        let contextMenu = NSMenu()
        contextMenu.allowsContextMenuPlugIns = false
        contextMenu.addItem(withTitle: "设置", action: #selector(openSettings), keyEquivalent: "").target = self
        contextMenu.addItem(withTitle: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        menu = contextMenu
    }

    required init?(coder: NSCoder) { nil }

    func display(_ animation: BirdAnimation, frame: Int, facing: BirdFacing) {
        action = animation; index = frame; self.facing = facing
        sprite.texture = textures[animation.rawValue][frame]
        sprite.xScale = facing == .left ? -1 : 1
    }

    func containsBird(at point: CGPoint) -> Bool {
        let w = Int(BirdAnimation.size.width), h = Int(BirdAnimation.size.height)
        guard point.x >= 0, point.x < CGFloat(w), point.y >= 0, point.y < CGFloat(h) else { return false }
        let col = facing == .left ? w - 1 - Int(point.x) : Int(point.x)
        let row = action.rawValue * h + h - 1 - Int(point.y)
        return mask[row * w * BirdAnimation.columns + index * w + col] >= 12
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard containsBird(at: point) else { return }
        // 只在按下时命中检测，抓点始终相对于站立点（画布底边中点）。
        grabOffset = CGPoint(x: point.x - bounds.midX, y: point.y - bounds.minY)
        didDrag = false
        clickBird?()
    }

    private func moveGrabbedBird(with event: NSEvent) {
        guard let grabOffset else { return }
        let cursor = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
        dragBird?(CGPoint(x: cursor.x - grabOffset.x, y: cursor.y - grabOffset.y))
    }

    override func mouseDragged(with event: NSEvent) {
        guard isHoldingBird else { return }
        didDrag = true
        moveGrabbedBird(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        guard isHoldingBird else { return }
        // 松手事件可能比最后一次拖动更远。单击只恢复操控，不改变站立点。
        if didDrag { moveGrabbedBird(with: event) }
        cancelBirdPress()
        endBirdDrag?()
        // 松手后才恢复运动，此时也能接上点击前或拖动中按住的 Shift。
        press?(.shift, event.modifierFlags.contains(.shift))
    }

    func cancelBirdPress() {
        grabOffset = nil
        didDrag = false
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        containsBird(at: convert(event.locationInWindow, from: nil)) ? menu : nil
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = menu(for: event) {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }

    @objc private func openSettings() { showSettings?() }

    private func movementKey(_ keyCode: UInt16) -> BirdKey? {
        switch keyCode {
        case 0: .left
        case 1: .drop
        case 2: .right
        case 49: .space
        default: nil
        }
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { escape?(); return }
        guard let key = movementKey(event.keyCode) else { super.keyDown(with: event); return }
        if !event.isARepeat { press?(key, true) }
    }
    override func keyUp(with event: NSEvent) {
        guard let key = movementKey(event.keyCode) else { super.keyUp(with: event); return }
        press?(key, false)
    }
    override func flagsChanged(with event: NSEvent) {
        // 左右 Shift 共用修饰状态，只松开其中一个时仍保持加速。
        guard event.keyCode == 56 || event.keyCode == 60 else { super.flagsChanged(with: event); return }
        press?(.shift, event.modifierFlags.contains(.shift))
    }
    override func cancelOperation(_ sender: Any?) { escape?() }
}
