import SwiftUI
import WidgetKit

struct CountdownWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CountdownEntry

    private var year: YearProgress { CountdownMath.year(of: entry.date) }
    private var targetDays: Int? { entry.targetDate.map { CountdownMath.days(from: entry.date, to: $0) } }
    private var targetTitle: String { "\(entry.targetName ?? "目標の日")まで" }

    var body: some View {
        content
            .environment(\.colorScheme, .dark)
            .containerBackground(CountdownPalette.background, for: .widget)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: year.fraction) {
                Text("残り")
            } currentValueLabel: {
                Text(verbatim: "\(year.left)")
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "今年の残り \(year.left)日").font(.headline).widgetAccentable()
                if let days = targetDays {
                    Text(verbatim: "\(targetTitle) \(CountdownMath.label(daysLeft: days))")
                        .lineLimit(1)
                } else {
                    ProgressView(value: year.fraction)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Text(verbatim: "今年の残り \(year.left)日")
        case .systemMedium:
            HStack(spacing: 16) {
                numbers
                YearDotsView(progress: year, columns: 25)
            }
            .foregroundStyle(.white)
        default:
            numbers
                .foregroundStyle(.white)
        }
    }

    /// 左上から：今年の残り、細い棒、目標の日まで（なければ経過の割合）
    private var numbers: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("今年の残り").font(.caption).foregroundStyle(.secondary)
            Text(verbatim: "\(year.left)日")
                .font(.system(size: 40, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .widgetAccentable()
            ProgressBar(fraction: year.fraction, height: 6)
            Spacer(minLength: 0)
            if let days = targetDays {
                Text(targetTitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Text(CountdownMath.label(daysLeft: days))
                    .font(.title3.bold())
                    .monospacedDigit()
                    .lineLimit(1)
            } else {
                Text(verbatim: "\(year.year)年の\(year.percentText)が経過")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

#Preview(as: .systemSmall) {
    CountdownWidget()
} timeline: {
    CountdownEntry(date: .now, targetName: "資格試験",
                   targetDate: Calendar.current.date(byAdding: .day, value: 75, to: .now))
}

#Preview(as: .systemMedium) {
    CountdownWidget()
} timeline: {
    CountdownEntry(date: .now, targetName: nil, targetDate: nil)
}
