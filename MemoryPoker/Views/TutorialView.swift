import SwiftUI

/// 첫 판 튜토리얼을 보여 줄지
enum Tutorial {
    private static let doneKey = "tutorial.done"

    static var shouldShow: Bool {
        let defaults = UserDefaults.standard
        if defaults.integer(forKey: "uiTestSeed") > 0 { return defaults.bool(forKey: "uiTestTutorial") }
        return !defaults.bool(forKey: doneKey) && !hasPlayed
    }

    static func markDone() {
        UserDefaults.standard.set(true, forKey: doneKey)
    }

    /// 업데이트 전부터 하던 사람에게는 띄우지 않는다
    private static var hasPlayed: Bool {
        StageProgress.unlocked > 1 || Stats.practice.played > 0
            || BotLevel.allCases.contains { Stats.record(for: $0).total > 0 }
            || DailyStore.summary(today: DailyStore.todayNumber).played > 0
    }
}

/// 카드 3장으로 해 보는 연습 판. 시간 제한도 하트도 없다.
struct TutorialView: View {
    let onFinish: () -> Void

    private enum Step: Int { case memorize, pick, result }

    /// K 두 장 + 공유 카드의 K → 트리플
    private static let deal = Deal(
        board: [Card(rank: 13, suit: .spades), Card(rank: 4, suit: .diamonds), Card(rank: 13, suit: .hearts)],
        community: [Card(rank: 13, suit: .diamonds), Card(rank: 9, suit: .clubs), Card(rank: 2, suit: .spades)])
    private static let answer: Set<Int> = [0, 2]

    @State private var step = Step.memorize
    @State private var selection: [Int] = []

    private var isCorrect: Bool { Set(selection) == Self.answer }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    progress
                    Spacer()
                    Button("건너뛰기", action: onFinish)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("tutorial-skip")
                }

                VStack(spacing: 10) {
                    Group { title }
                        .font(.system(size: 26, weight: .bold, design: .serif))
                        .foregroundStyle(step == .result && isCorrect ? Theme.accent : Theme.ink)
                        .accessibilityIdentifier("tutorial-title")
                    Group { detail }
                        .font(.callout)
                        .foregroundStyle(Theme.inkSoft)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 130)

                community
                    .padding(.vertical, 12)

                BoardGridView(
                    cards: Self.deal.board,
                    isFaceUp: step != .pick,
                    tokens: Dictionary(uniqueKeysWithValues: selection.map { ($0, [Seat.first]) }),
                    dimmed: step == .result ? Set(0..<3).subtracting(Self.answer).subtracting(selection) : [],
                    starred: step == .result ? Self.answer : [],
                    isInteractive: step == .pick,
                    onTap: toggle
                )

                buttons
                    .frame(height: 116, alignment: .bottom)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .animation(.easeInOut(duration: 0.25), value: step)
    }

    /// 세 걸음 중 어디인지
    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(index <= step.rawValue ? Theme.accent : Theme.hairline)
                    .frame(width: 22, height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    private var title: Text {
        switch step {
        case .memorize: Text("카드 3장의 자리를 외우세요")
        case .pick: Text("K가 있던 두 자리를 고르세요")
        case .result: isCorrect ? Text("트리플 완성!") : Text("K는 별이 붙은 두 자리였어요")
        }
    }

    private var detail: Text {
        switch step {
        case .memorize: Text("곧 카드가 덮입니다. 연습이니 시간은 넉넉해요.")
        case .pick: Text("공유 카드에 K가 나왔습니다. 외워 둔 K 두 장을 더하면 같은 숫자 3장, 트리플입니다.")
        case .result: Text("고른 2장과 공유 카드 3장을 합친 5장이 내 조합입니다. 더 높은 조합을 만들수록 좋습니다.")
        }
    }

    private var community: some View {
        VStack(spacing: 6) {
            Text("공유 카드")
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Group {
                        if step == .memorize {
                            CardSlotView().accessibilityHidden(true)
                        } else {
                            CardFaceView(card: Self.deal.community[index])
                                .accessibilityElement()
                                .accessibilityLabel(Text(Self.deal.community[index].spokenName))
                        }
                    }
                    .frame(height: 78)
                }
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch step {
        case .memorize:
            Button("다 외웠어요") {
                step = .pick
                Haptics.move()
                Sounds.play(.flip)
            }
            .buttonStyle(InkButtonStyle(filled: true))
        case .pick:
            Button("선택 완료") {
                step = .result
                Sounds.play(.flip)
                Sounds.play(isCorrect ? .win : .lose, after: 0.25)
                isCorrect ? Haptics.success() : Haptics.failure()
            }
            .buttonStyle(InkButtonStyle(filled: true))
            .disabled(selection.count != 2)
            .opacity(selection.count == 2 ? 1 : 0.35)
        case .result:
            VStack(spacing: 8) {
                if !isCorrect {
                    Button("다시 해 보기") {
                        selection = []
                        step = .memorize
                        Haptics.move()
                        Sounds.play(.flip)
                    }
                    .buttonStyle(InkButtonStyle())
                }
                Button("게임 시작하기", action: onFinish)
                    .buttonStyle(InkButtonStyle(filled: true))
            }
        }
    }

    private func toggle(_ index: Int) {
        if let position = selection.firstIndex(of: index) {
            selection.remove(at: position)
        } else {
            if selection.count == 2 { selection.removeFirst() }
            selection.append(index)
        }
        Haptics.tap()
        Sounds.play(.place)
    }
}
