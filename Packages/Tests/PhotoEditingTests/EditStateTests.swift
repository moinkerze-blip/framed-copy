import PhotoEditing
import XCTest

final class EditStateTests: XCTestCase {
    func testCodableRoundTrip() throws {
        var state = EditState(lookID: "abend", lookIntensity: 0.6, frame: .white)
        state.setValue(0.3, for: .exposure)
        state.setValue(-0.2, for: .warmth)
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(EditState.self, from: data)
        XCTAssertEqual(decoded, state)
    }

    func testValuesAreClamped() {
        var state = EditState(lookIntensity: 1.7)
        XCTAssertEqual(state.lookIntensity, 1)
        state.setValue(5, for: .contrast)
        XCTAssertEqual(state.value(for: .contrast), 1)
        state.setValue(0, for: .contrast)
        XCTAssertNil(
            state.adjustments[.contrast],
            "0 wird nicht gespeichert, damit gleiche Stände gleich sind")
    }

    func testUndoRedo() {
        var history = EditHistory()
        XCTAssertFalse(history.canUndo)
        history.apply(EditState(lookID: "a"))
        history.apply(EditState(lookID: "b"))
        history.undo()
        XCTAssertEqual(history.current.lookID, "a")
        XCTAssertTrue(history.canRedo)
        history.redo()
        XCTAssertEqual(history.current.lookID, "b")
        history.undo()
        history.apply(EditState(lookID: "c"))
        XCTAssertFalse(history.canRedo, "Neuer Stand löscht Wiederholen")
    }

    func testSameStateIsNotRecorded() {
        var history = EditHistory()
        history.apply(EditState())
        XCTAssertFalse(history.canUndo)
    }

    func testHistoryLimit() {
        var history = EditHistory(limit: 50)
        for index in 1...60 { history.apply(EditState(lookID: "\(index)")) }
        var steps = 0
        while history.canUndo {
            history.undo()
            steps += 1
        }
        XCTAssertEqual(steps, 50)
        XCTAssertEqual(history.current.lookID, "10")
    }
}
