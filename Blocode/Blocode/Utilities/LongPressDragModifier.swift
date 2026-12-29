//
//  LongPressDragModifier.swift
//  Blocode
//
//  Created by 조준희 on 11/21/26.
//

import SwiftUI
#if os(iOS)
import UIKit.UIGestureRecognizerSubclass  // 인식기 서브클래스에서 state를 바꾸려면 필요
#endif

// MARK: - LongPressDragModifier
/// 0.38초 길게 누른 뒤 끌기 시작하는 제스처 — 코드 리스트의 블럭 순서 변경과 팔레트 카드가 함께 씀
/// 눌림·끌기 상태는 화면이 모양(축소·흐림)에 쓰므로 바인딩으로 받음
private struct LongPressDragModifier: ViewModifier {

    @Binding var isPressed: Bool     // 누르고 있는 동안 true (끌기가 시작되면 false)
    @Binding var isDragging: Bool    // 끌기 중
    let isEnabled: Bool              // false면 끌기를 시작하지 않음 (탭은 그대로 전달)
    let onTap: (() -> Void)?         // 끌기 없이 손을 뗐을 때 — nil이면 아무 일도 없음
    let onStart: (CGPoint) -> Void   // 끌기 시작 (글로벌 좌표)
    let onChange: (CGPoint) -> Void  // 끌기 중 위치
    let onEnd: (CGPoint) -> Void     // 끌기 끝

    #if os(iOS)
    /// 아이폰·아이패드 — 길게 누르기 전에 손가락이 움직이면 끌기를 포기하고 스크롤에 넘김 (LongPressDragRecognizer)
    /// (예전 코드 리스트는 아래 맥 방식을 같이 써서, 블럭 위에서 스크롤하면 스크롤은 막히고 블럭 순서가 바뀌었음)
    func body(content: Content) -> some View {
        content.gesture(LongPressDragGesture(
            isEnabled: isEnabled,
            onPressChanged: { pressed in isPressed = pressed },
            onTap: { onTap?() },
            onDragBegan: { point in
                withAnimation { isDragging = true; isPressed = false }
                onStart(point)
            },
            onDragChanged: onChange,
            onDragEnded: { point in
                onEnd(point)
                withAnimation { isDragging = false }
            }
        ))
    }
    #else
    /// 길게 누르기 감지 — 0.38초 기다렸다가 끌기 모드로 바꾸는 작업, 그 전에 손을 떼면 취소함
    /// (타이머·런루프 대신 Task — 메인 액터 작업은 맥에서 마우스를 누르고 있는 동안에도 돌아서 런루프 모드를 따로 챙길 필요가 없음)
    @State private var pressTask: Task<Void, Never>?

    /// 맥 — 스크롤은 휠·트랙패드가 따로 맡아서 끌기와 겹치지 않음
    func body(content: Content) -> some View {
        content.gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { value in
                    if isDragging {
                        onChange(value.location)
                    } else if pressTask == nil && isEnabled {
                        // 처음 누름 — 눌린 모양을 보여 주고 0.38초 뒤 끌기 모드로
                        withAnimation { isPressed = true }
                        let startLocation = value.location
                        pressTask = Task {
                            // 기다리는 중에 손을 떼면 onEnded가 취소 → 끌기를 시작하지 않음
                            guard (try? await Task.sleep(for: .seconds(0.38))) != nil else { return }
                            withAnimation { isDragging = true; isPressed = false }
                            onStart(startLocation)
                        }
                    }
                }
                .onEnded { value in
                    pressTask?.cancel()
                    pressTask = nil
                    if isDragging {
                        onEnd(value.location)
                    } else {
                        onTap?()
                    }
                    withAnimation { isDragging = false; isPressed = false }
                }
        )
    }
    #endif
}

