import XCTest
@testable import MemoryPokerCore

final class StageTests: XCTestCase {

    private func hand(_ text: String) -> [Card] {
        text.split(separator: " ").map { Card(String($0))! }
    }

    /// 공유 카드 K♠ K♥ 7♦ — 3번(K♦)+9번(7♣) 또는 3번+12번(7♠)이 K 풀하우스(최고),
    /// 9번+12번은 7 풀하우스, 3번+0번(2♠)은 K 트리플, 0번+1번(2♠ 3♥)은 K 원페어.
    private func sampleDeal() -> Deal {
        Deal(board: hand("2S 3H 5D KD 9C JS 4H 8D QC 7C 6H 2D 7S TC 3C AD"), community: hand("KS KH 7D"))
    }

    func testCatalogShape() {
        XCTAssertEqual(StageCatalog.count, 240)
        XCTAssertEqual(StageCatalog.all.count, 240)
        // 카드 수는 늘기만 한다
        let cards = StageCatalog.all.map(\.cardCount)
        XCTAssertEqual(cards, cards.sorted())
        // 관마다 40단계: 앞 20단계는 넉넉하게, 뒤 20단계는 빠르게
        for (tier, spec) in StageCatalog.tiers.enumerated() {
            let range = StageCatalog.stages(inTier: tier)
            XCTAssertEqual(range.count, 40)
            for number in range {
                let stage = StageCatalog.stage(number)
                XCTAssertEqual(stage.cardCount, spec.cards)
                XCTAssertEqual(StageCatalog.tier(of: number), tier)
                let isFast = number - range.lowerBound >= 20
                XCTAssertEqual(stage.memorizeSeconds, isFast ? spec.fastSeconds : spec.seconds, "\(number)단계")
            }
        }
        XCTAssertEqual(StageCatalog.stage(1).cardCount, 3)
        XCTAssertEqual(StageCatalog.stage(1).memorizeSeconds, 10)
        XCTAssertEqual(StageCatalog.stage(21).cardCount, 3)
        XCTAssertEqual(StageCatalog.stage(21).memorizeSeconds, 5)
        XCTAssertEqual(StageCatalog.stage(41).cardCount, 4)
        XCTAssertEqual(StageCatalog.stage(201).cardCount, 16)
        XCTAssertEqual(StageCatalog.stage(201).memorizeSeconds, 20)
        XCTAssertEqual(StageCatalog.stage(240).memorizeSeconds, 10)

        XCTAssertEqual(StageCatalog.stage(1).goal, .nearBest(gap: 2))
        XCTAssertEqual(StageCatalog.stage(21).goal, .nearBest(gap: 1))
        XCTAssertEqual(StageCatalog.stage(81).goal, .nearBest(gap: 1))
        XCTAssertEqual(StageCatalog.stage(101).goal, .nearBest(gap: 0))
        XCTAssertEqual(StageCatalog.stage(201).goal, .nearBest(gap: 0))
        XCTAssertEqual(StageCatalog.stage(221).goal, .exactBest)
        XCTAssertEqual(StageCatalog.stage(10).goal, .beatBot(.easy))
        XCTAssertEqual(StageCatalog.stage(90).goal, .beatBot(.normal))
        XCTAssertEqual(StageCatalog.stage(170).goal, .beatBot(.hard))
        XCTAssertEqual(StageCatalog.all.filter(\.isBoss).count, 24)
        // 범위 밖은 끝으로 묶는다
        XCTAssertEqual(StageCatalog.stage(0).number, 1)
        XCTAssertEqual(StageCatalog.stage(999).number, 240)
    }

    func testTargetCategory() {
        let deal = sampleDeal()  // 최고: 풀하우스
        XCTAssertEqual(StageCatalog.stage(1).targetCategory(for: deal), .straight)      // 2단계 아래
        XCTAssertEqual(StageCatalog.stage(21).targetCategory(for: deal), .flush)        // 1단계 아래
        XCTAssertEqual(StageCatalog.stage(101).targetCategory(for: deal), .fullHouse)
        XCTAssertEqual(StageCatalog.stage(221).targetCategory(for: deal), .fullHouse)
        XCTAssertNil(StageCatalog.stage(10).targetCategory(for: deal))
    }

    func testSmallBoards() {
        var rng = SplitMix64(seed: 9)
        for size in [3, 4, 6, 8, 12] {
            let deal = Deal.random(using: &rng, boardSize: size)
            XCTAssertEqual(deal.board.count, size)
            XCTAssertEqual(Set(deal.board + deal.community).count, size + 3)
            XCTAssertEqual(deal.picks.count, size * (size - 1) / 2)
            let best = deal.best()
            XCTAssertTrue(best.picks.allSatisfy { $0.high < size })
            // 컴퓨터도 작은 판에서 판 안의 칸만 고른다
            let pick = Bot.choosePick(deal: deal, level: .hard, using: &rng)
            XCTAssertTrue(pick.high < size)
        }
    }

    func testSixteenCardDealsAreUnchanged() {
        // 오늘의 퍼즐 등 16장 판은 판 크기를 넣기 전과 같은 카드가 나와야 한다
        var a = SplitMix64(seed: 3)
        var b = SplitMix64(seed: 3)
        XCTAssertEqual(Deal.random(using: &a), Deal.random(using: &b, boardSize: 16))
        XCTAssertEqual(DailyPuzzle.deal(for: 1).picks.count, 120)
    }

