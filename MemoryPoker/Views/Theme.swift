import SwiftUI

extension Theme {
    static func color(for seat: Seat) -> Color {
        seat == .first ? accent : sea
    }
}

/// 본문 버튼: 잉크 테두리의 플랫 버튼
struct InkButtonStyle: ButtonStyle {
    var filled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, weight: .semibold))
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .foregroundStyle(filled ? Theme.paper : Theme.ink)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(filled ? Theme.ink : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.ink, lineWidth: 1.5))
            )
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// 힌트 버튼: 금색 테두리의 작은 알약
struct HintButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.footnote, weight: .semibold))
            .padding(.vertical, 5)
            .padding(.horizontal, 10)
            .foregroundStyle(Theme.ink)
            .background(
                Capsule().strokeBorder(Theme.gold, lineWidth: 1.5)
            )
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// 켜고 끄기: 켜면 네모 칸에 붉은 도장이 찍힌다
struct StampToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
            Haptics.tap()
        } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(Theme.ink.opacity(0.45), lineWidth: 1.5)
                    .frame(width: 28, height: 28)
                    .overlay {
                        if configuration.isOn {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Theme.accent)
                                .overlay {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .black))
                                        .foregroundStyle(Theme.paper)
                                }
                                .frame(width: 25, height: 25)
                                .rotationEffect(.degrees(-5))
                                .transition(.scale(scale: 1.4).combined(with: .opacity))
                        }
                    }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .animation(.spring(duration: 0.2), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

extension View {
    /// iOS 26의 스크롤 가장자리 흐림(내용 위에 그림자처럼 깔린다)을 끈다. 종이 질감 화면이라 평평하게 둔다.
    @ViewBuilder
    func noScrollEdgeEffect() -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectHidden(true, for: .all)
        } else {
            self
        }
    }
}

/// 엔진 타입의 화면 표기 (엔진은 UI·현지화와 분리되어 있음)
extension BotLevel {
    var label: LocalizedStringKey {
        switch self {
        case .easy: return "쉬움"
        case .normal: return "보통"
        case .hard: return "어려움"
        }
    }
}

extension BotLevel {
    /// 문장 안에 넣을 이름
    var name: String {
        switch self {
        case .easy: return String(localized: "쉬움")
        case .normal: return String(localized: "보통")
        case .hard: return String(localized: "어려움")
        }
    }
}

extension HandCategory {
    var label: LocalizedStringKey {
        switch self {
        case .highCard: return "하이카드"
        case .onePair: return "원페어"
        case .twoPair: return "투페어"
        case .threeOfAKind: return "트리플"
        case .straight: return "스트레이트"
        case .flush: return "플러시"
        case .fullHouse: return "풀하우스"
        case .fourOfAKind: return "포카드"
        case .straightFlush: return "스트레이트 플러시"
        }
    }

    /// 공유 문구처럼 문자열이 필요한 곳에서 쓰는 이름
    var name: String {
        switch self {
        case .highCard: return String(localized: "하이카드")
        case .onePair: return String(localized: "원페어")
        case .twoPair: return String(localized: "투페어")
        case .threeOfAKind: return String(localized: "트리플")
        case .straight: return String(localized: "스트레이트")
        case .flush: return String(localized: "플러시")
        case .fullHouse: return String(localized: "풀하우스")
        case .fourOfAKind: return String(localized: "포카드")
        case .straightFlush: return String(localized: "스트레이트 플러시")
        }
    }
}

extension Suit {
    /// VoiceOver용 이름
    var spokenName: String {
        switch self {
        case .spades: return String(localized: "스페이드")
        case .hearts: return String(localized: "하트")
        case .diamonds: return String(localized: "다이아몬드")
        case .clubs: return String(localized: "클로버")
        }
    }

    /// 이모지가 아닌 글자 모양으로 그리도록 변형 선택자를 붙인 문양
    var glyph: String { symbol + "\u{FE0E}" }
}

extension Card {
    var spokenName: String { "\(suit.spokenName) \(rankLabel)" }
}
