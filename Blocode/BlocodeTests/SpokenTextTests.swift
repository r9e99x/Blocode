//
//  SpokenTextTests.swift
//  BlocodeTests
//
//  Created by 조준희 on 12/29/26.
//

import Testing
@testable import Blocode

// MARK: - VoiceOver가 읽는 말
/// 화면에서 그림·색으로만 보이는 상태(잠김, 별, 실행 중, 블럭 설정)가 말에 빠짐없이 들어가는지
@Suite("VoiceOver 문장")
struct SpokenTextTests {

    @Test("블럭 — 반복은 횟수, 만약에는 조건까지 읽고 나머지는 이름만")
    func blockNames() {
        #expect(SpokenText.block(Block(type: .repeatBlock, repeatCount: 3)) == "반복 3번")
        #expect(SpokenText.block(Block(type: .ifBlock, ifCondition: .pathClear)) == "만약에 앞이 뚫려있으면")
        #expect(SpokenText.block(Block(type: .moveForward)) == "앞으로")
    }

    @Test("블럭 상태 — 실행 중·실패만 읽음")
    func blockStates() {
        #expect(SpokenText.blockState(isActive: true, isFailed: false) == "실행 중")
        #expect(SpokenText.blockState(isActive: false, isFailed: true) == "여기서 실패")
        #expect(SpokenText.blockState(isActive: false, isFailed: false).isEmpty)
    }

    @Test("챕터 — 열린 챕터는 깬 스테이지 수, 잠긴 챕터는 '잠김'")
    func chapterNames() throws {
        let progress = ProgressService.makeForTesting()
        progress.recordClear(stageId: "ch1_stage1", stars: 2, blockCount: 5)
        let vm = ChapterSelectViewModel(progress: progress)
        let first = try #require(vm.chapters.first)
        #expect(vm.spokenName(of: first) == "챕터 1 \(first.title), 스테이지 \(first.stageCount)개 중 1개 완료")
        #expect(vm.spokenName(of: vm.chapters[1]) == "챕터 2 \(vm.chapters[1].title), 잠김")
    }

    @Test("스테이지 — 깬 곳은 별, 다음 차례는 '지금 여기', 그 뒤는 '잠김'")
    func stageNames() {
        let progress = ProgressService.makeForTesting()
        progress.recordClear(stageId: "ch1_stage1", stars: 2, blockCount: 5)
        let vm = ChapterViewModel(chapter: 1, progress: progress)
        let names = vm.stages.prefix(3).map(vm.spokenName(of:))
        #expect(names[0] == "스테이지 1 \(vm.stages[0].name), 별 3개 중 2개")
        #expect(names[1] == "스테이지 2 \(vm.stages[1].name), 지금 여기")
        #expect(names[2] == "스테이지 3 \(vm.stages[2].name), 잠김")
    }
}
