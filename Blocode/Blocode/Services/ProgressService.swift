//
//  ProgressService.swift
//  Blocode
//
//  Created by 조준희 on 5/10/26.
//

import Foundation
import Observation
import SwiftData
import os

// MARK: - StageResult
/// 스테이지 하나의 클리어 기록을 뷰에 전달하기 위한 경량 값 타입(DTO)
/// 실제 영속 저장은 SwiftData의 `StageProgress` 모델이 담당하며,
/// 이 구조체는 SwiftData 모델을 뷰가 그대로 쓰지 않도록 감싸는 읽기 전용 미러임
struct StageResult {
    var isCleared: Bool       // 클리어 여부
    var stars: Int            // 획득 별 수 0~3
    var bestBlockCount: Int   // 지금까지 사용한 최소 블럭 수
}

// MARK: - ProgressService
/// 스테이지 클리어 기록을 SwiftData(`StageProgress`)에 저장/불러오는 서비스
/// 화면은 직접 쓰지 않고 각 ViewModel이 주입받아 사용 (앱은 `shared`, 테스트는 메모리 저장소)
///
/// 설계 메모:
/// - 저장소는 SwiftData이지만, 외부 공개 API는 기존(UserDefaults 시절)과 100% 동일하게 유지함
/// - SwiftData 모델 변화를 뷰가 즉시 감지하도록, 메모리 미러(`results`)를
///   관찰 대상(@Observable)으로 두고 쓰기 후 매번 다시 채움(=동기 읽기 API 유지)
/// - 화면은 ViewModel을 거쳐 `results`·`streak`를 읽고, Observation이 그 읽기를 추적해 자동 갱신
/// - 모든 호출은 메인 스레드 가정(뷰 body / MainActor.run / 설정 화면) →
///   SwiftData `mainContext`를 안전하게 사용
///
/// iCloud 동기화: 현재 의도적으로 비활성(CloudKit 미연결). Apple Developer
/// 등록이 필요한 기능이라, 등록 완료 후 ModelConfiguration에 CloudKit
/// 컨테이너를 연결하면 별도 코드 변경 없이 동기화가 활성화됨.
@Observable
final class ProgressService {

    // MARK: 싱글톤
    static let shared = ProgressService()

