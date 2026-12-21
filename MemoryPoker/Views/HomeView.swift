import SwiftUI

/// 앱의 뿌리: 맨 아래 탭 네 개 (단계 지도, 게임, 대전, 더보기)
struct HomeView: View {
    @State private var tab = Tab.stages

    enum Tab: Hashable { case stages, play, versus, more }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { StageMapView().tabRoot() }
                .tabBarStyle()
                .tabItem { Label("단계", systemImage: "map") }
                .tag(Tab.stages)
            NavigationStack { PlayTab().tabRoot() }
                .tabBarStyle()
                .tabItem { Label("게임", systemImage: "suit.spade") }
                .tag(Tab.play)
            NavigationStack { VersusTab().tabRoot() }
                .tabBarStyle()
                .tabItem { Label("대전", systemImage: "person.2") }
                .tag(Tab.versus)
            NavigationStack { MoreTab().tabRoot() }
                .tabBarStyle()
                .tabItem { Label("더보기", systemImage: "ellipsis.circle") }
                .tag(Tab.more)
        }
        .tint(Theme.accent)
    }
}

private extension View {
    /// 탭 막대: 종이 바탕에 붉은 선택
    func tabBarStyle() -> some View {
        toolbarBackground(Theme.paper, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
    }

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
    @State private var tick = 0

    private let timeOptions = [10, 20, 30]

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    TabHeader(title: "더보기")
                    stats
                    settings

                    Button {
                        showRules = true
                    } label: {
                        MenuCard {
                            MenuCardTitle(title: "규칙과 족보", detail: "하는 법, 족보 순서, 같은 족보일 때")
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("규칙과 족보 보기"))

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
