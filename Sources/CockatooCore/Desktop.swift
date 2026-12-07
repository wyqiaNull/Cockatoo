import CoreGraphics
import Foundation

/// 按从前到后的顺序提供窗口。浮动面板等也可以只参与遮挡。
public struct DesktopWindow: Equatable, Sendable {
    public let id: UInt32
    public let frame: CGRect
    public let providesEdges: Bool

    public init(id: UInt32, frame: CGRect, providesEdges: Bool = true) {
        self.id = id
        self.frame = frame
        self.providesEdges = providesEdges
    }
}

public enum WindowEdge: Sendable {
    case top, bottom

    func height(in frame: CGRect) -> CGFloat {
        self == .top ? frame.maxY : frame.minY
    }
}

public enum Perch: Equatable, Sendable {
    case ground
    case window(UInt32, WindowEdge)
}

struct Ledge: Equatable {
    let perch: Perch
    let y: CGFloat
    let span: ClosedRange<CGFloat>
    let hitY: CGFloat
}

/// 保存当前屏幕的候选窗沿。落地、行走和跟随窗口时才查询脚下的命中窗口。
public struct Desktop {
    public let screen: CGRect
    public let windows: [DesktopWindow]
    let ledges: [Ledge]
    private let pixelSize: CGFloat
    private let windowAt: (CGPoint) -> UInt32?

    public init(screen: CGRect) {
        self.init(screen: screen, windows: [], pixelSize: 1, windowAt: { _ in nil })
    }

    public init(screen: CGRect, windows: [DesktopWindow], pixelSize: CGFloat, windowAt: @escaping (CGPoint) -> UInt32?) {
        self.screen = screen
        self.windows = windows
        self.pixelSize = pixelSize
        self.windowAt = windowAt
        var candidates = [Ledge(perch: .ground, y: screen.minY, span: screen.minX...screen.maxX, hitY: screen.minY)]
        for window in windows where window.providesEdges && window.frame.intersects(screen) {
            let frame = window.frame
            let span = max(frame.minX, screen.minX)...min(frame.maxX, screen.maxX)
            for edge in [WindowEdge.top, .bottom] {
                // 保留真正位于屏幕内的边。命中点向窗内移一个物理像素，薄窗最多移到中线。
                let y = edge.height(in: frame)
                guard y >= screen.minY, y <= screen.maxY else { continue }
                let inset = min(pixelSize, frame.height / 2)
                candidates.append(Ledge(perch: .window(window.id, edge), y: y, span: span,
                                        hitY: edge == .top ? y - inset : y + inset))
            }
        }
        // 下降先碰到高处。稳定排序保留等高时的原顺序，地面优先，其次是前窗。
        ledges = candidates.sorted { $0.y > $1.y }
    }

    func supports(_ ledge: Ledge, at x: CGFloat) -> Bool {
        guard ledge.span.contains(x) else { return false }
        guard case let .window(id, _) = ledge.perch else { return true }
        // 左右端点也落在窗沿上，取窗内的像素查询，避免误命中相邻窗口。
        let inset = min(pixelSize / 2, (ledge.span.upperBound - ledge.span.lowerBound) / 2)
        let hitX = max(ledge.span.lowerBound + inset, min(ledge.span.upperBound - inset, x))
        return windowAt(CGPoint(x: hitX, y: ledge.hitY)) == id
    }

    func ledge(_ perch: Perch, at x: CGFloat) -> Ledge? {
        ledges.first { $0.perch == perch && supports($0, at: x) }
    }

    /// 只检查这一帧走过的距离，确保一步跨过窄遮挡时也会离开窗沿。
    func departure(from ledge: Ledge, walkingFrom start: CGFloat, to target: CGFloat) -> CGFloat? {
        guard ledge.perch != .ground else { return nil }
        let end = max(ledge.span.lowerBound, min(ledge.span.upperBound, target))
        var x = start
        while x != end {
            x = x < end ? min(end, x + pixelSize) : max(end, x - pixelSize)
            if !supports(ledge, at: x) { return x }
        }
        return end == target ? nil : end
    }

    /// Quartz 的原点在主屏左上角，AppKit 的原点在同一块屏幕的左下角。
    public static func appKitFrame(quartz: CGRect, primaryTop: CGFloat) -> CGRect {
        CGRect(x: quartz.minX, y: primaryTop - quartz.maxY, width: quartz.width, height: quartz.height)
    }
}
