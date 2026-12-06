// swift-tools-version: 6.0
import Foundation
import PackageDescription

let package = Package(
    name: "Cockatoo",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Cockatoo", targets: ["Cockatoo"])],
    targets: [
        .target(name: "CockatooCore"),
        .executableTarget(name: "Cockatoo", dependencies: ["CockatooCore"], resources: [.process("Resources")]),
    ]
)

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
if FileManager.default.fileExists(atPath: root.appendingPathComponent("Tools/DrawCockatoo").path) {
    package.targets.append(.executableTarget(name: "DrawCockatoo", dependencies: ["CockatooCore"], path: "Tools/DrawCockatoo"))
}
if FileManager.default.fileExists(atPath: root.appendingPathComponent("Tests").path) {
    package.targets += [
        .testTarget(name: "CockatooCoreTests", dependencies: ["CockatooCore"]),
        .testTarget(name: "CockatooNativeTests", dependencies: ["Cockatoo"]),
    ]
}
