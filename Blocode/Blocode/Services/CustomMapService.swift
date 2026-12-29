//
//  CustomMapService.swift
//  Blocode
//
//  Created by 조준희 on 11/11/26.
//

import Foundation
import Observation
import SwiftData
import os

// MARK: - CustomMapService
/// 사용자가 만든 맵을 저장·불러오는 서비스
/// 저장 전에 MapValidator로 깰 수 있는 맵인지 확인하므로, 저장된 맵은 항상 플레이할 수 있음
/// 진행도(ProgressService)와 같은 컨테이너를 쓰지만 기록은 서로 섞이지 않음 — 진행도 초기화에도 맵은 남음
/// @Observable — 화면이 `maps`를 (ViewModel을 거쳐) 읽으면 저장·삭제 때 자동으로 다시 그려짐
@Observable
final class CustomMapService {

    /// 앱 전역에서 공유 — ProgressService가 소유한 단일 컨테이너를 사용
    static let shared = CustomMapService(container: ProgressService.shared.modelContainer)

    /// 맵 이름 최대 길이 — 바뀌지 않는 상수라 메인 액터 밖(저장 실패 문구 등)에서도 읽을 수 있게 둠
    nonisolated static let maxNameLength = 20

    /// 저장 실패 이유
    enum SaveError: LocalizedError, Equatable {
        case invalidName          // 이름이 비었거나 너무 김
        case invalidMap([String]) // 맵 검증 실패 — 사용자에게 보여 줄 문제 목록
        case invalidThresholds    // 별 기준이 올바르지 않음
        case storageFailed        // 저장소 오류

        var errorDescription: String? {
            switch self {
            case .invalidName: "맵 이름은 1~\(CustomMapService.maxNameLength)자로 입력해 주세요."
            case .invalidMap(let issues): issues.joined(separator: "\n")
            case .invalidThresholds: "별 기준이 올바르지 않아요."
            case .storageFailed: "맵을 저장하지 못했어요. 잠시 후 다시 시도해 주세요."
            }
        }
    }

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Blocode",
                                category: "CustomMapService")

    /// 컨테이너를 함께 들고 있어야 컨텍스트가 유지됨
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    /// 저장된 맵 — 최근에 고친 순서
    private(set) var maps: [CustomMap] = []

    init(container: ModelContainer) {
        self.container = container
        reload()
    }

    // MARK: - 읽기

    /// 저장소에서 맵 목록을 다시 읽어 미러를 갱신 — 읽지 못하면 이전 목록을 유지 (만든 맵이 모두 사라진 것처럼 보이지 않게)
    func reload() {
        let descriptor = FetchDescriptor<CustomMap>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        do {
            maps = try context.fetch(descriptor)
        } catch {
            logger.error("맵 목록 읽기 실패: \(String(describing: error), privacy: .public)")
        }
    }

    /// 번호로 맵 찾기
    func map(withID id: UUID) -> CustomMap? {
        maps.first { $0.id == id }
    }

    // MARK: - 쓰기

    /// 맵 저장 — id가 있고 저장된 맵이면 고치고, 아니면 새로 만듦
    /// - Throws: SaveError — 저장된 내용은 바뀌지 않음
    ///   타입 지정 throws(Swift 6): 이 함수는 SaveError만 던진다고 컴파일러가 보장해서, 받는 쪽이 종류별로 정확히 나눠 처리할 수 있음
    @discardableResult
    func save(id: UUID? = nil, name: String, map: MapData, palette: [BlockType],
              thresholds: StarThresholds) throws(SaveError) -> CustomMap {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...Self.maxNameLength).contains(trimmed.count) else { throw SaveError.invalidName }

        let validation = MapValidator.validate(map, palette: palette)
        guard validation.isValid else { throw SaveError.invalidMap(validation.issues) }

        guard thresholds.threeStar > 0, thresholds.threeStar <= thresholds.twoStar else {
            throw SaveError.invalidThresholds
        }

        let saved: CustomMap
        if let id, let existing = self.map(withID: id) {
            existing.update(name: trimmed, map: map, palette: palette, thresholds: thresholds)
            saved = existing
        } else {
            saved = CustomMap.make(name: trimmed, map: map, palette: palette, thresholds: thresholds)
            context.insert(saved)
        }

        do {
            try context.save()
        } catch {
            logger.error("맵 저장 실패: \(String(describing: error), privacy: .public)")
            context.rollback()
            reload()
            throw SaveError.storageFailed
        }
        reload()
        return saved
    }

    /// 맵 삭제
    /// - Returns: 지웠으면 true — 실패하면 맵이 목록에 그대로 남음
    @discardableResult
    func delete(_ map: CustomMap) -> Bool {
        let id = map.id
        do {
            // 번호로 지우는 방식을 씀 — context.delete(map)은 저장에 실패해 되돌려도 다시 읽을 때 그 맵이 빠져서, 앱을 다시 켤 때까지 사라진 것처럼 보임
            try context.delete(model: CustomMap.self, where: #Predicate { $0.id == id })
            try context.save()
        } catch {
            logger.error("맵 삭제 실패: \(String(describing: error), privacy: .public)")
            context.rollback()
            reload()
            return false
        }
        // 다시 읽지 않고 목록에서 바로 뺌 — 읽기에 실패해 이전 목록이 남으면 지워진 맵을 화면이 건드리게 됨
        maps.removeAll { $0 === map }
        return true
    }
}
