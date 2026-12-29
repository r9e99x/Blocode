//
//  GameViewModel.swift
//  Blocode
//
//  Created by 조준희 on 5/10/26.
//

import Foundation
import Observation

// MARK: - GameState
/// 게임의 현재 상태 — 뷰에서 상태에 따라 UI 분기 처리
enum GameState {
    case idle       // 대기 중 (블럭 편집 가능)
    case running    // 실행 중 (블럭 순서대로 캐릭터 이동 중)
    case success    // 클리어 성공
    case failure    // 실패 (벽 충돌 등)
}

// MARK: - GameViewModel
/// 게임 상태, 코드 블럭 목록, 실행 흐름을 관리하는 ViewModel
/// 판의 규칙은 GameBoard(Model)가, 그리기는 GameBoardRendering을 구현한 화면이 맡음
/// 메인 액터 소속(프로젝트 기본 격리): 모든 상태·실행 로직이 항상 메인 스레드에서만 처리됨
/// (수동 MainActor.run/DispatchQueue 디스패치 없이 관찰 대상 접근이 안전해짐)
@Observable
final class GameViewModel {

    // MARK: - 관찰 대상 프로퍼티 (View에서 감지)

    /// 현재 게임 상태 — 상태 변경 시 UI 자동 갱신
    private(set) var gameState: GameState = .idle

    /// 사용자가 추가한 코드 블럭 목록 (순서대로 실행)
    /// 쓰기를 열어 둔 이유: 테스트와 프리뷰가 초기 블럭을 넣는 데 사용 (화면은 편집 함수로만 변경)
    var codeBlocks: [Block] = [] {
        // 챕터 스테이지면 바뀔 때마다 저장 — 나갔다 와도 이어서 함 (오늘의·랜덤 퍼즐, 내 맵은 저장 안 함)
        didSet { if savesDraft { progress.solutions.saveDraft(codeBlocks, for: stage.id) } }
    }

    /// 코드를 자동 저장하는 스테이지인지 — 진행도를 남기는 스테이지 중 오늘의 퍼즐은 매일 바뀌어 제외
    private var savesDraft: Bool { stage.recordsProgress && !stage.isDailyPuzzle }

    /// 현재 실행 중인 블럭 경로 (하이라이트용) — nil이면 하이라이트 없음
    /// 경로 형식: [최상위 인덱스], [최상위, 자식], [최상위, 자식, 손자]
    /// (단일 Int는 중첩 블럭 실행 시 최상위 인덱스 공간과 충돌하므로 경로로 추적)
    private(set) var currentBlockPath: [Int]? = nil

    /// 실패한 블럭 경로 (빨간 하이라이트용) — nil이면 표시 안 함 (형식은 currentBlockPath와 동일)
    private(set) var failedBlockPath: [Int]? = nil

    /// 지금 함수 몸통을 실행하게 만든 "함수 부르기" 블럭 경로 — 몸통 실행 중에는 정의 안 줄과 함께 이 줄도 강조
    private(set) var callBlockPath: [Int]? = nil

    /// 함수 몸통 안에서 실패했을 때 그 몸통을 부른 "함수 부르기" 블럭 경로 — 정의 안 줄과 함께 빨간 표시
    private(set) var failedCallPath: [Int]? = nil

    /// 실패 이유 메시지 — 토스트 배너에 표시
    private(set) var failureMessage: String = ""

    /// 클리어 시 획득한 별 수 — ClearOverlayView에 전달
    private(set) var clearedStars: Int = 0

    /// 이번 클리어로 새로 얻은 업적 배지 — 클리어 화면 "새 배지" 알림 (없으면 빈 배열)
    private(set) var newAchievements: [Achievement] = []

    /// 클리어 기록을 저장하지 못했다는 안내 팝업 표시 여부 — 클리어 화면 위에 뜸
    private(set) var showsSaveFailedNotice = false

    func dismissSaveFailedNotice() { showsSaveFailedNotice = false }

    /// 만든 나만의 맵 수 — "맵 제작자" 배지 판정용 (테스트는 주입, 기본은 공용 저장소)
    private let customMapCount: () -> Int

    /// 클리어 시 걸린 시간 (초) — 스테이지 진입(또는 재도전)부터 클리어까지, 클리어 순간에 한 번 계산
    private(set) var elapsedTime: TimeInterval = 0

    /// 도전 횟수 — run() 호출 시마다 증가
    private(set) var attemptCount: Int = 0

    /// 캐릭터가 시작 위치에서 벗어났는지 (리셋 버튼 아이콘 결정용)
    private(set) var characterMoved: Bool = false

