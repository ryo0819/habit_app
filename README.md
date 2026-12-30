# habit_app

習慣とダッシュボードのiPhoneアプリ（SwiftUI）

起動するとダッシュボードが開き、今年の残り日数・目標の日までの日数・今日の習慣をまとめて見られる自作アプリです。
習慣は毎日決まった時刻に通知が来て、日付ごとの完了を後から見返せます。ホーム画面とロック画面に「残り日数」のウィジェットも置けます。

## できること

- **毎日決まった時刻に通知**：習慣ごとに `UNCalendarNotificationTrigger(repeats: true)` を予約。完了の有無では止めない
- **日付ごとの完了を見返せる**：`HabitLog` を「習慣 × 日付」で1件ずつ保存。月のカレンダーで見返し、過去の日も付け直せる
- **前日が未完了でも他の日に影響しない**：記録は日付ごとに独立。通知も記録に左右されない
- **期間を決められる**：習慣ごとに開始日と終わり方（終わらない／日付まで／回数まで）。開始日より前と終わった後は管理対象外で、達成率・連続日数・カレンダーに数えない
- **書き出し・読み込み**：習慣と全部の記録を1つのJSONファイルにして、「ファイル」アプリやiCloud Driveに保存。読み込みは「足りない分を追加」か「全部置き換える」
- **残り日数**：今年の残り（今日は含めない）、今週・今月の残り、1年を1日1つの点で並べた図、自分で決める「目標の日」の一覧
- **ウィジェット**：ホーム画面（小・中）とロック画面に今年の残り日数。目標の日はウィジェットの「ウィジェットを編集」で決める
- データはiPhoneの中だけ（SwiftData）。カレンダーへの書き込みやiCloud同期はしない
- 書き出し・読み込みの対象は習慣と記録だけ。目標の日はまだ入らない

## 画面

起動するとダッシュボード。各ページの左上のボタンか、画面の左端から右へのスワイプでメニューが開き、ページを移ります。

| ページ | 中身 |
| --- | --- |
| ダッシュボード | 上に「今年の残り」と「いちばん近い目標の日まで」を横に並べ、下に今日の習慣（タップで完了） |
| 習慣 | 週の帯か一覧の左右のスワイプで日を選び、時刻順のタイムラインで完了を付ける（もとの「今日」タブ）。習慣を長押しすると編集 |
| 記録 | 月のカレンダーで達成度を見て、日付を選ぶとその日を付け直せる。下に習慣ごとの達成率・連続・残り（タップで編集） |
| 残り日数 | 今年の残りを大きく、1年の点の図（黒は過ぎた日、赤は残りの日）、今週・今月の残り、目標の日の追加・編集・削除 |
| 設定 | 記録の書き出しと読み込み、いまのデータの件数 |

## フォルダ

| パス | 中身 |
| --- | --- |
| `prototype/index.html` | ブラウザで触れるプロトタイプ（1ファイル） |
| `ios/project.yml` | XcodeGen の設定（`.xcodeproj` を作る元） |
| `ios/HabitApp/App/` | アプリの入口、メニューのページ切り替え（`AppRouter`） |
| `ios/HabitApp/Models/` | `Habit`、`HabitLog`、`HabitSchedule`（開始日・終わり方・進み具合の計算）、`CountdownTarget`（目標の日）、`DayKey`（日付の文字列キー） |
| `ios/HabitApp/Services/` | 記録の付け外し、通知、書き出し・読み込み |
| `ios/HabitApp/Views/` | ダッシュボード・メニュー・習慣・記録・残り日数・設定・編集の画面 |
| `ios/Shared/` | 残り日数の計算と点の図。アプリとウィジェットの両方に入る |
| `ios/CountdownWidget/` | 残り日数のウィジェット（WidgetKit の拡張） |
| `ios/HabitAppTests/` | 日付キー、残り日数の計算、書き出し・読み込みのテスト |
| `docs/design.md` | 設計のまとめ |

ダッシュボードとウィジェットのコードは Xcode が無い環境で書いたもので、まだビルドしていません。最初のビルドで小さな直しが要る可能性があります。

## Xcode で開く

### XcodeGen を使う場合（おすすめ）

```sh
brew install xcodegen
cd ios
xcodegen generate
open HabitApp.xcodeproj
```

バンドルIDは `project.yml` の `APP_BUNDLE_ID`（いまは `com.ryo0819.habitapp`）で決まり、ウィジェットはその後ろに `.CountdownWidget` が付きます。
変えるときは `project.yml` だけを変えて `xcodegen generate` をやり直します。Xcode の画面でバンドルIDを書き換えると、ウィジェットとアプリが同じIDになってインストールできなくなることがあります。
Xcode の Signing & Capabilities で、`HabitApp` と `CountdownWidget` の両方のターゲットでチームを選びます。

### 手で作る場合

1. Xcode で File > New > Project > iOS > App。Interface は SwiftUI、Storage は None、最小 iOS は 17.0
2. 自動で作られる `ContentView.swift` と `<名前>App.swift` を削除
3. `ios/HabitApp/` の4つのフォルダをプロジェクトにドラッグ（ターゲットにチェック）
4. テストを使うなら Unit Testing Bundle のターゲットを足して `ios/HabitAppTests/` を入れる

XcodeGen を使わない場合は、File > New > Target > Widget Extension で `CountdownWidget` を足し、`ios/CountdownWidget/` と `ios/Shared/` を入れます（`ios/Shared/` はアプリのターゲットにも入れる）。

追加の Capability は要りません。ウィジェットはアプリのデータを読まないので、App Group も使っていません。

## 自分の iPhone に入れるとき

無料の Apple ID（Personal Team）で入れたアプリは7日で起動できなくなり、Xcode から入れ直しが要ります。ウィジェットも同じです。ウィジェットはバンドルIDを1つ多く使います（無料の Apple ID は7日で10個まで）。入れ直してもデータは残りますが、念のため書き出しをしておくと安心です。毎日使うなら有料の Apple Developer Program が楽です。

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
