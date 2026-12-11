import SwiftUI
import StoreKit

/// 광고 제거 구매·복원 한 장
struct StoreView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(PurchaseManager.self) private var purchases

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text("광고 제거")
                        .font(.system(.title2, design: .serif, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button("닫기") { dismiss() }
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                }
                .padding(.top, 28)

                VStack(alignment: .leading, spacing: 12) {
                    line("한 번 구매하면 첫 화면의 배너와 판 사이의 전면 광고가 사라집니다.")
                    line("힌트가 떨어졌을 때 '광고 보고 힌트'는 그대로 쓸 수 있습니다. 보고 싶을 때만 보는 광고입니다.")
                    line("같은 Apple 계정의 다른 기기에서는 '구매 복원'으로 다시 적용할 수 있습니다.")
                }

                if purchases.removeAdsPurchased {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("광고 제거가 적용되어 있습니다")
                    }
                    .font(.system(.body, weight: .semibold))
                    .foregroundStyle(Theme.sea)
                    .accessibilityIdentifier("store-purchased")
                } else {
                    Button {
                        Task { await purchases.purchaseRemoveAds() }
                    } label: {
                        if let product = purchases.removeAdsProduct {
                            Text("광고 제거 구매 · \(product.displayPrice)")
                        } else {
                            Text("상품 정보를 불러오는 중…")
                        }
                    }
                    .buttonStyle(InkButtonStyle(filled: true))
                    .disabled(purchases.removeAdsProduct == nil || purchases.isBusy)
                    .opacity(purchases.removeAdsProduct == nil || purchases.isBusy ? 0.35 : 1)
                    .accessibilityIdentifier("store-buy")
                }

                Button("구매 복원") {
                    Task { await purchases.restore() }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(purchases.isBusy)

                if let notice = purchases.notice {
                    Text(Self.message(for: notice))
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
            }
            .padding(.horizontal, 28)
        }
        .presentationDetents([.medium, .large])
        .task { await purchases.loadProducts() }
    }

    private func line(_ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("—")
                .foregroundStyle(Theme.accent)
                .font(.system(.body, weight: .bold))
            Text(text)
                .font(.system(.callout))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func message(for notice: PurchaseManager.Notice) -> LocalizedStringKey {
        switch notice {
        case .productsUnavailable: return "지금은 상품 정보를 불러올 수 없습니다. 잠시 뒤 다시 시도해 주세요."
        case .unverified: return "구매 영수증을 확인하지 못했습니다."
        case .pending: return "구매 승인을 기다리는 중입니다. 승인되면 자동으로 적용됩니다."
        case .purchaseFailed: return "구매하지 못했습니다. 다시 시도해 주세요."
        case .nothingToRestore: return "복원할 구매 내역이 없습니다."
        case .restoreFailed: return "복원하지 못했습니다. 다시 시도해 주세요."
        }
    }
}
