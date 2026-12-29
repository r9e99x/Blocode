//
//  AchievementsViewModel.swift
//  Blocode
//
//  Created by 조준희 on 12/4/26.
//

import Foundation
import Observation

// MARK: - AchievementsViewModel
/// 업적 화면 상태 — 화면이 열릴 때 판정을 한 번 돌려(맵 만들기처럼 클리어 밖에서 채운 조건도 반영) 배지 목록을 채움
@Observable
final class AchievementsViewModel {

    private(set) var statuses: [AchievementStatus] = []

    private let progress: ProgressService
    private let customMapCount: () -> Int

    init(progress: ProgressService? = nil, customMapCount: (() -> Int)? = nil) {
        self.progress = progress ?? .shared
        self.customMapCount = customMapCount ?? { CustomMapService.shared.maps.count }
    }

    /// 얻은 배지 수
    var unlockedCount: Int { statuses.filter(\.isUnlocked).count }

    /// 판정 후 목록 새로 채우기 — 얻은 배지가 앞, 같은 상태끼리는 정의 순서
    func refresh() {
        let stats = progress.achievementStats(customMapCount: customMapCount())
        progress.achievements.evaluate(stats)
        let all = progress.achievements.statuses(stats)
        statuses = all.filter(\.isUnlocked) + all.filter { !$0.isUnlocked }
    }
}
