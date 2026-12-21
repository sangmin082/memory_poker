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

/// 단계 지도: 맨 아래 '출발'에서 위의 '정상'까지 구불구불한 길을 따라 오른다.
/// 카드 수가 바뀌는 곳마다 관문(제1관…제6관)이 있고, 깬 단계에는 붉은 도장이 찍힌다.
struct StageMapView: View {
    @Environment(AdsManager.self) private var ads
    @State private var hearts = HeartStore.load()
    @State private var unlocked = StageProgress.unlocked
    @State private var totalStars = StageProgress.totalStars
    @State private var lostHeartForLeaving = false
    private let freeHeart = UserDefaults.standard.bool(forKey: "uiTestFreeHeart")

    var body: some View {
        ScrollViewReader { proxy in
            // 스크롤을 위아래로 뒤집어 둔다: 처음 자리가 곧 맨 아래 '출발'이 된다
            // (첫 탭으로 앱이 뜰 때도 레이아웃을 기다리지 않고 아래에서 시작한다)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    MapSummit()
                    ForEach((0..<StageCatalog.tiers.count).reversed(), id: \.self) { tier in
                        ForEach(StageCatalog.stages(inTier: tier).reversed(), id: \.self) { number in
                            MapStageRow(number: number, unlocked: unlocked)
                                .id(MapLayout.anchor(number))
                        }
                        MapTierGate(tier: tier, unlocked: unlocked)
                    }
                    MapStart()
                }
                .padding(.horizontal, 20)
                .scaleEffect(x: 1, y: -1)
            }
            .scaleEffect(x: 1, y: -1)
            .noScrollEdgeEffect()
            .background(Theme.paper.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .onAppear {
                if StageProgress.resolveAbandoned() { lostHeartForLeaving = true }
                refresh()
                // 지금 도전할 단계로 바로 간다
                // (관 번호 0~5와 겹치지 않도록 단계에는 따로 이름을 붙여 둔다)
                // 화면 배치가 끝나기 전일 수 있어 몇 번 나눠 맞춘다
                let target = MapLayout.anchor(unlocked)
                for delay in [0.0, 0.15, 0.4] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        proxy.scrollTo(target, anchor: .center)
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.paper, for: .navigationBar)
    }

    private func refresh() {
        hearts = HeartStore.load()
        unlocked = StageProgress.unlocked
        totalStars = StageProgress.totalStars
    }

    /// 위에 고정되는 머리: 제목, 하트, 다음 하트까지 남은 시간
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("단계 도전")
                    .font(.system(size: 26, weight: .black, design: .serif))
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

            if lostHeartForLeaving {
                Text("도중에 나가서 하트 1개를 잃었습니다.")
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("lost-heart")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(
            Theme.paper
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
                .ignoresSafeArea(edges: .top)
        )
    }
}

// MARK: - 지도 그리기

private enum MapLayout {
    static let rowHeight: CGFloat = 78
    static let gateHeight: CGFloat = 118
    static let summitHeight: CGFloat = 96
    static let startHeight: CGFloat = 80

    /// 길 위의 가로 위치 (0…1). 관의 첫 단계와 보스는 가운데, 나머지는 굽이친다.
    static func x(_ number: Int) -> CGFloat {
        let position = (number - 1) % StageCatalog.stagesPerTier + 1
        if position == 1 || position % 10 == 0 { return 0.5 }
        return 0.5 + 0.32 * CGFloat(sin(Double(position) * 0.78))
    }

    /// 지도에서 단계로 스크롤할 때 쓰는 이름
    static func anchor(_ number: Int) -> String { "stage-anchor-\(number)" }

    /// 이 단계에서 바로 아래 단계까지의 세로 거리 (관문을 지나면 그만큼 더)
    static func dropToPrevious(_ number: Int) -> CGFloat {
        let position = (number - 1) % StageCatalog.stagesPerTier + 1
        return rowHeight + (position == 1 ? gateHeight : 0)
    }
}

/// 길가 풍경: 먹선으로 옅게 그린 산, 소나무, 바위
private struct MapScenery: Shape {
    enum Kind {
        case mountains, pines, rocks

