import Foundation
import Observation

enum GameMode: Hashable {
    /// 혼자서 최고의 조합 찾기
    case practice
    case vsBot(BotLevel)
    /// 한 기기로 둘이서
    case twoPlayer
    /// 방 코드로 만난 상대와 각자의 기기로
    case online
    /// 오늘의 퍼즐: 날짜마다 정해진 한 판 (퍼즐 번호)
    case daily(Int)
    /// 단계 도전 (단계 번호)
    case stage(Int)
}

/// 자리. 연습·컴퓨터 대전·온라인에서는 이 기기의 사람이 first, 상대가 second.
enum Seat: Hashable {
    case first, second

    var other: Seat { self == .first ? .second : .first }
}

enum Phase: Equatable {
    /// 카드가 덮인 채 시작을 기다린다
    case ready
    /// 16장 공개 (제한 시간)
    case memorize
    /// 공유 카드를 보고 말 2개를 놓는다
    case select(Seat)
    /// 2인 대전: 다음 사람에게 기기를 넘긴다
    case handoff(Seat)
    /// 온라인: 나는 골랐고 상대가 고르기를 기다린다
    case waitingForOpponent
    /// 카드 공개와 승패
    case reveal
}

/// 한 판의 결과
struct RoundResult: Equatable {
    let picks: [Seat: Pick]
    let values: [Seat: HandValue]
    /// 연습에서는 nil
    let outcome: Outcome?
    let bestValue: HandValue
    /// 최고의 조합이 되는 선택 하나 (누군가 찾았다면 그 선택)
    let bestPick: Pick
    /// 암기 위반(카드 공개 중 스크린샷)으로 판이 끝났다면 위반한 자리
    var forfeitedBy: Seat?
    /// 힌트나 다시 보기를 쓴 판 (전적에 넣지 않는다)
    var usedHint = false

    /// first 자리가 최고의 조합을 찾았는가
    var isPerfect: Bool { values[.first] == bestValue }
    /// 누구든 최고의 조합을 찾았는가
    var bestWasFound: Bool { values.values.contains(bestValue) }
}

enum GameSettings {
    /// 기본 공개 시간(초)
    static let defaultMemorizeSeconds = 20
}

/// 한 판의 진행을 관리한다: 암기 타이머, 말 놓기, 컴퓨터·온라인 상대의 선택, 공개, 전적 기록.
@MainActor
@Observable
final class GameModel {
    let mode: GameMode
    /// 공개 시간(초). 온라인에서는 방장이 정한 값을 따른다.
    private(set) var memorizeDuration: Double

    private(set) var deal: Deal
    private(set) var phase: Phase = .ready
    /// 암기 단계의 남은 시간(초)
    private(set) var remaining: Double = 0
    /// 지금 고르는 사람이 말을 놓은 칸 (최대 2칸, 놓은 순서)
    private(set) var selection: [Int] = []
    private(set) var result: RoundResult?
    /// 이 화면에 들어온 뒤의 승수 (2인 대전·온라인 점수판)
    private(set) var sessionWins: [Seat: Int] = [.first: 0, .second: 0]
    /// 2인 대전에서 이번 판에 먼저 고르는 쪽 (판마다 바뀐다)
    private(set) var firstSelector: Seat = .first
    /// 힌트로 알려 준 칸 (이 판의 최고 조합에 들어가는 카드 한 장의 자리)
    private(set) var hintCell: Int?
    /// "다시 보기"로 카드를 다시 공개하고 있는 중
    private(set) var isPeeking = false
    /// 이번 판에 다시 보기를 썼는가 (판마다 한 번)
    private(set) var peekUsed = false

    // 온라인
    /// 내가 이번 판 준비를 눌렀는가
    private(set) var isLocalReady = false
    /// 상대가 방을 나갔거나 연결이 끊겼다
    var opponentLeft = false

    @ObservationIgnored private var picks: [Seat: Pick] = [:]
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var rng: SplitMix64
    @ObservationIgnored private var roundIndex = 0
    /// UI 테스트·스크린샷용: 0보다 크면 판마다 (시드 + 판 번호)로 카드를 깐다
    @ObservationIgnored private let fixedSeed: Int
    @ObservationIgnored private let client: RoomClient?
    @ObservationIgnored private let isHost: Bool
    /// 상대가 준비를 누른 판 번호 (내가 아직 앞 판의 결과를 보고 있을 수 있다)
    @ObservationIgnored private var remoteReadyRound = -1

