import XCTest
@testable import MemoryPokerCore

final class WidgetAndMilestoneTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testPuzzleStatusChangesAtMidnight() {
        // 12월 14일이 #1 → 20일은 #7
        let snapshot = WidgetSnapshot(lastPuzzle: 7, streak: 3)
        let today = snapshot.moment(at: date(20, 23, 59), calendar: calendar)
        XCTAssertEqual(today.puzzle, 7)
        XCTAssertTrue(today.isDone)
        XCTAssertEqual(today.streak, 3)

        let tomorrow = snapshot.moment(at: date(21, 0), calendar: calendar)
        XCTAssertEqual(tomorrow.puzzle, 8)
        XCTAssertFalse(tomorrow.isDone)
        XCTAssertEqual(tomorrow.streak, 3)

        XCTAssertEqual(snapshot.moment(at: date(22, 0), calendar: calendar).streak, 0)
    }

    func testRefreshDatesFollowHeartsAndMidnights() {
        let now = date(20, 12)
        XCTAssertEqual(WidgetSnapshot().refreshDates(from: now, calendar: calendar), [now, date(21, 0), date(22, 0)])
        let low = WidgetSnapshot(heartCount: 3, heartAnchor: now)
        XCTAssertEqual(low.refreshDates(from: now, calendar: calendar),
                       [now, date(20, 12, 20), date(20, 12, 40), date(21, 0), date(22, 0)])
        XCTAssertEqual(low.moment(at: date(20, 12, 20), calendar: calendar).hearts, 4)
        XCTAssertEqual(low.moment(at: date(20, 12, 40), calendar: calendar).hearts, 5)
    }

    func testSnapshotSurvivesEncoding() throws {
        let snapshot = WidgetSnapshot(lastPuzzle: 7, streak: 3, heartCount: 2, heartAnchor: date(20, 12), stage: 41)
        let data = try JSONEncoder().encode(snapshot)
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: data), snapshot)
    }

    func testAchievementPercent() {
        let fresh = PlayerProgress()
        XCTAssertTrue(Achievement.allCases.allSatisfy { $0.percent(fresh) == 0 })

        let middle = PlayerProgress(totalStars: 130, clearedStages: 50, maxStreak: 7, perfectPuzzles: 0, hardWins: 1)
        XCTAssertEqual(Achievement.firstStage.percent(middle), 100)
        XCTAssertEqual(Achievement.gate1.percent(middle), 100)
        XCTAssertEqual(Achievement.gate2.percent(middle), 25)
        XCTAssertEqual(Achievement.gate3.percent(middle), 0)
        XCTAssertEqual(Achievement.streak7.percent(middle), 100)
        XCTAssertEqual(Achievement.streak30.percent(middle), 700.0 / 30, accuracy: 0.001)
        XCTAssertEqual(Achievement.perfectPuzzle.percent(middle), 0)
        XCTAssertEqual(Achievement.hardWin.percent(middle), 100)
        XCTAssertEqual(Leaderboard.stars.score(middle), 130)
        XCTAssertEqual(Leaderboard.streak.score(middle), 7)

        let done = PlayerProgress(clearedStages: 240)
        XCTAssertEqual(Achievement.gate6.percent(done), 100)
    }
}
