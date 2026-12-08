import CoreGraphics
import Foundation

// MARK: - 用户可修改参数

/// 用户可修改的飞行速度，单位为屏幕点/秒。
public struct MovementSettings: Equatable, Sendable {
    public fileprivate(set) var airSpeed: CGFloat = 165
    public fileprivate(set) var climbSpeed: CGFloat = 133
    public fileprivate(set) var descentSpeed: CGFloat = 86

    public init() {}

    public subscript(_ speed: FlightSpeed) -> Int {
        get { Int(self[keyPath: speed.field]) }
        set {
            let value = min(speed.range.upperBound, max(speed.range.lowerBound, newValue))
            self[keyPath: speed.field] = CGFloat(value)
        }
    }
}

// MARK: - 固定参数

/// 三项飞行速度及其滑块范围。界面和运动模型共用同一套限制。
public enum FlightSpeed: String, CaseIterable, Sendable {
    case horizontal, ascent, descent

    public var range: ClosedRange<Int> {
        switch self {
        case .horizontal: 80...330
        case .ascent: 65...265
        case .descent: 40...170
        }
    }

    fileprivate var field: WritableKeyPath<MovementSettings, CGFloat> {
        switch self {
        case .horizontal: \.airSpeed
        case .ascent: \.climbSpeed
        case .descent: \.descentSpeed
        }
    }
}

/// 开发时调整的运动常量，速度单位为点/秒，时长单位为秒，间距单位为点。
extension MovementSettings {
    public static let walkSpeed: CGFloat = 78
    public static let boostMultiplier: CGFloat = 1.5
    public static let jumpInitialSpeed: CGFloat = 600
    public static let jumpDuration: TimeInterval = 0.24
    public static let resizeInset: CGFloat = 5
}