        /// 세 단계에 하나꼴로, 단계 번호에 따라 정해진 풍경 (보스·관 첫 단계는 비운다)
        init?(number: Int) {
            let position = (number - 1) % StageCatalog.stagesPerTier + 1
            guard position % 10 != 0, position != 1, number % 3 == 0 else { return nil }
            switch (number / 3) % 3 {
            case 0: self = .mountains
            case 1: self = .pines
            default: self = .rocks
            }
        }
    }

    let kind: Kind

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        switch kind {
        case .mountains:
            // 겹친 두 봉우리와 눈선
            path.move(to: CGPoint(x: 0, y: h))
            path.addLine(to: CGPoint(x: w * 0.32, y: h * 0.18))
            path.addLine(to: CGPoint(x: w * 0.52, y: h * 0.55))
            path.addLine(to: CGPoint(x: w * 0.7, y: h * 0.3))
            path.addLine(to: CGPoint(x: w, y: h))
            path.move(to: CGPoint(x: w * 0.22, y: h * 0.42))
            path.addLine(to: CGPoint(x: w * 0.32, y: h * 0.32))
            path.addLine(to: CGPoint(x: w * 0.42, y: h * 0.42))
        case .pines:
            // 소나무 두 그루
            for (cx, top, base) in [(w * 0.3, h * 0.05, h * 0.85), (w * 0.68, h * 0.3, h)] {
                let half = w * 0.16
                path.move(to: CGPoint(x: cx, y: top))
                path.addLine(to: CGPoint(x: cx - half, y: top + (base - top) * 0.55))
                path.addLine(to: CGPoint(x: cx + half, y: top + (base - top) * 0.55))
                path.closeSubpath()
                path.move(to: CGPoint(x: cx, y: top + (base - top) * 0.3))
                path.addLine(to: CGPoint(x: cx - half * 1.25, y: base - (base - top) * 0.12))
                path.addLine(to: CGPoint(x: cx + half * 1.25, y: base - (base - top) * 0.12))
                path.closeSubpath()
                path.move(to: CGPoint(x: cx, y: base - (base - top) * 0.12))
                path.addLine(to: CGPoint(x: cx, y: base))
            }
        case .rocks:
            // 바위 두 개와 풀 몇 가닥
            path.addEllipse(in: CGRect(x: w * 0.1, y: h * 0.5, width: w * 0.42, height: h * 0.42))
            path.addEllipse(in: CGRect(x: w * 0.48, y: h * 0.66, width: w * 0.28, height: h * 0.28))
            for gx in [w * 0.82, w * 0.88, w * 0.94] {
                path.move(to: CGPoint(x: gx, y: h))
                path.addLine(to: CGPoint(x: gx - w * 0.03, y: h * 0.72))
            }
        }
        return path
    }
}

/// 두 점을 잇는 완만한 곡선
private struct TrailSegment: Shape {
    let from: CGPoint
    let to: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: from)
        let midY = (from.y + to.y) / 2
        path.addCurve(to: to, control1: CGPoint(x: from.x, y: midY), control2: CGPoint(x: to.x, y: midY))
        return path
    }
}