    func testTargetNeverGoesBelowHighCard() {
        var rng = SplitMix64(seed: 4)
        for _ in 0..<40 {
            let deal = Deal.random(using: &rng)
            for stage in StageCatalog.all where !stage.isBoss {
                XCTAssertNotNil(stage.targetCategory(for: deal))
            }
        }
    }

    func testStars() {
        let deal = sampleDeal()
        let early = StageCatalog.stage(1)
        XCTAssertEqual(StageOutcome.evaluate(stage: early, deal: deal, pick: Pick(3, 9)), StageOutcome(cleared: true, stars: 3))
        XCTAssertEqual(StageOutcome.evaluate(stage: early, deal: deal, pick: Pick(9, 12)), StageOutcome(cleared: true, stars: 2))
        // 트리플은 스트레이트(목표)에 못 미친다
        XCTAssertEqual(StageOutcome.evaluate(stage: early, deal: deal, pick: Pick(3, 0)), StageOutcome(cleared: false, stars: 0))
        // 도움을 쓰면 ★2까지
        XCTAssertEqual(StageOutcome.evaluate(stage: early, deal: deal, pick: Pick(3, 9), usedHelp: true),
                       StageOutcome(cleared: true, stars: 2))
    }

    func testExactBestNeedsTheExactHand() {
        let deal = sampleDeal()
        let late = StageCatalog.stage(221)
        XCTAssertTrue(StageOutcome.evaluate(stage: late, deal: deal, pick: Pick(3, 12)).cleared)
        // 같은 풀하우스여도 7 풀하우스는 최고의 조합이 아니다
        XCTAssertFalse(StageOutcome.evaluate(stage: late, deal: deal, pick: Pick(9, 12)).cleared)
        // 최고 족보 단계는 7 풀하우스로도 깬다
        XCTAssertEqual(StageOutcome.evaluate(stage: StageCatalog.stage(201), deal: deal, pick: Pick(9, 12)),
                       StageOutcome(cleared: true, stars: 2))
    }

    func testBossNeedsAWin() {
        let deal = sampleDeal()
        let boss = StageCatalog.stage(10)
        XCTAssertTrue(StageOutcome.evaluate(stage: boss, deal: deal, pick: Pick(3, 9), botPick: Pick(0, 1)).cleared)
        XCTAssertFalse(StageOutcome.evaluate(stage: boss, deal: deal, pick: Pick(0, 1), botPick: Pick(3, 9)).cleared)
        // 무승부는 실패
        XCTAssertFalse(StageOutcome.evaluate(stage: boss, deal: deal, pick: Pick(3, 9), botPick: Pick(3, 12)).cleared)
        XCTAssertFalse(StageOutcome.evaluate(stage: boss, deal: deal, pick: Pick(3, 9)).cleared)
    }
}

final class HeartsTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let step = Hearts.refillInterval

    func testStartsFull() {
        let hearts = Hearts()
        XCTAssertEqual(hearts.count, 5)
        XCTAssertTrue(hearts.isFull)
        XCTAssertNil(hearts.nextRefill(now: t0))
    }

    func testConsumeAndRefill() {
        var hearts = Hearts()
        XCTAssertTrue(hearts.consume(now: t0))
        XCTAssertEqual(hearts.count, 4)
        XCTAssertEqual(hearts.nextRefill(now: t0), t0.addingTimeInterval(step))

        XCTAssertEqual(hearts.refreshed(now: t0.addingTimeInterval(step - 1)).count, 4)
        XCTAssertEqual(hearts.refreshed(now: t0.addingTimeInterval(step)).count, 5)
        XCTAssertEqual(hearts.refreshed(now: t0.addingTimeInterval(step * 10)).count, 5)
    }

    func testRefillKeepsPartialProgress() {
        var hearts = Hearts()
        for _ in 0..<3 { hearts.consume(now: t0) }   // 2개, t0부터 셈
        let later = t0.addingTimeInterval(step * 1.5)
        hearts.refresh(now: later)
        XCTAssertEqual(hearts.count, 3)
        // 남은 절반만 더 기다리면 또 찬다
        XCTAssertEqual(hearts.nextRefill(now: later), t0.addingTimeInterval(step * 2))
    }

    func testCannotGoBelowZero() {
        var hearts = Hearts(count: 0, refillAnchor: t0)
        XCTAssertFalse(hearts.consume(now: t0))
        XCTAssertEqual(hearts.count, 0)
    }

    func testAddCapsAtMaximum() {
        var hearts = Hearts(count: 4, refillAnchor: t0)
        hearts.add(now: t0)
        XCTAssertEqual(hearts.count, 5)
        XCTAssertNil(hearts.refillAnchor)
        hearts.add(3, now: t0)
        XCTAssertEqual(hearts.count, 5)
    }

    func testClockRollbackRestartsCounting() {
        var hearts = Hearts(count: 2, refillAnchor: t0)
        hearts.refresh(now: t0.addingTimeInterval(-3600))
        XCTAssertEqual(hearts.count, 2)
        XCTAssertEqual(hearts.refillAnchor, t0.addingTimeInterval(-3600))
    }
}
