import SwiftUI

/// 食べたものを選んで、まとめて記録する
struct MealAddSheet: View {
    @Environment(\.dismiss) private var dismiss

    let entries: [MealEntry]
    let save: ([MealDraft], MealKind) -> Void

    @State private var meal: MealKind
    @State private var isTypingNumbers = false
    @State private var query = ""
    @State private var tray: [MealDraft] = []

    private let frequentCount = 8

    init(initialMeal: MealKind, entries: [MealEntry], save: @escaping ([MealDraft], MealKind) -> Void) {
        self.entries = entries
        self.save = save
        _meal = State(initialValue: initialMeal)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("いつ食べたか", selection: $meal) {
                        ForEach(MealKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("入力のしかた", selection: $isTypingNumbers) {
                        Text("さがす").tag(false)
                        Text("数字で入力").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                if !tray.isEmpty { traySection }
                if isTypingNumbers {
                    MealNumberSection { put($0) }
                } else {
                    searchSection
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("食べたものを記録")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("\(meal.label)に記録") {
                        save(tray, meal)
                        dismiss()
                    }
                    .disabled(tray.isEmpty)
                }
            }
        }
    }

    private var searchSection: some View {
        Section {
            TextField("鮭、牛丼、ごはんなど", text: $query)
                .autocorrectionDisabled()
            let foods = foundFoods
            if foods.isEmpty {
                Text("見つかりません。「数字で入力」を使ってください。").foregroundStyle(.secondary)
            }
            ForEach(foods) { food in
                MealFoodRow(food: food) { put(food.draft) }
            }
        }
    }

    private var traySection: some View {
        Section {
            ForEach(tray.indices, id: \.self) { index in
                // 量の「−」で行が減るときに、古い番号で読みにいかないようにする
                if tray.indices.contains(index) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(tray[index].name)
                            Text(tray[index].serving).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        stepButton("minus", label: "\(tray[index].name)を減らす") { step(index, by: -0.5) }
                        Text(MealNumber.input(tray[index].quantity)).monospacedDigit().frame(minWidth: 32)
                        stepButton("plus", label: "\(tray[index].name)を増やす") { step(index, by: 0.5) }
                    }
                }
            }
        } header: {
            Text("選んだもの")
        } footer: {
            MealMacroText(macros: tray.map { $0.macros * $0.quantity }.total())
        }
    }

    private func stepButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: systemImage).frame(width: 44, height: 44) }
            .buttonStyle(.borderless)
            .accessibilityLabel(label)
    }

    private func put(_ draft: MealDraft) {
        if let index = tray.firstIndex(where: { $0.name == draft.name && $0.macros == draft.macros }) {
            tray[index].quantity += draft.quantity
        } else {
            tray.append(draft)
        }
    }

    private func step(_ index: Int, by amount: Double) {
        guard tray.indices.contains(index) else { return }
        let next = tray[index].quantity + amount
        if next <= 0 {
            tray.remove(at: index)
        } else if next <= MealNumber.maxQuantity {
            tray[index].quantity = next
        }
    }

    /// よく食べるもの（回数の多い順）のあとに、食品の表
    private var foundFoods: [MealFood] {
        let isSearching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        let often = frequentFoods.filter { MealFoods.matches($0.name, query: query) }
            .prefix(isSearching ? Int.max : frequentCount)
        let names = Set(often.map(\.name))
        let others = MealFoods.all.filter { !names.contains($0.name) && MealFoods.matches($0.name, query: query) }
        return Array(often) + others
    }

    /// 値は最後に記録したものを使う（entries は古い順）
    private var frequentFoods: [MealFood] {
        var counts: [String: (food: MealFood, count: Int)] = [:]
        for entry in entries {
            let known = MealFoods.all.first { $0.name == entry.name }
            let food = MealFood(name: entry.name, serving: entry.serving, macros: entry.unit,
                                category: known?.category ?? .snack, contains: known?.contains ?? [],
                                roles: known?.roles ?? [])
            counts[entry.name] = (food, (counts[entry.name]?.count ?? 0) + 1)
        }
        return counts.values
            .sorted { $0.count == $1.count ? $0.food.name < $1.food.name : $0.count > $1.count }
            .map { $0.food }
    }
}

/// 栄養成分表示を見ながら、数字で入れる
private struct MealNumberSection: View {
    let add: (MealDraft) -> Void

