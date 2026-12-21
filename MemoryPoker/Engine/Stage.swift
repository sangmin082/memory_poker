import Foundation

/// 단계 도전의 한 단계.
/// 단계가 오를수록 외우는 시간이 줄고 목표가 높아진다. 10단계마다 컴퓨터를 이겨야 하는 보스 단계.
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
        // 20초에서 시작해 3단계마다 1초씩 줄고, 6초 아래로는 내려가지 않는다
        let seconds = max(6, 20 - (n - 1) / 3)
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
        return Stage(number: n, memorizeSeconds: seconds, goal: goal)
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