    init(mode: GameMode, client: RoomClient? = nil) {
        self.mode = mode
        self.client = client
        if let client, case .matched(let host) = client.state {
            isHost = host
        } else {
            isHost = false
        }

        let defaults = UserDefaults.standard
        let seconds = defaults.integer(forKey: "memorizeTime")
        memorizeDuration = Double(seconds > 0 ? seconds : GameSettings.defaultMemorizeSeconds)
        let seed = defaults.integer(forKey: "uiTestSeed")
        fixedSeed = seed

        var generator = SplitMix64(seed: seed > 0 ? UInt64(seed) : UInt64.random(in: 0...UInt64.max))
        deal = Deal.random(using: &generator)
        rng = generator

        // 오늘의 퍼즐은 모두 같은 조건: 그날의 카드, 20초 (UI 테스트는 시드와 설정 시간을 그대로 쓴다)
        if case .daily(let number) = mode, seed == 0 {
            deal = DailyPuzzle.deal(for: number)
            memorizeDuration = Double(GameSettings.defaultMemorizeSeconds)
        }
        // 단계 도전은 단계마다 카드 수와 시간이 정해져 있다 (UI 테스트는 설정 시간을 그대로 쓴다)
        if case .stage(let number) = mode {
            let stage = StageCatalog.stage(number)
            var stageGenerator = SplitMix64(seed: seed > 0 ? UInt64(seed) : UInt64.random(in: 0...UInt64.max))
            deal = Deal.random(using: &stageGenerator, boardSize: stage.cardCount)
            if seed == 0 {
                memorizeDuration = Double(stage.memorizeSeconds)
            }
        }

        if let client {
            client.onMessage = { [weak self] message in self?.receive(message) }
            client.onOpponentLeft = { [weak self] in self?.handleOpponentLeft() }
            client.send(OnlineMessage(kind: .hello, app: OnlineConfig.appID))
        }
    }

    // MARK: - 화면이 쓰는 상태

    var botLevel: BotLevel? {
        if case .vsBot(let level) = mode { return level }
        return nil
    }

    var isCardsFaceUp: Bool { phase == .memorize || phase == .reveal || isPeeking }

    /// 남은 시간 타이머가 돌고 있는가 (암기 단계 또는 다시 보기)
    var isTimerRunning: Bool { phase == .memorize || isPeeking }
    /// 지금 도는 타이머의 전체 길이(초)
    var timerDuration: Double { isPeeking ? MonetizationConfig.peekSeconds : memorizeDuration }

    var isCommunityVisible: Bool {
        switch phase {
        case .ready, .memorize: return false
        case .select, .handoff, .waitingForOpponent, .reveal: return true
        }
    }

    /// 지금 말을 놓고 있는 자리
    var selectingSeat: Seat? {
        if case .select(let seat) = phase { return seat }
        return nil
    }

    var canConfirm: Bool { selectingSeat != nil && selection.count == 2 && !isPeeking }

    /// 내가 놓고 확정한 말 (온라인에서 상대를 기다리는 동안 보여 준다)
    var confirmedPick: Pick? { picks[.first] }

    /// 힌트는 혼자 하는 모드(연습·컴퓨터 대전)에서만 쓴다. 사람끼리의 대전에서는 공정하지 않다.
    var allowsHints: Bool {
        switch mode {
        case .practice, .vsBot, .stage: return true
        case .twoPlayer, .online, .daily: return false
        }
    }

    /// 지금 힌트를 쓸 수 있는가 (고르는 단계, 판마다 한 번)
    var canUseHint: Bool { allowsHints && selectingSeat != nil && hintCell == nil && !isPeeking }

    /// 지금 다시 보기를 쓸 수 있는가 (고르는 단계, 판마다 한 번)
    var canPeek: Bool { allowsHints && selectingSeat != nil && !peekUsed && !isPeeking }

