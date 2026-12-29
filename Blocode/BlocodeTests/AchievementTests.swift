//
//  AchievementTests.swift
//  BlocodeTests
//
//  Created by 조준희 on 12/4/26.
//

import Testing
import Foundation
@testable import Blocode

// MARK: - 업적 판정·저장
/// 진행 기록에 따라 배지가 맞게 열리고, 한 번 얻은 배지는 다시 "새 배지"로 나오지 않으며, 초기화하면 지워지는지
@Suite("업적 배지")
struct AchievementTests {

    @Test("처음엔 배지가 없고, 첫 클리어로 '첫 걸음'만 새로 열림 — 같은 배지는 다시 안 나옴")
    func firstClearUnlocksOnce() {
        let progress = ProgressService.makeForTesting()
        #expect(progress.achievements.evaluate(progress.achievementStats(customMapCount: 0)).isEmpty)
        progress.recordClear(stageId: "ch1_stage1", stars: 2, blockCount: 5)
        #expect(progress.achievements.evaluate(progress.achievementStats(customMapCount: 0)).contains(.firstClear))
        #expect(!progress.achievements.evaluate(progress.achievementStats(customMapCount: 0)).contains(.firstClear))
        let status = progress.achievements.statuses(progress.achievementStats(customMapCount: 0)).first { $0.achievement == .firstClear }
        #expect(status?.isUnlocked == true)
    }

    @Test("5장까지 모두 별 3개면 챕터·별·함수 마스터 배지가 열리고, 전체 배지는 아직")
    func throughChapterFive() {
        let progress = ProgressService.makeForTesting()
        progress.devUnlock(throughChapter: 5, chapters: ChapterCatalog.all)
        let newOnes = Set(progress.achievements.evaluate(progress.achievementStats(customMapCount: 0)))
        #expect(newOnes.isSuperset(of: [.firstClear, .chapters1, .chapters5, .stars50, .functionMaster]))
        #expect(newOnes.isDisjoint(with: [.chapters15, .stars312, .perfectionist, .stars150]))
    }

    @Test("모든 챕터를 별 3개로 깨면 모든 챕터·별 312개·완벽주의자")
    func everythingCleared() {
        let progress = ProgressService.makeForTesting()
        progress.devUnlock(throughChapter: ChapterCatalog.all.count, chapters: ChapterCatalog.all)
        let newOnes = Set(progress.achievements.evaluate(progress.achievementStats(customMapCount: 0)))
        #expect(newOnes.isSuperset(of: [.chapters15, .stars150, .stars312, .perfectionist]))
    }

    @Test("오늘의 퍼즐과 나만의 맵 배지")
    func dailyAndMapBadges() {
        let progress = ProgressService.makeForTesting()
        progress.recordClear(stageId: "\(PuzzleGenerator.dailyIDPrefix)20261201", stars: 3, blockCount: 10)
        let newOnes = progress.achievements.evaluate(progress.achievementStats(customMapCount: 1))
        #expect(newOnes.contains(.dailyFirst))
        #expect(newOnes.contains(.firstMap))
        #expect(!newOnes.contains(.daily7))
        let daily7 = progress.achievements.statuses(progress.achievementStats(customMapCount: 1)).first { $0.achievement == .daily7 }
        #expect(daily7?.current == 1 && daily7?.goal == 7)
    }

    @Test("진행도를 초기화하면 얻은 배지도 지워짐")
    func resetClearsBadges() {
        let progress = ProgressService.makeForTesting()
        progress.recordClear(stageId: "ch1_stage1", stars: 3, blockCount: 4)
        progress.achievements.evaluate(progress.achievementStats(customMapCount: 0))
        progress.resetAll()
        #expect(progress.achievements.statuses(progress.achievementStats(customMapCount: 0)).allSatisfy { !$0.isUnlocked })
    }

    @Test("스테이지를 깨면 클리어 화면용 새 배지가 채워지고, 다음 실행 때 비워짐")
    func clearFillsNewAchievements() async throws {
        let progress = ProgressService.makeForTesting()
        let stage = try #require(StageLoader.load(chapter: 1, stage: 1))
        let vm = GameViewModel(stage: stage, progress: progress, executionSpeed: { 1000 }, customMapCount: { 0 })
        vm.codeBlocks = (0..<4).map { _ in Block(type: .moveForward) }
        vm.run()
        try await waitWhileRunning(vm)
        #expect(vm.gameState == .success)
        #expect(vm.newAchievements.contains(.firstClear))
        vm.retry()
        vm.run()
        #expect(vm.newAchievements.isEmpty)
        vm.reset()
    }

    @Test("클리어 기록을 저장하지 못하면 클리어 화면은 그대로 뜨고 안내가 켜지며, 최고 풀이도 남기지 않음")
    func failedSaveShowsNotice() async throws {
        let stage = try #require(StageLoader.load(chapter: 1, stage: 1))
        for (progress, isFailing) in [(ProgressService.makeForTesting(), false), (try .makeReadOnly(), true)] {
            let vm = GameViewModel(stage: stage, progress: progress, executionSpeed: { 1000 }, customMapCount: { 0 })
            vm.codeBlocks = (0..<4).map { _ in Block(type: .moveForward) }
            vm.run()
            try await waitWhileRunning(vm)
            #expect(vm.gameState == .success)
            #expect(vm.showsSaveFailedNotice == isFailing)
            #expect((progress.solutions.bestSolution(for: stage.id) == nil) == isFailing)
            vm.dismissSaveFailedNotice()
            #expect(!vm.showsSaveFailedNotice)
        }
    }

    @Test("업적 화면은 얻은 배지를 앞에 놓음")
    func screenListsUnlockedFirst() {
        let progress = ProgressService.makeForTesting()
        progress.recordClear(stageId: "ch1_stage1", stars: 3, blockCount: 4)
        let vm = AchievementsViewModel(progress: progress, customMapCount: { 0 })
        vm.refresh()
        #expect(vm.statuses.count == Achievement.allCases.count)
        #expect(vm.statuses.first?.achievement == .firstClear)
        #expect(vm.unlockedCount == 1)
    }

    @Test("진행 막대 수치는 목표를 넘지 않음")
    func progressIsCapped() {
        let progress = ProgressService.makeForTesting()
        progress.devUnlock(throughChapter: 3, chapters: ChapterCatalog.all)
        let first = progress.achievements.statuses(progress.achievementStats(customMapCount: 0)).first { $0.achievement == .firstClear }
        #expect(first?.current == 1 && first?.goal == 1)
    }
}
