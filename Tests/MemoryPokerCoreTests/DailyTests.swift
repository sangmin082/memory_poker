import XCTest
@testable import MemoryPokerCore

final class DailyTests: XCTestCase {

    private var seoul: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        seoul.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testNumbering() {
        XCTAssertEqual(DailyPuzzle.number(on: date(2026, 12, 14), calendar: seoul), 1)
        XCTAssertEqual(DailyPuzzle.number(on: date(2026, 12, 14, 23, 59), calendar: seoul), 1)
        XCTAssertEqual(DailyPuzzle.number(on: date(2026, 12, 15, 0, 0), calendar: seoul), 2)
        XCTAssertEqual(DailyPuzzle.number(on: date(2027, 1, 1), calendar: seoul), 19)
        XCTAssertEqual(DailyPuzzle.number(on: date(2027, 12, 14), calendar: seoul), 366)
        // 시작일 이전은 #1로 묶는다
        XCTAssertEqual(DailyPuzzle.number(on: date(2026, 1, 1), calendar: seoul), 1)
    }

    func testNextStartIsNextMidnight() {
        let next = DailyPuzzle.nextStart(after: date(2026, 12, 20, 15, 30), calendar: seoul)
        XCTAssertEqual(next, date(2026, 12, 21, 0, 0))
        XCTAssertEqual(DailyPuzzle.number(on: next, calendar: seoul),
                       DailyPuzzle.number(on: date(2026, 12, 20), calendar: seoul) + 1)
    }

    func testSameNumberSameDeal() {
        XCTAssertEqual(DailyPuzzle.deal(for: 7), DailyPuzzle.deal(for: 7))
        XCTAssertEqual(DailyPuzzle.seed(for: 7), DailyPuzzle.seed(for: 7))
    }

    func testDifferentDaysDifferentDeals() {
        let deals = (1...60).map { DailyPuzzle.deal(for: $0) }
        XCTAssertEqual(Set(deals).count, 60)
        for deal in deals {
            XCTAssertEqual(Set(deal.board + deal.community).count, 19)
        }
    }
}
