import Foundation

/// The JSON a StableBar script widget prints (docs: create-a-widget.md in stablebox/StableBar).
struct StableBarOutput: Codable, Equatable {
    struct Row: Codable, Equatable {
        var title: String
        var detail: String?
        var onClick: String?
    }

    var text: String
    var hidden: Bool?
    var icon: String?
    var tooltip: String?
    var state: String?
    var menu: [Row]?

    static let hiddenWidget = StableBarOutput(text: "", hidden: true)
}

/// Writes the StableBar displays to a file that the widget package in `stablebar/` prints, and tells
/// StableBar to re-read it. StableBar listens for distributed notifications by name, so no binary is launched.
@MainActor
final class StableBarPublisher {
    static let event = "world.walther.vrm-toolbar.update"
    static let file = URL.applicationSupportDirectory.appending(path: "VRM Toolbar/stablebar.json")

    private let store: MetricStore
    private var pending = StableBarOutput.hiddenWidget
    private var written: StableBarOutput?
    private var flushTask: Task<Void, Never>?

    init(store: MetricStore) {
        self.store = store
        observeForever { [weak self] in self?.capture() }
    }

    /// Called on quit, so StableBar doesn't keep showing old values.
    func hide() {
        flushTask?.cancel()
        write(.hiddenWidget)
    }

    private func capture() {
        pending = Self.output(for: store)
        // Streamed values change constantly; coalesce them.
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            flushTask = nil
            write(pending)
        }
    }

    private func write(_ output: StableBarOutput) {
        guard output != written else { return }
        // Nobody who never used StableBar needs the file.
        guard output != .hiddenWidget || FileManager.default.fileExists(atPath: Self.file.path) else { return }
        do {
            try FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(output).write(to: Self.file, options: .atomic)
        } catch {
            return
        }
        written = output
        DistributedNotificationCenter.default().postNotificationName(.init(Self.event), object: nil, userInfo: nil, deliverImmediately: true)
    }

    static func output(for store: MetricStore) -> StableBarOutput {
        let items = store.activeItems(store.displays.items(for: .stableBar))
        guard let first = items.first else { return .hiddenWidget }
        let open = "open -b world.walther.vrm-toolbar"
        var rows = items.map { StableBarOutput.Row(title: $0.title(in: store), detail: store.metric(for: $0)?.formatted ?? "…") }
        rows.append(.init(title: "Open VRM Toolbar", onClick: open))

        let problem: String? = switch store.status {
        case .notConfigured: "Not signed in"
        case .error(let message): message
        default: store.isStale ? "Values may be outdated" : nil
        }
        return StableBarOutput(text: items.map { $0.text(in: store) }.joined(separator: "  "),
                               icon: first.symbol.isEmpty ? "bolt.fill" : first.symbol,
                               tooltip: problem ?? "VRM Toolbar",
                               state: problem == nil ? nil : "warning",
                               menu: rows)
    }
}
