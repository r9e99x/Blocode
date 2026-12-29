//
//  StorageTests.swift
//  BlocodeTests
//
//  Created by 조준희 on 12/29/26.
//
//  저장 구조를 바꿔도 쓰던 사람의 기록이 남는지 검증.
//  progress-v1.store: 구조 1판으로 만들어 둔 저장소 파일 — 다시 만들지 말 것 (예전 파일이라야 의미가 있음)

import Testing
import Foundation
import SwiftData
@testable import Blocode

/// 테스트 번들을 찾는 데만 씀
private final class BundleMarker {}

@Suite("저장소 구조")
struct StorageTests {

    @Test("1판으로 저장한 기록과 맵이 그대로 열리고, 이어서 저장됨")
    func oldStoreStillOpens() throws {
        let original = try #require(Bundle(for: BundleMarker.self).url(forResource: "progress-v1", withExtension: "store"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("v1-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("progress.store")
        try FileManager.default.copyItem(at: original, to: url)
        func open() -> ProgressService {
            ProgressService(configuration: ModelConfiguration(schema: AppDatabase.schema, url: url), defaults: isolatedDefaults())
        }

        let progress = open()
        #expect(!progress.failedToLoad)
        #expect(progress.results.count == 3)
        #expect(progress.stars(for: "ch1_stage1") == 3)
        #expect(progress.result(for: "ch1_stage2")?.bestBlockCount == 9)
        #expect(progress.isCleared("daily_20261229"))
        let map = try #require(CustomMapService(container: progress.modelContainer).maps.first)
        #expect(map.name == "예전 맵")
        #expect(map.stage?.mapData.goal == Position(x: 2, y: 0))

        #expect(progress.recordClear(stageId: "ch1_stage2", stars: 3, blockCount: 7))
        let again = open()
        #expect(again.results.count == 3)
        #expect(again.stars(for: "ch1_stage2") == 3)
    }

    @Test("모든 저장 항목이 iCloud 조건에 맞음 — 기본값이 있거나 비울 수 있고, 유니크 제약이 없음")
    func modelsMeetCloudKitRules() {
        #expect(AppDatabase.schema.entities.count == 2)
        for entity in AppDatabase.schema.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name)")
            for attribute in entity.attributes {
                #expect(attribute.isOptional || attribute.defaultValue != nil, "\(entity.name).\(attribute.name)에 기본값이 없음")
                #expect(!attribute.isUnique, "\(entity.name).\(attribute.name)")
            }
        }
    }

    @Test("UserDefaults 저장 키는 그대로여야 함 — 바뀌면 놓아 둔 코드·최고 풀이·배지·연속 일수를 못 찾음")
    func defaultsKeysAreStable() {
        let defaults = isolatedDefaults()
        let progress = ProgressService.makeForTesting(defaults: defaults)
        progress.recordClear(stageId: "ch1_stage1", stars: 3, blockCount: 4)
        progress.solutions.saveDraft([Block(type: .moveForward)], for: "ch1_stage1")
        progress.solutions.recordSolution([Block(type: .moveForward)], blockCount: 4, stars: 3, for: "ch1_stage1")
        progress.achievements.evaluate(progress.achievementStats(customMapCount: 0))
        for key in ["blocode_streak", "blocode_last_clear_date", "blocode_draft_ch1_stage1",
                    "blocode_best_ch1_stage1", "blocode_achievements"] {
            #expect(defaults.object(forKey: key) != nil, "\(key)")
        }
    }
}
