//
//  StageHint.swift
//  Blocode
//
//  Created by 조준희 on 12/4/26.
//

import Foundation

// MARK: - StageHint
/// 게임 화면 힌트 — 스테이지마다 문구를 따로 쓰지 않고 팔레트·맵 기믹·별 기준에서 자동으로 만듦
/// (그래서 스테이지를 고치거나 내 맵·퍼즐을 열어도 힌트가 따라 바뀜)
///  - 말 힌트: 어떤 블럭과 기믹을 떠올리면 좋은지
///  - 길 보기: 풀이 탐색기(MapSolver)가 찾은 가장 짧은 기본 블럭 길 — 줄이는 건(반복·함수) 사용자 몫
nonisolated enum StageHint {

    /// 말 힌트 — 위에서부터 중요한 순서, 마지막 줄은 늘 별 3개 기준
    static func tips(for stage: Stage) -> [String] {
        let palette = Set(stage.paletteBlocks)
        let map = stage.mapData
        var tips: [String] = []

        if palette.contains(.functionBlock) {
            tips.append("같은 모양의 길이 떨어져서 여러 번 나와요. 그 모양을 함수로 한 번 만들고 \"함수 부르기\"로 불러 보세요.")
        }
        if palette.contains(.repeatBlock) {
            tips.append("같은 동작이 이어지는 곳을 찾아 반복으로 묶어 보세요. 반복 블럭 자체는 블럭 수에 들어가지 않아요.")
        }
        if palette.contains(.ifBlock) {
            tips.append("벽에 막혔을 때만 도는 동작은 \"만약에\"로 처리하면, 길이 달라도 같은 코드로 갈 수 있어요.")
        }
        if palette.contains(.moveBackward) {
            tips.append("\"뒤로\"를 쓰면 돌지 않고 바로 되돌아갈 수 있어요.")
        }
        if let items = map.items, !items.isEmpty {
            tips.append("보석 칸에 도착하면 \"보석 획득\"을 써야 해요. 보석 \(items.count)개를 다 모아야 별 3개예요.")
        }
        if let switches = map.switches, !switches.isEmpty {
            tips.append("닫힌 문은 스위치 칸에서 \"스위치 작동\"을 써야 열려요. 문보다 스위치를 먼저 들르세요.")
        }
        if let portals = map.portals, !portals.isEmpty {
            tips.append("포탈에 들어가면 짝 포탈로 순간이동해요. 멀리 돌아가는 길을 줄여 줄 수 있어요.")
        }
        if tips.isEmpty {
            tips.append("캐릭터가 바라보는 방향을 먼저 확인하고, 목표까지 한 칸씩 길을 따라가 보세요.")
        }
        tips.append("별 3개는 \(stage.starThresholds.threeStar)블럭 이하, 별 2개는 \(stage.starThresholds.twoStar)블럭 이하예요.")
        return tips
    }

    /// 가장 짧은 기본 블럭 길 — 보석이 있으면 다 모으는 길 (못 찾으면 nil: 풀 수 없거나 너무 복잡한 맵)
    static func route(for stage: Stage) -> [BlockType]? {
        let collectsAll = !(stage.mapData.items ?? []).isEmpty
        guard case .solved(let path) = MapSolver.solve(stage.mapData, palette: stage.paletteBlocks,
                                                       collectingAllItems: collectsAll) else { return nil }
        return path
    }

    /// 길을 읽기 쉽게 같은 동작끼리 묶음 — 예: 앞으로·앞으로·앞으로 → (앞으로, 3)
    static func runs(of path: [BlockType]) -> [(type: BlockType, count: Int)] {
        path.reduce(into: []) { runs, type in
            if let last = runs.last, last.type == type {
                runs[runs.count - 1].count += 1
            } else {
                runs.append((type, 1))
            }
        }
    }
}
