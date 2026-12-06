import CoreGraphics
import Foundation

/// 所有姿势共用一格画布，底边中点始终是站立点。图集以左上角为首格。
public enum BirdAnimation: Int, CaseIterable, Sendable {
    case rest, crest, walk, flap, glide, brake, frontFlap

    public static let size = CGSize(width: 160, height: 144)
    public static let columns = 12
    public static let pixelScale = 2

    public var frames: Int {
        switch self {
        case .rest, .glide: 1
        default: Self.columns
        }
    }

    public var fps: Double {
        switch self {
        case .rest, .glide: 1
        case .crest: 10
        case .walk: 24
        case .flap, .frontFlap: 24
        case .brake: 15
        }
    }
}
