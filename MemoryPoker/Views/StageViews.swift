import SwiftUI

/// 단계 화면에서 결과 뒤에 고르는 것
enum StageAction {
    case next, retry
}

/// ★★☆ 같은 별 표시
enum StarText {
    static func of(_ stars: Int) -> String {
        String(repeating: "★", count: max(0, min(3, stars))) + String(repeating: "☆", count: 3 - max(0, min(3, stars)))
    }
}

/// 하트 — 기기에 저장. 실패하면 1개를 잃고 20분마다 1개씩 찬다.
enum HeartStore {
    private static let countKey = "hearts.count"
    private static let anchorKey = "hearts.anchor"
    private static var seeded = false

    static func load(now: Date = Date()) -> Hearts {
        let defaults = UserDefaults.standard
        if !seeded {
            seeded = true
            // UI 테스트는 -uiTestHearts로 시작 하트를 정한다 (실행할 때 한 번만)
            if defaults.integer(forKey: "uiTestSeed") > 0, defaults.object(forKey: "uiTestHearts") != nil {
                save(Hearts(count: defaults.integer(forKey: "uiTestHearts"), refillAnchor: now))
            }
        }
        guard defaults.object(forKey: countKey) != nil else { return Hearts() }
        let anchor = (defaults.object(forKey: anchorKey) as? Double).map(Date.init(timeIntervalSince1970:))
        return Hearts(count: defaults.integer(forKey: countKey), refillAnchor: anchor).refreshed(now: now)
    }

    static func save(_ hearts: Hearts) {
        let defaults = UserDefaults.standard
        defaults.set(hearts.count, forKey: countKey)
        if let anchor = hearts.refillAnchor {
            defaults.set(anchor.timeIntervalSince1970, forKey: anchorKey)
        } else {
            defaults.removeObject(forKey: anchorKey)
        }
    }

    static func consume() {
        var hearts = load()
        hearts.consume(now: Date())
        save(hearts)
    }

    static func add() {
        var hearts = load()
        hearts.add(now: Date())
        save(hearts)
    }
}

/// 단계 진행 — 열린 단계, 단계별 별, 진행 중인 판(도중에 나가면 하트를 잃는다)
enum StageProgress {
    private static let unlockedKey = "stage.unlocked"
    private static let inProgressKey = "stage.inProgress"
    private static var defaults: UserDefaults { .standard }

    /// 지금 할 수 있는 가장 높은 단계 (UI 테스트는 -uiTestStageUnlocked로 더 열 수 있다)
    static var unlocked: Int {
        min(StageCatalog.count, max(1, defaults.integer(forKey: unlockedKey), defaults.integer(forKey: "uiTestStageUnlocked")))
    }

    static func stars(_ number: Int) -> Int {
        defaults.integer(forKey: "stage.stars.\(number)")
    }

    static var totalStars: Int {
        (1...StageCatalog.count).reduce(0) { $0 + stars($1) }
    }

    /// 카드를 공개하는 순간 부른다
    static func beginAttempt(_ number: Int) {
        defaults.set(number, forKey: inProgressKey)
    }

    static func finishAttempt(_ number: Int, outcome: StageOutcome) {
        defaults.removeObject(forKey: inProgressKey)
        guard outcome.cleared else {
            HeartStore.consume()
            return
        }
        if outcome.stars > stars(number) {
            defaults.set(outcome.stars, forKey: "stage.stars.\(number)")
        }
        let next = min(StageCatalog.count, number + 1)
        if next > defaults.integer(forKey: unlockedKey) {
            defaults.set(next, forKey: unlockedKey)
        }
    }

    /// 카드를 공개한 뒤 끝내지 않고 나간 판이 있으면 실패로 치고 하트를 하나 뺀다
    @discardableResult
    static func resolveAbandoned() -> Bool {
        guard defaults.integer(forKey: inProgressKey) > 0 else { return false }
        defaults.removeObject(forKey: inProgressKey)
        HeartStore.consume()
        return true
    }
}

/// 하트 다섯 칸
struct HeartBar: View {
    let count: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<Hearts.maximum, id: \.self) { index in
                Image(systemName: index < count ? "heart.fill" : "heart")
                    .foregroundStyle(index < count ? Theme.accent : Theme.inkSoft.opacity(0.6))
            }
        }
        .font(.system(size: 15))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("하트 \(count)개"))
        .accessibilityIdentifier("hearts")
    }
}

