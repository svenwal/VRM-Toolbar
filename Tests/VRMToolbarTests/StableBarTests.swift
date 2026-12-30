import XCTest
@testable import VRMToolbar

@MainActor
final class StableBarTests: XCTestCase {
    func testOutputShowsStableBarItemsOnly() {
        let displays = DisplayStore()
        let saved = displays.items
        defer { displays.items = saved }
        let store = MetricStore(displays: displays)
        store.setPolledForTesting(site: 1, ["bs#0": Metric(name: "State of charge", formatted: "87 %", raw: 87)])

        displays.items = [DisplayItem(target: .menuBar, installationId: 1, metricKey: "bs#0")]
        XCTAssertEqual(StableBarPublisher.output(for: store), .hiddenWidget)

        displays.items.append(DisplayItem(target: .stableBar, installationId: 1, metricKey: "bs#0", label: "Akku"))
        let output = StableBarPublisher.output(for: store)
        XCTAssertEqual(output.text, "Akku 87 %")
        XCTAssertEqual(output.icon, "bolt.fill")
        XCTAssertEqual(output.menu?.first?.detail, "87 %")
    }
}
