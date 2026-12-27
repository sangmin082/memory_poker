import Observation
import UIKit
import UserNotifications

/// 기기 안에서만 예약하는 알림: 오늘의 퍼즐과 하트. 서버로 보내는 것은 없다.
@MainActor
@Observable
final class ReminderCenter {
    static let shared = ReminderCenter()

    private enum Key {
        static let daily = "reminder.daily"
        static let hearts = "reminder.hearts"
        static let offered = "reminder.offered"
    }

    nonisolated static let dailyPrefix = "daily-"

    private(set) var dailyOn = UserDefaults.standard.bool(forKey: Key.daily)
    private(set) var heartsOn = UserDefaults.standard.bool(forKey: Key.hearts)
    /// 퍼즐 알림을 눌러 들어왔다 (홈이 게임 탭을 연다)
    var openPlayTab = false

    @ObservationIgnored private let delegate = NotificationDelegate()

    /// 알림을 눌러 앱이 켜진 경우도 받으려면 앱이 뜨기 전에 걸어 둬야 한다
    func start() {
        UNUserNotificationCenter.current().delegate = delegate
    }

    // MARK: - 권유 (한 번만)

    /// 처음으로 하트가 떨어지거나 오늘의 퍼즐을 마쳤을 때 한 번만 묻는다
    var shouldOffer: Bool {
        let defaults = UserDefaults.standard
        if defaults.integer(forKey: "uiTestSeed") > 0, !defaults.bool(forKey: "uiTestReminderOffer") { return false }
        return !defaults.bool(forKey: Key.offered) && !dailyOn && !heartsOn
    }

    func markOffered() {
        UserDefaults.standard.set(true, forKey: Key.offered)
    }

    // MARK: - 켜고 끄기

    /// 켤 때는 허용을 먼저 받는다. 허용되지 않았으면 false.
    func setDaily(_ on: Bool) async -> Bool {
        if on, await !authorize() { return false }
        dailyOn = on
        UserDefaults.standard.set(on, forKey: Key.daily)
        reschedule()
        return true
    }

    func setHearts(_ on: Bool) async -> Bool {
        if on, await !authorize() { return false }
        heartsOn = on
        UserDefaults.standard.set(on, forKey: Key.hearts)
        reschedule()
        return true
    }

    private func authorize() async -> Bool {
        markOffered()
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    // MARK: - 예약

    /// 지금 상태로 다시 예약한다 (앱을 떠날 때, 설정을 바꿀 때)
    func reschedule(now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        if dailyOn {
            let today = DailyStore.todayNumber
            let done = DailyStore.hasStarted(today)
            let streak = DailyStore.summary(today: today).streak
            for (index, date) in ReminderPlan.dailyDates(now: now, doneToday: done).enumerated() {
                let content = UNMutableNotificationContent()
                content.title = String(localized: "오늘의 퍼즐이 열렸어요")
                // 연속 기록이 아직 살아 있는 날에만 말한다 (오늘 했으면 내일, 안 했으면 오늘까지)
                let keepsStreak = index == 0 && (done || Calendar.current.isDateInToday(date))
                content.body = keepsStreak && streak > 0
                    ? String(localized: "연속 \(streak)일째 기록 중입니다. 오늘도 이어 가세요.")
                    : String(localized: "모두 같은 16장, 기회는 한 번뿐입니다.")
                content.sound = .default
                add(content, id: Self.dailyPrefix + String(index), at: date)
            }
        }

        if heartsOn, let date = ReminderPlan.heartsDate(hearts: HeartStore.load(now: now), now: now) {
            let content = UNMutableNotificationContent()
            content.title = String(localized: "하트가 다 찼어요")
            content.body = String(localized: "\(StageProgress.unlocked)단계가 기다리고 있습니다.")
            content.sound = .default
            add(content, id: "hearts", at: date)
        }
    }

    private func add(_ content: UNNotificationContent, id: String, at date: Date) {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func openSystemSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

private final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let isDaily = response.notification.request.identifier.hasPrefix(ReminderCenter.dailyPrefix)
        DispatchQueue.main.async {
            if isDaily { ReminderCenter.shared.openPlayTab = true }
            completionHandler()
        }
    }
}
