import XCTest
import SwiftUI
@testable import UsageCore

final class ThresholdColorTests: XCTestCase {

    func testGreenBelow50() {
        XCTAssertEqual(ThresholdColor.color(for: 0.0), .green)
        XCTAssertEqual(ThresholdColor.color(for: 0.49), .green)
        XCTAssertEqual(ThresholdColor.color(for: 0.499), .green)
    }

    func testYellow50To74() {
        XCTAssertEqual(ThresholdColor.color(for: 0.50), .yellow)
        XCTAssertEqual(ThresholdColor.color(for: 0.74), .yellow)
        XCTAssertEqual(ThresholdColor.color(for: 0.749), .yellow)
    }

    func testRed75To99() {
        XCTAssertEqual(ThresholdColor.color(for: 0.75), .red)
        XCTAssertEqual(ThresholdColor.color(for: 0.99), .red)
        XCTAssertEqual(ThresholdColor.color(for: 0.999), .red)
    }

    func testPrimaryAt100() {
        XCTAssertEqual(ThresholdColor.color(for: 1.00), .primary)
        XCTAssertEqual(ThresholdColor.color(for: 1.5), .primary)
    }
}
