//
//  UITestMode.swift
//  Blocode
//
//  Created by 조준희 on 12/29/26.
//

import Foundation

// MARK: - UITestMode
/// 화면 테스트(BlocodeUITests)로 켜졌는지 — 실행 인자 "-uiTest"가 있으면 처음 설치한 것 같은 빈 상태로 켜짐
/// 진행도는 메모리에만 두고 설정·코드·배지는 따로 둔 저장소를 써서, 테스트를 돌려도 쓰던 사람의 기록에 닿지 않음
enum UITestMode {

    #if DEBUG
    static let isOn = ProcessInfo.processInfo.arguments.contains("-uiTest")
    #else
    static let isOn = false  // 앱스토어에 나가는 앱에서는 켤 수 없음
    #endif

    /// 앱이 쓰는 UserDefaults — 화면 테스트면 켤 때마다 비우는 테스트 전용 저장소
    static let defaults: UserDefaults = {
        let name = "uiTest"
        guard isOn, let testing = UserDefaults(suiteName: name) else { return .standard }
        testing.removePersistentDomain(forName: name)
        return testing
    }()
}
