import CoreGraphics
import Foundation

public enum BirdKey: Equatable, Sendable { case left, right, space, drop, shift }
public enum BirdFacing: Equatable, Sendable { case front, left, right }
public enum Motion: Equatable, Sendable {
    case standing(Perch)
    case rising(burstRemaining: TimeInterval)
    case descending
    case startled(riseRemaining: TimeInterval)
    case dragging
}

/// 计算固定站立点的位置。根据按键、经过的时间和桌面提供的窗沿判断推进运动。
public struct Bird {
    public private(set) var desktop: Desktop
    public private(set) var position: CGPoint
    public private(set) var motion = Motion.standing(.ground)
    public private(set) var controlled = false
    private var heldKeys: [BirdKey] = []
    private var drop: (perches: [Perch], ignoresHeldDirection: Bool)?
    public var settings: MovementSettings

    public init(desktop: Desktop, settings: MovementSettings = .init()) {
        self.desktop = desktop
        self.position = CGPoint(x: desktop.screen.midX, y: desktop.screen.minY)
        self.settings = settings
    }

    private var direction: CGFloat {
        guard drop?.ignoresHeldDirection != true else { return 0 }
        return switch heldKeys.last(where: { $0 == .left || $0 == .right }) {
        case .left: -1
        case .right: 1
        default: 0
        }
    }

    private var speedMultiplier: CGFloat {
        heldKeys.contains(.shift) ? MovementSettings.boostMultiplier : 1
    }

    /// 只有能沿水平方向移动时才转向侧面。原地起跳和抵住屏幕边缘时都朝前。
    public var facing: BirdFacing {
        let speed: CGFloat
        switch motion {
        case .standing: speed = MovementSettings.walkSpeed
        case .rising, .descending: speed = settings.airSpeed
        case .startled, .dragging: return .front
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
        case .dragging: .rest
        }
    }

    public mutating func takeControl() { controlled = true }

    public mutating func releaseControl() {
        controlled = false
        heldKeys.removeAll()
        endDrag()
        if case .standing = motion { return }
        motion = .descending
    }

    /// 鼠标决定站立点；清除旧按键，拖过屏幕边缘时仍保留最初的抓取位置。
    public mutating func drag(to point: CGPoint) {
        if motion != .dragging {
            heldKeys.removeAll()
            drop = nil
            motion = .dragging
        }
        position = point
    }

    public mutating func endDrag() {
        guard motion == .dragging else { return }
        position.x = clampedX(position.x)
        position.y = min(ceiling, max(desktop.screen.minY, position.y))
        // 松手时只检查恰好接触的可见边沿；悬空时从释放点开始缓降。
        motion = .descending
        descend(for: 0, vx: 0)
    }

    public mutating func keyDown(_ key: BirdKey) {
        guard controlled, motion != .dragging, !heldKeys.contains(key) else { return }
        heldKeys.append(key)
        switch key {
        case .space:
            drop = nil
            // 只有从支撑面起跳才有初速，在空中重新按住直接匀速上飞。
            if case .standing = motion {
                motion = .rising(burstRemaining: MovementSettings.jumpDuration)
            } else {
                motion = .rising(burstRemaining: 0)
            }
        case .drop:
            guard case let .standing(perch) = motion, perch != .ground else { return }
            // 上下相接的窗口可能各有一条边沿托住站立点，这些重合的边沿需要一起穿过。
            let perches = desktop.ledges.filter { ledge in
                ledge.y == position.y && ledge.perch != .ground
                    && (ledge.perch == perch || desktop.supports(ledge, at: position.x))
            }.map(\.perch)
            // 行走中跳下也先垂直缓降，落地后仍按着方向键就继续走。
            drop = (perches, ignoresHeldDirection: true)
            motion = .descending
        case .left, .right:
            drop?.ignoresHeldDirection = false
        case .shift:
            break
        }
    }

    public mutating func keyUp(_ key: BirdKey) {
        heldKeys.removeAll { $0 == key }
        if key == .space, case .rising = motion { motion = .descending }
    }

