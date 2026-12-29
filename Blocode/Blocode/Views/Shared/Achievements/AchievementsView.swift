//
//  AchievementsView.swift
//  Blocode
//
//  Created by 조준희 on 12/4/26.
//

import SwiftUI

// MARK: - AchievementsView
/// 업적 화면 — 배지 15개 격자, 얻은 배지는 색과 얻은 날짜 / 못 얻은 배지는 회색과 진행 막대
/// 홈의 별·연속 요약과 설정의 요약 카드를 누르면 시트로 열림 (아이폰·아이패드·맥 공용)
struct AchievementsView: View {

    @State private var vm = AchievementsViewModel()
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 12)]

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(vm.statuses) { status in
                        badgeCard(status)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        .onAppear { vm.refresh() }
        #if os(macOS)
        .frame(minWidth: 600, minHeight: 600)
        #endif
    }

    // MARK: - 머리글

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.starGold.opacity(0.18))
                Image(systemName: "rosette")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.starGold)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(vm.unlockedCount) / \(vm.statuses.count)개 획득")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("업적")
                    .font(.system(size: 22, weight: .bold))
            }
            Spacer()
            SheetCloseButton { dismiss() }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    // MARK: - 배지 카드

    private func badgeCard(_ status: AchievementStatus) -> some View {
        let achievement = status.achievement
        let color = Self.color(of: achievement)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Circle().fill(status.isUnlocked ? color : Color.primary.opacity(0.08))
                Image(systemName: achievement.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(status.isUnlocked ? Color.white : Color.secondary)
            }
            .frame(width: 42, height: 42)
            .accessibilityHidden(true)  // 장식 — 이름·획득 여부는 아래 글자가 알려 줌

            Text(achievement.title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(status.isUnlocked ? .primary : .secondary)
            Text(achievement.detail)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)

            if let date = status.unlockedAt {
                Label(date.formatted(.dateTime.month().day().locale(Locale(identifier: "ko_KR"))) + " 획득",
                      systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(color)
            } else {
                // 진행 막대 + "120/150"
                HStack(spacing: 8) {
                    ProgressView(value: Double(status.current), total: Double(max(status.goal, 1)))
                        .tint(color)
                    Text("\(status.current)/\(status.goal)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("아직 못 얻음, \(status.goal) 중 \(status.current)")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(status.isUnlocked ? color.opacity(0.5) : Color.clear, lineWidth: 1.5)
        )
        .accessibilityElement(children: .combine)  // VoiceOver — 배지 한 장을 한 번에 읽음
    }

    /// 배지 갈래별 색 — 홈 요약과 같은 별 금색·불꽃 주황·인장 민트, 함수는 함수 블럭 색
    private static func color(of achievement: Achievement) -> Color {
        switch achievement {
        case .stars50, .stars150, .stars312, .dailyFirst, .daily7, .perfectionist: .starGold
        case .streak3, .streak7, .streak30: .statFlameOrange
        case .chapters1, .chapters5, .chapters15: .statSealMint
        case .functionMaster: BlockType.functionBlock.blockColor
        case .firstMap: .decorLavender
        case .firstClear: .accentMint
        }
    }
}

// MARK: - 업적 화면 열기
/// 누르면 업적 시트를 여는 모양 — 홈 요약·설정 요약 카드에 붙임 (보이는 모양은 그대로)
private struct OpensAchievements: ViewModifier {
    @State private var showsAchievements = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onTapGesture {
                SoundService.shared.play(.buttonTap)
                showsAchievements = true
            }
            // VoiceOver — 안의 숫자들을 한 버튼으로 묶어 읽음
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("업적 보기")
            .sheet(isPresented: $showsAchievements) { AchievementsView() }
    }
}

extension View {
    /// 누르면 업적 화면 시트
    func opensAchievements() -> some View {
        modifier(OpensAchievements())
    }
}
