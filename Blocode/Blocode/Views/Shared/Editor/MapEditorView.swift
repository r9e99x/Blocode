//
//  MapEditorView.swift
//  Blocode
//
//  Created by 조준희 on 11/11/26.
//

import SwiftUI

// MARK: - MapEditorView
/// 맵 에디터 화면 — 격자, 도구, 안내, 확인·저장을 조립
/// 아이폰 세로(와 아이패드 세로)는 위에서 아래로 쌓고, 가로로 넓은 화면은 왼쪽 패널과 오른쪽 격자로 나눔
/// 상태와 규칙은 모두 MapEditorViewModel에 있고 이 화면은 그리기만 함
struct MapEditorView: View {

    @State private var editor: MapEditorViewModel

    private let onClose: () -> Void
    private let onSaved: ((CustomMap) -> Void)?
    /// 자체 뒤로가기 버튼 표시 여부 (맥은 툴바 버튼을 쓸 수 있도록 끌 수 있음)
    private let showsOwnBackButton: Bool

    @State private var showSettings = false
    @State private var showLeaveConfirm = false
    /// 테스트 플레이 중인 스테이지 — 값이 있으면 게임 화면을 전체 화면으로 띄움
    @State private var testStage: Stage?
    /// 알림으로 오늘의 퍼즐을 열려는 요청 창구 — @Observable이라 요청이 들어오면 다시 그려짐
    private let router = NotificationRouter.shared

