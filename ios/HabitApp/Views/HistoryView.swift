import SwiftData
import SwiftUI

/// 「記録」ページ（案Aから）。月のカレンダーで過去を見返し、日付を選ぶとその日の習慣を付け直せる。
struct HistoryView: View {
    @Query(filter: #Predicate<Habit> { !$0.isArchived },
           sort: [SortDescriptor(\Habit.reminderHour), SortDescriptor(\Habit.reminderMinute)])
    private var habits: [Habit]
    @Query private var logs: [HabitLog]

    @State private var month = DayKey.startOfMonth(.now)
    @State private var selected = Calendar.current.startOfDay(for: .now)

    var body: some View {
        let counts = Dictionary(grouping: logs, by: \.dayKey).mapValues(\.count)
        let dayKey = DayKey.make(selected)
        let dayHabits = habits.filter { $0.isScheduled(on: selected) }
        NavigationStack {
            List {
                Section {
                    MonthGrid(month: $month, selected: $selected) { day in
                        let total = habits.filter { $0.isScheduled(on: day) }.count
                        guard total > 0 else { return 0 }
                        return min(1, Double(counts[DayKey.make(day)] ?? 0) / Double(total))
                    }
                }
                Section {
                    ForEach(dayHabits) { HabitRow(habit: $0, dayKey: dayKey) }
                } header: {
                    Text("\(selected.formatted(.dateTime.month().day().weekday())) の記録（\(dayHabits.filter { $0.isDone(on: dayKey) }.count) / \(dayHabits.count)）")
                }
            }
            .navigationTitle("記録")
            .menuToolbar()
        }
    }
}

/// 1行。タップで完了・取り消し。過去の日付を渡せば、その日を付け直せる。
struct HabitRow: View {
    @Environment(\.modelContext) private var context
    let habit: Habit
    let dayKey: String

    var body: some View {
        let done = habit.isDone(on: dayKey)
        Button {
            HabitStore(context: context).toggle(habit, on: dayKey)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(done ? Color.accentColor : Color.secondary)
                Text(habit.name)
                    .strikethrough(done)
                    .foregroundStyle(done ? .secondary : .primary)
                Spacer()
                Text(habit.timeText).monospacedDigit().foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(done ? .isSelected : [])
    }
}
