#if os(macOS)
import AppKit
import SwiftUI
import XCTest

@testable import AlmondbreadKit

@MainActor
final class SteadySizeTests: XCTestCase {
    func testGrowsAtOnceAndShrinksToWhatWasNeededLately() {
        var l = SteadyLength()
        XCTAssertFalse(l.measured(100))
        XCTAssertFalse(l.measured(140))
        XCTAssertEqual(l.held, 140)
        // Back and forth: it stays.
        for x in [100.0, 130, 90, 120] {
            XCTAssertTrue(l.measured(x))
            XCTAssertEqual(l.held, 140)
        }
        // The first hold time saw 140, the second at most the last length.
        XCTAssertTrue(l.expire())
        XCTAssertEqual(l.held, 140)
        XCTAssertFalse(l.expire())
        XCTAssertEqual(l.held, 120)
    }

    private struct Changing: View {
        let width: CGFloat
        let outer: (CGFloat) -> Void
        var body: some View {
            Color.clear.frame(width: width, height: 20).modifier(SteadySize())
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { outer($0) }
        }
    }

    /// In a real layout: widths that alternate give one size, and the long one goes after a while.
    func testAPanelDoesNotJump() async throws {
        var seen: [CGFloat] = []
        let host = NSHostingView(rootView: Changing(width: 200) { seen.append($0) })
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 100), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        for w in [200.0, 150, 190, 120, 180, 150] {
            host.rootView = Changing(width: w) { seen.append($0) }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
        }
        XCTAssertEqual(Set(seen), [200], "it jumped: \(seen)")
        try await Task.sleep(for: .seconds(2 * SteadySize.hold + 0.6))
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(seen.last, 150)
        window.close()
    }
}
#endif
