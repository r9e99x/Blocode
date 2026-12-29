//
//  BlocodeApp.swift
//  Blocode
//
//  Created by 조준희 on 5/10/26.
//

import SwiftUI
import SwiftData

// 앱 진입점 — @main 어트리뷰트로 SwiftUI 앱의 시작점을 지정
@main
struct BlocodeApp: App {

    // MARK: - SwiftData 컨테이너
    /// 진행도 저장용 SwiftData 컨테이너는 ProgressService가 소유/생성함.
    /// 여기서는 그 단일 인스턴스를 그대로 주입받아 스토어를 일원화한다.
    /// (이렇게 하면 ProgressService의 쓰기와 추후 커스텀 맵 @Query가
    ///  동일한 컨테이너/스토어를 공유 → 데이터 불일치 방지)
    ///
    /// iCloud 동기화: 현재 비활성. Apple Developer 등록이 필요한 기능이라
    /// 등록 완료 후 ProgressService의 ModelConfiguration에 CloudKit을
    /// 연결하면 활성화됨 (설정 화면의 "iCloud 동기화" 행도 그때 다시 추가할 것).
    ///
    /// 유저가 만든 맵(CustomMap)도 이 컨테이너에 저장됨. 기본 스테이지는 계속 JSON(Resources/Stages)으로 관리.

    // MARK: - 온보딩 표시 여부
    /// 앱 최초 설치 시 false → 온보딩 표시 후 true로 저장
    @AppStorage(SettingsService.hasSeenOnboardingKey) private var hasSeenOnboarding = false

    /// 저장된 기록을 불러오지 못한 채 켜졌으면 안내 카드를 보여 줌 — 확인을 누르면 닫힘
    @State private var showsLoadFailedNotice = ProgressService.shared.failedToLoad

