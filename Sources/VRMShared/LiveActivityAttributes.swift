#if canImport(ActivityKit)
import ActivityKit

/// The Live Activity shared by the app (starts and updates it) and the widget extension (draws it).
@available(macOS 27.3, *)
public struct VRMActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var items: [Item]
        /// Battery state of charge, 0…1.
        public var batteryLevel: Double?

        public init(items: [Item], batteryLevel: Double?) {
            self.items = items; self.batteryLevel = batteryLevel
        }
    }

    /// Kept small: ActivityKit limits the whole payload to 4 KB.
    public struct Item: Codable, Hashable, Identifiable {
        public var id: String
        public var title: String
        public var value: String

        public init(id: String, title: String, value: String) {
            self.id = id; self.title = title; self.value = value
        }
    }

    public init() {}
}
#endif