/// 단계 하나: 아래 단계로 내려가는 길과 단계 표시
private struct MapStageRow: View {
    let number: Int
    let unlocked: Int

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let center = CGPoint(x: MapLayout.x(number) * width, y: MapLayout.rowHeight / 2)
            ZStack(alignment: .topLeading) {
                // 길 반대편의 풍경 (세 단계에 하나꼴, 길에서 먼 쪽)
                if let kind = MapScenery.Kind(number: number) {
                    let sceneryX = MapLayout.x(number) > 0.5 ? 0.13 : 0.87
                    MapScenery(kind: kind)
                        .stroke(Theme.ink.opacity(0.2), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
                        .frame(width: 46, height: 34)
                        .position(x: sceneryX * width, y: MapLayout.rowHeight / 2 + 4)
                        .accessibilityHidden(true)
                }
                if number == 1 {
                    // 1단계 아래로 제1관을 지나 출발점까지
                    TrailSegment(from: center,
                                 to: CGPoint(x: center.x, y: center.y + MapLayout.rowHeight / 2 + MapLayout.gateHeight + 6))
                        .stroke(Theme.ink.opacity(0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                } else {
                    let below = CGPoint(x: MapLayout.x(number - 1) * width,
                                        y: center.y + MapLayout.dropToPrevious(number))
                    // 지나온 길은 진하게, 앞으로 갈 길은 점선으로
                    let walked = number <= unlocked
                    TrailSegment(from: center, to: below)
                        .stroke(walked ? Theme.ink.opacity(0.55) : Theme.ink.opacity(0.18),
                                style: StrokeStyle(lineWidth: walked ? 2 : 1.5, lineCap: .round,
                                                   dash: walked ? [] : [2, 6]))
                }
                StageNodeLink(number: number, unlocked: unlocked)
                    .position(center)
            }
        }
        .frame(height: MapLayout.rowHeight)
    }
}

/// 단계 표시. 깬 단계는 붉은 도장, 지금 할 단계는 먹으로 칠한 원, 잠긴 단계는 흐린 점선 원.
private struct StageNodeLink: View {
    let number: Int
    let unlocked: Int

    var body: some View {
        let stage = StageCatalog.stage(number)
        let stars = StageProgress.stars(number)
        let isLocked = number > unlocked
        let isCurrent = number == unlocked && stars == 0
        let size: CGFloat = stage.isBoss ? 58 : 44

        NavigationLink {
            StagePlayView(number: number)
        } label: {
            ZStack {
                if stars > 0 {
                    seal(size: size, boss: stage.isBoss)
                } else if isCurrent {
                    Circle()
                        .fill(Theme.ink)
                        .frame(width: size, height: size)
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.5).padding(-6))
                    label(color: Theme.paper, boss: stage.isBoss)
                } else if isLocked {
                    shape(boss: stage.isBoss)
                        .stroke(Theme.ink.opacity(0.32), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                        .background(shape(boss: stage.isBoss).fill(Theme.paper))
                        .frame(width: size, height: size)
                    label(color: Theme.inkSoft.opacity(0.75), boss: stage.isBoss)
                } else {
                    shape(boss: stage.isBoss)
                        .fill(Theme.cardFace)
                        .overlay(shape(boss: stage.isBoss).stroke(Theme.ink, lineWidth: 1.5))
                        .frame(width: size, height: size)
                    label(color: Theme.ink, boss: stage.isBoss)
                }
            }
            .frame(width: size + 16, height: size + 16)
            .overlay(alignment: .bottom) {
                caption(stars: stars, isCurrent: isCurrent, boss: stage.isBoss, isLocked: isLocked)
                    .offset(y: 14)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
        .accessibilityIdentifier("stage-\(number)")
        .accessibilityLabel(Text(accessibilityText(stage: stage, stars: stars, isLocked: isLocked)))
    }

    /// 보스는 네모난 관문, 나머지는 동그란 이정표
    private func shape(boss: Bool) -> AnyShape {
        boss ? AnyShape(RoundedRectangle(cornerRadius: 6)) : AnyShape(Circle())
    }

    private func label(color: Color, boss: Bool) -> some View {
        Text(verbatim: "\(number)")
            .font(.system(size: boss ? 18 : 15, weight: .bold, design: .serif).monospacedDigit())
            .foregroundStyle(color)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .frame(width: boss ? 50 : 38)
    }

    /// 붉은 인장: 살짝 기울어진 네모 도장에 단계 번호
    private func seal(size: CGFloat, boss: Bool) -> some View {
        let side = size - 4
        return ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(Theme.accent)
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(Theme.paper.opacity(0.85), lineWidth: 1)
                .padding(3)
            Text(verbatim: "\(number)")
                .font(.system(size: boss ? 18 : 15, weight: .black, design: .serif).monospacedDigit())
                .foregroundStyle(Theme.paper)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.horizontal, 4)
        }
        .frame(width: side, height: side)
        .rotationEffect(.degrees(number % 2 == 0 ? -6 : 5))
    }

