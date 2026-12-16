import ActivityKit
import SwiftUI
import VRMShared
import WidgetKit

@available(macOS 27.3, *)
struct VRMLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: VRMActivityAttributes.self) { context in
            ActivityValues(state: context.state)
                .padding(14)
                .activityBackgroundTint(Color(red: 0.03, green: 0.05, blue: 0.11))
                .foregroundStyle(.white)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { ActivityValues(state: state) }
            } compactLeading: {
                BatteryGlyph(level: state.batteryLevel)
            } compactTrailing: {
                Text(state.items.first?.value ?? "–").monospacedDigit()
            } minimal: {
                BatteryGlyph(level: state.batteryLevel)
            }
        }
    }
}

struct BatteryGlyph: View {
    let level: Double?
    var body: some View {
        Image(systemName: "bolt.fill").foregroundStyle(Theme.battery(level))
    }
}

@available(macOS 27.3, *)
struct ActivityValues: View {
    let state: VRMActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            if let level = state.batteryLevel {
                Ring(value: level, lineWidth: 6).frame(width: 64, height: 64)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                ForEach(state.items) { item in
                    ValueCell(item: .init(id: item.id, title: item.title, value: item.value))
                }
            }
        }
    }
}
