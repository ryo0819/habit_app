import SwiftUI

/// 「今日」。PFC の過不足、やること、次に食べるものの案、食事の記録
struct MealTodayView: View {
    let data: MealSnapshot
    let dayKey: String
    let selectDay: (String) -> Void
    let add: ([MealDraft], MealKind) -> Void
    let openAdd: (MealKind) -> Void
    let edit: (MealEntry) -> Void
    let toggle: (MealTaskItem) -> Void
    let openTarget: () -> Void

    private var isPast: Bool { dayKey < data.todayKey }
    private var date: Date { DayKey.date(from: dayKey) ?? data.now }

    var body: some View {
        let entries = data.entries(on: dayKey)
        let target = data.target(on: dayKey)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                summary(entries, target: target)
                if data.profile == nil { setupCard }
                MealSection(title: "やること") { tasksCard }
                MealSection(title: isPast ? "この日に足すなら" : "次に食べるなら") {
                    MealSuggestionsCard(
                        room: MealRoom(eaten: entries.map(\.eaten), target: target, hour: data.hour(on: dayKey)),
                        avoid: data.profile?.avoid ?? [],
                        dayKey: dayKey
                    ) { suggestion in
                        add(suggestion.drafts, defaultMeal(entries, kcal: suggestion.macros.kcal))
                    }
                    .id(dayKey)
                }
                MealSection(title: "食事の記録") { logCard(entries) }
            }
            .padding(16)
            .padding(.bottom, 60)
        }
    }

    private func defaultMeal(_ entries: [MealEntry], kcal: Double = 0) -> MealKind {
        MealSuggest.defaultMeal(eaten: entries.map(\.eaten), hour: data.hour(on: dayKey), kcal: kcal)
    }

    // MARK: 過不足

    private func summary(_ entries: [MealEntry], target: MealMacros) -> some View {
        let sum = entries.map(\.total).total()
        let left = target.kcal - sum.kcal
        return VStack(alignment: .leading, spacing: 12) {
            dayBar
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(left < 0 ? "目標より" : isPast ? "目標まで" : "あと").font(.headline)
                Text(verbatim: (left < 0 ? "+" : "") + MealNumber.whole(abs(left)))
                    .font(.system(size: 52, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("kcal").font(.headline)
            }
            .accessibilityElement(children: .combine)
            Text(MealAdvice.text(sum: sum, target: target, isPast: isPast, hasEntries: !entries.isEmpty))
                .fixedSize(horizontal: false, vertical: true)
            MealBentoView(sum: sum, target: target, isPast: isPast)
            Button { openAdd(defaultMeal(entries)) } label: {
                Text("食べたものを記録")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
        }
        .mealCard()
    }

    private var dayBar: some View {
        HStack {
            dayButton("chevron.left", label: "前の日", offset: -1)
            Spacer()
            VStack(spacing: 2) {
                Text((isPast ? "" : "今日 ") + date.formatted(.dateTime.month().day().weekday()))
                    .font(.headline)
                if isPast {
                    Button("今日に戻る") { selectDay(data.todayKey) }
                        .font(.footnote)
                        .frame(minHeight: 44)
                }
            }
            Spacer()
            dayButton("chevron.right", label: "次の日", offset: 1).disabled(!isPast)
        }
    }

    private func dayButton(_ systemImage: String, label: String, offset: Int) -> some View {
        Button { selectDay(DayKey.make(DayKey.shift(date, by: offset))) } label: {
            Image(systemName: systemImage).frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("いまの目標は仮の数字です（男性35歳・170cm・70kg）。").font(.subheadline)
            Button("自分の数字を入れる", action: openTarget).frame(minHeight: 44)
        }
        .mealCard()
    }

    // MARK: やること

    private var tasksCard: some View {
        // 「週平均を見て調整」は毎日のことではないので、「やること」だけに出す
        let items = data.visibleTasks.filter { $0.kind != .once && $0.id != "review" }
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 4) {
            ForEach(items) { item in
                let isDone = data.isDone(item, on: dayKey)
                Button { toggle(item) } label: {
                    HStack(spacing: 8) {
                        MealCheckMark(isDone: isDone)
                        Text(item.short)
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isDone ? .isSelected : [])
            }
        }
        .mealCard(padding: 12)
    }

    // MARK: 食事の記録

    private func logCard(_ entries: [MealEntry]) -> some View {
        let yesterday = data.entries(on: DayKey.make(DayKey.shift(date, by: -1)))
        return VStack(spacing: 0) {
            ForEach(MealKind.allCases) { meal in
                if meal != .breakfast { Divider() }
                mealSection(meal, entries: entries.filter { $0.meal == meal },
                            before: yesterday.filter { $0.meal == meal })
            }
        }
        .mealCard(padding: 12)
    }

    private func mealSection(_ meal: MealKind, entries: [MealEntry], before: [MealEntry]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Text(meal.label).font(.headline)
                if !entries.isEmpty {
                    Text(verbatim: "\(MealNumber.whole(entries.map(\.total).total().kcal))kcal")
                        .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                if entries.isEmpty && !before.isEmpty {
                    Button("前日と同じ") { add(before.map(\.draft), meal) }
                        .frame(minHeight: 44)
                }
                Button("追加") { openAdd(meal) }
                    .frame(minHeight: 44)
                    .accessibilityLabel("\(meal.label)に追加")
            }
            .font(.subheadline)
            ForEach(entries) { entry in
                Button { edit(entry) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.quantity == 1 ? entry.name : "\(entry.name) ×\(MealNumber.input(entry.quantity))")
                        MealMacroText(macros: entry.total)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("タップで編集")
            }
        }
        .padding(.vertical, 4)
    }
}

