import SwiftUI

/// 「食べもの」。食材と料理の PFC を、残りに合う順などで並べる
struct MealFoodsView: View {
    enum Order: String, CaseIterable, Identifiable {
        case fit, protein, kcal

        var id: String { rawValue }

        var label: String {
            switch self {
            case .fit: "残りのPFCに合う順"
            case .protein: "たんぱく質の割合が高い順"
            case .kcal: "カロリーが低い順"
            }
        }
    }

    let data: MealSnapshot
    let dayKey: String
    let add: ([MealDraft], MealKind) -> Void

    @State private var query = ""
    /// nil はすべて
    @State private var category: MealFoodCategory?
    @State private var order = Order.fit

    var body: some View {
        let foods = sortedFoods
        List {
            Section {
                TextField("食材・料理名で探す", text: $query)
                    .autocorrectionDisabled()
                Picker("分類", selection: $category) {
                    Text("すべて").tag(MealFoodCategory?.none)
                    ForEach(MealFoodCategory.allCases) { Text($0.label).tag(MealFoodCategory?.some($0)) }
                }
                Picker("並び順", selection: $order) {
                    ForEach(Order.allCases) { Text($0.label).tag($0) }
                }
            }
            .listRowBackground(CountdownPalette.card)

            Section {
                if foods.isEmpty {
                    Text("見つかりません。「今日」の「食べたものを記録」から、数字で入力できます。").foregroundStyle(.secondary)
                }
                ForEach(foods) { food in
                    MealFoodRow(food: food) { record(food) }
                }
            } header: {
                legend
            } footer: {
                Text("値は目安です。市販品は、袋の栄養成分表示のほうが正確です。")
            }
            .listRowBackground(CountdownPalette.card)

            Section("買いものの目安") {
                ForEach(MealFoods.stock) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                            Text(item.note).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(item.amount).fontWeight(.semibold)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .listRowBackground(CountdownPalette.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            ForEach(MealNutrient.pfc, id: \.self) { nutrient in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3).fill(nutrient.color).frame(width: 10, height: 10)
                    Text("\(nutrient.shortLabel) \(nutrient.label)")
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var sortedFoods: [MealFood] {
        let avoid = data.profile?.avoid ?? []
        let matches = MealFoods.matcher(for: query)
        let foods = MealFoods.all.filter {
            (category == nil || $0.category == category)
                && $0.isAllowed(avoiding: avoid)
                && matches($0.name)
        }
        switch order {
        case .fit:
            let room = MealRoom(eaten: data.entries(on: dayKey).map(\.eaten), target: data.target(on: dayKey),
                                hour: data.hour(on: dayKey))
            return MealSuggest.sortedByFit(foods, room: room)
        case .protein:
            return foods.sorted { $0.macros.protein / $0.macros.kcal > $1.macros.protein / $1.macros.kcal }
        case .kcal:
            return foods.sorted { $0.macros.kcal < $1.macros.kcal }
        }
    }

    private func record(_ food: MealFood) {
        let meal = MealSuggest.defaultMeal(eaten: data.entries(on: dayKey).map(\.eaten),
                                           hour: data.hour(on: dayKey), kcal: food.macros.kcal)
        add([food.draft], meal)
    }
}
