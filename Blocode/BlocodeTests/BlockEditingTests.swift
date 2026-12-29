//
//  BlockEditingTests.swift
//  BlocodeTests
//
//  Created by 조준희 on 10/15/26.
//
//  GameViewModel의 블럭 편집 함수(추가·삽입·삭제·이동·중첩·반복 횟수) 검증.
//  리팩토링(블럭 트리 재귀화) 전후로 편집 동작이 똑같은지 증명하는 안전망 역할.
//  화면(GameScene) 없이 메모리 저장소로만 검증한다.

import Testing
import Foundation
@testable import Blocode

@Suite("블럭 편집")
struct BlockEditingTests {

    /// 편집 테스트용 VM — palette가 nil이면 모든 블럭 허용(기존 JSON 하위호환 규칙과 동일)
    private func makeViewModel(palette: [BlockType]? = nil) -> GameViewModel {
        let stage = Stage(
            id: "unittest_editing",
            chapter: 0,
            stageNumber: 0,
            name: "Editing Test",
            mapData: MapData(grid: [[1]], start: Position(x: 0, y: 0), startDirection: .up, goal: Position(x: 0, y: 0)),
            starThresholds: StarThresholds(threeStar: 99, twoStar: 99),
            availableBlocks: palette
        )
        // 실행하는 테스트에서 클리어돼도 실제 진행도에 남지 않도록 메모리 저장소 사용
        return GameViewModel(stage: stage, progress: .makeForTesting())
    }

    private func types(_ blocks: [Block]?) -> [BlockType] {
        (blocks ?? []).map(\.type)
    }

    // MARK: - 최상위 편집

    @Test("addBlock은 맨 뒤에 추가")
    func addBlock_appends() {
        let vm = makeViewModel()
        vm.addBlock(.moveForward)
        vm.addBlock(.turnLeft)
        #expect(types(vm.codeBlocks) == [.moveForward, .turnLeft])
    }

    @Test("insertBlock은 범위 밖 인덱스를 앞/뒤 끝으로 보정")
    func insertBlock_clampsIndex() {
        let vm = makeViewModel()
        vm.addBlock(.moveForward)
        vm.insertBlock(.turnLeft, at: -5)   // 음수 → 맨 앞
        vm.insertBlock(.turnRight, at: 99)  // 초과 → 맨 뒤
        #expect(types(vm.codeBlocks) == [.turnLeft, .moveForward, .turnRight])
    }

    @Test("removeBlock은 범위 밖 인덱스를 무시")
    func removeBlock_ignoresInvalidIndex() {
        let vm = makeViewModel()
        vm.addBlock(.moveForward)
        vm.removeBlock(at: [5])
        #expect(vm.codeBlocks.count == 1)
        vm.removeBlock(at: [0])
        #expect(vm.codeBlocks.isEmpty)
    }

    @Test("moveBlock은 순서를 바꿈 (삽입 위치 기준)")
    func moveBlock_reorders() {
        let vm = makeViewModel()
        vm.addBlock(.moveForward)
        vm.addBlock(.turnLeft)
        vm.addBlock(.turnRight)
        vm.moveBlock(from: 0, to: 3)  // 첫 블럭을 맨 뒤로
        #expect(types(vm.codeBlocks) == [.turnLeft, .turnRight, .moveForward])
    }

    @Test("moveBlock — 앞으로 옮기기·제자리·잘못된 위치")
    func moveBlock_edgeCases() {
        let vm = makeViewModel()
        vm.addBlock(.moveForward)
        vm.addBlock(.turnLeft)
        vm.addBlock(.turnRight)

        vm.moveBlock(from: 2, to: 0)  // 마지막 블럭을 맨 앞으로
        let moved: [BlockType] = [.turnRight, .moveForward, .turnLeft]
        #expect(types(vm.codeBlocks) == moved)

        vm.moveBlock(from: 1, to: 1)  // 자기 자리
        vm.moveBlock(from: 1, to: 2)  // 바로 뒤 위치도 제자리
        #expect(types(vm.codeBlocks) == moved)

        vm.moveBlock(from: 5, to: 0)   // 없는 블럭
        vm.moveBlock(from: -1, to: 0)
        vm.moveBlock(from: 0, to: 9)   // 범위 밖 위치
        #expect(types(vm.codeBlocks) == moved)
    }

    // MARK: - 끌어 놓은 위치

    @Test("끌어 놓은 위치 — 스크롤하지 않은 목록")
    func insertIndex_unscrolled() {
        let rows = (0..<4).map { (index: $0, midY: CGFloat(100 + $0 * 50)) }  // 가운데 100, 150, 200, 250
        #expect(BlockDragState.insertIndex(for: 90, rows: rows) == 0)    // 첫 행 위
        #expect(BlockDragState.insertIndex(for: 120, rows: rows) == 1)   // 첫 행과 둘째 행 사이
        #expect(BlockDragState.insertIndex(for: 300, rows: rows) == 4)   // 마지막 행 아래
        #expect(BlockDragState.insertIndex(for: 300, rows: []) == 0)     // 빈 목록
    }

