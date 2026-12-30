import SwiftUI

/// 上部の週の帯。日付を選ぶと下のタイムラインがその日になる。今日より先の日も選べるが、輪は出さない。
struct WeekStripView: View {
    @Binding var selected: Date
    /// その日の達成度（0〜1）。管理する習慣が無い日は nil で、輪を出さない。
    let ratio: (Date) -> Double?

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
                        RatioRing(ratio: day > today ? nil : ratio(day),
                                  color: isSelected ? .white : .accentColor)
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .foregroundStyle(isSelected ? Color.white : day > today ? Color.secondary : Color.primary)
                    .background(isSelected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            Button { shift(7) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("次の週")
        }
    }

    private func shift(_ days: Int) {
        selected = DayKey.shift(selected, by: days)
    }
}

/// その日の達成度の輪。真上から時計回りに満ちていく。週の帯と月のカレンダーで同じものを使う。
struct RatioRing: View {
    /// 0〜1。nil なら輪を出さず、場所だけ空けておく。
    let ratio: Double?
    var color: Color = .accentColor

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.25), lineWidth: 3)
            Circle()
                .trim(from: 0, to: min(max(ratio ?? 0, 0), 1))
                .stroke(color, lineWidth: 3)
                // Circle の線は右（3時）から始まるので、真上（12時）からになるように回す
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 14, height: 14)
        .opacity(ratio == nil ? 0 : 1)
    }
}
