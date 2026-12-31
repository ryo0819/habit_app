import Charts
import SwiftData
import SwiftUI

/// 「推移」。体重と体脂肪率の記録とグラフ、食べる量の調整、7 日分の過不足
struct MealTrendView: View {
    @Environment(\.modelContext) private var context

    let data: MealSnapshot
    let dayKey: String
    let notify: (MealNotice) -> Void
    let openDay: (String) -> Void

    @State private var range = 30

    private var store: MealStore { MealStore(context: context) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                MealSection(title: "体重と体脂肪率") {
                    MealBodyForm(data: data, dayKey: dayKey, notify: notify)
                }
                charts
                MealSection(title: "食べる量の調整") { adjustCard }
                MealSection(title: "この7日の過不足") { MealWeekCard(data: data, openDay: openDay) }
            }
            .padding(16)
            .padding(.bottom, 60)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    // MARK: グラフ

    private var charts: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("期間", selection: $range) {
                Text("30日").tag(30)
                Text("90日").tag(90)
                Text("1年").tag(365)
            }
            .pickerStyle(.segmented)
            VStack(alignment: .leading, spacing: 24) {
                MealBodyChart(title: "体重", unit: "kg", points: weightPoints, hasAverage: true)
                MealBodyChart(title: "体脂肪率", unit: "%", points: bodyFatPoints, hasAverage: false)
            }
            .mealCard()
        }
    }

    private var recentRecords: [MealBodyRecord] {
        let first = DayKey.make(DayKey.shift(data.now, by: -(range - 1)))
        return data.bodyRecords.filter { $0.dayKey >= first && $0.dayKey <= data.todayKey }
    }

    private var weightPoints: [MealBodyPoint] {
        let weights = data.weights
        return recentRecords.compactMap { record in
            guard let value = record.weightKg, let date = DayKey.date(from: record.dayKey) else { return nil }
            let average = MealWeightTrend.weekAverage(weights: weights, endingOn: date) ?? value
            return MealBodyPoint(date: date, value: value, line: average)
        }
    }

    private var bodyFatPoints: [MealBodyPoint] {
        recentRecords.compactMap { record in
            guard let value = record.bodyFatPct, let date = DayKey.date(from: record.dayKey) else { return nil }
            return MealBodyPoint(date: date, value: value, line: value)
        }
    }

    // MARK: 食べる量の調整

    @ViewBuilder
    private var adjustCard: some View {
        let trend = MealWeightTrend(weights: data.weights, today: data.now)
        VStack(alignment: .leading, spacing: 10) {
            if let previous = trend.previous, let recent = trend.recent, let rate = trend.ratePct {
                Text(verbatim: "\(MealNumber.fixed1(previous))kg → \(MealNumber.fixed1(recent))kg（週に\(rate > 0 ? "+" : "")\(MealNumber.fixed1(rate))%）")
                    .font(.headline)
                    .monospacedDigit()
                if let profile = data.profile {
                    adjustment(MealAdjustment.make(goalRate: profile.goalRate, ratePct: rate), profile: profile)
                } else {
                    Text("「目標」に自分の数字を入れると、食べる量の調整も出ます。")
                }
            } else {
                Text("直近7日と、その前の7日にそれぞれ\(MealWeightTrend.minimumCount)回以上体重を記録すると、増やすか減らすかを判定します。")
                Text("いまは直近7日が\(trend.recentCount)回、その前が\(trend.previousCount)回です。")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .mealCard()
    }

    @ViewBuilder
    private func adjustment(_ advice: MealAdjustment, profile: MealProfileValues) -> some View {
        let current = MealTargetPlan(profile).target.kcal
        let next = MealTargetPlan(adjusted(profile, by: advice.stepKcal)).target.kcal
        Text(advice.text)
        if advice.stepKcal != 0 && next != current {
            Button("目標を\(MealNumber.whole(current))→\(MealNumber.whole(next))kcalにする") {
                store.saveProfile(adjusted(profile, by: advice.stepKcal), todayKey: data.todayKey)
                notify(MealNotice(text: "目標を\(MealNumber.whole(next))kcalにしました") {
                    store.saveProfile(profile, todayKey: data.todayKey)
                })
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
        } else if advice.stepKcal < 0 {
            Text("これ以上は減らせない下限です。歩数を1日2,000歩増やしてみてください。")
        }
    }

    private func adjusted(_ profile: MealProfileValues, by step: Double) -> MealProfileValues {
        var next = profile
        next.adjustKcal += step
        return next
    }
}

/// 体重の入力。1 日 1 件で、同じ日に入れ直すと置き換わる
private struct MealBodyForm: View {
    @Environment(\.modelContext) private var context

    let data: MealSnapshot
    let dayKey: String
    let notify: (MealNotice) -> Void

    @State private var date = Date.now
    @State private var weight = ""
    @State private var bodyFat = ""

    var body: some View {
        VStack(spacing: 10) {
            DatePicker("日付", selection: $date, in: ...Date.now, displayedComponents: .date)
            MealNumberField(title: "体重（kg）", text: $weight, placeholder: "70.0").frame(minHeight: 44)
            MealNumberField(title: "体脂肪率（%）", text: $bodyFat, placeholder: "なくても可").frame(minHeight: 44)
            Button(action: save) {
                Text("記録する").font(.headline).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!isValid)
            Text("体重は25〜300kg、体脂肪率は3〜70%で入れます。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mealCard()
        .onAppear {
            date = DayKey.date(from: dayKey) ?? data.now
            fill()
        }
        .onChange(of: date) { fill() }
    }

    private var record: MealBodyRecord? { data.bodyRecords.first { $0.dayKey == DayKey.make(date) } }

    private func fill() {
        weight = record?.weightKg.map(MealNumber.input) ?? ""
        bodyFat = record?.bodyFatPct.map(MealNumber.input) ?? ""
    }

    private var isValid: Bool {
        let kg = MealNumber.parse(weight)
        let pct = MealNumber.parse(bodyFat)
        return (kg != nil || pct != nil)
            && (kg.map { (25...300).contains($0) } ?? weight.isEmpty)
            && (pct.map { (3...70).contains($0) } ?? bodyFat.isEmpty)
    }

    private func save() {
        let key = DayKey.make(date)
        let before = (weightKg: record?.weightKg, bodyFatPct: record?.bodyFatPct)
        let store = MealStore(context: context)
        store.saveBody(dayKey: key, weightKg: MealNumber.parse(weight), bodyFatPct: MealNumber.parse(bodyFat))
        let label = date.formatted(.dateTime.month().day())
        notify(MealNotice(text: "\(label)の体重を記録しました") {
            store.saveBody(dayKey: key, weightKg: before.weightKg, bodyFatPct: before.bodyFatPct)
        })
    }
}

struct MealBodyPoint: Identifiable {
    let date: Date
    let value: Double
    /// 線にする値（体重は 7 日平均）
    let line: Double

    var id: Date { date }
}

/// 折れ線グラフ。触れた日の値を上に出す
private struct MealBodyChart: View {
    let title: String
    let unit: String
    let points: [MealBodyPoint]
    let hasAverage: Bool

    @State private var selected: Date?

    private var current: MealBodyPoint? {
        guard let selected else { return points.last }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            if let current {
                if hasAverage {
                    Text("点はその日、線は7日平均").font(.footnote).foregroundStyle(.secondary)
                }
                Text(caption(current)).font(.subheadline.weight(.semibold)).monospacedDigit()
                chart(current)
            } else {
                Text("まだ記録がありません。").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func caption(_ point: MealBodyPoint) -> String {
        let day = point.date.formatted(.dateTime.month().day().weekday())
        let average = hasAverage ? "（7日平均 \(MealNumber.fixed1(point.line))\(unit)）" : ""
        return "\(day) \(MealNumber.fixed1(point.value))\(unit)\(average)"
    }

    private func chart(_ current: MealBodyPoint) -> some View {
        Chart {
            ForEach(points) { point in
                if hasAverage {
                    PointMark(x: .value("日付", point.date, unit: .day), y: .value(title, point.value))
                        .foregroundStyle(Color.secondary.opacity(0.6))
                        .symbolSize(28)
                }
                LineMark(x: .value("日付", point.date, unit: .day), y: .value(title, point.line))
                    .foregroundStyle(CountdownPalette.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            RuleMark(x: .value("日付", current.date, unit: .day))
                .foregroundStyle(Color.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            PointMark(x: .value("日付", current.date, unit: .day), y: .value(title, current.line))
                .foregroundStyle(CountdownPalette.accent)
                .symbolSize(90)
        }
        .chartYScale(domain: scale)
        .chartXSelection(value: $selected)
        .frame(height: 190)
    }

    /// 0 からではなく、記録の範囲に少し余白を足した範囲で見せる（変化を見るグラフなので）
    private var scale: ClosedRange<Double> {
        let values = points.flatMap { [$0.value, $0.line] }
        let low = (values.min() ?? 0) - 0.5
        let high = (values.max() ?? 1) + 0.5
        return low.rounded(.down)...high.rounded(.up)
    }
}

/// 7 日分の P・F・C とカロリー。棒の右端が目標
private struct MealWeekCard: View {
    let data: MealSnapshot
    let openDay: (String) -> Void

    private struct Row: Identifiable {
        let id: String
        let date: Date
        let sum: MealMacros?
        let target: MealMacros
    }

    private var rows: [Row] {
        (0..<7).map { offset in
            let date = DayKey.shift(data.now, by: -offset)
            let key = DayKey.make(date)
            let entries = data.entries(on: key)
            return Row(id: key, date: date, sum: entries.isEmpty ? nil : entries.map(\.total).total(),
                       target: data.target(on: key))
        }
    }

    var body: some View {
        let rows = self.rows
        VStack(alignment: .leading, spacing: 12) {
            Text(summary(rows)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                GridRow {
                    Text("日付")
                    ForEach(MealNutrient.pfc, id: \.self) { Text($0.shortLabel) }
                    Text("kcal").gridColumnAlignment(.trailing)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ForEach(rows) { row in gridRow(row) }
            }
            .font(.footnote)
            .monospacedDigit()
            Text("棒の右端が目標、▲は超過です。日付を押すとその日を開きます。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .mealCard()
    }

    private func gridRow(_ row: Row) -> some View {
        GridRow {
            Button(row.date.formatted(.dateTime.month(.defaultDigits).day())) { openDay(row.id) }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            ForEach(MealNutrient.pfc, id: \.self) { nutrient in
                cell(nutrient, row: row)
            }
            Text(row.sum.map { MealNumber.whole($0.kcal) } ?? "–")
        }
    }

    private func cell(_ nutrient: MealNutrient, row: Row) -> some View {
        let value = row.sum?[nutrient] ?? 0
        let isOver = MealAdvice.judge(nutrient, value: value, target: row.target[nutrient]) == .over
        let ratio = min(1, value / max(1, row.target[nutrient]))
        return VStack(alignment: .leading, spacing: 3) {
            Text(row.sum == nil ? "–" : MealNumber.whole(value) + (isOver ? "▲" : ""))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    CountdownPalette.track
                    nutrient.color.frame(width: geo.size.width * ratio)
                }
            }
            .frame(height: 6)
            .clipShape(Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(nutrient.label)
        .accessibilityValue(row.sum == nil ? "記録なし" : "\(MealNumber.whole(value))g\(isOver ? "、超過" : "")")
    }

    /// 記録した日だけで割った平均
    private func summary(_ rows: [Row]) -> String {
        let recorded = rows.compactMap { row in row.sum.map { (sum: $0, target: row.target) } }
        guard !recorded.isEmpty else { return "食事を記録すると、7日分の過不足が並びます。" }
        let share = 1 / Double(recorded.count)
        let average = recorded.map { $0.sum }.total() * share
        let target = recorded.map { $0.target }.total() * share
        let parts = MealNutrient.pfc.map { nutrient -> String in
            let diff = average[nutrient] - target[nutrient]
            let verdict = MealAdvice.judge(nutrient, sum: average, target: target)
            let note = verdict == .ok ? "目標どおり" : "1日\(MealNumber.whole(abs(diff)))g\(diff < 0 ? "不足" : "超過")"
            return "\(nutrient.label)\(MealNumber.whole(average[nutrient]))g（\(note)）"
        }
        return "記録した\(recorded.count)日の平均：" + parts.joined(separator: "、")
    }
}
