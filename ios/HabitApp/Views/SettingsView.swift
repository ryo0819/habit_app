import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// 「設定」ページ。記録の書き出しと読み込み。
struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var habits: [Habit]
    @Query private var logs: [HabitLog]
    @Query private var mealEntries: [MealEntry]
    @AppStorage("lastExportAt") private var lastExportAt: Double = 0

    @State private var exportDocument: BackupDocument?
    @State private var showingExporter = false
    @State private var showingImporter = false
    @State private var preview: BackupPreview?
    @State private var showingChoice = false
    @State private var confirmingReplace = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("記録を書き出す", systemImage: "square.and.arrow.up", action: export)
                    Button("記録を読み込む", systemImage: "square.and.arrow.down") { showingImporter = true }
                } header: {
                    Text("バックアップ")
                } footer: {
                    Text("最後に書き出した日時：\(lastExportText)。iPhoneを替えるときやデータが消えたときに、書き出したファイルから戻せます。ここで書き出すのは習慣だけで、食事の記録は「食事」ページの「目標」から書き出します。")
                }
                Section("いまのデータ") {
                    LabeledContent("習慣", value: "\(habits.count)件")
                    LabeledContent("完了の記録", value: "\(logs.count)件")
                    LabeledContent("食事の記録", value: "\(mealEntries.count)件")
                    LabeledContent("保存先", value: "このiPhoneの中だけ")
                }
            }
            .navigationTitle("設定")
            .menuToolbar()
            .fileExporter(isPresented: $showingExporter, document: exportDocument, contentType: .json,
                          defaultFilename: "habit-backup-\(DayKey.make(.now))") { result in
                switch result {
                case .success: lastExportAt = Date.now.timeIntervalSince1970
                case .failure(let error): message = "書き出せませんでした：\(error.localizedDescription)"
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json], onCompletion: load)
            .confirmationDialog(previewText, isPresented: $showingChoice, titleVisibility: .visible) {
                Button("足りない分を追加") { apply(.merge) }
                Button("全部置き換える", role: .destructive) { confirmingReplace = true }
                Button("やめる", role: .cancel) { preview = nil }
            }
            .alert("今のデータを消して置き換えますか？", isPresented: $confirmingReplace) {
                Button("置き換える", role: .destructive) { apply(.replace) }
                Button("やめる", role: .cancel) { preview = nil }
            } message: {
                Text("いまの習慣 \(habits.count)件と記録 \(logs.count)件を消して、ファイルの中身にします。")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            }
        }
    }

    private var lastExportText: String {
        lastExportAt == 0 ? "まだありません"
            : Date(timeIntervalSince1970: lastExportAt).formatted(date: .abbreviated, time: .shortened)
    }

    private var previewText: String {
        guard let p = preview else { return "" }
        var text = "習慣 \(p.habitCount)件、記録 \(p.logCount)件が入っています。"
        if let first = p.firstDay, let last = p.lastDay { text += "（\(first)〜\(last)）" }
        if p.skippedCount > 0 { text += " 読めなかった \(p.skippedCount)件は取り込みません。" }
        return text
    }

    private func export() {
        do {
            let file = try BackupService.makeFile(context: context)
            exportDocument = BackupDocument(data: try BackupService.encode(file))
            showingExporter = true
        } catch {
            message = "書き出しの準備ができませんでした：\(error.localizedDescription)"
        }
    }

    private func load(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            preview = BackupService.preview(try BackupService.decode(data))
            showingChoice = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func apply(_ mode: ImportMode) {
        guard let preview else { return }
        do {
            let result = try BackupService.apply(preview, mode: mode, context: context)
            message = mode == .replace
                ? "置き換えました。通知も予約し直しました。"
                : "習慣 \(result.addedHabits)件と記録 \(result.addedLogs)件を追加しました。通知も予約し直しました。"
        } catch {
            message = "読み込めませんでした：\(error.localizedDescription)"
        }
        self.preview = nil
    }
}
