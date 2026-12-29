# habit_app

習慣管理のiPhoneアプリ（SwiftUI）

毎日決まった時刻に通知が来て、日付ごとの完了を後から見返せる、自作の習慣管理アプリです。

## できること

- **毎日決まった時刻に通知**：習慣ごとに `UNCalendarNotificationTrigger(repeats: true)` を予約。完了の有無では止めない
- **日付ごとの完了を見返せる**：`HabitLog` を「習慣 × 日付」で1件ずつ保存。月のカレンダーで見返し、過去の日も付け直せる
- **前日が未完了でも他の日に影響しない**：記録は日付ごとに独立。通知も記録に左右されない
- **書き出し・読み込み**：習慣と全部の記録を1つのJSONファイルにして、「ファイル」アプリやiCloud Driveに保存。読み込みは「足りない分を追加」か「全部置き換える」
- データはiPhoneの中だけ（SwiftData）。カレンダーへの書き込みやiCloud同期はしない

## 画面

| タブ | 中身 |
| --- | --- |
| 今日 | 週の帯で日を選び、時刻順のタイムラインで完了を付ける（3案のうち案Bの画面） |
| 記録 | 月のカレンダーで達成度を見て、日付を選ぶとその日を付け直せる（案Aの画面） |
| 設定 | 記録の書き出しと読み込み、いまのデータの件数 |

## フォルダ

| パス | 中身 |
| --- | --- |
| `prototype/index.html` | ブラウザで触れるプロトタイプ（1ファイル） |
| `ios/project.yml` | XcodeGen の設定（`.xcodeproj` を作る元） |
| `ios/HabitApp/App/` | アプリの入口 |
| `ios/HabitApp/Models/` | `Habit`、`HabitLog`、`DayKey`（日付の文字列キー） |
| `ios/HabitApp/Services/` | 記録の付け外し、通知、書き出し・読み込み |
| `ios/HabitApp/Views/` | 今日・記録・設定・習慣の編集の画面 |
| `ios/HabitAppTests/` | 日付キーと書き出し・読み込みのテスト |
| `docs/design.md` | 設計のまとめ |

Swift のコードは Xcode が無い環境で書いたもので、まだビルドしていません。最初のビルドで小さな直しが要る可能性があります。

## Xcode で開く

### XcodeGen を使う場合（おすすめ）

```sh
brew install xcodegen
cd ios
xcodegen generate
open HabitApp.xcodeproj
```

`project.yml` の `bundleIdPrefix` と `PRODUCT_BUNDLE_IDENTIFIER` を自分のものに変え、Signing でチームを選びます。

### 手で作る場合

1. Xcode で File > New > Project > iOS > App。Interface は SwiftUI、Storage は None、最小 iOS は 17.0
2. 自動で作られる `ContentView.swift` と `<名前>App.swift` を削除
3. `ios/HabitApp/` の4つのフォルダをプロジェクトにドラッグ（ターゲットにチェック）
4. テストを使うなら Unit Testing Bundle のターゲットを足して `ios/HabitAppTests/` を入れる

追加の Capability や Info.plist の設定は要りません（ローカル通知とファイルの読み書きだけのため）。

## 自分の iPhone に入れるとき

無料の Apple ID（Personal Team）で入れたアプリは7日で起動できなくなり、Xcode から入れ直しが要ります。入れ直してもデータは残りますが、念のため書き出しをしておくと安心です。毎日使うなら有料の Apple Developer Program が楽です。

ブラウザのプロトタイプで書き出したファイルは、習慣のIDの形がアプリと違うため、アプリでは読み込めません。

## このリポジトリは SHA-256 方式

GitHub の SHA-256 リポジトリ（2026年12月時点でプレビュー）として作ってあります。ふつうの SHA-1 方式と次の点が違います。

- 使う Git は 2.30 以降（`git --version` で確認）。中身のあるこのリポジトリなら、それで clone・push できます
- コミットのIDが64文字になります（SHA-1 は40文字）。IDを40文字前提で扱うスクリプトやツールは使えないことがあります
- SHA-1 方式のリポジトリとは、直接 push・pull できません。ほかのリポジトリからコードを持ってくるときは、ファイルとしてコピーしてコミットします
- 方式はあとから変えられません
- Xcode の Source Control や GUI の Git クライアントが SHA-256 に対応しているかは未確認です。うまく動かないときは、ターミナルの `git` を使ってください

```sh
git clone https://github.com/ryo0819/habit_app.git
cd habit_app
git rev-parse --show-object-format   # sha256 と出れば正しく取れています
```
