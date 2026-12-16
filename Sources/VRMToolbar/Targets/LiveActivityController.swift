import ActivityKit
import AppKit
import VRMShared

/// Runs one Live Activity holding every display whose target is "Live Activity".
@available(macOS 27.3, *)
@MainActor
final class LiveActivityController {
    private let store: MetricStore
    private var activity: Activity<VRMActivityAttributes>?
    private var pending: VRMActivityAttributes.ContentState?
    private var sent: VRMActivityAttributes.ContentState?
    private var flushTask: Task<Void, Never>?
    /// The configured values when the user dismissed the activity; it stays away until they change.
    private var dismissed: [UUID]?
    private var observer: NSObjectProtocol?

    init(store: MetricStore) {
        self.store = store
        // Adopt an activity left over from the previous run instead of starting a second one.
        activity = Activity<VRMActivityAttributes>.activities.first { $0.activityState == .active }
        // Starting may only be allowed while the app is in front, so retry whenever it becomes active.
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.dismissed = nil
                self?.sent = nil
                self?.capture()
            }
        }
        observeForever { [weak self] in self?.capture() }
    }

    private func capture() {
        let items = store.activeItems(store.displays.items(for: .liveActivity)).prefix(6).map {
            VRMActivityAttributes.Item(id: $0.id.uuidString, title: $0.title(in: store), value: store.metric(for: $0)?.formatted ?? "…")
        }
        pending = VRMActivityAttributes.ContentState(items: Array(items), batteryLevel: store.batteryLevel)
        // Streamed values change constantly; send at most one update every few seconds.
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            await self?.flush()
            try? await Task.sleep(for: .seconds(5))
            self?.flushTask = nil
            if self?.pending != self?.sent { self?.capture() }
        }
    }

    private func flush() async {
        guard let state = pending else { return }
        let configured = store.displays.items(for: .liveActivity).map(\.id)

        if let current = activity, current.activityState == .dismissed || current.activityState == .ended {
            if current.activityState == .dismissed { dismissed = configured }
            activity = nil
            sent = nil
        }

        if state.items.isEmpty {
            if let current = activity { await current.end(nil, dismissalPolicy: .immediate) }
            activity = nil
            sent = state
            store.liveActivityProblem = nil
            return
        }

        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(max(store.displays.refreshInterval * 3, 180)))
        if let activity {
            await activity.update(content)
        } else {
            guard dismissed != configured else { return }
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                store.liveActivityProblem = "Live Activities are turned off for VRM Toolbar in System Settings."
                return
            }
            do {
                activity = try Activity.request(attributes: VRMActivityAttributes(), content: content)
                NSLog("VRM Toolbar: Live Activity started")
            } catch {
                NSLog("VRM Toolbar: Live Activity failed: %@", String(describing: error))
                store.liveActivityProblem = "Could not start the Live Activity: \(error.localizedDescription)"
                return
            }
        }
        sent = state
        store.liveActivityProblem = nil
    }
}
