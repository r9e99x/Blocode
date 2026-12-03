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
@Suite("코드 자동 저장")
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
        #expect(progress.draft(for: "ch1_stage1") == nil)
        #expect(GameViewModel(stage: stage(id: "ch1_stage1"), progress: progress).codeBlocks.isEmpty)
    }

    @Test("오늘의 퍼즐·랜덤 퍼즐·내 맵은 저장하지 않음")
    func puzzlesAndCustomMapsAreNotSaved() {
        let progress = ProgressService.makeForTesting()
        for id in ["\(PuzzleGenerator.dailyIDPrefix)20261203", "\(PuzzleGenerator.randomIDPrefix)1",
                   "\(CustomMap.stageIDPrefix)abc"] {
            let vm = GameViewModel(stage: stage(id: id), progress: progress)
            vm.addBlock(.moveForward)
            #expect(progress.draft(for: id) == nil, "\(id)")
        }
    }

    @Test("지금 팔레트에 없는 블럭이 든 저장 코드는 버림")
    func draftWithRemovedBlockIsDropped() {
        let progress = ProgressService.makeForTesting()
        progress.saveDraft([Block(type: .ifBlock, children: [Block(type: .moveForward)])], for: "ch1_stage1")
        let vm = GameViewModel(stage: stage(id: "ch1_stage1"), progress: progress)
        #expect(vm.codeBlocks.isEmpty)
        #expect(progress.draft(for: "ch1_stage1") == nil)
    }

    @Test("진행도 초기화하면 저장된 코드도 모두 지워짐")
    func resetAllRemovesDrafts() {
        let progress = ProgressService.makeForTesting()
        progress.saveDraft([Block(type: .moveForward)], for: "ch1_stage1")
        progress.saveDraft([Block(type: .turnLeft)], for: "ch2_stage3")
        progress.resetAll()
        #expect(progress.draft(for: "ch1_stage1") == nil)
        #expect(progress.draft(for: "ch2_stage3") == nil)
    }
}
