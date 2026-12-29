//
//  HomeViewModel.swift
//  Blocode
//
//  Created by 조준희 on 5/19/26.
//

import Foundation
import Observation

// MARK: - DailyPuzzleInfo
/// 홈 카드에 보여 줄 오늘의 퍼즐 정보
struct DailyPuzzleInfo: Equatable {
    let key: Int            // yyyyMMdd — 플레이 경로에 실리는 값
    let dateText: String    // 예: "11월 12일 목요일"
    let themeTitle: String  // 예: "보석 수집"
    let isCleared: Bool
    let stars: Int
}

// MARK: - HomeViewModel
/// 홈 화면(아이폰·아이패드·맥)의 상태/로직을 담당하는 ViewModel
/// 진행도(ProgressService)를 읽어 통계·다음 스테이지·동적 문구를 가공한다.
///
/// 계산 속성이 ProgressService·NotificationRouter(둘 다 @Observable)를 읽으므로,
/// 화면이 읽은 값이 바뀔 때만 자동으로 다시 그려짐 (따로 변경 알림을 전달하지 않음)
@Observable
final class HomeViewModel {

    // 진행도 서비스 (데이터 소스) — 테스트는 메모리 저장소를 주입
    private let progress: ProgressService
    /// 알림을 눌러 앱이 열렸을 때의 이동 요청 창구 — 테스트는 따로 만든 창구를 주입
    private let router: NotificationRouter
    /// 현재 시각 — 테스트는 날짜를 고정해 주입
    private let now: () -> Date
    private let calendar: Calendar

    /// 홈 화면에서 사용할 챕터 목록 (id, stageCount)
    /// ChapterCatalog(단일 원본)에서 파생 — 진행도 계산 헬퍼가 요구하는 튜플 형태로 변환
    let chapters = ChapterCatalog.all

    init(progress: ProgressService = .shared, router: NotificationRouter? = nil,
         now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        let router = router ?? .shared
        self.progress = progress
        self.router = router
        self.now = now
        self.calendar = calendar.gregorian  // 퍼즐 번호와 카드의 "11월 12일"이 기기 달력 종류에 따라 달라지지 않게
    }

    // MARK: - 파생 값 (뷰가 표시용으로 사용)

    /// 전체 획득 가능 별 수 (모든 챕터 합산)
    var totalPossibleStars: Int {
        ChapterCatalog.totalStars
    }

    /// 현재까지 획득한 총 별 수
    var earnedStars: Int {
        progress.totalEarnedStars(chapters: chapters)
    }

    /// 완료한 챕터 수
    var completedChapters: Int {
        progress.completedChapterCount(chapters: chapters)
    }

    /// 전체 챕터 개수
    var chapterCount: Int {
        chapters.count
    }

    /// 연속 학습 일수
    var streak: Int {
        progress.streak
    }

    // MARK: - 오늘의 퍼즐

    /// 기능이 열렸는지 — 필요한 챕터를 모두 클리어했는지
    func isUnlocked(_ feature: UnlockableFeature) -> Bool { progress.isUnlocked(feature) }

    /// 잠긴 기능을 눌렀을 때 보여 줄 해금 조건 문구와 강조할 챕터
    func lockHint(for feature: UnlockableFeature) -> (message: String, chapter: ChapterInfo?) {
        let chapter = ChapterCatalog.all.first { $0.number == feature.requiredChapter }
        let name = chapter.map { "챕터 \($0.number) \"\($0.title)\"" } ?? "챕터 \(feature.requiredChapter)"
        return ("\(name)의 모든 스테이지를\n클리어하면 열려요", chapter)
    }

    /// 홈 "오늘의 퍼즐" 카드에 보여 줄 정보
    var dailyPuzzle: DailyPuzzleInfo {
        _ = progress.today  // 읽어 두면 자정을 넘겼을 때 화면이 다시 그려짐 (시계는 지켜볼 수 없는 값)
        let date = now()
        let key = PuzzleGenerator.dailyKey(for: date, calendar: calendar)
        let theme = PuzzleGenerator.theme(forWeekday: calendar.component(.weekday, from: date))
        let stageID = "\(PuzzleGenerator.dailyIDPrefix)\(key)"
        return DailyPuzzleInfo(key: key,
                               dateText: date.formatted(dayStyle),
                               themeTitle: Self.title(of: theme),
                               isCleared: progress.isCleared(stageID),
                               stars: progress.stars(for: stageID))
    }

