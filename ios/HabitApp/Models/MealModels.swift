import Foundation
import SwiftData

// 食事ページのデータ。ほかのモデルと同じく、全プロパティに既定値を持たせ、unique 制約は付けない
// （あとで iCloud 同期を足すときにそのまま使えるように）。1 日 1 件などの決まりは MealStore が守る。
// id は、Web 版と記録を移し合うので UUID ではなく文字列で持つ。

/// 食べたもの 1 品。栄養の値は quantity が 1 のときの量
@Model
final class MealEntry {
    var id: String = UUID().uuidString
    /// 食べた日（DayKey）
    var dayKey: String = ""
    /// MealKind の rawValue
    var mealRaw: String = "lunch"
    var name: String = ""
    var serving: String = ""
    var quantity: Double = 1
    var protein: Double = 0
    var fat: Double = 0
    var carb: Double = 0
    var kcal: Double = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(id: String = UUID().uuidString, dayKey: String, meal: MealKind, draft: MealDraft,
         createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.dayKey = dayKey
        self.mealRaw = meal.rawValue
        self.name = draft.name
        self.serving = draft.serving
        self.quantity = draft.quantity
        self.protein = draft.macros.protein
        self.fat = draft.macros.fat
        self.carb = draft.macros.carb
        self.kcal = draft.macros.kcal
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var meal: MealKind {
        get { MealKind(rawValue: mealRaw) ?? .snack }
        set { mealRaw = newValue.rawValue }
    }

    /// 1 倍のときの量
    var unit: MealMacros {
        get { MealMacros(protein: protein, fat: fat, carb: carb, kcal: kcal) }
        set {
            protein = newValue.protein
            fat = newValue.fat
            carb = newValue.carb
            kcal = newValue.kcal
        }
    }

    /// 食べた量
    var total: MealMacros { unit * quantity }
    var eaten: MealEaten { MealEaten(meal: meal, total: total) }

    var draft: MealDraft {
        get { MealDraft(name: name, serving: serving, quantity: quantity, macros: unit) }
        set {
            name = newValue.name
            serving = newValue.serving
            quantity = newValue.quantity
            unit = newValue.macros
        }
    }
}

/// 目標の計算に使う本人の情報（1 件だけ）
@Model
final class MealProfile {
    var sexRaw: String = "male"
    var age: Double = 35
    var heightCm: Double = 170
    var weightKg: Double = 70
    var bodyFatPct: Double?
    var activity: Double = 1.65
    var goalRate: Double = -0.15
    var proteinPerKg: Double = 2
    var adjustKcal: Double = 0
    var avoid: [String] = []
    var updatedAt: Date = Date()

    init(values: MealProfileValues, updatedAt: Date = .now) {
        self.updatedAt = updatedAt
        self.values = values
    }

    var values: MealProfileValues {
        get {
            MealProfileValues(sex: MealSex(rawValue: sexRaw) ?? .male, age: age, heightCm: heightCm,
                              weightKg: weightKg, bodyFatPct: bodyFatPct, activity: activity, goalRate: goalRate,
                              proteinPerKg: proteinPerKg, adjustKcal: adjustKcal, avoid: avoid)
        }
        set {
            sexRaw = newValue.sex.rawValue
            age = newValue.age
            heightCm = newValue.heightCm
            weightKg = newValue.weightKg
            bodyFatPct = newValue.bodyFatPct
            activity = newValue.activity
            goalRate = newValue.goalRate
            proteinPerKg = newValue.proteinPerKg
            adjustKcal = newValue.adjustKcal
            avoid = newValue.avoid
        }
    }
}

/// 体重と体脂肪率。1 日 1 件
@Model
final class MealBodyRecord {
    var dayKey: String = ""
    var weightKg: Double?
    var bodyFatPct: Double?
    var updatedAt: Date = Date()

    init(dayKey: String, weightKg: Double?, bodyFatPct: Double?, updatedAt: Date = .now) {
        self.dayKey = dayKey
        self.weightKg = weightKg
        self.bodyFatPct = bodyFatPct
        self.updatedAt = updatedAt
    }
}

/// 「やること」を済ませた印。行がある = 済み（HabitLog と同じ考え方）
@Model
final class MealTaskCheck {
    var taskID: String = ""
    var dayKey: String = ""

    init(taskID: String, dayKey: String) {
        self.taskID = taskID
        self.dayKey = dayKey
    }
}

/// 自分で足した「やること」と、外した既定の項目
@Model
final class MealTask {
    var id: String = UUID().uuidString
    /// 既定の項目を外した印のときは空
    var title: String = ""
    /// 週に何回か。0 は毎日
    var perWeek: Int = 0
    var isHidden: Bool = false
    var updatedAt: Date = Date()

    init(id: String = UUID().uuidString, title: String, perWeek: Int, isHidden: Bool = false,
         updatedAt: Date = .now) {
        self.id = id
        self.title = title
        self.perWeek = perWeek
        self.isHidden = isHidden
        self.updatedAt = updatedAt
    }
}

/// その日の目標の控え。あとで目標を変えても、過去の過不足が変わらないように残す
@Model
final class MealDayTarget {
    var dayKey: String = ""
    var protein: Double = 0
    var fat: Double = 0
    var carb: Double = 0
    var kcal: Double = 0

    init(dayKey: String, target: MealMacros) {
        self.dayKey = dayKey
        self.target = target
    }

    var target: MealMacros {
        get { MealMacros(protein: protein, fat: fat, carb: carb, kcal: kcal) }
        set {
            protein = newValue.protein
            fat = newValue.fat
            carb = newValue.carb
            kcal = newValue.kcal
        }
    }
}
