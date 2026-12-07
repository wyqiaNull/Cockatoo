import AppKit
import CockatooCore
import CoreGraphics

@MainActor
enum DesktopReader {
    /// 用鼠标命中近似判断窗沿是否可见。可见但允许点击穿透的内容不会挡住落脚。
    /// 查询从最前方开始，只在命中 Cockatoo 自己的面板时跳过它，保留其他前窗的遮挡。
    static func desktop(on screen: NSScreen, windows: [DesktopWindow], ignoringPanel panelNumber: Int) -> Desktop {
        Desktop(screen: screen.frame, windows: windows, pixelSize: 1 / screen.backingScaleFactor) { point in
            var hit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
            if hit == panelNumber && hit > 0 {
                hit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: hit)
            }
            return hit > 0 ? UInt32(exactly: hit) : nil
        }
    }

    /// 只读取窗口编号、所属进程、层级和矩形。读取失败保留上一帧，不把失败当作关窗。
    static func windows(
        on display: NSScreen, primaryTop: CGFloat, near foot: CGPoint? = nil,
        excludingPID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> [DesktopWindow]? {
        guard
            let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return nil }
        let screen = display.frame
        let dockLevel = Int(CGWindowLevelForKey(.dockWindow))
        let normal = Int(CGWindowLevelForKey(.normalWindow))
        let floating = Int(CGWindowLevelForKey(.floatingWindow)), modal = Int(CGWindowLevelForKey(.modalPanelWindow))
        var previous: Int = 0
        return rows.compactMap { row in
            // 命中查询从 Dock 前面的窗口往下找，排除桌宠本身及更高层浮窗。
            let above = previous
            if let number = row[kCGWindowNumber as String] as? Int { previous = number }
            guard let id = row[kCGWindowNumber as String] as? UInt32,
                let pid = row[kCGWindowOwnerPID as String] as? Int32, pid != excludingPID,
                let layer = row[kCGWindowLayer as String] as? Int, layer >= normal,
                let alpha = row[kCGWindowAlpha as String] as? Double, alpha > 0,
                let bounds = row[kCGWindowBounds as String] as? [String: Double],
                let x = bounds["X"], let y = bounds["Y"], let w = bounds["Width"], let h = bounds["Height"],
                [x, y, w, h].allSatisfy(\.isFinite), w > 0, h > 0
            else { return nil }
            let frame = Desktop.appKitFrame(quartz: CGRect(x: x, y: y, width: w, height: h), primaryTop: primaryTop)
            let visible = frame.intersection(screen)
            guard !visible.isNull, !visible.isEmpty else { return nil }

            // 程序坞自动隐藏时只剩触发用的细条。菜单、提示等前景窗口只遮挡后面的边沿。
            if layer == dockLevel, NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.dock" {
                guard
                    let rect = dockFrame(
                        in: frame, on: screen, visibleFrame: display.visibleFrame, near: foot ?? CGPoint(x: screen.midX, y: screen.midY),
                        hitsDock: { point in
                            NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: above) == Int(id)
                        })
                else { return nil }
                return DesktopWindow(id: id, frame: rect)
            }
            return DesktopWindow(id: id, frame: frame, providesEdges: [normal, floating, modal].contains(layer))
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