    // MARK: - 알림으로 열기

    /// 알림을 눌러 생긴 "오늘의 퍼즐 열기" 요청이 대기 중인지 — 화면이 이 값의 변화를 보고 이동을 시도
    /// 저장 안 한 에디터가 붙잡고 있으면 아직 없는 것으로 봄 (놓아 주면 true로 바뀌어 화면이 그때 이동)
    var hasPendingDailyPuzzle: Bool { router.pendingDailyPuzzle && !router.isHeldByEditor }

    /// 대기 중인 요청을 한 번만 가져가 이동할 경로로 바꿈 — 요청이 없거나 일일 퍼즐이 아직 잠겨 있으면 nil
    /// (잠겨 있을 때도 요청은 버려서, 나중에 풀렸을 때 뜬금없이 이동하지 않게 함)
    func takePendingDailyPuzzleRoute() -> AppRoute? {
        guard hasPendingDailyPuzzle, router.consumeDailyPuzzle(), isUnlocked(.dailyPuzzle) else { return nil }
        return .dailyPuzzle(dailyPuzzle.key)
    }

    /// 홈 카드 날짜 글자 형식 — 예: "11월 12일 목요일" (한국어, 주입된 달력·시간대 기준)
    /// 예전엔 공유 DateFormatter의 달력을 매번 바꿔 끼웠는데, 값 타입인 FormatStyle은 공유 상태가 없음
    /// (Date.FormatStyle의 한국어 기본 형식은 "11. 12. 목요일"이라 글자 틀을 직접 지정)
    private var dayStyle: Date.VerbatimFormatStyle {
        Date.VerbatimFormatStyle(format: "\(month: .defaultDigits)월 \(day: .defaultDigits)일 \(weekday: .wide)",
                                 locale: Locale(identifier: "ko_KR"), timeZone: calendar.timeZone, calendar: calendar)
    }

    private static func title(of theme: PuzzleTheme) -> String {
        switch theme {
        case .basic: "미로 길 찾기"
        case .gems: "보석 수집"
        case .switches: "스위치와 문"
        case .portals: "포탈 지름길"
        case .mixed: "기믹 섞기"
        }
    }

    /// 진행 기록이 전혀 없는 첫 실행 상태인지 여부
    var isFirstTime: Bool {
        earnedStars == 0
    }

    /// 이어서 할 다음 스테이지 (없으면 모두 완료)
    var nextStage: (chapter: Int, stage: Int)? {
        progress.nextStage()  // 챕터 잠금까지 반영 (ChapterCatalog 기준)
    }

    /// 이어서 할 스테이지 카드 위쪽의 작은 글자 (세 홈 공용)
    var nextStageCaption: String { isFirstTime ? "FIRST STAGE" : "NEXT STAGE" }

    /// 이어서 할 스테이지의 내용 — 홈 "다음 스테이지" 카드(이름·미리보기 맵)에 사용, 모두 완료면 nil
    /// (StageLoader가 불러온 스테이지를 기억해 두므로 다시 그릴 때마다 파일을 읽지 않음)
    var nextStageDetail: Stage? {
        guard let next = nextStage else { return nil }
        return StageLoader.load(chapter: next.chapter, stage: next.stage)
    }

    /// 오늘의 한 줄 — 날짜마다 바뀜
    var dailyQuote: DailyQuote {
        _ = progress.today  // 자정을 넘기면 새 문구로 (dailyPuzzle과 같은 이유)
        return DailyQuote.quote(for: now(), calendar: calendar)
    }

    /// 진행 상황에 따라 달라지는 서브타이틀 문구
    var dynamicSubtitle: String {
        let earned    = earnedStars
        let total     = totalPossibleStars
        let completed = completedChapters

        if earned == 0 {
            // 아직 시작 전
            return "첫 번째 블럭을 놓아볼까요?"
        } else if completed == chapters.count {
            // 모든 챕터 완료
            return "모든 챕터를 완료했어요! 대단해요 🎉"
        } else if progress.streak >= 7 {
            // 연속 7일 이상
            return "\(progress.streak)일 연속! 꾸준함이 실력이 돼요."
        } else if earned >= total / 2 {
            // 절반 이상 달성
            return "절반을 넘었어요! 계속 달려봐요."
        } else {
            // 일반 진행 중
            return "오늘도 한 스테이지씩 나아가요."
        }
    }
}
