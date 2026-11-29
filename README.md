# Typle for iPad and Mac（SwiftUI）

Typle の iPadOS 版と macOS 版です。Web 版（[typle-r](https://github.com/Sparklingstadt/typle-r)）と同じ判定・記録・ベストの規則で、iPad は Magic Keyboard などのハードウェアキーボードでもソフトウェアキーボードでも、Mac は Mac のキーボードで練習できます。設計は `docs/specs/2026-10-20-ipad-app-design.md`・`docs/specs/2026-10-20-ipad-web-look-design.md` にあります。

2つのアプリは同じ SwiftUI のコード（`Shared/`）と共通の規則（`TypleCore/`）を1つのプロジェクトでビルドします。iPad と Mac で違うところは `#if os(macOS)` と、それぞれのフォルダー（`iPad/`・`Mac/`）にあります。

- typle-r v0.90.0 で、typle-r の `ios/` からこのリポジトリに移しました（`ios/` の履歴も引き継いでいます）。コミットの `(Sparklingstadt/typle-r#N)` は typle-r の PR で、それまでのリリースノートは typle-r の README にあります。
- Mac 版は typle-r v0.88.0 から別のリポジトリ（typle-macos、旧 typle-m）で iPad 版の写しを持っていましたが、v0.61.0 でこのリポジトリにまとめ、typle-macos はアーカイブしました。両方の版は同じ番号（`project.yml` の `MARKETING_VERSION`）です。

## 必要なもの

- Xcode 16 以上を入れた Mac
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）
- iPad 版：iPadOS 17 以上の iPad、またはシミュレーター
- Mac 版：macOS 14（Sonoma）以上

## 起動

```sh
xcodegen generate      # project.yml から Typle.xcodeproj を作る（コミットしない）
open Typle.xcodeproj
```

| スキーム | 実行先 | 署名 |
|---|---|---|
| `TypleiPad` | iPad かシミュレーター | 「Signing & Capabilities」の Team を自分のものにします。バンドルIDは `project.yml` の `PRODUCT_BUNDLE_IDENTIFIER` です。ほかのアカウントと重なるときは変えてください |
| `TypleMac` | My Mac（⌘R） | 「Sign to Run Locally」（アドホック署名）なので、Team を選ばなくても起動できます。自分の証明書で署名したいときは Team を選びます |

コマンドでビルドするときは次のとおりです。

```sh
xcodebuild -project Typle.xcodeproj -scheme TypleiPad -destination 'generic/platform=iOS Simulator' build
xcodebuild -project Typle.xcodeproj -scheme TypleMac build
```

Mac 版を配った `Typle-macOS.zip` は Apple の公証（notarization）を受けていません。初回は Finder で `Typle.app` を Control キーを押しながらクリックして「開く」を選びます（macOS 15 以降は、一度開こうとした後で「システム設定」→「プライバシーとセキュリティ」の「このまま開く」）。ターミナルで `xattr -dr com.apple.quarantine /Applications/Typle.app` を実行しても開けます。

## 見た目と操作

Web 版と同じ画面構成・色・部品です。上部バー（ブランド・保存先・ライト／ダーク）、幅が 1280pt 以上ならサイドバー、それより狭ければメニューボタンで開くドロワー。色と角丸は typle-r の `src/app/globals.css` の値を `Shared/Design/Theme.swift` に写しています。表示言語（日本語・English）は「一般」でその場で切り替えられます（既定は端末の言語）。

| 画面 | 内容 |
|---|---|
| はじめに | 初めて開いたときのツアー（下の節） |
| ホーム | 今週のまとめ（練習回数・連続練習・平均正確率・練習時間）、次に練習するリスト、リスト別の推移。記録がないうちは「はじめての方へ」のカード（使い方・Typleについて。Web 版のページを開きます）と、見本の記録で作ったダッシュボード（「見本」付き、操作できません）を出します（typle-r v2.67.0・v2.68.0） |
| 練習 | リストの切り替え、端末の選択、ライブ指標、やり直し（ボタンと Esc）、表示と入力の色分け、次の単語・すべての単語、結果とベストとの比較、ベスト記録5件、Typle Handwriting（下の節） |
| 単語リスト | 検索・並び替え、作成・編集のページ（単語の追加・削除・ドラッグや「…」での並べ替え、入力する文字が空欄なら表示と同じ、手書き練習に使う印と認識する言語）、CSV・TSV の取り込み、CSV の書き出し、複製、削除 |
| 練習記録 | 日ごとの一覧、リストと端末での絞り込み、削除 |
| ベスト記録 | リストごとの順位（正確率順・速さ順）、直近5回の平均。通常・思い出す・Handwriting で分けます |
| 端末 | 練習する端末の選択と使用回数、追加・変更・削除 |
| 一般 | 表示言語、関心から公式パックを追加（ツアーを開き直す）、日本語のローマ字入力の対応表 |

- 変換中（日本語・中国語の入力など）の文字は判定せず、確定した文字だけを判定します。
- かなを入力する単語は、日本語入力をオフにしてローマ字でも打てます（typle-r v2.64.0。`TypleCore/Sources/TypleCore/Romaji.swift`）。し → shi・si・ci、しゃ → sha・sya のように、よく使うつづりはどれも正解です。かなになるまでのキーは入力欄に入れず、入力欄の下のローマ字の例に出します。かなにならないキーは入力せずにミスとして数えます。つづりの表 `Resources/romaji.json` は typle-r の `src/lib/romajiTable.json` の写しです。自動修正・自動大文字・予測・貼り付け・ドロップは使えません。
- 練習欄は、iPad が UIKit の `UITextField`（`iPad/Practice/PracticeTextField.swift`）、Mac が AppKit の `NSTextField`（`Mac/Practice/PracticeTextField.swift`）です。
- CSV の書き出しは、iPad は共有シート、Mac は保存先を選ぶ画面です。
- ガイド・Typleについては Web 版を開きます。

Mac だけの操作です（`Mac/MacCommands.swift`）。

| 操作 | 内容 |
|---|---|
| ⌘1〜⌘6 | メニューの「移動」から、ホーム・練習する・練習記録・ベスト記録・単語リスト・端末へ |
| ⌘N | リストを作成 |
| ⌘, | 一般（表示言語・公式パックの追加・ローマ字入力） |
| 任意のキー | 練習欄の外をクリックした後、練習欄に戻る（Web 版と同じく、そのキーは入力しません） |

Esc（練習のやり直し）・Return（結果画面でもう一度）・⌘Return（単語リストの編集で保存）は両方で使えます。

## 保存先

データはアプリの Application Support の `workspace.json` に保存します（この iPad／この Mac）。形は Web 版のブラウザー保存と同じで、読めないファイルは上書きしません。保存できるのは 1 MiB までです。

- 一度も保存していない端末は、Web 版の `/play` がパックのない人に出す入門の公式パック3つ（英語：基礎・Linuxコマンド：基本・中国語：HSK5級レベル単語①）のリストを出し、最初の保存でそれを自分のリストとして保存します。公式リストは typle-r v2.71.0 で 320 件（約 1.2 MB）になり、すべては保存できないためです。ツアーで選んだときは、選んだパックのリストだけで始めます。
- **アカウント（GitHub のログイン）はなくなりました（v0.67.0）。** typle-r v2.55.0 でアプリのログイン（`/api/auth/signin?client=…`・`/api/auth/token`・アプリのトークン）がなくなり、それまでのトークンも通らなくなったためです。更新後の初回起動で、保存先の設定・アカウントの情報・キーチェーンのトークンを消します。アカウントにあったデータは Web 版で見られます。端末のデータは移しません。
- TypleCore の `AccountWorkspace.swift`・`Packs.swift` のフォローの処理（Web 版のアカウントの形の読み書き）は、Web 版の形の確認のためにテストとともに残しています。アプリからは使いません。
- Mac 版は App Sandbox の中で動き、使う権限はネットワークへの接続と、自分で選んだファイルの読み書きだけです（`Mac/Typle.entitlements`）。
- v0.55.0 までの「アカウント（API）」（自分で立てる `/api/v1`）、v0.56.0〜v0.66.0 の「アカウント（GitHub）」の経緯は git の履歴にあります。

## はじめに（ツアー、v0.67.0）

Web 版の `/welcome`（typle-r v2.61.0・v2.65.0）と同じく、何も保存していない端末で初めて開くと、ホームと練習の代わりにツアーを出します（`Shared/Welcome/WelcomeTourView.swift`、規則は `TypleCore/Sources/TypleCore/Welcome.swift`）。

1. 関心を選ぶ：語学はその言語の文字（中文・Русский など）に名前を添えたキー、プログラミングは等幅のキー。選ぶたびに右の「あなたの最初の練習」に入門パックと最初の単語が並びます。関心と入門パックの対応表（`welcomePackIds`）は Web 版の `WELCOME_PACKS` と同じです
2. パックを選ぶ：同じカードにチェックが付き、「追加する」で選んだパックのリストを保存します。端末には公式パックをフォローする仕組みがないので、リストを自分のリストとして写します
3. 練習を始める：最初のリストの最初の単語が自分で打たれていく見本と、「練習を始める」

- 「あとで」（Esc）で閉じると、印（UserDefaults の `typle-r:welcome-dismissed`）を付けてホームへ移り、入門パック3つのリストで始めます。一度保存した端末にも出ません。
- キーボード：Return でそのステップの主ボタン、Esc で「あとで」、ステップ2で 1〜9 でチェックの切り替え、← で関心に戻ります。
- 「一般」の「関心から公式パックを追加」でいつでも開き直せます。保存したあとに開いたときは、選んだパックのリストを今のリストの後ろに足します（同じ ID のリストは足しません）。アプリには公式パックの一覧（Web 版のカタログ）がないため、ほかの公式パックはここから足します。
- 視差効果を減らす設定では、見出しを最初から全部出し、入力の見本を打ち終わった形で止めます。
- Web 版にある関心の保存（`/interests`）は、アプリに関心の画面がないのでしません。

## 構成

| 場所 | 内容 |
|---|---|
| `TypleCore/` | Foundation だけに依存する Swift Package。typle-r の `src/lib`（v2.50.0 より前は `src/core`）の入力判定・記録・ベスト・ランキング・単語リスト・端末・CSV と、公式パックのカタログ（`src/lib/packs` から作る `catalog.json`）、ローマ字入力、ツアーの規則。`swift test` で確認します |
| `Shared/` | 両方のアプリの SwiftUI のコード。`Shell/`（上部バー・サイドバー・ドロワーの画面の枠）、`Design/`（色と角丸の `Theme.swift`、ボタン・入力欄・バッジなどの部品）、`Storage/`（端末内の保存）、`Welcome/`（ツアー）、`Practice/`、`Lists/`、`Records/`、`Devices/`、`Resources/`（文言）。Mac で違うところは `#if os(macOS)` と `Support/Platform.swift`（保存データの名前など）、`Design/PlatformStyles.swift`（入力欄・メニュー・シートの見た目） |
| `iPad/` | iPad 版だけのもの：練習欄（UIKit）とアイコン |
| `Mac/` | Mac 版だけのもの：練習欄（AppKit）、メニューバー・CSV の保存・スクリーンショット（`MacCommands.swift`）、アイコン、entitlements、`Shared/` の文言のうち「iPad」「タップ」を含むものの Mac 版（`Resources/*/Mac.strings`） |
| `TypleUITests/` | iPad のシミュレーターを回す UI テストと、初回起動のツアーからローマ字での練習までの UI テスト（`WelcomeTourTests.swift`。`-TypleFresh YES` で空の一時フォルダーから始めます） |
| `project.yml` | XcodeGen の設定（`TypleiPad`・`TypleMac`・`TypleUITests` の3つのターゲット） |
| `tests/` | 文言とプロジェクトの構成の確認（Node.js） |

文字は JavaScript の `Array.from` と同じくコードポイントで数えるため、Web 版と同じ入力が同じミス数・正確率になります。コードのコメントにある `src/…` は typle-r の Web 版のファイルです。

## 確認

```sh
cd TypleCore && swift test        # 共通の規則
node --test 'tests/*.test.cjs'    # 文言とプロジェクトの構成
TYPLE_R=../typle-r node --test 'tests/*.test.cjs'   # 公式パックのカタログとローマ字の表も
```

- GitHub Actions の CI（`.github/workflows/ci.yml`、v0.67.0 から）が、PR と main で上の確認と両方のビルド（`verify`）、iPad シミュレーターでの UI テスト（`ui-tests`）を流します。typle-r の公式パックとの比較（`TYPLE_R`）は CI では流さないので、カタログを作り直したら手元で確かめます。
- main にマージすると、`project.yml` の `MARKETING_VERSION` の GitHub Release がまだなければ、CI がその commit に Release を作り、Mac 版の `Typle-macOS.zip` を付けます（[docs/release-workflow.md](docs/release-workflow.md)）。
- `tests/strings.test.cjs` が、使っている文言が日本語・英語の両方にあり、プレースホルダーがそろっているか、「iPad」「タップ」を含む文言すべてに Mac 版があるか、2つのターゲットが `Shared/` とそれぞれの練習欄をビルドするかを確かめます。`TYPLE_R` に typle-r の手元のフォルダーを指定すると、公式パックのカタログ（`catalog.json`）が typle-r の `src/lib/packs` から作ったものと同じか、ローマ字の表（`romaji.json`）が `src/lib/romajiTable.json` と同じかも確かめます。指定しなければ、このテストは飛ばします。
- サンプルデータ（`-TypleDemo YES`、`Shared/Support/DemoData.swift`）で起動すると、各ページを実データに触れずに表示できます。Mac は Debug ビルドを `-TypleDemo YES -TypleSnapshot <ファイル>` で起動すると、ウインドウを PNG で保存して終わります。アプリは App Sandbox の中で動くため、保存先は `~/Library/Containers/io.github.sparklingstadt.typle/Data/tmp/` の下にします。

## 公式パックを Web 版に合わせる

`TypleCore/Sources/TypleCore/Resources/catalog.json` は、typle-r の `src/lib/packs`（v2.43.3 から。`commands/manifest.json` の順の各リスト）から作る公式パックのカタログです。Web 版の `officialPacks` と同じパック・リスト・ID で、Handwriting に使える公式リストの印（`writing`）も写します。直接書き換えず、typle-r で公式のリストが変わったら作り直し、`TYPLE_R` を指定したテストで同じになったことを確かめます。端末の最初の単語リストとツアーのパックも、このカタログから取ります。

```sh
node scripts/catalog.cjs ../typle-r
TYPLE_R=../typle-r node --test 'tests/*.test.cjs'
```

## Typle Handwriting（v0.63.0）

単語の見本（`display`）を手で書き写して覚える練習です（typle-r v2.10.0 と同じ規則。設計は typle-r の `docs/superpowers/specs/2026-11-02-typle-writing-design.md`）。

- 作者がリストの編集で「手書き練習（Typle Handwriting）に使う」をオンにし、認識する言語を選んだリストだけで使えます。練習画面に「タイピング／Handwriting」の切り替えが出ます。選んだものは端末に保存します（UserDefaults の `writingMode`・`writingMethod`）。
- 書き方は2つです。「画面に書く」は SwiftUI の `Canvas` に指・ペン・マウス・トラックパッドで書き、端末の中の Vision（`VNRecognizeTextRequest`。言語の補正と `customWords` は使いません）で読み取ります。手を止めて0.8秒たつと黙って読み取り、合えば次の単語に進みます。「OS の手書き入力」は入力欄にスクリブル（iPad）やトラックパッドの手書き入力（Mac）で書きます。端末の Vision がリストの言語を読めないときは「OS の手書き入力」だけになります。
- 「判定」（Return）で合わなければミス1回、「飛ばす」もミス1回です。正確率は（単語数 − 飛ばした数）÷（単語数 ＋ 合わなかった回数）です。照合の規則は `TypleCore/Sources/TypleCore/Writing.swift` で、typle-r の `tests/fixtures/writing/match.json` の写し（`TypleCore/Tests/TypleCoreTests/Fixtures/`）で確かめます。`TYPLE_R` を指定した `node --test 'tests/*.test.cjs'` は、写しが typle-r のものと同じかも確かめます。
- 記録には `mode: "writing"` を付けます。ベスト・順位・結果の比較は同じモードの記録だけで行い、ホームの今週の回数・練習時間・連続日数には数え、正確率と推移には数えません。
- `swift scripts/recognize-samples.swift` で、手書き風のフォントで描いた単語を Vision が読めるかを言語ごとに表で見られます（合否の条件ではありません）。デモデータ（`-TypleDemo YES`）の最初のリストは Handwriting の印付きです。

## 範囲外

Handwriting の筆圧（`DragGesture` から取れません）・書き順や字形の採点・iPhone での練習画面、ガイド・Typleについて（Web 版を開きます）、日本語・英語以外の言語、App Store・TestFlight への公開、Mac の公証・自動更新・複数のウインドウ、保存先の間のコピー。
