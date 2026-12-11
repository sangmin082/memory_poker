import Foundation

/// 수익화 설정 — 출시 전 교체가 필요한 값은 여기에 모아둔다.
///
/// ⚠️ 지금 광고 ID는 전부 **Google 공식 테스트 ID**다. 스토어에 내기 전에
/// AdMob에서 만든 실제 값으로 바꿔야 한다(테스트 ID로는 수익이 나지 않는다).
///   1. 아래 세 광고 단위 ID
///   2. `MemoryPoker/Info.plist`의 `GADApplicationIdentifier` (AdMob 앱 ID)
enum MonetizationConfig {
    /// 전면 광고: 몇 판에 한 번, "한 판 더"를 누를 때
    static let interstitialAdUnitID = "ca-app-pub-3940256099942544/4411468910"
    /// 보상형 광고: 힌트가 떨어졌을 때 "광고 보고 힌트"
    static let rewardedAdUnitID = "ca-app-pub-3940256099942544/1712485313"
    /// 배너 광고: 첫 화면 아래
    static let bannerAdUnitID = "ca-app-pub-3940256099942544/2934735716"

    /// 광고 제거 비소모성 인앱 결제 상품 ID (App Store Connect에 똑같이 등록)
    static let removeAdsProductID = "com.memorypoker.game.removeads"

    /// "다시 보기"로 카드를 다시 공개하는 시간 (초)
    static let peekSeconds: Double = 10

    /// 처음 설치했을 때 주는 무료 힌트 수
    static let freeHints = 3

    /// 전면 광고 노출 빈도: N판이 끝날 때마다 1회
    static let roundsPerInterstitial = 3
    /// 전면 광고 최소 간격 (초)
    static let minSecondsBetweenAds: TimeInterval = 150
}

/// 남은 무료 힌트 수 — 기기에 저장
enum HintStore {
    private static let key = "hintCount"

    static var count: Int {
        get {
            let defaults = UserDefaults.standard
            guard defaults.object(forKey: key) != nil else { return MonetizationConfig.freeHints }
            return max(0, defaults.integer(forKey: key))
        }
        set { UserDefaults.standard.set(max(0, newValue), forKey: key) }
    }
}
