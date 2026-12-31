import SwiftUI

/// 오늘의 퍼즐 결과를 그림 한 장으로. 카드는 모두 덮어 두어 아직 안 한 사람에게 답을 알려 주지 않는다.
struct ShareCard: View {
    static let size = CGSize(width: 360, height: 450)

    let number: Int
    let entry: DailyStore.Entry
    let streak: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("기억 포커")
                    .font(.system(size: 22, weight: .black, design: .serif))
                Spacer()
                Text("오늘의 퍼즐 #\(String(number))")
                    .font(.system(size: 14, weight: .semibold, design: .serif))
            }
            .foregroundStyle(Theme.ink)

            VStack(spacing: 2) {
                Rectangle().fill(Theme.ink).frame(height: 1.5)
                Rectangle().fill(Theme.ink.opacity(0.5)).frame(height: 0.75)
            }
            .padding(.top, 8)

            board
                .padding(.vertical, 20)

            Text(verbatim: DailyShare.resultLine(entry))
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(entry.perfect ? Theme.accent : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            if let best = entry.best {
                HandLadder(mine: entry.status == .played ? entry.category : nil, best: best)
                    .padding(.top, 14)
            }

            Spacer(minLength: 0)

            HStack {
                if streak > 0 {
                    Text("연속 \(streak)일").foregroundStyle(Theme.accent)
                }
                Spacer()
                Text("모두 같은 16장, 기회는 한 번").foregroundStyle(Theme.inkSoft)
            }
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
        }
        .padding(24)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Theme.paper)
        .overlay(Rectangle().strokeBorder(Theme.ink, lineWidth: 1.5).padding(9))
    }

    private var board: some View {
        VStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { _ in
                        CardBackView().frame(width: 34, height: 46)
                    }
                }
            }
        }
        .overlay {
            if entry.perfect {
                Text("완벽")
                    .font(.system(size: 34, weight: .black, design: .serif))
                    .foregroundStyle(Theme.paper)
                    .fixedSize()
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 8).fill(Theme.accent)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.paper.opacity(0.6), lineWidth: 1.5).padding(4))
                    )
                    .rotationEffect(.degrees(-8))
            }
        }
    }

    @MainActor
    static func image(number: Int) -> Image? {
        guard let entry = DailyStore.entry(for: number) else { return nil }
        let renderer = ImageRenderer(content: ShareCard(number: number, entry: entry,
                                                        streak: DailyStore.summary(today: number).streak))
        renderer.scale = 3   // 1080×1350
        renderer.isOpaque = true
        return renderer.uiImage.map(Image.init(uiImage:))
    }
}

/// 결과 그림을 보내는 버튼 (그림을 못 만들면 글로 보낸다)
struct DailyShareButton: View {
    let number: Int
    @State private var image: Image?

    var body: some View {
        Group {
            if let image {
                ShareLink(item: image, message: Text(verbatim: DailyShare.text(number: number)),
                          preview: SharePreview(Text("오늘의 퍼즐 #\(String(number))"), image: image)) { label }
            } else {
                ShareLink(item: DailyShare.text(number: number)) { label }
            }
        }
        .accessibilityIdentifier("daily-share")
        .onAppear { image = ShareCard.image(number: number) }
    }

    private var label: some View {
        Label("결과 공유", systemImage: "square.and.arrow.up")
    }
}
