import SwiftUI

/// 上部の週の帯。日付を選ぶと下のタイムラインがその日になる。
struct WeekStripView: View {
    @Binding var selected: Date
    /// その日の達成度（0〜1）
    let ratio: (Date) -> Double

    private let calendar = Calendar.current

    var body: some View {
        let today = calendar.startOfDay(for: .now)
        HStack(spacing: 2) {
            Button { shift(-7) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("前の週")
            ForEach(DayKey.week(containing: selected), id: \.self) { day in
                let isSelected = calendar.isDate(day, inSameDayAs: selected)
                Button { selected = day } label: {
                    VStack(spacing: 2) {
                        Text(calendar.veryShortWeekdaySymbols[calendar.component(.weekday, from: day) - 1])
                            .font(.caption2)
                        Text("\(calendar.component(.day, from: day))").font(.headline)
                        Circle()
                            .trim(from: 0, to: day > today ? 0 : ratio(day))
                            .stroke(isSelected ? Color.white : Color.accentColor, lineWidth: 3)
                            .rotationEffect(.degrees(-90))
                            .frame(width: 14, height: 14)
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .background(isSelected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(day > today)
            }
            Button { shift(7) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("次の週")
        }
    }

    private func shift(_ days: Int) {
        let moved = calendar.date(byAdding: .day, value: days, to: selected) ?? selected
        selected = min(moved, calendar.startOfDay(for: .now))
    }
}
