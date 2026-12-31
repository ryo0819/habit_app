import Foundation

/// 過不足を見る栄養
enum MealNutrient: CaseIterable, Sendable {
    case protein, fat, carb, kcal

    var label: String {
        switch self {
        case .protein: "たんぱく質"
        case .fat: "脂質"
        case .carb: "炭水化物"
        case .kcal: "カロリー"
        }
    }

    /// 表や一覧で使う短い名前
    var shortLabel: String {
        switch self {
        case .protein: "P"
        case .fat: "F"
        case .carb: "C"
        case .kcal: "kcal"
        }
    }

    /// お弁当箱と表に出す 3 つ
    static let pfc: [MealNutrient] = [.protein, .fat, .carb]
}

/// たんぱく質・脂質・炭水化物（g）とカロリー（kcal）
struct MealMacros: Equatable, Sendable {
    var protein: Double = 0
    var fat: Double = 0
    var carb: Double = 0
    var kcal: Double = 0

    static let zero = MealMacros()

    subscript(nutrient: MealNutrient) -> Double {
        get {
            switch nutrient {
            case .protein: protein
            case .fat: fat
            case .carb: carb
            case .kcal: kcal
            }
        }
        set {
            switch nutrient {
            case .protein: protein = newValue
            case .fat: fat = newValue
            case .carb: carb = newValue
            case .kcal: kcal = newValue
            }
        }
    }

    static func + (lhs: MealMacros, rhs: MealMacros) -> MealMacros {
        MealMacros(protein: lhs.protein + rhs.protein, fat: lhs.fat + rhs.fat,
                   carb: lhs.carb + rhs.carb, kcal: lhs.kcal + rhs.kcal)
    }

    static func * (lhs: MealMacros, rhs: Double) -> MealMacros {
        MealMacros(protein: lhs.protein * rhs, fat: lhs.fat * rhs, carb: lhs.carb * rhs, kcal: lhs.kcal * rhs)
    }

    /// P×4＋F×9＋C×4
    static func kcal(protein: Double, fat: Double, carb: Double) -> Double {
        (protein * 4 + fat * 9 + carb * 4).rounded()
    }

    /// カロリーの内訳（0〜1）
    func energyShare(of nutrient: MealNutrient) -> Double {
        let total = protein * 4 + fat * 9 + carb * 4
        guard total > 0 else { return 0 }
        switch nutrient {
        case .protein: return protein * 4 / total
        case .fat: return fat * 9 / total
        case .carb: return carb * 4 / total
        case .kcal: return 1
        }
    }
}

extension Sequence where Element == MealMacros {
    func total() -> MealMacros { reduce(.zero, +) }
}

/// いつ食べたか。rawValue は保存と書き出しファイルに使うので変えない
enum MealKind: String, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, dinner, snack

    var id: String { rawValue }

    var label: String {
        switch self {
        case .breakfast: "朝"
        case .lunch: "昼"
        case .dinner: "夕"
        case .snack: "間食"
        }
    }
}

/// 提案の計算に使う「食べたもの」
struct MealEaten: Sendable {
    let meal: MealKind
    let total: MealMacros
}

/// これから記録する 1 品。macros は 1 倍のときの量
struct MealDraft: Equatable, Sendable {
    var name: String
    var serving: String = ""
    var quantity: Double = 1
    var macros: MealMacros
}

enum MealSex: String, CaseIterable, Identifiable, Sendable {
    case male, female

    var id: String { rawValue }
    var label: String { self == .male ? "男性" : "女性" }
}

/// 目標の計算に使う本人の情報
struct MealProfileValues: Equatable, Sendable {
    var sex: MealSex = .male
    var age: Double = 35
    var heightCm: Double = 170
    var weightKg: Double = 70
    var bodyFatPct: Double?
    /// 基礎代謝に掛ける活動量
    var activity: Double = 1.65
    /// 消費カロリーに対する増減（-0.15 なら 15% 少なく）
    var goalRate: Double = -0.15
    var proteinPerKg: Double = 2
    /// 「推移」の判定で足し引きした分（kcal）
    var adjustKcal: Double = 0
    /// 提案から外す食材
    var avoid: [String] = []

    /// 自分の数字を入れるまで使う仮の値
    static let placeholder = MealProfileValues()

    /// 計算できる範囲か。Web 版と同じ決まり
    var isValid: Bool {
        (12...100).contains(age) && (120...220).contains(heightCm) && (30...250).contains(weightKg)
            && (1.2...2.5).contains(activity) && (-0.2...0.2).contains(goalRate) && (1...3).contains(proteinPerKg)
    }
}

/// 入力と表示の数
enum MealNumber {
    static let maxMacro: Double = 1000
    static let maxKcal: Double = 10000
    static let maxQuantity: Double = 30

    /// 四捨五入して「1,234」
    static func whole(_ value: Double) -> String { Int(value.rounded()).formatted() }

    /// 小数第 1 位まで（「70.0」）
    static func fixed1(_ value: Double) -> String { String(format: "%.1f", value) }

    /// 入力欄に入れる形。70 は「70」、17.8 は「17.8」
    static func input(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }

    /// 入力欄の文字を数にする。全角と「,」の小数点も読む。空や数でないものは nil
    static func parse(_ text: String) -> Double? {
        let half = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        let trimmed = half.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(trimmed), value.isFinite else { return nil }
        return value
    }
}
