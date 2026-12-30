import SwiftUI

/// 月のカレンダー（案Aから）。丸の輪がその日の達成度。未来の日は選べない。
/// 管理する習慣が無い日（開始日より前など）は輪を出さない。
struct MonthGrid: View {
    @Binding var month: Date
    @Binding var selected: Date
    /// その日の達成度（0〜1）。管理する習慣が無い日は nil。
    let ratio: (Date) -> Double?

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        let days = DayKey.days(inMonthOf: month)
        let leading = (calendar.component(.weekday, from: month) - 1)
        let today = calendar.startOfDay(for: .now)
        VStack(spacing: 8) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("前の月")
                Spacer()
                Text(month.formatted(.dateTime.year().month())).font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("次の月")
                    .disabled(DayKey.startOfMonth(today) <= month)
            }
            .buttonStyle(.borderless)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(calendar.veryShortWeekdaySymbols.enumerated()), id: \.offset) { item in
                    Text(item.element).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(0..<leading, id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(days, id: \.self) { day in
                    let isSelected = calendar.isDate(day, inSameDayAs: selected)
                    let value = day > today ? nil : ratio(day)
                    Button { selected = day } label: {
                        VStack(spacing: 3) {
                            Text("\(calendar.component(.day, from: day))")
                                .foregroundStyle(value == nil && day <= today ? .secondary : .primary)
                            Circle()
                                .trim(from: 0, to: value ?? 0)
                                .stroke(Color.accentColor, lineWidth: 4)
                                .background(Circle().stroke(Color.secondary.opacity(0.25), lineWidth: 4))
                                .frame(width: 8, height: 8)
                                .opacity(value == nil ? 0 : 1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected ? Color.accentColor.opacity(0.2) : .clear,
                                    in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .disabled(day > today)
                }
            }
        }
    }

    private func shift(_ months: Int) {
        month = calendar.date(byAdding: .month, value: months, to: month) ?? month
    }
}
