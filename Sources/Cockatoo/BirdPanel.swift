import AppKit
import CockatooCore
import ImageIO
import SpriteKit

/// 在所有空间显示鹦鹉。只有明确点击鸟身时，这个面板才可接收键盘焦点。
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
    var press: ((BirdKey, Bool) -> Void)?
    var escape: (() -> Void)?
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
        if containsBird(at: convert(event.locationInWindow, from: nil)) { clickBird?() }
    }

    private func movementKey(_ keyCode: UInt16) -> BirdKey? {
        switch keyCode {
        case 0: .left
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
    override func cancelOperation(_ sender: Any?) { escape?() }
}
