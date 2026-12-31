import SwiftUI
import WidgetKit

/// 지금 기록을 위젯이 볼 수 있게 저장하고 위젯을 다시 그린다
enum WidgetSync {
    static func update() {
        let summary = DailyStore.summary(today: DailyStore.todayNumber)
        let hearts = HeartStore.load()
        let snapshot = WidgetSnapshot(lastPuzzle: DailyStore.lastNumber, streak: summary.streak,
                                      heartCount: hearts.count, heartAnchor: hearts.refillAnchor,
                                      stage: StageProgress.unlocked)
        guard SharedStore.load() != snapshot else { return }
        SharedStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

#if DEBUG
/// UI 테스트용: 위젯 모양을 한 화면에 늘어놓는다 (-uiTestWidgets YES)
struct WidgetGallery: View {
    var body: some View {
        let now = Date()
        let number = DailyPuzzle.number(on: now)
        let fresh = WidgetSnapshot().moment(at: now)
        let done = WidgetSnapshot(lastPuzzle: number, streak: 12, heartCount: 2, heartAnchor: now, stage: 128).moment(at: now)
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    small(fresh)
                    small(done)
                }
                medium(fresh)
                medium(done)
                HStack(spacing: 14) {
                    LockRectangleView(moment: done).frame(width: 160, height: 72)
                    LockCircleView(moment: done).frame(width: 72, height: 72)
                    LockRectangleView(moment: fresh).frame(width: 110, height: 72)
                }
                .foregroundStyle(.white)
                .padding(8)
                .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
                HStack(spacing: 14) {
                    ShareCard(number: number, entry: sample(number, mine: .fullHouse, perfect: true), streak: 12)
                        .scaleEffect(0.5).frame(width: 180, height: 225)
                    ShareCard(number: number, entry: sample(number, mine: .onePair, perfect: false), streak: 1)
                        .scaleEffect(0.5).frame(width: 180, height: 225)
                }
                // 저장소가 실제로 쓰이고 읽히는지
                Text(verbatim: SharedStore.load().map { "saved:\($0.stage)" } ?? "saved:none")
                    .accessibilityIdentifier("widget-saved")
            }
            .padding(12)
        }
        .background(Color.gray.opacity(0.4))
        .onAppear { WidgetSync.update() }
    }

    private func sample(_ number: Int, mine: HandCategory, perfect: Bool) -> DailyStore.Entry {
        DailyStore.Entry(number: number, status: .played, category: mine, best: .fullHouse, perfect: perfect)
    }

    private func small(_ moment: WidgetSnapshot.Moment) -> some View {
        PuzzleWidgetView(moment: moment).padding(16).frame(width: 158, height: 158)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 22))
    }

    private func medium(_ moment: WidgetSnapshot.Moment) -> some View {
        PuzzleAndStageWidgetView(moment: moment).padding(16).frame(width: 338, height: 158)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 22))
    }
}
#endif
