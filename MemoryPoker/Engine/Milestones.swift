import Foundation

/// 순위표에 올릴 점수와 업적 계산에 필요한 기록
public struct PlayerProgress: Equatable, Sendable {
    public var totalStars: Int
    /// 차례로 깬 단계 수 (0…240)
    public var clearedStages: Int
    public var maxStreak: Int
    public var perfectPuzzles: Int
    public var hardWins: Int

    public init(totalStars: Int = 0, clearedStages: Int = 0, maxStreak: Int = 0,
                perfectPuzzles: Int = 0, hardWins: Int = 0) {
        self.totalStars = totalStars
        self.clearedStages = clearedStages
        self.maxStreak = maxStreak
        self.perfectPuzzles = perfectPuzzles
        self.hardWins = hardWins
    }
}

/// Game Center 순위표. id는 App Store Connect에 등록한 것과 같아야 한다 (scripts/game_center.json).
public enum Leaderboard: String, CaseIterable, Sendable {
    case streak = "com.memorypoker.game.lb.streak"
    case stars = "com.memorypoker.game.lb.stars"

    public func score(_ progress: PlayerProgress) -> Int {
        switch self {
        case .streak: progress.maxStreak
        case .stars: progress.totalStars
        }
    }
}

/// Game Center 업적
public enum Achievement: String, CaseIterable, Sendable {
    case firstStage = "com.memorypoker.game.ach.firststage"
    case gate1 = "com.memorypoker.game.ach.gate1"
    case gate2 = "com.memorypoker.game.ach.gate2"
    case gate3 = "com.memorypoker.game.ach.gate3"
    case gate4 = "com.memorypoker.game.ach.gate4"
    case gate5 = "com.memorypoker.game.ach.gate5"
    case gate6 = "com.memorypoker.game.ach.gate6"
    case streak7 = "com.memorypoker.game.ach.streak7"
    case streak30 = "com.memorypoker.game.ach.streak30"
    case perfectPuzzle = "com.memorypoker.game.ach.perfectpuzzle"
    case hardWin = "com.memorypoker.game.ach.hardwin"

    /// 0…100
    public func percent(_ progress: PlayerProgress) -> Double {
        switch self {
        case .firstStage: ratio(progress.clearedStages, of: 1)
        case .gate1: gate(0, progress)
        case .gate2: gate(1, progress)
        case .gate3: gate(2, progress)
        case .gate4: gate(3, progress)
        case .gate5: gate(4, progress)
        case .gate6: gate(5, progress)
        case .streak7: ratio(progress.maxStreak, of: 7)
        case .streak30: ratio(progress.maxStreak, of: 30)
        case .perfectPuzzle: ratio(progress.perfectPuzzles, of: 1)
        case .hardWin: ratio(progress.hardWins, of: 1)
        }
    }

    /// 그 관의 40단계 중 몇 단계를 깼는가
    private func gate(_ tier: Int, _ progress: PlayerProgress) -> Double {
        ratio(progress.clearedStages - tier * StageCatalog.stagesPerTier, of: StageCatalog.stagesPerTier)
    }

    private func ratio(_ value: Int, of goal: Int) -> Double {
        Double(min(max(value, 0), goal)) / Double(goal) * 100
    }
}
