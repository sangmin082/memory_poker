import SwiftUI
import StoreKit

struct GameScreen: View {
    @State private var model: GameModel
    @Environment(\.dismiss) private var dismiss
    @Environment(AdsManager.self) private var ads
    @Environment(\.requestReview) private var requestReview
    /// 남은 무료 힌트 (HintStore와 같은 값을 화면에 반영하려고 들고 있다)
    @State private var hintCount = HintStore.count
    /// UI 테스트용: 광고 없이 다시 보기를 쓸 수 있게 한다
    private let freePeek = UserDefaults.standard.bool(forKey: "uiTestFreePeek")
    /// UI 테스트용: 광고 없이 하트를 받을 수 있게 한다
    private let freeHeart = UserDefaults.standard.bool(forKey: "uiTestFreeHeart")
    /// 단계 도전의 하트 (판이 끝날 때마다 다시 읽는다)
    @State private var hearts = HeartStore.load()
    /// 알림을 켤지 한 번 묻는 창
    @State private var offersReminder = false
    /// 단계 도전: 결과 뒤 '다음 단계'·'다시 하기'
    private let onStageAction: ((StageAction) -> Void)?
    /// 화면 녹화·미러링 중인가
    @Environment(\.isSceneCaptured) private var isSceneCaptured

    init(mode: GameMode, onStageAction: ((StageAction) -> Void)? = nil) {
        _model = State(initialValue: GameModel(mode: mode))
        self.onStageAction = onStageAction
    }

