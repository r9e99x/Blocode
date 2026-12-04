//
//  StageHintTests.swift
//  BlocodeTests
//
//  Created by 조준희 on 12/4/26.
//

import Testing
import Foundation
@testable import Blocode

// MARK: - 힌트
/// 팔레트·기믹에 맞는 말 힌트가 나오는지, 길 보기가 실제로 목표까지 가는 길인지
@Suite("힌트")
struct StageHintTests {

    @Test("함수가 있는 스테이지는 함수 힌트가 맨 앞, 마지막 줄은 별 기준")
    func functionStageTips() throws {
        let stage = try #require(StageLoader.load(chapter: 4, stage: 1))
        let tips = StageHint.tips(for: stage)
        #expect(tips.first?.contains("함수") == true)
        #expect(tips.last?.contains("\(stage.starThresholds.threeStar)블럭") == true)
    }

    @Test("보석 스테이지는 보석 개수와 함께 보석 힌트")
    func gemStageTips() throws {
        let stage = try #require(StageLoader.load(chapter: 6, stage: 7))
        let count = stage.mapData.items?.count ?? 0
        #expect(StageHint.tips(for: stage).contains { $0.contains("보석 \(count)개") })
    }

    @Test("1-1은 기본 힌트 + 별 기준 두 줄")
    func plainStageTips() throws {
        let stage = try #require(StageLoader.load(chapter: 1, stage: 1))
        #expect(StageHint.tips(for: stage).count == 2)
    }

    @Test("1·4·6·10·15장의 모든 스테이지에서 길 보기 길이 기본 블럭만으로 실제로 목표에 닿음", arguments: [1, 4, 6, 10, 15])
    func routeReachesGoal(chapter: Int) async throws {
        let count = ChapterCatalog.chapter(chapter)?.stageCount ?? 0
        for stage in StageLoader.loadChapter(chapter, stageCount: count) {
            let route = try #require(StageHint.route(for: stage), "\(stage.id): 길을 못 찾음")
            #expect(route.allSatisfy { !$0.isContainer }, "\(stage.id)")
            let vm = GameViewModel(stage: stage, progress: .makeForTesting(), executionSpeed: { 1000 })
            vm.codeBlocks = route.map { Block(type: $0) }
            vm.run()
            try await waitWhileRunning(vm)
            #expect(vm.gameState == .success, "\(stage.id): 길로 클리어하지 못함")
        }
    }

    @Test("같은 동작은 묶어서 보여 줌")
    func runsGroupSameMoves() {
        let runs = StageHint.runs(of: [.moveForward, .moveForward, .turnLeft, .moveForward])
        #expect(runs.map(\.type) == [.moveForward, .turnLeft, .moveForward])
        #expect(runs.map(\.count) == [2, 1, 1])
    }
}
