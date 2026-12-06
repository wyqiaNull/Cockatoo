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
}

/// 用 AppKit 全局坐标保存当前屏幕的可见窗沿，每次窗口快照改变时重算。
public struct Desktop {
    public let screen: CGRect
    public let windows: [DesktopWindow]
    let ledges: [Ledge]

    public init(screen: CGRect, windows: [DesktopWindow] = []) {
        self.screen = screen
        self.windows = windows
        var covers: [CGRect] = []
        var visible: [Ledge] = []
        for window in windows where window.frame.intersects(screen) {
            let frame = window.frame
            if window.providesEdges {
                for edge in [WindowEdge.top, .bottom] {
                    let y = edge.height(in: frame)
                    // 保留真实边沿的高度，跨屏窗口裁掉的部分不会凭空产生新边。
                    guard y >= screen.minY, y <= screen.maxY else { continue }
                    var spans = [max(frame.minX, screen.minX)...min(frame.maxX, screen.maxX)]
                    for cover in covers where cover.minY <= y && y <= cover.maxY {
                        spans = spans.flatMap { span -> [ClosedRange<CGFloat>] in
                            guard cover.maxX >= span.lowerBound, cover.minX <= span.upperBound else { return [span] }
                            // 被遮挡的两个端点也属于前窗，其余位置一直可走到边界。
                            var parts: [ClosedRange<CGFloat>] = []
                            if cover.minX > span.lowerBound { parts.append(span.lowerBound...cover.minX.nextDown) }
                            if cover.maxX < span.upperBound { parts.append(cover.maxX.nextUp...span.upperBound) }
                            return parts
                        }
                    }
                    visible += spans.map { Ledge(perch: .window(window.id, edge), y: y, span: $0) }
                }
            }
            covers.append(frame)
        }
        // 地面始终存在，和窗沿等高时优先站在地面。
        self.ledges = [Ledge(perch: .ground, y: screen.minY, span: screen.minX...screen.maxX)] + visible
    }

    func ledge(_ perch: Perch, at x: CGFloat) -> Ledge? {
        ledges.first { $0.perch == perch && $0.span.contains(x) }
    }

    /// Quartz 的原点在主屏左上角，AppKit 的原点在同一块屏幕的左下角。
    public static func appKitFrame(quartz: CGRect, primaryTop: CGFloat) -> CGRect {
        CGRect(x: quartz.minX, y: primaryTop - quartz.maxY, width: quartz.width, height: quartz.height)
    }
}
