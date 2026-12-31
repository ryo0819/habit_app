import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// 「目標」。本人の数字から 1 日の PFC を決める。書き出しと読み込みもここ
struct MealTargetView: View {
    @Environment(\.modelContext) private var context

    let data: MealSnapshot
    let notify: (MealNotice) -> Void
    let finish: () -> Void

    @State private var isLoaded = false
    @State private var sex = MealSex.male
    @State private var age = ""
    @State private var height = ""
    @State private var weight = ""
    @State private var bodyFat = ""
    @State private var activity = MealProfileValues.placeholder.activity
    @State private var goalRate = MealProfileValues.placeholder.goalRate
    @State private var proteinPerKg = MealProfileValues.placeholder.proteinPerKg
    @State private var avoid: Set<String> = []

    var body: some View {
        Form {
            Section("あなたのこと") {
                Picker("性別", selection: $sex) {
                    ForEach(MealSex.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                MealNumberField(title: "年齢", text: $age, placeholder: "35")
                MealNumberField(title: "身長（cm）", text: $height, placeholder: "170")
                MealNumberField(title: "体重（kg）", text: $weight, placeholder: "70")
                MealNumberField(title: "体脂肪率（%）", text: $bodyFat, placeholder: "なくても可")
            }
            .listRowBackground(CountdownPalette.card)

            Section("進め方") {
                Picker("ふだんの活動", selection: $activity) {
                    Text("座っていることが多い").tag(1.5)
                    Text("座り仕事＋週2〜3回の筋トレ").tag(1.65)
                    Text("立ち仕事や移動が多い").tag(1.75)
                    Text("力仕事・ほぼ毎日運動する").tag(1.9)
                }
                Picker("進め方", selection: $goalRate) {
                    Text("ゆっくり落とす（10%減）").tag(-0.1)
                    Text("体脂肪を落とす（15%減・おすすめ）").tag(-0.15)
                    Text("早めに落とす（20%減）").tag(-0.2)
                    Text("体重を保って引き締める").tag(0.0)
                    Text("筋肉を増やす（7%増）").tag(0.07)
                }
                Picker("たんぱく質（体重1kgあたり）", selection: $proteinPerKg) {
                    Text("1.6g").tag(1.6)
                    Text("1.8g").tag(1.8)
                    Text("2.0g（おすすめ）").tag(2.0)
                    Text("2.2g").tag(2.2)
                }
            }
            .pickerStyle(.navigationLink)
            .listRowBackground(CountdownPalette.card)

            avoidSection
            resultSection
            MealBackupSection(data: data, notify: notify)
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .onAppear(perform: load)
    }

    private var avoidSection: some View {
        Section {
            DisclosureGroup(avoid.isEmpty ? "避ける食材" : "避ける食材（\(avoid.count)）") {
                ForEach(MealFoods.avoidable) { item in
                    Toggle(item.label, isOn: Binding(
                        get: { avoid.contains(item.name) },
                        set: { isOn in
                            if isOn { avoid.insert(item.name) } else { avoid.remove(item.name) }
                        }
                    ))
                }
            }
        } footer: {
            Text("選んだものは提案から外します。アレルギーがある場合は、必ず原材料表示も確認してください。")
        }
        .listRowBackground(CountdownPalette.card)
    }

    private var resultSection: some View {
        let values = typedValues
        let plan = values.map { MealTargetPlan($0) }
        return Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(plan.map { MealNumber.whole($0.target.kcal) } ?? "–")
                        .font(.system(size: 44, weight: .bold))
                        .monospacedDigit()
                    Text("kcal").font(.headline)
                }
                .accessibilityElement(children: .combine)
                HStack {
                    ForEach(MealNutrient.pfc, id: \.self) { nutrient in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(nutrient.label).font(.caption).foregroundStyle(.secondary)
                            Text(plan.map { "\(MealNumber.whole($0.target[nutrient]))g" } ?? "–")
                                .font(.title3.bold())
                                .monospacedDigit()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                Text(note(plan, values))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            Button("この目標にする", action: save)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 36)
                .disabled(values == nil)
        } header: {
            Text("1日の目標")
        } footer: {
            Text("持病（特に腎臓の病気）や服薬がある方、妊娠・授乳中の方、18歳未満の方は、始める前に医師や管理栄養士に相談してください。めまい、月経の乱れ、強い疲れが続くときは、食べる量を戻してください。")
        }
        .listRowBackground(CountdownPalette.card)
    }

    private func note(_ plan: MealTargetPlan?, _ values: MealProfileValues?) -> String {
        guard let plan, let values else {
            return "年齢（12〜100）・身長（120〜220cm）・体重（30〜250kg）を入れると計算します。"
        }
        if values.goalRate < 0 && plan.isMinor {
            return "18歳未満は成長に必要な分を優先し、減らさない量で計算しています。"
        }
        if values.goalRate < 0 && plan.isThin {
            return "BMIが18.5未満なので、減らさない量で計算しています。まず筋トレとたんぱく質で筋肉を増やすのが近道です。"
        }
        var text = "消費カロリーの目安は\(MealNumber.whole(plan.tdee))kcal。"
        if plan.weeklyLossKg > 0.05 { text += "週に約\(MealNumber.fixed1(plan.weeklyLossKg))kg減るペースです。" }
        if plan.isFloor { text += "減らしすぎを防ぐため、下限の量にしています。" }
        if let bodyFatPct = values.bodyFatPct {
            let lean = values.weightKg * (1 - bodyFatPct / 100)
            text += "いまの除脂肪体重は約\(MealNumber.fixed1(lean))kg。これを保つのが目標です。"
        }
        return text
    }

    /// 入力欄の値。足りないか、範囲の外なら nil
    private var typedValues: MealProfileValues? {
        guard let age = MealNumber.parse(self.age), let height = MealNumber.parse(self.height),
              let weight = MealNumber.parse(self.weight) else { return nil }
        let bodyFatPct = MealNumber.parse(bodyFat).flatMap { (3...70).contains($0) ? $0 : nil }
        var values = MealProfileValues(sex: sex, age: age, heightCm: height, weightKg: weight, bodyFatPct: bodyFatPct,
                                       activity: activity, goalRate: goalRate, proteinPerKg: proteinPerKg,
                                       avoid: MealFoods.avoidable.map(\.name).filter { avoid.contains($0) })
        // 体重・活動・進め方を変えたら、「推移」で足し引きした分は 0 に戻す
        if let saved = data.profile, saved.weightKg == weight, saved.activity == activity, saved.goalRate == goalRate {
            values.adjustKcal = saved.adjustKcal
        }
        return values.isValid ? values : nil
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        guard let saved = data.profile else { return }
        sex = saved.sex
        age = MealNumber.input(saved.age)
        height = MealNumber.input(saved.heightCm)
        weight = MealNumber.input(saved.weightKg)
        bodyFat = saved.bodyFatPct.map(MealNumber.input) ?? ""
        activity = saved.activity
        goalRate = saved.goalRate
        proteinPerKg = saved.proteinPerKg
        avoid = Set(saved.avoid)
    }

    private func save() {
        guard let values = typedValues else { return }
        MealStore(context: context).saveProfile(values, todayKey: data.todayKey)
        notify(MealNotice(text: "目標を保存しました"))
        finish()
    }
}

/// 食事の記録の書き出しと読み込み。Web 版と同じファイルを使う
private struct MealBackupSection: View {
    @Environment(\.modelContext) private var context

    let data: MealSnapshot
    let notify: (MealNotice) -> Void

    @State private var document: BackupDocument?
    @State private var showingExporter = false
    @State private var showingImporter = false
    @State private var preview: MealBackupPreview?
    @State private var showingChoice = false
    @State private var confirmingReplace = false
    @State private var errorText: String?

    var body: some View {
        Section {
            Button("食事の記録を書き出す", systemImage: "square.and.arrow.up", action: export)
                .fileExporter(isPresented: $showingExporter, document: document, contentType: .json,
                              defaultFilename: "meal-backup-\(data.todayKey)") { result in
                    if case .failure(let error) = result { errorText = "書き出せませんでした：\(error.localizedDescription)" }
                }
            Button("食事の記録を読み込む", systemImage: "square.and.arrow.down") { showingImporter = true }
                .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json], onCompletion: load)
                .confirmationDialog(previewText, isPresented: $showingChoice, titleVisibility: .visible) {
                    Button("いまの記録に重ねる") { apply(.merge) }
                    Button("全部置き換える", role: .destructive) { confirmingReplace = true }
                    Button("やめる", role: .cancel) {}
                }
                .alert("いまの記録を消して置き換えますか？", isPresented: $confirmingReplace) {
                    Button("置き換える", role: .destructive) { apply(.replace) }
                    Button("やめる", role: .cancel) {}
                } message: {
                    Text("いまの食事\(data.entries.count)件と体重\(data.bodyRecords.count)日分、目標、やることを消して、ファイルの中身にします。習慣と残り日数は変わりません。")
                }
            if let errorText {
                Text(errorText).font(.footnote).foregroundStyle(MealPalette.over)
            }
        } header: {
            Text("書き出しと読み込み")
        } footer: {
            Text("Web版のダッシュボードと同じファイルを使います。重ねるときは、同じ記録なら新しい方を残します。片方で消した記録は、もう片方のファイルを重ねると戻ります。記録はこのiPhoneの中だけに保存されます。")
        }
        .listRowBackground(CountdownPalette.card)
    }

    private var previewText: String {
        guard let preview else { return "" }
        let text = "食事\(preview.file.entries.count)件、体重\(preview.file.body.count)日分が入っています。"
        return preview.skippedCount > 0 ? text + "読めなかった\(preview.skippedCount)件は取り込みません。" : text
    }

    private func export() {
        errorText = nil
        do {
            document = BackupDocument(data: try MealBackupService.encode(try MealBackupService.makeFile(context: context)))
            showingExporter = true
        } catch {
            errorText = "書き出しの準備ができませんでした：\(error.localizedDescription)"
        }
    }

    private func load(_ result: Result<URL, Error>) {
        errorText = nil
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            preview = try MealBackupService.read(try Data(contentsOf: url))
            showingChoice = true
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func apply(_ mode: ImportMode) {
        guard let preview else { return }
        do {
            let count = try MealBackupService.apply(preview, mode: mode, context: context)
            notify(MealNotice(text: mode == .replace ? "ファイルの中身に置き換えました" : "\(count)件を取り込みました"))
        } catch {
            errorText = "読み込めませんでした：\(error.localizedDescription)"
        }
        self.preview = nil
    }
}
