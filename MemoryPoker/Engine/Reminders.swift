import Foundation

/// 알림을 언제 보낼지 정한다 (실제로 예약하는 일은 화면 쪽 ReminderCenter가 한다)
public enum ReminderPlan {
    /// 오늘의 퍼즐 알림 시각 (아침 9시)
    public static let dailyHour = 9
    /// 앱을 다시 열지 않으면 이만큼만 보내고 멈춘다
    public static let dailyCount = 7
    /// 하트가 이만큼 이하로 줄었을 때만 '다 찼다'고 알린다
    public static let heartsThreshold = 2
    /// 하트 알림을 보내는 시간대 (밤에는 보내지 않는다)
    public static let awakeHours = 9..<22

    /// 앞으로 보낼 퍼즐 알림 시각. 오늘 퍼즐을 이미 했다면 내일부터.
    public static func dailyDates(now: Date, doneToday: Bool, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0...dailyCount).compactMap { offset -> Date? in
            guard !(offset == 0 && doneToday),
                  let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let date = calendar.date(bySettingHour: dailyHour, minute: 0, second: 0, of: day),
                  date > now else { return nil }
            return date
        }
        .prefix(dailyCount).map { $0 }
    }

    /// 하트가 가득 차는 시각에 보낼 알림. 하트가 넉넉하거나 밤이면 nil.
    public static func heartsDate(hearts: Hearts, now: Date, calendar: Calendar = .current) -> Date? {
        let current = hearts.refreshed(now: now)
        guard current.count <= heartsThreshold, let full = current.fullDate(now: now),
              awakeHours.contains(calendar.component(.hour, from: full)) else { return nil }
        return full
    }
}
