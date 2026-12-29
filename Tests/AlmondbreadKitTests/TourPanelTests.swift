import XCTest

@testable import AlmondbreadKit

final class TourPanelTests: XCTestCase {
    func testATourClosesThePanelAndTheEndBringsItBack() {
        for before in [true, false] {
            var p = TourPanel()
            XCTAssertFalse(p.entered(newTour: true, control: "", shown: before))
            XCTAssertFalse(p.entered(newTour: false, control: "", shown: false))
            XCTAssertEqual(p.ended(shown: false), before)
        }
    }

    func testWhatTheUserDidDuringTheTourStays() {
        var p = TourPanel()
        XCTAssertFalse(p.entered(newTour: true, control: "", shown: false))
        // Opened by the user: the next step leaves it, and so does the end.
        XCTAssertTrue(p.entered(newTour: false, control: "", shown: true))
        XCTAssertTrue(p.ended(shown: true))
    }

    func testStepsOpenAndCloseIt() {
        var p = TourPanel()
        XCTAssertFalse(p.entered(newTour: true, control: "", shown: false))
        XCTAssertTrue(p.entered(newTour: false, control: "open", shown: false))
        XCTAssertFalse(p.ended(shown: true), "opened by the tour: closed again")
        XCTAssertTrue(p.entered(newTour: true, control: "open", shown: false), "a first step may open it")
    }

    func testTheNextTourClosesItAgainAndKeepsTheFirstOnesState() {
        var p = TourPanel()
        XCTAssertFalse(p.entered(newTour: true, control: "", shown: true))
        XCTAssertFalse(p.entered(newTour: true, control: "", shown: true))
        XCTAssertTrue(p.ended(shown: false))
    }
}
