import SwiftUI

/// 앱 밖으로 나가는 링크
enum AppLinks {
    static let appStore = "https://apps.apple.com/app/id6837030272"
}

/// 오늘의 퍼즐 기록 — 기기에 저장. 마지막으로 한 퍼즐 하나와 누적 숫자만 남긴다.
enum DailyStore {
    enum Status: String {
        /// 카드를 공개한 뒤 끝내지 않고 나감 (다시 할 수 없다)
        case abandoned
        case played
        /// 카드가 공개된 동안 화면을 캡처함
        case forfeit
    }

    struct Entry: Equatable {
        let number: Int
        let status: Status
        let category: HandCategory?
        let best: HandCategory?
        let perfect: Bool
    }

    struct Summary: Equatable {
        let played: Int
        let streak: Int
        let maxStreak: Int
        let perfect: Int
    }

    private static var defaults: UserDefaults { .standard }

    private enum Key {
        static let number = "daily.lastNumber"
        static let status = "daily.lastStatus"
        static let category = "daily.lastCategory"
        static let best = "daily.lastBest"
        static let perfect = "daily.lastPerfect"
        static let played = "daily.played"
        static let streak = "daily.streak"
        static let maxStreak = "daily.maxStreak"
        static let perfectCount = "daily.perfectCount"
    }

    static func entry(for number: Int) -> Entry? {
        guard defaults.integer(forKey: Key.number) == number,
              let status = Status(rawValue: defaults.string(forKey: Key.status) ?? "") else { return nil }
        let category = defaults.object(forKey: Key.category) as? Int
        let best = defaults.object(forKey: Key.best) as? Int
        return Entry(number: number, status: status,
                     category: category.flatMap(HandCategory.init(rawValue:)),
                     best: best.flatMap(HandCategory.init(rawValue:)),
                     perfect: defaults.bool(forKey: Key.perfect))
    }

    /// 마지막으로 한 퍼즐 번호 (없으면 0)
    static var lastNumber: Int { defaults.integer(forKey: Key.number) }

    /// 이 퍼즐을 이미 시작했는가 (시작했으면 다시 할 수 없다)
    static func hasStarted(_ number: Int) -> Bool {
        entry(for: number) != nil
    }

    /// 카드를 공개하는 순간 부른다. 도중에 나가도 그날 퍼즐은 쓴 것으로 친다.
    static func markStarted(_ number: Int) {
        let last = defaults.integer(forKey: Key.number)
        guard last != number else { return }
        let streak = last == number - 1 ? defaults.integer(forKey: Key.streak) + 1 : 1
        defaults.set(number, forKey: Key.number)
        defaults.set(Status.abandoned.rawValue, forKey: Key.status)
        defaults.removeObject(forKey: Key.category)
        defaults.removeObject(forKey: Key.best)
        defaults.set(false, forKey: Key.perfect)
        defaults.set(defaults.integer(forKey: Key.played) + 1, forKey: Key.played)
        defaults.set(streak, forKey: Key.streak)
        defaults.set(max(streak, defaults.integer(forKey: Key.maxStreak)), forKey: Key.maxStreak)
    }

    static func finish(_ number: Int, result: RoundResult) {
        guard defaults.integer(forKey: Key.number) == number,
              defaults.string(forKey: Key.status) == Status.abandoned.rawValue else { return }
        defaults.set(result.bestValue.category.rawValue, forKey: Key.best)
        if result.forfeitedBy != nil {
            defaults.set(Status.forfeit.rawValue, forKey: Key.status)
            return
        }
        defaults.set(Status.played.rawValue, forKey: Key.status)
        if let mine = result.values[.first] {
            defaults.set(mine.category.rawValue, forKey: Key.category)
        }
        defaults.set(result.isPerfect, forKey: Key.perfect)
        if result.isPerfect {
            defaults.set(defaults.integer(forKey: Key.perfectCount) + 1, forKey: Key.perfectCount)
        }
    }

    /// 누적 기록. 연속 기록은 어제나 오늘 했을 때만 이어진다.
    static func summary(today: Int) -> Summary {
        let last = defaults.integer(forKey: Key.number)
        let alive = last == today || last == today - 1
        return Summary(played: defaults.integer(forKey: Key.played),
                       streak: alive ? defaults.integer(forKey: Key.streak) : 0,
                       maxStreak: defaults.integer(forKey: Key.maxStreak),
                       perfect: defaults.integer(forKey: Key.perfectCount))
    }

    /// 오늘의 퍼즐 번호 (UI 테스트는 -uiTestDailyNumber로 정한다)
    static var todayNumber: Int {
        let override = defaults.integer(forKey: "uiTestDailyNumber")
        return override > 0 ? override : DailyPuzzle.number(on: Date())
    }
}

/// 공유할 결과 문구. 카드는 밝히지 않는다(아직 안 한 사람을 위해).
enum DailyShare {
    static func resultLine(_ entry: DailyStore.Entry) -> String {
        switch entry.status {
        case .abandoned:
            return String(localized: "끝까지 하지 못함")
        case .forfeit:
            return String(localized: "암기 위반")
        case .played:
            guard let mine = entry.category else { return "" }
            if entry.perfect {
                return String(localized: "\(mine.name) ★ 최고의 조합")
            }
            return String(localized: "\(mine.name) · 최고는 \(entry.best?.name ?? "")")
        }
    }

