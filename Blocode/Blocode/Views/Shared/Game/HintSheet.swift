//
//  HintSheet.swift
//  Blocode
//
//  Created by 조준희 on 12/4/26.
//

import SwiftUI

// MARK: - HintSheet
/// 게임 화면 전구 버튼으로 여는 힌트 — 위: 말 힌트 / 아래: "길 보기"를 누르면 가장 짧은 길을 블럭 줄로 공개
/// 길은 기본 블럭만이라, 별 3개는 반복·함수로 직접 줄여야 함 (풀이를 통째로 주지 않으려는 의도)
struct HintSheet: View {

    let stage: Stage
    @Environment(\.dismiss) private var dismiss

    /// 길을 펼쳤는지 — 한 번 더 눌러야 보이게 해서 말 힌트만으로 먼저 생각해 보게 함
    @State private var showsRoute = false
    /// 찾은 길 (펼칠 때 한 번만 계산)
    @State private var route: [BlockType]?

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    tipsSection
                    routeSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 480)
        #endif
        .presentationDetents([.medium, .large])
    }

    // MARK: - 머리글

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.starGold.opacity(0.18))
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.starGold)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(stage.navCaption)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("힌트")
                    .font(.system(size: 22, weight: .bold))
            }
            Spacer()
            SheetCloseButton { dismiss() }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    // MARK: - 말 힌트

    private var tipsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(StageHint.tips(for: stage).enumerated()), id: \.offset) { _, tip in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lightbulb")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.starGold)
                        .padding(.top, 2)
                    Text(tip)
                        .font(.system(size: 15))
                        .foregroundStyle(.primary.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    // MARK: - 길 보기

    @ViewBuilder
    private var routeSection: some View {
        if showsRoute {
            VStack(alignment: .leading, spacing: 10) {
                Label("가장 짧은 길", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                if let route {
                    Text(routeNote(route.count))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(StageHint.runs(of: route).enumerated()), id: \.offset) { _, run in
                            routeRow(run.type, count: run.count)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    Text("이 맵은 길을 자동으로 찾기 어려워요. 위 힌트를 참고해 보세요.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            // 길 보기 — 크림색 3D 버튼 (홈 "챕터 둘러보기"와 같은 부품)
            HomeBrowseButton(title: "가장 짧은 길 보기") {
                route = StageHint.route(for: stage)
                withAnimation(.easeInOut(duration: 0.2)) { showsRoute = true }
            }
        }
    }

    /// 길 아래 안내 — 반복·함수가 있는 스테이지만 "줄여 보세요" (1장처럼 없으면 그대로 놓으면 됨)
    private func routeNote(_ count: Int) -> String {
        let palette = Set(stage.paletteBlocks)
        if palette.contains(.repeatBlock) || palette.contains(.functionBlock) {
            return "기본 블럭으로만 가면 \(count)블럭이에요. 반복이나 함수로 줄여서 별을 노려 보세요."
        }
        return "이 길대로 \(count)블럭을 놓으면 도착해요."
    }

    /// 길 한 줄 — 블럭 색 앞면 + 아이콘·이름 + 같은 동작이 이어지면 "×3"
    private func routeRow(_ type: BlockType, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: type.iconName)
                .font(.system(size: 13, weight: .semibold))
            Text(type.displayName)
                .font(.system(size: 14, weight: .semibold))
            if count > 1 {
                Text("×\(count)")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(type.blockColor)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count > 1 ? "\(type.displayName) \(count)번" : type.displayName)
    }
}
