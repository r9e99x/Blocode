//
//  TabNavigator.swift
//  Blocode
//
//  Created by 조준희 on 12/29/26.
//

import SwiftUI

// MARK: - TabNavigator
/// 아이폰·아이패드 탭 셸이 함께 쓰는 이동 상태와 규칙 — 탭 선택(잠금 확인), 위젯 링크, 알림 이동, 클리어 뒤 챕터로 돌아가기
/// (예전엔 ContentView와 PadShell에 같은 코드가 따로 있었음 — 맥은 스택이 하나뿐이라 SidebarShell이 직접 처리)
@Observable
final class TabNavigator {

    /// 탭 종류 — 설정 탭은 아이패드에만 있음 (SwiftUI의 Tab 타입과 이름이 겹치지 않게 ShellTab)
    enum ShellTab: Hashable {
        case home, chapters, myMaps, library, settings
    }

    /// 지금 보고 있는 탭
    private(set) var tab: ShellTab = .home
    /// 탭별 내비게이션 스택 — 게임을 올림
    /// ("내 맵" 탭의 스택은 셸의 @State — 여기 두면 아이패드에서 설정 탭에 들렀다 연 에디터에 숨긴 탭 막대가 남음, iOS 26)
    var homePath = NavigationPath()
    var chaptersPath = NavigationPath()
    /// 챕터 탭에서 연 챕터 — 아이폰은 지도 위 시트, 아이패드는 챕터 화면 (nil이면 지도)
    var chapter: Int?
    /// 잠긴 기능을 눌렀을 때 띄우는 해금 조건 팝업 — 셸 전체에서 하나를 공유
    var lockInfo: LockInfo?

    /// 홈 화면 상태 — 잠금 여부와 다음 스테이지 계산도 여기서 읽음
    let homeVM: HomeViewModel
    /// 떠 있는 시트를 모두 닫는 동작 — 테스트는 불렸는지만 기록
    @ObservationIgnored private let closeSheets: () async -> Void

    init(homeVM: HomeViewModel? = nil, closeSheets: (() async -> Void)? = nil) {
        self.homeVM = homeVM ?? HomeViewModel()
        self.closeSheets = closeSheets ?? { await dismissPresentedScreens() }
    }

    // MARK: - 탭 선택

    /// 탭 막대가 쓰는 선택값 — 잠긴 "내 맵"은 탭을 바꾸지 않고 해금 조건 팝업만 띄움 (잠금 사운드 포함)
    var selectedTab: ShellTab {
        get { tab }
        set {
            if newValue == .myMaps && !homeVM.isUnlocked(.customMaps) {
                showLock(for: .customMaps)
                // 탭 막대는 값을 안 바꿔도 눌린 탭으로 먼저 넘어가 버림 — 잠깐 넘겼다가 바로 원래 탭으로 되돌려 막대도 따라오게
                // (값을 그대로 두면 바뀐 게 없어 다시 그리지 않아서, 막대만 "내 맵"에 머물렀음)
                let previous = tab
                tab = newValue
                Task { tab = previous }
            } else {
                if newValue != tab { SoundService.shared.play(.buttonTap) }  // 다른 버튼들과 같은 탭 효과음
                tab = newValue
            }
        }
    }

    private func showLock(for feature: UnlockableFeature) {
        Bindable(self).lockInfo.present(homeVM.lockHint(for: feature))
    }

    // MARK: - 챕터 탭으로

    /// 챕터 탭으로 — 챕터 번호가 있으면 그 챕터를 열고, 없으면 지도만
    func showChapters(_ chapter: Int?) {
        chaptersPath = NavigationPath()
        self.chapter = chapter
        tab = .chapters
    }

    /// 클리어 뒤 "챕터 목록으로" — 홈 탭에서 하던 게임이면 그 스택도 비우고 그 스테이지의 챕터로
    func returnToChapters(_ chapter: Int) {
        if tab == .home { homePath = NavigationPath() }
        showChapters(chapter)
    }

    // MARK: - 위젯·알림으로 열기

    /// 홈 화면 위젯을 눌러 열렸을 때 — 퍼즐과 이어서 하기는 홈 탭에 올리고 (모두 깼으면 챕터 탭),
    /// 두 퍼즐이 아직 잠겼으면 해금 조건 팝업
    func openWidgetLink(_ url: URL) async {
        await closeSheets()
        switch url {
        case WidgetLink.daily, WidgetLink.random:
            guard homeVM.isUnlocked(.dailyPuzzle) else { return showLock(for: .dailyPuzzle) }
            openFromHome(url == WidgetLink.daily ? .dailyPuzzle(homeVM.dailyPuzzle.key) : .newRandomPuzzle())
        case WidgetLink.continueStage:
            if let next = homeVM.nextStage {
                openFromHome(.stage(chapter: next.chapter, number: next.stage))
            } else {
                showChapters(nil)
            }
        default:
            break
        }
    }

    /// 대기 중인 알림 이동 요청이 있으면 오늘의 퍼즐로
    func openPendingDailyPuzzle() async {
        guard let route = homeVM.takePendingDailyPuzzleRoute() else { return }
        await closeSheets()
        openFromHome(route)
    }

    /// 홈 탭에 그 화면만 열린 상태로 — 뒤로가면 홈
    private func openFromHome(_ route: AppRoute) {
        lockInfo = nil
        tab = .home
        homePath = NavigationPath([route])
    }
}

// MARK: - 셸 화면 연결

#if os(iOS)
extension View {
    /// 탭 셸 맨 바깥에 붙임 — 알림·위젯으로 열렸을 때의 이동과 잠금 팝업
    func tabShell(_ nav: TabNavigator) -> some View {
        self
            // 복습 알림을 눌렀으면 오늘의 퍼즐로 (앱이 꺼진 채 눌렀을 때는 화면이 준비된 뒤 onAppear에서 처리)
            .onAppear { Task { await nav.openPendingDailyPuzzle() } }
            .onChange(of: nav.homeVM.hasPendingDailyPuzzle) { Task { await nav.openPendingDailyPuzzle() } }
            .onOpenURL { url in Task { await nav.openWidgetLink(url) } }  // 홈 화면 위젯을 눌러 열렸을 때
            .lockInfoPopup(Bindable(nav).lockInfo)
    }

    /// 탭 스택에 게임·에디터 화면 연결 — 그 화면에서는 탭 막대를 숨겨 화면을 다 씀
    func gameDestinations(path: Binding<NavigationPath>, nav: TabNavigator) -> some View {
        navigationDestination(for: AppRoute.self) { route in
            GameRouteDestination(route: route, navPath: path) {
                if case .stage(let chapter, _) = route { nav.returnToChapters(chapter) }
            }
            .toolbar(.hidden, for: .tabBar)
        }
    }
}
#endif
