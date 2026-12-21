import SwiftUI

@main
struct MemoryPokerApp: App {
    @State private var purchases = PurchaseManager()
    @State private var ads = AdsManager()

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
                    // 첫 화면이 자리 잡은 뒤 추적 허용을 묻고 광고 SDK를 시작한다
                    try? await Task.sleep(for: .seconds(1))
                    ads.startAfterTrackingPrompt()
                }
        }
    }
}
