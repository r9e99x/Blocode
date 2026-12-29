//
//  AppDatabase.swift
//  Blocode
//
//  Created by 조준희 on 12/29/26.
//

import Foundation
import SwiftData
import os

// MARK: - BlocodeSchemaV1
/// 저장소 구조 1판 — 앱스토어에 처음 나가는 구조 (진행 기록 + 사용자가 만든 맵)
///
/// 출시 뒤 모델을 바꿀 때: 지금 모델을 이 안에 그대로 복사해 두고 V2를 새로 만든 다음,
/// 두 판을 잇는 SchemaMigrationPlan을 AppDatabase.makeContainer에 넘길 것 → 쓰던 사람의 기록이 새 구조로 옮겨짐
/// (지금은 판이 하나뿐이라 옮기기 계획을 두지 않음)
enum BlocodeSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [StageProgress.self, CustomMap.self] }
}

// MARK: - AppDatabase
/// SwiftData 저장소를 여는 곳 — 연 저장소는 ProgressService가 들고 있고 앱 전체가 함께 씀
enum AppDatabase {

    /// 지금 쓰는 저장소 구조
    static let schema = Schema(versionedSchema: BlocodeSchemaV1.self)

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Blocode",
                                       category: "AppDatabase")

    /// 컨테이너 만들기 — 저장소를 열지 못하면(파일 손상 등) 앱을 끄지 않고 메모리 저장소로 대신함
    /// 원래 저장소 파일은 건드리지 않아 다음 실행에서 다시 열어 봄 (예전엔 fatalError라 켜자마자 꺼지고 계속 실행할 수 없었음)
    /// 대신 이번 실행의 기록은 앱을 끄면 사라짐 — usedFallback으로 알 수 있음
    static func makeContainer(configuration: ModelConfiguration) -> (container: ModelContainer, usedFallback: Bool) {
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
}
