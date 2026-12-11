import Foundation
import Observation
import SwiftUI
import UIKit
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

/// 광고 관리 (AdMob).
/// - 배너: 첫 화면 아래에만.
/// - 전면: 몇 판에 한 번, 결과를 보고 "한 판 더"를 누를 때만.
/// - 보상형: 힌트가 떨어졌을 때 사용자가 직접 고를 때만.
/// 카드를 외우거나 고르는 도중에는 어떤 광고도 띄우지 않는다.
@Observable
@MainActor
final class AdsManager: NSObject {
    /// 광고 제거 구매 여부 (PurchaseManager가 갱신). 전면·배너만 없애고 보상형은 남긴다.
    var adsRemoved = false {
        didSet { if adsRemoved { discardLoadedInterstitial() } }
    }

    /// UI 테스트·스크린샷(-uiTestSeed)에서는 광고와 추적 허용 팝업을 아예 쓰지 않는다.
    let isEnabled = UserDefaults.standard.integer(forKey: "uiTestSeed") == 0

    /// 광고 SDK가 시작되었는지 (배너를 올려도 되는 시점)
    private(set) var isStarted = false
    /// 보상형 광고가 로드되어 바로 보여줄 수 있는지
    private(set) var rewardedReady = false

    @ObservationIgnored private var roundsSinceLastAd = 0
    @ObservationIgnored private var lastAdShownAt: Date?
    @ObservationIgnored private var rewardedCompletion: ((Bool) -> Void)?
    @ObservationIgnored private var rewardEarned = false
    @ObservationIgnored private var rewardedRetryScheduled = false
    @ObservationIgnored private var interstitialRetryScheduled = false

    #if canImport(GoogleMobileAds)
    @ObservationIgnored private var interstitial: InterstitialAd?
    @ObservationIgnored private var rewarded: RewardedAd?
    #endif

    /// 배너를 보여도 되는가
    var showsBanner: Bool { isEnabled && isStarted && !adsRemoved }

    /// 앱 시작 후 1회 — 추적 허용(ATT)을 묻고 광고 SDK를 시작한다.
    /// 광고 제거 구매자도 보상형 광고(자발적 시청)는 쓸 수 있으므로 SDK는 항상 시작한다.
    func startAfterTrackingPrompt() {
        guard isEnabled, !isStarted else { return }
        #if canImport(AppTrackingTransparency)
        ATTrackingManager.requestTrackingAuthorization { [weak self] _ in
            // 허용/거부와 무관하게 SDK는 시작한다 (거부하면 맞춤형이 아닌 광고)
            Task { @MainActor in self?.startSDK() }
        }
        #else
        startSDK()
        #endif
    }

    private func startSDK() {
        guard !isStarted else { return }
        #if canImport(GoogleMobileAds)
        MobileAds.shared.start(completionHandler: nil)
        isStarted = true
        loadInterstitial()
        loadRewarded()
        #endif
    }

    // MARK: - 보상형

    /// 보상형 광고 표시 — 끝까지 봐서 보상을 얻으면 completion(true), 중간에 닫거나 실패하면 false
    func showRewarded(completion: @escaping (Bool) -> Void) {
        #if canImport(GoogleMobileAds)
        guard let ad = rewarded, let viewController = Self.topViewController() else {
            completion(false)
            loadRewarded()
            return
        }
        rewarded = nil
        rewardedReady = false
        rewardedCompletion = completion
        rewardEarned = false
        ad.present(from: viewController) { [weak self] in
            Task { @MainActor in self?.rewardEarned = true }
        }
        #else
        completion(false)
        #endif
    }

    // MARK: - 전면

    /// 한 판이 끝날 때마다 호출 (빈도 계산용)
    func roundDidEnd() {
        roundsSinceLastAd += 1
    }

    /// "한 판 더"를 누를 때 호출 — 빈도 조건을 만족하면 전면 광고를 띄운다.
    func maybeShowInterstitial() {
        guard isEnabled, isStarted, !adsRemoved else { return }
        guard roundsSinceLastAd >= MonetizationConfig.roundsPerInterstitial else { return }
        if let last = lastAdShownAt,
           Date().timeIntervalSince(last) < MonetizationConfig.minSecondsBetweenAds { return }

        #if canImport(GoogleMobileAds)
        guard let ad = interstitial, let viewController = Self.topViewController() else {
            loadInterstitial()
            return
        }
        roundsSinceLastAd = 0
        lastAdShownAt = Date()
        interstitial = nil
        ad.present(from: viewController)
        #endif
    }

    private func discardLoadedInterstitial() {
        #if canImport(GoogleMobileAds)
        interstitial = nil
        #endif
    }

    #if canImport(GoogleMobileAds)
    private func loadInterstitial() {
        guard !adsRemoved, interstitial == nil else { return }
        InterstitialAd.load(with: MonetizationConfig.interstitialAdUnitID,
                            request: Request()) { [weak self] ad, _ in
            Task { @MainActor in
                guard let self else { return }
                if let ad {
                    ad.fullScreenContentDelegate = self
                    self.interstitial = ad
                } else {
                    self.scheduleRetry(rewarded: false)
                }
            }
        }
    }

    private func loadRewarded() {
        guard rewarded == nil else { return }
        RewardedAd.load(with: MonetizationConfig.rewardedAdUnitID,
                        request: Request()) { [weak self] ad, _ in
            Task { @MainActor in
                guard let self else { return }
                if let ad {
                    ad.fullScreenContentDelegate = self
                    self.rewarded = ad
                    self.rewardedReady = true
                } else {
                    // 로드 실패(광고 재고 없음 등) — 잠시 후 재시도
                    self.scheduleRetry(rewarded: true)
                }
            }
        }
    }

    private func scheduleRetry(rewarded isRewarded: Bool) {
        if isRewarded {
            guard !rewardedRetryScheduled else { return }
            rewardedRetryScheduled = true
        } else {
            guard !interstitialRetryScheduled else { return }
            interstitialRetryScheduled = true
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            guard let self else { return }
            if isRewarded {
                self.rewardedRetryScheduled = false
                self.loadRewarded()
            } else {
                self.interstitialRetryScheduled = false
                self.loadInterstitial()
            }
        }
    }
    #endif

    static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard let root = scene?.keyWindow?.rootViewController else { return nil }
        var top = root
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
}

#if canImport(GoogleMobileAds)
extension AdsManager: FullScreenContentDelegate {
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        if ad is RewardedAd {
            let completion = rewardedCompletion
            rewardedCompletion = nil
            completion?(rewardEarned)
            loadRewarded()
        } else {
            loadInterstitial() // 다음 광고 미리 로드
        }
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        if ad is RewardedAd {
            let completion = rewardedCompletion
            rewardedCompletion = nil
            completion?(false)
            loadRewarded()
        } else {
            loadInterstitial()
        }
    }
}

/// 320×50 배너
struct BannerAdView: UIViewRepresentable {
    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = MonetizationConfig.bannerAdUnitID
        banner.rootViewController = AdsManager.topViewController()
        banner.load(Request())
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {}
}
#endif

/// 첫 화면 아래의 배너 자리. 광고 제거를 샀거나 광고를 쓸 수 없으면 아무것도 차지하지 않는다.
struct BannerSlot: View {
    @Environment(AdsManager.self) private var ads

    var body: some View {
        #if canImport(GoogleMobileAds)
        if ads.showsBanner {
            BannerAdView()
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(Theme.paper)
        }
        #endif
    }
}
