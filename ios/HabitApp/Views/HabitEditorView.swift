import SwiftData
import SwiftUI

/// 習慣の追加・編集（3案共通）
struct HabitEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// nil なら新規追加
    let habit: Habit?

    @State private var name = ""
    @State private var time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: .now) ?? .now
    @State private var weekdays: Set<Int> = Set(1...7)

    var body: some View {
        NavigationStack {
            Form {
                Section("名前") {
                    TextField("例：本を10ページ読む", text: $name)
                }
                Section {
                    DatePicker("通知する時刻", selection: $time, displayedComponents: .hourAndMinute)
                } footer: {
                    Text("完了したかどうかに関係なく、この時刻に通知します。")
                }
                Section("曜日") {
                    WeekdayPicker(selection: $weekdays)
                }
                if habit != nil {
                    Section {
                        Button("この習慣を削除", role: .destructive, action: delete)
                    }
                }
            }
            .navigationTitle(habit == nil ? "習慣を追加" : "習慣を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || weekdays.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard let habit else { return }
        name = habit.name
        time = Calendar.current.date(bySettingHour: habit.reminderHour, minute: habit.reminderMinute,
                                     second: 0, of: .now) ?? time
        weekdays = Set(habit.weekdays)
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let target: Habit
        if let habit {
            target = habit
        } else {
            target = Habit(name: "", hour: 0, minute: 0)
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.reminderHour = c.hour ?? 7
        target.reminderMinute = c.minute ?? 0
        target.weekdays = weekdays.sorted()
        try? context.save()
        NotificationScheduler.schedule(target)
        dismiss()
    }

    private func delete() {
        guard let habit else { return }
        NotificationScheduler.cancel(habitID: habit.id)
        context.delete(habit)
        try? context.save()
        dismiss()
    }
}

/// 日〜土のトグル
struct WeekdayPicker: View {
    @Binding var selection: Set<Int>
    private let symbols = Calendar.current.veryShortWeekdaySymbols   // 日本語環境なら 日 月 火 …

    var body: some View {
        HStack {
            ForEach(1...7, id: \.self) { weekday in
                let on = selection.contains(weekday)
                Button {
                    if on { selection.remove(weekday) } else { selection.insert(weekday) }
                } label: {
                    Text(symbols[weekday - 1])
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? Color.accentColor : Color.secondary.opacity(0.15),
                                    in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