    /// 앱 활성/백그라운드 상태 — 홈 화면으로 나가면 배경음악을 멈추고, 돌아오면 다시 재생하는 데 사용
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // 알림을 눌러 앱이 열릴 때 오늘의 퍼즐로 가도록 델리게이트를 앱 시작 때 연결
        ReminderNotificationDelegate.install()
    }

    // MARK: - 앱 진입점
    var body: some Scene {
        WindowGroup {
            Group {
                if hasSeenOnboarding {
                    #if os(macOS)
                    // macOS 전용 최상위 화면 — 좌측 고정 사이드바 + 우측 콘텐츠 전환
                    // (iOS/iPadOS는 이 분기를 전혀 컴파일하지 않음 — ContentView는 완전히 그대로 유지)
                    SidebarShell()
                    #else
                    // 온보딩 완료 → 홈 화면: 아이패드는 탭 막대 셸, 아이폰은 NavigationStack 홈
                    // (셸을 여기서 골라서, 아이패드에서 쓰지 않는 아이폰 홈의 ViewModel·상태가 만들어지지 않게 함)
                    if isPadIdiom {
                        PadShell()
                    } else {
                        ContentView()
                    }
                    #endif
                } else {
                    // 첫 실행 → 온보딩 화면
                    OnboardingView {
                        hasSeenOnboarding = true
                    }
                }
            }
            .overlay {
                if showsLoadFailedNotice {
                    ConfirmCardOverlay(
                        icon: "exclamationmark.triangle.fill", title: "기록을 불러오지 못했어요",
                        message: "지금은 임시로 실행 중이라 새로 깬 기록과 만든 맵이 저장되지 않을 수 있어요. 앱을 완전히 껐다가 다시 켜 주세요.",
                        accentColor: .switchOrange, primaryTitle: "확인",
                        onPrimary: { showsLoadFailedNotice = false }, onDismiss: { showsLoadFailedNotice = false })
                }
            }
            #if os(macOS)
            // macOS: 와이드(분할) 레이아웃이 항상 성립하도록 최소 윈도우 크기 지정
            .frame(minWidth: 1080, minHeight: 720)
            #else
            // 아이패드: 창 크기 조절이 가능해서, 240pt 사이드바 옆 내용이 찌그러지지 않을 만큼만 최소 크기를 둠 (아이폰은 제한 없음)
            .frame(minWidth: isPadIdiom ? 700 : nil, minHeight: isPadIdiom ? 600 : nil)
            #endif
            // 앱 실행 시 배경음악 재생 시작 (설정에서 꺼져 있으면 내부적으로 무시됨)
            .onAppear {
                SoundService.shared.startBackgroundMusic()
                // 복습 알림 — 설정·클리어 변화를 지켜보며 알아서 다시 예약 (시작하자마자 첫 예약도 함)
                ReminderService.shared.startObserving()
            }
            // 켜 둔 채 자정을 넘기면 홈의 오늘의 퍼즐·한 줄 문구·연속 일수를 새 날짜로
            .task {
                for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in }) {
                    ProgressService.shared.refreshToday()
                }
            }
            // 홈 화면으로 나가면 일시정지, 돌아오면 재생 (onAppear는 최초 1회뿐이라 복귀 시 음악이 다시 안 나오던 문제)
            // 재생 시 설정 꺼짐·다른 앱 음악 재생 중 조건은 startBackgroundMusic이 그 순간 기준으로 판단
            // (맥은 다른 앱으로 전환해도 background가 되지 않아 기존처럼 계속 재생)
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background:
                    SoundService.shared.pauseBackgroundMusic()
                    WidgetSnapshotWriter.update()  // 홈 화면 위젯이 지금 진행도를 보여 주도록 요약 저장
                case .active:
                    SoundService.shared.startBackgroundMusic()
                    ProgressService.shared.refreshToday()  // 자정을 넘겨 돌아왔으면 오늘의 퍼즐과 끊긴 연속 일수를 바로 반영
                    // 알림 권한(기기 설정)과 날짜는 지켜볼 수 없어서 활성화될 때만 다시 계산 — 나머지 변화는 ReminderService가 직접 지켜봄
                    Task { await ReminderService.shared.refresh() }
                default:          break
                }
            }
        }
        // ProgressService가 소유한 단일 컨테이너를 주입 (스토어 일원화)
        .modelContainer(ProgressService.shared.modelContainer)
        // 맥 기본 윈도우 크기 — 큰 화면 활용 (아이폰/아이패드에선 무시됨)
        .defaultSize(width: 1280, height: 860)
        // 창의 최소 크기를 내용의 최소 크기(위 frame)에 맞춤 — 아이패드 창 크기 조절에서도 지켜짐
        .windowResizability(.contentMinSize)
        #if os(macOS)
        // 메뉴 막대 "이동" (⌘1~4)
        .commands { MacNavigationCommands() }
        #endif

        #if os(macOS)
        // 맥 설정 창 — 앱 메뉴의 "설정…"(⌘,)로 열림 (예전엔 사이드바 항목이었음)
        Settings {
            MacSettingsWindow()
        }
        .modelContainer(ProgressService.shared.modelContainer)
        #endif
    }
}

#if os(macOS)
// MARK: - MacSettingsWindow
/// 설정 창 내용 — 맥 설정 창처럼 위쪽 탭(일반·소리와 알림·데이터)으로 나눔, 섹션 모양은 메인 창 설정과 같음
private struct MacSettingsWindow: View {
    private let settings = SettingsService.shared  // @Observable — 테마가 바뀌면 이 창도 바로 바뀜

    var body: some View {
        TabView {
            Tab("일반", systemImage: "gearshape") {
                page(.general)
            }
            Tab("소리와 알림", systemImage: "speaker.wave.2") {
                page(.soundAndAlerts)
            }
            Tab("데이터", systemImage: "externaldrive") {
                page(.data)
            }
        }
        .frame(width: 560, height: 560)
        .preferredColorScheme(settings.theme.colorScheme)
    }

    private func page(_ page: SettingsView.MacPage) -> some View {
        SettingsView(isEmbedded: true, macPage: page)
            .background(Color.appBackground)
    }
}
#endif
