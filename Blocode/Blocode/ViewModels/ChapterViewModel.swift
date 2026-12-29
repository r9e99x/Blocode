//
//  ChapterViewModel.swift
//  Blocode
//
//  Created by 조준희 on 5/19/26.
//

import Foundation
import Observation

// MARK: - ChapterViewModel
/// 챕터 스테이지 목록(아이폰 챕터 시트·아이패드 챕터 화면·맥 챕터 화면)의 상태/로직 담당 ViewModel
/// 스테이지 데이터 로딩, 진행 위치 계산, 스테이지별 잠금/클리어/별점을 보유한다.
///
/// 잠금·별 계산이 ProgressService(@Observable)를 읽으므로 진행도가 바뀌면 화면이 자동으로 갱신됨
/// (색상 등 순수 UI 매핑은 View에 그대로 둔다 — VM은 UI 타입 비의존)
@Observable
final class ChapterViewModel {

    /// 현재 챕터 번호
    let chapter: Int

    /// 챕터 내 모든 스테이지 데이터 (JSON 로딩 — 데이터 접근은 Service 위임)
    /// 처음 쓸 때 한 번만 읽음 — 화면이 @State로 이 VM을 들면 부모가 다시 그려질 때마다 init이 다시 불릴 수 있어서,
    /// init에서 파일을 읽지 않도록 미룸. 바뀌지 않는 데이터라 관찰하지 않음
    @ObservationIgnored private(set) lazy var stages: [Stage] =
        StageLoader.loadChapter(chapter, stageCount: ChapterViewModel.stageCount(for: chapter))

    // 진행도 서비스 (데이터 소스) — 테스트는 메모리 저장소를 주입
    private let progress: ProgressService

    init(chapter: Int, progress: ProgressService = .shared) {
        self.chapter = chapter
        self.progress = progress
    }

    /// 이 챕터의 메타데이터 (ChapterCatalog 단일 원본에서 조회) — 설명·색상 표시에 사용
    var chapterInfo: ChapterInfo? {
        ChapterCatalog.chapter(chapter)
    }

    /// 챕터 번호에 따른 한국어 제목 반환
    var chapterTitle: String {
        chapterInfo?.title ?? "챕터 \(chapter)"
    }

    /// 챕터 최대 별점 — 실제로 불러온 스테이지 수 기준 (스테이지당 3개)
    var maxStars: Int {
        stages.count * 3
    }

    /// 챕터별 스테이지 수 (ChapterCatalog 단일 원본에서 조회)
    static func stageCount(for chapter: Int) -> Int {
        ChapterCatalog.chapter(chapter)?.stageCount ?? 0
    }

    /// 아직 클리어하지 않은 첫 번째 스테이지 번호 (현재 진행 위치)
    /// — "지금 여기" 레이블을 이 스테이지에 표시
    var currentStageNumber: Int? {
        stages.first {
            !progress.isLocked(chapter: $0.chapter, stageNumber: $0.stageNumber) &&
            !progress.isCleared($0.id)
        }?.stageNumber
    }

    /// 챕터 전체 획득 별점 / 최대 별점
    func totalStars() -> Int {
        progress.totalStars(chapter: chapter, stageCount: stages.count)
    }

    /// 특정 스테이지 잠금 여부
    func isLocked(_ stage: Stage) -> Bool {
        progress.isLocked(chapter: stage.chapter, stageNumber: stage.stageNumber)
    }

    /// 특정 스테이지 클리어 여부
    func isCleared(_ stage: Stage) -> Bool {
        progress.isCleared(stage.id)
    }

    /// 특정 스테이지 획득 별점 (0~3)
    func stars(_ stage: Stage) -> Int {
        progress.stars(for: stage.id)
    }

    /// 특정 스테이지의 최고 기록(최소 블럭 수) — 기록 없으면 0
    /// (맥 스테이지 미리보기가 사용 — 뷰가 ProgressService에 직접 접근하지 않도록 VM이 제공)
    func bestBlockCount(_ stage: Stage) -> Int {
        progress.result(for: stage.id)?.bestBlockCount ?? 0
    }

    /// 내 최고 풀이 — 챕터 화면 "내 풀이 보기" (깬 적 없으면 nil)
    func bestSolution(_ stage: Stage) -> BestSolution? {
        progress.solutions.bestSolution(for: stage.id)
    }

    /// 특정 스테이지가 현재 진행 위치인지 여부
    func isCurrent(_ stage: Stage) -> Bool {
        stage.stageNumber == currentStageNumber
    }

    /// VoiceOver가 읽는 스테이지 이름 — "스테이지 3 지그재그, 별 3개 중 2개" / "…, 잠김" / "…, 지금 여기" (세 기기의 스테이지 줄·카드 공용)
    func spokenName(of stage: Stage) -> String {
        let state = if isLocked(stage) { "잠김" }
            else if isCleared(stage) { SpokenText.stars(stars(stage)) }
            else if isCurrent(stage) { "지금 여기" }
            else { "아직 안 깸" }
        return "스테이지 \(stage.stageNumber) \(stage.name), \(state)"
    }

    /// 잠긴 스테이지의 해금 조건 안내 문구와 강조할 챕터
    /// (종합=마지막 스테이지는 "앞 스테이지 전부 클리어", 그 외는 "직전 스테이지 클리어")
    func lockHint(for stage: Stage) -> (message: String, chapter: ChapterInfo?) {
        let message = stage.stageNumber == stages.count
            ? "앞 스테이지를 모두 클리어하면\n도전할 수 있어요"
            : "이전 스테이지를 먼저\n클리어하면 열려요"
        return (message, chapterInfo)
    }
}
