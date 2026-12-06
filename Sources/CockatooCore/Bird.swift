import CoreGraphics
import Foundation

/// 试玩时在这里调整速度（点/秒）、起跳和惊扰的时长（秒）以及缩窗间距（点）。
public struct MovementSettings: Sendable {
    public var walkSpeed: CGFloat = 78
    public var airSpeed: CGFloat = 165
    public var climbSpeed: CGFloat = 133
    public var jumpSpeed: CGFloat = 315
    public var jumpDuration: TimeInterval = 0.18
    public var descentSpeed: CGFloat = 86
    public var startledSpeed: CGFloat = 225
    public var startledRiseDuration: TimeInterval = 0.20
    public var resizeInset: CGFloat = 5
    public init() {}
}

public enum BirdKey: Equatable, Sendable { case left, right, space }
public enum BirdFacing: Equatable, Sendable { case front, left, right }
public enum Motion: Equatable, Sendable {
    case standing(Perch)
    case rising(burstRemaining: TimeInterval)
    case descending
    case startled(riseRemaining: TimeInterval)
}

/// 计算固定站立点的位置。只接受按键、经过的时间和窗口快照，不访问桌面或时钟。
public struct Bird {
    public private(set) var desktop: Desktop
    public private(set) var position: CGPoint
    public private(set) var motion = Motion.standing(.ground)
    public private(set) var controlled = false
    private var directions: [BirdKey] = []
    private var spaceHeld = false
    private let settings: MovementSettings

    public init(desktop: Desktop, settings: MovementSettings = .init()) {
        self.desktop = desktop
        self.position = CGPoint(x: desktop.screen.midX, y: desktop.screen.minY)
        self.settings = settings
    }

    private var direction: CGFloat {
        switch directions.last {
        case .left: -1
        case .right: 1
        default: 0
        }
    }

    /// 只有能沿水平方向移动时才转向侧面。原地惊跳和抵住屏幕边缘时都朝前。
    public var facing: BirdFacing {
        let speed: CGFloat
        switch motion {
        case .standing: speed = settings.walkSpeed
        case .rising, .descending: speed = settings.airSpeed
        case .startled: return .front
        }
        let dx = direction * speed
        guard clampedX(position.x + dx) != position.x else { return .front }
        return dx < 0 ? .left : .right
    }

    public var animation: BirdAnimation {
        switch motion {
        case .standing: facing == .front ? .rest : .walk
        case .rising: facing == .front ? .frontFlap : .flap
        case .descending: facing == .front ? .brake : .glide
        case let .startled(remaining): remaining > 0 ? .frontFlap : .brake
        }
    }

    public mutating func takeControl() { controlled = true }

    public mutating func releaseControl() {
        controlled = false
        directions.removeAll()
        spaceHeld = false
        if case .standing = motion { return }
        motion = .descending
    }

    public mutating func keyDown(_ key: BirdKey) {
        guard controlled else { return }
        if key == .space {
            guard !spaceHeld else { return }
            spaceHeld = true
            // 只有从支撑面起跳才有初速，在空中重新按住直接匀速上飞。
            if case .standing = motion {
                motion = .rising(burstRemaining: settings.jumpDuration)
            } else {
                motion = .rising(burstRemaining: 0)
            }
        } else if !directions.contains(key) {
            directions.append(key)
        }
    }

    public mutating func keyUp(_ key: BirdKey) {
        if key == .space {
            spaceHeld = false
            if case .rising = motion { motion = .descending }
        } else {
            directions.removeAll { $0 == key }
        }
    }

