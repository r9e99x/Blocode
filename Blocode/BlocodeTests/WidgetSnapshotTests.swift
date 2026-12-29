//
//  WidgetSnapshotTests.swift
//  BlocodeTests
//
//  Created by 조준희 on 12/3/26.
//

import Testing
import Foundation
@testable import Blocode

// MARK: - 위젯 요약의 날짜 계산
/// 위젯은 앱이 마지막으로 저장한 요약을 며칠 뒤에도 그릴 수 있어서, 날짜에 따라 바뀌는 값을 그리는 날 기준으로 다시 계산함
@Suite("위젯 요약 날짜 계산")
struct WidgetSnapshotTests {

    private let calendar = Calendar(identifier: .gregorian)

    private func day(_ offset: Int, from base: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> Date {
        calendar.date(byAdding: .day, value: offset, to: base)!
    }

    private func snapshot(lastClear: Date?, dailyCleared: Date?) -> WidgetSnapshot {
        var value = WidgetSnapshot.placeholder
        value.streak = 5
        value.lastClearDate = lastClear
        value.dailyClearedDate = dailyCleared
        return value
    }

    @Test("마지막 클리어가 오늘·어제면 연속 유지, 그저께 이전이면 0")
    func streakBreaksAfterTwoDays() {
        let value = snapshot(lastClear: day(0), dailyCleared: nil)
        #expect(value.streak(on: day(0), calendar: calendar) == 5)
        #expect(value.streak(on: day(1), calendar: calendar) == 5)
        #expect(value.streak(on: day(2), calendar: calendar) == 0)
    }

    @Test("오늘의 퍼즐은 푼 날에만 완료로 보이고 다음 날엔 새 퍼즐")
    func dailyClearedOnlySameDay() {
        let value = snapshot(lastClear: nil, dailyCleared: day(0))
        #expect(value.isDailyCleared(on: day(0), calendar: calendar))
        #expect(!value.isDailyCleared(on: day(1), calendar: calendar))
        #expect(!snapshot(lastClear: nil, dailyCleared: nil).isDailyCleared(on: day(0), calendar: calendar))
    }

    @Test("같은 날이면 앱을 언제 내려도 요약이 같음 — 다르면 위젯을 매번 다시 그림")
    func snapshotIsStableWithinDay() {
        let progress = ProgressService.makeForTesting()
        progress.devUnlock(throughChapter: 3, chapters: ChapterCatalog.all)
        let now = Calendar.current.startOfDay(for: .now).addingTimeInterval(9 * 3600)
        let key = HomeViewModel(progress: progress, now: { now }).dailyPuzzle.key
        progress.recordClear(stageId: "\(PuzzleGenerator.dailyIDPrefix)\(key)", stars: 3, blockCount: 5)

        let morning = WidgetSnapshotWriter.makeSnapshot(progress: progress, now: now)
        let later = WidgetSnapshotWriter.makeSnapshot(progress: progress, now: now.addingTimeInterval(3600))
        #expect(morning.isDailyCleared(on: now))
        #expect(morning == later)
    }

    @Test("위젯 요약과 홈 화면의 숫자·다음 스테이지가 같음")
    func snapshotMatchesHome() {
        let progress = ProgressService.makeForTesting()
        progress.devUnlock(throughChapter: 3, chapters: ChapterCatalog.all)
        let home = HomeViewModel(progress: progress)
        let value = WidgetSnapshotWriter.makeSnapshot(progress: progress)
        #expect(value.earnedStars == home.earnedStars && value.totalStars == home.totalPossibleStars)
        #expect(value.completedChapters == 3 && value.chapterCount == home.chapterCount)
        #expect(value.nextStageLabel == "4-1")
        #expect(value.nextStageName != nil && value.nextStageName == home.nextStageDetail?.name)
        #expect(value.dailyUnlocked)
        #expect(value.dailyClearedDate == nil)
    }

    @Test("위젯 고르는 화면의 예시와 잠금 안내가 실제 콘텐츠와 맞음")
    func fixedNumbersMatchCatalog() {
        #expect(WidgetSnapshot.placeholder.totalStars == ChapterCatalog.totalStars)
        #expect(WidgetSnapshot.placeholder.chapterCount == ChapterCatalog.all.count)
        #expect(UnlockableFeature.dailyPuzzle.requiredChapter == WidgetSnapshot.dailyRequiredChapter)
    }

    @Test("요약은 JSON으로 저장·복원해도 같음")
    func roundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode(WidgetSnapshot.placeholder)
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: data) == WidgetSnapshot.placeholder)
    }
}
