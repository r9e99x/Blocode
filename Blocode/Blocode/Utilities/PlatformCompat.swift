//
//  PlatformCompat.swift
//  Blocode
//
//  Created by 조준희 on 7/2/26.
//

import SwiftUI

// MARK: - 레이아웃 브레이크포인트
/// 화면 폭 기준 레이아웃 분기점
/// - 아이폰(최대 ~440pt): 컴팩트(기존 세로 스택) 레이아웃
/// - 아이패드 세로(744pt~)/가로·맥 윈도우: 와이드(분할) 레이아웃
/// - 아이패드 Split View로 좁아지면 자동으로 컴팩트 레이아웃 폴백
enum LayoutBreakpoint {
    /// 와이드(분할) 레이아웃 적용 최소 폭
    static let wide: CGFloat = 700
}

// MARK: - 아이패드 판별
/// 화면 폭이 아니라 "진짜 아이패드 기기인지"를 런타임에 판별
/// (와이드 폭 기준만으로는 아이폰 가로모드도 같이 걸려서, 아이패드 전용 셸을
///  아이폰과 확실히 구분하려면 이 idiom 체크가 필요함)
/// iOS: UIDevice.userInterfaceIdiom으로 판별 / macOS: 해당 개념이 없으므로 항상 false
var isPadIdiom: Bool {
    #if os(iOS)
    UIDevice.current.userInterfaceIdiom == .pad
    #else
    false
    #endif
}

// MARK: - 떠 있는 화면 닫기
/// 떠 있는 시트·전체 화면·알림창을 모두 닫음 — 알림이나 위젯으로 이동할 때 새 화면이 그 뒤에 가려지지 않게
/// 시트를 여는 상태값은 화면마다 따로 있어서, 하나씩 닫는 대신 창의 맨 아래 화면에서 한 번에 닫음 (SwiftUI가 각 상태값도 닫힘으로 맞춰 줌)
/// 다 닫힌 뒤에 끝남 — 닫으면서 탭과 스택까지 바꾸면 새 화면이 하얗게 비어 버려서(iOS 26), 옮기는 쪽이 기다렸다가 옮김
func dismissPresentedScreens() async {
    #if os(iOS)
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
        for window in scene.windows {
            // 떠 있는 게 없을 때 부르면 완료 신호가 오지 않을 수 있어 먼저 확인
            guard let root = window.rootViewController, root.presentedViewController != nil else { continue }
            await withCheckedContinuation { closed in
                root.dismiss(animated: false) { closed.resume() }
            }
        }
    }
    #endif
}

// MARK: - 플랫폼 호환 View 헬퍼
// iOS 전용 API를 macOS에서도 컴파일되도록 감싸는 얇은 래퍼 모음
// (iOS 동작은 기존과 동일하게 유지하고, macOS에서는 대체 동작 또는 no-op 적용)

extension View {

    /// 내비게이션 바 숨김
    /// iOS: 기존과 동일하게 내비게이션 바를 숨김 / macOS: 해당 개념이 없으므로 no-op
    @ViewBuilder
    func hideNavigationBar() -> some View {
        #if os(iOS)
        self.toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    /// 전체 화면 모달 표시
    /// iOS: fullScreenCover 그대로 사용 / macOS: fullScreenCover 미지원이라 sheet로 대체
    @ViewBuilder
    func fullScreenCoverCompat<CoverContent: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> CoverContent
    ) -> some View {
        #if os(iOS)
        self.fullScreenCover(isPresented: isPresented, content: content)
        #else
        self.sheet(isPresented: isPresented, content: content)
        #endif
    }

    /// 설정 화면 띄우기 — 아이폰은 아래에서 올라오는 시트, 아이패드는 전체 화면, 맥은 시트
    @ViewBuilder
    func settingsCover<CoverContent: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> CoverContent
    ) -> some View {
        #if os(iOS)
        if isPadIdiom {
            self.fullScreenCover(isPresented: isPresented, content: content)
        } else {
            self.sheet(isPresented: isPresented, content: content)
        }
        #else
        self.sheet(isPresented: isPresented, content: content)
        #endif
    }

    /// 전체 화면 모달 표시 (값 기반) — 값이 생기면 그 값으로 열리고, nil이 되면 닫힘
    /// (Bool 바인딩을 따로 만들어 값과 맞추지 않아도 되는 SwiftUI 표준 방식)
    @ViewBuilder
    func fullScreenCoverCompat<Item: Identifiable, CoverContent: View>(
        item: Binding<Item?>,
        @ViewBuilder content: @escaping (Item) -> CoverContent
    ) -> some View {
        #if os(iOS)
        self.fullScreenCover(item: item, content: content)
        #else
        self.sheet(item: item, content: content)
        #endif
    }
}
