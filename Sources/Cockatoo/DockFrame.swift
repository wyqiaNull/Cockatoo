import CoreGraphics

/// 新版 Dock 有时上报整屏的透明窗口。沿实际可命中的底座找边，不把透明外框当窗沿。
func dockFrame(
    in bounds: CGRect, on screen: CGRect, visibleFrame: CGRect, near foot: CGPoint, hitsDock: (CGPoint) -> Bool
) -> CGRect? {
    let visible = bounds.intersection(screen)
    guard !visible.isEmpty, min(visible.width, visible.height) > 2 else { return nil }
    // 旧版系统直接给出窄条形窗口，保留其原始尺寸。
    if visible.height < screen.height / 2 || visible.width < screen.width / 2 { return bounds }
    guard !hitsDock(CGPoint(x: screen.midX, y: screen.midY)) else { return nil }

    // 沿每条屏边寻找真正能命中底座的点。自动隐藏时系统可能只保留触发条，
    // 因此保留区域只能用于选取样点，不能直接作为底座尺寸。
    func seed(length: CGFloat, reserved: CGFloat, footOffset: CGFloat, point: (CGFloat, CGFloat) -> CGPoint) -> CGPoint? {
        let insets: [CGFloat] = reserved > 2 ? [reserved / 2, 12, 4] : [12, 4]
        for along in [length / 2, footOffset, length / 4, length * 0.75] where (0..<length).contains(along) {
            for inset in insets {
                let p = point(along, inset)
                if hitsDock(p) { return p }
            }
        }
        // 短底座可能偏在一侧。系统留有位置时沿该区域继续找，无需鼠标恰好指着底座。
        if reserved > 2 {
            let step = max(12, reserved / 2)
            for along in stride(from: step / 2, to: length, by: step) {
                let p = point(along, reserved / 2)
                if hitsDock(p) { return p }
            }
        }
        return nil
    }
    let seedPoint = seed(length: screen.width, reserved: visibleFrame.minY - screen.minY, footOffset: foot.x - screen.minX) {
        CGPoint(x: screen.minX + $0, y: screen.minY + $1)
    } ?? seed(length: screen.height, reserved: visibleFrame.minX - screen.minX, footOffset: foot.y - screen.minY) {
        CGPoint(x: screen.minX + $1, y: screen.minY + $0)
    } ?? seed(length: screen.height, reserved: screen.maxX - visibleFrame.maxX, footOffset: foot.y - screen.minY) {
        CGPoint(x: screen.maxX - $1, y: screen.minY + $0)
    }
    guard let seed = seedPoint else { return nil }
    // 从底座内部向外二分，每个样点位于一个屏幕逻辑像素的中央。
    func span(_ lower: CGFloat, _ upper: CGFloat, _ inside: CGFloat, _ hit: (CGFloat) -> Bool) -> ClosedRange<CGFloat> {
        var a = Int(floor(lower)), b = Int(floor(inside))
        while a < b {
            let m = a + (b - a) / 2
            if hit(CGFloat(m) + 0.5) { b = m } else { a = m + 1 }
        }
        let start = a
        b = Int(ceil(upper)) - 1
        a = Int(floor(inside))
        while a < b {
            let m = a + (b - a + 1) / 2
            if hit(CGFloat(m) + 0.5) { a = m } else { b = m - 1 }
        }
        return CGFloat(start)...CGFloat(a + 1)
    }
    let row = span(screen.minX, screen.maxX, seed.x) { hitsDock(CGPoint(x: $0, y: seed.y)) }
    let midX = (row.lowerBound + row.upperBound) / 2
    let column = span(screen.minY, screen.maxY, seed.y) { hitsDock(CGPoint(x: midX, y: $0)) }
    let midY = (column.lowerBound + column.upperBound) / 2
    let x = span(screen.minX, screen.maxX, midX) { hitsDock(CGPoint(x: $0, y: midY)) }
    let rect = CGRect(
        x: x.lowerBound, y: column.lowerBound, width: x.upperBound - x.lowerBound,
        height: column.upperBound - column.lowerBound)
    return min(rect.width, rect.height) > 2 ? rect : nil
}
