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

/// 길가 풍경: 관마다 다른 숲을 먹선과 옅은 물감으로 직접 그린다.
/// 제1관 들판 → 제2관 숲 → 제3관 소나무 숲 → 제4관 단풍 → 제5관 바위 고개 → 제6관 눈 덮인 고개
private struct MapScenery: View {
    let number: Int

    var body: some View {
        Canvas { context, size in
            MapPainter.paintRow(number: number, context: &context, size: size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 같은 단계에는 늘 같은 풍경이 나오도록 단계 번호로 정해지는 난수
private struct SceneryRandom {
    private var state: UInt64

    init(seed: Int) {
        state = UInt64(truncatingIfNeeded: seed) &* 0x9E37_79B9_7F4A_7C15 &+ 0x2545_F491
        _ = next()
    }

    mutating func next() -> CGFloat {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return CGFloat(Double(state >> 11) / Double(UInt64(1) << 53))
    }

    mutating func range(_ lower: CGFloat, _ upper: CGFloat) -> CGFloat { lower + (upper - lower) * next() }
}

private enum MapPainter {
    enum Biome {
        case meadow, grove, pines, autumn, crags, snow

        init(tier: Int) {
            switch tier {
            case 0: self = .meadow
            case 1: self = .grove
            case 2: self = .pines
            case 3: self = .autumn
            case 4: self = .crags
            default: self = .snow
            }
        }
    }

    // 물감: 종이에 맞춰 채도를 낮춘 색
    static let leaf = Color(red: 0.47, green: 0.58, blue: 0.40)
    static let leafDeep = Color(red: 0.33, green: 0.47, blue: 0.36)
    static let pine = Color(red: 0.22, green: 0.36, blue: 0.30)
    static let trunk = Color(red: 0.38, green: 0.28, blue: 0.21)
    static let stone = Color(red: 0.60, green: 0.59, blue: 0.55)
    static let snow = Theme.cardFace
    static let outline = Theme.ink.opacity(0.42)

    /// 한 단계 줄의 풍경. 이 줄을 지나는 길(위·아래 단계로 가는 굽이)을 피해서 심는다.
    static func paintRow(number: Int, context: inout GraphicsContext, size: CGSize) {
        let tier = StageCatalog.tier(of: number)
        let tierRange = StageCatalog.stages(inTier: tier)
        let pathXs = [number - 1, number, number + 1]
            .filter { tierRange.contains($0) }
            .map { MapLayout.x($0) }
        guard let low = pathXs.min(), let high = pathXs.max() else { return }

        var rng = SceneryRandom(seed: number)
        let biome = Biome(tier: tier)
        let margin: CGFloat = 0.12
        let spans = [(0.03, low - margin), (high + margin, 0.97)].filter { $0.1 - $0.0 >= 0.1 }

        for span in spans {
            let width = span.1 - span.0
            let count = width > 0.3 ? 2 + Int(rng.next() * 2) : 1 + Int(rng.next() * 1.6)
            for i in 0..<count {
                let slot = width / CGFloat(count)
                let x = (span.0 + slot * (CGFloat(i) + rng.range(0.3, 0.7))) * size.width
                let y = size.height * rng.range(0.62, 0.95)
                let scale = rng.range(0.75, 1.1)
                paintItem(biome: biome, at: CGPoint(x: x, y: y), scale: scale, rng: &rng, context: &context)
            }
        }
    }

    /// 출발점 양옆의 작은 숲
    static func paintStart(context: inout GraphicsContext, size: CGSize) {
        var rng = SceneryRandom(seed: 0)
        for (x, y, s) in [(0.12, 0.8, 1.05), (0.22, 0.95, 0.85), (0.78, 0.85, 1.1), (0.9, 0.7, 0.8)] {
            roundTree(at: CGPoint(x: x * size.width, y: y * size.height), scale: s, color: rng.next() > 0.5 ? leaf : leafDeep, context: &context)
            grass(at: CGPoint(x: x * size.width + 12, y: y * size.height), scale: 0.8, context: &context)
        }
        flowers(at: CGPoint(x: 0.32 * size.width, y: 0.9 * size.height), scale: 1, context: &context)
        flowers(at: CGPoint(x: 0.68 * size.width, y: 0.95 * size.height), scale: 0.9, context: &context)
    }

    /// 정상 양옆의 눈 덮인 전나무
    static func paintSummit(context: inout GraphicsContext, size: CGSize) {
        for (x, y, s) in [(0.14, 0.92, 1.1), (0.24, 0.98, 0.8), (0.8, 0.95, 1.15), (0.9, 0.85, 0.85)] {
            fir(at: CGPoint(x: x * size.width, y: y * size.height), scale: s, snowy: true, context: &context)
        }
    }

    private static func paintItem(biome: Biome, at base: CGPoint, scale: CGFloat,
                                  rng: inout SceneryRandom, context: inout GraphicsContext) {
        let roll = rng.next()
        switch biome {
        case .meadow:
            if roll < 0.55 {
                roundTree(at: base, scale: scale, color: rng.next() > 0.4 ? leaf : leafDeep, context: &context)
                grass(at: CGPoint(x: base.x + 11 * scale, y: base.y), scale: scale, context: &context)
            } else if roll < 0.8 {
                flowers(at: base, scale: scale, context: &context)
                grass(at: CGPoint(x: base.x - 8 * scale, y: base.y), scale: scale, context: &context)
            } else {
                bush(at: base, scale: scale, context: &context)
            }
        case .grove:
            if roll < 0.5 {
                roundTree(at: base, scale: scale * 1.1, color: rng.next() > 0.5 ? leaf : leafDeep, context: &context)
            } else if roll < 0.85 {
                koreanPine(at: base, scale: scale, flip: rng.next() > 0.5, snowy: false, context: &context)
            } else {
                bush(at: base, scale: scale, context: &context)
            }
        case .pines:
            if roll < 0.55 {
                koreanPine(at: base, scale: scale * 1.1, flip: rng.next() > 0.5, snowy: false, context: &context)
            } else if roll < 0.85 {
                fir(at: base, scale: scale, snowy: false, context: &context)
            } else {
                rock(at: base, scale: scale, snowy: false, context: &context)
                grass(at: CGPoint(x: base.x + 10 * scale, y: base.y), scale: scale, context: &context)
            }
        case .autumn:
            if roll < 0.6 {
                let colors = [Theme.accent.opacity(0.85), Theme.gold, Color(red: 0.84, green: 0.48, blue: 0.22)]
                roundTree(at: base, scale: scale, color: colors[Int(rng.next() * 3) % 3], context: &context)
            } else if roll < 0.85 {
                koreanPine(at: base, scale: scale, flip: rng.next() > 0.5, snowy: false, context: &context)
            } else {
                leaves(at: base, scale: scale, rng: &rng, context: &context)
            }
        case .crags:
            if roll < 0.45 {
                rock(at: base, scale: scale * 1.15, snowy: false, context: &context)
            } else if roll < 0.85 {
                fir(at: base, scale: scale * 0.9, snowy: false, context: &context)
            } else {
                grass(at: base, scale: scale, context: &context)
            }
        case .snow:
            if roll < 0.6 {
                fir(at: base, scale: scale, snowy: true, context: &context)
            } else {
                rock(at: base, scale: scale, snowy: true, context: &context)
            }
        }
    }

    // MARK: 그림 조각

    /// 둥근 활엽수: 줄기 하나에 뭉게뭉게 세 덩이
    static func roundTree(at base: CGPoint, scale s: CGFloat, color: Color, context: inout GraphicsContext) {
        var stem = Path()
        stem.move(to: base)
        stem.addQuadCurve(to: CGPoint(x: base.x + 1 * s, y: base.y - 18 * s), control: CGPoint(x: base.x - 2 * s, y: base.y - 9 * s))
        stem.move(to: CGPoint(x: base.x, y: base.y - 11 * s))
        stem.addLine(to: CGPoint(x: base.x + 5 * s, y: base.y - 17 * s))
        context.stroke(stem, with: .color(trunk), style: StrokeStyle(lineWidth: 2.2 * s, lineCap: .round))

        let blobs: [(CGFloat, CGFloat, CGFloat)] = [(-7, -20, 7.5), (7, -21, 8), (0, -28, 9.5)]
        var crown = Path()
        for (dx, dy, r) in blobs {
            crown.addEllipse(in: CGRect(x: base.x + (dx - r) * s, y: base.y + (dy - r) * s, width: 2 * r * s, height: 2 * r * s))
        }
        context.fill(crown, with: .color(color.opacity(0.78)))
        context.stroke(crown, with: .color(outline), lineWidth: 0.9)
        // 빛 받는 쪽
        let shine = Path(ellipseIn: CGRect(x: base.x - 5 * s, y: base.y - 35 * s, width: 7 * s, height: 5 * s))
        context.fill(shine, with: .color(.white.opacity(0.28)))
    }

    /// 소나무: 휘어 오른 줄기에 납작한 솔잎 층
    static func koreanPine(at base: CGPoint, scale s: CGFloat, flip: Bool, snowy: Bool, context: inout GraphicsContext) {
        let d: CGFloat = flip ? -1 : 1
        var stem = Path()
        stem.move(to: base)
        stem.addQuadCurve(to: CGPoint(x: base.x + 7 * s * d, y: base.y - 32 * s), control: CGPoint(x: base.x - 8 * s * d, y: base.y - 15 * s))
        stem.move(to: CGPoint(x: base.x - 2 * s * d, y: base.y - 19 * s))
        stem.addLine(to: CGPoint(x: base.x - 10 * s * d, y: base.y - 24 * s))
        context.stroke(stem, with: .color(trunk), style: StrokeStyle(lineWidth: 2.4 * s, lineCap: .round))

        let pads: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(7, -34, 26, 8), (-11, -25, 16, 6.5), (12, -25, 15, 6)]
        for (dx, dy, w, h) in pads {
            let rect = CGRect(x: base.x + (dx * d - w / 2) * s, y: base.y + (dy - h / 2) * s, width: w * s, height: h * s)
            let pad = Path(roundedRect: rect, cornerRadius: h * s / 2)
            context.fill(pad, with: .color(pine.opacity(0.8)))
            context.stroke(pad, with: .color(outline), lineWidth: 0.9)
            if snowy {
                let cap = Path(roundedRect: CGRect(x: rect.minX + 2 * s, y: rect.minY - 0.5 * s, width: rect.width - 4 * s, height: 2.4 * s), cornerRadius: 1.2 * s)
                context.fill(cap, with: .color(snow))
            }
        }
    }

    /// 전나무: 세모 세 층
    static func fir(at base: CGPoint, scale s: CGFloat, snowy: Bool, context: inout GraphicsContext) {
        var stem = Path()
        stem.move(to: base)
        stem.addLine(to: CGPoint(x: base.x, y: base.y - 6 * s))
        context.stroke(stem, with: .color(trunk), style: StrokeStyle(lineWidth: 2.4 * s, lineCap: .round))

        let layers: [(bottom: CGFloat, half: CGFloat, height: CGFloat)] = [(-5, 11, 15), (-14, 8.5, 13), (-22, 6, 12)]
        for layer in layers {
            var tri = Path()
            let bottomY = base.y + layer.bottom * s
            let topY = bottomY - layer.height * s
            tri.move(to: CGPoint(x: base.x, y: topY))
            tri.addLine(to: CGPoint(x: base.x + layer.half * s, y: bottomY))
            tri.addQuadCurve(to: CGPoint(x: base.x - layer.half * s, y: bottomY), control: CGPoint(x: base.x, y: bottomY - 2.5 * s))
            tri.closeSubpath()
            context.fill(tri, with: .color(pine.opacity(0.82)))
            context.stroke(tri, with: .color(outline), lineWidth: 0.9)
            if snowy {
                var cap = Path()
                cap.move(to: CGPoint(x: base.x, y: topY))
                cap.addLine(to: CGPoint(x: base.x + layer.half * 0.42 * s, y: topY + layer.height * 0.42 * s))
                cap.addQuadCurve(to: CGPoint(x: base.x - layer.half * 0.42 * s, y: topY + layer.height * 0.42 * s),
                                 control: CGPoint(x: base.x, y: topY + layer.height * 0.55 * s))
                cap.closeSubpath()
                context.fill(cap, with: .color(snow))
            }
        }
    }

    /// 낮은 덤불
    static func bush(at base: CGPoint, scale s: CGFloat, context: inout GraphicsContext) {
        var shape = Path()
        for (dx, r) in [(-7.0, 5.5), (0.0, 7.0), (7.0, 5.0)] as [(CGFloat, CGFloat)] {
            shape.addEllipse(in: CGRect(x: base.x + (dx - r) * s, y: base.y - 2 * r * s + 1, width: 2 * r * s, height: 2 * r * s))
        }
        context.fill(shape, with: .color(leafDeep.opacity(0.7)))
        context.stroke(shape, with: .color(outline), lineWidth: 0.8)
    }

    /// 바위: 모난 돌 하나와 작은 돌
    static func rock(at base: CGPoint, scale s: CGFloat, snowy: Bool, context: inout GraphicsContext) {
        func stoneShape(_ points: [(CGFloat, CGFloat)], origin: CGPoint) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: origin.x + points[0].0 * s, y: origin.y + points[0].1 * s))
            for pt in points.dropFirst() { p.addLine(to: CGPoint(x: origin.x + pt.0 * s, y: origin.y + pt.1 * s)) }
            p.closeSubpath()
            return p
        }
        let big = stoneShape([(-12, 0), (-9, -11), (-2, -17), (8, -13), (12, 0)], origin: base)
        let small = stoneShape([(9, 0), (11, -6), (17, -7), (20, 0)], origin: base)
        for piece in [big, small] {
            context.fill(piece, with: .color(stone.opacity(0.6)))
            context.stroke(piece, with: .color(outline), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round))
        }
        // 갈라진 금
        var crack = Path()
        crack.move(to: CGPoint(x: base.x - 2 * s, y: base.y - 17 * s))
        crack.addLine(to: CGPoint(x: base.x + 1 * s, y: base.y - 8 * s))
        context.stroke(crack, with: .color(outline), lineWidth: 0.8)
        if snowy {
            let cap = stoneShape([(-9, -11), (-2, -17), (8, -13), (3, -12), (-3, -14)], origin: base)
            context.fill(cap, with: .color(snow))
        }
    }

    /// 풀 몇 가닥
    static func grass(at base: CGPoint, scale s: CGFloat, context: inout GraphicsContext) {
        var blades = Path()
        for (dx, lean, h) in [(-3.0, -2.0, 6.0), (0.0, 0.5, 8.0), (3.0, 2.5, 5.5)] as [(CGFloat, CGFloat, CGFloat)] {
            blades.move(to: CGPoint(x: base.x + dx * s, y: base.y))
            blades.addQuadCurve(to: CGPoint(x: base.x + (dx + lean) * s, y: base.y - h * s),
                                control: CGPoint(x: base.x + dx * s, y: base.y - h * 0.6 * s))
        }
        context.stroke(blades, with: .color(leafDeep.opacity(0.8)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    }

    /// 들꽃 몇 송이
    static func flowers(at base: CGPoint, scale s: CGFloat, context: inout GraphicsContext) {
        for (dx, h, color) in [(-5.0, 9.0, Theme.accent), (1.0, 12.0, Theme.gold), (6.0, 8.0, Theme.accent)] as [(CGFloat, CGFloat, Color)] {
            var stem = Path()
            stem.move(to: CGPoint(x: base.x + dx * s, y: base.y))
            stem.addLine(to: CGPoint(x: base.x + dx * s, y: base.y - h * s))
            context.stroke(stem, with: .color(leafDeep.opacity(0.8)), lineWidth: 1)
            let r = 2.2 * s
            context.fill(Path(ellipseIn: CGRect(x: base.x + dx * s - r, y: base.y - h * s - r, width: 2 * r, height: 2 * r)),
                         with: .color(color.opacity(0.85)))
        }
    }

    /// 떨어진 단풍잎
    static func leaves(at base: CGPoint, scale s: CGFloat, rng: inout SceneryRandom, context: inout GraphicsContext) {
        for _ in 0..<5 {
            let x = base.x + rng.range(-14, 14) * s
            let y = base.y - rng.range(0, 8) * s
            let leaf = Path(ellipseIn: CGRect(x: x - 2.2 * s, y: y - 1.3 * s, width: 4.4 * s, height: 2.6 * s))
            context.fill(leaf, with: .color((rng.next() > 0.5 ? Theme.accent : Theme.gold).opacity(0.8)))
        }
        grass(at: base, scale: s, context: &context)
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
                // 길가 풍경 (길이 지나지 않는 쪽에 심는다)
                MapScenery(number: number)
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
                Canvas { context, size in MapPainter.paintSummit(context: &context, size: size) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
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
        .background {
            Canvas { context, size in MapPainter.paintStart(context: &context, size: size) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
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