/// 단계 지도: 60단계를 10개씩 묶어 보여 준다
struct StageMapView: View {
    @Environment(AdsManager.self) private var ads
    @State private var hearts = HeartStore.load()
    @State private var unlocked = StageProgress.unlocked
    @State private var totalStars = StageProgress.totalStars
    @State private var lostHeartForLeaving = false
    private let freeHeart = UserDefaults.standard.bool(forKey: "uiTestFreeHeart")

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                        .padding(.top, 12)

                    ForEach(0..<(StageCatalog.count / 10), id: \.self) { chapter in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(verbatim: "\(chapter * 10 + 1)–\(chapter * 10 + 10)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.inkSoft)
                            LazyVGrid(columns: columns, spacing: 8) {
                                ForEach((chapter * 10 + 1)...(chapter * 10 + 10), id: \.self) { number in
                                    cell(number)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
            }
            .noScrollEdgeEffect()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.paper, for: .navigationBar)
        .onAppear {
            if StageProgress.resolveAbandoned() { lostHeartForLeaving = true }
            refresh()
        }
    }

    private func refresh() {
        hearts = HeartStore.load()
        unlocked = StageProgress.unlocked
        totalStars = StageProgress.totalStars
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("단계 도전")
                    .font(.system(size: 30, weight: .black, design: .serif))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(verbatim: "★ \(totalStars)/\(StageCatalog.count * 3)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.inkSoft)
            }

            HStack(spacing: 10) {
                HeartBar(count: hearts.count)
                if !hearts.isFull {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let current = HeartStore.load(now: context.date)
                        if let next = current.nextRefill(now: context.date) {
                            let left = max(0, Int(next.timeIntervalSince(context.date)))
                            Text("다음 하트 \(String(format: "%d:%02d", left / 60, left % 60))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.inkSoft)
                                .onChange(of: current.count) { _, _ in refresh() }
                        }
                    }
                }
                Spacer()
                if !hearts.isFull {
                    let ready = freeHeart || ads.rewardedReady
                    Button {
                        if freeHeart {
                            HeartStore.add()
                            refresh()
                        } else {
                            ads.showRewarded { earned in
                                if earned { HeartStore.add() }
                                refresh()
                            }
                        }
                    } label: {
                        Label("광고 보고 +1", systemImage: "heart.fill")
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .buttonStyle(HintButtonStyle())
                    .disabled(!ready)
                    .opacity(ready ? 1 : 0.45)
                    .accessibilityIdentifier("heart-ad")
                }
            }

            Text("실패하거나 도중에 나가면 하트를 1개 잃습니다. 하트는 20분마다 1개씩 찹니다.")
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)

            if lostHeartForLeaving {
                Text("도중에 나가서 하트 1개를 잃었습니다.")
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("lost-heart")
            }
        }
    }

    @ViewBuilder
    private func cell(_ number: Int) -> some View {
        let stage = StageCatalog.stage(number)
        let isLocked = number > unlocked
        let stars = StageProgress.stars(number)
        let isCurrent = number == unlocked && stars == 0

        NavigationLink {
            StagePlayView(number: number)
        } label: {
            VStack(spacing: 3) {
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.inkSoft.opacity(0.6))
                        .frame(height: 22)
                } else {
                    Text(verbatim: "\(number)")
                        .font(.system(size: 19, weight: .bold, design: .serif).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .frame(height: 22)
                }
                if stage.isBoss {
                    Text("보스")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isLocked ? Theme.inkSoft.opacity(0.6) : Theme.accent)
                } else {
                    Text(verbatim: stars > 0 ? StarText.of(stars) : " ")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.gold)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isLocked ? Color.clear : Theme.cardFace)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(isCurrent ? Theme.ink : Theme.hairline, lineWidth: isCurrent ? 1.5 : 1)
            )
        }
        .disabled(isLocked)
        .accessibilityIdentifier("stage-\(number)")
    }
}

/// 한 단계를 플레이하는 화면. '다음 단계'와 '다시 하기'는 같은 화면에서 새 판으로 바꾼다.
struct StagePlayView: View {
    @State private var number: Int
    @State private var attempt = 0

    init(number: Int) {
        _number = State(initialValue: number)
    }

    var body: some View {
        GameScreen(mode: .stage(number)) { action in
            switch action {
            case .next: number = min(StageCatalog.count, number + 1)
            case .retry: break
            }
            attempt += 1
        }
        .id("\(number)-\(attempt)")
    }
}
