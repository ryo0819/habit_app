import SwiftData
import SwiftUI

/// 「やること」。毎日・今週・1 回だけのチェックリストと、筋トレのメニュー。
/// 「習慣」とは別に、この中だけで管理する（通知はしない）。
struct MealTasksView: View {
    @Environment(\.modelContext) private var context

    let data: MealSnapshot
    let dayKey: String
    let toggle: (MealTaskItem) -> Void

    @State private var isEditing = false
    @State private var newTitle = ""
    @State private var newPerWeek = 0

    var body: some View {
        let items = data.visibleTasks
        List {
            Section {
                rows(items.filter { $0.kind == .daily })
            } header: {
                HStack {
                    Text(dayTitle)
                    Spacer()
                    Button(isEditing ? "完了" : "編集") { isEditing.toggle() }.font(.subheadline)
                }
            }
            Section("今週（日曜はじまり）") { rows(items.filter { $0.kind == .weekly }) }
            addSection
            Section("始める前に1回だけ") { rows(items.filter { $0.kind == .once }) }
            trainingSection
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var dayTitle: String {
        guard dayKey < data.todayKey, let date = DayKey.date(from: dayKey) else { return "毎日" }
        return date.formatted(.dateTime.month().day().weekday())
    }

    private func rows(_ items: [MealTaskItem]) -> some View {
        ForEach(items) { item in
            HStack(spacing: 8) {
                taskButton(item)
                if isEditing && item.kind != .once {
                    Button("外す", role: .destructive) { MealStore(context: context).hide(item) }
                        .buttonStyle(.borderless)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("「\(item.title)」を外す")
                }
            }
        }
        .listRowBackground(CountdownPalette.card)
    }

    private func taskButton(_ item: MealTaskItem) -> some View {
        let isDone = data.isDone(item, on: dayKey)
        return Button { toggle(item) } label: {
            HStack(alignment: .top, spacing: 12) {
                MealCheckMark(isDone: isDone)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                    if !item.detail.isEmpty {
                        Text(item.detail).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if item.perWeek > 0 { weekDots(item) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isDone ? .isSelected : [])
    }

    private func weekDots(_ item: MealTaskItem) -> some View {
        let count = data.weekCount(item, on: dayKey)
        return HStack(spacing: 4) {
            ForEach(0..<item.perWeek, id: \.self) { index in
                Circle()
                    .fill(index < count ? CountdownPalette.accent : CountdownPalette.track)
                    .frame(width: 10, height: 10)
            }
        }
        .padding(.top, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今週\(count)回、目標\(item.perWeek)回")
    }

    private var addSection: some View {
        Section {
            TextField("やることを追加", text: $newTitle)
            Picker("頻度", selection: $newPerWeek) {
                Text("毎日").tag(0)
                ForEach(1...3, id: \.self) { Text("週\($0)回").tag($0) }
            }
            Button("追加") {
                MealStore(context: context).addTask(title: String(trimmedTitle.prefix(60)), perWeek: newPerWeek)
                newTitle = ""
            }
            .disabled(trimmedTitle.isEmpty)
            if data.tasks.contains(where: \.isHidden) {
                Button("外した項目を元に戻す") { MealStore(context: context).restoreHiddenTasks() }
            }
        }
        .listRowBackground(CountdownPalette.card)
    }

    private var trimmedTitle: String { newTitle.trimmingCharacters(in: .whitespaces) }

    private var trainingSection: some View {
        let trained = data.checks.filter { $0.taskID == "training" }.map(\.dayKey)
        let next = MealTaskList.nextTraining(before: dayKey, trainedDays: trained)
        return Section {
            ForEach(MealTaskList.training) { menu in
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(menu.id)：\(menu.title)").font(.headline)
                    ForEach(menu.exercises) { exercise in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(exercise.name)
                                Text(exercise.note).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(exercise.sets).font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, 6)
            }
        } header: {
            Text("筋トレメニュー（次は\(next)）")
        } footer: {
            Text("全身を週3回、AとBを交互に。間は1日以上あけます。各セットは「あと2回ならできる」ところで止め、全セットで回数の上限に届いたら、次回は重さを少し上げます。痛みが出た種目は中止してください。")
        }
        .listRowBackground(CountdownPalette.card)
    }
}