    /// 将原站立点随窗移动。缩放时只在正在收窄的一侧使用最小间距。
    public mutating func updateDesktop(_ new: Desktop) {
        let old = desktop
        let oldX = position.x
        desktop = new
        if old.screen != new.screen {
            position.x = clampedX(position.x + new.screen.minX - old.screen.minX)
            position.y = min(ceiling, max(new.screen.minY, position.y + new.screen.minY - old.screen.minY))
        }
        guard case let .standing(.window(id, edge)) = motion,
            let before = old.windows.first(where: { $0.id == id })?.frame
        else { return }
        if let after = new.windows.first(where: { $0.id == id })?.frame {
            let dl = after.minX - before.minX, dr = after.maxX - before.maxX
            let anchoredLeft = abs(dl) <= abs(dr)
            var x = oldX + (anchoredLeft ? dl : dr)
            if after.width < before.width {
                let inset = min(settings.resizeInset, after.width / 2)
                x = anchoredLeft ? min(x, after.maxX - inset) : max(x, after.minX + inset)
            }
            x = clampedX(x)
            let y = edge.height(in: after)
            if y <= ceiling, new.ledge(.window(id, edge), at: x) != nil {
                position = CGPoint(x: x, y: y)
                return
            }
        }
        // 仅脚下失去支撑时惊扰，起跳后不再跟随旧窗口。
        motion = .startled(riseRemaining: settings.startledRiseDuration)
    }

    private var ceiling: CGFloat { max(desktop.screen.minY, desktop.screen.maxY - BirdAnimation.size.height) }

    private func clampedX(_ x: CGFloat) -> CGFloat {
        let half = min(BirdAnimation.size.width, desktop.screen.width) / 2
        return min(desktop.screen.maxX - half, max(desktop.screen.minX + half, x))
    }

    public mutating func advance(_ dt: TimeInterval) {
        guard dt > 0 else { return }
        let vx = direction * settings.airSpeed
        switch motion {
        case let .standing(perch):
            let speed = direction * settings.walkSpeed
            guard speed != 0, let ledge = desktop.ledge(perch, at: position.x) else { return }
            let target = clampedX(position.x + speed * dt)
            if ledge.span.contains(target) { position.x = target; return }
            // 在离开这一段的瞬间开始下落，即使一步会越过整个遮挡区也不会穿过去。
            let edge = speed > 0 ? ledge.span.upperBound : ledge.span.lowerBound
            let walkTime = (edge - position.x) / speed
            position.x = edge
            motion = .descending
            descend(for: dt - walkTime, vx: vx, leaving: perch)
        case let .rising(remaining):
            let burst = min(remaining, dt)
            // 对线性衰减的起跳速度积分，短按的高度不会取决于动画帧率。
            let extra = (settings.jumpSpeed - settings.climbSpeed) * burst * (remaining - burst / 2) / settings.jumpDuration
            position.x = clampedX(position.x + vx * dt)
            position.y = min(ceiling, position.y + settings.climbSpeed * dt + extra)
            motion = .rising(burstRemaining: max(0, remaining - burst))
        case .descending:
            descend(for: dt, vx: vx)
        case let .startled(remaining):
            // 惊扰只沿竖直方向运动，先减速上升，再缓降至下一条可见边沿。
            let rise = min(remaining, dt)
            position.y = min(
                ceiling, position.y + settings.startledSpeed * rise * (remaining - rise / 2) / settings.startledRiseDuration)
            motion = .startled(riseRemaining: remaining - rise)
            if dt > rise { descend(for: dt - rise, vx: 0) }
        }
    }

    private mutating func descend(for dt: TimeInterval, vx: CGFloat, leaving: Perch? = nil) {
        let start = position
        let endY = start.y - settings.descentSpeed * dt
        var landing: Ledge?
        // 按穿过边沿那一刻的横坐标判断。薄窗口、窄边沿和快速斜降均适用。
        for ledge in desktop.ledges where ledge.y <= start.y && ledge.y >= endY {
            if ledge.y == start.y, ledge.perch == leaving { continue }
            let t = (start.y - ledge.y) / settings.descentSpeed
            if ledge.span.contains(clampedX(start.x + vx * t)), ledge.y > (landing?.y ?? -.infinity) {
                landing = ledge
            }
        }
        if let landing {
            let t = (start.y - landing.y) / settings.descentSpeed
            position = CGPoint(x: clampedX(start.x + vx * t), y: landing.y)
            motion = .standing(landing.perch)
            if dt > t { advance(dt - t) }
        } else {
            position = CGPoint(x: clampedX(start.x + vx * dt), y: max(desktop.screen.minY, endY))
        }
    }
}
