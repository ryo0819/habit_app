import SwiftUI

/// 起動するとダッシュボード。左上のボタンか、画面の左端からのスワイプでメニューが開き、各ページへ移る。
struct RootView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        ZStack(alignment: .leading) {
            page(router.page)
            if router.isMenuOpen {
                Button { router.closeMenu() } label: {
                    Color.black.opacity(0.55)
                }
                .buttonStyle(.plain)
                .ignoresSafeArea()
                .accessibilityLabel("メニューを閉じる")
                .transition(.opacity)
                .zIndex(1)
                SideMenu()
                    .transition(.move(edge: .leading))
                    .zIndex(2)
            }
        }
        .onLeftEdgeSwipe { router.openMenu() }
    }

    @ViewBuilder
    private func page(_ page: AppPage) -> some View {
        switch page {
        case .dashboard: DashboardView()
        case .habits: TodayView()
        case .history: HistoryView()
        case .meal: MealView()
        case .countdown: CountdownView()
        case .settings: SettingsView()
        }
    }
}

/// 左から出るメニュー
struct SideMenu: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("メニュー")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            ForEach(AppPage.allCases) { page in
                let selected = page == router.page
                Button { router.go(to: page) } label: {
                    Label(page.title, systemImage: page.systemImage)
                        .font(.body.weight(selected ? .bold : .regular))
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .padding(.horizontal, 12)
                        .background(selected ? CountdownPalette.track : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 24)
        .padding(.horizontal, 16)
        .frame(width: 280)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(CountdownPalette.card.ignoresSafeArea())
    }
}

/// 各ページの左上に置くメニューボタン
struct MenuButton: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.openMenu() } label: {
            Image(systemName: "line.3.horizontal")
        }
        .accessibilityLabel("メニューを開く")
    }
}

extension View {
    /// NavigationStack の中の画面に、左上のメニューボタンを足す
    func menuToolbar() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) { MenuButton() }
        }
    }
}
