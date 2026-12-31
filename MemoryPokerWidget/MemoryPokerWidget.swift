import SwiftUI
import WidgetKit

@main
struct MemoryPokerWidgets: WidgetBundle {
    var body: some Widget {
        PuzzleWidget()
    }
}

struct PuzzleEntry: TimelineEntry {
    let date: Date
    let moment: WidgetSnapshot.Moment
}

/// 앱이 저장해 둔 기록으로 시각마다 보일 내용을 미리 만든다. 네트워크는 쓰지 않는다.
struct PuzzleProvider: TimelineProvider {
    func placeholder(in context: Context) -> PuzzleEntry {
        entry(WidgetSnapshot(), at: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (PuzzleEntry) -> Void) {
        let now = Date()
        // 위젯 고르는 화면에서는 기록이 있는 모습을 보여 준다
        let sample = WidgetSnapshot(lastPuzzle: DailyPuzzle.number(on: now), streak: 7, stage: 24)
        completion(entry(context.isPreview ? sample : SharedStore.load() ?? WidgetSnapshot(), at: now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PuzzleEntry>) -> Void) {
        let snapshot = SharedStore.load() ?? WidgetSnapshot()
        let entries = snapshot.refreshDates(from: Date()).map { entry(snapshot, at: $0) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(_ snapshot: WidgetSnapshot, at date: Date) -> PuzzleEntry {
        PuzzleEntry(date: date, moment: snapshot.moment(at: date))
    }
}

struct PuzzleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PuzzleWidget", provider: PuzzleProvider()) { entry in
            PuzzleWidgetContent(moment: entry.moment)
        }
        .configurationDisplayName("오늘의 퍼즐")
        .description("오늘 퍼즐을 했는지, 며칠째 이어 가고 있는지 보여 줍니다.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

private struct PuzzleWidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let moment: WidgetSnapshot.Moment

    var body: some View {
        Group {
            switch family {
            case .systemMedium: PuzzleAndStageWidgetView(moment: moment)
            case .accessoryRectangular: LockRectangleView(moment: moment)
            case .accessoryCircular: LockCircleView(moment: moment)
            case .accessoryInline: Label("연속 \(moment.streak)일", systemImage: moment.isDone ? "checkmark.seal.fill" : "suit.spade")
            default: PuzzleWidgetView(moment: moment)
            }
        }
        .containerBackground(for: .widget) { Theme.paper }
        .widgetURL(URL(string: "memorypoker://play"))
    }
}
