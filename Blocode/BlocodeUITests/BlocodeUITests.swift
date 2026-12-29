//
//  BlocodeUITests.swift
//  BlocodeUITests
//
//  실제 앱을 띄워 화면을 눌러 보며 검증 — 아이폰·아이패드·맥에서 같은 테스트를 돌림.
//  실행 인자 "-uiTest"로 켜서 언제나 처음 설치한 상태에서 시작하고, 쓰던 사람의 기록에는 닿지 않음 (앱의 UITestMode).

import XCTest

final class BlocodeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// 빈 기록으로 앱을 켜고 온보딩을 건너뛰어 홈까지 감
    @MainActor
    private func launchToHome() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest"]
        app.launch()
        tap(app.buttons["건너뛰기"], "첫 실행인데 온보딩이 안 보임")
        XCTAssertTrue(app.buttons["시작하기"].waitForExistence(timeout: 10), "홈의 '시작하기' 버튼이 안 보임")
        return app
    }

    /// 나타날 때까지 기다렸다가 누름
    @MainActor
    private func tap(_ element: XCUIElement, _ message: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), message)
        element.tap()
    }

    /// 이름에 글자가 들어간 요소 — 버튼이 안의 글자를 합쳐 읽는 곳이 있어 종류와 상관없이 찾음
    @MainActor
    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// 1-1을 블럭 네 개로 깨고 다음 스테이지까지 — 첫 블럭 설명, 팔레트, 실행, 클리어 화면, 화면 이동을 한 번에 확인
    @MainActor
    func test_firstStage_canBeClearedAndContinues() throws {
        let app = launchToHome()
        app.buttons["시작하기"].tap()
        tap(app.buttons["알겠어요"], "처음 만난 블럭 설명이 안 뜸")
        for _ in 0..<4 { tap(app.buttons["앞으로 블럭 추가"], "팔레트에 '앞으로'가 없음") }
        tap(app.buttons["실행"], "실행 버튼이 안 보임")
        tap(app.buttons["다음 스테이지로"], "별 3개 클리어 화면이 안 뜸")
        XCTAssertTrue(element(containing: "왼쪽으로", in: app).waitForExistence(timeout: 10), "1-2로 안 넘어감")
    }

    /// 챕터 지도 → 챕터 1 → 스테이지 목록 (아이폰은 탭과 아래 시트, 아이패드·맥은 홈의 "챕터 둘러보기"와 챕터 화면)
    @MainActor
    func test_chapterMap_opensFirstChapter() throws {
        let app = launchToHome()
        let browse = app.buttons["챕터 둘러보기"]
        if browse.exists { browse.tap() } else { tap(app.tabBars.buttons["챕터"], "챕터 탭이 안 보임") }
        XCTAssertTrue(app.staticTexts["chapter map"].waitForExistence(timeout: 10), "챕터 지도가 안 열림")

        // 눌리는 곳은 챕터 이름 글자가 아니라 카드 — 맥은 이름을 눌러도 열리지 않아 카드를 직접 찾음
        tap(app.descendants(matching: .any)["chapterCard-1"].firstMatch, "챕터 1 카드가 안 보임")
        XCTAssertTrue(element(containing: "첫 걸음", in: app).waitForExistence(timeout: 10), "챕터 1의 스테이지 목록이 안 보임")
    }

    /// 잠긴 "내 맵"(아이패드·맥은 "나만의 맵")을 누르면 여는 조건을 알려 주고, 확인을 누르면 닫힘
    @MainActor
    func test_lockedMaps_showsUnlockCondition() throws {
        let app = launchToHome()
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@", "맵, 잠김")).firstMatch,
            "잠긴 내 맵이 안 보임")
        XCTAssertTrue(app.staticTexts["아직 잠겨 있어요"].waitForExistence(timeout: 10), "잠금 안내가 안 뜸")
        app.buttons["확인"].tap()
        XCTAssertTrue(app.staticTexts["아직 잠겨 있어요"].waitForNonExistence(timeout: 10), "잠금 안내가 안 닫힘")
        XCTAssertTrue(app.buttons["시작하기"].exists, "잠긴 화면으로 넘어가 버림")
    }

    #if os(macOS)
    /// 메뉴 막대 "이동" 단축키 — ⌘4 개념 카드, ⌘2 챕터 지도 (메뉴는 맥에만 있음)
    @MainActor
    func test_menuShortcuts_switchSections() throws {
        let app = launchToHome()

        app.typeKey("4", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["library"].waitForExistence(timeout: 5), "⌘4로 개념 카드 화면이 안 열림")

        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["chapter map"].waitForExistence(timeout: 5), "⌘2로 챕터 지도가 안 열림")
    }
    #endif
}
