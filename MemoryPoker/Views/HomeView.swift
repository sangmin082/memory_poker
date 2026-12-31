import SwiftUI

/// 앱의 뿌리: 맨 아래 탭 네 개 (단계 지도, 게임, 대전, 더보기)
/// 탭 막대는 iOS 기본 막대를 쓰지 않고 종이·먹·도장으로 직접 그린다.
struct HomeView: View {
    @State private var tab = HomeTab.stages
    @State private var bar = TabBarVisibility()
    @State private var showTutorial = Tutorial.shouldShow

    var body: some View {
        // 고른 탭만 그린다: 다른 탭으로 갈 때마다 기록·하트가 새로 읽힌다
        Group {
            switch tab {
            case .stages: NavigationStack { StageMapView().tabRoot() }
            case .play: NavigationStack { PlayTab().tabRoot() }
            case .versus: NavigationStack { VersusTab().tabRoot() }
            case .more: NavigationStack { MoreTab().tabRoot() }
            }
        }
        .environment(bar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if bar.isVisible {
                InkTabBar(selection: $tab)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: bar.isVisible)
        .tint(Theme.accent)
        .fullScreenCover(isPresented: $showTutorial) {
            TutorialView {
                Tutorial.markDone()
                showTutorial = false
            }
        }
        // 퍼즐 알림을 눌러 들어오면 게임 탭을 연다 (다른 화면을 하고 있을 때는 그대로 둔다)
        .onChange(of: ReminderCenter.shared.openPlayTab, initial: true) { _, open in
            guard open else { return }
            ReminderCenter.shared.openPlayTab = false
            if bar.isVisible { tab = .play }
        }
    }
}

enum HomeTab: CaseIterable, Hashable {
    case stages, play, versus, more

    var title: LocalizedStringKey {
        switch self {
        case .stages: "단계"
        case .play: "게임"
        case .versus: "대전"
        case .more: "더보기"
        }
    }

    var id: String {
        switch self {
        case .stages: "tab-stages"
        case .play: "tab-play"
        case .versus: "tab-versus"
        case .more: "tab-more"
        }
    }
}

/// 게임 화면처럼 탭 막대를 가려야 하는 화면이 몇 개 떠 있는지 센다
@Observable
final class TabBarVisibility {
    var hiders = 0
    var isVisible: Bool { hiders == 0 }
}

extension View {
    /// 이 화면이 떠 있는 동안 아래 탭 막대를 숨긴다
    func hidesTabBar() -> some View { modifier(HidesTabBar()) }
}

private struct HidesTabBar: ViewModifier {
    @Environment(TabBarVisibility.self) private var bar: TabBarVisibility?
    @State private var counted = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !counted, let bar else { return }
                counted = true
                bar.hiders += 1
            }
            .onDisappear {
                guard counted, let bar else { return }
                counted = false
                // 화면이 바뀌는 순간 막대가 잠깐 비치지 않도록, 다음 화면이 자리 잡은 뒤에 센다
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    bar.hiders = max(0, bar.hiders - 1)
                }
            }
    }
}

/// 아래 탭 막대: 장부처럼 위에 두 줄 선, 고른 탭은 먹으로 진하게 쓰고 붉은 붓자국을 긋는다
struct InkTabBar: View {
    @Binding var selection: HomeTab

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.ink).frame(height: 1.5)
            Rectangle().fill(Color.clear).frame(height: 2)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                ForEach(HomeTab.allCases, id: \.self) { item in
                    item.button(selected: item == selection) {
                        guard item != selection else { return }
                        selection = item
                        Haptics.tap()
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 2)
        }
        .background(Theme.paper.ignoresSafeArea(edges: .bottom))
    }
}

