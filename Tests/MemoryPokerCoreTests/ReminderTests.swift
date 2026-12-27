import XCTest
@testable import MemoryPokerCore

final class ReminderTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testDailyStartsTodayWhenStillAhead() {
        let dates = ReminderPlan.dailyDates(now: date(20, 7), doneToday: false, calendar: calendar)
        XCTAssertEqual(dates, (20...26).map { date($0, 9) })
    }

    func testDailySkipsTodayWhenDoneOrPast() {
        let expected = (21...27).map { date($0, 9) }
        XCTAssertEqual(ReminderPlan.dailyDates(now: date(20, 7), doneToday: true, calendar: calendar), expected)
        XCTAssertEqual(ReminderPlan.dailyDates(now: date(20, 9), doneToday: false, calendar: calendar), expected)
    }

    func testHeartsFullDate() {
        let now = date(20, 12)
        XCTAssertNil(Hearts().fullDate(now: now))
        XCTAssertEqual(Hearts(count: 4, refillAnchor: now).fullDate(now: now), date(20, 12, 20))
        XCTAssertEqual(Hearts(count: 0, refillAnchor: now).fullDate(now: now), date(20, 13, 40))
        // 절반 지난 만큼 앞당겨진다
        XCTAssertEqual(Hearts(count: 0, refillAnchor: now).fullDate(now: date(20, 12, 30)), date(20, 13, 40))
    }

    func testHeartsReminderOnlyWhenLowAndAwake() {
        let noon = date(20, 12)
        XCTAssertNil(ReminderPlan.heartsDate(hearts: Hearts(count: 3, refillAnchor: noon), now: noon, calendar: calendar))
        XCTAssertEqual(ReminderPlan.heartsDate(hearts: Hearts(count: 2, refillAnchor: noon), now: noon, calendar: calendar),
                       date(20, 13))
        let night = date(20, 21, 30)
        XCTAssertNil(ReminderPlan.heartsDate(hearts: Hearts(count: 0, refillAnchor: night), now: night, calendar: calendar))
    }
}
