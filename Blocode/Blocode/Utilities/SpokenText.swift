//
//  SpokenText.swift
//  Blocode
//
//  Created by 조준희 on 12/29/26.
//

import Foundation

// MARK: - SpokenText
/// VoiceOver가 읽는 문장 — 그림이나 색으로만 보이던 것(별, 실행 중 테두리, 블럭 설정)을 말로 바꿈
/// 여러 화면이 같은 말로 읽도록 한 곳에 모음
enum SpokenText {

    /// 별 개수 — "별 3개 중 2개"
    static func stars(_ earned: Int, of total: Int = 3) -> String {
        "별 \(total)개 중 \(earned)개"
    }

    /// 블럭 줄의 실행 상태 — 아무 일도 없으면 빈 글자(읽지 않음)
    static func blockState(isActive: Bool, isFailed: Bool) -> String {
        isActive ? "실행 중" : isFailed ? "여기서 실패" : ""
    }

    /// 블럭 이름 + 설정값 — "반복 3번", "만약에 앞이 막혀있으면", 나머지는 이름만
    static func block(_ block: Block) -> String {
        if let count = block.repeatCount { return "\(block.type.displayName) \(count)번" }
        if let condition = block.ifCondition { return "\(block.type.displayName) \(condition.displayName)" }
        return block.type.displayName
    }
}
