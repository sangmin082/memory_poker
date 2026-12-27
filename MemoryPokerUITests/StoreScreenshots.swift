import XCTest

/// App Store 제출용 스크린샷. 시드로 고정한 판에서 정해진 칸을 눌러 매번 같은 화면을 만든다.
/// store-screenshots 워크플로가 6.9" 시뮬레이터에서 이 클래스만 실행한다.
/// 언어는 TEST_RUNNER_STORE_LANG(ko/en/ja/zh-Hant)으로 고른다.
///
/// 시드 3: 공유 카드 A♦ A♥ Q♥, 9번(Q♠)·10번(A♣)이 A 풀하우스, 3번(K♣)·15번(K♠)은 투페어.
final class StoreScreenshots: XCTestCase {

    private var app: XCUIApplication!
    private let language = ProcessInfo.processInfo.environment["STORE_LANG"] ?? "ko"

    /// 화면 문구 (한국어, 영어, 일본어, 중국어 번체)
    private func t(_ ko: String, _ en: String, _ ja: String, _ zh: String) -> String {
        switch language {
        case "en": return en
        case "ja": return ja
        case "zh-Hant": return zh
        default: return ko
        }
    }

    private var languageArguments: [String] {
        let locale = ["en": "en_US", "ja": "ja_JP", "zh-Hant": "zh_TW"][language] ?? "ko_KR"
        return ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
    }

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = languageArguments + ["-uiTestSeed", "3", "-memorizeTime", "20", "-botLevel", "hard"]
        app.launch()
    }

    private func shot(_ name: String) {
        sleep(1) // 카드 뒤집기 애니메이션이 끝난 뒤 찍는다
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tapButton(_ text: String) {
        let element = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), "버튼 없음: \(text)")
        element.tap()
    }

    private func openTab(_ id: String) {
        let tab = app.buttons["tab-\(id)"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "탭 없음: \(id)")
        tab.tap()
    }

    private func tapCards(_ indices: [Int]) {
        for index in indices {
            let card = app.buttons["card-\(index)"]
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            card.tap()
        }
    }

    /// 단계 지도: 들판 관 25단계까지 깬 모습 (도장과 별)
    func test0_StageMap() {
        app.terminate()
        var stars: [String] = []
        for number in 1...25 {
            stars += ["-stage.stars.\(number)", number % 4 == 0 ? "2" : "3"]
        }
        app.launchArguments = languageArguments + ["-uiTestSeed", "3", "-uiTestHearts", "5",
                                          "-uiTestStageUnlocked", "26", "-stage.unlocked", "26"] + stars
        app.launch()
        openTab("stages")
        XCTAssertTrue(app.buttons["stage-26"].waitForExistence(timeout: 5))
        sleep(1)
        shot("0 단계 지도")
    }

    func test1_Home() {
        openTab("play")
        XCTAssertTrue(app.staticTexts[t("기억 포커", "Memory Poker", "記憶ポーカー", "記憶撲克")].waitForExistence(timeout: 5))
        shot("1 홈")
    }

    func test2_Memorize() {
        openTab("play")
        tapButton(t("컴퓨터 대전", "vs Computer", "コンピューター対戦", "電腦對戰"))
        tapButton(t("카드 공개", "Reveal cards", "カードを見る", "翻牌"))
        shot("2 16장 외우기")
    }

    func test3_Select() {
        openTab("play")
        tapButton(t("컴퓨터 대전", "vs Computer", "コンピューター対戦", "電腦對戰"))
        tapButton(t("카드 공개", "Reveal cards", "カードを見る", "翻牌"))
        tapButton(t("다 외웠어요", "I've got it", "覚えました", "記好了"))
        tapCards([9, 10])
        shot("3 말 놓기")
    }

    func test4_Reveal() {
        openTab("versus")
        tapButton(t("함께 하기", "Two Players", "ふたりで遊ぶ", "雙人同樂"))
        tapButton(t("카드 공개", "Reveal cards", "カードを見る", "翻牌"))
        tapButton(t("다 외웠어요", "I've got it", "覚えました", "記好了"))
        tapCards([3, 15])
        tapButton(t("선택 완료", "Confirm", "決定", "確定"))
        tapButton(t("준비됐어요", "I'm ready", "準備できました", "我準備好了"))
        tapCards([9, 10])
        tapButton(t("선택 완료", "Confirm", "決定", "確定"))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", t("한 판 더", "Play again", "もう1回", "再來一局"))).firstMatch.waitForExistence(timeout: 5))
        shot("4 공개와 승패")
    }

    func test5_Rules() {
        openTab("more")
        tapButton(t("규칙과 족보 보기", "Rules and hand rankings", "ルールと役を見る", "查看規則與牌型"))
        XCTAssertTrue(app.staticTexts[t("규칙과 족보", "Rules & Rankings", "ルールと役", "規則與牌型")].waitForExistence(timeout: 5))
        shot("5 규칙과 족보")
    }
}
