//
//  PadShell.swift
//  Blocode
//
//  Created by 조준희 on 11/24/26.
//

// 아이패드 전용 최상위 화면 — 맥은 SidebarShell, 아이폰은 ContentView를 그대로 씀
#if os(iOS)
import SwiftUI

// MARK: - PadShell
/// 아이패드OS 기본 탭 막대(위에 떠 있는 막대, 필요하면 사이드바로 펼침)로 화면을 나눔
/// 예전엔 맥과 같은 고정 사이드바(240pt)를 써서 세로 화면에서도 내용이 좁고 빈 공간이 많았음
/// 탭마다 자기 내비게이션 스택을 가지며, 게임·에디터 화면에 들어가면 탭 막대를 숨김
struct PadShell: View {

    /// 탭·스택·잠금 팝업 상태와 이동 규칙 (아이폰 셸과 공용)
    @State private var nav = TabNavigator()
    /// "내 맵" 탭의 스택 — TabNavigator에 두면 안 되는 이유는 그쪽 주석 참고
    @State private var myMapsPath = NavigationPath()
    @State private var chapterSelectVM = ChapterSelectViewModel()
    private let settings = SettingsService.shared  // @Observable — 테마를 읽기만 해도 바뀔 때 다시 그려짐

    var body: some View {
        TabView(selection: $nav.selectedTab) {
            Tab("홈", systemImage: "house", value: TabNavigator.ShellTab.home) {
                NavigationStack(path: $nav.homePath) {
                    PadHomeView(vm: nav.homeVM, chapterSelectVM: chapterSelectVM, lockInfo: $nav.lockInfo,
                                open: { nav.homePath.append($0) },
                                showChapters: nav.showChapters)
                        .gameDestinations(path: $nav.homePath, nav: nav)
                }
                .tint(.accentColor)
            }

            Tab("챕터", systemImage: "square.grid.2x2", value: TabNavigator.ShellTab.chapters) {
                NavigationStack(path: $nav.chaptersPath) {
                    chaptersContent
                        .gameDestinations(path: $nav.chaptersPath, nav: nav)
                }
                .tint(.accentColor)
            }

            Tab("나만의 맵", systemImage: nav.homeVM.isUnlocked(.customMaps) ? "pencil.and.ruler" : "lock.fill",
                value: TabNavigator.ShellTab.myMaps) {
                NavigationStack(path: $myMapsPath) {
                    CustomMapListView(
                        onNew: { myMapsPath.append(AppRoute.mapEditor(nil)) },
                        onPlay: { myMapsPath.append(AppRoute.customMapPlay($0)) },
                        onEdit: { myMapsPath.append(AppRoute.mapEditor($0)) }
                    )
                    .background(Color.appBackground.ignoresSafeArea())
                    .gameDestinations(path: $myMapsPath, nav: nav)
                }
                .tint(.accentColor)
            }
            .accessibilityLabel(nav.homeVM.isUnlocked(.customMaps) ? "나만의 맵" : "나만의 맵, 잠김")  // 자물쇠 그림을 말로

            Tab("개념 카드", systemImage: "books.vertical", value: TabNavigator.ShellTab.library) {
                LearningLibraryView()
                    .background(Color.appBackground.ignoresSafeArea())
                    .tint(.accentColor)
            }

            Tab("설정", systemImage: "gearshape", value: TabNavigator.ShellTab.settings) {
                SettingsView(isEmbedded: true)
                    .background(Color.appBackground.ignoresSafeArea())
                    .tint(.accentColor)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        // 탭 막대·사이드바 선택 색 — 앱 강조 민트("solution." 글자색), 탭 안 화면은 .tint(.accentColor)로 시스템 기본 색 유지
        .tint(Color.accentMint)
        // 사이드바로 펼쳤을 때 위에는 로고, 아래에는 별·연속 요약 (맥 사이드바와 같은 내용)
        .tabViewSidebarHeader { sidebarLogo }
        .tabViewSidebarBottomBar { sidebarStats }
        .tabShell(nav)
        .preferredColorScheme(settings.theme.colorScheme)
    }

    // MARK: - 챕터 탭

    /// 챕터 지도 ↔ 챕터 화면 (전환 효과 없이 즉시 교체 — 맥 셸과 같은 동작)
    @ViewBuilder
    private var chaptersContent: some View {
        if let chapter = nav.chapter {
            PadChapterView(
                chapterNumber: chapter,
                chapterSelectVM: chapterSelectVM,
                lockInfo: $nav.lockInfo,
                onBackToMap: { nav.chapter = nil },
                onSelectChapter: { nav.chapter = $0 },
                onStart: { ch, num in nav.chaptersPath.append(AppRoute.stage(chapter: ch, number: num)) }
            )
            .id(chapter)  // 챕터 전환 시 뷰 정체성 갱신 → ViewModel/선택 스테이지 초기화
        } else {
            chapterMap
        }
    }

    /// 지그재그 챕터 지도 (아이폰·맥과 같은 공용 부품) — 아이패드는 카드를 키우고 지도 폭을 720으로 묶어 가운데에
    /// (예전엔 화면 끝까지 퍼져서 가로에서 연결선이 길고 카드가 상대적으로 작아 보였음)
    private var chapterMap: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 4) {
                Text("여정").font(.system(size: 13)).foregroundStyle(.secondary)
                Text("chapter map")
                    .font(.system(size: 30, weight: .bold, design: .serif)).italic()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.top, 24)
            .padding(.bottom, 20)

            ChapterMapView(vm: chapterSelectVM,
                           metrics: .init(cardSize: 120, rowSpacing: 196, cornerRadius: 28, numberFontSize: 48, lockFontSize: 28),
                           showsProgressBadge: true,  // 아이폰 지도처럼 "깬 수/전체" 배지
                           lockInfo: $nav.lockInfo) { nav.chapter = $0 }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 40)
        }
        .background(Color.appBackground.ignoresSafeArea())
    }

    // MARK: - 사이드바 머리·바닥

    /// 사이드바 맨 위 로고 (홈 화면 미니 아이콘과 같은 부품)
    private var sidebarLogo: some View {
        HStack(spacing: 10) {
            MiniLogoIcon(size: 28, topDepth: 1.0, bottomDepth: 2.0, cornerRadius: 8, arrowSize: 12)
            Text("Blocode")
                .font(.system(size: 18, weight: .bold, design: .rounded))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 사이드바 맨 아래 별·연속 요약
    private var sidebarStats: some View {
        HStack(spacing: 14) {
            sidebarStat(icon: "star.fill", color: Color.starGold,
                        value: "\(nav.homeVM.earnedStars)/\(nav.homeVM.totalPossibleStars)")
            sidebarStat(icon: "flame.fill", color: Color.statFlameOrange, value: "\(nav.homeVM.streak)일째")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sidebarStat(icon: String, color: Color, value: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 12)).foregroundStyle(color)
            Text(value).font(.system(size: 13, weight: .bold, design: .rounded))
        }
    }
}

// MARK: - Preview
#Preview("아이패드 셸", traits: .landscapeLeft) {
    PadShell()
}
#endif
