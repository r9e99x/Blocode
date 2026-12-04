//
//  MySolutionButton.swift
//  Blocode
//
//  Created by 조준희 on 12/3/26.
//

import SwiftUI

// MARK: - MySolutionButton
/// 챕터 화면 시작 버튼 옆 "내 풀이 보기" 정사각 3D 버튼 — 늘 보이고, 아직 풀이가 없으면 흐린(비활성) 모양
/// 풀이가 있으면 블럭 모양과 다섯 언어 코드로 보여 주는 시트, 없으면 화면의 안내 팝업 (아이폰 챕터 시트·아이패드 챕터·맥 인스펙터 공용)
struct MySolutionButton: View {

    let solution: BestSolution?
    let stageLabel: String   // 예: "4-1"
    let stageName: String
    var height: CGFloat = 52  // 옆 시작 버튼과 같은 높이
    /// 풀이가 없을 때 띄울 안내 팝업 — 챕터 화면이 이미 가진 해금 조건 팝업 자리를 함께 씀
    @Binding var notice: LockInfo?
    let accentColor: Color   // 팝업 강조 색 (챕터 색)

    @State private var showsSheet = false

    // 크림색 3D 버튼 색 — 홈 "챕터 둘러보기" 버튼과 같은 값
    private static let face = Color.dynamic(light: (252/255, 249/255, 238/255), dark: (0.22, 0.23, 0.27))
    private static let bottomBack = Color.dynamic(light: (196/255, 192/255, 181/255), dark: (0.13, 0.14, 0.17))

    var body: some View {
        PressableButton {
            if solution != nil {
                SoundService.shared.play(.buttonTap)
                showsSheet = true
            } else {
                SoundService.shared.play(.lockButton)
                withAnimation(.easeInOut(duration: 0.2)) {
                    notice = LockInfo(title: "아직 풀이가 없어요",
                                      message: "이 스테이지를 클리어하면\n가장 좋은 풀이가 여기에 저장돼요",
                                      accentColor: accentColor)
                }
            }
        } label: { isPressed in
                SolidThreeDButton(height: height, cornerRadius: height * 16 / 52,
                                  face: Self.face, topBack: Self.face, bottomBack: Self.bottomBack,
                                  pressedOverlayOpacity: 0.06, isPressed: isPressed) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .frame(width: height + 8)
        }
        .opacity(solution == nil ? 0.45 : 1)  // 풀이가 없으면 흐리게 — 누르면 안내 팝업
        .accessibilityLabel(solution == nil ? "내 풀이 보기, 아직 풀이 없음" : "내 풀이 보기")
        #if os(macOS)
        .help(solution == nil ? "아직 풀이가 없어요" : "내 풀이 보기")
        #endif
        .sheet(isPresented: $showsSheet) {
            if let solution {
                CodeViewSheet(blocks: solution.blocks, title: "내 풀이",
                              subtitle: "STAGE \(stageLabel) · \(stageName) · \(solution.blockCount)블럭 · 별 \(solution.stars)개",
                              showsBlocks: true)
            }
        }
    }
}