#if os(iOS)
// MARK: - LongPressDragRecognizer
/// 터치 인식기 — 눌림 표시, 탭, 0.38초 길게 눌러 끌기를 한곳에서 처리
/// SwiftUI 제스처로는 함께 만족시키지 못함 (LongPressGesture는 스크롤을 막고, Button과 인식기를 섞으면 연속 탭이 빠짐)
private final class LongPressDragRecognizer: UIGestureRecognizer {
    var isDragEnabled = true
    var onPressChanged: (Bool) -> Void = { _ in }
    var onTap: () -> Void = {}

    private var startPoint: CGPoint = .zero

    /// 길게 누르기 대기 — 0.38초 뒤 끌기를 시작하고, 손을 떼거나 인식이 끝나면 취소
    /// (예전 perform(#selector:afterDelay:)·cancelPreviousPerformRequests 대신 Swift 동시성 작업으로 처리 — 인식기와 같이 메인에서 돔)
    private var dragTimer: Task<Void, Never>?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        // 두 번째 손가락은 무시
        guard numberOfTouches == 1, let touch = touches.first else {
            touches.forEach { ignore($0, for: event) }
            return
        }
        startPoint = touch.location(in: nil)
        onPressChanged(true)
        guard isDragEnabled else { return }
        dragTimer = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(0.38))) != nil else { return }  // 취소되면 끌기를 시작하지 않음
            self?.beginDrag()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .possible else {
            state = .changed
            return
        }
        // 길게 누르기 전에 움직이면 실패 처리 — ScrollView가 스크롤을 이어받음
        guard let point = touches.first?.location(in: nil) else { return }
        if hypot(point.x - startPoint.x, point.y - startPoint.y) > 10 { state = .failed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible {
            onTap()
            state = .failed
        } else {
            state = .ended
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = state == .possible ? .failed : .cancelled
    }

    /// 인식이 끝날 때마다 UIKit이 호출 — 대기 중인 드래그 시작을 취소하고 눌림 표시를 해제
    override func reset() {
        dragTimer?.cancel()
        dragTimer = nil
        onPressChanged(false)
    }

    private func beginDrag() {
        if state == .possible { state = .began }
    }
}

// MARK: - LongPressDragGesture
/// LongPressDragRecognizer를 SwiftUI에 연결 — 좌표는 글로벌 기준으로 전달
private struct LongPressDragGesture: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onPressChanged: (Bool) -> Void
    let onTap: () -> Void
    let onDragBegan: (CGPoint) -> Void
    let onDragChanged: (CGPoint) -> Void
    let onDragEnded: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> LongPressDragRecognizer {
        LongPressDragRecognizer()
    }

    func updateUIGestureRecognizer(_ recognizer: LongPressDragRecognizer, context: Context) {
        recognizer.isDragEnabled = isEnabled
        recognizer.onPressChanged = onPressChanged
        recognizer.onTap = onTap
    }

    func handleUIGestureRecognizerAction(_ recognizer: LongPressDragRecognizer, context: Context) {
        let point = context.converter.location(in: .global)
        switch recognizer.state {
        case .began: onDragBegan(point)
        case .changed: onDragChanged(point)
        case .ended: onDragEnded(point)
        case .cancelled: onDragEnded(.zero)  // (0,0)은 코드 영역 밖이라 아무것도 바꾸지 않고 드래그만 취소됨
        default: break
        }
    }
}
#endif

extension View {
    /// 길게 누른 뒤 끌기 — 사용법은 LongPressDragModifier 설명 참고
    func longPressDrag(isPressed: Binding<Bool>, isDragging: Binding<Bool>, isEnabled: Bool,
                       onTap: (() -> Void)? = nil,
                       onStart: @escaping (CGPoint) -> Void,
                       onChange: @escaping (CGPoint) -> Void,
                       onEnd: @escaping (CGPoint) -> Void) -> some View {
        modifier(LongPressDragModifier(isPressed: isPressed, isDragging: isDragging, isEnabled: isEnabled,
                                       onTap: onTap, onStart: onStart, onChange: onChange, onEnd: onEnd))
    }
}