    @ViewBuilder
    private func caption(stars: Int, isCurrent: Bool, boss: Bool, isLocked: Bool) -> some View {
        if stars > 0 {
            Text(verbatim: StarText.of(stars))
                .font(.system(size: 10))
                .foregroundStyle(Theme.gold)
        } else if boss {
            Text("보스")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isLocked ? Theme.inkSoft.opacity(0.6) : Theme.accent)
        } else if isCurrent {
            Text("도전")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
    }

    private func accessibilityText(stage: Stage, stars: Int, isLocked: Bool) -> String {
        var parts = [String(localized: "\(String(number))단계")]
        if stage.isBoss { parts.append(String(localized: "보스")) }
        if isLocked { parts.append(String(localized: "잠김")) }
        if stars > 0 { parts.append(String(localized: "별 \(stars)개")) }
        return parts.joined(separator: ", ")
    }
}

/// 관문: 카드 수가 바뀌는 곳. 가운데로 길이 지나가고 양쪽에 이름이 붙는다.
private struct MapTierGate: View {
    let tier: Int
    let unlocked: Int

    var body: some View {
        let spec = StageCatalog.tiers[tier]
        let range = StageCatalog.stages(inTier: tier)
        let stars = range.reduce(0) { $0 + StageProgress.stars($1) }
        let isOpen = range.lowerBound <= unlocked

        // 관문을 지나는 길은 이 관의 첫 단계가 그린다 (아래 관의 보스까지 곧게)
        ZStack {
                // 양쪽 가로대 (가운데는 길이 지나가도록 비운다)
                HStack(spacing: 0) {
                    gateRail
                    Spacer().frame(width: 64)
                    gateRail
                }
                .padding(.horizontal, 0)

                VStack {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("제\(tier + 1)관")
                                .font(.system(size: 13, weight: .heavy, design: .serif))
                                .foregroundStyle(isOpen ? Theme.accent : Theme.inkSoft.opacity(0.6))
                            Text("카드 \(spec.cards)장")
                                .font(.system(size: 20, weight: .black, design: .serif))
                                .foregroundStyle(isOpen ? Theme.ink : Theme.inkSoft.opacity(0.6))
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(verbatim: "\(range.lowerBound)–\(range.upperBound)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.inkSoft)
                            Text(verbatim: "★ \(stars)/\(range.count * 3)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.inkSoft)
                        }
                    }
                    Spacer()
                    HStack {
                        Text("\(spec.seconds)초 → \(range.lowerBound + 20)단계부터 \(spec.fastSeconds)초")
                            .font(.caption2)
                            .foregroundStyle(Theme.inkSoft)
                        Spacer()
                    }
                }
                .padding(.vertical, 14)
        }
        .frame(height: MapLayout.gateHeight)
        .accessibilityElement(children: .combine)
    }

    /// 한쪽 문설주: 가로 두 줄
    private var gateRail: some View {
        VStack(spacing: 4) {
            Rectangle().fill(Theme.ink.opacity(0.7)).frame(height: 2)
            Rectangle().fill(Theme.ink.opacity(0.35)).frame(height: 1)
        }
    }
}

/// 맨 위 정상
private struct MapSummit: View {
    var body: some View {
        GeometryReader { geo in
            let midX = geo.size.width / 2
            ZStack(alignment: .top) {
                Path { path in
                    path.move(to: CGPoint(x: midX, y: 52))
                    path.addLine(to: CGPoint(x: midX, y: geo.size.height + MapLayout.rowHeight / 2))
                }
                .stroke(Theme.ink.opacity(0.18), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 6]))

                VStack(spacing: 6) {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.accent)
                    Text("정상")
                        .font(.system(size: 15, weight: .black, design: .serif))
                        .foregroundStyle(Theme.ink)
                }
                .padding(.top, 8)
                .padding(.horizontal, 10)
                .background(Theme.paper)
            }
        }
        .frame(height: MapLayout.summitHeight)
    }
}

/// 맨 아래 출발점
private struct MapStart: View {
    var body: some View {
        VStack(spacing: 4) {
            Circle().fill(Theme.ink).frame(width: 8, height: 8)
            Text("출발")
                .font(.system(size: 13, weight: .bold, design: .serif))
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .frame(height: MapLayout.startHeight, alignment: .top)
        .padding(.top, 2)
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