    /// 게임 판 상태의 원본 — 캐릭터 위치·방향, 모은 보석, 열린 문
    private(set) var board: GameBoard

    /// 수집한 보석 위치 집합 — 상단바 보석 카운터 표시 + 별점 계산에 사용
    /// (기믹 없는 스테이지는 항상 빈 상태로 아무 영향 없음)
    var collectedItems: Set<Position> { board.collectedItems }

    // MARK: - 내부 상태

    /// 현재 스테이지 데이터 — 별점 기준, 맵 정보 포함
    private(set) var stage: Stage

    /// 스테이지 로딩 실패 여부 — true이면 View가 폴백 UI를 표시
    /// (init에서 한 번만 결정되며 이후 변하지 않음)
    let loadFailed: Bool

    /// 판을 그리는 화면 — 변화만 알리고 구체 타입은 모름, 없어도 규칙은 정상 동작 (순환 참조 방지로 weak)
    @ObservationIgnored weak var renderer: GameBoardRendering?  // 그리기 담당 연결 — 화면 상태가 아니라 관찰하지 않음

    /// 클리어 기록 저장소 — 테스트는 메모리 저장소를 주입
    private let progress: ProgressService

    /// 실행 속도를 읽는 함수 — 기본은 설정값을 실시간으로 읽고, 테스트는 고정값을 주입
    private let executionSpeedProvider: () -> Double

    /// 애니메이션 대기 함수 (초 단위) — 기본은 실제 시간만큼 기다리고(취소되면 바로 깨어남),
    /// 테스트는 원하는 순간에 풀어 주는 대기를 넣어 "이동 도중" 같은 상태를 시간에 기대지 않고 만듦
    private let sleep: (Double) async -> Void

    /// 진행 중인 실행 Task — reset()에서 취소해 이전 실행이 새 실행과 겹치지 않게 함
    @ObservationIgnored private var runTask: Task<Void, Never>?

    /// 이번 실행이 단계별 실행인지 — 블럭 하나를 실행하기 전마다 사용자의 다음 단계를 기다림
    private var isStepMode = false

    /// 단계별 실행에서 다음 단계를 기다리는 지점 — step()·continueRun()·reset()이 깨움
    @ObservationIgnored private var stepContinuation: CheckedContinuation<Void, Never>?

    /// 다음 블럭을 실행하기 전에 멈춰 있는지 — 이때 강조된 블럭이 "다음에 실행할 블럭"
    private(set) var isWaitingForStep = false

    /// 이 Task의 실행이 아직 유효한지 — 상태만 보면 리셋 후 재실행 때 이전 실행도 running으로 착각함
    private var isRunActive: Bool { gameState == .running && !Task.isCancelled }

    /// 실행 속도 배율
    private var executionSpeed: Double { executionSpeedProvider() }

    /// 걸린 시간 측정 시작 시각 — VM 생성(스테이지 화면 진입) 시 기록, retry()/fullReset()에서 다시 기록
    /// (생각하는 시간까지 포함해야 "걸린 시간"이라는 이름과 맞음 — 실행 시간만 재던 기존 방식 수정)
    /// ContinuousClock: 기기 시계를 바꾸거나 시간대가 바뀌어도 흐른 시간만 정확히 셈 (Date는 벽시계라 영향을 받음)
    @ObservationIgnored private var startTime: ContinuousClock.Instant
    /// 앱을 내린 시각 — 다시 올라오면 그동안을 걸린 시간에서 뺌 (화면에 떠 있으면 nil)
    @ObservationIgnored private var pausedAt: ContinuousClock.Instant?
    /// 지금 시각 — 테스트는 직접 움직이는 시계를 주입
    private let now: () -> ContinuousClock.Instant

    /// 앱을 내리거나 다시 올렸을 때 — 내려 둔 동안은 걸린 시간에 넣지 않음
    func setTimerPaused(_ paused: Bool) {
        if paused {
            pausedAt = pausedAt ?? now()
        } else if let pausedAt {
            startTime += now() - pausedAt
            self.pausedAt = nil
        }
    }

    // MARK: - 초기화

