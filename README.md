# Typle for iPad and Mac（SwiftUI）

Typle の iPadOS 版と macOS 版です。Web 版（[typle-r](https://github.com/Sparklingstadt/typle-r)）と同じ判定・記録・ベストの規則で、iPad は Magic Keyboard などのハードウェアキーボードでもソフトウェアキーボードでも、Mac は Mac のキーボードで練習できます。設計は `docs/specs/2026-10-20-ipad-app-design.md`・`docs/specs/2026-10-20-ipad-web-look-design.md` にあります。v0.69.0 の画面と規則は typle-r（いまのリポジトリ名は typle）v2.72.0（#412 まで）に合わせています。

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
| ホーム | 最後に練習したリストの「続きから」（最初の単語・ベスト・練習する）、今週のまとめ（練習回数・連続練習・平均正確率・練習時間）、次に練習するリスト、苦手な単語（下の節）、リスト別の推移。記録がないうちは「はじめての方へ」のカード（使い方・Typleについて。Web 版のページを開きます）と、見本の記録で作ったダッシュボード（「見本」付き、操作できません）を出します（typle-r v2.67.0・v2.68.0） |
| 練習 | リストの切り替え、端末の選択、思い出して打つ（下の節）、ライブ指標、やり直し（ボタンと Esc）、表示と入力の色分け、次の単語・すべての単語、結果とベストとの比較・間違えた単語の一覧と「間違えた N 語だけ練習する」、結果の「X でシェア」（投稿の文と、結果を見せる Web 版の `/result` へのリンクを入れた X の画面をブラウザーで開きます。おさらいの結果には出しません）、ベスト記録5件、Typle Handwriting（下の節、速度は語/分）。パックが1つもないときは、入門の公式パック3つから選んですぐ始められます |
| 単語パック | パックの一覧（開くと中のリスト。検索・カテゴリとタグの絞り込み・並び替え、自作とフォローの件数、パックの練習・編集・リストの追加・複製・書き出し（`.typle-pack.json`）・削除／フォロー解除、リストの練習・ベスト記録・練習記録・CSV の書き出し・複製・削除）、パックのファイルの取り込み、保存して戻ると行を一時的に緑に。リストの作成・編集のページ（パックの選択、難易度、単語の追加・削除・ドラッグや「…」での並べ替え、入力する文字が空欄なら表示と同じ、手書き練習に使う印と認識する言語、CSV・TSV の取り込み）。フォロー中のパックのリストは編集できません（Web 版 `/edit`・`/create`、typle-r v2.71.0） |
| 単語一覧 | 選んだリストの単語を「#」と入力する文字（表示が違えばその下に表示、さらに補足）の表で見る。幅が 900pt 以上なら左に単語リストの欄（検索・カテゴリ・最近練習したパックの順、パックの中のリストは難易度で選ぶ）、狭ければ「リストを選ぶ」のシート。練習・編集へ（Web 版 `/words`） |
| パックを作成・編集 | パック名・説明・カテゴリ・タグと、作成ではまとめるリストの選択、編集ではリストの並べ替え（ドラッグと「…」）。フォロー中のパックは複製とフォロー解除だけ（Web 版 `/packs/create`・`/packs/edit`） |
| 公式パック | 公式パックのフォロー・フォロー解除・開く。関心に合うパックを先に出します（Web 版 `/packs/catalog`。「関心を変える」で関心の画面へ） |
| 練習記録 | 日ごとの一覧（50件ずつ）、パック・リスト・端末での絞り込み、リストを選んだときのモード別のベスト、削除（消す記録と、消した後のベストを確かめてから） |
| ベスト記録 | パックごとにまとめたリストと、リストごとの順位（正確率順・速さ順）、直近5回の平均。幅が 1040pt 以上ならリストの欄と記録を左右に並べます。単語数が今と違う記録は、件数を示して順位から外し、「含めて表示」で含めます。通常・思い出す・Handwriting で分けます |
| 端末 | 練習する端末の選択と使用回数、追加・変更・削除 |
| 一般 | 表示言語（Web 版 `/settings`。全端末からのログアウトはアプリにないのでありません） |
| 入力 | 特殊文字の簡易入力・大文字と小文字を区別しない（この端末の UserDefaults の `typle-r:simple-special-input`・`typle-r:ignore-case`、既定はオフ）、簡易入力の対応表、日本語のローマ字入力の対応表（Web 版の `/input`、typle-r v2.71.0） |
| 関心 | 語学・プログラミングと、選んだものの細かい関心を選ぶ（押すとすぐ保存）。関心に合う公式パックの一覧で、スイッチを動かして「追加」、チェックした行を「まとめてフォロー」「まとめて解除」。フォローの解除を含むときは確かめてから（記録も消えます）（Web 版 `/interests`） |

- 変換中（日本語・中国語の入力など）の文字は判定せず、確定した文字だけを判定します。
- かなを入力する単語は、日本語入力をオフにしてローマ字でも打てます（typle-r v2.64.0。`TypleCore/Sources/TypleCore/Romaji.swift`）。し → shi・si・ci、しゃ → sha・sya のように、よく使うつづりはどれも正解です。かなになるまでのキーは入力欄に入れず、入力欄の下のローマ字の例に出します。かなにならないキーは入力せずにミスとして数えます。つづりの表 `Resources/romaji.json` は typle-r の `src/lib/romajiTable.json` の写しです。自動修正・自動大文字・予測・貼り付け・ドロップは使えません。
- 「入力」で特殊文字の簡易入力をオンにすると、á → a、ш → sh のように打てて、単語の下にその単語の簡易入力のキーと「すべての対応表」が出ます。大文字・小文字を区別しない設定もあります。どちらも練習（Handwriting の照合を含む）にすぐ効きます。
- 練習欄は、iPad が UIKit の `UITextField`（`iPad/Practice/PracticeTextField.swift`）、Mac が AppKit の `NSTextField`（`Mac/Practice/PracticeTextField.swift`）です。
- CSV とパックのファイル（`.typle-pack.json`）の書き出しは、iPad は共有シート、Mac は保存先を選ぶ画面です。
- ガイド・Typleについては Web 版を開きます。

Mac だけの操作です（`Mac/MacCommands.swift`）。

| 操作 | 内容 |
|---|---|
| ⌘1〜⌘9 | メニューの「移動」から、サイドバーの順にホーム・練習する・練習記録・ベスト記録・単語パック・単語一覧・入力・関心・端末へ（⇧⌘5 で公式パック） |
| ⌘N・⇧⌘N | 単語リストを作成・パックを作成 |
| ⌘, | 一般（表示言語） |
| 任意のキー | 練習欄の外をクリックした後、練習欄に戻る（Web 版と同じく、そのキーは入力しません） |

Esc（練習のやり直し）・Return（結果画面でもう一度）・⌘Return（単語リストの編集で保存）は両方で使えます。

## 保存先

データはアプリの Application Support の `workspace.json` に保存します（この iPad／この Mac）。形は Web 版のブラウザー保存（`src/lib/storage/guest.ts`）と同じ `{version: 1, accountId, revision, lists, packs, devices, interests}` で、読めないファイルは上書きしません。保存できるのはリストとパックで 1 MiB までです。

- Web 版と同じく「パック → リスト → 単語」の形です（`TypleCore/Sources/TypleCore/Packs.swift`・`PackEditing.swift`・`PackFile.swift`・`FollowedPacks.swift`）。どのリストもいずれかのパックに入り、カテゴリ・タグはパックが持ちます。公式パックはフォローし、フォロー中のパックのリストは単語を保存せず、読み込むときに公式パックのカタログから戻します（`withoutFollowedWords`）。フォロー中のパックとそのリストは編集・削除・複製できません（`packFollowed`）。
- 一度も保存していない端末は、Web 版の `/play` がパックのない人に出す入門の公式パック3つ（英語：基礎・Linuxコマンド：基本・中国語：HSK5級レベル単語①）をフォローした状態で始め、最初の保存でそれを保存します。ツアーで選んだときは、選んだパックだけをフォローして始めます。
- v0.67.0 までの端末の保存データ（`packs` がない形）は、読み込むときに移します（`migrateLists`）。公式リストと同じ ID のリストは、その公式パックのフォローになり（パック単位なので同じパックのほかのリストも入ります。リストの ID は Web 版の `followPack` と同じ `<パックの ID>:<公式リストの ID>`）、記録と苦手な単語のおさらいを引き継ぎます。単語・名前・難易度は公式のものになります。ほかのリストは1つずつ、リスト名のパック（カテゴリ・タグはリストのもの）に入ります。端末・設定・記録は失いません。移した形は次の保存で書き込みます。
- **アカウント（GitHub のログイン）はなくなりました（v0.67.0）。** typle-r v2.55.0 でアプリのログイン（`/api/auth/signin?client=…`・`/api/auth/token`・アプリのトークン）がなくなり、それまでのトークンも通らなくなったためです。更新後の初回起動で、保存先の設定・アカウントの情報・キーチェーンのトークンを消します。アカウントにあったデータは Web 版で見られます。端末のデータは移しません。
- Mac 版は App Sandbox の中で動き、使う権限はネットワークへの接続と、自分で選んだファイルの読み書きだけです（`Mac/Typle.entitlements`）。
- v0.55.0 までの「アカウント（API）」（自分で立てる `/api/v1`）、v0.56.0〜v0.66.0 の「アカウント（GitHub）」の経緯は git の履歴にあります。

## はじめに（ツアー、v0.67.0）

Web 版の `/welcome`（typle-r v2.61.0・v2.65.0）と同じく、何も保存していない端末で初めて開くと、ホームと練習の代わりにツアーを出します（`Shared/Welcome/WelcomeTourView.swift`、規則は `TypleCore/Sources/TypleCore/Welcome.swift`）。

1. 関心を選ぶ：語学はその言語の文字（中文・Русский など）に名前を添えたキー、プログラミングは等幅のキー。選ぶたびに右の「あなたの最初の練習」に入門パックと最初の単語が並びます。関心と入門パックの対応表（`welcomePackIds`）は Web 版の `WELCOME_PACKS` と同じです
2. パックを選ぶ：同じカードにチェックが付き、「追加する」で選んだ公式パックをフォローし、選んだ関心を保存します
3. 練習を始める：最初のリストの最初の単語が自分で打たれていく見本と、「練習を始める」

- 「あとで」（Esc）で閉じると、印（UserDefaults の `typle-r:welcome-dismissed`）を付けてホームへ移り、入門パック3つをフォローした状態で始めます。一度保存した端末にも出ません。
- キーボード：Return でそのステップの主ボタン、Esc で「あとで」、ステップ2で 1〜9 でチェックの切り替え、← で関心に戻ります。
- 後から公式パックを足すときは、Web 版と同じく「公式パック」か「関心」の画面を使います。
- 視差効果を減らす設定では、見出しを最初から全部出し、入力の見本を打ち終わった形で止めます。
- 関心は保存データの `interests` に保存します（`TypleCore/Sources/TypleCore/Interests.swift`、保存していなければ全部）。「関心」の画面（Web 版の `/interests`）で変えられ、公式パックの一覧は関心に合うパックを先に出します。

## 構成

| 場所 | 内容 |
|---|---|
| `TypleCore/` | Foundation だけに依存する Swift Package。typle-r の `src/lib`（v2.50.0 より前は `src/core`）の入力判定・記録・ベスト・ランキング・単語パックとリスト（フォロー・パックのファイルを含む）・関心・端末・CSV と、公式パックのカタログ（`src/lib/packs` から作る `catalog.json`）、ローマ字入力、ツアーの規則。`swift test` で確認します |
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
- `tests/strings.test.cjs` が、使っている文言が日本語・英語の両方にあり、プレースホルダーがそろっているか、「iPad」「タップ」を含む文言すべてに Mac 版があるか、2つのターゲットが `Shared/` とそれぞれの練習欄をビルドするかを確かめます。`TYPLE_R` に typle-r の手元のフォルダーを指定すると、公式パックのカタログ（`catalog.json`）が typle-r の `src/lib/packs` から作ったものと同じか、ローマ字の表（`romaji.json`）が `src/lib/romajiTable.json` と同じかも確かめます。単語パック・公式パックのフォロー・パックのファイルの共通 fixture（`tests/fixtures/packs`・`follow`・`pack-file`・`default-interests.json`）の写し（`TypleCore/Tests/TypleCoreTests/Fixtures/`）が同じかも確かめます。指定しなければ、このテストは飛ばします。
- サンプルデータ（`-TypleDemo YES`、`Shared/Support/DemoData.swift`）で起動すると、各ページを実データに触れずに表示できます。`-TypleReview weak` を足すと、練習画面を苦手な単語のおさらいで開きます。Mac は Debug ビルドを `-TypleDemo YES -TypleSnapshot <ファイル>` で起動すると、ウインドウを PNG で保存して終わります。アプリは App Sandbox の中で動くため、保存先は `~/Library/Containers/io.github.sparklingstadt.typle/Data/tmp/` の下にします。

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

## 思い出して打つ・苦手な単語（typle-r v2.71.0）

- 練習画面の見出しの脳のボタンで「思い出して打つ」を切り替えます（Handwriting のときは出ません。練習中は押せません。押すとそのリストを最初からやり直します）。選んだものは端末に保存します（UserDefaults の `typle-r:practice-mode` に、思い出して打つときだけ `recall`）。答えは打った文字のほかは「＿」で伏せ、注記は答えを除いたもの（`recallPrompt`）と、表示が入力と違うときの表示（`recallDisplayHint`）を出し、両方なければ「ヒントがありません」と出します。「答えを見る」で答えを出すと、残りの文字をミスとして数えます。ローマ字の例・簡易入力のキー・次の単語は出しません。記録には `mode: "recall"` を付け、ベスト・比較は通常と分けます。結果の見出しに「思い出して打つ」のバッジが付きます。
- ホームの「苦手な単語」は、リストごとに直近10回の練習（Handwriting を除く）で間違えた単語を最大3リスト・各6語まで出します（`weakLists`）。「苦手な N 語だけ練習する」で、その単語だけを練習します。結果画面の「間違えた N 語だけ練習する」も同じく、その回に間違えた単語だけを練習します。どちらも記録せず、ベストとも比べません。苦手な単語のおさらいを打ち終えると、その結果をリストの `weakReview` に保存し、ミスなく打てた単語は苦手な単語から外れます。
- ホームの記録がないときの見本（`sampleLists`）にも、Web 版と同じく間違えた単語が入っています。

## 範囲外

Handwriting の筆圧（`DragGesture` から取れません）・書き順や字形の採点・iPhone での練習画面、ガイド・Typleについて（Web 版を開きます）、日本語・英語以外の言語、App Store・TestFlight への公開、Mac の公証・自動更新・複数のウインドウ、保存先の間のコピー。
