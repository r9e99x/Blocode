//
//  WidgetSnapshot.swift
//  Blocode
//
//  Created by 조준희 on 12/3/26.
//

import Foundation

// MARK: - WidgetSnapshot
/// 홈 화면 위젯이 보여 줄 진행 요약 — 앱이 App Group 저장소에 JSON으로 써 두고, 위젯 확장이 읽음
/// (위젯은 앱의 진행도 저장소를 직접 열 수 없어서 작은 요약만 따로 나눠 씀)
/// 이 파일은 앱과 위젯 두 타깃에 모두 들어가야 함 — 날짜에 따라 바뀌는 값(오늘 풀었는지, 연속이 끊겼는지)은 위젯이 그리는 시각 기준으로 계산
nonisolated struct WidgetSnapshot: Codable, Equatable {

    var streak: Int               // 저장된 연속 일수
    var lastClearDate: Date?      // 마지막으로 스테이지를 깬 시각 — 그저께 이전이면 연속이 끊긴 것
    var earnedStars: Int
    var totalStars: Int
    var completedChapters: Int
    var chapterCount: Int
    var nextStageLabel: String?   // 이어서 할 스테이지 "4-2" (모두 깼으면 nil)
    var nextStageName: String?    // 그 스테이지 이름
    var nextChapterTitle: String? // 그 챕터 이름
    var dailyUnlocked: Bool       // 오늘의 퍼즐이 열렸는지 (dailyRequiredChapter 완료)
    var dailyClearedDate: Date?   // 오늘의 퍼즐을 마지막으로 푼 날 (그날의 시작 시각)

    /// 오늘의·랜덤 퍼즐이 열리는 챕터 — 앱의 잠금 규칙(UnlockableFeature)과 위젯의 잠금 안내가 함께 씀
    static let dailyRequiredChapter = 3

    // MARK: - 저장소

    /// 앱과 위젯이 함께 쓰는 App Group — 두 타깃의 Signing & Capabilities에 같은 이름으로 켜 둬야 함
    static let appGroup = "group.com.r9e99x.Blocode"
    private static let storageKey = "widgetSnapshot"

    /// 위젯 고르는 화면과 미리보기에 쓰는 예시 값
    static let placeholder = WidgetSnapshot(streak: 3, lastClearDate: .now, earnedStars: 42, totalStars: 312,
                                            completedChapters: 2, chapterCount: 15,
                                            nextStageLabel: "3-4", nextStageName: "세 갈래", nextChapterTitle: "조건문",
                                            dailyUnlocked: true, dailyClearedDate: nil)

    /// 저장된 요약 — App Group이 없거나 아직 저장 전이면 nil
    static func load() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// App Group 저장소에 씀 — 바뀐 게 없으면 false (위젯을 괜히 새로 그리지 않게)
    @discardableResult
    func save() -> Bool {
        guard self != Self.load(), let data = try? JSONEncoder().encode(self),
              let defaults = UserDefaults(suiteName: Self.appGroup) else { return false }
        defaults.set(data, forKey: Self.storageKey)
        return true
    }

    // MARK: - 그리는 날짜 기준 값

    /// 그 날짜에 보여 줄 연속 일수 — 마지막 클리어가 그저께 이전이면 0 (앱의 ProgressService와 같은 규칙)
    func streak(on date: Date, calendar: Calendar = .current) -> Int {
        guard let lastClearDate else { return streak }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: lastClearDate),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        return days > 1 ? 0 : streak
    }

    /// 그 날짜의 오늘의 퍼즐을 이미 풀었는지
    func isDailyCleared(on date: Date, calendar: Calendar = .current) -> Bool {
        guard let dailyClearedDate else { return false }
        return calendar.isDate(dailyClearedDate, inSameDayAs: date)
    }
}

// MARK: - WidgetLink
/// 위젯을 눌렀을 때 앱으로 넘기는 주소 — 앱의 onOpenURL이 받아 해당 화면으로 이동
nonisolated enum WidgetLink {
    static let scheme = "blocode"
    static let daily = URL(string: "blocode://daily")!         // 오늘의 퍼즐
    static let continueStage = URL(string: "blocode://continue")!  // 이어서 할 스테이지
    static let random = URL(string: "blocode://random")!       // 새 랜덤 퍼즐
}
