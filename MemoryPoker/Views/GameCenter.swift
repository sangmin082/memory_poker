import GameKit
import Observation
import SwiftUI

/// Game Center 순위표와 업적. 로그인은 강요하지 않는다: 이미 로그인한 사람은 조용히 연결되고,
/// 로그인 창은 '순위와 업적'을 눌렀을 때만 띄운다.
@MainActor
@Observable
final class GameCenter {
    static let shared = GameCenter()

    private(set) var isSignedIn = false
    @ObservationIgnored private var signInScreen: UIViewController?
    @ObservationIgnored private var hasStarted = false
    /// 이번 실행에서 이미 보낸 값 (같은 값을 다시 보내지 않게)
    @ObservationIgnored private var sentScores: [Leaderboard: Int] = [:]
    @ObservationIgnored private var sentPercents: [Achievement: Double] = [:]

    func start() {
        // UI 테스트 중에는 시스템 로그인 알림이 화면을 가리지 않게 연결하지 않는다
        guard !hasStarted, UserDefaults.standard.integer(forKey: "uiTestSeed") == 0 else { return }
        hasStarted = true
        GKLocalPlayer.local.authenticateHandler = { [weak self] screen, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.signInScreen = screen
                let signedIn = GKLocalPlayer.local.isAuthenticated
                if signedIn != self.isSignedIn {
                    self.isSignedIn = signedIn
                    // 다른 계정으로 바꿨을 수도 있으니 처음부터 다시 보낸다
                    self.sentScores = [:]
                    self.sentPercents = [:]
                }
                if signedIn { self.sync() }
            }
        }
    }

    /// 순위와 업적 화면을 연다. 로그인할 방법이 없으면 false (설정 앱에서 해야 한다).
    func open() -> Bool {
        if isSignedIn {
            sync()
            GKAccessPoint.shared.trigger(state: .default) {}
            return true
        }
        guard let screen = signInScreen, let top = Self.topViewController else { return false }
        top.present(screen, animated: true)
        return true
    }

    /// 지금 기록을 순위표와 업적에 보낸다. 바뀐 것만 보낸다.
    func sync() {
        guard isSignedIn else { return }
        let progress = Self.progress

        for board in Leaderboard.allCases {
            let score = board.score(progress)
            guard score > 0, sentScores[board] != score else { continue }
            sentScores[board] = score
            Task {
                do {
                    try await GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local,
                                                        leaderboardIDs: [board.rawValue])
                } catch {
                    sentScores[board] = nil   // 다음 판이 끝나면 다시 시도한다
                }
            }
        }

        let changed = Achievement.allCases.filter { $0.percent(progress) > sentPercents[$0, default: 0] }
        guard !changed.isEmpty else { return }
        let reports = changed.map { item in
            let report = GKAchievement(identifier: item.rawValue)
            report.percentComplete = item.percent(progress)
            report.showsCompletionBanner = true
            sentPercents[item] = report.percentComplete
            return report
        }
        Task {
            do {
                try await GKAchievement.report(reports)
            } catch {
                changed.forEach { sentPercents[$0] = nil }
            }
        }
    }

    private static var progress: PlayerProgress {
        let daily = DailyStore.summary(today: DailyStore.todayNumber)
        let isFinished = StageProgress.stars(StageCatalog.count) > 0
        return PlayerProgress(totalStars: StageProgress.totalStars,
                              clearedStages: isFinished ? StageCatalog.count : StageProgress.unlocked - 1,
                              maxStreak: daily.maxStreak,
                              perfectPuzzles: daily.perfect,
                              hardWins: Stats.record(for: .hard).wins)
    }

    private static var topViewController: UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