    /// 스테이지 데이터로 ViewModel 초기화 (프리뷰/테스트용 — 직접 주입)
    /// 진행도·실행 속도의 기본값(메인 액터의 공용 저장소)은 기본 인자가 아니라 본문에서 채움 —
    /// 기본 인자 식은 메인 액터 밖에서 평가될 수 있어 컴파일러가 경고함
    init(stage: Stage,
         progress: ProgressService? = nil,
         executionSpeed: (() -> Double)? = nil,
         sleep: @escaping (Double) async -> Void = GameViewModel.realSleep,
         customMapCount: (() -> Int)? = nil,
         now: @escaping () -> ContinuousClock.Instant = { .now }) {
        self.now = now
        self.startTime = now()
        self.customMapCount = customMapCount ?? { CustomMapService.shared.maps.count }
        self.stage = stage
        self.board = GameBoard(map: stage.mapData)
        self.loadFailed = false
        self.progress = progress ?? .shared
        self.executionSpeedProvider = executionSpeed ?? { SettingsService.shared.executionSpeed }
        self.sleep = sleep
        restoreDraft()
    }

    /// 저장해 둔 마지막 코드로 시작 — 저장하지 않는 스테이지거나 기록이 없으면 빈 코드 그대로
    /// 스테이지를 고쳐서 지금 팔레트에 없는 블럭이 들어 있으면 버림 (예: 함수 재설계 전 4장 코드의 "만약에")
    private func restoreDraft() {
        guard savesDraft, let saved = progress.solutions.draft(for: stage.id) else { return }
        let palette = Set(stage.paletteBlocks)
        guard Self.allTypes(in: saved).isSubset(of: palette) else {
            progress.solutions.saveDraft([], for: stage.id)
            return
        }
        codeBlocks = saved
    }

    /// 블럭 트리에 쓰인 모든 블럭 종류 (안쪽 블럭까지)
    private static func allTypes(in blocks: [Block]) -> Set<BlockType> {
        blocks.reduce(into: Set<BlockType>()) { types, block in
            types.insert(block.type)
            types.formUnion(allTypes(in: block.children ?? []))
        }
    }

