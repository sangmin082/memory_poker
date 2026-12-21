import Foundation

/// 단계 도전의 한 단계.
/// 처음에는 카드 3장으로 아주 쉽게 시작해 16장까지 늘어나고, 16장이 된 뒤로는 외우는 시간이 줄어든다.
/// 목표도 점점 높아진다. 10단계마다 컴퓨터를 이겨야 하는 보스 단계.
public struct Stage: Hashable, Sendable {
    public enum Goal: Hashable, Sendable {
        /// 이 판의 최고 족보에서 gap 단계 아래까지 (0이면 최고 족보와 같은 족보)
        case nearBest(gap: Int)
        /// 이 판의 최고의 조합 그대로 (족보와 숫자까지)
        case exactBest
        /// 컴퓨터를 이긴다 (무승부는 실패)
        case beatBot(BotLevel)
    }

    public let number: Int
    /// 외울 카드 수 (3 → 4 → 6 → 8 → 12 → 16)
    public let cardCount: Int
    public let memorizeSeconds: Int
    public let goal: Goal

    public var isBoss: Bool {
        if case .beatBot = goal { return true }
        return false
    }

    /// 이 판에서 넘어야 하는 족보 (보스 단계는 nil)
    public func targetCategory(for deal: Deal) -> HandCategory? {
        let best = deal.best().value.category
        switch goal {
        case .nearBest(let gap):
            return HandCategory(rawValue: max(0, best.rawValue - gap))
        case .exactBest:
            return best
        case .beatBot:
            return nil
        }
    }
}

public enum StageCatalog {
    public static let count = 60

    public static func stage(_ number: Int) -> Stage {
        let n = min(max(number, 1), count)
        let cards: Int
        switch n {
        case ...2: cards = 3
        case ...4: cards = 4
        case ...6: cards = 6
        case ...10: cards = 8
        case ...20: cards = 12
        default: cards = 16
        }
        // 카드가 적을 때는 넉넉하게. 16장이 된 21단계부터는 20초에서 60단계 6초까지 줄어든다.
        let seconds: Int
        switch cards {
        case 3, 4: seconds = 10
        case 6: seconds = 12
        case 8: seconds = 15
        case 12: seconds = 18
        default: seconds = max(6, 20 - (n - 21) * 14 / 39)
        }
        let goal: Stage.Goal
        if n % 10 == 0 {
            goal = .beatBot(n == 10 ? .easy : n == 20 ? .normal : .hard)
        } else if n < 10 {
            goal = .nearBest(gap: 2)
        } else if n < 20 {
            goal = .nearBest(gap: 1)
        } else if n < 40 {
            goal = .nearBest(gap: 0)
        } else {
            goal = .exactBest
        }
        return Stage(number: n, cardCount: cards, memorizeSeconds: seconds, goal: goal)
    }

    public static var all: [Stage] { (1...count).map(stage) }
}

/// 단계 한 판의 결과
public struct StageOutcome: Hashable, Sendable {
    public let cleared: Bool
    /// 0(실패)…3. ★3 최고의 조합 그대로, ★2 최고 족보, ★1 목표만 넘김.
    /// 힌트·다시 보기를 썼으면 ★2까지.
    public let stars: Int

    public static func evaluate(stage: Stage, deal: Deal, pick: Pick, botPick: Pick? = nil,
                                usedHelp: Bool = false) -> StageOutcome {
        let mine = deal.value(for: pick)
        let best = deal.best().value

        let cleared: Bool
        switch stage.goal {
        case .nearBest, .exactBest:
            guard let target = stage.targetCategory(for: deal) else { return StageOutcome(cleared: false, stars: 0) }
            if case .exactBest = stage.goal {
                cleared = mine == best
            } else {
                cleared = mine.category >= target
            }
        case .beatBot:
            guard let botPick else { return StageOutcome(cleared: false, stars: 0) }
            cleared = deal.outcome(first: pick, second: botPick) == .firstWins
        }
        guard cleared else { return StageOutcome(cleared: false, stars: 0) }

        var stars = mine == best ? 3 : mine.category == best.category ? 2 : 1
        if usedHelp { stars = min(stars, 2) }
        return StageOutcome(cleared: true, stars: stars)
    }
}
