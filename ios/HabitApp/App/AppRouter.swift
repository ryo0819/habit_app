import Observation
import SwiftUI

/// 左上のメニューから行けるページ
enum AppPage: String, CaseIterable, Identifiable {
    case dashboard, habits, history, meal, countdown, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "ダッシュボード"
        case .habits: "習慣"
        case .history: "記録"
        case .meal: "食事"
        case .countdown: "残り日数"
        case .settings: "設定"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .habits: "checklist"
        case .history: "calendar"
        case .meal: "fork.knife"
        case .countdown: "hourglass"
        case .settings: "gearshape"
        }
    }
}

/// いま開いているページと、メニューが開いているか
@MainActor
@Observable
final class AppRouter {
    var page: AppPage = .dashboard
    var isMenuOpen = false

    func openMenu() {
        withAnimation(.easeOut(duration: 0.2)) { isMenuOpen = true }
    }

    func closeMenu() {
        withAnimation(.easeOut(duration: 0.2)) { isMenuOpen = false }
    }

    func go(to page: AppPage) {
        self.page = page
        closeMenu()
    }
}
