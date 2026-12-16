import AppKit
import SwiftUI

/// Renders dock displays into the app's Dock tile and shows the Dock icon only when needed.
@MainActor
final class DockTileController {
    private let store: MetricStore
    private let imageView = NSImageView()
    private var drawn: [String]?

    init(store: MetricStore) {
        self.store = store
        observeForever { [weak self] in self?.sync() }
    }

    private func sync() {
        let hasDock = !store.displays.items(for: .dock).isEmpty
        let policy: NSApplication.ActivationPolicy = hasDock || store.displays.alwaysShowDockIcon ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
            drawn = nil   // a newly shown Dock icon starts blank
        }
        guard hasDock else {
            if NSApp.dockTile.contentView != nil {
                NSApp.dockTile.contentView = nil
                NSApp.dockTile.display()
            }
            drawn = nil
            return
        }
        // Reading everything that is shown also subscribes to it, live-streamed values included.
        let content = [String(store.isStale)] + store.activeItems(store.displays.items(for: .dock)).prefix(3).flatMap {
            [$0.label, store.metric(for: $0)?.formatted ?? "…"]
        }
        guard content != drawn else { return }
        drawn = content

        // Render to an image first: a Dock tile is drawn off screen, where a hosting view may not have re-rendered yet.
        let size = NSApp.dockTile.size == .zero ? NSSize(width: 128, height: 128) : NSApp.dockTile.size
        let renderer = ImageRenderer(content: DockTileView(store: store).frame(width: size.width, height: size.height))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        imageView.image = renderer.nsImage
        imageView.frame = NSRect(origin: .zero, size: size)
        NSApp.dockTile.contentView = imageView
        NSApp.dockTile.display()
    }
}

struct DockTileView: View {
    let store: MetricStore

    var body: some View {
        let items = store.activeItems(store.displays.items(for: .dock))
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.12, green: 0.18, blue: 0.55), Color(red: 0.02, green: 0.04, blue: 0.16)],
                                     startPoint: .topTrailing, endPoint: .bottomLeading))
                .overlay(
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 96, weight: .black))
                        .foregroundStyle(LinearGradient(colors: [.yellow.opacity(0.28), .orange.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                        .rotationEffect(.degrees(8))
                        .offset(x: 18, y: -6)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                )
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
            VStack(spacing: 4) {
                ForEach(items.prefix(3)) { item in
                    VStack(spacing: 0) {
                        if !item.label.isEmpty {
                            Text(item.label).font(.system(size: 14, weight: .medium)).opacity(0.8)
                        }
                        Text(store.metric(for: item)?.formatted ?? "…")
                            .font(.system(size: items.count > 1 ? 26 : 40, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.4).lineLimit(1)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(10)
            .opacity(store.isStale ? 0.5 : 1)
        }
        .padding(6)
    }
}
