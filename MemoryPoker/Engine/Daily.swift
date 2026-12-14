import Foundation

/// 오늘의 퍼즐: 날짜마다 정해진 한 판. 같은 날이면 누구나 같은 16장과 공유 카드를 받는다.
/// 번호는 기기의 달력 날짜로 센다(자정에 바뀐다).
public enum DailyPuzzle {
    /// #1이 나온 날
    public static let firstDay = DateComponents(year: 2026, month: 12, day: 14)

    /// 그날의 퍼즐 번호 (#1부터)
    public static func number(on date: Date, calendar: Calendar = .current) -> Int {
        guard let start = calendar.date(from: firstDay) else { return 1 }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        return max(1, days + 1)
    }

    /// 다음 퍼즐이 열리는 시각 (다음 날 자정)
    public static func nextStart(after date: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
    }

    /// 퍼즐 번호마다 고정된 시드
    public static func seed(for number: Int) -> UInt64 {
        var mixer = SplitMix64(seed: 0x4D45_4D4F_5259_504B &+ UInt64(truncatingIfNeeded: number))
        return mixer.next()
    }

    public static func deal(for number: Int) -> Deal {
        var rng = SplitMix64(seed: seed(for: number))
        return Deal.random(using: &rng)
    }
}
