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
        XCTAssertEqual(StageCatalog.all.count, 60)
        XCTAssertEqual(StageCatalog.stage(1).memorizeSeconds, 20)
        XCTAssertEqual(StageCatalog.stage(4).memorizeSeconds, 19)
        XCTAssertEqual(StageCatalog.stage(60).memorizeSeconds, 6)
        // 시간은 줄기만 한다
        let seconds = StageCatalog.all.map(\.memorizeSeconds)
        XCTAssertEqual(seconds, seconds.sorted(by: >))
        XCTAssertEqual(StageCatalog.stage(1).goal, .nearBest(gap: 2))
        XCTAssertEqual(StageCatalog.stage(15).goal, .nearBest(gap: 1))
        XCTAssertEqual(StageCatalog.stage(25).goal, .nearBest(gap: 0))
        XCTAssertEqual(StageCatalog.stage(45).goal, .exactBest)
        XCTAssertEqual(StageCatalog.stage(10).goal, .beatBot(.easy))
        XCTAssertEqual(StageCatalog.stage(20).goal, .beatBot(.normal))
        XCTAssertEqual(StageCatalog.stage(60).goal, .beatBot(.hard))
        XCTAssertEqual(StageCatalog.all.filter(\.isBoss).map(\.number), [10, 20, 30, 40, 50, 60])
        // 범위 밖은 끝으로 묶는다
        XCTAssertEqual(StageCatalog.stage(0).number, 1)
        XCTAssertEqual(StageCatalog.stage(99).number, 60)
    }

    func testTargetCategory() {
        let deal = sampleDeal()  // 최고: 풀하우스
        XCTAssertEqual(StageCatalog.stage(1).targetCategory(for: deal), .straight)      // 2단계 아래
        XCTAssertEqual(StageCatalog.stage(11).targetCategory(for: deal), .flush)        // 1단계 아래
        XCTAssertEqual(StageCatalog.stage(21).targetCategory(for: deal), .fullHouse)
        XCTAssertEqual(StageCatalog.stage(41).targetCategory(for: deal), .fullHouse)
        XCTAssertNil(StageCatalog.stage(10).targetCategory(for: deal))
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
        let late = StageCatalog.stage(41)
        XCTAssertTrue(StageOutcome.evaluate(stage: late, deal: deal, pick: Pick(3, 12)).cleared)
        // 같은 풀하우스여도 7 풀하우스는 최고의 조합이 아니다
        XCTAssertFalse(StageOutcome.evaluate(stage: late, deal: deal, pick: Pick(9, 12)).cleared)
        // 최고 족보 단계(21~39)는 7 풀하우스로도 깬다
        XCTAssertEqual(StageOutcome.evaluate(stage: StageCatalog.stage(21), deal: deal, pick: Pick(9, 12)),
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
