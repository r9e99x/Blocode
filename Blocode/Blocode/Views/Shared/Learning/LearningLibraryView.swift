//
//  LearningLibraryView.swift
//  Blocode
//
//  Created by 조준희 on 11/12/26.
//

import SwiftUI

// MARK: - LearningLibraryView
/// 학습 보관함 — 블럭 개념 / 초급 / 중급 / 고급 카드를 탭으로 나눠 보여 주는 화면 (초·중·고급은 코딩·CS로 다시 묶임)
/// 아이폰은 뒤로가기가 있는 전체 화면, 아이패드·맥은 사이드바 옆 콘텐츠 패널로 쓰임(onBack이 nil)
struct LearningLibraryView: View {

    /// 뒤로가기 — nil이면 뒤로가기 버튼을 그리지 않음 (사이드바 셸에 들어갈 때)
    var onBack: (() -> Void)? = nil

    /// 보관함 화면 상태/로직 — 카드 목록·열림 여부·잠금 안내는 ViewModel이 담당 (MVVM)
    @State private var vm = LearningLibraryViewModel()
    @State private var category: LearningCategory = .block
    @State private var openedCard: LearningCard?
    @State private var lockInfo: LockInfo?

    private var sections: [LearningLibraryViewModel.Section] { vm.sections(in: category) }

