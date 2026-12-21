import SwiftUI

struct HomeView: View {
    @AppStorage("botLevel") private var botLevel: BotLevel = .normal
    @AppStorage("memorizeTime") private var memorizeTime: Int = GameSettings.defaultMemorizeSeconds
    @State private var showRules = false
    @State private var showStore = false
    @Environment(PurchaseManager.self) private var purchases
    /// 오늘의 퍼즐 번호와 기록 (첫 화면으로 돌아올 때마다 다시 읽는다)
    @State private var dailyNumber = DailyStore.todayNumber
    @State private var dailyDone = false
    @State private var dailyStreak = 0
    @State private var heartCount = Hearts.maximum
    @State private var stageUnlocked = 1

    private let timeOptions = [10, 20, 30]

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()

                // 화면에 다 들어가면 스크롤 없이 그린다(스크롤 가장자리 그림자가 생기지 않게).
                // 작은 화면(iPhone SE 등)에서만 스크롤한다.
                ViewThatFits(in: .vertical) {
                    content
                    ScrollView { content }
                        .scrollBounceBehavior(.basedOnSize)
                        .noScrollEdgeEffect()
                }
            }
            .onAppear(perform: refreshDaily)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showRules) { RulesView() }
            .sheet(isPresented: $showStore) { StoreView() }
            .safeAreaInset(edge: .bottom, spacing: 0) { BannerSlot() }
        }
        .tint(Theme.ink)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            wordmark
                .padding(.top, 20)

            Spacer(minLength: 28)

            menu

            Spacer(minLength: 28)

            HStack {
                Button {
                    showRules = true
                } label: {
                    Text("규칙과 족보 보기")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .underline()
                }
                Spacer()
                Button {
                    showStore = true
                } label: {
                    (purchases.removeAdsPurchased ? Text("광고 제거됨") : Text("광고 제거"))
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .underline()
                }
                .accessibilityIdentifier("open-store")
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 28)
    }

    // MARK: - 워드마크

    private var wordmark: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 미니 카드 석 장: 덮인 카드 사이에서 기억해 둔 한 장
            HStack(spacing: -12) {
                CardBackView()
                    .frame(width: 40)
                    .rotationEffect(.degrees(-9))
                CardFaceView(card: Card(rank: 14, suit: .spades))
                    .frame(width: 40)
                    .offset(y: -6)
                    .zIndex(1)
                CardBackView()
                    .frame(width: 40)
                    .rotationEffect(.degrees(9))
            }
            .frame(height: 64)
            .padding(.leading, 4)
            .accessibilityHidden(true)

            Text("기억 포커")
                .font(.system(size: 40, weight: .black, design: .serif))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            Text("외우고, 고르고, 가장 높은 패를")
                .font(.system(.body, design: .serif))
                .foregroundStyle(Theme.inkSoft)
        }
    }

    // MARK: - 메뉴

    private var menu: some View {
        VStack(alignment: .leading, spacing: 0) {
            let dailyDetail: LocalizedStringKey = dailyDone
                ? "#\(String(dailyNumber)) 완료 · 연속 \(dailyStreak)일"
                : "#\(String(dailyNumber)) · 모두 같은 16장"
            // 설명은 바뀌는 정보가 있는 오늘의 퍼즐에만 둔다. 아직 안 했으면 붉게.
            menuRow(title: "오늘의 퍼즐", detail: dailyDetail, detailColor: dailyDone ? Theme.inkSoft : Theme.accent) {
                DailyEntryView(number: dailyNumber)
            }
            menuRow(title: "단계 도전", detail: "♥ \(heartCount) · \(String(stageUnlocked))단계") {
                StageMapView()
            }
            menuRow(title: "연습") {
                GameScreen(mode: .practice)
            }
            menuRow(title: "컴퓨터 대전") {
                GameScreen(mode: .vsBot(botLevel))
            }

            textToggle(BotLevel.allCases, selection: $botLevel) { level in
                Text(level.label)
            }
            .padding(.top, 2)
            .padding(.bottom, 18)

            menuRow(title: "함께 하기") {
                GameScreen(mode: .twoPlayer)
            }
            menuRow(title: "온라인 대전") {
                OnlineLobbyView()
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)

            HStack(spacing: 16) {
                Text("카드 공개 시간")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
                textToggle(timeOptions, selection: $memorizeTime) { seconds in
                    Text("\(seconds)초")
                }
            }
            .padding(.top, 18)
        }
    }

    private func refreshDaily() {
        dailyNumber = DailyStore.todayNumber
        dailyDone = DailyStore.hasStarted(dailyNumber)
        dailyStreak = DailyStore.summary(today: dailyNumber).streak
        heartCount = HeartStore.load().count
        stageUnlocked = StageProgress.unlocked
    }

    /// 밑줄로 선택을 표시하는 텍스트 토글
    private func textToggle<Option: Hashable, Label: View>(
        _ options: [Option], selection: Binding<Option>,
        @ViewBuilder label: @escaping (Option) -> Label
    ) -> some View {
        HStack(spacing: 20) {
            ForEach(options, id: \.self) { option in
                let isSelected = selection.wrappedValue == option
                Button {
                    selection.wrappedValue = option
                    Haptics.tap()
                } label: {
                    label(option)
                        .font(.system(.subheadline, weight: isSelected ? .bold : .regular))
                        .foregroundStyle(isSelected ? Theme.accent : Theme.inkSoft)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle()
                                    .fill(Theme.accent)
                                    .frame(height: 2)
                                    .offset(y: 4)
                            }
                        }
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.leading, 2)
    }

    private func menuRow<Destination: View>(
        title: LocalizedStringKey, detail: LocalizedStringKey? = nil, detailColor: Color = Theme.inkSoft,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            NavigationLink {
                destination()
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.system(size: 27, weight: .semibold, design: .serif))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if let detail {
                        Text(detail)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(detailColor)
                    }
                }
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
        }
    }
}