    /// 판의 카드를 정해진 시간 동안 다시 공개한다. 그동안은 말을 놓을 수 없다.
    func startPeek() {
        guard canPeek else { return }
        peekUsed = true
        isPeeking = true
        remaining = MonetizationConfig.peekSeconds
        Haptics.move()
        Sounds.play(.flip)

        let deadline = Date().addingTimeInterval(MonetizationConfig.peekSeconds)
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, !Task.isCancelled, self.isPeeking else { return }
                let left = deadline.timeIntervalSinceNow
                if left <= 0 {
                    self.endPeek()
                    return
                }
                if left <= 3, Int(left.rounded(.up)) != Int(self.remaining.rounded(.up)) {
                    Haptics.tap()
                    Sounds.play(.tick)
                }
                self.remaining = left
            }
        }
    }

    /// 다시 보기를 끝내고 카드를 덮는다 (시간이 끝났거나 "그만 보기").
    func endPeek() {
        guard isPeeking else { return }
        timerTask?.cancel()
        isPeeking = false
        remaining = 0
        Haptics.move()
        Sounds.play(.flip)
    }

    /// 이 판의 최고 조합에 들어가는 카드 한 장의 자리를 알려 준다.
    /// 이미 말을 놓은 칸이 최고 조합의 일부라면 그 짝이 되는 칸을 알려 준다.
    func useHint() {
        guard canUseHint else { return }
        let best = deal.best().picks
        let matching = best.first { pick in selection.contains { pick.contains($0) } } ?? best[0]
        hintCell = matching.indices.first { !selection.contains($0) } ?? matching.low
        Haptics.success()
    }

    // MARK: - 진행

    /// 시작 버튼. 온라인에서는 '준비'를 알리고, 둘 다 준비되면 방장이 판을 정해 함께 시작한다.
    func start() {
        guard phase == .ready else { return }
        // 단계 도전은 하트가 있어야 시작한다
        if stageNumber != nil, HeartStore.load().count == 0 { return }
        guard mode == .online else {
            startMemorize()
            return
        }
        guard !isLocalReady else { return }
        isLocalReady = true
        client?.send(OnlineMessage(kind: .ready, round: roundIndex))
        Haptics.tap()
        startOnlineRoundIfBothReady()
    }

    /// 오늘의 퍼즐 번호
    var dailyNumber: Int? {
        if case .daily(let number) = mode { return number }
        return nil
    }

    /// 단계 도전 번호
    var stageNumber: Int? {
        if case .stage(let number) = mode { return number }
        return nil
    }

    /// 단계 도전 결과 (공개 뒤에만)
    private(set) var stageOutcome: StageOutcome?

    private func startMemorize() {
        guard phase == .ready else { return }
        if let number = dailyNumber { DailyStore.markStarted(number) }
        if let number = stageNumber { StageProgress.beginAttempt(number) }
        phase = .memorize
        remaining = memorizeDuration
        Haptics.move()
        Sounds.play(.flip)

        let deadline = Date().addingTimeInterval(memorizeDuration)
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, !Task.isCancelled, self.phase == .memorize else { return }
                let left = deadline.timeIntervalSinceNow
                if left <= 0 {
                    self.finishMemorize()
                    return
                }
                // 마지막 3초는 초가 바뀔 때마다 톡톡
                if left <= 3, Int(left.rounded(.up)) != Int(self.remaining.rounded(.up)) {
                    Haptics.tap()
                    Sounds.play(.tick)
                }
                self.remaining = left
            }
        }
    }

    /// 시간이 끝났거나 "다 외웠어요"를 눌렀을 때: 카드를 덮고 공유 카드를 공개한다.
    func finishMemorize() {
        guard phase == .memorize else { return }
        timerTask?.cancel()
        remaining = 0
        selection = []
        phase = .select(firstSelector)
        Haptics.move()
        Sounds.play(.flip)
    }

    /// 칸을 눌러 말을 놓거나 치운다. 세 번째 칸을 누르면 먼저 놓은 말을 옮긴다.
    func toggle(_ index: Int) {
        guard selectingSeat != nil, !isPeeking, deal.board.indices.contains(index) else { return }
        if let position = selection.firstIndex(of: index) {
            selection.remove(at: position)
        } else {
            if selection.count == 2 { selection.removeFirst() }
            selection.append(index)
        }
        Haptics.tap()
        Sounds.play(.place)
    }

    func confirm() {
        guard let seat = selectingSeat, selection.count == 2, !isPeeking else { return }
        let pick = Pick(selection[0], selection[1])
        picks[seat] = pick
        selection = []

        switch mode {
        case .practice, .daily:
            reveal()
        case .stage(let number):
            // 보스 단계는 컴퓨터도 고른다
            if case .beatBot(let level) = StageCatalog.stage(number).goal {
                picks[.second] = Bot.choosePick(deal: deal, level: level, using: &rng)
            }
            reveal()
        case .vsBot(let level):
            picks[.second] = Bot.choosePick(deal: deal, level: level, using: &rng)
            reveal()
        case .twoPlayer:
            if picks.count == 2 {
                reveal()
            } else {
                phase = .handoff(seat.other)
                Haptics.move()
            }
        case .online:
            client?.send(OnlineMessage(kind: .pick, round: roundIndex, a: pick.low, b: pick.high))
            if picks[.second] != nil {
                reveal()
            } else {
                phase = .waitingForOpponent
                Haptics.move()
            }
        }
    }

    /// 2인 대전: 기기를 넘겨받은 사람이 준비됐다고 누른다.
    func acknowledgeHandoff() {
        guard case .handoff(let seat) = phase else { return }
        phase = .select(seat)
    }

    /// 한 판 더. 온라인에서는 곧바로 준비 상태가 되어 상대를 기다린다.
    func nextRound() {
        timerTask?.cancel()
        roundIndex += 1
        if fixedSeed > 0 {
            var generator = SplitMix64(seed: UInt64(fixedSeed + roundIndex))
            deal = Deal.random(using: &generator)
        } else {
            deal = Deal.random(using: &rng)
        }
        picks = [:]
        selection = []
        result = nil
        remaining = 0
        hintCell = nil
        isPeeking = false
        peekUsed = false
        isLocalReady = false
        if mode == .twoPlayer { firstSelector = firstSelector.other }
        phase = .ready
        if mode == .online { start() }
    }

    /// 화면을 떠날 때 타이머를 멈추고 방을 나간다.
    func stop() {
        timerTask?.cancel()
        client?.close()
    }

    // MARK: - 암기 위반

    /// 카드가 공개된 동안 스크린샷을 찍으면 그 판은 몰수패.
    func screenshotTaken() {
        guard phase == .memorize || isPeeking else { return }
        if mode == .online {
            client?.send(OnlineMessage(kind: .forfeit, round: roundIndex))
        }
        forfeit(by: .first)
    }

    private func forfeit(by seat: Seat) {
        timerTask?.cancel()
        remaining = 0
        isPeeking = false
        selection = []
        picks = [:]
        let best = deal.best()

        let outcome: Outcome?
        switch mode {
        case .practice, .twoPlayer, .daily, .stage:
            // 연습·오늘의 퍼즐은 승패가 없고, 한 기기 2인 대전은 누가 찍었는지 알 수 없어 무효로 한다
            outcome = nil
        case .vsBot, .online:
            outcome = seat == .first ? .secondWins : .firstWins
        }

        let roundResult = RoundResult(picks: [:], values: [:], outcome: outcome,
                                      bestValue: best.value, bestPick: best.picks[0], forfeitedBy: seat)
        result = roundResult
        phase = .reveal
        record(roundResult)
    }

    // MARK: - 온라인

    private func startOnlineRoundIfBothReady() {
        guard mode == .online, isHost, phase == .ready, isLocalReady, remoteReadyRound == roundIndex else { return }
        let seed = fixedSeed > 0 ? UInt64(fixedSeed + roundIndex) : UInt64.random(in: 0...UInt64.max)
        let seconds = Int(memorizeDuration)
        client?.send(OnlineMessage(kind: .deal, round: roundIndex, seed: String(seed), seconds: seconds))
        beginOnlineRound(seed: seed, seconds: seconds)
    }

    private func beginOnlineRound(seed: UInt64, seconds: Int) {
        var generator = SplitMix64(seed: seed)
        deal = Deal.random(using: &generator)
        memorizeDuration = Double(min(max(seconds, 3), 120))
        startMemorize()
    }

    private func receive(_ message: OnlineMessage) {
        guard mode == .online else { return }
        switch message.kind {
        case .hello:
            if message.app != OnlineConfig.appID {
                client?.fail(.wrongGame)
                handleOpponentLeft()
            }
        case .ready:
            guard let round = message.round else { return }
            remoteReadyRound = max(remoteReadyRound, round)
            startOnlineRoundIfBothReady()
        case .deal:
            // 판은 방장만 정한다
            guard !isHost, phase == .ready, isLocalReady, message.round == roundIndex,
                  let seed = message.seed.flatMap({ UInt64($0) }), let seconds = message.seconds else { return }
            beginOnlineRound(seed: seed, seconds: seconds)
        case .pick:
            guard message.round == roundIndex, picks[.second] == nil,
                  phase == .memorize || selectingSeat != nil || phase == .waitingForOpponent,
                  let a = message.a, let b = message.b, a != b,
                  deal.board.indices.contains(a), deal.board.indices.contains(b) else { return }
            picks[.second] = Pick(a, b)
            if phase == .waitingForOpponent { reveal() }
        case .forfeit:
            guard message.round == roundIndex,
                  phase == .memorize || selectingSeat != nil || phase == .waitingForOpponent else { return }
            forfeit(by: .second)
        }
    }

    private func handleOpponentLeft() {
        timerTask?.cancel()
        opponentLeft = true
    }

    // MARK: - 공개

    private func reveal() {
        guard let firstPick = picks[.first] else { return }
        let best = deal.best()
        var values: [Seat: HandValue] = [.first: deal.value(for: firstPick)]
        var outcome: Outcome?

        if let secondPick = picks[.second] {
            values[.second] = deal.value(for: secondPick)
            outcome = deal.outcome(first: firstPick, second: secondPick)
        }

        // 누군가 최고의 조합을 찾았다면 그 선택에 별을 붙인다
        let foundBest = [Seat.first, .second]
            .compactMap { picks[$0] }
            .first { best.picks.contains($0) }

        let roundResult = RoundResult(
            picks: picks,
            values: values,
            outcome: outcome,
            bestValue: best.value,
            bestPick: foundBest ?? best.picks[0],
            usedHint: hintCell != nil || peekUsed
        )
        result = roundResult
        phase = .reveal
        record(roundResult)
    }

    private func record(_ result: RoundResult) {
        switch mode {
        case .practice:
            if !result.usedHint {
                Stats.addPractice(perfect: result.forfeitedBy == nil && result.isPerfect)
            }
            finishFeedback(good: result.forfeitedBy == nil && result.isPerfect)
        case .vsBot(let level):
            guard let outcome = result.outcome else { return }
            if !result.usedHint {
                Stats.add(outcome, level: level)
            }
            feedback(for: outcome)
        case .twoPlayer:
            switch result.outcome {
            case .firstWins?: sessionWins[.first, default: 0] += 1
            case .secondWins?: sessionWins[.second, default: 0] += 1
            default: break
            }
            finishFeedback(good: result.forfeitedBy == nil)
        case .online:
            guard let outcome = result.outcome else { return }
            switch outcome {
            case .firstWins: sessionWins[.first, default: 0] += 1
            case .secondWins: sessionWins[.second, default: 0] += 1
            case .draw: break
            }
            feedback(for: outcome)
        case .daily(let number):
            DailyStore.finish(number, result: result)
            finishFeedback(good: result.forfeitedBy == nil && result.isPerfect)
        case .stage(let number):
            let outcome: StageOutcome
            if result.forfeitedBy == nil, let pick = result.picks[.first] {
                outcome = StageOutcome.evaluate(stage: StageCatalog.stage(number), deal: deal, pick: pick,
                                                botPick: result.picks[.second], usedHelp: result.usedHint)
            } else {
                outcome = StageOutcome(cleared: false, stars: 0)
            }
            stageOutcome = outcome
            StageProgress.finishAttempt(number, outcome: outcome)
            finishFeedback(good: outcome.cleared)
            if outcome.cleared { Sounds.play(.stamp, after: 0.12) }
        }
    }

    /// 별점 요청을 셀 만한 '기분 좋은 순간'인가
    var isGoodMoment: Bool {
        guard let result, result.forfeitedBy == nil, !result.usedHint else { return false }
        switch mode {
        case .practice, .daily: return result.isPerfect
        case .vsBot: return result.outcome == .firstWins
        case .stage: return stageOutcome?.stars == 3
        case .twoPlayer, .online: return false
        }
    }

    private func feedback(for outcome: Outcome) {
        switch outcome {
        case .firstWins: finishFeedback(good: true)
        case .secondWins: finishFeedback(good: false)
        case .draw:
            Haptics.move()
            Sounds.play(.flip)
        }
    }

    /// 판이 끝났을 때: 카드가 뒤집히는 소리 뒤에 결과 소리
    private func finishFeedback(good: Bool) {
        good ? Haptics.success() : Haptics.failure()
        Sounds.play(.flip)
        Sounds.play(good ? .win : .lose, after: 0.28)
    }
}