    var body: some View {
        VStack(spacing: 0) {
            header
            categoryTabs
            if sections.isEmpty {
                emptyState
            } else {
                list
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        .lockInfoPopup($lockInfo)
        .sheet(item: $openedCard) { LearningCardSheet(card: $0) }
        .hideNavigationBar()
        // 이미 진행한 사용자의 수집을 채움 (화면을 열 때마다 한 번 — 가벼운 계산)
        .onAppear { vm.syncCollection() }
    }

    // MARK: - 머리글

    private var header: some View {
        HStack(spacing: 12) {
            if let onBack {
                Button {
                    SoundService.shared.play(.buttonTap)
                    onBack()
                } label: {
                    CardIconLabel(icon: "chevron.left", fontSize: 15, background: .cardBackground, shadowOpacity: 0.08, shadowY: 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("개념 카드 모음")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("library")
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .italic()
                    .foregroundStyle(.primary)
            }
            Spacer()
        }
        .frame(maxWidth: contentMaxWidth)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    // MARK: - 탭

    private var categoryTabs: some View {
        HStack(spacing: 8) {
            ForEach(LearningCategory.allCases) { item in
                let selected = item == category
                let progress = vm.progress(in: item)
                Button {
                    SoundService.shared.play(.buttonTap)
                    withAnimation(.easeInOut(duration: 0.15)) { category = item }
                } label: {
                    VStack(spacing: 2) {
                        Text(item.title)
                            .font(.system(size: 14, weight: .semibold))
                        Text("\(progress.unlocked)/\(progress.total)")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .opacity(0.7)
                    }
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(selected ? Color.slateButtonFace : Color.statCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.title), 카드 \(progress.total)장 중 \(progress.unlocked)장 모음")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .frame(maxWidth: contentMaxWidth)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    // MARK: - 목록

    /// 내용 최대 폭 — 아이패드·맥은 2열이라 넓게 (아이폰은 680)
    private var contentMaxWidth: CGFloat {
        #if os(macOS)
        1100
        #else
        isPadIdiom ? 1100 : 680  // 아이폰은 2열이어도 폭이 좁아 680 그대로
        #endif
    }

    private var list: some View {
        ScrollView {
            #if os(macOS)
            macColumns
                .frame(maxWidth: contentMaxWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            #else
            VStack(spacing: 10) {
                ForEach(sections) { section in
                    // 갈래(코딩·CS) 머리글 — 갈래가 없는 탭은 머리글 없이 카드만
                    if let topic = section.topic {
                        Text(topic.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, section.id == sections.first?.id ? 0 : 10)
                            .padding(.leading, 4)
                    }
                    // 아이폰·아이패드 — 카드를 2열로 (예전엔 한 줄 목록이라 아이패드는 양옆이 비고 아이폰은 길게 늘어졌음)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: isPadIdiom ? 12 : 10),
                                        GridItem(.flexible(), spacing: isPadIdiom ? 12 : 10)],
                              spacing: 10) {
                        ForEach(section.cards) { card in
                            cardRow(card)
                        }
                    }
                }
            }
            .frame(maxWidth: contentMaxWidth)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            #endif
        }
    }

    #if os(macOS)
    /// 맥 — 갈래가 둘(코딩·CS)인 초·중·고급은 왼쪽 코딩 / 오른쪽 CS 두 기둥, 블럭 개념은 카드를 2열로
    @ViewBuilder
    private var macColumns: some View {
        if sections.count > 1 {
            HStack(alignment: .top, spacing: 16) {
                ForEach(sections) { section in
                    VStack(spacing: 10) {
                        if let topic = section.topic {
                            Text(topic.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 4)
                        }
                        ForEach(section.cards) { card in
                            cardRow(card)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                      spacing: 10) {
                ForEach(sections.flatMap(\.cards)) { card in
                    cardRow(card)
                }
            }
        }
    }
    #endif

    /// 아이폰은 2열 칸이 좁아 카드 안을 세로로 쌓음 (아이패드·맥은 가로 한 줄 그대로)
    private var usesStackedCard: Bool {
        #if os(iOS)
        !isPadIdiom
        #else
        false
        #endif
    }

    /// 카드 아이콘 — 열린 카드는 금색 책, 잠긴 카드는 자물쇠
    private func cardIcon(_ unlocked: Bool) -> some View {
        Image(systemName: unlocked ? "book.closed.fill" : "lock.fill")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(unlocked ? Color.starGold : Color.secondary)
    }

    /// 카드 제목 + 요약(잠긴 카드는 "???" + 해금 조건)
    private func cardTexts(_ card: LearningCard, unlocked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(unlocked ? card.title : "???")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.primary)
            Text(unlocked ? card.summary : vm.unlockHint(for: card))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
    }

    private func cardRow(_ card: LearningCard) -> some View {
        let unlocked = vm.isUnlocked(card)
        return Button {
            if unlocked {
                SoundService.shared.play(.buttonTap)
                openedCard = card
            } else {
                // 잠긴 카드: 잠금 사운드 + 해금 조건 팝업 (강조 색은 그 블럭이 처음 나오는 챕터 색)
                $lockInfo.present(vm.lockHint(for: card))
            }
        } label: {
            Group {
                if usesStackedCard {
                    // 아이폰 2열 — 칸이 좁아 아이콘 위, 제목·요약 아래로 쌓음 (칸마다 높이를 맞춤)
                    VStack(alignment: .leading, spacing: 8) {
                        cardIcon(unlocked)
                        cardTexts(card, unlocked: unlocked)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 80, alignment: .topLeading)  // 요약이 한 줄인 카드도 두 줄 카드와 높이가 비슷하게
                } else {
                    HStack(spacing: 12) {
                        cardIcon(unlocked)
                            .frame(width: 28)
                        cardTexts(card, unlocked: unlocked)
                        Spacer(minLength: 0)
                        if unlocked {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.statCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
            .opacity(unlocked ? 1 : 0.55)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(unlocked ? "\(card.title), \(card.summary)" : "잠긴 카드, \(vm.unlockHint(for: card))")
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "book.closed")
                .font(.system(size: 32))
                .foregroundStyle(.secondary)
            Text("카드를 준비하고 있어요")
                .font(.system(size: 15, weight: .semibold))
            Text("조금만 기다려 주세요.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - LearningCardSheet
/// 카드 한 장의 자세한 내용 — 색 아이콘 머리글, 요약·설명, 강조 띠 팁, 예시
/// 블럭 예시가 있는 카드는 "블럭으로 보면"(읽기 전용 블럭 줄)과 "코드로 보면"을 함께 — 폭이 넓으면(아이패드·맥) 좌우, 좁으면(아이폰) 위아래
/// (예전엔 설명 아래에 코드 상자 하나만 있었음)
struct LearningCardSheet: View {

    let card: LearningCard
    /// 고른 코드 언어 — "코드로 보기"와 공유 (저장은 ViewModel이 담당)
    @State private var codeLanguage = CodeLanguageViewModel()
    /// 시트 안쪽 폭 — 블럭·코드 두 칸을 나란히 놓을지 정함
    @State private var contentWidth: CGFloat = 0
    @Environment(\.dismiss) private var dismiss

    /// 이 폭 이상이면 블럭·코드 두 칸을 좌우로 — 아이패드 시트(안쪽 약 540)·맥은 좌우, 아이폰(약 400)은 위아래
    private static let sideBySideWidth: CGFloat = 500

    /// 블럭 개념 카드면 그 블럭 — 머리글 아이콘·색에 씀
    private var block: BlockType? {
        if case .block(let type) = card.unlock { return type }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(card.summary)
                            .font(.system(size: 17, weight: .bold))
                        Text(card.body)
                            .font(.system(size: 15))
                            .lineSpacing(4)
                            .foregroundStyle(.primary.opacity(0.85))
                    }

                    if let tip = card.tip { tipView(tip) }

                    if let example = card.example { exampleSection(example) }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        #if os(macOS)
        // 블럭·코드 두 칸이 나란히 들어가는 폭 (예전 480 × 460)
        .frame(minWidth: 720, minHeight: 520)
        #endif
        // 아이패드는 처음부터 크게(가로·세로 모두) — 블럭·코드 두 칸이 반쯤 가려지지 않게, 아이폰은 반 높이로 열고 끌어 올림
        .presentationDetents(isPadIdiom ? [.large] : [.medium, .large])
    }

    // MARK: - 머리글

    /// 색 아이콘 칩 + 분류·제목 + 닫기 — 블럭 카드는 그 블럭의 색·아이콘, 나머지는 목록과 같은 금색 책
    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(block?.blockColor ?? Color.starGold.opacity(0.18))
                Image(systemName: block?.iconName ?? "book.closed.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(block == nil ? Color.starGold : Color.white)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.categoryLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(card.title)
                    .font(.system(size: 22, weight: .bold))
            }
            Spacer()
            SheetCloseButton { dismiss() }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    // MARK: - 팁

    /// 팁 — 왼쪽 금색 강조 띠 + 전구
    private func tipView(_ tip: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lightbulb.fill")
                .foregroundStyle(Color.starGold)
            Text(tip)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.statCardBackground)
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.starGold).frame(width: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - 예시

    /// 블럭 예시면 블럭·코드 두 칸, 텍스트 예시면 코드 칸만
    @ViewBuilder
    private func exampleSection(_ example: LearningCard.Example) -> some View {
        switch example {
        case .blocks(let blocks):
            if contentWidth >= Self.sideBySideWidth {
                HStack(alignment: .top, spacing: 16) {
                    blockColumn(blocks)
                        .frame(width: min(280, contentWidth * 0.4))
                    codeColumn(reachesEdges: false)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    blockColumn(blocks)
                    codeColumn(reachesEdges: true)
                }
            }
        case .text:
            codeColumn(reachesEdges: true)
        }
    }

    /// "블럭으로 보면" — 읽기 전용 블럭 줄
    private func blockColumn(_ blocks: [Block]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("블럭으로 보면", icon: "square.stack.3d.up.fill")
            ReadOnlyBlockList(blocks: blocks)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    /// "코드로 보면" — 언어 칩 + 코드 상자 (고른 언어는 "코드로 보기"와 공유)
    /// reachesEdges: 칩 줄을 시트 가장자리까지 늘릴지 — 좌우 배치에선 왼쪽 블럭 칸을 덮지 않게 끔
    private func codeColumn(reachesEdges: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("코드로 보면", icon: "chevron.left.forwardslash.chevron.right")
            CodeLanguageChips(selection: $codeLanguage.language)
                // 위아래 배치: 칩 줄을 시트 가장자리까지 넓혀 스크롤 / 좌우 배치: 칸 안에 그대로 (넓혔다 잘라 내면 첫 칩이 잘려 보였음)
                .padding(.horizontal, reachesEdges ? -20 : 0)
            ScrollView(.horizontal, showsIndicators: false) {
                Text(card.exampleCode(in: codeLanguage.language) ?? "")
                    .font(.system(size: 13, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.tertiaryBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    /// 예시 칸 제목 — 작은 아이콘 + 글자
    private func sectionTitle(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.secondary)
    }
}

#Preview {
    LearningLibraryView()
}