    @Test("끌어 놓은 위치 — 스크롤한 목록은 화면에 뜬 행의 번호로 계산")
    func insertIndex_scrolled() {
        // 20개 중 13~17번 행(0부터 셈)만 화면에 떠 있는 상태
        let rows = (13...17).map { (index: $0, midY: CGFloat(100 + ($0 - 13) * 50)) }
        #expect(BlockDragState.insertIndex(for: 90, rows: rows) == 13)
        #expect(BlockDragState.insertIndex(for: 220, rows: rows) == 16)  // 예전엔 "세 번째로 보이는 행 뒤"인 3이 나왔음
        #expect(BlockDragState.insertIndex(for: 400, rows: rows) == 18)

        // 계산한 자리로 실제로 옮기면 놓은 곳에 들어감 (13번을 15번과 16번 사이로 → 앞의 하나가 빠져 15번)
        var blocks = (0..<20).map { Block(type: $0 == 13 ? .turnLeft : .moveForward) }
        let moved = blocks.moveBlock(from: 13, to: BlockDragState.insertIndex(for: 220, rows: rows))
        #expect(moved)
        #expect(blocks.firstIndex { $0.type == .turnLeft } == 15)
    }

    // MARK: - 중첩 편집

    @Test("컨테이너에만 자식을 추가할 수 있음")
    func addChild_onlyIntoContainers() {
        let vm = makeViewModel()
        vm.addBlock(.repeatBlock)
        vm.addBlock(.moveForward)
        vm.addChildBlock(.turnLeft, at: [0])
        vm.addChildBlock(.turnLeft, at: [1])  // 일반 블럭 — 무시
        #expect(types(vm.codeBlocks[0].children) == [.turnLeft])
        #expect(vm.codeBlocks[1].children == nil)
    }

    @Test("손자·증손자 추가와 삭제 (function→repeat→if→앞으로 4단)")
    func nestedAddAndRemove() {
        let vm = makeViewModel()
        vm.addBlock(.functionBlock)
        vm.addChildBlock(.repeatBlock, at: [0])
        vm.addChildBlock(.ifBlock, at: [0, 0])
        vm.addChildBlock(.moveForward, at: [0, 0, 0])
        #expect(vm.totalBlockCount == 1)  // 컨테이너는 0, 맨 안쪽 앞으로만 1

        vm.removeBlock(at: [0, 0, 0, 0])
        #expect(vm.codeBlocks[0].children?[0].children?[0].children?.isEmpty == true)
        vm.removeBlock(at: [0, 0, 0])
        #expect(vm.codeBlocks[0].children?[0].children?.isEmpty == true)
        vm.removeBlock(at: [0, 0])
        #expect(vm.codeBlocks[0].children?.isEmpty == true)
    }

    @Test("반복 횟수는 모든 깊이에서 최소 1, 위쪽 제한 없음")
    func repeatCount_clampedAtEveryDepth() {
        let vm = makeViewModel()
        vm.addBlock(.repeatBlock)
        vm.setRepeatCount(0, at: [0])
        #expect(vm.codeBlocks[0].repeatCount == 1)

        vm.addBlock(.functionBlock)
        vm.addChildBlock(.repeatBlock, at: [1])
        vm.setRepeatCount(99, at: [1, 0])
        #expect(vm.codeBlocks[1].children?[0].repeatCount == 99)

        vm.addChildBlock(.ifBlock, at: [1])
        vm.addChildBlock(.repeatBlock, at: [1, 1])
        vm.setRepeatCount(-3, at: [1, 1, 0])
        #expect(vm.codeBlocks[1].children?[1].children?[0].repeatCount == 1)
    }

    @Test("중첩 규칙 — function·동일 타입 금지, 증손자는 기본 동작 블럭만")
    func nestingRules() {
        let vm = makeViewModel()
        vm.addBlock(.repeatBlock)
        vm.addChildBlock(.functionBlock, at: [0])  // function 중첩 금지
        vm.addChildBlock(.repeatBlock, at: [0])    // 동일 타입 금지
        #expect(types(vm.codeBlocks[0].children) == [])

        vm.addChildBlock(.ifBlock, at: [0])         // 반복 → 만약에 → 반복까지는 허용
        vm.addChildBlock(.repeatBlock, at: [0, 0])
        vm.addChildBlock(.ifBlock, at: [0, 0, 0])   // 4단째 컨테이너는 금지
        vm.addChildBlock(.moveForward, at: [0, 0, 0])
        #expect(types(vm.block(at: [0, 0, 0])?.children) == [.moveForward])
        #expect(vm.allowedChildTypes(at: [0, 0, 0, 0]).isEmpty)  // 기본 동작 블럭은 컨테이너가 아님
    }