    /// 온라인: 로비에서 연결을 마친 모델을 넘겨받는다.
    init(model: GameModel) {
        _model = State(initialValue: model)
        onStageAction = nil
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            VStack(spacing: 10) {
                header
                    .padding(.top, 4)

                communityRow

                BoardGridView(
                    cards: model.deal.board,
                    isFaceUp: model.isCardsFaceUp,
                    tokens: tokens,
                    dimmed: dimmedCells,
                    starred: starredCells,
                    hinted: model.selectingSeat != nil ? Set([model.hintCell].compactMap { $0 }) : [],
                    isInteractive: model.selectingSeat != nil && !model.isPeeking,
                    onTap: { model.toggle($0) }
                )
                .overlay {
                    // 녹화·미러링 중에는 외울 카드를 가린다 (시간은 그대로 흐른다)
                    if isSceneCaptured, model.isTimerRunning {
                        captureCover
                    }
                }

                footer
                    .frame(height: 136, alignment: .bottom)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            if case .handoff(let seat) = model.phase {
                handoffCover(seat)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.phase)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                modeTitle
                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
        }
        .toolbarBackground(Theme.paper, for: .navigationBar)
        // 게임 중에는 아래 탭 막대를 숨긴다
        .hidesTabBar()
        .onDisappear { model.stop() }
        .onChange(of: model.phase) { _, phase in
            hearts = HeartStore.load()
            guard phase == .reveal else { return }
            ads.roundDidEnd()
            // 오늘의 퍼즐을 마쳤거나 하트가 떨어졌을 때 한 번만 알림을 권한다 (별점 창과 겹치지 않게)
            if model.dailyNumber != nil || (model.stageNumber != nil && HeartStore.load().count == 0),
               ReminderCenter.shared.shouldOffer {
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    guard model.phase == .reveal else { return }
                    ReminderCenter.shared.markOffered()
                    offersReminder = true
                }
                return
            }
            // 기분 좋은 순간이 쌓이면 결과를 본 뒤 별점 창을 띄운다 (버전마다 한 번)
            if model.isGoodMoment, ReviewPrompt.noteGoodMoment() {
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    requestReview()
                }
            }
        }
        .onAppear {
            hintCount = HintStore.count
            hearts = HeartStore.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            // 규칙: 카드가 공개된 동안 화면을 캡처하면 암기 위반으로 그 판은 몰수패
            model.screenshotTaken()
        }
        .alert("알림을 받을까요?", isPresented: $offersReminder) {
            Button("알림 받기") {
                Task {
                    guard await ReminderCenter.shared.setDaily(true) else { return }
                    _ = await ReminderCenter.shared.setHearts(true)
                }
            }
            Button("괜찮아요", role: .cancel) {}
        } message: {
            Text("오늘의 퍼즐이 열리거나 하트가 다 차면 알려 드립니다. 더보기에서 언제든 끌 수 있습니다.")
        }
        .alert("상대가 나갔습니다", isPresented: $model.opponentLeft) {
            Button("나가기") { dismiss() }
        } message: {
            Text("연결이 끊겨 대전을 이어갈 수 없습니다.")
        }
    }

    private var captureCover: some View {
        ZStack {
            Theme.paper
            VStack(spacing: 10) {
                Image(systemName: "eye.slash")
                    .font(.system(size: 30))
                Text("화면 녹화·미러링 중에는\n카드를 볼 수 없습니다")
                    .font(.system(.callout, weight: .semibold))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Theme.ink)
        }
        .accessibilityIdentifier("capture-cover")
    }

    @ViewBuilder
    private var modeTitle: some View {
        switch model.mode {
        case .practice:
            Text("연습")
        case .vsBot(let level):
            HStack(spacing: 5) {
                Text("컴퓨터 대전")
                Text("·")
                Text(level.label)
            }
        case .twoPlayer:
            Text("함께 하기")
        case .online:
            Text("온라인 대전")
        case .daily(let number):
            Text("오늘의 퍼즐 #\(String(number))")
        case .stage(let number):
            StageCatalog.stage(number).isBoss
                ? Text("\(String(number))단계 · 보스")
                : Text("\(String(number))단계")
        }
    }

    // MARK: - 게임판에 그릴 표시

    private var tokens: [Int: [Seat]] {
        var map: [Int: [Seat]] = [:]
        if let seat = model.selectingSeat {
            for index in model.selection { map[index] = [seat] }
        } else if model.phase == .waitingForOpponent, let pick = model.confirmedPick {
            for index in pick.indices { map[index] = [.first] }
        } else if model.phase == .reveal, let result = model.result {
            for seat in [Seat.first, .second] {
                guard let pick = result.picks[seat] else { continue }
                for index in pick.indices { map[index, default: []].append(seat) }
            }
        }
        return map
    }

    private var starredCells: Set<Int> {
        guard model.phase == .reveal, let result = model.result else { return [] }
        return Set(result.bestPick.indices)
    }

    private var dimmedCells: Set<Int> {
        guard model.phase == .reveal, let result = model.result else { return [] }
        var lit = Set(result.bestPick.indices)
        for pick in result.picks.values { lit.formUnion(pick.indices) }
        return Set(model.deal.board.indices).subtracting(lit)
    }

    // MARK: - 상단: 안내 / 결과

    private var header: some View {
        VStack(spacing: 4) {
            statusText
                .accessibilityIdentifier("status")
                .font(.system(.title3, design: .serif, weight: .semibold))
                .foregroundStyle(model.phase == .reveal ? Theme.accent : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            hintText
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 50)
    }

    @ViewBuilder
    private var statusText: some View {
        switch model.phase {
        case .ready:
            Text("카드 \(model.deal.board.count)장을 외울 준비")
        case .memorize:
            Text("카드를 외우세요")
        case .select(let seat), .handoff(let seat):
            if model.mode == .twoPlayer {
                seat == .first ? Text("플레이어 1이 고를 차례") : Text("플레이어 2가 고를 차례")
            } else if model.isPeeking {
                Text("카드를 다시 보는 중")
            } else {
                Text("카드 2장을 고르세요")
            }
        case .waitingForOpponent:
            Text("상대가 고르는 중…")
        case .reveal:
            resultText
        }
    }

    @ViewBuilder
    private var resultText: some View {
        if let outcome = model.stageOutcome {
            outcome.cleared ? Text("단계 성공") : Text("단계 실패")
        } else if let offender = model.result?.forfeitedBy {
            switch (model.mode, offender) {
            case (.practice, _), (.twoPlayer, _):
                Text("암기 위반 — 이번 판은 무효")
            case (_, .first):
                Text("암기 위반 — 몰수패")
            case (_, .second):
                Text("상대의 암기 위반 — 승리!")
            }
        } else if let result = model.result {
            switch (model.mode, result.outcome) {
            case (.twoPlayer, .firstWins?):
                Text("플레이어 1 승리!")
            case (.twoPlayer, .secondWins?):
                Text("플레이어 2 승리!")
            case (.vsBot, .firstWins?), (.online, .firstWins?):
                Text("승리!")
            case (.vsBot, .secondWins?), (.online, .secondWins?):
                Text("패배…")
            case (_, .draw?):
                Text("무승부")
            default:
                result.isPerfect ? Text("완벽! 최고의 조합입니다") : Text("아쉬워요, 더 높은 조합이 있었어요")
            }
        }
    }

    @ViewBuilder
    private var hintText: some View {
        switch model.phase {
        case .ready:
            if model.mode == .online {
                Text("둘 다 준비되면 같은 카드가 동시에 공개됩니다")
            } else if model.dailyNumber != nil {
                Text("하루 한 번 · 카드를 공개하면 다시 할 수 없습니다")
            } else if let number = model.stageNumber {
                stageGoal(number)
            } else {
                Text("\(Int(model.memorizeDuration))초 동안 공개된 뒤 다시 덮입니다")
            }
        case .memorize:
            Text("곧 카드가 덮이고 공유 카드 3장이 공개됩니다")
        case .select, .handoff:
            if model.mode == .twoPlayer {
                Text("상대는 화면을 보지 마세요")
            } else if model.isPeeking {
                Text("시간이 끝나면 다시 덮입니다")
            } else if let number = model.stageNumber {
                stageGoal(number)
            } else {
                Text("공유 카드 3장과 합쳐 가장 높은 조합을 만드세요")
            }
        case .waitingForOpponent:
            Text("둘 다 고르면 카드를 공개합니다")
        case .reveal:
            if let number = model.stageNumber, let outcome = model.stageOutcome {
                if !outcome.cleared {
                    Text("하트 1개를 잃었습니다 · 남은 하트 \(hearts.count)개")
                } else if number >= StageCatalog.count {
                    Text("\(StarText.of(outcome.stars)) · 모든 단계를 깼습니다")
                } else {
                    Text("\(StarText.of(outcome.stars)) · 다음 단계가 열렸습니다")
                }
            } else if let number = model.dailyNumber {
                Text("연속 \(DailyStore.summary(today: number).streak)일 · 결과를 친구에게 보내 보세요")
            } else if let result = model.result, result.forfeitedBy != nil {
                Text("카드가 공개된 동안에는 화면을 캡처할 수 없습니다")
            } else if let result = model.result, result.usedHint {
                Text("힌트나 다시 보기를 쓴 판은 전적에 넣지 않습니다")
            } else if let result = model.result, !result.bestWasFound {
                Text("별 표시가 이 판에서 가장 높은 조합입니다")
            } else {
                Text("별 표시는 이 판에서 가장 높은 조합")
            }
        }
    }

    // MARK: - 공유 카드와 타이머

    private var communityRow: some View {
        VStack(spacing: 8) {
            ZStack {
                HStack(spacing: 8) {
                    ForEach(model.deal.community.indices, id: \.self) { index in
                        Group {
                            if model.isCommunityVisible {
                                CardFaceView(card: model.deal.community[index])
                                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                                    .accessibilityElement()
                                    .accessibilityIdentifier("community-\(index)")
                                    .accessibilityLabel(Text(model.deal.community[index].spokenName))
                            } else {
                                CardSlotView()
                                    .accessibilityHidden(true)
                            }
                        }
                        .frame(height: 70)
                    }
                }

                HStack(alignment: .center) {
                    Text("공유 카드")
                        .font(.caption)
                        .foregroundStyle(Theme.inkSoft)
                    Spacer()
                    if model.isTimerRunning {
                        Text(verbatim: "\(Int(model.remaining.rounded(.up)))")
                            .font(.system(size: 34, weight: .bold, design: .serif).monospacedDigit())
                            .foregroundStyle(model.remaining <= 5 ? Theme.accent : Theme.ink)
                            .contentTransition(.numericText())
                            .accessibilityIdentifier("timer")
                    }
                }
            }

            // 남은 시간 막대
            GeometryReader { proxy in
                let fraction = model.isTimerRunning ? max(0, min(1, model.remaining / model.timerDuration)) : 0
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.hairline)
                    Rectangle()
                        .fill(model.remaining <= 5 ? Theme.accent : Theme.ink)
                        .frame(width: proxy.size.width * fraction)
                        .animation(.linear(duration: 0.1), value: model.remaining)
                }
            }
            .frame(height: 3)
            .opacity(model.isTimerRunning ? 1 : 0)
            .accessibilityHidden(true)
        }
    }

    // MARK: - 하단: 버튼 / 결과표

    @ViewBuilder
    private var footer: some View {
        switch model.phase {
        case .ready:
            VStack(spacing: 12) {
                recordLine
                if model.stageNumber != nil, hearts.count == 0 {
                    heartRefillButton
                } else if model.mode == .online {
                    Button { model.start() } label: {
                        model.isLocalReady ? Text("상대를 기다리는 중…") : Text("준비 완료")
                    }
                    .buttonStyle(InkButtonStyle(filled: !model.isLocalReady))
                    .disabled(model.isLocalReady)
                } else {
                    Button("카드 공개") { model.start() }
                        .buttonStyle(InkButtonStyle(filled: true))
                }
            }
        case .memorize:
            Button("다 외웠어요") { model.finishMemorize() }
                .buttonStyle(InkButtonStyle())
        case .select, .handoff:
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text("놓은 말 \(model.selection.count)/2")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.inkSoft)
                    if model.allowsHints {
                        Spacer(minLength: 4)
                        if model.isPeeking {
                            Button("그만 보기") { model.endPeek() }
                                .buttonStyle(HintButtonStyle())
                                .accessibilityIdentifier("peek-stop")
                        } else {
                            peekButton
                            hintButton
                        }
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                Button("선택 완료") { model.confirm() }
                    .buttonStyle(InkButtonStyle(filled: true))
                    .disabled(!model.canConfirm)
                    .opacity(model.canConfirm ? 1 : 0.35)
            }
        case .waitingForOpponent:
            ProgressView()
                .tint(Theme.ink)
                .padding(.bottom, 14)
        case .reveal:
            if let result = model.result {
                VStack(spacing: 8) {
                    if result.picks[.first] != nil {
                        handRow(seat: .first, result: result)
                    }
                    if result.picks[.second] != nil {
                        handRow(seat: .second, result: result)
                    }
                    if !result.bestWasFound {
                        bestRow(result)
                    }
                    if let number = model.stageNumber, let outcome = model.stageOutcome {
                        stageButtons(number: number, outcome: outcome)
                            .padding(.top, 2)
                    } else {
                    Group {
                        if let number = model.dailyNumber {
                            ShareLink(item: DailyShare.text(number: number)) {
                                Label("결과 공유", systemImage: "square.and.arrow.up")
                            }
                            .accessibilityIdentifier("daily-share")
                        } else {
                            Button("한 판 더") {
                                // 사람끼리 맞춰 가는 온라인 대전에서는 전면 광고를 띄우지 않는다
                                if model.mode != .online { ads.maybeShowInterstitial() }
                                model.nextRound()
                            }
                        }
                    }
                    .buttonStyle(InkButtonStyle(filled: true))
                    .padding(.top, 2)
                    }
                }
            }
        }
    }

    // MARK: - 단계 도전

    /// "목표: 트리플 이상 · 12초"
    private func stageGoal(_ number: Int) -> Text {
        let stage = StageCatalog.stage(number)
        let seconds = Int(model.memorizeDuration)
        switch stage.goal {
        case .beatBot(let level):
            return Text("목표: \(level.name) 컴퓨터 이기기 · \(seconds)초")
        case .exactBest:
            return Text("목표: 최고의 조합 그대로 · \(seconds)초")
        case .nearBest:
            let target = stage.targetCategory(for: model.deal)?.name ?? ""
            return Text("목표: \(target) 이상 · \(seconds)초")
        }
    }

    @ViewBuilder
    private func stageButtons(number: Int, outcome: StageOutcome) -> some View {
        if !outcome.cleared, hearts.count == 0 {
            heartRefillButton
        } else {
            HStack(spacing: 12) {
                let hasNext = outcome.cleared && number < StageCatalog.count
                Button("다시 하기") { advance(.retry) }
                    .buttonStyle(InkButtonStyle(filled: !hasNext))
                if hasNext {
                    Button("다음 단계") { advance(.next) }
                        .buttonStyle(InkButtonStyle(filled: true))
                }
            }
        }
    }

    private func advance(_ action: StageAction) {
        ads.maybeShowInterstitial()
        onStageAction?(action)
    }

    /// 하트가 없을 때: 보상형 광고를 보고 하트 1개
    private var heartRefillButton: some View {
        let ready = freeHeart || ads.rewardedReady
        return Button {
            if freeHeart {
                HeartStore.add()
                hearts = HeartStore.load()
            } else {
                ads.showRewarded { earned in
                    if earned { HeartStore.add() }
                    hearts = HeartStore.load()
                }
            }
        } label: {
            Label {
                ready ? Text("광고 보고 하트 1개 받기") : Text("광고 준비 중…")
            } icon: {
                Image(systemName: "heart.fill")
            }
        }
        .buttonStyle(InkButtonStyle(filled: true))
        .disabled(!ready)
        .opacity(ready ? 1 : 0.35)
        .accessibilityIdentifier("heart-ad")
    }

    /// 다시 보기 버튼: 보상형 광고를 보면 카드 16장을 10초 동안 다시 공개한다. 판마다 한 번.
    @ViewBuilder
    private var peekButton: some View {
        if !model.peekUsed {
            let ready = freePeek || ads.rewardedReady
            Button {
                if freePeek {
                    model.startPeek()
                } else {
                    ads.showRewarded { earned in
                        if earned { model.startPeek() }
                    }
                }
            } label: {
                Label {
                    Text("광고 보고 \(Int(MonetizationConfig.peekSeconds))초 다시 보기")
                } icon: {
                    Image(systemName: ready ? "eye.fill" : "hourglass")
                }
            }
            .buttonStyle(HintButtonStyle())
            .disabled(!ready)
            .opacity(ready ? 1 : 0.45)
            .accessibilityIdentifier("peek")
        }
    }

    /// 힌트 버튼: 남은 힌트가 있으면 바로 쓰고, 없으면 보상형 광고를 본 뒤 쓴다.
    @ViewBuilder
    private var hintButton: some View {
        if model.hintCell != nil {
            Text("별 표시가 힌트입니다")
                .font(.footnote)
                .foregroundStyle(Theme.gold)
        } else if hintCount > 0 {
            Button {
                HintStore.count -= 1
                hintCount = HintStore.count
                model.useHint()
            } label: {
                Label {
                    Text("힌트 \(hintCount)")
                } icon: {
                    Image(systemName: "lightbulb.fill")
                }
            }
            .buttonStyle(HintButtonStyle())
            .accessibilityIdentifier("hint")
        } else {
            Button {
                ads.showRewarded { earned in
                    if earned { model.useHint() }
                }
            } label: {
                Label {
                    ads.rewardedReady ? Text("광고 보고 힌트") : Text("광고 준비 중…")
                } icon: {
                    Image(systemName: ads.rewardedReady ? "play.rectangle.fill" : "hourglass")
                }
            }
            .buttonStyle(HintButtonStyle())
            .disabled(!ads.rewardedReady)
            .opacity(ads.rewardedReady ? 1 : 0.45)
            .accessibilityIdentifier("hint")
        }
    }

    /// 시작 전에 보여 주는 전적 한 줄
    @ViewBuilder
    private var recordLine: some View {
        Group {
            switch model.mode {
            case .practice:
                let record = Stats.practice
                if record.played > 0 {
                    Text("최고의 조합 \(record.perfect)/\(record.played)판 · 연속 \(record.streak)판 (최고 \(record.bestStreak)판)")
                }
            case .vsBot(let level):
                let record = Stats.record(for: level)
                if record.total > 0 {
                    Text("전적 \(record.wins)승 \(record.losses)패 \(record.draws)무")
                }
            case .twoPlayer:
                let first = model.sessionWins[.first] ?? 0
                let second = model.sessionWins[.second] ?? 0
                if first + second > 0 {
                    Text("플레이어 1  \(first) : \(second)  플레이어 2")
                }
            case .daily:
                Text("모두 같은 16장 · 20초 · 힌트 없음")
            case .stage(let number):
                let stars = StageProgress.stars(number)
                stars > 0
                    ? Text("하트 \(hearts.count)/\(Hearts.maximum) · 최고 \(StarText.of(stars))")
                    : Text("하트 \(hearts.count)/\(Hearts.maximum)")
            case .online:
                let mine = model.sessionWins[.first] ?? 0
                let theirs = model.sessionWins[.second] ?? 0
                if mine + theirs > 0 {
                    Text("나  \(mine) : \(theirs)  상대")
                }
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(Theme.inkSoft)
        .accessibilityIdentifier("record")
    }

    private func seatName(_ seat: Seat) -> LocalizedStringKey {
        switch model.mode {
        case .practice, .daily:
            return "나"
        case .vsBot, .stage:
            return seat == .first ? "나" : "컴퓨터"
        case .twoPlayer:
            return seat == .first ? "플레이어 1" : "플레이어 2"
        case .online:
            return seat == .first ? "나" : "상대"
        }
    }

    private func isWinner(_ seat: Seat, _ result: RoundResult) -> Bool {
        switch result.outcome {
        case .firstWins?: return seat == .first
        case .secondWins?: return seat == .second
        default: return false
        }
    }

    /// "● 나   K♠ 7♦   풀하우스"
    private func handRow(seat: Seat, result: RoundResult) -> some View {
        HStack(spacing: 8) {
            TokenView(seat: seat)
                .frame(width: 16, height: 16)
            Text(seatName(seat))
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 4)
            if let pick = result.picks[seat], let value = result.values[seat] {
                pickText(pick)
                Text(value.category.label)
                    .font(.system(.subheadline, design: .serif, weight: .bold))
                    .foregroundStyle(isWinner(seat, result) ? Theme.accent : Theme.ink)
                    .frame(minWidth: 84, alignment: .trailing)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(seat == .first ? "hand-first" : "hand-second")
    }

    private func bestRow(_ result: RoundResult) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "star.fill")
                .font(.system(size: 12))
                .foregroundStyle(Theme.gold)
                .frame(width: 16, height: 16)
            Text("최고의 조합")
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Theme.inkSoft)
            Spacer(minLength: 4)
            pickText(result.bestPick)
            Text(result.bestValue.category.label)
                .font(.system(.subheadline, design: .serif, weight: .bold))
                .foregroundStyle(Theme.inkSoft)
                .frame(minWidth: 84, alignment: .trailing)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hand-best")
    }

    /// 고른 2장을 "K♠ 7♦"처럼 문양 색을 살려 쓴다.
    private func pickText(_ pick: Pick) -> some View {
        HStack(spacing: 6) {
            ForEach(pick.indices, id: \.self) { index in
                let card = model.deal.board[index]
                Text(verbatim: card.rankLabel + card.suit.glyph)
                    .foregroundStyle(Theme.color(for: card.suit))
                    .accessibilityLabel(Text(card.spokenName))
            }
        }
        .font(.system(.subheadline, design: .serif, weight: .semibold))
    }

    // MARK: - 2인 대전: 기기 넘기기

    private func handoffCover(_ seat: Seat) -> some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            VStack(spacing: 18) {
                TokenView(seat: seat)
                    .frame(width: 56, height: 56)

                (seat == .first ? Text("플레이어 1 차례") : Text("플레이어 2 차례"))
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.ink)

                Text("기기를 넘겨받은 뒤 눌러 주세요.\n앞사람이 놓은 말은 보이지 않습니다.")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.inkSoft)

                Button("준비됐어요") { model.acknowledgeHandoff() }
                    .buttonStyle(InkButtonStyle(filled: true))
                    .frame(maxWidth: 220)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 28)
        }
    }
}
