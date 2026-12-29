//
//  SolutionStore.swift
//  Blocode
//
//  Created by 조준희 on 12/29/26.
//

import Foundation

// MARK: - BestSolution
/// 스테이지의 내 최고 풀이 — 블럭과 그때의 블럭 수·별
nonisolated struct BestSolution: Codable {
    let blocks: [Block]
    let blockCount: Int
    let stars: Int
}

// MARK: - SolutionStore
/// 스테이지마다 놓아 둔 코드(자동 저장)와 내 최고 풀이를 저장 — ProgressService가 들고 있고, 진행도 초기화 때 함께 비워짐
/// (SwiftData 모델에 칸을 늘리면 기존 저장소 이전이 필요해서, 작은 값인 이 기록은 UserDefaults에 JSON으로 둠)
struct SolutionStore {

    let defaults: UserDefaults

    // 저장 키 앞부분 — 바꾸면 쓰던 사람의 코드와 풀이를 못 찾음
    private let draftKeyPrefix = "blocode_draft_"
    private let bestKeyPrefix = "blocode_best_"

    // MARK: - 마지막 코드 (게임 화면을 나갔다 와도 놓아 둔 블럭이 그대로 남음)

    /// 저장해 둔 마지막 코드 — 없거나 읽을 수 없으면 nil
    func draft(for stageID: String) -> [Block]? {
        guard let data = defaults.data(forKey: draftKeyPrefix + stageID) else { return nil }
        return try? JSONDecoder().decode([Block].self, from: data)
    }

    /// 마지막 코드 저장 — 빈 코드면 기록을 지움
    func saveDraft(_ blocks: [Block], for stageID: String) {
        let key = draftKeyPrefix + stageID
        guard !blocks.isEmpty, let data = try? JSONEncoder().encode(blocks) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }

    // MARK: - 최고 풀이 (별이 많고, 같으면 블럭이 적은 것 — 챕터 화면의 "내 풀이 보기"가 보여 줌)

    /// 저장해 둔 최고 풀이 — 아직 깬 적이 없거나 읽을 수 없으면 nil
    func bestSolution(for stageID: String) -> BestSolution? {
        guard let data = defaults.data(forKey: bestKeyPrefix + stageID) else { return nil }
        return try? JSONDecoder().decode(BestSolution.self, from: data)
    }

    /// 클리어한 풀이 기록 — 별이 더 많거나, 별이 같고 블럭이 같거나 적으면 바꿔 넣음 (같은 블럭 수면 최근 풀이)
    func recordSolution(_ blocks: [Block], blockCount: Int, stars: Int, for stageID: String) {
        if let old = bestSolution(for: stageID),
           old.stars > stars || (old.stars == stars && old.blockCount < blockCount) { return }
        guard let data = try? JSONEncoder().encode(BestSolution(blocks: blocks, blockCount: blockCount, stars: stars))
        else { return }
        defaults.set(data, forKey: bestKeyPrefix + stageID)
    }

    // MARK: - 초기화

    /// 저장해 둔 코드와 최고 풀이를 모두 지움
    func removeAll() {
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix(draftKeyPrefix) || key.hasPrefix(bestKeyPrefix) {
            defaults.removeObject(forKey: key)
        }
    }
}
