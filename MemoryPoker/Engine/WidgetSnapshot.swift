import Foundation

/// 홈 화면 위젯이 그릴 때 필요한 것. 앱이 저장해 두면 위젯이 시각에 맞춰 풀어서 쓴다.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    /// 마지막으로 한 퍼즐 번호 (없으면 0)
    public var lastPuzzle: Int
    /// 마지막 퍼즐까지 이어진 연속 일수
    public var streak: Int
    public var heartCount: Int
    public var heartAnchor: Date?
    /// 지금 도전할 단계
    public var stage: Int

    public init(lastPuzzle: Int = 0, streak: Int = 0, heartCount: Int = Hearts.maximum,
                heartAnchor: Date? = nil, stage: Int = 1) {
        self.lastPuzzle = lastPuzzle
        self.streak = streak
        self.heartCount = heartCount
        self.heartAnchor = heartAnchor
        self.stage = stage
    }

    /// 어느 시각에 위젯에 보일 내용
    public struct Moment: Equatable, Sendable {
        public let puzzle: Int
        public let isDone: Bool
        /// 끊기지 않은 연속 일수 (어제나 오늘 했을 때만)
        public let streak: Int
        public let hearts: Int
        public let stage: Int
    }

    private var hearts: Hearts { Hearts(count: heartCount, refillAnchor: heartAnchor) }

    public func moment(at date: Date, calendar: Calendar = .current) -> Moment {
        let puzzle = DailyPuzzle.number(on: date, calendar: calendar)
        let isAlive = lastPuzzle > 0 && (lastPuzzle == puzzle || lastPuzzle == puzzle - 1)
        return Moment(puzzle: puzzle, isDone: lastPuzzle == puzzle, streak: isAlive ? streak : 0,
                      hearts: hearts.refreshed(now: date).count, stage: stage)
    }

    /// 위젯을 다시 그려야 하는 시각들: 지금, 하트가 찰 때마다, 앞으로 두 번의 자정
    public func refreshDates(from now: Date, calendar: Calendar = .current) -> [Date] {
        var dates = [now]
        var time = now
        while let next = hearts.refreshed(now: time).nextRefill(now: time) {
            dates.append(next)
            time = next
        }
        let midnight = DailyPuzzle.nextStart(after: now, calendar: calendar)
        dates += [midnight, DailyPuzzle.nextStart(after: midnight, calendar: calendar)]
        return dates.sorted()
    }
}
