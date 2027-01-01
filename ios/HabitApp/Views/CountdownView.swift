import SwiftData
import SwiftUI

/// 残り日数ページ。今年の残りを大きく出し、1年を1日1つの点で並べ、目標の日の一覧を持つ。
struct CountdownView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \CountdownTarget.dayKey) private var targets: [CountdownTarget]

    @State private var now = Date.now
    @State private var showingNew = false
    @State private var editing: CountdownTarget?

    var body: some View {
        let today = Calendar.current.startOfDay(for: now)
        let year = CountdownMath.year(of: today)
        NavigationStack {
            List {
                Section {
                    summary(year, today: today)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))

                Section {
                    YearDotsView(progress: year)
                        .padding(.vertical, 6)
                } header: {
                    Text(verbatim: "\(year.year)年の\(year.length)日（赤は残りの日）")
                }
                .listRowBackground(CountdownPalette.card)

                Section("目標の日") {
                    ForEach(targets) { target in
                        TargetRow(target: target, today: today) { editing = target }
                            .swipeActions {
                                Button("削除", role: .destructive) { delete(target) }
                            }
                    }
                    Button("目標の日を追加", systemImage: "plus") { showingNew = true }
                        .frame(minHeight: 44)
                }
                .listRowBackground(CountdownPalette.card)
            }
            .scrollContentBackground(.hidden)
            .background(CountdownPalette.background)
            .navigationTitle("残り日数")
            .menuToolbar()
            .sheet(isPresented: $showingNew) { TargetEditorView(target: nil) }
            .sheet(item: $editing) { TargetEditorView(target: $0) }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                .receive(on: DispatchQueue.main)) { _ in now = .now }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = .now }
            }
        }
    }

    private func summary(_ year: YearProgress, today: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("今年の残り").font(.subheadline).foregroundStyle(.secondary)
            // 日数と時間を同じ時刻から出し、0時をまたぐときもずれないようにする
            TimelineView(.periodic(from: today, by: 1)) { timeline in
                let time = CountdownMath.yearTimeLeft(from: timeline.date)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: "\(time?.days ?? year.left)日")
                        .font(.system(size: 48, weight: .bold))
                    Text(verbatim: time?.clockText ?? "")
                        .font(.title2.weight(.semibold))
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }
            ProgressBar(fraction: year.fraction, height: 10)
            Text(verbatim: "\(year.year)年の\(year.percentText)が経過")
                .font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                stat("今週の残り", CountdownMath.weekLeft(today))
                stat("今月の残り", CountdownMath.monthLeft(today))
            }
            .padding(.top, 8)
        }
    }

    private func stat(_ title: String, _ days: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            Text(verbatim: "\(days)日").font(.title3.bold()).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func delete(_ target: CountdownTarget) {
        context.delete(target)
        try? context.save()
    }
}

private struct TargetRow: View {
    let target: CountdownTarget
    let today: Date
    let edit: () -> Void

    var body: some View {
        let days = target.date.map { CountdownMath.days(from: today, to: $0) }
        Button(action: edit) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(target.title).font(.body.weight(.medium))
                    if let date = target.date {
                        Text(date.formatted(.dateTime.year().month().day().weekday()))
                            .font(.footnote).foregroundStyle(.secondary)
                        if let days, days > 0 { timeLeft(to: date) }
                    }
                }
                Spacer()
                Text(days.map(CountdownMath.label(daysLeft:)) ?? "")
                    .font(.title2.bold())
                    .monospacedDigit()
                    .foregroundStyle((days ?? 0) < 0 ? Color.secondary : Color.primary)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("タップで編集")
    }

    /// 目標の日の0時までの残り時間。右の日数は日付だけで数えるので、明日なら「1日」と「0時まで 13時間…」になる。
    private func timeLeft(to date: Date) -> some View {
        TimelineView(.periodic(from: today, by: 1)) { timeline in
            if let time = CountdownMath.timeLeft(from: timeline.date, to: date) {
                Text(verbatim: "0時まで \(time.text)")
                    .font(.footnote)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }
}

/// 目標の日の追加・編集
struct TargetEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// nil なら新規追加
    let target: CountdownTarget?

    @State private var title = ""
    @State private var date = Calendar.current.startOfDay(for: .now)

    var body: some View {
        NavigationStack {
            Form {
                Section("名前") {
                    TextField("例：資格試験", text: $title)
                }
                Section {
                    DatePicker("日付", selection: $date, displayedComponents: .date)
                } footer: {
                    Text("今日からこの日までの日数を出します。明日なら「1日」、当日は「今日」です。残り時間は、この日の0時までを秒まで出します。")
                }
                if target != nil {
                    Section {
                        Button("この目標の日を削除", role: .destructive, action: delete)
                    }
                }
            }
            .navigationTitle(target == nil ? "目標の日を追加" : "目標の日を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard let target else { return }
        title = target.title
        date = target.date ?? date
    }

    private func save() {
        let name = title.trimmingCharacters(in: .whitespaces)
        if let target {
            target.title = name
            target.dayKey = DayKey.make(date)
        } else {
            context.insert(CountdownTarget(title: name, dayKey: DayKey.make(date)))
        }
        try? context.save()
        dismiss()
    }

    private func delete() {
        guard let target else { return }
        context.delete(target)
        try? context.save()
        dismiss()
    }
}
