//
//  AchievementStore.swift
//  Blocode
//
//  Created by 조준희 on 12/29/26.
//

import Foundation

// MARK: - AchievementStore
/// 업적 배지 판정과 저장 — ProgressService가 들고 있고, 진행도 초기화 때 함께 비워짐
/// 판정은 넘겨받은 수치로 그때그때 계산하고, 한 번 얻은 배지와 날짜만 저장 — 연속 일수가 끊겨도 얻은 배지는 유지
struct AchievementStore {

    let defaults: UserDefaults

    /// 저장 키 — 바꾸면 얻은 배지를 못 찾음
    private let key = "blocode_achievements"

    /// 얻은 배지와 얻은 시각 (배지 원시값 → 시각)
    private var unlocked: [String: Date] {
        defaults.dictionary(forKey: key) as? [String: Date] ?? [:]
    }

    /// 새로 조건을 채운 배지를 저장하고 돌려줌 — 클리어 화면이 "새 배지" 알림에 씀 (이미 얻은 배지는 다시 안 나옴)
    @discardableResult
    func evaluate(_ stats: AchievementStats, now: Date = .now) -> [Achievement] {
        var unlocked = unlocked
        let newOnes = Achievement.allCases.filter { unlocked[$0.rawValue] == nil && $0.isMet(stats) }
        guard !newOnes.isEmpty else { return [] }
        for achievement in newOnes { unlocked[achievement.rawValue] = now }
        defaults.set(unlocked, forKey: key)
        return newOnes
    }

    /// 업적 화면용 — 배지마다 진행 수치와 얻은 시각
    func statuses(_ stats: AchievementStats) -> [AchievementStatus] {
        let unlocked = unlocked
        return Achievement.allCases.map { achievement in
            let value = achievement.progress(stats)
            return AchievementStatus(achievement: achievement, current: min(value.current, value.goal),
                                     goal: value.goal, unlockedAt: unlocked[achievement.rawValue])
        }
    }

    /// 얻은 배지를 모두 지움
    func removeAll() {
        defaults.removeObject(forKey: key)
    }
}
