import SwiftUI

/// 앱 전역 팔레트 — 페이퍼 & 잉크, 버밀리언 악센트.
/// 다크모드 분기 없이 하나의 톤으로 고정한 보드게임 룩.
enum Theme {
    static let paper = Color(red: 0.957, green: 0.945, blue: 0.902)     // 배경
    static let ink = Color(red: 0.106, green: 0.118, blue: 0.149)       // 본문 / 검은 문양 / 카드 뒷면
    static let inkSoft = Color(red: 0.106, green: 0.118, blue: 0.149).opacity(0.55)
    static let accent = Color(red: 0.776, green: 0.263, blue: 0.169)    // 버밀리언: 붉은 문양 · 내 말
    static let hairline = Color(red: 0.106, green: 0.118, blue: 0.149).opacity(0.18)
    static let sea = Color(red: 0.180, green: 0.400, blue: 0.443)       // 상대 말
    static let gold = Color(red: 0.80, green: 0.62, blue: 0.20)         // 최고의 조합 표시
    static let cardFace = Color(red: 0.996, green: 0.990, blue: 0.972)  // 카드 앞면

    static func color(for suit: Suit) -> Color {
        suit.isRed ? accent : ink
    }
}