    /// 将原站立点随窗移动。缩放时只在正在收窄的一侧使用最小间距。
    public mutating func updateDesktop(_ new: Desktop) {
        let old = desktop
        let oldX = position.x
        desktop = new
        guard motion != .dragging else { return }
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
                let inset = min(MovementSettings.resizeInset, after.width / 2)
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
        motion = .startled(riseRemaining: MovementSettings.jumpDuration)
    }

    private var ceiling: CGFloat { max(desktop.screen.minY, desktop.screen.maxY - BirdAnimation.size.height) }

    private func clampedX(_ x: CGFloat) -> CGFloat {
        let half = min(BirdAnimation.size.width, desktop.screen.width) / 2
        return min(desktop.screen.maxX - half, max(desktop.screen.minX + half, x))
    }

    public mutating func advance(_ dt: TimeInterval) {
        guard dt > 0 else { return }
        let vx = direction * settings.airSpeed * speedMultiplier
        switch motion {
        case .dragging:
            return
        case let .standing(perch):
            let speed = direction * MovementSettings.walkSpeed * speedMultiplier
            guard speed != 0, let ledge = desktop.ledge(perch, at: position.x) else { return }
            let target = clampedX(position.x + speed * dt)
            guard let edge = desktop.departure(from: ledge, walkingFrom: position.x, to: target) else {
                position.x = target; return
            }
            // 在离开这一段的瞬间开始下落，即使一步会越过整个遮挡区也不会穿过去。
            let walkTime = (edge - position.x) / speed
            position.x = edge
            motion = .descending
            descend(for: dt - walkTime, vx: vx, leaving: perch)
        case let .rising(remaining):
            let burst = advanceJump(for: dt, remaining: remaining)
            position.x = clampedX(position.x + vx * dt)
            position.y = min(ceiling, position.y + settings.climbSpeed * speedMultiplier * (dt - burst))
            motion = .rising(burstRemaining: remaining - burst)
        case .descending:
            descend(for: dt, vx: vx)
        case let .startled(remaining):
            // 惊扰时原地起跳，然后垂直缓降到下一条可见边沿。
            let rise = advanceJump(for: dt, remaining: remaining)
            motion = .startled(riseRemaining: remaining - rise)
            if dt > rise { descend(for: dt - rise, vx: 0) }
        }
    }

    /// 按当前时间段的平均速度推进起跳。站立按空格和受到惊扰时使用相同的减速曲线。
    private mutating func advanceJump(for dt: TimeInterval, remaining: TimeInterval) -> TimeInterval {
        let elapsed = min(remaining, dt)
        let deceleration = (MovementSettings.jumpInitialSpeed - settings.climbSpeed) / MovementSettings.jumpDuration
        let averageSpeed = settings.climbSpeed + deceleration * (remaining - elapsed / 2)
        position.y = min(ceiling, position.y + averageSpeed * speedMultiplier * elapsed)
        return elapsed
    }

    private mutating func descend(for dt: TimeInterval, vx: CGFloat, leaving: Perch? = nil) {
        let start = position
        let descentSpeed = settings.descentSpeed * speedMultiplier
        let endY = start.y - descentSpeed * dt
        var landing: Ledge?
        // 按穿过边沿那一刻的横坐标判断。薄窗口、窄边沿和快速斜降均适用。
        for ledge in desktop.ledges where ledge.y <= start.y && ledge.y >= endY {
            if ledge.perch == leaving || drop?.perches.contains(ledge.perch) == true { continue }
            let t = (start.y - ledge.y) / descentSpeed
            if desktop.supports(ledge, at: clampedX(start.x + vx * t)) {
                landing = ledge
                break
            }
        }
        if let landing {
            let t = (start.y - landing.y) / descentSpeed
            position = CGPoint(x: clampedX(start.x + vx * t), y: landing.y)
            drop = nil
            motion = .standing(landing.perch)
            if dt > t { advance(dt - t) }
        } else {
            position = CGPoint(x: clampedX(start.x + vx * dt), y: max(desktop.screen.minY, endY))
        }
    }
}
