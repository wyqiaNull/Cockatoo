import CoreGraphics

/// 新版 Dock 有时上报整屏的透明窗口。沿实际可命中的底座找边，不把透明外框当窗沿。
func dockFrame(in bounds: CGRect, on screen: CGRect, pointer: CGPoint, hitsDock: (CGPoint) -> Bool) -> CGRect? {
    let visible = bounds.intersection(screen)
    guard !visible.isEmpty, min(visible.width, visible.height) > 2 else { return nil }
    // 旧版系统直接给出窄条形窗口，保留其原始尺寸。
    if visible.height < screen.height / 2 || visible.width < screen.width / 2 { return bounds }
    guard !hitsDock(CGPoint(x: screen.midX, y: screen.midY)) else { return nil }

    // 在底部、左侧或右侧寻找底座，与鼠标所在屏幕或系统语言无关。
    var seeds: [CGPoint] = []
    if screen.contains(pointer), min(pointer.y - screen.minY, pointer.x - screen.minX, screen.maxX - pointer.x) < 140 {
        seeds.append(pointer)
    }
    for t: CGFloat in [0.5, 0.25, 0.75] {
        for inset: CGFloat in [12, 4] {
            seeds.append(CGPoint(x: screen.minX + t * screen.width, y: screen.minY + inset))
            seeds.append(CGPoint(x: screen.minX + inset, y: screen.minY + t * screen.height))
            seeds.append(CGPoint(x: screen.maxX - inset, y: screen.minY + t * screen.height))
        }
    }
    guard let seed = seeds.first(where: hitsDock) else { return nil }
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
