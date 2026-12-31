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
            root
                .environment(purchases)
                // 위젯을 누르면 게임 탭으로
                .onOpenURL { _ in ReminderCenter.shared.openPlayTab = true }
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
                    WidgetSync.update()
                    // 첫 판 튜토리얼 위로 추적 허용 창이 뜨지 않게, 끝날 때까지 기다린다
                    while Tutorial.shouldShow, !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(0.5))
                    }
                    // 첫 화면이 자리 잡은 뒤 추적 허용을 묻고 광고 SDK를 시작한다
                    try? await Task.sleep(for: .seconds(1))
                    ads.startAfterTrackingPrompt()
                    GameCenter.shared.start()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            // 앱을 떠날 때의 하트와 퍼즐 상태로 알림을 다시 예약한다
            if phase == .background {
                ReminderCenter.shared.reschedule()
                WidgetSync.update()
            }
        }
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "uiTestWidgets") { WidgetGallery() } else { HomeView() }
        #else
        HomeView()
        #endif
    }
}
