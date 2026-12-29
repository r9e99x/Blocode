//
//  Achievement.swift
//  Blocode
//
//  Created by 조준희 on 12/4/26.
//

import Foundation

// MARK: - Achievement
/// 업적 배지 — 이름·조건 설명·아이콘·목표 수
/// 얻었는지는 진행 기록을 모은 수치(AchievementStats)로 판정하고, 한 번 얻으면 AchievementStore가 저장해 둠
/// (그래서 연속 일수가 끊겨도 이미 얻은 연속 배지는 사라지지 않음)
/// 케이스 이름이 저장되는 값이라 바꾸면 안 됨 — 챕터를 늘려 전체 수가 달라져도 chapters15·stars312는 그대로 둘 것
nonisolated enum Achievement: String, CaseIterable, Identifiable, Codable {
    case firstClear
    case chapters1, chapters5, chapters15
    case stars50, stars150, stars312
    case streak3, streak7, streak30
    case functionMaster
    case dailyFirst, daily7
    case firstMap
    case perfectionist

    var id: String { rawValue }

    /// 배지 이름
    var title: String {
        switch self {
        case .firstClear: "첫 걸음"
        case .chapters1: "첫 챕터"
        case .chapters5: "다섯 챕터"
        case .chapters15: "모든 챕터"
        case .stars50: "별 50개"
        case .stars150: "별 150개"
        case .stars312: "별 \(ChapterCatalog.totalStars)개"
        case .streak3: "사흘 연속"
        case .streak7: "일주일 연속"
        case .streak30: "한 달 연속"
        case .functionMaster: "함수 마스터"
        case .dailyFirst: "오늘의 도전"
        case .daily7: "퍼즐 단골"
        case .firstMap: "맵 제작자"
        case .perfectionist: "완벽주의자"
        }
    }

    /// 얻는 조건
    var detail: String {
        switch self {
        case .firstClear: "스테이지를 처음으로 클리어해요"
        case .chapters1: "챕터 하나의 모든 스테이지를 클리어해요"
        case .chapters5: "챕터 다섯 개를 모두 클리어해요"
        case .chapters15: "\(ChapterCatalog.all.count)개 챕터를 모두 클리어해요"
        case .stars50: "별을 50개 모아요"
        case .stars150: "별을 150개 모아요"
        case .stars312: "별을 \(ChapterCatalog.totalStars)개 모아요"
        case .streak3: "3일 연속으로 스테이지를 클리어해요"
        case .streak7: "7일 연속으로 스테이지를 클리어해요"
        case .streak30: "30일 연속으로 스테이지를 클리어해요"
        case .functionMaster: "\(ChapterCatalog.functionChapter)장 \"함수\"의 모든 스테이지에서 별 3개를 받아요"
        case .dailyFirst: "오늘의 퍼즐을 처음으로 풀어요"
        case .daily7: "오늘의 퍼즐을 7번 풀어요"
        case .firstMap: "나만의 맵을 처음으로 만들어요"
        case .perfectionist: "모든 스테이지에서 별 3개를 받아요"
        }
    }

    /// 배지 아이콘 (SF Symbols)
    var icon: String {
        switch self {
        case .firstClear: "flag.fill"
        case .chapters1, .chapters5, .chapters15: "checkmark.seal.fill"
        case .stars50, .stars150, .stars312: "star.fill"
        case .streak3, .streak7, .streak30: "flame.fill"
        case .functionMaster: "curlybraces"
        case .dailyFirst, .daily7: "sparkles"
        case .firstMap: "pencil.and.ruler.fill"
        case .perfectionist: "crown.fill"
        }
    }

    /// 지금 수치 / 목표 수치 — 업적 화면 진행 막대와 판정에 같이 씀
    func progress(_ stats: AchievementStats) -> (current: Int, goal: Int) {
        switch self {
        case .firstClear: (stats.clearedStages, 1)
        case .chapters1: (stats.completedChapters, 1)
        case .chapters5: (stats.completedChapters, 5)
        case .chapters15: (stats.completedChapters, stats.chapterCount)
        case .stars50: (stats.earnedStars, 50)
        case .stars150: (stats.earnedStars, 150)
        case .stars312: (stats.earnedStars, stats.totalStars)
        case .streak3: (stats.streak, 3)
        case .streak7: (stats.streak, 7)
        case .streak30: (stats.streak, 30)
        case .functionMaster: (stats.functionChapterThreeStars, stats.functionChapterStageCount)
        case .dailyFirst: (stats.dailyClears, 1)
        case .daily7: (stats.dailyClears, 7)
        case .firstMap: (stats.customMaps, 1)
        case .perfectionist: (stats.threeStarStages, stats.stageCount)
        }
    }

    /// 조건을 채웠는지
    func isMet(_ stats: AchievementStats) -> Bool {
        let value = progress(stats)
        return value.goal > 0 && value.current >= value.goal
    }
}

// MARK: - AchievementStats
/// 업적 판정에 쓰는 진행 수치 모음 — ProgressService가 기록에서 계산해 채움
nonisolated struct AchievementStats {
    var clearedStages = 0              // 깬 챕터 스테이지 수
    var completedChapters = 0          // 모두 깬 챕터 수
    var chapterCount = ChapterCatalog.all.count
    var earnedStars = 0
    var totalStars = ChapterCatalog.totalStars
    var streak = 0                     // 지금 연속 일수
    var functionChapterThreeStars = 0  // "함수" 챕터에서 별 3개 받은 스테이지 수
    var functionChapterStageCount = ChapterCatalog.chapter(ChapterCatalog.functionChapter)?.stageCount ?? 0
    var dailyClears = 0                // 푼 오늘의 퍼즐 수 (날짜별)
    var customMaps = 0                 // 만든 나만의 맵 수
    var threeStarStages = 0            // 별 3개 받은 챕터 스테이지 수
    var stageCount = ChapterCatalog.all.reduce(0) { $0 + $1.stageCount }
}

// MARK: - AchievementStatus
/// 업적 화면 한 칸 — 배지 + 진행 수치 + 얻은 날짜(못 얻었으면 nil)
nonisolated struct AchievementStatus: Identifiable {
    let achievement: Achievement
    let current: Int
    let goal: Int
    let unlockedAt: Date?

    var id: String { achievement.id }
    var isUnlocked: Bool { unlockedAt != nil }
}