/// 残りの PFC に合う食事の案。3 つずつ見せる
private struct MealSuggestionsCard: View {
    let room: MealRoom
    let avoid: [String]
    let dayKey: String
    let add: (MealSuggestion) -> Void

    /// 案を決める条件。候補が多く計算に少しかかるので、これが変わったときだけ作り直す
    private struct Conditions: Equatable {
        let room: MealRoom
        let avoid: [String]
        let dayKey: String
    }

    /// まだ作っていなければ nil
    @State private var suggestions: [MealSuggestion]?
    @State private var page = 0
    private let perPage = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let suggestions {
                Text(suggestions.isEmpty ? emptyText : leadText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !suggestions.isEmpty {
                    let pages = (suggestions.count + perPage - 1) / perPage
                    let start = (page % pages) * perPage
                    ForEach(suggestions[start..<min(start + perPage, suggestions.count)]) { suggestion in
                        Divider()
                        row(suggestion)
                    }
                    if pages > 1 {
                        Button("ほかの案を見る") { page += 1 }.frame(minHeight: 44)
                    }
                }
            }
        }
        .mealCard()
        .onChange(of: Conditions(room: room, avoid: avoid, dayKey: dayKey), initial: true) { _, new in
            suggestions = MealSuggest.list(for: new.room, avoiding: new.avoid, seed: new.dayKey)
        }
    }

    private func row(_ suggestion: MealSuggestion) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(suggestion.parts, id: \.food.id) { part in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(part.food.name).font(.body.weight(.semibold))
                        Text(part.servingLabel).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                MealMacroText(macros: suggestion.macros)
                MealMixBar(macros: suggestion.macros)
            }
            Spacer(minLength: 0)
            MealAddButton(label: "\(suggestion.title)を記録") { add(suggestion) }
        }
    }

    private var emptyText: String {
        room.remaining.protein > 15
            ? "カロリーは目標に届きました。たんぱく質の残り\(MealNumber.whole(room.remaining.protein))gは、次の日の朝に少し多めにとれば十分です。"
            : "今日はもう十分です。"
    }

    private var leadText: String {
        let grams = MealNutrient.pfc
            .map { "\($0.shortLabel)\(MealNumber.whole(max(0, room.share[$0])))" }
            .joined(separator: " ")
        let amounts = "\(MealNumber.whole(max(0, room.share.kcal)))kcal・\(grams)"
        if room.mealsLeft > 1 { return "残りを\(room.mealsLeft)食で分けると、1食は\(amounts)。それに近い順です。" }
        return room.isCapped ? "一度に取り戻さず、1食は\(amounts)まで。それに近い順です。" : "残りの\(amounts)に近い順です。"
    }
}
