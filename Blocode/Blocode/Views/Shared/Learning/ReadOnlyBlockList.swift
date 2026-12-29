//
//  ReadOnlyBlockList.swift
//  Blocode
//
//  Created by 조준희 on 12/3/26.
//

import SwiftUI

// MARK: - ReadOnlyBlockList
/// 개념 카드의 "블럭으로 보면" — 게임 코드 칸과 같은 색·아이콘의 블럭 줄을 읽기 전용으로 보여 줌
/// (게임의 BlockRowView는 끌기·삭제·스테퍼가 묶여 있어 그대로 쓸 수 없음)
/// 컨테이너(반복·만약에·함수)는 안쪽 블럭을 들여 쓰고 왼쪽에 블럭 색 세로줄을 그음
struct ReadOnlyBlockList: View {

    let blocks: [Block]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(blocks) { block in
                row(block)
            }
        }
    }

    /// 블럭 한 줄 + (컨테이너면) 안쪽 블럭들
    private func row(_ block: Block) -> AnyView {
        // 안쪽 블럭이 다시 row를 부르는 재귀라 타입을 지움
        AnyView(
            VStack(alignment: .leading, spacing: 6) {
                label(block)
                if let children = block.children {
                    HStack(alignment: .top, spacing: 10) {
                        // 컨테이너 범위 — 블럭 색 세로줄
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(block.type.blockColor.opacity(0.5))
                            .frame(width: 3)
                        VStack(alignment: .leading, spacing: 6) {
                            if children.isEmpty {
                                Text("비어 있음")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(children) { child in
                                row(child)
                            }
                        }
                    }
                    .padding(.leading, 12)
                }
            }
        )
    }

    /// 블럭 앞면 — 아이콘 + 이름, 반복은 횟수, 만약에는 조건을 오른쪽에
    private func label(_ block: Block) -> some View {
        HStack(spacing: 8) {
            Image(systemName: block.type.iconName)
                .font(.system(size: 13, weight: .semibold))
            Text(block.type.displayName)
                .font(.system(size: 14, weight: .semibold))
            if let count = block.repeatCount {
                Text("\(count)×")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .opacity(0.9)
            }
            if let condition = block.ifCondition {
                Text(condition.displayName)
                    .font(.system(size: 12, weight: .medium))
                    .opacity(0.9)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(block.type.blockColor)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SpokenText.block(block))
    }
}

// MARK: - Preview
#Preview {
    ReadOnlyBlockList(blocks: [
        Block(type: .functionBlock, children: [Block(type: .moveForward), Block(type: .turnRight)]),
        Block(type: .repeatBlock, repeatCount: 3, children: [
            Block(type: .callFunction),
            Block(type: .ifBlock, children: [Block(type: .turnLeft)], ifCondition: .pathBlocked)
        ])
    ])
    .padding()
}
