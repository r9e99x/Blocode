//
//  StageView.swift
//  Blocode
//
//  Created by 조준희 on 5/10/26.
//

import SwiftUI
import SpriteKit

// MARK: - LazyGame
/// GameViewModel을 처음 쓸 때 만드는 상자
/// @State의 첫 값은 부모가 화면을 다시 만들 때마다 새로 계산됐다가 버려짐 — 바로 만들면 그때마다 저장해 둔 코드까지 다시 읽었음
private final class LazyGame {
    private let make: () -> GameViewModel
    private(set) lazy var viewModel = make()
    init(_ make: @escaping () -> GameViewModel) { self.make = make }
}

// MARK: - StageView
/// 스테이지 게임 화면
/// 상단 네비게이션 + 맵(SpriteKit) + 스테이지 정보 + 코드 패널로 구성
struct StageView: View {

    /// 현재 스테이지 데이터 — 원본은 ViewModel이 보유 (로딩 책임도 VM)
    private var stage: Stage { viewModel.stage }

    /// 게임 로직 ViewModel — 처음 화면을 그릴 때 한 번만 만들어짐
    private var viewModel: GameViewModel { game.viewModel }
    @State private var game: LazyGame
    @State private var scene: GameScene?               // SpriteKit 씬 참조

    /// 루트 NavigationStack 경로 — 뒤로가기 및 다음 스테이지 이동에 사용
    @Binding var navPath: NavigationPath

    /// "챕터 목록으로" 복귀 시 호출할 커스텀 동작 (옵셔널)
    /// 셸마다 챕터 화면을 여는 방법이 달라서(탭·사이드바) 셸이 넣어 줌 — nil이면 한 화면 뒤로
    var onReturnToChapterList: (() -> Void)? = nil

    /// 자체 뒤로가기 버튼(스테이지 이름 옆 사각형 버튼) 표시 여부
    /// 기본값 true로 iOS/아이패드는 그대로 유지. 맥은 NavigationStack 툴바에 자체 뒤로가기를 따로 두므로 false로 숨김
    var showsOwnBackButton: Bool = true

    /// 화면을 나가는 동작을 직접 지정 — 사용자 맵 플레이·테스트 플레이용 (nil이면 기존처럼 navPath로 뒤로 이동)
    var onExit: (() -> Void)? = nil

    /// 클리어했을 때 사용한 블럭 수를 알림 — 에디터의 테스트 플레이가 별 기준을 정하는 데 사용
    var onCleared: ((Int) -> Void)? = nil

    /// 랜덤 퍼즐 클리어 후 "한 판 더"로 새 퍼즐을 여는 동작 — 있으면 마지막 버튼이 이 동작을 함
    var onNewPuzzle: (() -> Void)? = nil

    /// 드래그 상태 — 고스트 층(최상위 ZStack)과 코드 패널이 같은 객체를 나눠 씀
    /// StageView 자신은 내용을 읽지 않아서, 끄는 동안 게임 화면 전체가 다시 그려지지 않음
    @State private var drag = BlockDragState()

    /// 코드 패널 확장 여부 — 맵 크기 조절 및 하단 고정용 Spacer와 연동되므로 StageView에서 관리
    @State private var isPanelExpanded = false

    /// 위 바 높이 — 아이패드 가로에서 맵 아래에도 같은 만큼 띄워 맵이 화면 위아래 가운데에 오게 함
    @State private var navigationBarHeight: CGFloat = 0

    @Environment(\.colorScheme) private var colorScheme  // 다크/라이트 모드 감지
    @Environment(\.scenePhase) private var scenePhase    // 앱을 내려 둔 동안 걸린 시간을 멈춤

    /// 처음 만나는 블럭 설명 — 한 번에 하나씩 차례로 띄움 (순서와 수집 기록은 ViewModel이 담당)
    @State private var intro = BlockIntroViewModel()
    /// 힌트 시트 표시 여부 — 머리글(맥은 툴바) 전구 버튼
    @State private var showsHint = false

    /// 프로덕션 진입점 — 챕터/스테이지 번호만 받고 로딩은 ViewModel(VM)이 수행
    /// (View 계층에서 데이터 소스(StageLoader)를 직접 호출하지 않음 = 정석 MVVM)
    init(chapter: Int, number: Int, navPath: Binding<NavigationPath>,
         showsOwnBackButton: Bool = true,
         onReturnToChapterList: (() -> Void)? = nil) {
        self._navPath = navPath
        self.showsOwnBackButton = showsOwnBackButton
        self.onReturnToChapterList = onReturnToChapterList
        _game = State(initialValue: LazyGame { GameViewModel(chapter: chapter, stageNumber: number) })
    }

    /// Stage를 직접 받음 — 일일·랜덤 퍼즐(PuzzlePlayView가 만들어 넘김), 내 맵, 에디터 테스트 플레이, 프리뷰
    init(stage: Stage, navPath: Binding<NavigationPath>,
         showsOwnBackButton: Bool = true,
         onReturnToChapterList: (() -> Void)? = nil,
         onExit: (() -> Void)? = nil,
         onCleared: ((Int) -> Void)? = nil,
         onNewPuzzle: (() -> Void)? = nil) {
        self._navPath = navPath
        self.showsOwnBackButton = showsOwnBackButton
        self.onReturnToChapterList = onReturnToChapterList
        self.onExit = onExit
        self.onCleared = onCleared
        self.onNewPuzzle = onNewPuzzle
        _game = State(initialValue: LazyGame { GameViewModel(stage: stage) })
    }