private extension HomeTab {
    func button(selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                TabGlyph(tab: self)
                    .stroke(selected ? Theme.ink : Theme.inkSoft,
                            style: StrokeStyle(lineWidth: selected ? 1.8 : 1.3, lineCap: .round, lineJoin: .round))
                    .frame(width: 24, height: 22)
                    .overlay(alignment: .topTrailing) {
                        // 고른 탭에는 작은 붉은 도장
                        if selected {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Theme.accent)
                                .frame(width: 7, height: 7)
                                .rotationEffect(.degrees(-8))
                                .offset(x: 5, y: -2)
                        }
                    }
                Text(title)
                    .font(.system(size: 12, weight: selected ? .heavy : .medium, design: .serif))
                    .foregroundStyle(selected ? Theme.ink : Theme.inkSoft)
                // 붓자국 밑줄
                Capsule()
                    .fill(selected ? Theme.accent : Color.clear)
                    .frame(width: 18, height: 2.5)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 탭 그림: 시스템 아이콘 대신 선으로 직접 그린다
private struct TabGlyph: Shape {
    let tab: HomeTab

    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * w, y: r.minY + y * h) }
        switch tab {
        case .stages:
            // 두 봉우리와 꼭대기 깃발
            p.move(to: pt(0.02, 0.95))
            p.addLine(to: pt(0.38, 0.38))
            p.addLine(to: pt(0.55, 0.62))
            p.addLine(to: pt(0.70, 0.45))
            p.addLine(to: pt(0.98, 0.95))
            p.closeSubpath()
            p.move(to: pt(0.38, 0.38))
            p.addLine(to: pt(0.38, 0.04))
            p.addLine(to: pt(0.62, 0.13))
            p.addLine(to: pt(0.38, 0.22))
        case .play:
            // 카드 한 장과 가운데 다이아
            p.addRoundedRect(in: CGRect(x: r.minX + w * 0.2, y: r.minY + h * 0.02, width: w * 0.6, height: h * 0.96),
                             cornerSize: CGSize(width: 3, height: 3))
            p.move(to: pt(0.5, 0.3))
            p.addLine(to: pt(0.64, 0.5))
            p.addLine(to: pt(0.5, 0.7))
            p.addLine(to: pt(0.36, 0.5))
            p.closeSubpath()
        case .versus:
            // 서로 마주 기운 두 장
            let card = CGRect(x: -w * 0.24, y: -h * 0.42, width: w * 0.48, height: h * 0.84)
            for (cx, angle) in [(0.34, -0.22), (0.66, 0.22)] {
                let t = CGAffineTransform(translationX: r.minX + w * cx, y: r.minY + h * 0.5).rotated(by: angle)
                p.addPath(Path(roundedRect: card, cornerRadius: 2.5), transform: t)
            }
        case .more:
            // 장부의 세 줄
            for (y, len) in [(0.25, 0.9), (0.5, 0.9), (0.75, 0.55)] {
                p.move(to: pt(0.05, y))
                p.addLine(to: pt(0.05 + len, y))
            }
        }
        return p
    }
}

private extension View {
    /// 탭 첫 화면: 내비게이션 막대 없이, 아래에 배너 (게임 화면에는 붙지 않는다)
    func tabRoot() -> some View {
        toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { BannerSlot() }
    }
}

// MARK: - 공통 카드

/// 탭 안의 큰 카드: 종이보다 밝은 바탕에 얇은 테두리. 강조하면 먹 테두리.
struct MenuCard<Content: View>: View {
    var highlight = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.cardFace))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .strokeBorder(highlight ? Theme.ink : Theme.hairline, lineWidth: highlight ? 1.5 : 1))
    }
}

/// 카드 머리: 제목과 한 줄 설명
struct MenuCardTitle: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    var detailColor: Color = Theme.inkSoft
    var chevron = true

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 22, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(detailColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .contentShape(Rectangle())
    }
}

/// 탭 제목
struct TabHeader: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.system(size: 30, weight: .black, design: .serif))
            .foregroundStyle(Theme.ink)
            .padding(.top, 20)
            .padding(.bottom, 6)
    }
}

