# CI とリリース

v0.67.0 から、GitHub Actions の `.github/workflows/ci.yml` が確認とリリースを行います。typle-r の `docs/release-workflow.md` と同じく、**PR → CI（`verify`）→ マージ → main の CI（`verify` → Release）** の順です。

## ジョブ

| ジョブ | いつ | 内容 |
|---|---|---|
| `verify` | PR・main への push・手動 | CLAUDE.md の確認と同じものを macOS で流します。`node --test 'tests/*.test.cjs'`、`cd TypleCore && swift test`、`xcodegen generate`、Mac 向けと iPad シミュレーター向けのビルド |
| `ui-tests` | PR・main への push・手動 | iPad シミュレーターで `TypleUITests`（初回起動のツアーからローマ字での練習まで）。失敗したときは結果（`.xcresult`）を7日間残します |
| `release` | main への push だけ（`verify` の成功後） | 下の「リリース」 |

- Xcode はランナーにある最新の正式版を選びます（`scripts/ci/select-xcode.sh`）。使った版はログの最初に出ます。
- typle-r の公式パックとの比較（`TYPLE_R=../typle-r node --test 'tests/*.test.cjs'`）は CI では流しません。typle-r が公式パックを足すたびに無関係な PR が落ちるためです。`catalog.json` を作り直したら手元で確かめます。
- PR に新しく push すると、前の実行は止めます。main の実行は止めません。

## リリース

`project.yml` の `MARKETING_VERSION` を `X.Y.Z` として、GitHub Release `vX.Y.Z` がまだなければ作ります（`scripts/ci/release.cjs`）。

1. `plan`：Release がすでにあれば何もしません。バージョンを変えない PR（修正・文書だけなど）は、マージしても Release を作りません。
2. Mac 版を Release 構成でビルドし、アドホック署名を `codesign --verify` で確かめて `Typle-macOS.zip` にします。公証（notarization）は受けていません（開き方は README の「起動」）。
3. `publish`：マージの commit に `vX.Y.Z` のタグと Release を作り、`Typle-macOS.zip` を付けます。リリースノートは GitHub の自動生成です。

- タグはすでにあるのに別の commit を指しているときは、失敗します。タグは動かしません。`MARKETING_VERSION` を上げてください。
- どの段階でも、main が先に進んでいたら止まります。古い実行がリリースすることはありません。
- iPad 版は App Store で配っていないので、Release には付けません。
- Release を作る（`contents: write`）のは `release` ジョブだけです。Secret は使いません（`GITHUB_TOKEN` だけ）。

## 毎回の開発

1. main から作業ブランチを作ります。リリースしたい変更なら、`project.yml` の `MARKETING_VERSION` を未使用の版に上げます（`git tag` と Releases で確かめます）。
2. 手元で CLAUDE.md の確認を通してから PR を作ります。
3. PR の `verify` と `ui-tests` が通ったらマージします。**バージョンを上げた PR は、マージが Release の合図です。**

## 初回設定

- Settings → Actions → General で Actions を許可し、Workflow permissions が `contents: write` を禁止していないこと（既定の「Read repository contents」でも、ジョブの `permissions` で足せる設定）を確かめます。
- main に Ruleset を作るなら、required status check に `verify` を指定します。`ui-tests` はシミュレーターに左右されるので、必須にするかは様子を見て決めます。