    /// 족보 사다리: 최고 조합까지의 칸 중 내가 오른 만큼 초록
    static func ladder(_ entry: DailyStore.Entry) -> String {
        guard entry.status == .played, let mine = entry.category, let best = entry.best else {
            return entry.best.map { String(repeating: "⬜", count: $0.rawValue + 1) } ?? ""
        }
        return (0...best.rawValue).map { $0 <= mine.rawValue ? "🟩" : "⬜" }.joined()
    }

    static func text(number: Int) -> String {
        guard let entry = DailyStore.entry(for: number) else { return AppLinks.appStore }
        let streak = DailyStore.summary(today: number).streak
        return [
            // 번호는 쉼표 없이 (#1,000이 아니라 #1000)
            String(localized: "기억 포커 · 오늘의 퍼즐 #\(String(number))"),
            resultLine(entry),
            ladder(entry),
            String(localized: "🔥 연속 \(streak)일"),
            AppLinks.appStore,
        ].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// 오늘의 퍼즐 입구: 아직 안 했으면 게임, 이미 했으면 기록 화면.
/// 들어오는 순간에 한 번만 정한다(게임 도중에 기록 화면으로 바뀌지 않게).
struct DailyEntryView: View {
    let number: Int
    @State private var alreadyStarted: Bool?

    var body: some View {
        Group {
            switch alreadyStarted {
            case true?:
                DailyResultView(number: number)
            case false?:
                GameScreen(mode: .daily(number))
            case nil:
                Theme.paper.ignoresSafeArea()
            }
        }
        .onAppear {
            if alreadyStarted == nil { alreadyStarted = DailyStore.hasStarted(number) }
        }
        .hidesTabBar()
    }
}

/// 오늘 퍼즐의 결과와 누적 기록
struct DailyResultView: View {
    let number: Int

    var body: some View {
        let entry = DailyStore.entry(for: number)
        let summary = DailyStore.summary(today: number)

        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("오늘의 퍼즐 #\(String(number))")
                            .font(.system(size: 30, weight: .black, design: .serif))
                            .foregroundStyle(Theme.ink)
                        Text("하루 한 번 · 모두 같은 16장")
                            .font(.caption)
                            .foregroundStyle(Theme.inkSoft)
                    }
                    .padding(.top, 12)

                    if let entry {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(verbatim: DailyShare.resultLine(entry))
                                .font(.system(.title3, design: .serif, weight: .bold))
                                .foregroundStyle(entry.perfect ? Theme.accent : Theme.ink)
                                .accessibilityIdentifier("daily-result")
                            if let best = entry.best {
                                HandLadder(mine: entry.status == .played ? entry.category : nil, best: best)
                                    .padding(.top, 4)
                            }
                        }
                    }

                    Rectangle().fill(Theme.hairline).frame(height: 1)

                    HStack(alignment: .top, spacing: 0) {
                        stat(value: summary.played, label: "참여")
                        stat(value: summary.streak, label: "연속")
                            .accessibilityIdentifier("daily-streak")
                        stat(value: summary.maxStreak, label: "최장 연속")
                        stat(value: summary.perfect, label: "최고의 조합")
                    }

                    Rectangle().fill(Theme.hairline).frame(height: 1)

                    DailyShareButton(number: number)
                        .buttonStyle(InkButtonStyle(filled: true))

                    ShareLink(item: DailyShare.text(number: number)) {
                        Text("글로만 보내기")
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .accessibilityIdentifier("daily-share-text")

                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let left = max(0, Int(DailyPuzzle.nextStart(after: context.date).timeIntervalSince(context.date)))
                        Text("다음 퍼즐까지 \(String(format: "%02d:%02d:%02d", left / 3600, left / 60 % 60, left % 60))")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Theme.inkSoft)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 28)
            }
            .noScrollEdgeEffect()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.paper, for: .navigationBar)
    }

    private func stat(value: Int, label: LocalizedStringKey) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: "\(value)")
                .font(.system(size: 26, weight: .bold, design: .serif).monospacedDigit())
                .foregroundStyle(Theme.ink)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// 족보 사다리: 하이카드부터 이 판의 최고 조합까지 한 칸씩. 내가 오른 만큼 채운다(공유 문구의 🟩와 같은 뜻).
struct HandLadder: View {
    let mine: HandCategory?
    let best: HandCategory

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 3) {
                ForEach(0...best.rawValue, id: \.self) { level in
                    Rectangle()
                        .fill(fill(level))
                        .frame(height: 8)
                }
            }
            HStack {
                Text(HandCategory.highCard.label)
                Spacer()
                if best != .highCard {
                    Text(best.label)
                }
            }
            .font(.caption2)
            .foregroundStyle(Theme.inkSoft)
        }
        .accessibilityHidden(true)
    }

    private func fill(_ level: Int) -> Color {
        guard let mine, level <= mine.rawValue else { return Theme.hairline }
        return mine == best ? Theme.accent : Theme.ink
    }
}

/// 별점 요청: 기분 좋은 순간이 몇 번 쌓이면 버전마다 한 번 iOS 별점 창을 띄운다.
enum ReviewPrompt {
    private static let momentsKey = "review.goodMoments"
    private static let askedKey = "review.askedVersion"
    static let momentsBeforeAsking = 3

    /// 좋은 순간을 하나 더하고, 지금 물어봐도 되면 true
    static func noteGoodMoment() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.integer(forKey: "uiTestSeed") == 0 else { return false }
        let moments = defaults.integer(forKey: momentsKey) + 1
        defaults.set(moments, forKey: momentsKey)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard moments >= momentsBeforeAsking, defaults.string(forKey: askedKey) != version else { return false }
        defaults.set(version, forKey: askedKey)
        return true
    }
}