/// 고르기 칩: 고른 것은 먹으로 채운다
struct ChoiceChips<Item: Hashable>: View {
    let items: [Item]
    let selected: Item
    let label: (Item) -> Text
    let choose: (Item) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.self) { item in
                let isSelected = item == selected
                Button {
                    choose(item)
                    Haptics.tap()
                } label: {
                    label(item)
                        .font(.system(.subheadline, weight: isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? Theme.paper : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(RoundedRectangle(cornerRadius: 9).fill(isSelected ? Theme.ink : Theme.paper))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.hairline, lineWidth: isSelected ? 0 : 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

// MARK: - 게임 탭

struct PlayTab: View {
    @AppStorage("botLevel") private var botLevel: BotLevel = .normal
    /// 오늘의 퍼즐 번호와 기록 (탭으로 돌아올 때마다 다시 읽는다)
    @State private var dailyNumber = DailyStore.todayNumber
    @State private var dailyDone = false
    @State private var dailyStreak = 0
    @State private var tick = 0

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    wordmark
                        .padding(.top, 24)
                        .padding(.bottom, 10)
                    daily
                    practice
                    versusComputer
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .noScrollEdgeEffect()
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        dailyNumber = DailyStore.todayNumber
        dailyDone = DailyStore.hasStarted(dailyNumber)
        dailyStreak = DailyStore.summary(today: dailyNumber).streak
        tick += 1
    }

    private var wordmark: some View {
        HStack(alignment: .center, spacing: 16) {
            // 미니 카드 석 장: 덮인 카드 사이에서 기억해 둔 한 장
            HStack(spacing: -12) {
                CardBackView()
                    .frame(width: 34)
                    .rotationEffect(.degrees(-9))
                CardFaceView(card: Card(rank: 14, suit: .spades))
                    .frame(width: 34)
                    .offset(y: -5)
                    .zIndex(1)
                CardBackView()
                    .frame(width: 34)
                    .rotationEffect(.degrees(9))
            }
            .frame(height: 54)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("기억 포커")
                    .font(.system(size: 34, weight: .black, design: .serif))
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("외우고, 고르고, 가장 높은 패를")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    private var daily: some View {
        let detail: LocalizedStringKey = dailyDone
            ? "#\(String(dailyNumber)) 완료 · 연속 \(dailyStreak)일"
            : "#\(String(dailyNumber)) · 모두 같은 16장"
        return NavigationLink {
            DailyEntryView(number: dailyNumber)
        } label: {
            MenuCard(highlight: !dailyDone) {
                MenuCardTitle(title: "오늘의 퍼즐", detail: detail,
                              detailColor: dailyDone ? Theme.inkSoft : Theme.accent)
            }
        }
        .buttonStyle(.plain)
    }

    private var practice: some View {
        NavigationLink {
            GameScreen(mode: .practice)
        } label: {
            MenuCard {
                MenuCardTitle(title: "연습", detail: practiceDetail)
            }
        }
        .buttonStyle(.plain)
    }

    private var practiceDetail: LocalizedStringKey {
        _ = tick
        let record = Stats.practice
        return record.played > 0
            ? "최고의 조합 \(record.perfect)/\(record.played)판 · 연속 \(record.streak)판"
            : "혼자서 최고의 조합 찾기"
    }

    private var versusComputer: some View {
        MenuCard {
            VStack(alignment: .leading, spacing: 14) {
                MenuCardTitle(title: "컴퓨터 대전", detail: "기억력이 다른 세 상대", chevron: false)
                    .accessibilityElement(children: .combine)

                ChoiceChips(items: BotLevel.allCases, selected: botLevel,
                            label: { Text($0.label) }) { botLevel = $0 }

                HStack(alignment: .center) {
                    let record = Stats.record(for: botLevel)
                    Group {
                        if record.total > 0 {
                            Text("전적 \(record.wins)승 \(record.losses)패 \(record.draws)무")
                        } else {
                            Text("아직 전적이 없습니다")
                        }
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.inkSoft)
                    .id(tick)

                    Spacer()

                    NavigationLink {
                        GameScreen(mode: .vsBot(botLevel))
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text("시작")
                        }
                        .font(.system(.body, weight: .bold))
                        .foregroundStyle(Theme.paper)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Theme.ink))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("컴퓨터 대전 시작"))
                }
            }
        }
    }
}

// MARK: - 대전 탭

struct VersusTab: View {
    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    TabHeader(title: "대전")

                    NavigationLink {
                        OnlineLobbyView()
                    } label: {
                        MenuCard(highlight: true) {
                            MenuCardTitle(title: "온라인 대전", detail: "빠른 대전 또는 방 코드로, 각자의 기기에서")
                        }
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        GameScreen(mode: .twoPlayer)
                    } label: {
                        MenuCard {
                            MenuCardTitle(title: "함께 하기", detail: "한 기기로 둘이서 번갈아")
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .noScrollEdgeEffect()
        }
    }
}

// MARK: - 더보기 탭

struct MoreTab: View {
    @AppStorage("memorizeTime") private var memorizeTime: Int = GameSettings.defaultMemorizeSeconds
    @Environment(PurchaseManager.self) private var purchases
    @State private var showRules = false
    @State private var showStore = false
    @State private var showTutorial = false
    @State private var showReminderDenied = false
    @State private var showGameCenterHelp = false
    @AppStorage(Sounds.settingKey) private var soundOn = true
    @State private var tick = 0

    private let timeOptions = [10, 20, 30]

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    TabHeader(title: "더보기")
                    stats

                    Button {
                        if !GameCenter.shared.open() { showGameCenterHelp = true }
                    } label: {
                        MenuCard {
                            MenuCardTitle(title: "순위와 업적", detail: "연속 기록과 별 개수로 겨루기 · Game Center")
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("open-gamecenter")

                    Button {
                        showTutorial = true
                    } label: {
                        MenuCard {
                            MenuCardTitle(title: "따라 하며 배우기", detail: "카드 3장으로 해 보는 연습 한 판")
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("open-tutorial")

                    Button {
                        showRules = true
                    } label: {
                        MenuCard {
                            MenuCardTitle(title: "규칙과 족보", detail: "하는 법, 족보 순서, 같은 족보일 때")
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("규칙과 족보 보기"))

                    settings
                    alerts

                    Button {
                        showStore = true
                    } label: {
                        MenuCard {
                            MenuCardTitle(title: purchases.removeAdsPurchased ? "광고 제거됨" : "광고 제거",
                                          detail: "배너와 전면 광고 없애기 · 구매 복원")
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("open-store")
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .noScrollEdgeEffect()
        }
        .sheet(isPresented: $showRules) { RulesView() }
        .sheet(isPresented: $showStore) { StoreView() }
        .fullScreenCover(isPresented: $showTutorial) {
            TutorialView { showTutorial = false }
        }
        .alert("알림이 꺼져 있습니다", isPresented: $showReminderDenied) {
            Button("설정 열기") { ReminderCenter.shared.openSystemSettings() }
            Button("닫기", role: .cancel) {}
        } message: {
            Text("iPhone 설정에서 기억 포커의 알림을 허용해 주세요.")
        }
        .alert("Game Center에 로그인해 주세요", isPresented: $showGameCenterHelp) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("iPhone 설정의 Game Center에서 로그인하면 순위표와 업적을 볼 수 있습니다.")
        }
        .onAppear { tick += 1 }
    }

    private var stats: some View {
        _ = tick
        let today = DailyStore.todayNumber
        let cleared = (1...StageCatalog.count).filter { StageProgress.stars($0) > 0 }.count
        let records = BotLevel.allCases.map { Stats.record(for: $0) }
        let wins = records.reduce(0) { $0 + $1.wins }
        let losses = records.reduce(0) { $0 + $1.losses }
        return MenuCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("기록")
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.ink)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 14) {
                    GridRow {
                        stat("\(cleared)/\(StageCatalog.count)", "깬 단계")
                        stat("\(StageProgress.totalStars)", "별")
                        stat("\(DailyStore.summary(today: today).streak)", "퍼즐 연속")
                    }
                    GridRow {
                        stat("\(Stats.practice.perfect)", "최고의 조합")
                        stat("\(wins)", "컴퓨터에게 승")
                        stat("\(losses)", "패")
                    }
                }
            }
        }
        .accessibilityIdentifier("more-stats")
    }

    private func stat(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: value)
                .font(.system(size: 22, weight: .bold, design: .serif).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var alerts: some View {
        MenuCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("소리와 알림")
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.ink)
                Toggle(isOn: $soundOn) { toggleLabel("효과음", "무음 모드에서는 나지 않습니다") }
                    .accessibilityIdentifier("toggle-sound")
                    .onChange(of: soundOn) { _, on in if on { Sounds.play(.place) } }
                Rectangle().fill(Theme.hairline).frame(height: 1)
                Toggle(isOn: reminderBinding(\.dailyOn, set: ReminderCenter.shared.setDaily)) {
                    toggleLabel("오늘의 퍼즐 알림", "매일 아침 9시")
                }
                .accessibilityIdentifier("toggle-daily")
                Rectangle().fill(Theme.hairline).frame(height: 1)
                Toggle(isOn: reminderBinding(\.heartsOn, set: ReminderCenter.shared.setHearts)) {
                    toggleLabel("하트 알림", "거의 다 쓴 하트가 가득 차면")
                }
                .accessibilityIdentifier("toggle-hearts")
            }
            .toggleStyle(StampToggleStyle())
        }
    }

    private func toggleLabel(_ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(.body, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text(detail)
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
        }
    }

    private func reminderBinding(_ value: KeyPath<ReminderCenter, Bool>,
                                 set: @escaping (Bool) async -> Bool) -> Binding<Bool> {
        Binding(get: { ReminderCenter.shared[keyPath: value] },
                set: { on in
                    Task { if await !set(on) { showReminderDenied = true } }
                })
    }

    private var settings: some View {
        MenuCard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("카드 공개 시간")
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(Theme.ink)
                    Text("연습·컴퓨터 대전·함께 하기에 적용됩니다")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
                ChoiceChips(items: timeOptions, selected: memorizeTime,
                            label: { Text("\($0)초") }) { memorizeTime = $0 }
            }
        }
    }
}