    /// - Parameter editingID: 이미 저장된 맵을 고칠 때 그 맵의 번호 (없거나 손상된 맵이면 새 맵으로 열림)
    init(editingID: UUID? = nil, service: CustomMapService? = nil,
         showsOwnBackButton: Bool = true,
         onSaved: ((CustomMap) -> Void)? = nil,
         onClose: @escaping () -> Void) {
        // 맵 찾기와 저장소 연결은 ViewModel이 담당 — @State가 첫 객체를 계속 들고 있음 (다시 불려도 메모리 조회뿐이라 가벼움)
        _editor = State(initialValue: MapEditorViewModel.open(id: editingID, service: service))
        self.showsOwnBackButton = showsOwnBackButton
        self.onSaved = onSaved
        self.onClose = onClose
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { geo in
            Group {
                #if os(macOS)
                macLayout
                #else
                if geo.size.width > geo.size.height && geo.size.width >= LayoutBreakpoint.wide {
                    wideLayout
                } else if isPadIdiom && geo.size.width >= LayoutBreakpoint.wide {
                    padPortraitLayout
                } else {
                    compactLayout
                }
                #endif
            }
            .padding(16)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .overlay {
            if showLeaveConfirm { leaveConfirm }
        }
        .sheet(isPresented: $showSettings) { settingsSheet }
        // 테스트 플레이 — 스테이지가 생기면 열리고 nil이 되면 닫힘 (값 기반 표시)
        .fullScreenCoverCompat(item: $testStage) { stage in
            testPlayScreen(stage)
        }
        // 이름 길이 제한 — 규칙은 ViewModel, 자르는 시점만 화면이 알림 (입력칸이 잘린 글자로 갱신되도록 다음 갱신에서)
        .onChange(of: editor.name) { _, _ in editor.limitNameLength() }
        #if os(macOS)
        // 맥은 알림으로 오늘의 퍼즐을 열면 에디터가 사라짐 — 저장 안 한 내용이 있으면 이동을 미루고 나가기 확인부터 받음
        // (아이폰·아이패드는 퍼즐이 홈 탭에 열리고 에디터는 내 맵 탭에 그대로 남음)
        .onChange(of: editor.isDirty, initial: true) { _, isDirty in router.isHeldByEditor = isDirty }
        .onChange(of: router.pendingDailyPuzzle && router.isHeldByEditor) { _, isWaiting in
            if isWaiting { showLeaveConfirm = true }
        }
        .onDisappear { router.isHeldByEditor = false }
        #endif
        .hideNavigationBar()
    }

    // MARK: - 레이아웃

    /// 위에서 아래로: 상단 바 → 격자 → 안내 → 도구 → 버튼
    private var compactLayout: some View {
        VStack(spacing: 10) {
            topBar
            MapEditorGridView(editor: editor)
            hintLine
            // 아이폰은 도구 8개를 4×2 격자로 — 한 줄이면 칸이 좁아 글자가 작아졌음 (아이패드 좁은 창은 예전 한 줄 그대로)
            MapEditorToolPicker(editor: editor, isGrid: !isPadIdiom)
            actionBar(showsSettingsButton: true)
        }
        .frame(maxWidth: 640)          // 아이패드 세로에서 버튼이 너무 퍼지지 않게
        .frame(maxWidth: .infinity)
    }

    /// 아이패드 세로 — 위: 상단 바 → 큰 격자 / 아래: 도구(왼쪽)·맵 설정(오른쪽) → 버튼
    /// (예전엔 아이폰 배치를 가운데 640pt로 써서 격자 위아래와 양옆이 넓게 비었고, 맵 설정은 따로 시트를 열어야 했음)
    private var padPortraitLayout: some View {
        VStack(spacing: 14) {
            topBar
            MapEditorGridView(editor: editor)
            hintLine
            HStack(alignment: .top, spacing: 20) {
                // 왼쪽 — 도구 + 시작 방향 (오른쪽 칸이 크기·사용할 블럭까지 길어서 시작 방향은 왼쪽 빈자리로)
                VStack(alignment: .leading, spacing: 18) {
                    MapEditorToolPicker(editor: editor, isGrid: true)
                    MapEditorStartDirectionSection(editor: editor)
                }
                .frame(maxWidth: .infinity)
                MapEditorSettingsView(editor: editor, includesStartDirection: false)
                    .frame(maxWidth: .infinity)
            }
            actionBar(showsSettingsButton: false)  // 맵 설정이 화면에 있으니 설정 시트 버튼은 필요 없음
        }
    }

    /// 왼쪽: 상단 바·도구·설정·안내·버튼 / 오른쪽: 격자
    private var wideLayout: some View {
        HStack(spacing: 16) {
            VStack(spacing: 12) {
                topBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        MapEditorToolPicker(editor: editor, isGrid: true)
                        hintLine
                        MapEditorSettingsView(editor: editor)
                    }
                }
                actionBar(showsSettingsButton: false)
            }
            .frame(width: 320)

            MapEditorGridView(editor: editor)
        }
    }

    #if os(macOS)
    // MARK: - 맥 배치

    /// 맥 — 왼쪽: 세로 도구 줄 / 가운데: 격자 + 안내 / 오른쪽: 맵 설정(크기·시작 방향·사용할 블럭)
    /// 이름·되돌리기·확인·저장·테스트 플레이는 창 툴바로 (예전엔 왼쪽 320pt 칸에 전부 쌓여 있었음)
    private var macLayout: some View {
        HStack(spacing: 16) {
            VStack(spacing: 0) {
                MapEditorToolPicker(editor: editor, isVertical: true)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(width: 76)
            .background(Color.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18))

            VStack(spacing: 12) {
                MapEditorGridView(editor: editor)
                hintLine
            }
            .frame(maxWidth: .infinity)

            ScrollView {
                MapEditorSettingsView(editor: editor)
                    .padding(16)
            }
            .frame(width: 300)
            .background(Color.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18))
        }
        .toolbar { macToolbar }
        .toolbar(removing: .title)  // 가운데 이름 칸이 제목 역할
    }

    @ToolbarContentBuilder
    private var macToolbar: some ToolbarContent {
        // 뒤로 — 저장 안 한 내용이 있으면 확인 카드 (게임 화면 툴바 뒤로가기와 같은 모양)
        ToolbarItem(placement: .navigation) {
            Button {
                SoundService.shared.play(.buttonTap)
                requestClose()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                    .frame(width: 30, height: 30)
                    .background(Color.panelBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("[", modifiers: .command)  // ⌘[ 뒤로 (저장 안 했으면 확인 카드)
            .help("뒤로 (⌘[)")
            .accessibilityLabel("뒤로")
        }
        .sharedBackgroundVisibility(.hidden)

        // 맵 이름
        ToolbarItem(placement: .principal) {
            TextField("맵 이름", text: $editor.name)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .bold))
                .padding(.horizontal, 10)
                .frame(width: 260, height: 30)
                .background(Color.statCardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .sharedBackgroundVisibility(.hidden)

        // 되돌리기·다시 하기·확인·저장·테스트 플레이 — 버튼 모양은 그대로, 크기만 툴바에 맞춤
        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 8) {
                EditorIconButton(icon: "arrow.uturn.backward", label: "되돌리기", isEnabled: editor.canUndo, side: 32) {
                    editor.undo()
                }
                .help("되돌리기")
                EditorIconButton(icon: "arrow.uturn.forward", label: "다시 하기", isEnabled: editor.canRedo, side: 32) {
                    editor.redo()
                }
                .help("다시 하기")
                EditorTextButton(title: "확인", icon: "checkmark", height: 32) {
                    editor.validate()
                }
                .help("맵에 문제가 없는지 확인")
                Button {
                    SoundService.shared.play(.buttonTap)
                    save()
                } label: {
                    Text("저장")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Color.slateButtonFace)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .keyboardShortcut("s", modifiers: .command)  // ⌘S 저장
                .help("저장 (⌘S)")
                EditorTextButton(title: "테스트 플레이", icon: "play.fill", face: .runButtonActiveMint, height: 32) {
                    startTestPlay()
                }
                .keyboardShortcut("r", modifiers: .command)  // ⌘R 테스트 플레이 (게임 화면 실행과 같은 키)
                .help("테스트 플레이 (⌘R)")
            }
        }
        .sharedBackgroundVisibility(.hidden)
    }
    #endif

    // MARK: - 상단 바

    private var topBar: some View {
        HStack(spacing: 10) {
            if showsOwnBackButton {
                Button {
                    SoundService.shared.play(.buttonTap)
                    requestClose()
                } label: {
                    CardIconLabel(icon: "chevron.left", fontSize: 15, background: .panelBackground, shadowOpacity: 0.10, shadowY: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
            }

            TextField("맵 이름", text: $editor.name)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .bold))
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(Color.statCardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            Button {
                SoundService.shared.play(.buttonTap)
                save()
            } label: {
                Text("저장")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(Color.slateButtonFace)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 안내 줄

    /// 안내 한 줄 — 무엇을 보여 줄지(우선순위)는 ViewModel이 정함
    private var hintLine: some View {
        let hint = editor.hint
        return Text(hint.text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(hint.isProblem ? Color.failureRed : Color.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.statCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - 하단 버튼

    private func actionBar(showsSettingsButton: Bool) -> some View {
        HStack(spacing: 8) {
            EditorIconButton(icon: "arrow.uturn.backward", label: "되돌리기", isEnabled: editor.canUndo) {
                editor.undo()
            }
            EditorIconButton(icon: "arrow.uturn.forward", label: "다시 하기", isEnabled: editor.canRedo) {
                editor.redo()
            }
            if showsSettingsButton {
                EditorIconButton(icon: "slider.horizontal.3", label: "맵 설정") { showSettings = true }
            }
            EditorTextButton(title: "확인", icon: "checkmark") {
                editor.validate()
            }
            EditorTextButton(title: "테스트 플레이", icon: "play.fill", face: .runButtonActiveMint) {
                startTestPlay()
            }
        }
    }

    // MARK: - 설정 시트·나가기 확인

    private var settingsSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Text("맵 설정").font(.system(size: 17, weight: .bold))
                Spacer()
                Button("완료") { showSettings = false }
                    .font(.system(size: 15, weight: .semibold))
                    .buttonStyle(.plain)
            }
            .padding(20)
            ScrollView {
                MapEditorSettingsView(editor: editor)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .preferredColorScheme(SettingsService.shared.theme.colorScheme)
    }

    /// 만든 맵을 직접 플레이 — 클리어하면 그 블럭 수로 별 3개 기준이 내려감
    private func testPlayScreen(_ stage: Stage) -> some View {
        StageView(stage: stage, navPath: .constant(NavigationPath()),
                  onExit: { testStage = nil },
                  onCleared: { editor.recordTestClear(blockCount: $0) })
            .id(stage.id)
            .preferredColorScheme(SettingsService.shared.theme.colorScheme)
            #if os(macOS)
            .frame(minWidth: 960, minHeight: 680)  // 맥 시트는 내용 크기를 따르므로 게임 화면이 충분히 크도록
            #endif
    }

    private var leaveConfirm: some View {
        ConfirmCardOverlay(
            icon: "exclamationmark.triangle.fill",
            title: "저장하지 않고 나갈까요?",
            message: router.pendingDailyPuzzle ? "오늘의 퍼즐을 열면 고친 내용이 저장되지 않아요." : "고친 내용이 저장되지 않아요.",
            accentColor: .switchOrange,
            primaryTitle: "나가기",
            onPrimary: {
                showLeaveConfirm = false
                router.isHeldByEditor = false  // 기다리던 퍼즐이 있으면 셸이 이 화면을 퍼즐로 바꿈
                if !router.pendingDailyPuzzle { onClose() }
            },
            onDismiss: {
                showLeaveConfirm = false
                router.consumeDailyPuzzle()  // 계속 편집하기로 했으니 기다리던 퍼즐 요청은 버림
            },
            showsCancel: true
        )
    }

    // MARK: - 동작

    private func requestClose() {
        if editor.isDirty {
            showLeaveConfirm = true
        } else {
            onClose()
        }
    }

    private func save() {
        if let saved = editor.saveAndNotify() { onSaved?(saved) }
    }

    /// 확인을 통과한 맵만 테스트 플레이 — 통과하지 못하면 문제 목록이 안내 줄에 보임
    private func startTestPlay() {
        if let stage = editor.prepareTestPlay() { testStage = stage }
    }
}

#Preview("세로") {
    MapEditorView(onClose: {})
}

#if !os(macOS)
#Preview("가로", traits: .landscapeLeft) {
    MapEditorView(onClose: {})
}
#endif
