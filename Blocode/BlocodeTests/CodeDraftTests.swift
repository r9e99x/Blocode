//
//  CodeDraftTests.swift
//  BlocodeTests
//
//  Created by 조준희 on 12/3/26.
//

import Testing
import Foundation
@testable import Blocode

// MARK: - 코드 자동 저장
/// 게임 화면을 나갔다 와도 놓아 둔 블럭이 남는지 — 같은 진행도 저장소로 ViewModel을 다시 만들어 확인
@Suite("코드 자동 저장·내 최고 풀이", .timeLimit(.minutes(1)))
struct CodeDraftTests {

    private func stage(id: String, palette: [BlockType] = [.moveForward, .turnLeft, .repeatBlock]) -> Stage {
        Stage(id: id, chapter: 1, stageNumber: 1, name: "Draft Test",
              mapData: MapData(grid: [[1, 1, 1]], start: Position(x: 0, y: 0),
                               startDirection: .right, goal: Position(x: 2, y: 0)),
              starThresholds: StarThresholds(threeStar: 2, twoStar: 4),
              availableBlocks: palette)
    }

    @Test("놓아 둔 블럭이 다음에 들어올 때 그대로 돌아옴")
    func draftRestoresOnReentry() {
        let progress = ProgressService.makeForTesting()
        let first = GameViewModel(stage: stage(id: "ch1_stage1"), progress: progress)
        first.addBlock(.moveForward)
        first.addBlock(.repeatBlock)
        first.addChildBlock(.turnLeft, at: [1])

        let again = GameViewModel(stage: stage(id: "ch1_stage1"), progress: progress)
        #expect(again.codeBlocks.map(\.type) == [.moveForward, .repeatBlock])
        #expect(again.codeBlocks[1].children?.map(\.type) == [.turnLeft])
    }

    @Test("전체 초기화로 블럭을 비우면 저장된 코드도 지워짐")
    func clearingRemovesDraft() {
        let progress = ProgressService.makeForTesting()
        let first = GameViewModel(stage: stage(id: "ch1_stage1"), progress: progress)
        first.addBlock(.moveForward)
        first.fullReset()
        #expect(progress.solutions.draft(for: "ch1_stage1") == nil)
        #expect(GameViewModel(stage: stage(id: "ch1_stage1"), progress: progress).codeBlocks.isEmpty)
    }

    @Test("오늘의 퍼즐·랜덤 퍼즐·내 맵은 저장하지 않음")
    func puzzlesAndCustomMapsAreNotSaved() {
        let progress = ProgressService.makeForTesting()
        for id in ["\(PuzzleGenerator.dailyIDPrefix)20261203", "\(PuzzleGenerator.randomIDPrefix)1",
                   "\(CustomMap.stageIDPrefix)abc"] {
            let vm = GameViewModel(stage: stage(id: id), progress: progress)
            vm.addBlock(.moveForward)
            #expect(progress.solutions.draft(for: id) == nil, "\(id)")
        }
    }

    @Test("지금 팔레트에 없는 블럭이 든 저장 코드는 버림")
    func draftWithRemovedBlockIsDropped() {
        let progress = ProgressService.makeForTesting()
        progress.solutions.saveDraft([Block(type: .ifBlock, children: [Block(type: .moveForward)])], for: "ch1_stage1")
        let vm = GameViewModel(stage: stage(id: "ch1_stage1"), progress: progress)
        #expect(vm.codeBlocks.isEmpty)
        #expect(progress.solutions.draft(for: "ch1_stage1") == nil)
    }

    @Test("클리어하면 그 풀이가 최고 풀이로 저장됨")
    func clearRecordsBestSolution() async throws {
        let progress = ProgressService.makeForTesting()
        let vm = GameViewModel(stage: stage(id: "ch1_stage1"), progress: progress, executionSpeed: { 1000 })
        vm.addBlock(.repeatBlock)
        vm.addChildBlock(.moveForward, at: [0])
        vm.run()
        try await waitWhileRunning(vm)
        #expect(vm.gameState == .success)
        let best = try #require(progress.solutions.bestSolution(for: "ch1_stage1"))
        #expect(best.blockCount == 1)
        #expect(best.stars == 3)
        #expect(best.blocks.map(\.type) == [.repeatBlock])
    }

    @Test("최고 풀이는 별이 많고, 같으면 블럭이 적은(같으면 최근) 풀이로만 바뀜")
    func bestSolutionKeepsBetterOne() {
        let progress = ProgressService.makeForTesting()
        let id = "ch1_stage1"
        progress.solutions.recordSolution([Block(type: .moveForward)], blockCount: 5, stars: 2, for: id)
        progress.solutions.recordSolution([Block(type: .turnLeft)], blockCount: 7, stars: 2, for: id)      // 블럭이 더 많음 — 그대로
        #expect(progress.solutions.bestSolution(for: id)?.blockCount == 5)
        progress.solutions.recordSolution([Block(type: .repeatBlock)], blockCount: 5, stars: 2, for: id)   // 같은 블럭 수 — 최근으로
        #expect(progress.solutions.bestSolution(for: id)?.blocks.first?.type == .repeatBlock)
        progress.solutions.recordSolution([Block(type: .turnLeft)], blockCount: 9, stars: 3, for: id)      // 별이 더 많음 — 바뀜
        #expect(progress.solutions.bestSolution(for: id)?.stars == 3)
        progress.solutions.recordSolution([Block(type: .moveForward)], blockCount: 1, stars: 2, for: id)   // 블럭은 적어도 별이 적음 — 그대로
        #expect(progress.solutions.bestSolution(for: id)?.blockCount == 9)
    }

    @Test("오늘의 퍼즐은 최고 풀이를 남기지 않음")
    func dailyPuzzleDoesNotRecordSolution() async throws {
        let progress = ProgressService.makeForTesting()
        let id = "\(PuzzleGenerator.dailyIDPrefix)20261203"
        let vm = GameViewModel(stage: stage(id: id), progress: progress, executionSpeed: { 1000 })
        vm.addBlock(.moveForward)
        vm.addBlock(.moveForward)
        vm.run()
        try await waitWhileRunning(vm)
        #expect(vm.gameState == .success)
        #expect(progress.solutions.bestSolution(for: id) == nil)
    }

    @Test("진행도 초기화하면 저장된 코드도 모두 지워짐")
    func resetAllRemovesDrafts() {
        let progress = ProgressService.makeForTesting()
        progress.solutions.saveDraft([Block(type: .moveForward)], for: "ch1_stage1")
        progress.solutions.saveDraft([Block(type: .turnLeft)], for: "ch2_stage3")
        progress.solutions.recordSolution([Block(type: .moveForward)], blockCount: 1, stars: 3, for: "ch1_stage1")
        progress.resetAll()
        #expect(progress.solutions.bestSolution(for: "ch1_stage1") == nil)  // 최고 풀이도 함께
        #expect(progress.solutions.draft(for: "ch1_stage1") == nil)
        #expect(progress.solutions.draft(for: "ch2_stage3") == nil)
    }
}
