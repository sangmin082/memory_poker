import Foundation

/// 단계 도전의 한 단계.
/// 외울 카드 3장부터 16장까지 6개의 관(구간)을 차례로 오른다. 관마다 40단계로, 앞 20단계는 넉넉한 시간,
/// 뒤 20단계는 빠른 시간. 목표는 갈수록 높아지고, 10단계마다 컴퓨터를 이겨야 하는 보스 단계.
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
    /// 외울 카드 수 (관마다 3 → 4 → 6 → 8 → 12 → 16)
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
    /// 관(구간) 하나에 40단계: 앞 20단계는 넉넉한 시간, 뒤 20단계는 빠른 시간
    public static let stagesPerTier = 40
    /// 관마다 (외울 카드 수, 넉넉한 시간, 빠른 시간)
    public static let tiers: [(cards: Int, seconds: Int, fastSeconds: Int)] = [
        (3, 10, 5), (4, 12, 6), (6, 14, 7), (8, 16, 8), (12, 18, 9), (16, 20, 10),
    ]
    public static var count: Int { tiers.count * stagesPerTier }

    public static func stage(_ number: Int) -> Stage {
        let n = min(max(number, 1), count)
        let tier = (n - 1) / stagesPerTier
        let position = (n - 1) % stagesPerTier + 1
        let isFast = position > stagesPerTier / 2
        let spec = tiers[tier]

        let goal: Stage.Goal
        if position % 10 == 0 {
            goal = .beatBot(tier < 2 ? .easy : tier < 4 ? .normal : .hard)
        } else if tier == tiers.count - 1 && isFast {
            goal = .exactBest
        } else {
            // 관이 오를수록, 같은 관에서도 빠른 구간이면 목표가 한 단계 높아진다
            let base = [2, 2, 1, 1, 0, 0][tier]
            goal = .nearBest(gap: max(0, base - (isFast ? 1 : 0)))
        }
        return Stage(number: n, cardCount: spec.cards,
                     memorizeSeconds: isFast ? spec.fastSeconds : spec.seconds, goal: goal)
    }

    public static var all: [Stage] { (1...count).map(stage) }

    /// 몇 번째 관인가 (0부터)
    public static func tier(of number: Int) -> Int {
        (min(max(number, 1), count) - 1) / stagesPerTier
    }

    public static func stages(inTier tier: Int) -> ClosedRange<Int> {
        (tier * stagesPerTier + 1)...((tier + 1) * stagesPerTier)
    }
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
