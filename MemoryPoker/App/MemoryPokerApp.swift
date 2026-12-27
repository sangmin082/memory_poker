import SwiftUI

@main
struct MemoryPokerApp: App {
    @State private var purchases = PurchaseManager()
    @State private var ads = AdsManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        ReminderCenter.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(purchases)
                .environment(ads)
                .task {
                    // 단계 도전 도중에 앱이 꺼졌다면 그 판은 실패로 친다
                    StageProgress.resolveAbandoned()
                    purchases.onEntitlementChange = { removed in
                        ads.adsRemoved = removed
                    }
                    ads.adsRemoved = purchases.removeAdsPurchased
                    purchases.start()
                    Sounds.prepare()
                    // 첫 판 튜토리얼 위로 추적 허용 창이 뜨지 않게, 끝날 때까지 기다린다
                    while Tutorial.shouldShow, !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(0.5))
                    }
                    // 첫 화면이 자리 잡은 뒤 추적 허용을 묻고 광고 SDK를 시작한다
                    try? await Task.sleep(for: .seconds(1))
                    ads.startAfterTrackingPrompt()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            // 앱을 떠날 때의 하트와 퍼즐 상태로 알림을 다시 예약한다
            if phase == .background { ReminderCenter.shared.reschedule() }
        }
    }
}