    @Test("함수는 하나만, 함수 몸통 안에는 부르기를 넣을 수 없음 (반복 안에는 가능)")
    func functionRules() {
        let vm = makeViewModel()
        vm.addBlock(.functionBlock)
        vm.addBlock(.functionBlock)                 // 두 번째 함수는 무시
        vm.insertBlock(.functionBlock, at: 0)       // 끌어다 놓기도 무시
        #expect(types(vm.codeBlocks) == [.functionBlock])
        #expect(vm.showsSingleFunctionNotice)       // 대신 안내 팝업
        vm.dismissSingleFunctionNotice()
        #expect(!vm.showsSingleFunctionNotice)

        vm.addChildBlock(.callFunction, at: [0])    // 자기 자신을 부르면 끝나지 않음
        vm.addChildBlock(.repeatBlock, at: [0])
        vm.addChildBlock(.callFunction, at: [0, 0]) // 함수 몸통 안의 반복 속에서도 금지
        #expect(types(vm.codeBlocks[0].children) == [.repeatBlock])
        #expect(types(vm.codeBlocks[0].children?[0].children) == [])

        vm.addBlock(.repeatBlock)
        vm.addChildBlock(.callFunction, at: [1])    // 함수 밖 반복 안은 허용
        #expect(types(vm.codeBlocks[1].children) == [.callFunction])
    }

    @Test("잘못된 경로는 아무 일도 하지 않음")
    func invalidPaths_areIgnored() {
        let vm = makeViewModel()
        vm.addBlock(.repeatBlock)
        vm.addChildBlock(.moveForward, at: [0])
        vm.addChildBlock(.turnLeft, at: [])
        vm.addChildBlock(.turnLeft, at: [3])
        vm.removeBlock(at: [])
        vm.removeBlock(at: [0, 5])
        vm.removeBlock(at: [0, 0, 0])
        vm.setRepeatCount(5, at: [0, 0])  // 반복 블럭이 아님
        #expect(vm.block(at: []) == nil)
        #expect(types(vm.codeBlocks) == [.repeatBlock])
        #expect(types(vm.codeBlocks[0].children) == [.moveForward])
        #expect(vm.codeBlocks[0].repeatCount == 2)
    }

    @Test("실행 중에는 중첩 블럭도 편집할 수 없음")
    func nestedEditingBlockedWhileRunning() {
        let vm = makeViewModel()
        vm.addBlock(.functionBlock)
        vm.addChildBlock(.repeatBlock, at: [0])
        vm.run()
        vm.addChildBlock(.moveForward, at: [0, 0])
        vm.setRepeatCount(7, at: [0, 0])
        vm.removeBlock(at: [0, 0])
        #expect(types(vm.codeBlocks[0].children) == [.repeatBlock])
        #expect(vm.codeBlocks[0].children?[0].repeatCount == 2)
        #expect(vm.codeBlocks[0].children?[0].children?.isEmpty == true)
    }

    @Test("실행 중에는 블럭을 편집할 수 없음")
    func editingBlockedWhileRunning() {
        let vm = makeViewModel()
        vm.addBlock(.moveForward)
        vm.run()  // 동기적으로 running 진입 (실제 실행 Task는 이후에 돎)
        vm.addBlock(.turnLeft)
        vm.removeBlock(at: [0])
        #expect(types(vm.codeBlocks) == [.moveForward])
    }

    @Test("실행 중에는 반복 횟수를 바꿀 수 없음")
    func repeatCountBlockedWhileRunning() {
        let vm = makeViewModel()
        vm.addBlock(.repeatBlock)
        let original = vm.codeBlocks[0].repeatCount
        vm.run()
        vm.setRepeatCount(5, at: [0])
        #expect(vm.codeBlocks[0].repeatCount == original)
    }

    // MARK: - 팔레트 제한 (B4)

    @Test("팔레트에 없는 블럭은 어떤 깊이에도 추가되지 않음")
    func blocksOutsidePalette_areRejected() {
        // 2챕터처럼 "만약에"가 없는 팔레트
        let vm = makeViewModel(palette: [.moveForward, .turnRight, .repeatBlock])
        vm.addBlock(.ifBlock)
        vm.insertBlock(.turnLeft, at: 0)
        #expect(vm.codeBlocks.isEmpty)

        vm.addBlock(.repeatBlock)
        vm.addChildBlock(.ifBlock, at: [0])        // 반복 안에 만약에 — 차단 (예전엔 3챕터 기법을 쓸 수 있었음)
        vm.addChildBlock(.moveForward, at: [0])    // 팔레트에 있는 블럭은 정상 추가
        #expect(types(vm.codeBlocks[0].children) == [.moveForward])
    }
}
