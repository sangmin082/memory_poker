import SwiftUI

/// 위젯 화면. 앱에도 들어 있어서 UI 테스트가 모양을 찍어 볼 수 있다.

/// 홈 화면 작은 위젯: 오늘의 퍼즐과 연속 기록
struct PuzzleWidgetView: View {
    let moment: WidgetSnapshot.Moment

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("오늘의 퍼즐")
                .font(.system(size: 17, weight: .bold, design: .serif))
                .foregroundStyle(Theme.ink)
            Text(verbatim: "#\(moment.puzzle)")
                .font(.system(size: 12, design: .serif).monospacedDigit())
                .foregroundStyle(Theme.inkSoft)

            Spacer(minLength: 6)

            if moment.isDone {
                WidgetStamp()
            } else {
                WidgetCards()
            }

            Spacer(minLength: 6)

            Group {
                if moment.streak > 0 {
                    Text("연속 \(moment.streak)일").foregroundStyle(Theme.accent)
                } else {
                    Text("모두 같은 16장").foregroundStyle(Theme.inkSoft)
                }
            }
            .font(.system(size: 13, weight: .semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// 홈 화면 중간 위젯: 퍼즐 + 단계와 하트
struct PuzzleAndStageWidgetView: View {
    let moment: WidgetSnapshot.Moment

    var body: some View {
        HStack(spacing: 16) {
            PuzzleWidgetView(moment: moment)
            Rectangle().fill(Theme.hairline).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                Text("단계 도전")
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.ink)
                Text("다음 도전")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 6)
                Text(verbatim: "\(moment.stage)")
                    .font(.system(size: 42, weight: .black, design: .serif).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 6)
                HStack(spacing: 3) {
                    ForEach(0..<Hearts.maximum, id: \.self) { index in
                        Image(systemName: index < moment.hearts ? "heart.fill" : "heart")
                            .foregroundStyle(index < moment.hearts ? Theme.accent : Theme.inkSoft)
                    }
                }
                .font(.system(size: 13))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("하트 \(moment.hearts)개"))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// 잠금 화면 네모 위젯
struct LockRectangleView: View {
    let moment: WidgetSnapshot.Moment

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("오늘의 퍼즐").font(.headline)
            if moment.isDone {
                Label("완료", systemImage: "checkmark.seal.fill")
            } else {
                Label("아직 안 했어요", systemImage: "suit.spade")
            }
            if moment.streak > 0 { Text("연속 \(moment.streak)일") }
        }
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 잠금 화면 둥근 위젯: 연속 일수
struct LockCircleView: View {
    let moment: WidgetSnapshot.Moment

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: moment.isDone ? "checkmark.seal.fill" : "suit.spade.fill")
                .font(.system(size: 13))
            Text(verbatim: "\(moment.streak)")
                .font(.system(size: 22, weight: .bold, design: .serif).monospacedDigit())
                .minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("연속 \(moment.streak)일"))
    }
}

/// 오늘 퍼즐을 마친 날의 붉은 도장
private struct WidgetStamp: View {
    var body: some View {
        Text("완료")
            .font(.system(size: 21, weight: .black, design: .serif))
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 6).fill(Theme.accent)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.paper.opacity(0.6), lineWidth: 1).padding(3))
            )
            .rotationEffect(.degrees(-5))
    }
}

/// 아직 안 한 날의 덮인 카드 네 장
private struct WidgetCards: View {
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Theme.ink)
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Theme.paper.opacity(0.45), lineWidth: 1).padding(3))
                    .aspectRatio(0.72, contentMode: .fit)
            }
        }
        .frame(maxHeight: 42)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("아직 안 했어요"))
    }
}
