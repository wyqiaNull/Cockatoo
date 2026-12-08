import AppKit
import CockatooCore

private extension FlightSpeed {
    var title: String {
        switch self {
        case .horizontal: "水平速度"
        case .ascent: "上升速度"
        case .descent: "下降速度"
        }
    }
}

/// 读取并保存飞行速度，在同一扇设置窗口里用滑块调整当前值。
@MainActor
final class FlightSettingsWindow: NSObject {
    private let file: FlightSettingsFile
    private let onChange: (MovementSettings) -> Void
    private var readouts: [FlightSpeed: NSTextField] = [:]
    private(set) var settings: MovementSettings
    private(set) lazy var window = makeWindow()

    init(file: FlightSettingsFile, onChange: @escaping (MovementSettings) -> Void) {
        self.file = file
        self.settings = file.load()
        self.onChange = onChange
        super.init()
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let heading = NSTextField(labelWithString: "飞行速度")
        heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize)

        // 每一行都从同一项配置取得取值范围和当前值。
        let rows: [[NSView]] = FlightSpeed.allCases.map { speed in
            let label = NSTextField(labelWithString: speed.title)
            let slider = NSSlider(
                value: Double(settings[speed]), minValue: Double(speed.range.lowerBound),
                maxValue: Double(speed.range.upperBound), target: self, action: #selector(changeSpeed(_:)))
            slider.identifier = NSUserInterfaceItemIdentifier(speed.rawValue)
            slider.isContinuous = true
            slider.setAccessibilityLabel(speed.title)

            let readout = NSTextField(labelWithString: "\(speed.range.upperBound) 点/秒")
            readout.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            readout.textColor = .secondaryLabelColor
            readout.alignment = .right
            readout.widthAnchor.constraint(greaterThanOrEqualToConstant: readout.intrinsicContentSize.width).isActive = true
            readout.stringValue = "\(settings[speed]) 点/秒"
            slider.setAccessibilityValueDescription(readout.stringValue)
            readouts[speed] = readout
            return [label, slider, readout]
        }

        let grid = NSGridView(views: rows)
        grid.rowSpacing = 12
        grid.columnSpacing = 12
        grid.yPlacement = .center
        grid.column(at: 1).width = 272
        grid.column(at: 1).xPlacement = .fill
        grid.column(at: 2).xPlacement = .trailing

        let content = NSStackView(views: [heading, grid])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 14
        content.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -content.edgeInsets.right).isActive = true

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: content.fittingSize),
            styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.title = "Cockatoo 设置"
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.contentView = content
        window.center()
        return window
    }

    @objc private func changeSpeed(_ sender: NSSlider) {
        guard let id = sender.identifier, let speed = FlightSpeed(rawValue: id.rawValue) else { return }
        let value = Int(sender.doubleValue.rounded())
        sender.integerValue = value
        guard settings[speed] != value else { return }

        // 拖到下一个整数时同步更新读数、JSON 配置和当前桌宠的运动参数。
        settings[speed] = value
        let reading = "\(value) 点/秒"
        readouts[speed]?.stringValue = reading
        sender.setAccessibilityValueDescription(reading)
        file.save(settings)
        onChange(settings)
    }
}
