//
//  ClearOverlayView.swift
//  Blocode
//
//  Created by 조준희 on 5/10/26.
//

import SwiftUI

// MARK: - ClearOverlayView
/// 스테이지 클리어 시 전체 화면으로 표시되는 결과 오버레이
/// 별 3개: 특별 레이아웃 (컨페티 + "beautiful solution.") / 별 1~2개: 일반 레이아웃
struct ClearOverlayView: View {

    let stars: Int               // 획득한 별 수 (1~3)
    let elapsedTime: TimeInterval // 클리어까지 걸린 시간 (초)
    let attemptCount: Int        // 도전 횟수
    let blockCount: Int          // 사용한 블럭 수
    let stageLabel: String       // 스테이지 레이블 (예: "1-5")
    let stageName: String        // 스테이지 이름 (예: "지그재그")
    let threeStarCut: Int        // 별 3개 기준 블럭 수
    let isLastStage: Bool        // 챕터 마지막 스테이지 여부 (다음 버튼 레이블 결정)
    var heading: String? = nil   // "STAGE 1-5" 자리에 쓸 제목 (사용자 맵은 "MY MAP") — nil이면 스테이지 레이블 사용
    var lastStageButtonTitle = "챕터 목록으로"  // 마지막 스테이지에서 주 버튼 글자
    var finishButtonTitle = "마무리"  // 마지막 스테이지를 별 1~2개로 깼을 때 오른쪽 버튼 글자
    var itemHint: String? = nil  // 보석을 다 못 모아서 별 3개를 놓쳤을 때 안내 문구 (nil이면 표시 안 함, 기존 호출부는 무수정으로 컴파일)
    var codeBlocks: [Block] = []  // 내가 푼 풀이 — 있으면 "코드로 보기" 버튼 표시 (기존 호출부는 무수정)
    var newBadges: [Achievement] = []  // 이번 클리어로 새로 얻은 업적 배지 — 있으면 "새 배지" 알림 줄
    let onClose: () -> Void      // 닫기 버튼 — 스테이지 선택으로
    let onRetry: () -> Void      // 다시 도전
    let onNext: () -> Void       // 다음 스테이지 or 챕터 목록 (별 3개용)
    let onFinish: () -> Void     // 마무리 버튼 (별 1~2개 + 마지막 스테이지 전용)

    // 애니메이션 상태 — 순차적으로 true로 변경하여 입장 연출
    @State private var starVisible    = [false, false, false]  // 별 1~3 개별 애니메이션
    @State private var contentVisible = false                   // 메인 콘텐츠 표시 여부
    @State private var buttonsVisible = false                   // 버튼 영역 표시 여부
    @State private var showCodeView = false                     // "코드로 보기" 시트 표시 여부
    #if os(iOS)
    /// 세로 공간 — 아이폰 가로(compact)면 두 칸 레이아웃
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    // MARK: - Body

    var body: some View {
        Group {
            #if os(macOS)
            macCardBody
            #else
            if isPadIdiom {
                fullScreenBody
            } else {
                phoneSheetBody
            }
            #endif
        }
        // VoiceOver — 결과가 떠 있는 동안 뒤의 게임 화면은 읽지 않고, 두 손가락 문지르기(뒤로)로 닫힘
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }

