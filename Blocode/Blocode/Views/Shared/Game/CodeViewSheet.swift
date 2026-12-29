//
//  CodeViewSheet.swift
//  Blocode
//
//  Created by 조준희 on 11/12/26.
//

import SwiftUI

// MARK: - CodeViewSheet
/// "코드로 보기" — 지금 쌓은 블럭을 선택한 언어의 텍스트 코드로 보여 주는 시트
/// 언어는 위쪽 칩으로 바꾸고, 마지막에 고른 언어를 기억함 (SettingsService.codeLanguage)
/// 챕터 화면의 "내 풀이 보기"도 이 시트를 씀 — 제목·부제를 바꾸고, 블럭 모양과 코드를 위쪽 전환으로 오감
struct CodeViewSheet: View {

    let blocks: [Block]
    var title = "코드로 보기"
    var subtitle: String? = nil   // 예: "STAGE 4-1 · 첫 함수 · 8블럭"
    var showsBlocks = false       // true면 "블럭 / 코드" 전환을 보여 주고 블럭 모양부터 보여 줌

    /// 블럭 모양을 보는 중인지 (showsBlocks일 때만 의미 있음)
    @State private var showingBlocks = true
    /// 고른 코드 언어 — 저장과 코드 변환은 ViewModel이 담당 (개념 카드 상세와 같은 언어를 공유)
    @State private var codeLanguage = CodeLanguageViewModel()
    @Environment(\.dismiss) private var dismiss

    /// 복사 직후 버튼 문구를 잠깐 바꾸기 위한 표시
    @State private var copied = false

    private var code: String { codeLanguage.code(for: blocks) }

    var body: some View {
        VStack(spacing: 0) {
            header

            if showsBlocks {
                Picker("보기", selection: $showingBlocks) {
                    Text("블럭").tag(true)
                    Text("코드").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }

            if showsBlocks && showingBlocks {
                // 블럭 모양 — 개념 카드와 같은 읽기 전용 블럭 줄
                ScrollView {
                    ReadOnlyBlockList(blocks: blocks)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            } else {
                codeArea
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 420)
        #endif
        .presentationDetents([.medium, .large])  // iOS: 반 높이로 열리고 끌어 올리면 전체
    }

    /// 언어 칩 + 코드 상자 + 아래 설명
    @ViewBuilder
    private var codeArea: some View {
            languagePicker
                .padding(.top, 4)

            // 긴 줄(예: Java의 main 선언)이 줄바꿈되면 들여쓰기가 흐트러지므로 가로 스크롤로 보여 줌
            // (두 방향을 한 ScrollView로 합치면 짧은 코드가 세로 가운데로 가서, 세로 안에 가로를 겹쳐 맨 위부터 보이게 함)
            ScrollView(.vertical) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: true)
                        .padding(16)
                }
            }
            .background(Color.tertiaryBackground)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 20)
            .padding(.top, 12)

            Text("블럭을 프로그램으로 옮기면 이렇게 보여요. move_forward() 같은 명령은 캐릭터를 움직이고, step1… 같은 보조 함수는 함수 블럭이에요.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
    }

    // MARK: - 헤더

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                copyToClipboard(code)
                SoundService.shared.play(.buttonTap)
                copied = true
            } label: {
                Label(copied ? "복사됨" : "복사", systemImage: copied ? "checkmark" : "doc.on.doc")
                    // 체크 그림 때문에 VoiceOver가 "선택됨"을 덧붙이지 않게
                    .accessibilityRemoveTraits(.isSelected)
                    .font(.system(size: 13, weight: .semibold))
            }
            // "복사됨" 표시를 1.5초 뒤 되돌림 — 시트가 닫히면 기다리던 작업도 자동으로 취소됨
            .task(id: copied) {
                guard copied, (try? await Task.sleep(for: .seconds(1.5))) != nil else { return }
                copied = false
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(.trailing, 10)

            SheetCloseButton { dismiss() }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 8)
    }

    // MARK: - 언어 선택

    private var languagePicker: some View {
        CodeLanguageChips(selection: $codeLanguage.language)
    }

    /// 클립보드에 복사 (iOS·맥 공용)
    private func copyToClipboard(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

#Preview {
    CodeViewSheet(blocks: [
        Block(type: .repeatBlock, repeatCount: 3, children: [Block(type: .moveForward), Block(type: .turnRight)]),
        Block(type: .ifBlock, children: [Block(type: .turnLeft)], ifCondition: .pathBlocked)
    ])
}

// MARK: - CodeLanguageChips
/// 코드 언어를 고르는 칩 한 줄 — "코드로 보기"와 학습 카드 상세가 함께 씀 (고른 언어는 설정에 저장됨)
struct CodeLanguageChips: View {

    @Binding var selection: CodeLanguage

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CodeLanguage.allCases) { language in
                    let selected = language == selection
                    Button {
                        SoundService.shared.play(.buttonTap)
                        selection = language
                    } label: {
                        Text(language.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? Color.slateButtonFace : Color.statCardBackground)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
    }
}
