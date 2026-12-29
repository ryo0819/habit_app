import AppIntents
import SwiftUI
import WidgetKit

/// ホーム画面・ロック画面の「残り日数」ウィジェット。
/// アプリのデータは読まない（App Group が要らないので、無料の Apple ID でも入れられる）。
/// 目標の日は、ウィジェットを長押しして「ウィジェットを編集」で決める。
@main
struct CountdownWidgetBundle: WidgetBundle {
    var body: some Widget {
        CountdownWidget()
    }
}

struct CountdownWidget: Widget {
    let kind = "CountdownWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: CountdownConfigIntent.self,
                               provider: CountdownProvider()) { entry in
            CountdownWidgetView(entry: entry)
        }
        .configurationDisplayName("残り日数")
        .description("今年の残り日数と、決めた日までの日数を出します。")
        .supportedFamilies([.systemSmall, .systemMedium,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

/// 「ウィジェットを編集」で出る設定
struct CountdownConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "残り日数"
    static let description = IntentDescription("目標の名前と日を決めると、その日までの日数も出します。")

    @Parameter(title: "目標の名前")
    var targetName: String?

    @Parameter(title: "目標の日")
    var targetDate: Date?
}

struct CountdownEntry: TimelineEntry {
    let date: Date
    let targetName: String?
    let targetDate: Date?
}

struct CountdownProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CountdownEntry {
        CountdownEntry(date: .now, targetName: nil, targetDate: nil)
    }

    func snapshot(for configuration: CountdownConfigIntent, in context: Context) async -> CountdownEntry {
        entry(at: .now, configuration)
    }

    /// 今と、この先7日ぶんの深夜0時。最後まで来たら作り直してもらう。
    func timeline(for configuration: CountdownConfigIntent, in context: Context) async -> Timeline<CountdownEntry> {
        let now = Date.now
        let dates = [now] + CountdownMath.nextMidnights(after: now, count: 7)
        return Timeline(entries: dates.map { entry(at: $0, configuration) }, policy: .atEnd)
    }

    private func entry(at date: Date, _ configuration: CountdownConfigIntent) -> CountdownEntry {
        let name = configuration.targetName?.trimmingCharacters(in: .whitespaces)
        return CountdownEntry(date: date,
                              targetName: (name?.isEmpty ?? true) ? nil : name,
                              targetDate: configuration.targetDate)
    }
}
