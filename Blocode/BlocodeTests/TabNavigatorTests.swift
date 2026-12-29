//
//  TabNavigatorTests.swift
//  BlocodeTests
//
//  Created by 조준희 on 12/29/26.
//
//  아이폰·아이패드 탭 셸이 함께 쓰는 이동 규칙 검증 — 잠긴 탭, 위젯 링크, 알림 이동, 챕터로 돌아가기.

import Testing
import SwiftUI
@testable import Blocode

@Suite("탭 셸 이동")
struct TabNavigatorTests {

    /// 시트 닫기가 불린 횟수를 세는 상자
    private final class Counter { var value = 0 }

    /// 지정 챕터까지 깬 상태의 이동 관리자 (0이면 아무것도 안 깸)
    private func makeFixture(clearedThrough chapter: Int) -> (nav: TabNavigator, router: NotificationRouter, closed: Counter) {
        let progress = ProgressService.makeForTesting()
        if chapter > 0 { progress.devUnlock(throughChapter: chapter, chapters: ChapterCatalog.all) }
        let router = NotificationRouter()
        let closed = Counter()
        let nav = TabNavigator(homeVM: HomeViewModel(progress: progress, router: router), closeSheets: { closed.value += 1 })
        return (nav, router, closed)
    }

    @Test("잠긴 내 맵 탭은 팝업만 띄우고 원래 탭으로 돌아옴")
    func lockedTabShowsPopup() async {
        let (nav, _, _) = makeFixture(clearedThrough: 3)
        nav.selectedTab = .library
        nav.selectedTab = .myMaps
        #expect(nav.lockInfo != nil)
        while nav.tab == .myMaps { await Task.yield() }  // 막대를 따라오게 하려고 잠깐 넘겼다 되돌림
        #expect(nav.tab == .library)

        let unlocked = makeFixture(clearedThrough: 5).nav
        unlocked.selectedTab = .myMaps
        #expect(unlocked.tab == .myMaps)
        #expect(unlocked.lockInfo == nil)
    }

    @Test("위젯 링크는 시트를 닫고 홈 탭에 그 화면만 올림")
    func widgetLinksOpenFromHome() async {
        let (nav, _, closed) = makeFixture(clearedThrough: 3)
        nav.showChapters(2)
        nav.homePath.append(AppRoute.stage(chapter: 1, number: 1))

        await nav.openWidgetLink(WidgetLink.daily)
        #expect(closed.value == 1)
        #expect(nav.tab == .home)
        #expect(nav.homePath == NavigationPath([AppRoute.dailyPuzzle(nav.homeVM.dailyPuzzle.key)]))

        await nav.openWidgetLink(WidgetLink.continueStage)
        #expect(nav.homePath == NavigationPath([AppRoute.stage(chapter: 4, number: 1)]))

        await nav.openWidgetLink(WidgetLink.random)
        #expect(nav.homePath.count == 1)
        #expect(closed.value == 3)
        #expect(nav.lockInfo == nil)
    }

    @Test("퍼즐이 잠겨 있으면 위젯 링크는 이동 없이 해금 조건 팝업")
    func lockedWidgetLinkShowsPopup() async {
        for url in [WidgetLink.daily, WidgetLink.random] {
            let (nav, _, closed) = makeFixture(clearedThrough: 0)
            nav.showChapters(1)
            await nav.openWidgetLink(url)
            #expect(nav.lockInfo != nil)
            #expect(nav.tab == .chapters)
            #expect(nav.homePath.isEmpty)
            #expect(closed.value == 1)  // 팝업도 시트 뒤에 가려지지 않게
        }
    }

    @Test("모두 깼으면 이어서 하기 링크는 챕터 지도로")
    func continueWhenAllCleared() async {
        let nav = makeFixture(clearedThrough: ChapterCatalog.all.count).nav
        await nav.openWidgetLink(WidgetLink.continueStage)
        #expect(nav.tab == .chapters)
        #expect(nav.chapter == nil)
    }

    @Test("알림 요청이 있을 때만 시트를 닫고 오늘의 퍼즐로")
    func pendingNotificationOpensDaily() async {
        let (nav, router, closed) = makeFixture(clearedThrough: 3)
        nav.selectedTab = .library
        await nav.openPendingDailyPuzzle()  // 요청 없음 — 그대로
        #expect(nav.tab == .library)
        #expect(closed.value == 0)

        router.requestDailyPuzzle()
        await nav.openPendingDailyPuzzle()
        #expect(nav.tab == .home)
        #expect(nav.homePath == NavigationPath([AppRoute.dailyPuzzle(nav.homeVM.dailyPuzzle.key)]))
        #expect(closed.value == 1)
    }

    @Test("시트가 다 닫힌 다음에 탭을 바꿈 — 겹치면 화면이 비거나 탭 막대가 다시 나타남")
    func movesAfterSheetsClosed() async {
        let progress = ProgressService.makeForTesting()
        progress.devUnlock(throughChapter: 3, chapters: ChapterCatalog.all)
        var nav: TabNavigator!
        var tabWhileClosing: TabNavigator.ShellTab?
        nav = TabNavigator(homeVM: HomeViewModel(progress: progress), closeSheets: {
            await Task.yield()  // 닫히는 데 걸리는 시간
            tabWhileClosing = nav.tab
        })
        nav.selectedTab = .library
        await nav.openWidgetLink(WidgetLink.random)
        #expect(tabWhileClosing == .library)
        #expect(nav.tab == .home)
        #expect(nav.homePath.count == 1)
    }

    @Test("클리어 뒤 챕터로 돌아가면 게임 스택을 비우고 그 챕터를 엶")
    func returnsToChapter() {
        let nav = makeFixture(clearedThrough: 3).nav
        nav.homePath.append(AppRoute.stage(chapter: 2, number: 1))
        nav.returnToChapters(2)
        #expect(nav.homePath.isEmpty)
        #expect(nav.tab == .chapters)
        #expect(nav.chapter == 2)

        nav.chaptersPath.append(AppRoute.stage(chapter: 3, number: 1))
        nav.returnToChapters(3)
        #expect(nav.chaptersPath.isEmpty)
        #expect(nav.chapter == 3)
    }
}