    /// 실제 시간만큼 기다리는 기본 대기 — 실행이 취소되면(리셋) 바로 깨어남
    nonisolated static func realSleep(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// 챕터/스테이지 번호로 ViewModel 초기화 (프로덕션)
    /// 데이터 소스(StageLoader) 접근은 View가 아닌 ViewModel의 책임
    init(chapter: Int, stageNumber: Int) {
        self.now = { .now }
        self.startTime = .now
        self.customMapCount = { CustomMapService.shared.maps.count }
        self.progress = .shared
        self.executionSpeedProvider = { SettingsService.shared.executionSpeed }
        self.sleep = GameViewModel.realSleep
        // 로딩 실패 시 플레이스홀더로 타입 불변식(비옵셔널 Stage) 유지
        // (실제로는 View가 loadFailed를 보고 폴백 UI를 띄우므로 사용되지 않음)
        let loaded = StageLoader.load(chapter: chapter, stage: stageNumber)
        let stage = loaded ?? Stage.placeholder(chapter: chapter, stageNumber: stageNumber)
        self.stage = stage
        self.board = GameBoard(map: stage.mapData)
        self.loadFailed = loaded == nil
        if loaded != nil { restoreDraft() }  // 불러오지 못한 자리표시 스테이지엔 코드를 되살리지 않음
    }

    /// 다음 스테이지 번호 — 챕터 마지막 스테이지이면 nil
    /// (ChapterCatalog의 스테이지 수로 판단 — 예전엔 화면을 그릴 때마다 다음 스테이지 JSON을 읽어 디코딩했음)
    var nextStageNumber: Int? {
        let next = stage.stageNumber + 1
        return next <= (ChapterCatalog.chapter(stage.chapter)?.stageCount ?? 0) ? next : nil
    }

    /// 새 실행이나 편집 요청을 받을 수 있는 상태인지 — 대기 중이거나 실패한 뒤
    /// (실패한 뒤에는 요청을 받으면 캐릭터를 먼저 시작 위치로 되돌림 — 리셋을 따로 누르지 않아도 됨)
    private var acceptsInput: Bool { gameState == .idle || gameState == .failure }

    /// 블럭을 편집할 수 있는 상태인지 — 실행 중과 클리어 화면에서는 불가
    var canEdit: Bool { acceptsInput }

    // MARK: - 실행·실패 하이라이트 (코드 리스트 행 기준)

    /// 이 행이 실행 중인지 — 자식·손자가 실행 중이어도 부모 행 강조 유지, 함수 몸통 실행 중이면 부른 줄도 강조
    func isRowActive(_ row: Int) -> Bool {
        gameState == .running && (currentBlockPath?.first == row || callBlockPath?.first == row)
    }

    /// 이 행(또는 그 안의 블럭)이 실패했는지 — 함수 몸통 안에서 실패했으면 부른 줄도 실패
    func isRowFailed(_ row: Int) -> Bool {
        failedBlockPath?.first == row || failedCallPath?.first == row
    }

    /// 이 행 안에서 실행 중인 자식의 상대 경로 — 다른 행이 실행 중이면 빈 배열
    /// (반복 안의 "함수 부르기"가 몸통을 실행 중이면 그 부르기 자식 경로)
    func activeChildPath(inRow row: Int) -> [Int] {
        guard isRowActive(row) else { return [] }
        return Self.childPath(inRow: row, primary: currentBlockPath, secondary: callBlockPath)
    }

    /// 이 행 안에서 실패한 자식의 상대 경로 — 다른 행이 실패했으면 빈 배열
    func failedChildPath(inRow row: Int) -> [Int] {
        guard isRowFailed(row) else { return [] }
        return Self.childPath(inRow: row, primary: failedBlockPath, secondary: failedCallPath)
    }

    /// 두 경로 중 이 행에서 시작하는 쪽의 나머지(자식 경로)
    private static func childPath(inRow row: Int, primary: [Int]?, secondary: [Int]?) -> [Int] {
        let path = primary?.first == row ? primary : secondary
        return Array((path ?? []).dropFirst())
    }

    // MARK: - 블럭 관리

    /// 이 스테이지 팔레트에 있는 블럭인지 — 중첩 미니 팔레트를 포함해 어떤 경로로도 허용 밖 블럭이 추가되지 않게 막음
    /// (예: 2챕터 반복 블럭 안에 "만약에"를 넣어 3챕터 벽따라가기 기법으로 별을 쉽게 얻던 문제 차단)
    private func isAllowed(_ type: BlockType) -> Bool {
        stage.paletteBlocks.contains(type)
    }

    /// 편집을 시작 — 실패한 뒤라면 캐릭터를 시작 위치로 되돌린 다음 편집을 허용 (실패한 자리에서 바로 블럭을 고칠 수 있게)
    /// 실행 중과 클리어 화면에서는 false
    private func beginEdit() -> Bool {
        guard canEdit else { return false }
        if gameState == .failure { reset() }
        return true
    }

    /// 함수를 하나 더 넣으려 할 때 띄우는 안내 팝업 표시 여부 — 화면(StageView)이 카드로 보여 줌
    private(set) var showsSingleFunctionNotice = false

    /// 안내 팝업 닫기
    func dismissSingleFunctionNotice() {
        showsSingleFunctionNotice = false
    }

    /// 최상위에 놓을 수 있는지 — 이미 함수가 있는데 또 넣으려 하면 안내 팝업을 띄우고 false
    private func canPlaceTopLevel(_ type: BlockType) -> Bool {
        guard codeBlocks.canAddTopLevel(type) else {
            if canEdit {
                SoundService.shared.play(.lockButton)
                showsSingleFunctionNotice = true
            }
            return false
        }
        return true
    }

    /// 팔레트에서 블럭 추가 — idle 상태일 때만 허용
    func addBlock(_ type: BlockType) {
        guard isAllowed(type), canPlaceTopLevel(type), beginEdit() else { return }
        let block = Block(type: type)
        codeBlocks.append(block)
        SoundService.shared.play(.blockAdd)
    }

    /// 블럭 순서 변경 (드래그 앤 드롭) — idle 상태이고 유효한 위치일 때만 허용
    /// destination은 옮기기 전 배열 기준의 삽입 위치 (0...count)
    func moveBlock(from source: Int, to destination: Int) {
        guard beginEdit(), codeBlocks.moveBlock(from: source, to: destination) else { return }
        SoundService.shared.play(.blockReorder)
    }

    // MARK: - 경로 기반 블럭 편집
    // 트리 규칙은 Model(Block.swift)이 담당 — VM은 실행 중 편집 차단과 스테이지 팔레트 전달만 맡음

    /// 경로에 있는 블럭 — 경로가 잘못됐으면 nil
    func block(at path: [Int]) -> Block? {
        codeBlocks.block(at: path)
    }

    /// 경로의 컨테이너에 넣을 수 있는 블럭
    func allowedChildTypes(at path: [Int]) -> [BlockType] {
        codeBlocks.allowedChildTypes(at: path, palette: stage.paletteBlocks)
    }

    /// 경로의 컨테이너에 자식 블럭 추가 — 허용되지 않는 블럭은 무시
    func addChildBlock(_ type: BlockType, at path: [Int]) {
        guard beginEdit() else { return }
        codeBlocks.addChild(type, at: path, palette: stage.paletteBlocks)
    }

    /// 경로의 블럭 삭제 (최상위·중첩 공용)
    func removeBlock(at path: [Int]) {
        guard beginEdit() else { return }
        codeBlocks.removeBlock(at: path)
    }

    /// 경로의 if 블럭 조건 변경
    func setIfCondition(_ condition: IfCondition, at path: [Int]) {
        guard beginEdit() else { return }
        codeBlocks.setIfCondition(condition, at: path)
    }

    /// 경로의 repeat 블럭 반복 횟수 변경 (최소 1회, 최대 제한 없음)
    func setRepeatCount(_ count: Int, at path: [Int]) {
        guard beginEdit() else { return }
        codeBlocks.setRepeatCount(count, at: path)
    }

    /// 특정 위치에 블럭 삽입 (팔레트 드래그-앤-드롭 위치 지정 삽입)
    func insertBlock(_ type: BlockType, at index: Int) {
        guard isAllowed(type), canPlaceTopLevel(type), beginEdit() else { return }
        let block = Block(type: type)
        // 인덱스가 범위를 벗어나지 않도록 클램핑
        let safeIndex = min(max(0, index), codeBlocks.count)
        codeBlocks.insert(block, at: safeIndex)
        SoundService.shared.play(.blockAdd)
    }

    /// 현재 사용된 총 블럭 수 (별점 계산용) — flatCount로 repeat 내부 블럭 포함
    var totalBlockCount: Int {
        codeBlocks.reduce(0) { $0 + $1.flatCount }
    }

    // MARK: - 실행 제어

    /// 실행 버튼을 누를 수 있는 상태인지 — 버튼 색상과 터치 허용 판단에 사용
    var canPressRun: Bool {
        !codeBlocks.isEmpty && gameState != .running
    }

    /// 되돌리기 버튼 동작 — 캐릭터가 움직였으면 위치만 되돌리고, 아니면 블럭까지 전체 초기화
    func resetOrClear() {
        if characterMoved { reset() } else { fullReset() }
    }

    /// 단계별 실행 중인지 (다음 단계를 기다리는 중이거나 한 블럭을 실행하는 중)
    var isStepping: Bool { isStepMode && gameState == .running }

    /// 한 칸씩 버튼을 누를 수 있는 상태인지 — 시작 전(실패한 뒤 포함)이거나 다음 단계를 기다리는 중일 때
    var canStep: Bool {
        isStepping ? isWaitingForStep : (!codeBlocks.isEmpty && acceptsInput)
    }

    // MARK: - 컨트롤 버튼 표시 규칙 (아이폰 컨트롤 바·맥 상단바 공용)

    /// 실행 버튼이 켜져 있는지 — 새로 실행할 수 있거나, 단계별 실행 중이라 "계속"을 누를 수 있을 때
    var isRunButtonActive: Bool { canPressRun || isStepping }

    /// 멈출 수 없는 연속 실행 중인지 (단계별 실행 제외) — 되돌리기 버튼을 막고 실행 버튼에 진행 표시를 띄우는 기준
    var isRunningContinuously: Bool { gameState == .running && !isStepping }

    /// 실행 버튼 글자
    var runButtonTitle: String {
        if isStepping { return "계속" }
        return gameState == .running ? "실행 중" : "실행"
    }

    /// 실행 버튼 동작 — 단계별 실행 중이면 남은 블럭을 이어서, 아니면 처음부터 실행
    func runOrContinue() {
        if isStepping { continueRun() } else { run() }
    }

    /// 코드 블럭 실행 시작 — 대기 중이거나 실패한 뒤이고 블럭이 있을 때만 동작 (실패한 뒤에는 캐릭터를 먼저 되돌림)
    func run() {
        startRun(stepping: false)
    }

    /// 한 칸씩 실행 — 시작 전(실패한 뒤 포함)이면 첫 블럭을 강조한 채 멈추고, 멈춰 있으면 강조된 블럭 하나를 실행
    func step() {
        if acceptsInput {
            startRun(stepping: true)
        } else if isStepping, isWaitingForStep {
            resumeStep()
        }
    }

    /// 단계별 실행을 풀고 남은 블럭을 한 번에 실행
    func continueRun() {
        guard isStepping else { return }
        isStepMode = false
        resumeStep()
    }

    private func startRun(stepping: Bool) {
        // 실패한 뒤에 바로 다시 누르면 캐릭터를 시작 위치로 되돌리고 실행 (리셋을 따로 누르지 않아도 됨)
        let restartsAfterFailure = gameState == .failure
        if restartsAfterFailure { reset() }
        guard gameState == .idle, !codeBlocks.isEmpty else { return }

        isStepMode = stepping
        isWaitingForStep = false
        gameState = .running
        failedBlockPath = nil
        failedCallPath = nil
        callBlockPath = nil
        newAchievements = []
        failureMessage = ""
        characterMoved = true   // 실행 시작 = 캐릭터 이동 시작
        attemptCount += 1       // 도전 횟수 증가

        // 블럭 순서대로 비동기 실행 → 완료 시 idle 복귀
        // (메인 액터 클래스라 Task도 메인에서 실행됨)
        runTask = Task {
            // 되돌아가는 움직임이 끝난 뒤에 첫 블럭을 실행 — 겹치면 캐릭터가 실패한 자리에서 출발하는 것처럼 보임
            if restartsAfterFailure { await waitForAnimation(0.3) }
            await executeBlocks(codeBlocks, parentPath: [])
            // 성공/실패 처리가 안 됐으면 (목표 미도달로 자연 종료) idle로 복귀
            if isRunActive {
                gameState = .idle
                currentBlockPath = nil
                callBlockPath = nil
            }
        }
    }

    /// 캐릭터만 리셋 — 블럭 목록은 유지
    func reset() {
        runTask?.cancel()
        isStepMode = false
        resumeStep()  // 다음 단계를 기다리던 실행이 깨어나 취소를 확인하고 끝나도록
        gameState = .idle
        currentBlockPath = nil
        failedBlockPath = nil
        callBlockPath = nil
        failedCallPath = nil
        failureMessage = ""
        characterMoved = false
        // 캐릭터·보석·문을 시작 상태로 되돌림 (기믹 스테이지는 화면이 보석 재등장·문 다시 닫힘까지 함께 그림)
        board.reset()
        render(.reset)
    }

    /// 전체 초기화 — 캐릭터 + 블럭 + 도전 횟수 모두 삭제
    func fullReset() {
        reset()
        codeBlocks = []    // 블럭 목록 초기화
        attemptCount = 0   // 도전 횟수 초기화
        startTime = now()  // 걸린 시간도 처음부터 다시 측정
    }

    /// 클리어 화면 "다시 도전" — 블럭은 유지한 채 캐릭터·도전 횟수·걸린 시간만 새 판으로 초기화
    /// (reset()만 쓰면 도전 횟수·시간이 이전 판에서 이어져 다음 클리어 화면의 TRIES/TIME이 부풀어짐)
    func retry() {
        reset()
        attemptCount = 0
        startTime = now()
    }

    // MARK: - 블럭 실행 로직

    /// 블럭 배열을 순서대로 실행 (재귀 지원 — 컨테이너 블럭 처리)
    /// - Parameters:
    ///   - blocks: 실행할 블럭 배열
    ///   - parentPath: 부모 컨테이너까지의 경로 (최상위 호출은 빈 배열) — 하이라이트 경로 계산용
    private func executeBlocks(_ blocks: [Block], parentPath: [Int]) async {
        for (offset, block) in blocks.enumerated() {

            // 실행 중단됐으면 멈춤 (reset() 호출 등)
            guard isRunActive else { return }

            // 함수 정의는 실행 순서에서 건너뜀 — 강조도, 한 칸씩 실행의 멈춤도 없음 (부를 때만 몸통이 실행됨)
            if block.type == .functionBlock { continue }

            // 현재 블럭의 경로 — 부모 경로에 자신의 인덱스를 추가
            // (최상위 인덱스 공간과 충돌하지 않는 경로 기반 식별)
            let path = parentPath + [offset]

            // 현재 실행 중인 블럭 하이라이트 갱신 (경로 기반)
            currentBlockPath = path

            // 단계별 실행이면 사용자가 다음 단계를 누를 때까지 이 블럭 앞에서 멈춤
            await waitForStepIfNeeded()
            guard isRunActive else { return }

            // 블럭 종류에 따라 실행
            switch block.type {
            case .moveForward, .moveBackward:
                // 앞으로/뒤로 이동 — 벽이면 실패 처리 후 종료
                let success = await moveCharacter(block.type == .moveForward ? .forward : .backward)
                if !success {
                    // 라인 번호는 사용자에게 보이는 최상위 행 번호(1-based) 기준
                    handleFailure(at: path, message: "벽에 부딪혔어요 · 라인 \(path[0] + 1)")
                    return
                }

            case .turnLeft:
                // 왼쪽으로 90도 회전
                await turnCharacter(left: true)

            case .turnRight:
                // 오른쪽으로 90도 회전
                await turnCharacter(left: false)

            case .repeatBlock:
                // repeat 블럭: 자식 블럭들을 repeatCount번 반복 실행
                let count = block.repeatCount ?? 1
                let children = block.children ?? []
                for _ in 0..<count {
                    guard isRunActive else { return }
                    // 자식 블럭을 재귀적으로 실행 (자신의 경로를 부모 경로로 전달)
                    await executeBlocks(children, parentPath: path)
                }

            case .ifBlock:
                // if 블럭: 앞 칸 상태를 확인하고 조건이 참이면 자식 블럭 실행
                let condition = block.ifCondition ?? .pathClear
                if board.satisfies(condition) {
                    let children = block.children ?? []
                    await executeBlocks(children, parentPath: path)
                }

            case .functionBlock:
                // 함수 정의: 위에서 이미 건너뜀 — "함수 부르기"가 몸통을 실행 (블럭 수는 몸통만 한 번 셈)
                break

            case .callFunction:
                // 함수 부르기: 정의해 둔 함수 몸통을 실행 — 하이라이트는 정의 블럭 안 줄에 표시
                // (함수 몸통 안에는 부르기를 넣을 수 없어 끝없이 부를 일은 없음)
                guard let index = codeBlocks.functionIndex else {
                    handleFailure(at: path, message: "먼저 함수를 만들어 주세요 · 라인 \(path[0] + 1)")
                    return
                }
                callBlockPath = path
                await executeBlocks(codeBlocks[index].children ?? [], parentPath: [index])
                callBlockPath = nil

            case .collectItem:
                // 보석 획득 — 현재 칸에 아직 안 모은 보석이 있을 때만 성공, 아니면 벽 부딪힘과 동일하게 실패
                if !collectItemAtCurrentPosition() {
                    handleFailure(at: path, message: "여기엔 보석이 없어요 · 라인 \(path[0] + 1)")
                    return
                }

            case .activateSwitch:
                // 스위치 작동 — 현재 칸에 스위치가 있을 때만 성공, 아니면 벽 부딪힘과 동일하게 실패
                if !activateSwitchAtCurrentPosition() {
                    handleFailure(at: path, message: "여기엔 스위치가 없어요 · 라인 \(path[0] + 1)")
                    return
                }
            }

            // 각 블럭 실행 후 목표 도달 여부 확인
            // 자식 재귀 안에서 이미 성공/실패 처리가 끝났으면 중복 처리하지 않도록 running일 때만 검사
            // (중첩 클리어 시 handleSuccess가 깊이만큼 반복 호출돼 recordClear가 중복 저장되던 문제 수정)
            guard isRunActive else { return }
            if board.isAtGoal {
                handleSuccess()
                return
            }
        }
    }

    // MARK: - 팔레트 블럭 목록

    /// 현재 스테이지 팔레트에 표시할 블럭 타입 목록
    /// Stage.paletteBlocks를 래핑 — CodePanelView/PaletteView에서 사용
    var availableBlocks: [BlockType] {
        stage.paletteBlocks
    }

    // MARK: - 기믹 표시용 (StageView 상단바 보석 카운터 / ClearOverlayView 안내 문구)

    /// 보석을 다 못 모아서 별 3개를 놓쳤을 때만 안내 문구 반환 (기믹 없는 스테이지·전부 수집 시 nil)
    var itemHint: String? {
        guard let items = stage.mapData.items, !items.isEmpty,
              collectedItems.count < items.count else { return nil }
        return "보석 \(collectedItems.count)/\(items.count)개 — 전부 모으면 별 3개!"
    }

    // MARK: - 판 변경 (규칙은 GameBoard, 그리기는 renderer)

    /// 현재 판 상태를 화면에 알림
    private func render(_ event: BoardEvent) {
        renderer?.update(board: board, event: event, speed: executionSpeed)
    }

    /// 단계별 실행 중이면 다음 단계를 누를 때까지 기다림 (리셋으로 취소되면 바로 깨어남)
    private func waitForStepIfNeeded() async {
        guard isStepMode, isRunActive else { return }
        isWaitingForStep = true
        await withCheckedContinuation { stepContinuation = $0 }
        isWaitingForStep = false
    }

    /// 기다리던 단계를 풀어 줌 — 다시 누르는 중복 입력은 무시되도록 대기 표시도 바로 내림
    private func resumeStep() {
        isWaitingForStep = false
        let continuation = stepContinuation
        stepContinuation = nil
        continuation?.resume()
    }

    /// 애니메이션이 끝날 때까지 대기 (속도 배율 적용) — 리셋으로 실행이 취소되면 바로 깨어남
    private func waitForAnimation(_ seconds: Double) async {
        await sleep(seconds / executionSpeed)
    }

    /// 앞으로/뒤로 이동 — 성공 여부 반환 (벽이면 false)
    private func moveCharacter(_ direction: GameBoard.MoveDirection) async -> Bool {
        guard board.move(direction) else { return false }
        render(.moved)
        await waitForAnimation(0.3)
        // 도착 칸의 포탈 — 대기 중 리셋됐으면 적용하지 않음 (리셋 직후 순간이동 방지)
        if isRunActive, board.enterPortal() != nil {
            render(.teleported)
            SoundService.shared.play(.portal)
            // 사라졌다가 도착 칸에 나타날 때까지 대기 — 바로 다음 블럭을 실행하면 맵을 가로질러 미끄러져 보임
            await waitForAnimation(0.25)
        }
        return true
    }

    /// 캐릭터 좌우 회전
    private func turnCharacter(left: Bool) async {
        board.turn(left: left)
        render(.turned)
        await waitForAnimation(0.2)
    }

    /// "보석 획득" 블럭 실행 — 현재 칸에 아직 안 모은 보석이 있을 때만 성공
    private func collectItemAtCurrentPosition() -> Bool {
        guard board.collectItem() else { return false }
        render(.itemCollected(board.position))
        SoundService.shared.play(.itemCollect)
        return true
    }

    /// "스위치 작동" 블럭 실행 — 현재 칸에 스위치가 있을 때만 성공, 이미 열린 문이면 소리만 남 (무해한 재작동)
    private func activateSwitchAtCurrentPosition() -> Bool {
        switch board.activateSwitch() {
        case .noSwitch:
            return false
        case .alreadyOpen:
            break
        case .opened:
            render(.gateOpened)
        }
        SoundService.shared.play(.switchActivate)
        return true
    }

    // MARK: - 결과 처리

    /// 클리어 성공 처리 — 별점 계산 후 ProgressService에 기록 저장 (메인 액터라 동기 처리)
    private func handleSuccess() {
        // 걸린 시간 확정 — 스테이지 진입(또는 재도전)부터 지금까지
        elapsedTime = (now() - startTime) / .seconds(1)  // Duration ÷ 1초 = 초 단위 Double
        // 사용한 블럭 수 기준으로 별점 계산
        var stars = stage.starThresholds.stars(for: totalBlockCount)
        // 보석이 있는 스테이지인데 전부 수집하지 못했으면 별 3개는 주지 않음 (최대 2개)
        // (기믹 없는 스테이지는 items가 nil이라 이 분기 자체가 실행 안 됨 — 기존 계산과 완전히 동일)
        if let items = stage.mapData.items, !items.isEmpty, collectedItems.count < items.count {
            stars = min(stars, 2)
        }
        clearedStars = stars
        currentBlockPath = nil
        callBlockPath = nil
        gameState = .success
        SoundService.shared.play(stars == 3 ? .clearThreeStar : .clearLowStar)

        // 클리어 기록 저장 (더 좋은 기록이면 갱신) — 사용자 맵과 랜덤 퍼즐은 별·진행도·연속 기록에 남기지 않음
        if stage.recordsProgress {
            let isSaved = progress.recordClear(
                stageId: stage.id,
                stars: stars,
                blockCount: totalBlockCount
            )
            showsSaveFailedNotice = !isSaved
            // 챕터 스테이지면 이 풀이를 최고 풀이 후보로 기록 (챕터 화면 "내 풀이 보기")
            // 클리어 기록이 저장됐을 때만 — 안 그러면 깨지 않은 스테이지에 풀이만 남아 서로 어긋남
            if isSaved, savesDraft {
                progress.solutions.recordSolution(codeBlocks, blockCount: totalBlockCount, stars: stars, for: stage.id)
            }
            // 기록을 남긴 뒤 업적 판정 — 새로 얻은 배지는 클리어 화면이 알림으로 보여 줌
            newAchievements = progress.achievements.evaluate(progress.achievementStats(customMapCount: customMapCount()))
        }
    }

    /// 실패 처리 (벽 충돌 등) — 실패 블럭 경로와 메시지 설정 (메인 액터라 동기 처리)
    private func handleFailure(at path: [Int], message: String) {
        // await(이동 애니메이션 대기) 사이에 reset·화면 이탈로 실행이 끝났으면 실패로 처리하지 않음
        guard isRunActive else { return }
        failedBlockPath = path    // 실패한 블럭 빨간 하이라이트 (경로 기반)
        failedCallPath = callBlockPath  // 함수 몸통 안이었으면 부른 줄도 표시
        failureMessage = message  // 토스트 배너 메시지
        gameState = .failure
        SoundService.shared.play(.gameFail)
    }
}
