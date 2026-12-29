//
//  BlocodeWidget.swift
//  BlocodeWidget
//
//  Created by 조준희 on 12/3/26.
//

import WidgetKit
import SwiftUI

// MARK: - 타임라인

/// 위젯 한 장면 — 그리는 시각 + 앱이 저장해 둔 진행 요약 (앱을 아직 안 열어 요약이 없으면 nil)
struct BlocodeEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// 앱이 App Group에 저장한 요약을 읽어 지금과 다음 자정 두 장면을 만듦
/// (자정이 지나면 오늘의 퍼즐이 새로 바뀌고 연속이 끊길 수 있어서 그 시각에 다시 그림 — 진행이 바뀌면 앱이 새로 고침을 요청)
struct BlocodeProvider: TimelineProvider {

    func placeholder(in context: Context) -> BlocodeEntry {
        BlocodeEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (BlocodeEntry) -> Void) {
        // 위젯 고르는 화면에서만 저장된 값이 없을 때 예시 값으로 보여 줌
        completion(BlocodeEntry(date: .now, snapshot: WidgetSnapshot.load() ?? (context.isPreview ? .placeholder : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BlocodeEntry>) -> Void) {
        let snapshot = WidgetSnapshot.load()  // 없으면 안내 화면 — 앱을 한 번 열었다 나가면 앱이 새로 고침을 요청
        let calendar = Calendar.current
        let now = Date.now
        let midnight = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        let nextMidnight = calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight
        let entries = [BlocodeEntry(date: now, snapshot: snapshot),
                       BlocodeEntry(date: midnight, snapshot: snapshot)]
        completion(Timeline(entries: entries, policy: .after(nextMidnight)))
    }
}

// MARK: - 위젯

struct BlocodeWidget: Widget {
    let kind = "BlocodeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BlocodeProvider()) { entry in
            Group {
                if let snapshot = entry.snapshot {
                    BlocodeWidgetView(date: entry.date, snapshot: snapshot)
                } else {
                    EmptyWidgetView()
                }
            }
            .containerBackground(Color("WidgetBackground"), for: .widget)
        }
        .configurationDisplayName("Blocode")
        .description("연속 학습 일수와 이어서 할 스테이지, 오늘의·랜덤 퍼즐을 보여 줘요.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - 화면

/// 크기별 화면 — 작은: 연속·별 / 중간: + 이어서 하기·오늘의 퍼즐 / 잠금 화면: 연속 일수
struct BlocodeWidgetView: View {
    let date: Date
    let snapshot: WidgetSnapshot
    @Environment(\.widgetFamily) private var family

    // 앱과 같은 강조 색 (AppColors의 statFlameOrange·starGold·accentMint 값)
    static let flame = Color(red: 1.0, green: 0.55, blue: 0.30)
    private static let gold = Color(red: 0.95, green: 0.72, blue: 0.28)
    private static let mint = Color(red: 0.27, green: 0.72, blue: 0.58)

    private var streak: Int { snapshot.streak(on: date) }
    private var dailyCleared: Bool { snapshot.isDailyCleared(on: date) }

    var body: some View {
        switch family {
        case .systemMedium: medium
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        default: small
        }
    }

    // MARK: 작은 위젯 — 누르면 이어서 하기

    private var small: some View {
        streakSummary
            .widgetURL(WidgetLink.continueStage)
    }

    /// 불꽃 + 연속 일수(크게) + 별 — 작은 위젯과 중간 위젯 왼쪽 칸이 함께 씀
    private var streakSummary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "flame.fill")
                .font(.system(size: 22))
                .foregroundStyle(Self.flame)
            Spacer(minLength: 0)
            Text("\(streak)일째")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text("연속 학습")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Image(systemName: "star.fill").foregroundStyle(Self.gold)
                Text("\(snapshot.earnedStars)/\(snapshot.totalStars)")
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: 중간 위젯 — 왼쪽 요약 / 오른쪽 누를 수 있는 두 줄

    private var medium: some View {
        HStack(spacing: 14) {
            streakSummary
                .frame(width: 110)
            VStack(spacing: 8) {
                Link(destination: WidgetLink.continueStage) { continueRow }
                // 아래 줄은 반씩 — 오늘의 퍼즐 / 랜덤 퍼즐
                HStack(spacing: 8) {
                    Link(destination: WidgetLink.daily) { dailyCard }
                    Link(destination: WidgetLink.random) { randomCard }
                }
            }
        }
    }

    /// 이어서 하기 — 다음 스테이지 번호·이름 (모두 깼으면 축하 문구)
    private var continueRow: some View {
        rowCard(icon: "play.fill", iconColor: Self.mint,
                caption: snapshot.nextStageLabel.map { "이어서 하기 · \($0)" } ?? "모든 챕터 완료",
                title: snapshot.nextStageName ?? "챕터 둘러보기")
    }

    /// 퍼즐이 잠겨 있을 때의 안내 — 오늘의·랜덤 퍼즐 공용
    private static let dailyLockText = "챕터 \(WidgetSnapshot.dailyRequiredChapter) 완료 시"

    /// 오늘의 퍼즐 반 칸 — 잠김 / 완료 / 도전
    private var dailyCard: some View {
        let status = !snapshot.dailyUnlocked ? Self.dailyLockText : (dailyCleared ? "완료" : "도전")
        return halfCard(icon: snapshot.dailyUnlocked ? (dailyCleared ? "checkmark.seal.fill" : "sparkles") : "lock.fill",
                        iconColor: snapshot.dailyUnlocked ? Self.gold : .secondary,
                        status: status, title: "오늘의 퍼즐")
    }

    /// 랜덤 퍼즐 반 칸 — 오늘의 퍼즐과 같은 챕터를 깨면 열림 (홈의 퍼즐 카드와 같은 아이콘)
    private var randomCard: some View {
        halfCard(icon: snapshot.dailyUnlocked ? "dice.fill" : "lock.fill",
                 iconColor: snapshot.dailyUnlocked ? Self.mint : .secondary,
                 status: snapshot.dailyUnlocked ? "연습용" : Self.dailyLockText, title: "랜덤 퍼즐")
    }

    /// 반 칸 카드 — 위: 아이콘 + 상태 글자 / 아래: 제목 (폭이 좁아 위아래로 쌓음)
    private func halfCard(icon: String, iconColor: Color, status: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(iconColor)
                Text(status)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color("WidgetCard"))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// 오른쪽 칸 한 줄 — 아이콘 + 작은 설명 + 제목, 카드 바탕
    private func rowCard(icon: String, iconColor: Color, caption: String, title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(caption)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("WidgetCard"))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: 잠금 화면

    /// 동그라미 — 불꽃 + 연속 일수
    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 14))
                Text("\(streak)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
            }
        }
        .widgetURL(WidgetLink.continueStage)
    }

    /// 가로 막대 — 연속 일수 + 오늘의 퍼즐 상태
    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("\(streak)일째 연속", systemImage: "flame.fill")
                .font(.system(size: 14, weight: .semibold))
            Text(snapshot.dailyUnlocked ? (dailyCleared ? "오늘 퍼즐 완료" : "오늘의 퍼즐이 기다려요") : "★ \(snapshot.earnedStars)/\(snapshot.totalStars)")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(snapshot.dailyUnlocked && !dailyCleared ? WidgetLink.daily : WidgetLink.continueStage)
    }
}

/// 앱을 아직 한 번도 안 열어 보여 줄 기록이 없을 때 — 가짜 숫자 대신 안내 (누르면 앱이 열림)
struct EmptyWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "flame.fill").font(.system(size: 20))
            }
            .accessibilityLabel("Blocode 열기")
        case .accessoryRectangular:
            message
        default:
            VStack(spacing: 8) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(BlocodeWidgetView.flame)
                message
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var message: some View {
        Text("앱을 한 번 열면\n기록이 여기에 보여요")
            .font(.system(size: 13, weight: .medium))
            .minimumScaleFactor(0.8)
    }
}

// MARK: - Preview

#Preview(as: .systemSmall) {
    BlocodeWidget()
} timeline: {
    BlocodeEntry(date: .now, snapshot: .placeholder)
}

#Preview(as: .systemMedium) {
    BlocodeWidget()
} timeline: {
    BlocodeEntry(date: .now, snapshot: .placeholder)
}

#Preview("기록 없음", as: .systemSmall) {
    BlocodeWidget()
} timeline: {
    BlocodeEntry(date: .now, snapshot: nil)
}
