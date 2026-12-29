//
//  ContentView.swift
//  Blocode
//
//  Created by 조준희 on 5/10/26.
//

// 아이폰 전용 최상위 화면 (아이패드는 PadShell, 맥은 SidebarShell을 사용)
#if os(iOS)
import SwiftUI

// MARK: - ContentView (아이폰 탭 셸)
/// 아래 탭 막대(홈·챕터·내 맵·개념)로 화면을 나눔 — 어디서든 한 번에 이동
/// (예전엔 홈 하나에서 챕터·내 맵·개념 카드로 들어갔다 뒤로 나오는 구조였음)
/// 탭마다 자기 내비게이션 스택을 가지며, 게임·에디터 화면에 들어가면 탭 막대를 숨김
struct ContentView: View {

    /// 탭·스택·잠금 팝업 상태와 이동 규칙 (아이패드 셸과 공용)
    @State private var nav = TabNavigator()
    /// "내 맵" 탭의 스택 — TabNavigator에 두면 안 되는 이유는 그쪽 주석 참고
    @State private var myMapsPath = NavigationPath()
    /// 테마 변경 감지 — SettingsService 변경 시 뷰 자동 갱신
    private let settings = SettingsService.shared  // @Observable — 테마를 읽기만 해도 바뀔 때 다시 그려짐

    var body: some View {
        TabView(selection: $nav.selectedTab) {
            Tab("홈", systemImage: "house", value: TabNavigator.ShellTab.home) {
                NavigationStack(path: $nav.homePath) {
                    PhoneHomeView(vm: nav.homeVM, lockInfo: $nav.lockInfo,
                                  open: { nav.homePath.append($0) },
                                  showChapters: { nav.showChapters(nil) })
                        .gameDestinations(path: $nav.homePath, nav: nav)
                }
                .tint(.accentColor)
            }

            Tab("챕터", systemImage: "map", value: TabNavigator.ShellTab.chapters) {
                NavigationStack(path: $nav.chaptersPath) {
                    // 탭 막대가 있으니 지도 오른쪽 위 홈 버튼은 숨김
                    ChapterSelectView(navPath: $nav.chaptersPath, presentedChapter: $nav.chapter, showsHomeButton: false)
                        .gameDestinations(path: $nav.chaptersPath, nav: nav)
                }
                .tint(.accentColor)
            }

            Tab("내 맵", systemImage: nav.homeVM.isUnlocked(.customMaps) ? "pencil.and.ruler" : "lock.fill",
                value: TabNavigator.ShellTab.myMaps) {
                NavigationStack(path: $myMapsPath) {
                    CustomMapListView(
                        onNew: { myMapsPath.append(AppRoute.mapEditor(nil)) },
                        onPlay: { myMapsPath.append(AppRoute.customMapPlay($0)) },
                        onEdit: { myMapsPath.append(AppRoute.mapEditor($0)) }
                    )
                    .gameDestinations(path: $myMapsPath, nav: nav)
                }
                .tint(.accentColor)
            }
            .accessibilityLabel(nav.homeVM.isUnlocked(.customMaps) ? "내 맵" : "내 맵, 잠김")  // 자물쇠 그림을 말로

            Tab("개념", systemImage: "books.vertical", value: TabNavigator.ShellTab.library) {
                LearningLibraryView()
                    .tint(.accentColor)
            }
        }
        // 탭 막대 선택 색 — 앱 강조 민트("solution." 글자색, 진갈색은 선택 안 된 검은 아이콘과 구분이 안 됐음), 탭 안 화면은 .tint(.accentColor)로 시스템 기본 색 유지
        .tint(Color.accentMint)
        .tabShell(nav)
        // 설정에 따라 라이트/다크/시스템 테마 적용
        .preferredColorScheme(settings.theme.colorScheme)
    }
}

// MARK: - Preview
#Preview {
    ContentView()
}
#endif