    /// 저장 오류 로그 — print 대신 os.Logger 사용 (릴리즈 빌드에서도 Console.app에서 필터링 가능)
    /// static: 저장소를 만드는 도중(init 안, 모든 속성이 정해지기 전)에도 로그를 남길 수 있게 함
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Blocode",
                                       category: "ProgressService")

    // MARK: SwiftData 컨테이너 / 컨텍스트
    /// 앱 전역에서 공유하는 단일 ModelContainer
    /// (BlocodeApp의 `.modelContainer(...)`도 이 인스턴스를 주입받아 사용 →
    ///  스토어가 하나로 일원화되고, 추후 커스텀 맵 @Query도 같은 컨테이너 사용)
    let modelContainer: ModelContainer
    /// 메인 스레드 전용 컨텍스트 (모든 호출이 메인이라 안전)
    private var context: ModelContext { modelContainer.mainContext }

    /// 저장된 기록을 불러오지 못한 채 켜졌는지 — 저장소를 열지 못해 메모리 저장소로 대신했거나, 열었지만 읽지 못함
    /// 앱이 켜질 때 사용자에게 알리는 데 씀 (알리지 않으면 기록이 모두 사라진 것처럼 보임)
    private(set) var failedToLoad: Bool

    // MARK: 관찰 대상 — 뷰가 감지하는 진행도 미러
    /// key: stageId (예: "ch1_stage1"), value: StageResult
    /// SwiftData가 원본(source of truth)이고, 이 딕셔너리는 읽기 가속용 미러
    private(set) var results: [String: StageResult] = [:]

    // 연속 클리어 일수 — 단일 스칼라값이라 SwiftData가 아닌 UserDefaults 유지
    // (관계형 데이터가 아니고 작아서, 작은 설정성 값은 UserDefaults가 적합)
    private(set) var streak: Int = 0

    /// 오늘(하루의 시작) — 날짜가 바뀌면 refreshToday()가 고쳐서, 이 값을 읽는 홈 화면이 새 날짜로 다시 그려짐
    private(set) var today = Calendar.current.startOfDay(for: .now)

    // UserDefaults 저장 키 (streak 전용)
    private let streakKey        = "blocode_streak"
    private let lastClearDateKey = "blocode_last_clear_date"

    /// streak 저장소 — 테스트는 격리된 UserDefaults를 주입
    private let defaults: UserDefaults

    // MARK: 초기화

    /// 초기화 시 SwiftData 컨테이너를 생성하고 저장된 진행도를 미러로 로드
    /// 앱은 항상 기본값(영구 저장)인 `shared`를 쓰고, 테스트만 메모리 저장소(또는 직접 만든 저장소 설정)와 격리된 UserDefaults를 주입
    init(isStoredInMemoryOnly: Bool = false, configuration: ModelConfiguration? = nil,
         defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // 진행도와 사용자 맵 모델을 한 스키마로 컨테이너 생성 (진행도 초기화는 StageProgress만 지움)
        let schema = Schema([StageProgress.self, CustomMap.self])
        let config = configuration ?? ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: isStoredInMemoryOnly  // 기본값 false = 영구 저장 (앱 종료 후에도 유지)
            // 주의: iCloud 동기화 시 여기에 cloudKitDatabase 옵션 추가 예정
            //       (Apple Developer 등록 필요 → 현재는 비활성)
        )
        let opened = Self.makeContainer(schema: schema, configuration: config)
        modelContainer = opened.container
        failedToLoad = opened.usedFallback

        // SwiftData → 메모리 미러 채우기
        reloadMirror()
        refreshToday()
    }

    /// 컨테이너 만들기 — 저장소를 열지 못하면(파일 손상 등) 앱을 끄지 않고 메모리 저장소로 대신함
    /// 원래 저장소 파일은 건드리지 않아 다음 실행에서 다시 열어 봄 (예전엔 fatalError라 켜자마자 꺼지고 계속 실행할 수 없었음)
    /// 대신 이번 실행의 기록은 앱을 끄면 사라짐 — usedFallback으로 알 수 있음
    static func makeContainer(schema: Schema, configuration: ModelConfiguration)
        -> (container: ModelContainer, usedFallback: Bool) {
        do {
            return (try ModelContainer(for: schema, configurations: [configuration]), false)
        } catch {
            logger.error("진행도 저장소를 열지 못해 메모리 저장소로 실행: \(String(describing: error), privacy: .public)")
            do {
                let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                return (try ModelContainer(for: schema, configurations: [memory]), true)
            } catch {
                // 메모리 저장소까지 만들 수 없으면 실행할 방법이 없음 (사실상 일어나지 않는 경우)
                fatalError("메모리 저장소도 만들 수 없음: \(error)")
            }
        }
    }

    /// 오늘 날짜와 화면에 보일 연속 일수를 다시 계산 — 앱을 켤 때, 다시 화면에 올라올 때, 켜 둔 채 자정을 넘겼을 때 부름
    /// (앱을 끄지 않고 이틀 넘게 백그라운드에 두면 켤 때 계산한 값이 남아 끊긴 기록이 그대로 보였음)
    /// 끊긴 기록은 다음 클리어 전까지 0으로 표시 — 저장값은 클리어 때만 갱신
    func refreshToday(now: Date = .now) {
        today = Calendar.current.startOfDay(for: now)
        streak = isStreakBroken ? 0 : defaults.integer(forKey: streakKey)
    }

    /// 마지막으로 스테이지를 깬 시각 — 홈 화면 위젯이 날짜가 지나 연속이 끊겼는지 스스로 판단할 때 씀
    var lastClearDate: Date? {
        defaults.object(forKey: lastClearDateKey) as? Date
    }

    /// 마지막 클리어가 그저께 이전이면 연속이 끊긴 상태
    private var isStreakBroken: Bool {
        guard let lastDate = defaults.object(forKey: lastClearDateKey) as? Date else { return false }
        let last = Calendar.current.startOfDay(for: lastDate)
        return (Calendar.current.dateComponents([.day], from: last, to: today).day ?? 0) >= 2
    }

    // MARK: - 미러 동기화

    /// SwiftData에 저장된 모든 StageProgress를 읽어 `results` 미러를 재구성
    /// 읽지 못하면 미러를 그대로 두고 failedToLoad로 알림
    private func reloadMirror() {
        let all: [StageProgress]
        do {
            all = try context.fetch(FetchDescriptor<StageProgress>())
        } catch {
            Self.logger.error("진행도 읽기 실패(reloadMirror): \(String(describing: error), privacy: .public)")
            failedToLoad = true
            return
        }
        var dict: [String: StageResult] = [:]
        for p in all {
            dict[p.stageId] = StageResult(
                isCleared: p.isCleared,
                stars: p.stars,
                bestBlockCount: p.bestBlockCount
            )
        }
        results = dict  // 관찰 대상 할당 → 뷰 갱신
    }

    // MARK: - 읽기

    /// 특정 스테이지의 클리어 기록 반환 (없으면 nil)
    func result(for stageId: String) -> StageResult? {
        results[stageId]
    }

    /// 특정 스테이지가 클리어됐는지 여부 반환 (기록 없으면 false)
    func isCleared(_ stageId: String) -> Bool {
        results[stageId]?.isCleared ?? false
    }

    /// 특정 스테이지의 현재 별점 반환 (0~3, 기록 없으면 0)
    func stars(for stageId: String) -> Int {
        results[stageId]?.stars ?? 0
    }

    /// 특정 챕터의 총 획득 별점 합산
    /// - Parameters:
    ///   - chapter: 챕터 번호
    ///   - stageCount: 챕터 내 스테이지 총 개수
    func totalStars(chapter: Int, stageCount: Int) -> Int {
        Self.stageIDs(chapter: chapter, count: stageCount).reduce(0) { $0 + stars(for: $1) }
    }

    // MARK: - 잠금 조건

    /// 스테이지 잠금 여부 확인 (false = 플레이 가능)
    func isLocked(chapter: Int, stageNumber: Int) -> Bool {
        // 1스테이지는 항상 개방
        if stageNumber == 1 { return false }

        // 모든 스테이지(종합 포함)는 직전 스테이지를 클리어하면 개방
        // 스테이지가 순차 진행이므로 "직전 클리어" = "이전 스테이지 전부 클리어"와 동일
        let prevId = Stage.makeID(chapter: chapter, number: stageNumber - 1)
        return !isCleared(prevId)
    }

    // MARK: - 홈 화면용 헬퍼

    /// 전체 획득 별 수 (모든 챕터 합산)
    func totalEarnedStars(chapters: [ChapterInfo] = ChapterCatalog.all) -> Int {
        chapters.reduce(0) { total, ch in
            total + totalStars(chapter: ch.id, stageCount: ch.stageCount)
        }
    }

    /// 완료된 챕터 수 (해당 챕터의 모든 스테이지를 클리어한 경우)
    func completedChapterCount(chapters: [ChapterInfo] = ChapterCatalog.all) -> Int {
        chapters.filter { ch in
            let ids = Self.stageIDs(chapter: ch.id, count: ch.stageCount)
            return !ids.isEmpty && ids.allSatisfy(isCleared)
        }.count
    }

    /// 챕터 해금 여부 — 진행 규칙(아래 static 함수)에 현재 진행도를 넘겨 계산
    func isChapterUnlocked(_ chapter: ChapterInfo, chapters: [ChapterInfo] = ChapterCatalog.all) -> Bool {
        Self.isChapterUnlocked(chapter, chapters: chapters, results: results)
    }

    /// 기능 해금 여부 — 필요한 챕터를 모두 클리어했는지
    func isUnlocked(_ feature: UnlockableFeature, chapters: [ChapterInfo] = ChapterCatalog.all) -> Bool {
        Self.isChapterCompleted(feature.requiredChapter, chapters: chapters, results: results)
    }

    /// 챕터의 모든 스테이지를 클리어했는지 (별 수 무관, 스테이지가 없는 챕터는 false)
    static func isChapterCompleted(_ number: Int, chapters: [ChapterInfo],
                                   results: [String: StageResult]) -> Bool {
        guard let chapter = chapters.first(where: { $0.number == number }) else { return false }
        let ids = stageIDs(chapter: number, count: chapter.stageCount)
        return !ids.isEmpty && ids.allSatisfy { results[$0]?.isCleared ?? false }
    }

    /// 홈 "이어서 하기"가 보낼 스테이지 — 진행 규칙(아래 static 함수)에 현재 진행도를 넘겨 계산
    func nextStage(chapters: [ChapterInfo] = ChapterCatalog.all) -> (chapter: Int, stage: Int)? {
        Self.nextStage(chapters: chapters, results: results)
    }

    /// 챕터에 든 스테이지 ID 목록 (1번부터) — 스테이지가 없으면 빈 목록
    /// 별 합계·클리어 여부처럼 "챕터의 스테이지를 훑는" 계산이 모두 이 목록을 씀
    static func stageIDs(chapter: Int, count: Int) -> [String] {
        guard count > 0 else { return [] }
        // 카탈로그 챕터는 미리 만든 표를 그대로 씀 — 화면을 그릴 때마다 문자열 104개를 새로 만들지 않음
        if let ids = catalogStageIDs[chapter], ids.count == count { return ids }
        return (1...count).map { Stage.makeID(chapter: chapter, number: $0) }
    }

    /// 챕터 번호 → 그 챕터의 스테이지 ID 목록 (ChapterCatalog 기준, 처음 쓸 때 한 번만 만듦)
    private static let catalogStageIDs: [Int: [String]] = Dictionary(uniqueKeysWithValues: ChapterCatalog.all.map { chapter in
        (chapter.number, chapter.stageCount > 0 ? (1...chapter.stageCount).map { Stage.makeID(chapter: chapter.number, number: $0) } : [])
    })

    // MARK: - 진행 규칙 (순수 함수)
    // 저장소(SwiftData) 없이 진행도 딕셔너리만으로 계산 → 실제 진행도를 건드리지 않고 테스트 가능

    /// 챕터 해금 조건 (B안) — 아래 두 조건을 모두 만족해야 해금 (AND)
    ///   1. 이전 챕터 총 별점이 requiredStarsFromPrev 이상
    ///   2. 이전 챕터 마지막 스테이지(종합)를 클리어 (별 수 무관)
    static func isChapterUnlocked(_ chapter: ChapterInfo, chapters: [ChapterInfo],
                                  results: [String: StageResult]) -> Bool {
        if chapter.number == 1 { return true }               // 챕터 1은 항상 열림
        guard chapter.stageCount > 0 else { return false }   // 스테이지 없으면 항상 잠김
        guard let prev = chapters.first(where: { $0.number == chapter.number - 1 }),
              prev.stageCount > 0 else { return false }
        let prevStars = stageIDs(chapter: prev.number, count: prev.stageCount).reduce(0) { $0 + (results[$1]?.stars ?? 0) }
        let finalCleared = results[Stage.makeID(chapter: prev.number, number: prev.stageCount)]?.isCleared ?? false
        return prevStars >= chapter.requiredStarsFromPrev && finalCleared
    }

    /// 이어서 할 다음 스테이지 — 첫 번째 미클리어 스테이지 (모두 완료면 nil)
    /// 다음 챕터가 잠겨 있으면(이전 챕터는 다 깼지만 별이 부족) 그 챕터로 보내지 않고,
    /// 이전 챕터에서 별 3개 미만인 첫 스테이지로 보내 별 모으기를 유도 — 홈 버튼이 챕터 잠금을 우회하지 못하게 함
    static func nextStage(chapters: [ChapterInfo],
                          results: [String: StageResult]) -> (chapter: Int, stage: Int)? {
        for ch in chapters {
            guard ch.stageCount > 0 else { continue }  // 빈 챕터는 건너뜀 (존재하지 않는 스테이지 반환 방지)

            if !isChapterUnlocked(ch, chapters: chapters, results: results) {
                // 여기까지 왔다면 이전 챕터는 전부 클리어된 상태 → 잠긴 이유는 별 부족
                guard let prev = chapters.first(where: { $0.number == ch.number - 1 }) else { return nil }
                let lowStar = (1...prev.stageCount).first { stageNum in
                    (results[Stage.makeID(chapter: prev.number, number: stageNum)]?.stars ?? 0) < 3
                }
                return (prev.number, lowStar ?? prev.stageCount)
            }

            // 해금된 챕터의 첫 미클리어 스테이지 — 앞 스테이지가 전부 클리어라 항상 플레이 가능
            if let stageNum = (1...ch.stageCount).first(where: { results[Stage.makeID(chapter: ch.number, number: $0)]?.isCleared != true }) {
                return (ch.number, stageNum)
            }
        }
        return nil
    }

    // MARK: - 쓰기

    /// 스테이지 클리어 기록 저장 (별점/블럭수가 기존보다 좋을 때만 갱신)
    /// SwiftData에 upsert(있으면 갱신, 없으면 생성) 후 미러를 다시 채움
    /// - Returns: 저장됐으면 true — 실패하면 별과 연속 일수를 바꾸지 않고, 클리어 화면이 사용자에게 알림
    @discardableResult
    func recordClear(stageId: String, stars: Int, blockCount: Int) -> Bool {
        do {
            // 동일 stageId의 기존 기록 조회 — 읽지 못했을 때 새로 만들면 같은 스테이지 기록이 두 개가 되므로 여기서 멈춤
            let descriptor = FetchDescriptor<StageProgress>(
                predicate: #Predicate { $0.stageId == stageId }
            )
            let progress: StageProgress
            if let existing = try context.fetch(descriptor).first {
                progress = existing
            } else {
                // 신규 기록 생성 후 컨텍스트에 삽입
                progress = StageProgress(stageId: stageId)
                context.insert(progress)
            }

            // 더 좋은 기록(별 최댓값 / 블럭 최솟값)으로만 갱신 — 기존 로직과 동일
            progress.update(stars: stars, blockCount: blockCount)
            try context.save()

            // 메모리 미러는 바뀐 한 줄만 고침 → 관찰 대상 변경으로 뷰 자동 갱신
            // (예전엔 저장할 때마다 진행도 전체를 다시 읽어 딕셔너리를 새로 만들었음 — 개발자 해금처럼 연달아 저장하면 매번 전체를 읽었음)
            results[stageId] = StageResult(isCleared: progress.isCleared, stars: progress.stars,
                                           bestBlockCount: progress.bestBlockCount)
            // 연속 일수 갱신
            updateStreak()
            return true
        } catch {
            Self.logger.error("진행도 저장 실패(recordClear): \(String(describing: error), privacy: .public)")
            // 되돌리지 않고 남겨 두면 다음 저장 때 같은 기록이 두 개로 저장됨 (저장 공간이 꽉 찬 디스크에서 확인)
            context.rollback()
            return false
        }
    }

    /// 해당 날짜에 스테이지를 하나라도 클리어했는지 — 복습 알림이 오늘 알릴지 정하는 데 사용
    func hasCleared(on date: Date, calendar: Calendar = .current) -> Bool {
        guard let last = defaults.object(forKey: lastClearDateKey) as? Date else { return false }
        return calendar.isDate(last, inSameDayAs: date)
    }

    /// 오늘 처음 클리어 시 streak 증가, 하루 넘기면 리셋
    private func updateStreak() {
        let today = Calendar.current.startOfDay(for: Date())
        let lastDate = defaults.object(forKey: lastClearDateKey) as? Date
        let lastDay  = lastDate.map { Calendar.current.startOfDay(for: $0) }

        if lastDay == today {
            // 오늘 이미 클리어 기록 있음 — streak 유지
            return
        } else if let last = lastDay,
                  Calendar.current.dateComponents([.day], from: last, to: today).day == 1 {
            // 어제 클리어 — 연속 증가
            streak += 1
        } else {
            // 하루 이상 비었음 — 리셋
            streak = 1
        }
        defaults.set(today, forKey: lastClearDateKey)
        defaults.set(streak, forKey: streakKey)
    }

    // MARK: - 개발자 전용 (설정 화면 개발자 섹션 — 테스트 편의)

    /// 지정 챕터까지(포함) 모든 스테이지를 3별로 강제 클리어 처리 — 정식 플레이 경로를 건너뛰고
    /// 진행 기록을 직접 기록해 해당 챕터를 바로 플레이 가능한 상태로 만듦
    /// (chapter/stage 잠금 조건이 전부 "직전 스테이지·직전 챕터 클리어" 기준이라, 1번 챕터부터
    ///  순서대로 전부 기록해야 목표 챕터까지 해금 체인이 끊기지 않음)
    func devUnlock(throughChapter chapterNumber: Int, chapters: [ChapterInfo] = ChapterCatalog.all) {
        for ch in chapters where ch.id <= chapterNumber {
            guard ch.stageCount > 0 else { continue }
            for stageNum in 1...ch.stageCount {
                recordClear(stageId: Stage.makeID(chapter: ch.id, number: stageNum), stars: 3, blockCount: 1)
            }
        }
    }

    // MARK: - 스테이지별 마지막 코드 (자동 저장)
    // 게임 화면을 나갔다 와도 놓아 둔 블럭이 그대로 남도록 스테이지마다 JSON으로 저장
    // (SwiftData 모델에 칸을 늘리면 기존 저장소 이전이 필요해서, 작은 값인 이 기록은 UserDefaults에 둠)

    private let draftKeyPrefix = "blocode_draft_"

    /// 저장해 둔 마지막 코드 — 없거나 읽을 수 없으면 nil
    func draft(for stageID: String) -> [Block]? {
        guard let data = defaults.data(forKey: draftKeyPrefix + stageID) else { return nil }
        return try? JSONDecoder().decode([Block].self, from: data)
    }

    /// 마지막 코드 저장 — 빈 코드면 기록을 지움
    func saveDraft(_ blocks: [Block], for stageID: String) {
        let key = draftKeyPrefix + stageID
        guard !blocks.isEmpty, let data = try? JSONEncoder().encode(blocks) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }

    // MARK: - 스테이지별 내 최고 풀이
    // 클리어한 풀이 중 가장 좋은 것(별이 많고, 같으면 블럭이 적은 것)을 저장 — 챕터 화면의 "내 풀이 보기"가 보여 줌

    private let bestKeyPrefix = "blocode_best_"

    /// 저장해 둔 최고 풀이 — 아직 깬 적이 없거나 읽을 수 없으면 nil
    func bestSolution(for stageID: String) -> BestSolution? {
        guard let data = defaults.data(forKey: bestKeyPrefix + stageID) else { return nil }
        return try? JSONDecoder().decode(BestSolution.self, from: data)
    }

    /// 클리어한 풀이 기록 — 별이 더 많거나, 별이 같고 블럭이 같거나 적으면 바꿔 넣음 (같은 블럭 수면 최근 풀이)
    func recordSolution(_ blocks: [Block], blockCount: Int, stars: Int, for stageID: String) {
        if let old = bestSolution(for: stageID),
           old.stars > stars || (old.stars == stars && old.blockCount < blockCount) { return }
        guard let data = try? JSONEncoder().encode(BestSolution(blocks: blocks, blockCount: blockCount, stars: stars))
        else { return }
        defaults.set(data, forKey: bestKeyPrefix + stageID)
    }

    /// 저장해 둔 코드와 최고 풀이를 모두 지움 — 진행도 초기화 때 함께
    private func removeAllDrafts() {
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix(draftKeyPrefix) || key.hasPrefix(bestKeyPrefix) {
            defaults.removeObject(forKey: key)
        }
    }

    // MARK: - 업적 배지
    // 판정은 진행 기록으로 그때그때 계산하고, 한 번 얻은 배지와 날짜만 저장 — 연속 일수가 끊겨도 얻은 배지는 유지

    private let achievementsKey = "blocode_achievements"

    /// 얻은 배지와 얻은 시각 (배지 원시값 → 시각)
    private var unlockedAchievements: [String: Date] {
        get { defaults.dictionary(forKey: achievementsKey) as? [String: Date] ?? [:] }
        set { defaults.set(newValue, forKey: achievementsKey) }
    }

    /// 업적 판정용 수치 — 챕터 스테이지·오늘의 퍼즐 기록과 연속 일수, 만든 맵 수
    func achievementStats(customMapCount: Int) -> AchievementStats {
        let chapters = ChapterCatalog.all
        let stageIDs = chapters.flatMap { Self.stageIDs(chapter: $0.id, count: $0.stageCount) }
        let functionChapter = ChapterCatalog.chapter(4)
        let functionIDs = functionChapter.map { Self.stageIDs(chapter: $0.id, count: $0.stageCount) } ?? []
        return AchievementStats(
            clearedStages: stageIDs.filter(isCleared).count,
            completedChapters: completedChapterCount(chapters: chapters),
            chapterCount: chapters.count,
            earnedStars: totalEarnedStars(chapters: chapters),
            totalStars: chapters.reduce(0) { $0 + $1.maxStars },
            streak: streak,
            functionChapterThreeStars: functionIDs.filter { stars(for: $0) == 3 }.count,
            functionChapterStageCount: functionIDs.count,
            dailyClears: results.filter { $0.key.hasPrefix(PuzzleGenerator.dailyIDPrefix) && $0.value.isCleared }.count,
            customMaps: customMapCount,
            threeStarStages: stageIDs.filter { stars(for: $0) == 3 }.count,
            stageCount: stageIDs.count
        )
    }

    /// 새로 조건을 채운 배지를 저장하고 돌려줌 — 클리어 화면이 "새 배지" 알림에 씀 (이미 얻은 배지는 다시 안 나옴)
    @discardableResult
    func evaluateAchievements(customMapCount: Int, now: Date = .now) -> [Achievement] {
        let stats = achievementStats(customMapCount: customMapCount)
        var unlocked = unlockedAchievements
        let newOnes = Achievement.allCases.filter { unlocked[$0.rawValue] == nil && $0.isMet(stats) }
        guard !newOnes.isEmpty else { return [] }
        for achievement in newOnes { unlocked[achievement.rawValue] = now }
        unlockedAchievements = unlocked
        return newOnes
    }

    /// 업적 화면용 — 배지마다 진행 수치와 얻은 시각
    func achievementStatuses(customMapCount: Int) -> [AchievementStatus] {
        let stats = achievementStats(customMapCount: customMapCount)
        let unlocked = unlockedAchievements
        return Achievement.allCases.map { achievement in
            let value = achievement.progress(stats)
            return AchievementStatus(achievement: achievement, current: min(value.current, value.goal),
                                     goal: value.goal, unlockedAt: unlocked[achievement.rawValue])
        }
    }

    // MARK: - 진행도 초기화 (설정 화면 / 테스트 편의)

    /// 모든 스테이지 클리어 기록 초기화 — SwiftData에서도 전부 삭제
    /// (streak는 기존 동작과 동일하게 건드리지 않음)
    /// - Returns: 지웠으면 true — 실패하면 아무것도 지우지 않음 (기록은 남았는데 풀이와 배지만 사라지지 않게)
    @discardableResult
    func resetAll() -> Bool {
        // SwiftData의 StageProgress 전체 삭제
        do {
            try context.delete(model: StageProgress.self)
            try context.save()
        } catch {
            Self.logger.error("진행도 초기화 실패(resetAll): \(String(describing: error), privacy: .public)")
            context.rollback()
            return false
        }
        // 메모리 미러 비우기 → 관찰 대상 변경으로 뷰 자동 갱신
        results = [:]
        removeAllDrafts()  // 스테이지에 놓아 둔 코드와 최고 풀이도 함께 비움
        defaults.removeObject(forKey: achievementsKey)  // 얻은 배지도 함께
        return true
    }
}

// MARK: - BestSolution
/// 스테이지의 내 최고 풀이 — 블럭과 그때의 블럭 수·별
nonisolated struct BestSolution: Codable {
    let blocks: [Block]
    let blockCount: Int
    let stars: Int
}

// MARK: - UnlockableFeature
/// 처음엔 잠겨 있다가 특정 챕터를 모두 클리어하면 열리는 기능
enum UnlockableFeature {
    case dailyPuzzle  // 일일·랜덤 퍼즐 (+ 복습 알림)
    case customMaps   // 나만의 맵 (맵 만들기)

    /// 모든 스테이지를 클리어해야 하는 챕터 번호
    var requiredChapter: Int {
        switch self {
        case .dailyPuzzle: 3
        case .customMaps: 5
        }
    }
}
