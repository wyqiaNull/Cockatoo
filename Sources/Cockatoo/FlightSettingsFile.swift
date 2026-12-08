import CockatooCore
import Foundation

private extension FlightSpeed {
    var preferenceKey: String { "flightSpeed.\(rawValue)" }
}

/// 在原偏好目录读写飞行速度，并在首次使用 JSON 时迁移旧的偏好键。
struct FlightSettingsFile {
    let url: URL
    private let legacyDefaults: UserDefaults?

    static var standard: Self {
        let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let url = URL.libraryDirectory.appending(path: "Preferences/\(domain).json")
        return Self(url: url, legacyDefaults: .standard)
    }

    init(url: URL, legacyDefaults: UserDefaults? = nil) {
        self.url = url
        self.legacyDefaults = legacyDefaults
    }

    func load() -> MovementSettings {
        do {
            let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
            guard let values = object as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
            let settings = readSpeeds { values[$0] }
            // 上次若在写好 JSON 后退出，此处补完旧偏好的清理。
            removeLegacySpeeds()
            return settings
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            let settings = readSpeeds { legacyDefaults?.object(forKey: $0) }
            save(settings)
            return settings
        } catch {
            NSLog("Cockatoo 无法读取飞行设置 %@：%@", url.path, error.localizedDescription)
            return MovementSettings()
        }
    }

    private func readSpeeds(_ valueForKey: (String) -> Any?) -> MovementSettings {
        var settings = MovementSettings()
        // JSON 布尔值也会转成 NSNumber。只读整数，保留缺项的默认值和运动模块的范围限制。
        for speed in FlightSpeed.allCases {
            guard let number = valueForKey(speed.preferenceKey) as? NSNumber,
                CFGetTypeID(number) == CFNumberGetTypeID(), let value = number as? Int
            else { continue }
            settings[speed] = value
        }
        return settings
    }

    func save(_ settings: MovementSettings) {
        let values = Dictionary(uniqueKeysWithValues: FlightSpeed.allCases.map { ($0.preferenceKey, settings[$0]) })
        do {
            var data = try JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted, .sortedKeys])
            data.append(0x0a)
            try data.write(to: url, options: .atomic)
            // 写入成功后只移除飞行设置，保留 AppKit 在同一偏好域中存储的其他值。
            removeLegacySpeeds()
        } catch {
            NSLog("Cockatoo 无法保存飞行设置 %@：%@", url.path, error.localizedDescription)
        }
    }

    private func removeLegacySpeeds() {
        guard let legacyDefaults else { return }
        for speed in FlightSpeed.allCases where legacyDefaults.object(forKey: speed.preferenceKey) != nil {
            legacyDefaults.removeObject(forKey: speed.preferenceKey)
        }
    }
}
