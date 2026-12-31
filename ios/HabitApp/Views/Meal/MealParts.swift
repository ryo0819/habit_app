import SwiftUI

/// 食事ページの色。3 色は、黒いカードの上で、色の見え方が違う人にも区別できる組み合わせ。
/// 色だけに頼らず、必ず名前か P／F／C を添える。
extension MealNutrient {
    var color: Color {
        switch self {
        // #E0506A
        case .protein: Color(red: 0.878, green: 0.314, blue: 0.416)
        // #BF9200
        case .fat: Color(red: 0.749, green: 0.573, blue: 0.0)
        // #7D7AFF
        case .carb: Color(red: 0.490, green: 0.478, blue: 1.0)
        case .kcal: Color.primary
        }
    }
}

/// 超過を伝える色（オレンジ。赤はアプリの基調色なので使わない）
enum MealPalette {
    static let over = Color.orange
}

extension View {
    /// ダッシュボードと同じ見た目のカード
    func mealCard(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CountdownPalette.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// 見出しとカードのまとまり
struct MealSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// 「532kcal P43 F8 C72」
struct MealMacroText: View {
    let macros: MealMacros

    var body: some View {
        HStack(spacing: 7) {
            Text(verbatim: "\(MealNumber.whole(macros.kcal))kcal").fontWeight(.semibold)
            ForEach(MealNutrient.pfc, id: \.self) { nutrient in
                Text(verbatim: "\(nutrient.shortLabel)\(MealNumber.whole(macros[nutrient]))")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.footnote)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

/// カロリーの内訳の横棒。数は隣の MealMacroText にあるので、読み上げない
struct MealMixBar: View {
    let macros: MealMacros
    private let width: CGFloat = 140

    var body: some View {
        HStack(spacing: 2) {
            ForEach(MealNutrient.pfc, id: \.self) { nutrient in
                nutrient.color.frame(width: max(0, (width - 4) * macros.energyShare(of: nutrient)))
            }
        }
        .frame(width: width, height: 6, alignment: .leading)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// 丸い「＋」
struct MealAddButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(CountdownPalette.track, in: Circle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

/// 食品 1 つの行。＋で追加する
struct MealFoodRow: View {
    let food: MealFood
    let add: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(food.name).font(.body.weight(.semibold))
                if !food.serving.isEmpty {
                    Text(food.serving).font(.footnote).foregroundStyle(.secondary)
                }
                MealMacroText(macros: food.macros)
                HStack(spacing: 10) {
                    MealMixBar(macros: food.macros)
                    if let badge = food.badge {
                        Text(badge)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(CountdownPalette.track, in: Capsule())
                    }
                }
            }
            Spacer(minLength: 0)
            MealAddButton(label: "\(food.name)を追加", action: add)
        }
        .padding(.vertical, 4)
    }
}

/// 数を入れる欄
struct MealNumberField: View {
    let title: String
    @Binding var text: String
    var placeholder: String = ""

    var body: some View {
        LabeledContent(title) {
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
    }
}

/// チェックの丸
struct MealCheckMark: View {
    let isDone: Bool

    var body: some View {
        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(isDone ? CountdownPalette.accent : Color.secondary)
    }
}

/// 画面の下に出す知らせ。取り消せるものは「取り消す」を付ける
struct MealNotice: Identifiable {
    let id = UUID()
    let text: String
    var undo: (() -> Void)?
}

struct MealNoticeBar: View {
    let notice: MealNotice
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(notice.text)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let undo = notice.undo {
                Button("取り消す") {
                    undo()
                    dismiss()
                }
                .font(.subheadline.weight(.bold))
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, notice.undo == nil ? 14 : 4)
        .background(CountdownPalette.track, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
        .padding(16)
        .accessibilityElement(children: .contain)
    }
}
