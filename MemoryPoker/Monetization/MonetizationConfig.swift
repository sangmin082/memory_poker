import Foundation

/// 수익화 설정.
///
/// 광고 ID는 AdMob에 등록한 기억 포커의 실제 값이다 (앱 ID는 `MemoryPoker/Info.plist`의
/// `GADApplicationIdentifier`). 실제 광고를 직접 누르면 계정이 정지될 수 있으니, 개발·테스트할 때는
/// AdMob 콘솔에서 본인 기기를 테스트 기기로 등록하거나 아래 값을 Google 테스트 ID로 잠시 바꿀 것:
///   전면 ca-app-pub-3940256099942544/4411468910 · 보상형 …/1712485313 · 배너 …/2934735716
enum MonetizationConfig {
    /// 전면 광고: 몇 판에 한 번, "한 판 더"를 누를 때
    static let interstitialAdUnitID = "ca-app-pub-1063542820867439/2747382876"
    /// 보상형 광고: 힌트가 떨어졌을 때 "광고 보고 힌트"
    static let rewardedAdUnitID = "ca-app-pub-1063542820867439/7687563410"
    /// 배너 광고: 첫 화면 아래
    static let bannerAdUnitID = "ca-app-pub-1063542820867439/1545981849"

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