    // MARK: - Body (로딩 성공/실패 분기)

    var body: some View {
        if viewModel.loadFailed {
            // 스테이지 로딩 실패 — 빈 화면 대신 폴백 UI (정상 콘텐츠에서는 절대 진입 안 함)
            stageLoadFailedView
        } else {
            loadedBody
                // 앱을 내려 둔 시간은 걸린 시간에서 뺌 (loadedBody 안의 긴 수식어 묶음에 더 붙이면 컴파일러가 타입을 못 풂)
                .onChange(of: scenePhase) { _, phase in viewModel.setTimerPaused(phase == .background) }
        }
    }

    /// 스테이지 로딩 실패 시 표시되는 폴백 화면
    private var stageLoadFailedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.45))
            Text("스테이지를 불러올 수 없어요")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.primary)
            Text("데이터가 없거나 손상됐어요.\n잠시 후 다시 시도해주세요.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                exitStage()  // 이전 화면으로 복귀
            } label: {
                Text("돌아가기")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                    .background(Color.darkInk)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.appBackground.ignoresSafeArea())
        .hideNavigationBar()  // iOS 전용 API 래퍼 (macOS no-op)
    }

    private var loadedBody: some View {
        GeometryReader { geo in
        ZStack(alignment: .top) {
            // 화면 폭에 따라 레이아웃 분기 — 아이폰: 세로 스택(가로모드는 좌-맵/우-코드) / 아이패드·맥: 좌-코드/우-맵 분할 (아이패드 세로만 위-맵/아래-코드)
            // (아이패드는 폭 조건이 아니라 isPadIdiom으로 정확히 걸러서, 아이폰 가로모드는 절대 이 분기를 안 탐)
            if geo.size.width >= LayoutBreakpoint.wide {
                #if os(macOS)
                splitGameLayout(totalWidth: geo.size.width)
                #else
                if isPadIdiom {
                    if geo.size.height > geo.size.width {
                        padPortraitGameLayout(totalHeight: geo.size.height)
                    } else {
                        padLandscapeGameLayout(totalWidth: geo.size.width)
                    }
                } else {
                    wideGameLayout(totalWidth: geo.size.width)
                }
                #endif
            } else {
                compactGameLayout
            }

            // MARK: 실패 토스트 오버레이 — 상단에서 내려오는 배너
            if viewModel.gameState == .failure {
                failureToast
                    .padding(.top, 60)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            // MARK: 클리어 오버레이 — 전체 화면 덮기
            if viewModel.gameState == .success {
                ClearOverlayView(
                    stars: viewModel.clearedStars,
                    elapsedTime: viewModel.elapsedTime,
                    attemptCount: viewModel.attemptCount,
                    blockCount: viewModel.totalBlockCount,
                    stageLabel: "\(stage.chapter)-\(stage.stageNumber)",
                    stageName: stage.name,
                    threeStarCut: stage.starThresholds.threeStar,
                    isLastStage: viewModel.nextStageNumber == nil,
                    heading: stage.specialHeading,
                    lastStageButtonTitle: stage.lastButtonTitle,
                    finishButtonTitle: stage.finishButtonTitle,
                    itemHint: viewModel.itemHint,
                    codeBlocks: viewModel.codeBlocks,
                    newBadges: viewModel.newAchievements,
                    onClose: {
                        // 닫기 → 챕터 화면으로 이동 (빈 스택이면 무시 — 언더플로우 방지)
                        exitStage()
                    },
                    onRetry: {
                        // 다시 도전 → 블럭 유지, 캐릭터·도전 횟수·걸린 시간만 새 판으로 리셋
                        viewModel.retry()
                    },
                    onNext: {
                        // 다음 스테이지 → 현재 스테이지 pop 후 다음 스테이지 push
                        // 별 3개 + 마지막 스테이지: 챕터 선택 화면까지 2번 pop
                        viewModel.reset()
                        // 리셋 애니메이션이 시작된 뒤 0.15초 있다가 화면을 바꿈
                        Task {
                            try? await Task.sleep(for: .seconds(0.15))
                            if let next = viewModel.nextStageNumber {
                                navPath.pop()
                                navPath.append(AppRoute.stage(chapter: stage.chapter, number: next))
                            } else {
                                // 마지막(종합) 스테이지를 별 3개로 클리어 → "챕터 목록으로"
                                // 진입 경로(홈 바로 시작 / 챕터 둘러보기)와 무관하게
                                // 항상 챕터 선택 화면으로 결정적 이동 (pop 횟수 의존 제거)
                                returnToChapterList()
                            }
                        }
                    },
                    onFinish: {
                        // 마무리 버튼 (별 1~2개 + 마지막/종합 스테이지):
                        // 진입 경로와 무관하게 항상 챕터 선택 화면으로 결정적 이동 (랜덤 퍼즐은 새 퍼즐 — 그때 글자는 "한 판 더")
                        returnToChapterList()
                    }
                )
                .transition(.opacity)
            }

            // MARK: 클리어 기록을 저장하지 못했을 때 — 닫으면 클리어 화면은 그대로 이어짐
            if viewModel.showsSaveFailedNotice {
                ConfirmCardOverlay(icon: "exclamationmark.triangle.fill", title: "기록을 저장하지 못했어요",
                                   message: "이번 기록은 남지 않았어요. 기기의 저장 공간을 확인하고 다시 도전해 주세요.",
                                   accentColor: .switchOrange, primaryTitle: "확인",
                                   onPrimary: viewModel.dismissSaveFailedNotice,
                                   onDismiss: viewModel.dismissSaveFailedNotice)
                    .transition(.opacity)
            }

            // MARK: 처음 만나는 블럭 설명 — 새 블럭이 처음 나오는 스테이지에서 딱 한 번
            if let item = intro.current {
                ConfirmCardOverlay(icon: item.block.iconName, title: item.title, message: item.message,
                                   accentColor: item.block.blockColor, primaryTitle: "알겠어요",
                                   onPrimary: advanceIntro, onDismiss: advanceIntro)
                    .transition(.opacity)
            }

            // MARK: 함수를 하나 더 넣으려 할 때 — 함수는 코드에 하나만
            if viewModel.showsSingleFunctionNotice {
                ConfirmCardOverlay(icon: BlockType.functionBlock.iconName, title: "함수는 하나만 만들 수 있어요",
                                   message: "이미 만든 함수에 블럭을 더 넣고, \"함수\u{00A0}부르기\"로 필요한 곳마다 불러 보세요.",  // 줄바꿈 없는 공백 — "함수 / 부르기"로 갈라지지 않게
                                   accentColor: BlockType.functionBlock.blockColor, primaryTitle: "알겠어요",
                                   onPrimary: viewModel.dismissSingleFunctionNotice,
                                   onDismiss: viewModel.dismissSingleFunctionNotice)
                    .transition(.opacity)
            }

            // MARK: 끌기 고스트 — 모든 UI 위에 렌더링 (손가락 위치는 이 층만 읽음)
            DragGhostLayer(drag: drag, viewModel: viewModel)
        }
        .animation(.spring(duration: 0.3), value: viewModel.gameState)
        .animation(.easeInOut(duration: 0.2), value: viewModel.showsSingleFunctionNotice)
        .animation(.easeInOut(duration: 0.2), value: viewModel.showsSaveFailedNotice)
        .background(Color.appBackground.ignoresSafeArea())
        .onAppear { setupScene() }  // 씬 초기화
        // 실행 중에 화면을 떠나면 실행을 멈춤 — 실행 중엔 설정 버튼이 비활성이라 이 조건은 화면 이탈 때만 걸림
        // (조건 없이 리셋하면 설정 모달을 열 때도 onDisappear가 불려 캐릭터가 원위치되는 부작용이 생김)
        .onDisappear {
            if viewModel.gameState == .running { viewModel.reset() }
        }
        // 색상 모드 변경 시 씬 색상 갱신
        .onChange(of: colorScheme) { _, newScheme in
            scene?.updateColorScheme(isDark: newScheme == .dark)
        }
        // 실행 시작 시 코드 패널을 자동으로 축소해 맵을 크게 보여줌(아이폰·아이패드 세로 전용 —
        // 와이드/맥은 맵 크기가 isPanelExpanded와 무관해 실질적 영향 없음)
        .onChange(of: viewModel.gameState) { _, newState in
            if newState == .running {
                withAnimation(.spring(duration: 0.3)) { isPanelExpanded = false }
            }
            if newState == .success { onCleared?(viewModel.totalBlockCount) }
        }
        // 처음 만나는 블럭이 있으면 화면이 자리 잡은 뒤에 설명을 띄움 (진입 전환과 겹치지 않게 잠깐 기다림)
        // 기다리는 사이 화면을 떠났으면 띄우지 않음 — 안 보여 준 설명이 수집으로 기록되지 않게 (다음에 들어올 때 다시 확인)
        .task {
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            withAnimation(.easeInOut(duration: 0.2)) { intro.start(for: stage) }
        }
        .hideNavigationBar()  // iOS 전용 API 래퍼 (macOS no-op)
        }  // GeometryReader 끝
    }

    // MARK: - 컴팩트(아이폰) 게임 레이아웃

    /// 코드 패널 확장(편집) 상태일 때 맵의 최대 너비 — 이 상태에선 코드 영역이 우선이라 맵은 참고용 크기로 축소
    /// (축소 상태/실행 중엔 이 제한 없이 기존처럼 화면 폭 꽉 채운 정사각형)
    private let compactMapMaxWidthWhenExpanded: CGFloat = 260

    /// 기존 세로 스택 레이아웃 — 내비게이션 + 정사각 맵 + (정보 바) + 코드 패널
    /// 코드 패널이 확장(편집) 상태면 맵이 작아지고 그만큼 코드 영역이 남은 공간을 전부 가져감 —
    /// 축소(칩 요약) 상태면 맵이 다시 커짐. 실행(▶) 시 자동으로 축소돼 캐릭터 이동을 크게 볼 수 있음
    private var compactGameLayout: some View {
        VStack(spacing: 0) {

            // MARK: 상단 네비게이션
            navigationBar

            // MARK: 맵 영역 — GeometryReader로 너비를 읽어 정사각형 고정, 확장 상태면 최대 폭 제한
            GeometryReader { geo in
                mapView
                    .frame(width: geo.size.width, height: geo.size.width)
            }
            .aspectRatio(1.0, contentMode: .fit)  // 항상 정사각형 유지
            .frame(maxWidth: isPanelExpanded ? compactMapMaxWidthWhenExpanded : .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 8)
            .animation(.spring(duration: 0.3), value: isPanelExpanded)

            // MARK: 코드 영역 + 팔레트 + 컨트롤 (칩 카드+팔레트+컨트롤 바 한 덩어리)
            // 확장/축소 두 상태 모두 CodePanelView 내부(코드 리스트 또는 칩 카드)가 남은 공간을
            // 직접 흡수하도록 되어 있어, 여기서 별도 Spacer 없이도 팔레트+컨트롤 바가 항상 화면
            // 맨 아래에 붙고 카드가 그 사이 공간을 자연스럽게 채움
            codePanel()
        }
    }

    // MARK: - 와이드(아이폰 가로모드) 게임 레이아웃

    /// 좌측(내비게이션+맵+스테이지 정보) / 우측(코드 패널) 분할 레이아웃
    /// - Parameter totalWidth: 전체 화면 폭 — 좌측 열 너비 계산에 사용
    private func wideGameLayout(totalWidth: CGFloat) -> some View {
        // 좌측 열 너비 — 화면의 46%를 기준으로 400~640pt 사이로 제한
        let leftWidth = min(max(totalWidth * 0.46, 400), 640)

        return HStack(spacing: 0) {

            // ── 좌측: 내비게이션 + 정사각 맵 + 스테이지 정보 ──
            VStack(spacing: 0) {
                navigationBar

                // 정사각형 맵 (좌측 열 폭 기준으로 크기 결정)
                mapView
                    .aspectRatio(1.0, contentMode: .fit)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 8)

                Spacer(minLength: 0)
            }
            .frame(width: leftWidth)

            // ── 우측: 코드 패널 (확장/축소 토글 없이 항상 펼쳐서 코드 리스트가 남은 높이를 전부 사용) ──
            // 가로모드는 이미 좌우 분할로 공간이 넉넉해서 세로모드용 축소 기능이 필요 없음
            codePanel(alwaysExpanded: true)
                .padding(.top, 8)
        }
    }

    #if os(macOS)
    // MARK: - 맥 게임 레이아웃
    // 좌: 코드 패널(왼쪽 세로 팔레트 + 코드 리스트) / 우: 정사각 맵(남은 공간) — 아이패드 가로는 padLandscapeGameLayout
    // 화면 스택에 올라온 게임(맥 툴바 뒤로가기가 있는 경우)은 제목·별 기준·실행 버튼을 창 툴바로 올려 위 바를 없앰
    // 시트로 뜬 에디터 테스트 플레이는 툴바가 없으므로 예전처럼 화면 안 위 바를 씀

    private func splitGameLayout(totalWidth: CGFloat) -> some View {
        let leftWidth = min(max(totalWidth * 0.38, 440), 540)  // 코드 패널 폭 (세로 팔레트 줄 포함)

        return VStack(spacing: 0) {
            if showsOwnBackButton {
                navigationBar
            }

            HStack(spacing: 0) {
                // 좌측 — 코드 패널 (좌우 분할로 공간이 넉넉해 확장/축소 토글 없이 항상 펼침)
                codePanel(alwaysExpanded: true)
                    .frame(width: leftWidth)

                // 우측 — 정사각형 맵 (상한선 없이 남은 공간을 가득 채우고 가운데 정렬)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    mapView
                        .aspectRatio(1.0, contentMode: .fit)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(stage.name)
        .navigationSubtitle(stage.navCaption)
        .toolbar {
            if !showsOwnBackButton {
                // 별 기준·보석·획득 별 — 툴바 유리 배경 없이 글자만
                ToolbarItem(placement: .primaryAction) {
                    macStageStatus
                }
                .sharedBackgroundVisibility(.hidden)
                // 되돌리기·실행·한 단계·설정 — 3D 버튼 모양 그대로 (유리 배경 없이)
                ToolbarItem(placement: .primaryAction) {
                    macControlsInline
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }

    /// 툴바용 스테이지 상태 — 별 기준 두 줄 + 보석 카운터 + 획득 별
    private var macStageStatus: some View {
        HStack(spacing: 12) {
            starCriteria
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let items = stage.mapData.items, !items.isEmpty {
                GemCounter(viewModel: viewModel, total: items.count)
            }

            StarRatingView(earned: viewModel.clearedStars, size: 13)

            hintButton
                .help("힌트")
        }
        .padding(.trailing, 8)
    }
    #endif

    // MARK: - 아이패드 가로 게임 레이아웃

    /// 좌: 코드 패널(세로로 길게) / 우: 정사각 맵(남은 공간을 가득) — 맥 분할과 같은 구성에 아이패드 값
    /// (팔레트 블럭이 아이패드에서 커져서 코드 패널을 맥보다 넓게)
    private func padLandscapeGameLayout(totalWidth: CGFloat) -> some View {
        let leftWidth = min(max(totalWidth * 0.42, 460), 600)  // 팔레트 블럭 7개가 한 줄에 들어가는 폭

        return VStack(spacing: 0) {
            navigationBar
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { navigationBarHeight = $0 }

            HStack(spacing: 0) {
                // 좌측 — 코드 패널 (공간이 넉넉해 확장/축소 토글 없이 항상 펼침)
                codePanel(alwaysExpanded: true)
                    .frame(width: leftWidth)

                // 우측 — 정사각형 맵 (남은 공간을 가득 채우고 가운데 정렬)
                // 아래에도 위 바 높이만큼 비워서 화면 위·아래 여백이 같게 (예전엔 위 바 아래 공간의 가운데라 맵이 아래로 치우쳐 보였음)
                mapView
                    .aspectRatio(1.0, contentMode: .fit)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 8)
                    .padding(.bottom, navigationBarHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - 아이패드 세로 게임 레이아웃

    /// 위: 정사각 맵 / 아래: 코드 패널
    /// 세로 화면에서 좌우로 나누면 패널이 좁아져 팔레트 블럭이 밖으로 밀리고 맵도 작아지므로 위아래로 쌓음
    /// - Parameter totalHeight: 전체 화면 높이 — 코드 패널이 쓸 공간을 남기려고 맵을 55%까지로 제한
    ///   (예전 50%는 블럭이 적을 때 코드 칸이 넓게 비어서 맵을 조금 키움)
    private func padPortraitGameLayout(totalHeight: CGFloat) -> some View {
        // 위 바·맵·코드 패널·팔레트·컨트롤 바를 전부 한 기둥(880pt)에 넣어 좌우 끝선을 맞춤
        // (예전엔 맵은 가운데 좁게, 패널·팔레트는 화면 끝까지, 컨트롤 바는 따로 좁아서 줄마다 폭이 달랐음)
        VStack(spacing: 0) {
            navigationBar

            mapView
                .aspectRatio(1.0, contentMode: .fit)
                // 패널을 펼치면 맵을 줄여 코드 영역을 넓히고, 접으면 맵을 키움 (아이폰과 같은 방식 — 실행하면 자동으로 접힘)
                .frame(maxHeight: totalHeight * (isPanelExpanded ? 0.30 : 0.55))
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                // 코드 패널(늘어나는 목록)과 공간을 반씩 나눠 갖지 않고 맵이 먼저 크기를 가짐 — 맨 바깥에 둬야 VStack이 읽음
                .layoutPriority(1)

            // 위쪽 핸들(∨/∧)로 패널을 펼치고 접음 — 아이패드 가로·맥은 공간이 넉넉해 토글 없이 항상 펼침
            codePanel()
        }
        .animation(.spring(duration: 0.3), value: isPanelExpanded)
        .frame(maxWidth: 880)
        .frame(maxWidth: .infinity)
    }

    // MARK: - 코드 패널

    /// 모든 레이아웃이 함께 쓰는 코드 패널 — 드래그 상태는 고스트 오버레이와 공유
    private func codePanel(alwaysExpanded: Bool = false) -> some View {
        CodePanelView(
            viewModel: viewModel,
            drag: drag,
            isPanelExpanded: $isPanelExpanded,
            alwaysExpanded: alwaysExpanded
        )
    }

    /// 별 3개·2개 기준 두 줄 — 글자 크기·색은 쓰는 쪽(위 바·맥 툴바)에서 정함
    private var starCriteria: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text("★★★ \(stage.starThresholds.threeStar)블럭 이하")
            Text("★★☆ \(stage.starThresholds.twoStar)블럭 이하")
        }
        // VoiceOver — "검은 별 검은 별…" 대신 뜻으로 읽음
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stage.starThresholds.threeStar)블럭 이하면 별 3개, \(stage.starThresholds.twoStar)블럭 이하면 별 2개")
    }

    // MARK: - 힌트 버튼

    /// 전구 카드 버튼 — 누르면 힌트 시트 (실행 중에도 열 수 있음, 코드는 바꾸지 않음)
    private var hintButton: some View {
        Button {
            SoundService.shared.play(.buttonTap)
            showsHint = true
        } label: {
            CardIconLabel(icon: "lightbulb", fontSize: 15, background: .panelBackground, shadowOpacity: 0.10, shadowY: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("힌트")
        .sheet(isPresented: $showsHint) { HintSheet(stage: stage) }
    }

    // MARK: - 상단 네비게이션 바

    private var navigationBar: some View {
        HStack(alignment: .center, spacing: 12) {

            // 뒤로가기 버튼 (그림자 있는 카드 버튼)
            // 맥은 NavigationStack 툴바에 자체 뒤로가기 버튼을 따로 두므로 이 버튼은 숨김(중복 방지)
            if showsOwnBackButton {
                Button {
                    SoundService.shared.play(.buttonTap)
                    exitStage()
                } label: {
                    CardIconLabel(icon: "chevron.left", fontSize: 15, background: .panelBackground, shadowOpacity: 0.10, shadowY: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
            }

            // 스테이지 제목 — 스테이지 번호 + 이름
            VStack(alignment: .leading, spacing: 2) {
                // "STAGE 1-3" 형식 서브타이틀
                Text(stage.navCaption)
                    .font(.system(size: isPadIdiom ? 13 : 11, weight: .semibold))  // 아이패드는 글자를 키움 (13인치에서 아이폰 크기는 점처럼 작았음)
                    .foregroundStyle(.secondary)
                    .tracking(1.2)
                // 스테이지 이름
                Text(stage.name)
                    .font(.system(size: isPadIdiom ? 24 : 17, weight: .bold))
                    .foregroundStyle(.primary)
            }

            Spacer()

            // 별 기준 블럭 수 — 별점 아이콘 왼쪽에 배치 (예전엔 맵 아래 별도 정보 바에 있었음)
            // 한 줄로 붙이면 좁은 화면에서 단어 중간이 어색하게 줄바꿈되므로 기준 2개를 줄로 나눠 배치
            starCriteria
                .font(.system(size: isPadIdiom ? 13 : 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            // 보석 수집 카운터 — 보석이 있는 스테이지에서만 표시 (기믹 없는 기존 스테이지는 items가 nil이라 렌더 안 됨)
            if let items = stage.mapData.items, !items.isEmpty {
                GemCounter(viewModel: viewModel, total: items.count)
            }

            // 별점 표시 — 클리어 후 획득한 별 수 반영
            StarRatingView(earned: viewModel.clearedStars, size: isPadIdiom ? 18 : 13)

            // 힌트 — 말 힌트와 가장 짧은 길 (뒤로가기와 같은 카드 버튼)
            hintButton

            #if os(macOS)
            // 맥 전용: 되돌리기/실행/설정을 별점 오른쪽에 압축 배치
            macControlsInline
            #endif
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    #if os(macOS)
    // MARK: - 맥 전용 상단바 컨트롤 (되돌리기 / 실행 / 설정)

    @State private var showMacSettings = false

    private var macControlsInline: some View {
        HStack(spacing: 8) {
            macIconButton(icon: viewModel.characterMoved ? "arrow.uturn.backward" : "arrow.counterclockwise") {
                viewModel.resetOrClear()
            }
            .disabled(viewModel.isRunningContinuously)  // 단계별 실행 중에는 리셋으로 멈출 수 있음
            .help(viewModel.characterMoved ? "처음 자리로" : "코드 비우기")
            .accessibilityLabel(viewModel.characterMoved ? "처음 자리로" : "코드 비우기")

            macRunButton

            // 한 칸씩 실행 — 누를 때마다 강조된 블럭 하나만 실행
            macIconButton(icon: "forward.end.fill") {
                viewModel.step()
            }
            .disabled(!viewModel.canStep)
            .keyboardShortcut("'", modifiers: .command)  // ⌘' 한 단계
            .help("한 단계 실행 (⌘')")
            .accessibilityLabel("한 단계 실행")
            .opacity(viewModel.canStep ? 1 : 0.45)

            macIconButton(icon: "gearshape") {
                showMacSettings = true
            }
            .disabled(viewModel.gameState == .running)
            .help("설정")
            .accessibilityLabel("설정")
            .sheet(isPresented: $showMacSettings) {
                SettingsView()
                .preferredColorScheme(SettingsService.shared.theme.colorScheme)
            }
        }
    }

    /// 상단바용 소형 아이콘 버튼 — 되돌리기/설정
    /// iOS 컨트롤 바와 동일한 공용 Bevel3DButtonLabel 사용 (색상·베벨 강도 규칙 동일, 크기만 축소)
    private func macIconButton(icon: String, action: @escaping () -> Void) -> some View {
        PressableButton {
            SoundService.shared.play(.buttonTap)
            action()
        } label: { isPressed in
            Bevel3DButtonLabel(color: Color.controlIconButtonFace, width: 34, height: 34, cornerRadius: 10,
                               topDepth: 1.5, botDepth: 2,
                               topOverlayOpacity: colorScheme == .dark ? 0.12 : 0.28,
                               bottomOverlayOpacity: colorScheme == .dark ? 0.30 : 0.22,
                               isPressed: isPressed) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.secondary)
            }
        }
    }

    /// 상단바용 실행 버튼 — 비활성/실행중은 회색, 활성은 민트 (켜짐·글자·동작 규칙은 GameViewModel이 정해 아이폰 컨트롤 바와 공유)
    private var macRunButton: some View {
        let color: Color = viewModel.isRunButtonActive ? Color.runButtonActiveMint : Color.runButtonInactiveGray

        return PressableButton {
            SoundService.shared.play(.buttonTap)
            viewModel.runOrContinue()  // 단계별 중에는 남은 블럭을 이어서 실행
        } label: { isPressed in
            Bevel3DButtonLabel(color: color, width: 84, height: 34, cornerRadius: 10,
                               topDepth: 1.5, botDepth: 2,
                               isPressed: isPressed) {
                HStack(spacing: 5) {
                    if viewModel.isRunningContinuously {
                        ProgressView().progressViewStyle(.circular).tint(.white).scaleEffect(0.6)
                    } else {
                        Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                    }
                    Text(viewModel.runButtonTitle)
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(.white)
            }
        }
        .disabled(!viewModel.isRunButtonActive)  // ⌘R도 함께 막힘 (터치만 막으면 VoiceOver가 누를 수 있는 버튼으로 읽음)
        .keyboardShortcut("r", modifiers: .command)  // ⌘R 실행
        .help("실행 (⌘R)")
    }
    #endif

    // MARK: - SpriteKit 맵 뷰

    private var mapView: some View {
        mapContent
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("게임 맵")
    }

    private var mapContent: some View {
        Group {
            if let scene {
                // 씬이 준비됐으면 SpriteView 표시
                SpriteView(scene: scene, options: [.allowsTransparency])
                    .background(Color.mapBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(
                        // 맵 테두리
                        RoundedRectangle(cornerRadius: 20)
                            .strokeBorder(Color.separatorColor, lineWidth: 1)
                    )
            } else {
                // 씬 로딩 중: 배경 + 로딩 인디케이터
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.mapBackground)
                    .overlay(ProgressView())
            }
        }
    }

    // MARK: - 실패 토스트 배너

    /// 실행 실패 시 상단에서 내려오는 빨간 배너
    private var failureToast: some View {
        HStack(spacing: 12) {
            // 실패 아이콘
            Image(systemName: "xmark.octagon.fill")
                .font(.system(size: 20))
                .foregroundStyle(.white)

            // 실패 메시지 (예: "벽에 부딪혔어요 · 라인 3")
            Text(viewModel.failureMessage)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)

            Spacer()

            // 리셋 버튼 — 캐릭터를 시작 위치로 되돌림
            // buttonStyle(.plain) 필수 — 없으면 맥에서 네이티브 회색 버튼 모양으로 렌더링됨
            Button("리셋") {
                viewModel.reset()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.25))
            .clipShape(Capsule())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            Color.red.opacity(0.92)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: Color.red.opacity(0.3), radius: 10, y: 4)
        )
        .padding(.horizontal, 16)
    }

    // MARK: - 처음 만나는 블럭 설명

    /// 지금 설명을 닫고 다음 것을 띄움 — 뷰는 전환 효과만 맡고, 순서와 수집 기록은 BlockIntroViewModel이 처리
    private func advanceIntro() {
        withAnimation(.easeInOut(duration: 0.2)) { intro.advance() }
    }

    // MARK: - 나가기·챕터 목록 복귀

    /// 화면 나가기 — onExit이 있으면 그 동작, 없으면 navPath 뒤로 (빈 스택이면 무시 — 언더플로우 방지)
    private func exitStage() {
        if let onExit {
            onExit()
        } else {
            navPath.pop()
        }
    }

    /// 챕터 목록으로 — 세 셸이 넣어 준 동작(onReturnToChapterList)을 씀
    private func returnToChapterList() {
        if let onNewPuzzle {
            onNewPuzzle()  // 랜덤 퍼즐은 한 판 더
        } else if onExit != nil {
            exitStage()  // 사용자 맵은 챕터 목록이 없어 나가기 동작으로 복귀
        } else if let onReturnToChapterList {
            onReturnToChapterList()
        } else {
            exitStage()
        }
    }

    // MARK: - 씬 초기화

    /// GameScene을 생성하고 ViewModel과 연결
    private func setupScene() {
        // 이미 씬이 있으면 재생성하지 않음 — 설정 fullScreenCover가 닫히며
        // onAppear가 다시 호출돼도 맵/캐릭터 상태가 초기화되지 않도록 가드
        guard scene == nil else { return }
        let gameScene = GameScene(mapData: stage.mapData)
        // 현재 색상 모드에 맞춰 씬 색상 설정
        gameScene.updateColorScheme(isDark: colorScheme == .dark)
        // 씬을 그리기 담당으로 연결 (VM은 판이 바뀔 때 알리기만 함)
        viewModel.renderer = gameScene
        self.scene = gameScene
    }
}

// MARK: - 끌기 고스트 층
/// 손가락을 따라다니는 고스트 블럭 — 위치가 1초에 60~120번 바뀌므로 이 작은 층만 다시 그려지도록 StageView에서 떼어 냄
private struct DragGhostLayer: View {
    let drag: BlockDragState
    let viewModel: GameViewModel

    var body: some View {
        ZStack {
            // 팔레트에서 끌어 오는 블럭
            if let type = drag.paletteType {
                ghostBlock(type: type, at: drag.palettePosition)
            }
            // 코드 리스트 순서 변경 — 팔레트 고스트와 같은 층
            if let reorderIndex = drag.reorderIndex, viewModel.codeBlocks.indices.contains(reorderIndex) {
                reorderGhost(block: viewModel.codeBlocks[reorderIndex], at: drag.reorderPosition)
            }
        }
        .allowsHitTesting(false)  // 고스트는 터치 통과
    }


    /// 드래그 중 손가락 위치에 표시되는 반투명 고스트 블럭
    private func ghostBlock(type: BlockType, at position: CGPoint) -> some View {
        // 드래그 위치가 코드 리스트 영역 안인지 — 밖이면 흐리게 표시(놓으면 취소됨을 알림)
        let insideCodeArea = drag.paletteInside
        return VStack(spacing: 5) {
            Image(systemName: type.iconName)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
            Text(type.displayName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: 72, height: 72)
        .background(type.blockColor)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: type.blockColor.opacity(0.5), radius: 14, y: 6)
        .scaleEffect(1.1)  // 손가락 위에 살짝 크게
        .opacity(insideCodeArea ? 1.0 : 0.45)  // 영역 밖이면 흐리게 — 여기서 놓으면 취소
        .position(x: position.x, y: position.y - 50)  // 손가락 위쪽에 표시
        .allowsHitTesting(false)  // 고스트 블럭은 터치 통과
        .transition(.scale(scale: 0.7).combined(with: .opacity))
        .animation(.spring(duration: 0.2), value: drag.paletteType != nil)
        .animation(.easeInOut(duration: 0.15), value: insideCodeArea)
    }

    /// 코드 리스트 내 순서 변경(재정렬) 중 손가락 위치에 표시되는 고스트 — 팔레트 고스트와 동일한 스타일
    /// (전체 행 대신 아이콘+이름 칩으로 단순화 — 순서 변경 중엔 삭제 버튼 등 부가 컨트롤이 필요 없음)
    private func reorderGhost(block: Block, at position: CGPoint) -> some View {
        let insideCodeArea = drag.reorderInside
        return HStack(spacing: 8) {
            Image(systemName: block.type.iconName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            Text(block.type.displayName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(block.type.blockColor)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .shadow(color: block.type.blockColor.opacity(0.5), radius: 14, y: 6)
        .scaleEffect(1.05)
        .opacity(insideCodeArea ? 1.0 : 0.45)  // 코드 영역 밖이면 흐리게 — 여기서 놓으면 취소(순서 변경 없음)
        .position(x: position.x, y: position.y)
        .allowsHitTesting(false)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
        .animation(.spring(duration: 0.2), value: drag.reorderIndex != nil)
        .animation(.easeInOut(duration: 0.15), value: insideCodeArea)
    }
}

// MARK: - 보석 카운터
/// 상단 보석 개수 — 캐릭터가 움직일 때마다 판(board) 전체가 바뀌므로, 판을 읽는 곳을 이 작은 뷰로 떼어 내
/// 걸음마다 게임 화면 전체가 다시 계산되지 않게 함
private struct GemCounter: View {
    let viewModel: GameViewModel
    let total: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "diamond.fill")
                .font(.system(size: isPadIdiom ? 13 : 10))
                .foregroundStyle(Color.accentMint)
            Text("\(viewModel.collectedItems.count)/\(total)")
                .font(.system(size: isPadIdiom ? 16 : 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("보석 \(total)개 중 \(viewModel.collectedItems.count)개")
    }
}

// MARK: - 특별 스테이지 표기
extension Stage {

    /// 내 맵·일일 퍼즐·랜덤 퍼즐의 상단 이름 — 기본 스테이지는 "STAGE 1-1"
    var navCaption: String {
        switch kind {
        case .customMap: "MY MAP"
        case .dailyPuzzle: "DAILY"
        case .randomPuzzle: "RANDOM"
        case .regular: "STAGE \(chapter)-\(stageNumber)"
        }
    }

    /// 클리어 화면 제목 — nil이면 기본 스테이지 레이블
    var specialHeading: String? {
        switch kind {
        case .customMap: "MY MAP"
        case .dailyPuzzle: "DAILY PUZZLE"
        case .randomPuzzle: "RANDOM PUZZLE"
        case .regular: nil
        }
    }

    /// 클리어 화면 마지막 버튼 글자
    var lastButtonTitle: String {
        switch kind {
        case .customMap: "나만의 맵으로"
        case .dailyPuzzle: "홈으로"
        case .randomPuzzle: "한 판 더"
        case .regular: "챕터 목록으로"
        }
    }

    /// 별 1~2개 클리어 화면의 마지막 버튼 글자 — 랜덤 퍼즐은 누르면 새 퍼즐이 열리므로 별 3개 화면과 같은 글자
    var finishButtonTitle: String { kind == .randomPuzzle ? lastButtonTitle : "마무리" }
}

// 프리뷰 전용 샘플 — 출시 빌드에는 넣지 않음
#if DEBUG
// MARK: - Preview용 샘플 데이터

extension Stage {
    /// 간단한 3×3 직선 맵 스테이지 (프리뷰용)
    static var preview: Stage {
        Stage(
            id: "ch1_stage1",
            chapter: 1,
            stageNumber: 1,
            name: "첫 걸음",
            mapData: MapData(
                grid: [
                    [0, 1, 0],
                    [0, 1, 0],
                    [0, 1, 0]
                ],
                start: Position(x: 1, y: 2),
                startDirection: .up,
                goal: Position(x: 1, y: 0)
            ),
            starThresholds: StarThresholds(threeStar: 2, twoStar: 4)
        )
    }

    /// 복잡한 5×5 미로 스테이지 (프리뷰용)
    static var previewComplex: Stage {
        Stage(
            id: "ch1_stage5",
            chapter: 1,
            stageNumber: 5,
            name: "뒤로 한 칸",
            mapData: MapData(
                grid: [
                    [0, 0, 1, 1, 1],
                    [0, 0, 1, 0, 1],
                    [1, 1, 1, 0, 1],
                    [1, 0, 0, 0, 1],
                    [1, 1, 0, 1, 1]
                ],
                start: Position(x: 0, y: 2),
                startDirection: .up,
                goal: Position(x: 4, y: 0)
            ),
            starThresholds: StarThresholds(threeStar: 4, twoStar: 6)
        )
    }
}

#Preview("첫 걸음") {
    @Previewable @State var path = NavigationPath()
    StageView(stage: .preview, navPath: $path)
}

#Preview("뒤로 한 칸") {
    @Previewable @State var path = NavigationPath()
    StageView(stage: .previewComplex, navPath: $path)
}

// 좌우 분할 레이아웃 확인용 — 맥은 기본 프리뷰 창이 좁아 세로 스택으로 나오므로 창 크기를 키움
#if os(macOS)
#Preview("넓은 창") {
    @Previewable @State var path = NavigationPath()
    StageView(stage: .preview, navPath: $path)
        .frame(width: 1100, height: 720)
}
#else
#Preview("가로 화면", traits: .landscapeLeft) {
    @Previewable @State var path = NavigationPath()
    StageView(stage: .preview, navPath: $path)
}
#endif
#endif
