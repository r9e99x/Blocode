//
//  ChapterSelectViewModel.swift
//  Blocode
//
//  Created by 조준희 on 5/19/26.
//

import Foundation
import Observation

// MARK: - ChapterSelectViewModel
/// 챕터 선택 화면(ChapterSelectView)의 상태/로직 담당 ViewModel
/// 챕터 목록 데이터와 잠금/별점 계산을 보유한다.
///
/// 잠금·별 계산이 ProgressService(@Observable)를 읽으므로 진행도가 바뀌면 화면이 자동으로 갱신됨
@Observable
final class ChapterSelectViewModel {

    // 진행도 서비스 (데이터 소스) — 테스트는 메모리 저장소를 주입
    private let progress: ProgressService

    /// 챕터 목록 — 순서대로 잠금/해제 상태 계산
    let chapters: [ChapterInfo]

    init(progress: ProgressService = .shared) {
        self.progress = progress
        // 챕터 메타데이터는 ChapterCatalog(단일 원본)에서 가져옴
        // (제목·스테이지 수·색상·해금 기준을 한 곳에서 관리 → 화면 간 불일치 방지)
        self.chapters = ChapterCatalog.all
    }

    // MARK: - 잠금/진행 계산

    /// 챕터 잠금 해제 여부 확인
    /// 아래 두 조건을 모두 만족해야 해금 (AND):
    ///   1. 이전 챕터 총 별점이 requiredStarsFromPrev 이상
    ///   2. 이전 챕터 마지막 스테이지(종합)를 클리어 (별 수 무관)
    /// (계산은 ProgressService의 진행 규칙 함수가 담당 — 홈 "이어서 하기"와 같은 규칙을 공유)
    func isUnlocked(_ chapter: ChapterInfo) -> Bool {
        progress.isChapterUnlocked(chapter, chapters: chapters)
    }

    /// 챕터에서 획득한 총 별점 반환
    func chapterStars(_ chapter: ChapterInfo) -> Int {
        guard chapter.stageCount > 0 else { return 0 }
        return progress.totalStars(chapter: chapter.number, stageCount: chapter.stageCount)
    }

    /// 챕터 카드 아래 별 3개 표시용 환산값 (0~3)
    /// 획득 비율을 반올림해 최대 3개로 압축하되, 1개라도 획득했으면 최소 1개 표시
    /// (챕터 선택 화면·맥 챕터 지도가 공용으로 사용 — 화면별 계산 중복 제거)
    func displayStarCount(_ chapter: ChapterInfo) -> Int {
        let earned = chapterStars(chapter)
        guard earned > 0 else { return 0 }
        let maxStars = max(chapter.maxStars, 3)
        return max(1, min(3, Int(Double(earned) / Double(maxStars) * 3 + 0.5)))
    }

    /// 잠긴 챕터의 해금 조건 안내 문구 (B안: 별 합 AND 종합 클리어)와 강조할 챕터
    func lockHint(for chapter: ChapterInfo) -> (message: String, chapter: ChapterInfo?) {
        ("이전 챕터에서 별 \(chapter.requiredStarsFromPrev)개를 모으고\n종합 스테이지를 클리어하면 열려요", chapter)
    }

    /// VoiceOver가 읽는 챕터 이름 — "챕터 1 기본기, 스테이지 6개 중 6개 완료" / "챕터 5 …, 잠김" (챕터 카드·칩·사이드바 공용)
    func spokenName(of chapter: ChapterInfo) -> String {
        let state = isUnlocked(chapter) ? "스테이지 \(chapter.stageCount)개 중 \(clearedStageCount(chapter))개 완료" : "잠김"
        return "챕터 \(chapter.number) \(chapter.title), \(state)"
    }

    /// 챕터에서 클리어한 스테이지 수 반환
    func clearedStageCount(_ chapter: ChapterInfo) -> Int {
        ProgressService.stageIDs(chapter: chapter.number, count: chapter.stageCount).count(where: progress.isCleared)
    }
}