    #if os(iOS)
    /// 아이폰 — 게임 화면을 어둡게 덮고 아래에서 올라온 시트로 결과를 보여 줌 (뒤로 맵이 비침)
    /// 높이는 내용만큼 — 별 3개는 높게, 별 1~2개는 낮게 (예전엔 화면 전체를 덮었음)
    private var phoneSheetBody: some View {
        ZStack(alignment: .bottom) {
            // 뒤 게임 화면을 흐리게 가리고, 시트 밖을 눌러도 아래 화면이 눌리지 않게 막음
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}

            // 들어가면 내용 높이만큼, 그래도 화면보다 길면(작은 기기 가로 등) 시트 안에서 스크롤
            ViewThatFits(in: .vertical) {
                phoneSheetContent
                ScrollView(showsIndicators: false) { phoneSheetContent }
            }
            .frame(maxWidth: .infinity)
            // 그림자는 시트 바탕 모양에만 — 내용 전체에 걸면 SwiftUI가 글자·카드마다 그림자를 그려 뿌옇게 번졌음
            .background(
                UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                    .fill(Color.appBackground)
                    .shadow(color: .black.opacity(0.12), radius: 16, y: -2)
                    .ignoresSafeArea(edges: .bottom)  // 홈 표시줄 아래까지 시트 색으로
            )
            .sheet(isPresented: $showCodeView) { CodeViewSheet(blocks: codeBlocks) }
        }
        .task { await animateIn() }  // 화면 등장 시 순차 애니메이션 시작 — 닫히면 남은 단계는 자동 취소
    }

    /// 아이폰 시트 안 내용 — 늘어나는 빈칸(Spacer)을 최소 크기로 줄여 높이가 내용만큼
    private var phoneSheetContent: some View {
        Group {
            if verticalSizeClass == .compact {
                phoneLandscapeLayout  // 가로 — 두 칸으로 나눠 스크롤 없이 한 화면에
            } else if stars == 3 {
                threeStarLayout
            } else {
                lowStarLayout
            }
        }
        .padding(.top, 8)
        .fixedSize(horizontal: false, vertical: true)
    }
    #endif

    #if os(macOS)
    /// 맥 — 게임 화면을 어둡게 덮고 가운데 카드로 결과를 보여 줌 (예전엔 창 전체를 덮었음)
    /// Return: 앞으로 가기(다음 스테이지·챕터 목록·마무리) / Esc: 닫기
    private var macCardBody: some View {
        ZStack {
            // 뒤 게임 화면을 흐리게 가리고, 카드 밖을 눌러도 아래 화면이 눌리지 않게 막음
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}

            Group {
                if stars == 3 {
                    threeStarLayout
                } else {
                    lowStarLayout
                }
            }
            // 별 3개는 맨 위 "CLEARED" 글자가 X버튼과 겹치지 않게 더 내려서 시작하고, 내용이 많아 카드를 조금 더 길게
            .padding(.top, stars == 3 ? 44 : 28)
            .padding(.horizontal, 32)
            .frame(width: 520)
            .frame(maxHeight: stars == 3 ? 720 : 640)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            // 그림자는 카드 바탕 모양에만 — 내용 전체에 걸면 글자·카드마다 그림자가 번짐
            .background(
                RoundedRectangle(cornerRadius: 28)
                    .fill(Color.appBackground)
                    .shadow(color: .black.opacity(0.18), radius: 24, y: 8)
            )
            // X버튼은 카드 오른쪽 위 (레이아웃 안의 X버튼은 맥에서 숨김)
            .overlay(alignment: .topTrailing) {
                xButton.padding(16)
            }
            .padding(.vertical, 24)
            .sheet(isPresented: $showCodeView) { CodeViewSheet(blocks: codeBlocks) }

            // 키보드 단축키 — 보이지 않는 버튼에 붙임 (화면의 버튼 모양은 그대로 둠)
            Group {
                Button("앞으로") { forwardAction() }
                    .keyboardShortcut(.defaultAction)
                Button("닫기") { onClose() }
                    .keyboardShortcut(.cancelAction)
            }
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .task { await animateIn() }  // 화면 등장 시 순차 애니메이션 시작 — 닫히면 남은 단계는 자동 취소
    }

    /// Return 동작 — 별 3개는 주 버튼(다음/챕터 목록), 별 1~2개는 "넘어가기"(마지막 스테이지면 마무리)와 같음
    private func forwardAction() {
        if stars == 3 || !isLastStage { onNext() } else { onFinish() }
    }
    #endif

    /// 아이폰·아이패드 — 앱 배경으로 화면 전체를 덮음
    private var fullScreenBody: some View {
        ZStack(alignment: .top) {
            // 앱 배경색으로 전체 덮기
            Color.appBackground.ignoresSafeArea()

            // 별 3개: 특별 레이아웃 / 별 1~2개: 일반 레이아웃
            // 와이드 화면(아이패드·맥)에선 콘텐츠를 중앙 560pt로 제한 (아이폰 영향 없음)
            Group {
                if stars == 3 {
                    threeStarLayout
                } else {
                    lowStarLayout
                }
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .sheet(isPresented: $showCodeView) { CodeViewSheet(blocks: codeBlocks) }

            // 아이패드는 콘텐츠가 가운데 560pt로 좁혀지므로 X버튼만 화면 우상단에 고정 (아이폰은 레이아웃 안의 X버튼 그대로)
            if isPadIdiom { cornerXButton }
        }
        .task { await animateIn() }  // 화면 등장 시 순차 애니메이션 시작 — 닫히면 남은 단계는 자동 취소
    }

    /// 화면 전체 기준 우상단 X버튼 (아이패드)
    private var cornerXButton: some View {
        VStack {
            HStack {
                Spacer()
                xButton
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
    }

    /// 결과 내용과 아래 버튼 사이 — 아이폰 시트·맥 카드는 최소 28pt(남는 높이가 있으면 늘어남),
    /// 아이패드는 화면이 길어 그 사이가 크게 비므로 48pt만 띄우고 전체를 화면 가운데에 모음
    @ViewBuilder
    private var contentButtonGap: some View {
        #if os(macOS)
        // 맥 카드 — 높이가 모자라도 기록 카드와 버튼 사이를 최소 28pt 띄움 (예전엔 0까지 줄어 붙어 보였음)
        Spacer(minLength: 28)
        #else
        if isPadIdiom {
            Color.clear.frame(height: 48)
        } else {
            // 아이폰 시트 — 높이를 내용에 맞추므로 빈칸이 최소로 줄어듦, 결과와 버튼 사이 28pt
            Spacer(minLength: 28)
        }
        #endif
    }

    /// 별 3개 캐릭터·컨페티 영역 높이·위아래 여백 — 맥 카드는 세로가 짧아 조금 줄임 (아이폰·아이패드는 기존 150 / 20)
    #if os(macOS)
    private static let characterAreaHeight: CGFloat = 120
    private static let characterAreaPadding: CGFloat = 8
    #else
    private static let characterAreaHeight: CGFloat = 150
    private static let characterAreaPadding: CGFloat = 20
    #endif

    // MARK: - 별 3개 레이아웃

    private var threeStarLayout: some View {
        VStack(spacing: 0) {
            // 닫기 버튼 (오른쪽 상단) — 맥은 창 우상단에 별도 고정되므로 여기선 숨김(중복 방지)
            #if !os(macOS)
            if !isPadIdiom {  // 아이패드는 화면 우상단 X버튼을 따로 씀
                HStack { Spacer(); xButton }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
            }
            #endif

            Spacer(minLength: 0)

            // 스테이지 레이블 (예: "STAGE 1-5 CLEARED")
            threeStarHeading
                .opacity(contentVisible ? 1 : 0)

            newBadgeBanner
                .padding(.top, 8)

            // 메인 메시지 — "beautiful solution."
            threeStarMessage
                .padding(.top, 6)
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible ? 0 : 12)  // 아래에서 올라오는 효과

            // 캐릭터 + 컨페티 영역
            threeStarCelebration
                .frame(height: Self.characterAreaHeight)
                .padding(.vertical, Self.characterAreaPadding)
                .opacity(contentVisible ? 1 : 0)

            // 별 3개 행 — 순차적으로 등장
            starsRow
                .padding(.bottom, 28)

            // 스탯 카드 3개 (블럭 수 / 시간 / 도전 횟수)
            threeStarStats
                .padding(.horizontal, 24)
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible ? 0 : 10)

            contentButtonGap

            // 하단 버튼 영역
            threeStarButtons
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
                .opacity(buttonsVisible ? 1 : 0)
                .offset(y: buttonsVisible ? 0 : 8)  // 아래에서 올라오는 효과

            if isPadIdiom { Spacer(minLength: 0) }  // 아이패드 — 위 Spacer와 짝을 이뤄 가운데 정렬
        }
    }

    /// "STAGE 1-5 CLEARED"
    private var threeStarHeading: some View {
        Text("\(heading ?? "STAGE \(stageLabel)") CLEARED")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .tracking(2.5)
    }

    /// "beautiful solution." 두 줄
    private var threeStarMessage: some View {
        VStack(spacing: -6) {
            Text("beautiful")
                .font(.custom("Georgia-Italic", size: 50))
                .foregroundStyle(Color.primary)
            Text("solution.")
                .font(.custom("Georgia-Italic", size: 50))
                .foregroundStyle(Color.accentMint)  // 민트 그린
        }
        .multilineTextAlignment(.center)
    }

    /// 캐릭터 + 컨페티 — 높이는 쓰는 쪽에서 정함
    private var threeStarCelebration: some View {
        ZStack {
            confettiView   // 배경 컨페티 도트
            characterIcon  // 캐릭터 아이콘
        }
    }

    /// 별 3개 줄 (별 1~2개 결과 카드 안에서도 같은 모양)
    private var starsRow: some View {
        HStack(spacing: 14) {
            ForEach(0..<3, id: \.self) { i in starView(index: i) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SpokenText.stars(stars))
    }

    /// 블럭 수 / 시간 / 도전 횟수 카드 3개
    private var threeStarStats: some View {
        HStack(spacing: 10) {
            statCard(label: "BLOCKS", value: "\(blockCount)", sub: "최적")
            statCard(label: "TIME",   value: formattedTime,   sub: "걸린 시간")
            statCard(label: "TRIES",  value: "\(attemptCount)", sub: "도전 횟수")
        }
    }

    /// 다음 스테이지(챕터 목록) / 다시 도전하기 / 코드로 보기
    private var threeStarButtons: some View {
        VStack(spacing: 14) {
            // 다음 스테이지 / 챕터 목록 버튼 — 슬레이트 3D 버튼 (챕터 시트의 시작 버튼과 같은 부품·눌림)
            PressableButton {
                SoundService.shared.play(.buttonTap)
                onNext()
            } label: { isPressed in
                SolidThreeDButton(height: 52, cornerRadius: 18, pressedOverlayOpacity: 0, isPressed: isPressed) {
                    Text(isLastStage ? lastStageButtonTitle : "다음 스테이지로")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                }
            }

            // 다시 도전 버튼 (텍스트 버튼)
            Button {
                SoundService.shared.play(.buttonTap)
                onRetry()
            } label: {
                Text("다시 도전하기")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            codeViewButton
        }
    }

    // MARK: - 별 1~2개 레이아웃

    private var lowStarLayout: some View {
        VStack(spacing: 0) {

            // 상단 — 스테이지 레이블 + 닫기 버튼
            HStack {
                lowStarHeading
                Spacer()
                // x 버튼으로 닫기 — 맥·아이패드는 화면 우상단에 별도 고정되므로 여기선 숨김(중복 방지)
                #if !os(macOS)
                if !isPadIdiom { xButton }
                #endif
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)  // 별 3개 레이아웃의 닫기 버튼과 같은 높이 (안전 영역은 이미 비워져 있음)
            .opacity(contentVisible ? 1 : 0)

            Spacer(minLength: 0)

            // 메인 메시지 — 별 수에 따라 다른 메시지
            lowStarMessage
                .padding(.horizontal, 28)
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible ? 0 : 12)

            newBadgeBanner
                .padding(.top, 12)

            // 결과 카드 (별 + 블럭수 + 시간)
            lowStarCard
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible ? 0 : 10)

            contentButtonGap

            // 하단 버튼 2개 (+ 코드로 보기)
            VStack(spacing: 14) {
                codeViewButton
                lowStarButtons
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
            .opacity(buttonsVisible ? 1 : 0)
            .offset(y: buttonsVisible ? 0 : 8)

            if isPadIdiom { Spacer(minLength: 0) }  // 아이패드 — 위 Spacer와 짝을 이뤄 가운데 정렬
        }
    }

    /// "STAGE 1-5  —  지그재그"
    private var lowStarHeading: some View {
        Text("\(heading ?? "STAGE \(stageLabel)")  —  \(stageName)")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .tracking(0.5)
    }

    /// "거의 다!" / "클리어!" + 안내 문구 (+ 보석 안내)
    private var lowStarMessage: some View {
        VStack(spacing: 8) {
            Text(stars == 2 ? "거의 다!" : "클리어!")
                .font(.custom("Georgia-Italic", size: 52))
                .foregroundStyle(Color.primary)

            Text(stars == 2
                 ? "한 번만 더 — 별 3개에 도전해봐요"
                 : "조금 더 줄여봐요 — 별 2개까지 파이팅")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)

            // 보석을 다 못 모아서 별 3개를 놓쳤을 때만 추가 안내 (기믹 없는 스테이지는 itemHint가 항상 nil이라 무해)
            if let itemHint {
                Text(itemHint)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.accentMint)
                    .padding(.top, 2)
            }
        }
        .multilineTextAlignment(.center)
    }

    /// 다시(왼쪽) / 넘어가기·마무리(오른쪽)
    private var lowStarButtons: some View {
        HStack(spacing: 12) {
            // 왼쪽 — 다시: 슬레이트 3D 버튼 (라이트: 다크 브라운 / 다크: 슬레이트)
            PressableButton {
                SoundService.shared.play(.buttonTap)
                onRetry()
            } label: { isPressed in
                SolidThreeDButton(height: 52, cornerRadius: 18, pressedOverlayOpacity: 0, isPressed: isPressed) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 14, weight: .semibold))
                        Text("다시")
                            .font(.system(size: 16, weight: .bold))
                    }
                    .foregroundStyle(.white)
                }
            }

            // 오른쪽 — 넘어가기 / 마무리: 홈 "챕터 둘러보기"와 같은 크림색 3D 버튼 (마지막 스테이지면 onFinish로 스테이지 목록 이동)
            HomeBrowseButton(title: isLastStage ? finishButtonTitle : "넘어가기") {
                if isLastStage { onFinish() } else { onNext() }
            }
        }
    }

    // MARK: - 아이폰 가로 레이아웃

    #if os(iOS)
    /// 아이폰 가로 — 세로가 짧아 한 줄로 쌓으면 화면 밖으로 넘치므로 두 칸으로 나눔
    /// 위: 스테이지 레이블 + X / 왼쪽: 축하 문구·캐릭터·별 / 오른쪽: 기록 카드·버튼 (색·버튼 모양은 세로와 같음)
    private var phoneLandscapeLayout: some View {
        VStack(spacing: 0) {
            HStack {
                if stars == 3 { threeStarHeading } else { lowStarHeading }
                Spacer()
                xButton
            }
            .padding(.top, 14)
            .opacity(contentVisible ? 1 : 0)

            newBadgeBanner

            HStack(alignment: .center, spacing: 32) {
                // 왼쪽 칸 — 결과 문구
                VStack(spacing: 0) {
                    if stars == 3 {
                        threeStarMessage
                            .opacity(contentVisible ? 1 : 0)
                            .offset(y: contentVisible ? 0 : 12)
                        threeStarCelebration
                            .frame(height: 96)
                            .padding(.vertical, 6)  // 컨페티 도트가 위 문구·아래 별에 닿지 않게
                            .opacity(contentVisible ? 1 : 0)
                        starsRow
                    } else {
                        lowStarMessage
                            .opacity(contentVisible ? 1 : 0)
                            .offset(y: contentVisible ? 0 : 12)
                        codeViewButton
                            .padding(.top, 20)
                            .opacity(buttonsVisible ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity)

                // 오른쪽 칸 — 기록과 버튼
                VStack(spacing: 20) {
                    Group {
                        if stars == 3 { threeStarStats } else { lowStarCard }
                    }
                    .opacity(contentVisible ? 1 : 0)
                    .offset(y: contentVisible ? 0 : 10)

                    Group {
                        if stars == 3 { threeStarButtons } else { lowStarButtons }
                    }
                    .opacity(buttonsVisible ? 1 : 0)
                    .offset(y: buttonsVisible ? 0 : 8)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
    }
    #endif

    /// "새 배지" 알림 줄 — 이번 클리어로 얻은 배지 이름 (없으면 아무것도 안 그림)
    @ViewBuilder
    private var newBadgeBanner: some View {
        if !newBadges.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "rosette")
                    .foregroundStyle(Color.starGold)
                    .accessibilityHidden(true)
                Text("새 배지")
                    .fontWeight(.bold)
                // 한꺼번에 여러 개면 앞의 두 개만 이름, 나머지는 개수로
                Text(newBadges.prefix(2).map(\.title).joined(separator: " · ")
                     + (newBadges.count > 2 ? " 외 \(newBadges.count - 2)개" : ""))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.system(size: 13))
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Color.starGold.opacity(0.18))
            .clipShape(Capsule())
            .accessibilityElement(children: .combine)
            .opacity(contentVisible ? 1 : 0)
            .scaleEffect(contentVisible ? 1 : 0.9)
        }
    }

    /// "코드로 보기" 텍스트 버튼 — 내 풀이가 있을 때만 (다시 도전하기와 같은 보조 버튼 톤)
    @ViewBuilder
    private var codeViewButton: some View {
        if !codeBlocks.isEmpty {
            Button {
                SoundService.shared.play(.buttonTap)
                showCodeView = true
            } label: {
                Label("코드로 보기", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    // 별 1~2개용 결과 카드 — 별 + 이번 시도 블럭 수 + 3개 기준 + 시간
    private var lowStarCard: some View {
        VStack(spacing: 0) {
            // 별 표시
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { i in starView(index: i) }
            }
            .padding(.vertical, 20)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(SpokenText.stars(stars))

            Divider().padding(.horizontal, 16)

            // 이번 시도 블럭 수
            cardRow(
                label: "이번 시도",
                value: "\(blockCount) blocks",
                valueColor: .primary
            )

            Divider().padding(.horizontal, 16)

            // 별 3개 컷 — 목표 블럭 수 표시
            cardRow(
                label: "★ 3 컷",
                value: "\(threeStarCut) blocks",
                valueColor: Color.accentMint  // 민트 그린으로 강조
            )

            Divider().padding(.horizontal, 16)

            // 걸린 시간
            cardRow(
                label: "걸린 시간",
                value: formattedTime,
                valueColor: .secondary
            )
        }
        .background(Color.cardBackground)  // 라이트 #fbf6e8 / 다크 짙은 남색 (기존 값과 동일)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: Color.black.opacity(0.06), radius: 12, x: 0, y: 3)
    }

    /// 카드 내 한 행 — 레이블(왼쪽) + 값(오른쪽)
    private func cardRow(label: String, value: String, valueColor: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(valueColor)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)  // VoiceOver — 이름과 값을 한 번에
    }

    // MARK: - 공통 서브뷰

    /// 닫기(X) 버튼 — 별 3개 레이아웃 우상단·별 1~2개 레이아웃 제목 줄·맥 창 우상단이 함께 사용 (예전엔 세 벌 복사본)
    private var xButton: some View {
        Button {
            SoundService.shared.play(.buttonTap)
            onClose()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.secondary)  // UIColor.secondaryLabel과 동일 톤 (크로스플랫폼)
                .frame(width: 40, height: 40)
                .background(Color.closeButtonBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("닫기")
    }

    /// 캐릭터 아이콘 — 3D 다크 블럭 + 화살표 (별 3개 레이아웃 중앙에 표시)
    private var characterIcon: some View {
        let size: CGFloat = 64   // 아이콘 크기
        let cr:   CGFloat = 16   // 모서리 반지름
        let topD: CGFloat = 1.5  // 위 뒷면 두께
        let botD: CGFloat = 4    // 아래 뒷면 두께

        // 홈 화면 미니 아이콘/게임 캐릭터와 동일한 다이나믹 컬러 세트 사용
        // (라이트: 기존 darkInk+탄색 베벨+크림 화살표 / 다크: 밝은 몸체+쿨 그레이 베벨+다크 화살표)
        return ThreeDSurface(topDepth: topD, bottomDepth: botD) {
            // ① 위 뒷면 — 라이트 #807869 / 다크 쿨 그레이
            RoundedRectangle(cornerRadius: cr)
                .fill(Color.characterTopBack)
                .frame(width: size, height: size)
        } bottomBack: {
            // ② 아래 뒷면 — 라이트 #beb59f / 다크 쿨 그레이 (그림자 효과)
            RoundedRectangle(cornerRadius: cr)
                .fill(Color.characterBottomBack)
                .frame(width: size, height: size)
        } front: {
            // ③ 앞면 — (라이트 다크 브라운 / 다크 회백색) + 화살표
            ZStack {
                RoundedRectangle(cornerRadius: cr)
                    .fill(Color.characterBody)
                // 화살표 모양으로 방향 표시 (라이트 크림 / 다크 다크잉크)
                arrowShape(frameSize: size, scale: 0.38)
                    .fill(Color.characterArrow)
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size + topD + botD)
    }

    /// 위쪽 화살표 Path 생성 — 머리 + 줄기 형태
    private func arrowShape(frameSize: CGFloat, scale: CGFloat) -> Path {
        let s  = frameSize * scale
        let cx = frameSize / 2  // 중심 x
        let cy = frameSize / 2  // 중심 y
        let hw  = s * 0.62      // 화살 머리 반폭
        let sw  = s * 0.22      // 줄기 반폭
        let top = cy - s * 0.90 // 꼭짓점 y
        let hy  = cy - s * 0.08 // 머리·줄기 경계 y
        let bot = cy + s * 0.72 // 줄기 아래 y

        return Path { path in
            path.move(to:    CGPoint(x: cx,      y: top))  // 꼭짓점
            path.addLine(to: CGPoint(x: cx - hw, y: hy))   // 머리 왼쪽
            path.addLine(to: CGPoint(x: cx - sw, y: hy))   // 줄기 왼쪽 위
            path.addLine(to: CGPoint(x: cx - sw, y: bot))  // 줄기 왼쪽 아래
            path.addLine(to: CGPoint(x: cx + sw, y: bot))  // 줄기 오른쪽 아래
            path.addLine(to: CGPoint(x: cx + sw, y: hy))   // 줄기 오른쪽 위
            path.addLine(to: CGPoint(x: cx + hw, y: hy))   // 머리 오른쪽
            path.closeSubpath()
        }
    }

    /// 컨페티 뷰 — 색깔 도트들이 캐릭터 주변에 흩어지는 효과
    /// 컨페티 도트 (x오프셋, y오프셋, 색상, 크기) — 한 번만 만들어 둠
    private static let confettiDots: [(CGFloat, CGFloat, Color, CGFloat)] = [
            (-70, -20, Color.decorMint, 8),
            (-50,  30, Color(red: 0.55, green: 0.65, blue: 0.90), 9),
            (-80,  50, Color(red: 0.95, green: 0.72, blue: 0.30), 8),
            ( 60, -30, Color(red: 0.85, green: 0.50, blue: 0.50), 8),
            ( 75,  20, Color.decorLavender, 9),
            ( 55,  50, Color.decorMint, 7),
            (-30, -50, Color(red: 0.95, green: 0.72, blue: 0.30), 7),
            ( 30, -45, Color(red: 0.85, green: 0.50, blue: 0.50), 8),
        ]

    private var confettiView: some View {
        let dots = Self.confettiDots
        return ZStack {
            ForEach(0..<dots.count, id: \.self) { i in
                let (x, y, color, size) = dots[i]
                RoundedRectangle(cornerRadius: 3)
                    .fill(color)
                    .frame(width: size, height: size)
                    .offset(x: x, y: y)
                    // contentVisible 상태에 따라 페이드 인 + 스케일 업 애니메이션
                    .opacity(contentVisible ? 1 : 0)
                    .scaleEffect(contentVisible ? 1 : 0.3)
                    .animation(
                        .spring(response: 0.5, dampingFraction: 0.6)
                        .delay(0.3 + Double(i) * 0.04),  // 각 도트마다 약간씩 늦게 등장
                        value: contentVisible
                    )
            }
        }
    }

    /// 별 하나 — 인덱스가 stars보다 작으면 채워진 별 (골드), 크면 빈 별
    private func starView(index: Int) -> some View {
        let filled = index < stars
        return Image(systemName: filled ? "star.fill" : "star")
            .font(.system(size: 38))
            .foregroundStyle(
                filled
                    ? Color.starGold  // 별 금색은 앱 전체에서 하나로 통일
                    : Color.primary.opacity(0.18)                  // 연한 빈 별
            )
            // starVisible[index]가 true일 때 스케일/불투명도/회전 애니메이션으로 등장
            .scaleEffect(starVisible[index] ? 1.0 : 0.3)
            .opacity(starVisible[index] ? 1.0 : 0)
            .rotationEffect(.degrees(starVisible[index] ? 0 : -20))
    }

    /// 스탯 카드 — 레이블 + 큰 숫자 + 보조 텍스트
    private func statCard(label: String, value: String, sub: String) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .tracking(1.0)
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .monospaced))
                .foregroundStyle(.primary)
            Text(sub)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color.cardBackground)  // 라이트 #fbf6e8 / 다크 짙은 남색 (기존 값과 동일)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 2)
        .accessibilityElement(children: .combine)  // VoiceOver — 이름·값·설명을 한 번에
    }

    /// 경과 시간을 "MM:SS" 형식 문자열로 변환 — 60분이 넘으면 분이 그대로 늘어남(예: 75:03)
    private var formattedTime: String {
        Duration.seconds(Int(elapsedTime)).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
    }

    // MARK: - 애니메이션

    /// 화면 등장 시 콘텐츠 → 별 → 버튼 순서로 순차 애니메이션 실행
    /// 타이밍: 콘텐츠 즉시 → 별 0.25·0.37·0.49초 → 버튼 0.65초 (예전 asyncAfter와 같은 시점)
    private func animateIn() async {
        // ① 콘텐츠 (메시지, 캐릭터, 스탯) 등장
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            contentVisible = true
        }
        // ② 별 3개 순차 등장 (0.25초 뒤부터 0.12초 간격)
        var delay = 0.25
        for i in 0..<3 {
            guard await pause(delay) else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) {
                starVisible[i] = true
            }
            delay = 0.12
        }
        // ③ 버튼 영역 등장 (마지막 별 0.49초 → 0.65초)
        guard await pause(0.16) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            buttonsVisible = true
        }
    }

    /// 잠깐 기다림 — 화면이 닫혀 작업이 취소되면 false (남은 애니메이션을 멈추는 데 씀)
    private func pause(_ seconds: Double) async -> Bool {
        (try? await Task.sleep(for: .seconds(seconds))) != nil
    }
}

// MARK: - Preview

#Preview("별 3개") {
    ClearOverlayView(
        stars: 3, elapsedTime: 42, attemptCount: 2,
        blockCount: 4, stageLabel: "1-5", stageName: "뒤로 한 칸",
        threeStarCut: 4, isLastStage: false, onClose: {}, onRetry: {}, onNext: {}, onFinish: {}
    )
}

#Preview("별 2개") {
    ClearOverlayView(
        stars: 2, elapsedTime: 78, attemptCount: 4,
        blockCount: 7, stageLabel: "1-4", stageName: "지그재그",
        threeStarCut: 5, isLastStage: false, onClose: {}, onRetry: {}, onNext: {}, onFinish: {}
    )
}

#Preview("별 1개") {
    ClearOverlayView(
        stars: 1, elapsedTime: 120, attemptCount: 6,
        blockCount: 9, stageLabel: "1-3", stageName: "한 발 더",
        threeStarCut: 5, isLastStage: false, onClose: {}, onRetry: {}, onNext: {}, onFinish: {}
    )
}
