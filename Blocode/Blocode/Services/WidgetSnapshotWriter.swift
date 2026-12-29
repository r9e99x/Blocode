//
//  WidgetSnapshotWriter.swift
//  Blocode
//
//  Created by 조준희 on 12/3/26.
//

import Foundation
import WidgetKit

// MARK: - WidgetSnapshotWriter
/// 진행도를 홈 화면 위젯용 요약(WidgetSnapshot)으로 만들어 App Group에 저장하고 위젯을 새로 그리게 함
/// 앱이 백그라운드로 갈 때 부름 — 위젯은 앱 밖에서만 보이므로 그때 한 번 맞춰 두면 충분
@MainActor
enum WidgetSnapshotWriter {

    /// 지금 진행도로 요약을 만듦 — 홈 화면과 같은 ProgressService 계산을 씀
    static func makeSnapshot(progress: ProgressService = .shared, now: Date = .now) -> WidgetSnapshot {
        let next = progress.nextStage()
        let dailyID = "\(PuzzleGenerator.dailyIDPrefix)\(PuzzleGenerator.dailyKey(for: now))"
        return WidgetSnapshot(
            streak: progress.streak,
            lastClearDate: progress.lastClearDate,
            earnedStars: progress.totalEarnedStars(),
            totalStars: ChapterCatalog.totalStars,
            completedChapters: progress.completedChapterCount(),
            chapterCount: ChapterCatalog.all.count,
            nextStageLabel: next.map { "\($0.chapter)-\($0.stage)" },
            nextStageName: next.flatMap { StageLoader.load(chapter: $0.chapter, stage: $0.stage)?.name },
            nextChapterTitle: next.flatMap { ChapterCatalog.chapter($0.chapter)?.title },
            dailyUnlocked: progress.isUnlocked(.dailyPuzzle),
            // 지금 시각이 아니라 그날의 시작 — 시각을 넣으면 앱을 내릴 때마다 값이 달라져 위젯을 매번 다시 그렸음
            dailyClearedDate: progress.isCleared(dailyID) ? Calendar.current.startOfDay(for: now) : nil
        )
    }

    /// 요약을 저장하고, 바뀌었으면 위젯을 새로 그림
    /// 기록을 불러오지 못한 채 켜졌거나 화면 테스트 중이면 위젯의 진짜 숫자를 0으로 덮지 않도록 그대로 둠
    static func update() {
        guard !ProgressService.shared.failedToLoad, !UITestMode.isOn else { return }
        if makeSnapshot().save() {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