    @State private var name = ""
    @State private var protein = ""
    @State private var fat = ""
    @State private var carb = ""
    @State private var kcal = ""

    var body: some View {
        Section {
            TextField("名前（プロテインバーなど）", text: $name)
            MealNumberField(title: "たんぱく質（g）", text: $protein, placeholder: "0")
            MealNumberField(title: "脂質（g）", text: $fat, placeholder: "0")
            MealNumberField(title: "炭水化物（g）", text: $carb, placeholder: "0")
            MealNumberField(title: "カロリー（kcal）", text: $kcal, placeholder: "空欄なら自動")
            Button("選んだものに入れる") {
                guard let macros else { return }
                let title = name.trimmingCharacters(in: .whitespaces)
                add(MealDraft(name: title.isEmpty ? "手入力" : String(title.prefix(80)), macros: macros))
                name = ""
                protein = ""
                fat = ""
                carb = ""
                kcal = ""
            }
            .disabled(macros == nil)
        } footer: {
            Text("たんぱく質・脂質・炭水化物かカロリーを入れると、追加できます。")
        }
    }

    private var macros: MealMacros? { MealMacros(protein: protein, fat: fat, carb: carb, kcal: kcal) }
}

private extension MealMacros {
    /// 入力欄の文字から作る。空欄は 0、カロリーの空欄は自動。範囲の外なら nil
    init?(protein: String, fat: String, carb: String, kcal: String) {
        let p = MealNumber.parse(protein) ?? 0
        let f = MealNumber.parse(fat) ?? 0
        let c = MealNumber.parse(carb) ?? 0
        let total = MealNumber.parse(kcal) ?? MealMacros.kcal(protein: p, fat: f, carb: c)
        guard MealBackupService.isMacros(p, f, c, total), total > 0 else { return nil }
        self.init(protein: p, fat: f, carb: c, kcal: total)
    }
}

/// 記録した 1 品を直す
struct MealEditSheet: View {
    @Environment(\.dismiss) private var dismiss

    let save: (MealDraft, MealKind) -> Void
    let delete: () -> Void
    private let serving: String

    @State private var name: String
    @State private var meal: MealKind
    @State private var quantity: String
    @State private var protein: String
    @State private var fat: String
    @State private var carb: String
    @State private var kcal: String

    init(item: MealEditing, save: @escaping (MealDraft, MealKind) -> Void, delete: @escaping () -> Void) {
        self.save = save
        self.delete = delete
        serving = item.draft.serving
        _name = State(initialValue: item.draft.name)
        _meal = State(initialValue: item.meal)
        _quantity = State(initialValue: MealNumber.input(item.draft.quantity))
        _protein = State(initialValue: MealNumber.input(item.draft.macros.protein))
        _fat = State(initialValue: MealNumber.input(item.draft.macros.fat))
        _carb = State(initialValue: MealNumber.input(item.draft.macros.carb))
        _kcal = State(initialValue: MealNumber.input(item.draft.macros.kcal))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名前", text: $name)
                    Picker("いつ", selection: $meal) {
                        ForEach(MealKind.allCases) { Text($0.label).tag($0) }
                    }
                    MealNumberField(title: "食べた量（倍）", text: $quantity)
                }
                Section {
                    MealNumberField(title: "たんぱく質（g）", text: $protein)
                    MealNumberField(title: "脂質（g）", text: $fat)
                    MealNumberField(title: "炭水化物（g）", text: $carb)
                    MealNumberField(title: "カロリー（kcal）", text: $kcal, placeholder: "空欄なら自動")
                } footer: {
                    Text("栄養の値は、1倍のときの量です。")
                }
                Section {
                    Button("この記録を削除", role: .destructive) {
                        dismiss()
                        delete()
                    }
                }
            }
            .navigationTitle("記録を直す")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard let draft else { return }
                        save(draft, meal)
                        dismiss()
                    }
                    .disabled(draft == nil)
                }
            }
        }
    }

    private var draft: MealDraft? {
        let title = name.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty,
              let quantity = MealNumber.parse(self.quantity), (0.01...MealNumber.maxQuantity).contains(quantity),
              let macros = MealMacros(protein: protein, fat: fat, carb: carb, kcal: kcal) else { return nil }
        return MealDraft(name: String(title.prefix(80)), serving: serving, quantity: quantity, macros: macros)
    }
}
