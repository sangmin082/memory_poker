import XCTest

/// 시뮬레이터에서 실제로 앱을 눌러 보며 주요 흐름을 확인하고 스크린샷을 남긴다.
/// 스크린샷은 xcresult 첨부로 저장되어 ui-tests 워크플로가 아티팩트로 올린다.
///
/// `-uiTestSeed 3`으로 판을 고정한다. 3번 판은 공유 카드가 A♦ A♥ Q♥이고
/// 9번 칸(Q♠)과 10번 칸(A♣)을 고르면 A 풀하우스 — 이 판의 유일한 최고 조합이다.
/// 다음 판(시드 4)은 공유 카드 2♥ 6♥ K♠, 0번·1번 칸(8♠ Q♠)을 고르면 하이카드.
final class PlaythroughTests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        launch(language: "ko", memorizeTime: 3)
    }

    // MARK: - 도우미

    private func launch(language: String, memorizeTime: Int, hints: Int = 3, freePeek: Bool = false) {
        let locale = language == "ko" ? "ko_KR" : "en_US"
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                               "-uiTestSeed", "3", "-memorizeTime", "\(memorizeTime)",
                               "-hintCount", "\(hints)"]
        if freePeek { app.launchArguments += ["-uiTestFreePeek", "YES"] }
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func tapButton(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = button(containing: text)
        XCTAssertTrue(element.waitForExistence(timeout: 5), "버튼 없음: \(text)", file: file, line: line)
        element.tap()
    }

    /// 아래 탭으로 이동
    private func openTab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier BEGINSWITH 'tab-'", name)).firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "탭 없음: \(name)", file: file, line: line)
        tab.tap()
    }

    private var status: XCUIElement { app.staticTexts["status"] }

    private func card(_ index: Int) -> XCUIElement { app.buttons["card-\(index)"] }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// status 문구가 바뀔 때까지 기다린다.
    private func waitForStatus(_ text: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            if status.exists, status.label == text { return }
            usleep(200_000)
        }
        XCTFail("status가 '\(text)'가 되지 않았습니다 (지금: \(status.exists ? status.label : "없음"))", file: file, line: line)
    }

    private func tapCards(_ indices: [Int]) {
        for index in indices {
            XCTAssertTrue(card(index).waitForExistence(timeout: 5))
            card(index).tap()
        }
    }

    // MARK: - 시나리오

    func test1_HomeAndRules() {
        // 첫 탭은 단계 지도
        XCTAssertTrue(app.buttons["stage-1"].waitForExistence(timeout: 5))
        shot("00 첫 화면 단계 지도")
        openTab("게임")
        XCTAssertTrue(app.staticTexts["기억 포커"].waitForExistence(timeout: 5))
        shot("01 홈")

        openTab("더보기")
        tapButton("규칙과 족보 보기")
        XCTAssertTrue(app.staticTexts["규칙과 족보"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["스트레이트 플러시"].exists)
        shot("02 규칙과 족보")
        tapButton("닫기")
        XCTAssertTrue(button(containing: "규칙과 족보 보기").waitForExistence(timeout: 5))
    }

    /// 연습: 타이머가 끝나면 카드가 덮이고, 최고의 조합을 고르면 '완벽'.
    func test2_Practice() {
        openTab("게임")
        tapButton("연습")
        waitForStatus("카드 16장을 외울 준비")
        XCTAssertEqual(card(9).label, "뒤집힌 카드")
        XCTAssertFalse(element("community-0").exists, "공유 카드는 아직 공개되면 안 됩니다")
        shot("03 연습 시작 전")

        tapButton("카드 공개")
        waitForStatus("카드를 외우세요")
        XCTAssertEqual(card(9).label, "스페이드 Q")
        XCTAssertEqual(card(10).label, "클로버 A")
        XCTAssertFalse(element("community-0").exists)
        shot("04 암기 중")

        // 3초 타이머가 끝나면 저절로 고르기 단계로 넘어간다
        waitForStatus("카드 2장을 고르세요")
        XCTAssertEqual(card(9).label, "뒤집힌 카드")
        XCTAssertEqual(element("community-0").label, "다이아몬드 A")
        shot("05 공유 카드 공개")

        XCTAssertFalse(button(containing: "선택 완료").isEnabled)
        tapCards([9, 10])
        XCTAssertEqual(card(9).label, "뒤집힌 카드, 말 놓음")
        XCTAssertTrue(button(containing: "선택 완료").isEnabled)
        shot("06 말 2개 배치")

        tapButton("선택 완료")
        waitForStatus("완벽! 최고의 조합입니다")
        XCTAssertTrue(card(9).label.contains("스페이드 Q"))
        XCTAssertTrue(element("hand-first").label.contains("풀하우스"), element("hand-first").label)
        XCTAssertFalse(element("hand-best").exists, "최고의 조합을 찾았으면 따로 보여 주지 않습니다")
        shot("07 연습 결과: 완벽")

        // 다음 판: 일부러 낮은 조합을 고른다
        tapButton("한 판 더")
        waitForStatus("카드 16장을 외울 준비")
        XCTAssertTrue(app.staticTexts["record"].label.contains("1/1"), app.staticTexts["record"].label)
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("카드 2장을 고르세요")
        tapCards([0, 1])
        tapButton("선택 완료")
        waitForStatus("아쉬워요, 더 높은 조합이 있었어요")
        XCTAssertTrue(element("hand-first").label.contains("하이카드"), element("hand-first").label)
        XCTAssertTrue(element("hand-best").label.contains("트리플"), element("hand-best").label)
        shot("08 연습 결과: 더 높은 조합이 있었음")
    }

    /// 컴퓨터 대전: 세 번째 칸을 누르면 먼저 놓은 말이 옮겨 가고, 최고의 조합을 고르면 지지 않는다.
    func test3_VsComputerHard() {
        openTab("게임")
        tapButton("어려움")
        tapButton("컴퓨터 대전")
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("카드 2장을 고르세요")

        tapCards([0, 9, 10])
        XCTAssertEqual(card(0).label, "뒤집힌 카드", "먼저 놓은 말은 치워져야 합니다")
        XCTAssertEqual(card(9).label, "뒤집힌 카드, 말 놓음")
        XCTAssertEqual(card(10).label, "뒤집힌 카드, 말 놓음")

        // 놓은 말을 다시 누르면 치워진다
        tapCards([10])
        XCTAssertEqual(card(10).label, "뒤집힌 카드")
        XCTAssertFalse(button(containing: "선택 완료").isEnabled)
        tapCards([10])
        shot("09 컴퓨터 대전: 고르는 중")

        tapButton("선택 완료")
        XCTAssertTrue(button(containing: "한 판 더").waitForExistence(timeout: 5))
        XCTAssertTrue(element("hand-second").exists, "컴퓨터의 조합이 보여야 합니다")
        XCTAssertTrue(["승리!", "무승부"].contains(status.label), "최고의 조합으로 졌습니다: \(status.label)")
        shot("10 컴퓨터 대전 결과: \(status.label)")

        tapButton("한 판 더")
        waitForStatus("카드 16장을 외울 준비")
        XCTAssertTrue(app.staticTexts["record"].waitForExistence(timeout: 5))
        shot("11 전적: \(app.staticTexts["record"].label)")
    }

    /// 함께 하기: 기기를 넘길 때 앞사람의 말이 보이지 않아야 한다.
    func test4_TwoPlayer() {
        openTab("대전")
        XCTAssertTrue(button(containing: "온라인 대전").waitForExistence(timeout: 5))
        shot("01c 대전 탭")
        tapButton("함께 하기")
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("플레이어 1이 고를 차례")

        tapCards([3, 15])   // K♣ K♠ → 투페어
        tapButton("선택 완료")
        XCTAssertTrue(app.staticTexts["플레이어 2 차례"].waitForExistence(timeout: 5))
        shot("12 기기 넘기기")

        tapButton("준비됐어요")
        waitForStatus("플레이어 2가 고를 차례")
        XCTAssertEqual(card(3).label, "뒤집힌 카드", "앞사람이 놓은 말이 보이면 안 됩니다")
        XCTAssertEqual(card(15).label, "뒤집힌 카드")
        tapCards([9, 10])   // Q♠ A♣ → 풀하우스
        tapButton("선택 완료")

        waitForStatus("플레이어 2 승리!")
        XCTAssertTrue(element("hand-first").label.contains("투페어"), element("hand-first").label)
        XCTAssertTrue(element("hand-second").label.contains("풀하우스"), element("hand-second").label)
        shot("13 함께 하기 결과")

        // 다음 판은 플레이어 2가 먼저 고른다
        tapButton("한 판 더")
        // 결과 화면이 막 뜬 직후의 탭은 가끔 씹힌다: 그대로면 한 번 더 누른다
        sleep(3)
        if status.label != "카드 16장을 외울 준비", button(containing: "한 판 더").exists {
            button(containing: "한 판 더").tap()
        }
        waitForStatus("카드 16장을 외울 준비")
        XCTAssertTrue(app.staticTexts["record"].label.contains("0 : 1"), app.staticTexts["record"].label)
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("플레이어 2가 고를 차례")
        shot("14 둘째 판: 플레이어 2 먼저")
    }

    /// 힌트: 이미 놓은 칸(9번)의 짝인 10번을 알려 준다. 힌트를 쓴 판은 전적에 넣지 않는다.
    func test6_Hint() {
        app.terminate()
        launch(language: "ko", memorizeTime: 3, hints: 1)

        openTab("게임")
        tapButton("연습")
        waitForStatus("카드 16장을 외울 준비")
        let recordBefore = app.staticTexts["record"].exists ? app.staticTexts["record"].label : ""
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("카드 2장을 고르세요")

        let hint = app.buttons["hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertTrue(hint.label.contains("힌트 1"), hint.label)

        tapCards([9])
        hint.tap()
        XCTAssertTrue(app.staticTexts["별 표시가 힌트입니다"].waitForExistence(timeout: 5))
        XCTAssertEqual(card(10).label, "뒤집힌 카드, 힌트")
        XCTAssertEqual(card(9).label, "뒤집힌 카드, 말 놓음")
        shot("18 힌트")

        tapCards([10])
        tapButton("선택 완료")
        waitForStatus("완벽! 최고의 조합입니다")
        XCTAssertTrue(app.staticTexts["힌트나 다시 보기를 쓴 판은 전적에 넣지 않습니다"].exists)

        tapButton("한 판 더")
        waitForStatus("카드 16장을 외울 준비")
        let recordAfter = app.staticTexts["record"].exists ? app.staticTexts["record"].label : ""
        XCTAssertEqual(recordAfter, recordBefore, "힌트를 쓴 판이 전적에 들어갔습니다")
    }

    /// 힌트가 떨어지면 광고 버튼으로 바뀐다 (테스트에서는 광고가 꺼져 있어 누를 수 없다).
    func test6b_HintsRunOut() {
        app.terminate()
        launch(language: "ko", memorizeTime: 3, hints: 0)

        openTab("게임")
        tapButton("컴퓨터 대전")
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("카드 2장을 고르세요")
        let hint = app.buttons["hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertTrue(hint.label.contains("광고"), hint.label)
        XCTAssertFalse(hint.isEnabled)
        shot("19 힌트 소진")
    }

    /// 다시 보기: 카드가 다시 공개되는 동안은 말을 놓을 수 없고, 끝나면 덮인다. 판마다 한 번.
    /// (실제로는 보상형 광고를 본 뒤 시작한다. 테스트에서는 -uiTestFreePeek로 광고를 건너뛴다.)
    func test6c_Peek() {
        app.terminate()
        launch(language: "ko", memorizeTime: 3, freePeek: true)

        openTab("게임")
        tapButton("컴퓨터 대전")
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("카드 2장을 고르세요")
        tapCards([9])

        let peek = app.buttons["peek"]
        XCTAssertTrue(peek.waitForExistence(timeout: 5))
        XCTAssertTrue(peek.label.contains("10초 다시 보기"), peek.label)
        peek.tap()
        waitForStatus("카드를 다시 보는 중")
        XCTAssertTrue(card(10).label.contains("클로버 A"), card(10).label)
        XCTAssertTrue(card(9).label.contains("스페이드 Q"), card(9).label)
        XCTAssertFalse(card(10).isEnabled, "다시 보는 동안에는 말을 놓을 수 없어야 합니다")
        XCTAssertFalse(button(containing: "선택 완료").isEnabled)
        XCTAssertTrue(app.staticTexts["timer"].exists)
        shot("19b 다시 보기")

        // "그만 보기"로 일찍 덮을 수 있고, 놓아 둔 말은 그대로다
        tapButton("그만 보기")
        waitForStatus("카드 2장을 고르세요")
        XCTAssertEqual(card(9).label, "뒤집힌 카드, 말 놓음")
        XCTAssertEqual(card(10).label, "뒤집힌 카드")
        XCTAssertFalse(app.buttons["peek"].exists, "다시 보기는 판마다 한 번입니다")

        tapCards([10])
        tapButton("선택 완료")
        XCTAssertTrue(button(containing: "한 판 더").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["힌트나 다시 보기를 쓴 판은 전적에 넣지 않습니다"].exists)
    }

    /// 사람끼리의 대전에는 힌트가 없다.
    func test7_NoHintInTwoPlayer() {
        openTab("대전")
        tapButton("함께 하기")
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("플레이어 1이 고를 차례")
        XCTAssertFalse(app.buttons["hint"].exists)
        XCTAssertFalse(app.buttons["peek"].exists)
    }

    func test8_StoreSheet() {
        openTab("더보기")
        XCTAssertTrue(app.buttons["open-store"].waitForExistence(timeout: 5))
        shot("01d 더보기 탭")
        app.buttons["open-store"].tap()
        XCTAssertTrue(button(containing: "구매 복원").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["store-buy"].exists)
        shot("31 광고 제거")
        tapButton("닫기")
    }

    /// 오늘의 퍼즐: 힌트 없이 한 판, 결과 공유 버튼, 다시 들어오면 기록 화면.
    /// 퍼즐 번호는 실행할 때마다 달라서 이전 실행의 기록과 섞이지 않는다.
    func test9_Daily() {
        let number = 100_000 + Int(Date().timeIntervalSince1970) % 800_000
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                               "-uiTestSeed", "3", "-memorizeTime", "3", "-uiTestDailyNumber", "\(number)"]
        app.launch()

        openTab("게임")
        let daily = button(containing: "오늘의 퍼즐")
        XCTAssertTrue(daily.waitForExistence(timeout: 5))
        XCTAssertTrue(daily.label.contains("#\(number)"), daily.label)
        daily.tap()
        waitForStatus("카드 16장을 외울 준비")
        XCTAssertTrue(app.staticTexts["오늘의 퍼즐 #\(number)"].exists)
        shot("32 오늘의 퍼즐 시작")

        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("카드 2장을 고르세요")
        XCTAssertFalse(app.buttons["hint"].exists, "오늘의 퍼즐에는 힌트가 없습니다")
        XCTAssertFalse(app.buttons["peek"].exists)
        tapCards([9, 10])
        tapButton("선택 완료")
        waitForStatus("완벽! 최고의 조합입니다")
        XCTAssertTrue(app.buttons["daily-share"].exists)
        XCTAssertFalse(button(containing: "한 판 더").exists, "오늘의 퍼즐은 한 판뿐입니다")
        shot("33 오늘의 퍼즐 결과")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        let done = button(containing: "완료")
        XCTAssertTrue(done.waitForExistence(timeout: 5), "첫 화면에 완료 표시가 없습니다")
        XCTAssertTrue(done.label.contains("연속 1일"), done.label)

        done.tap()
        let result = app.staticTexts["daily-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5), "기록 화면이 나오지 않았습니다")
        XCTAssertTrue(result.label.contains("풀하우스"), result.label)
        XCTAssertTrue(result.label.contains("최고의 조합"), result.label)
        XCTAssertTrue(app.buttons["daily-share"].exists)
        XCTAssertTrue(app.buttons["daily-share-text"].exists)
        XCTAssertFalse(button(containing: "카드 공개").exists, "같은 날 다시 할 수 없어야 합니다")
        shot("34 오늘의 퍼즐 기록")
        app.buttons["daily-share"].tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 20), "공유 창이 뜨지 않았습니다")
        shot("34b 결과 그림 공유")
    }

    /// 카드를 공개한 뒤 나가면 그날 퍼즐은 쓴 것으로 친다 (나갔다 들어와서 다시 외우는 것을 막는다).
    func test9b_DailyAbandon() {
        let number = 900_001 + Int(Date().timeIntervalSince1970) % 90_000
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                               "-uiTestSeed", "3", "-memorizeTime", "20", "-uiTestDailyNumber", "\(number)"]
        app.launch()

        openTab("게임")
        tapButton("오늘의 퍼즐")
        tapButton("카드 공개")
        waitForStatus("카드를 외우세요")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        tapButton("오늘의 퍼즐")
        let result = app.staticTexts["daily-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "끝까지 하지 못함")
    }

    /// 단계 도전: 1단계는 카드 3장으로 아주 쉽고, 깨면 다음 단계가 열린다.
    /// 시드 3: 3장 판은 2♥ 4♥ 8♣ / 공유 K♣ 10♣ 3♠ → 전부 하이카드, 1·2번(4♥ 8♣)이 최고.
    func test10_Stages() {
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                               "-uiTestSeed", "3", "-memorizeTime", "3", "-uiTestHearts", "5"]
        app.launch()

        openTab("단계")
        let first = app.buttons["stage-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.isEnabled)
        XCTAssertFalse(app.buttons["stage-2"].isEnabled, "2단계는 잠겨 있어야 합니다")
        XCTAssertTrue(app.staticTexts["제1관"].exists)
        shot("35 단계 지도")

        first.tap()
        waitForStatus("카드 3장을 외울 준비")
        XCTAssertTrue(app.staticTexts["1단계"].exists)
        XCTAssertTrue(app.staticTexts["목표: 하이카드 이상 · 3초"].exists)
        XCTAssertTrue(card(2).exists)
        XCTAssertFalse(card(3).exists, "1단계는 카드가 3장이어야 합니다")
        tapButton("카드 공개")
        shot("35b 1단계 카드 3장")
        // 3초가 끝나면 저절로 고르기로 넘어간다 (스크린샷 중에 끝나는 버튼을 누르면 카드가 눌릴 수 있다)
        waitForStatus("카드 2장을 고르세요")
        tapCards([1, 2])
        tapButton("선택 완료")
        waitForStatus("단계 성공")
        XCTAssertTrue(app.staticTexts["★★★ · 다음 단계가 열렸습니다"].exists)

        tapButton("다음 단계")
        XCTAssertTrue(app.staticTexts["2단계"].waitForExistence(timeout: 5))
        waitForStatus("카드 3장을 외울 준비")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        let second = app.buttons["stage-2"]
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertTrue(second.isEnabled, "1단계를 깨면 2단계가 열려야 합니다")
        shot("38 단계 지도 진행")
    }

    /// 16장 단계(제6관, 201단계): 실패하면 하트를 잃고, 다시 해서 깨면 다음 단계가 열린다.
    /// 시드 3의 16장 판은 공유 A♦ A♥ Q♥, 9·10번(Q♠ A♣)이 A 풀하우스.
    /// 지도 풍경: 관마다 다른 숲 (들판 · 숲 · 소나무 · 단풍 · 바위 고개 · 눈)
    func test10d_MapScenery() {
        for (number, name) in [(26, "들판"), (66, "숲"), (106, "소나무 숲"), (146, "단풍"), (186, "바위 고개"), (226, "눈")] {
            app.terminate()
            app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                                   "-uiTestSeed", "3", "-uiTestHearts", "5",
                                   "-uiTestStageUnlocked", "\(number)", "-stage.unlocked", "\(number)"]
            app.launch()
            openTab("단계")
            XCTAssertTrue(app.buttons["stage-\(number)"].waitForExistence(timeout: 5))
            sleep(1)
            shot("35d 지도 풍경 \(name)")
        }
    }

    func test10c_SixteenCardStage() {
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                               "-uiTestSeed", "3", "-memorizeTime", "3", "-uiTestHearts", "5",
                               "-uiTestStageUnlocked", "201"]
        app.launch()

        openTab("단계")
        let stage = app.buttons["stage-201"]
        XCTAssertTrue(stage.waitForExistence(timeout: 5), "지도가 지금 단계로 이동하지 않았습니다")
        XCTAssertTrue(app.staticTexts["제6관"].exists)
        shot("35c 제6관")
        stage.tap()
        waitForStatus("카드 16장을 외울 준비")
        XCTAssertTrue(app.staticTexts["목표: 풀하우스 이상 · 3초"].exists)

        // 실패: 2♥ 4♥는 A 원페어
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("카드 2장을 고르세요")
        tapCards([0, 1])
        tapButton("선택 완료")
        waitForStatus("단계 실패")
        XCTAssertTrue(app.staticTexts["하트 1개를 잃었습니다 · 남은 하트 4개"].exists)
        shot("36 단계 실패")

        tapButton("다시 하기")
        waitForStatus("카드 16장을 외울 준비")
        tapButton("카드 공개")
        tapButton("다 외웠어요")
        waitForStatus("카드 2장을 고르세요")
        tapCards([9, 10])
        tapButton("선택 완료")
        waitForStatus("단계 성공")
        XCTAssertTrue(app.staticTexts["★★★ · 다음 단계가 열렸습니다"].exists)
        shot("37 단계 성공")

        tapButton("다음 단계")
        XCTAssertTrue(app.staticTexts["202단계"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let next = app.buttons["stage-202"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertTrue(next.isEnabled, "201단계를 깨면 202단계가 열려야 합니다")
        XCTAssertEqual(element("hearts").label, "하트 4개")
    }

    /// 하트: 카드를 공개한 뒤 나가면 하트를 잃고, 하트가 없으면 광고로 받아야 시작할 수 있다.
    func test10b_Hearts() {
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                               "-uiTestSeed", "3", "-memorizeTime", "20", "-uiTestHearts", "1",
                               "-uiTestFreeHeart", "YES"]
        app.launch()

        openTab("단계")
        app.buttons["stage-1"].tap()
        tapButton("카드 공개")
        waitForStatus("카드를 외우세요")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(element("lost-heart").waitForExistence(timeout: 5), "나간 판의 하트를 빼지 않았습니다")
        XCTAssertEqual(element("hearts").label, "하트 0개")
        shot("39 하트 없음")

        app.buttons["stage-1"].tap()
        waitForStatus("카드 3장을 외울 준비")
        XCTAssertFalse(button(containing: "카드 공개").exists, "하트가 없으면 시작할 수 없어야 합니다")
        tapButton("광고 보고 하트 1개 받기")
        XCTAssertTrue(button(containing: "카드 공개").waitForExistence(timeout: 5))
    }

    func test5_English() {
        app.terminate()
        launch(language: "en", memorizeTime: 3)
        openTab("Play")
        XCTAssertTrue(app.staticTexts["Memory Poker"].waitForExistence(timeout: 5))
        shot("15 English home")

        openTab("More")
        tapButton("Rules and hand rankings")
        XCTAssertTrue(app.staticTexts["Full House"].waitForExistence(timeout: 5))
        shot("16 English rules")
        tapButton("Close")

        openTab("Play")
        tapButton("vs Computer")
        tapButton("Reveal cards")
        waitForStatus("Memorize the cards")
        XCTAssertEqual(card(9).label, "Spades Q")
        // 공개 시간 3초가 먼저 끝났을 수 있다
        let gotIt = button(containing: "I've got it")
        if gotIt.exists { gotIt.tap() }
        waitForStatus("Pick 2 cards")
        tapCards([9, 10])
        tapButton("Confirm")
        XCTAssertTrue(button(containing: "Play again").waitForExistence(timeout: 5))
        XCTAssertTrue(element("hand-first").label.contains("Full House"), element("hand-first").label)
        shot("17 English result: \(status.label)")
    }

    // MARK: - 1.3: 튜토리얼 · 알림 · 언어

    private func relaunch(_ language: String = "ko", _ locale: String = "ko_KR", _ extra: [String] = []) {
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                               "-uiTestSeed", "3", "-memorizeTime", "3"] + extra
        app.launch()
    }

    /// 첫 판 튜토리얼: 틀리면 다시 해 볼 수 있고, 맞히면 트리플
    func test11_Tutorial() {
        relaunch("ko", "ko_KR", ["-uiTestTutorial", "YES"])
        let title = app.staticTexts["tutorial-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        shot("40 튜토리얼 외우기")
        tapButton("다 외웠어요")
        tapCards([0, 1])
        shot("41 튜토리얼 고르기")
        tapButton("선택 완료")
        XCTAssertTrue(button(containing: "다시 해 보기").waitForExistence(timeout: 5))
        shot("42 튜토리얼 틀림")
        tapButton("다시 해 보기")
        tapButton("다 외웠어요")
        tapCards([0, 2])
        tapButton("선택 완료")
        XCTAssertTrue(app.staticTexts["트리플 완성!"].waitForExistence(timeout: 5))
        shot("43 튜토리얼 성공")
        tapButton("게임 시작하기")
        XCTAssertTrue(app.buttons["tab-stages"].waitForExistence(timeout: 5))
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))

        // 더보기에서 다시 볼 수 있고 건너뛸 수 있다
        openTab("더보기")
        app.buttons["open-tutorial"].tap()
        XCTAssertTrue(app.buttons["tutorial-skip"].waitForExistence(timeout: 5))
        app.buttons["tutorial-skip"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    }

    /// 하트가 떨어지면 알림을 한 번 권하고, 더보기에서 켜고 끌 수 있다
    func test12_SoundAndReminders() {
        relaunch("ko", "ko_KR", ["-uiTestHearts", "1", "-uiTestReminderOffer", "YES", "-reminder.offered", "NO",
                         "-stage.unlocked", "201"])
        let stage = app.buttons["stage-201"]
        XCTAssertTrue(stage.waitForExistence(timeout: 5))
        stage.tap()
        tapButton("카드 공개")
        waitForStatus("카드 2장을 고르세요")
        tapCards([0, 1])
        tapButton("선택 완료")
        waitForStatus("단계 실패")
        let offer = app.alerts["알림을 받을까요?"]
        XCTAssertTrue(offer.waitForExistence(timeout: 6))
        shot("44 알림 권유")
        offer.buttons["괜찮아요"].tap()

        relaunch()
        openTab("더보기")
        app.swipeUp()
        let sound = element("toggle-sound")
        XCTAssertTrue(sound.waitForExistence(timeout: 5))
        let daily = element("toggle-daily")
        daily.tap()
        // 시스템 허용 창 (이미 허용했다면 뜨지 않는다)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if system.waitForExistence(timeout: 5) { system.buttons.element(boundBy: 1).tap() }
        let on = NSPredicate(format: "isSelected == true OR value == '1'")
        expectation(for: on, evaluatedWith: daily)
        waitForExpectations(timeout: 5)
        shot("45 소리와 알림")
        daily.tap()
        expectation(for: NSCompoundPredicate(notPredicateWithSubpredicate: on), evaluatedWith: daily)
        waitForExpectations(timeout: 5)
    }

    /// 일본어·중국어 번체: 주요 화면에 한글이 남아 있지 않은지
    func test13_JapaneseAndChinese() {
        for (language, locale) in [("ja", "ja_JP"), ("zh-Hant", "zh_TW")] {
            relaunch(language, locale, ["-uiTestTutorial", "YES"])
            XCTAssertTrue(app.staticTexts["tutorial-title"].waitForExistence(timeout: 10))
            checkNoHangul("\(language) 튜토리얼")
            app.buttons["tutorial-skip"].tap()
            for tab in ["stages", "play", "versus", "more"] {
                let button = app.buttons["tab-\(tab)"]
                XCTAssertTrue(button.waitForExistence(timeout: 5))
                button.tap()
                sleep(1)
                checkNoHangul("\(language) \(tab)")
            }
            app.buttons["tab-stages"].tap()
            relaunch(language, locale, ["-uiTestHearts", "5", "-stage.unlocked", "201"])
            XCTAssertTrue(app.buttons["stage-201"].waitForExistence(timeout: 5))
            app.buttons["stage-201"].tap()
            XCTAssertTrue(status.waitForExistence(timeout: 5))
            checkNoHangul("\(language) 게임")
        }
    }

    // MARK: - 1.4: 위젯 · 결과 그림 · Game Center

    /// 위젯과 공유 그림의 모양을 네 언어로 찍고, 위젯용 저장소가 쓰이고 읽히는지 본다
    func test14_WidgetsAndShareCard() {
        for (language, locale) in [("ko", "ko_KR"), ("en", "en_US"), ("ja", "ja_JP"), ("zh-Hant", "zh_TW")] {
            relaunch(language, locale, ["-uiTestWidgets", "YES", "-stage.unlocked", "42"])
            let saved = app.staticTexts["widget-saved"]
            XCTAssertTrue(saved.waitForExistence(timeout: 10))
            shot("60 위젯과 그림 \(language)")
        }
        // 화면을 그린 뒤에 저장하므로, 저장된 값은 다음 실행에서 보인다
        XCTAssertEqual(app.staticTexts["widget-saved"].label, "saved:42")
    }

    /// 로그인하지 않았으면 순위와 업적은 안내만 띄운다
    func test15_GameCenterSignedOut() {
        relaunch()
        openTab("더보기")
        let card = app.buttons["open-gamecenter"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        shot("61 더보기")
        card.tap()
        let alert = app.alerts["Game Center에 로그인해 주세요"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["확인"].tap()
    }

    private func checkNoHangul(_ name: String) {
        shot("50 " + name)
        let korean = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@", "(?s).*[가-힣].*")).allElementsBoundByIndex
            .map(\.label).filter { $0 != "기억 포커" }
        XCTAssertTrue(korean.isEmpty, "\(name)에 한글이 남아 있습니다: \(korean)")
    }
}
