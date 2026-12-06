# admin-skills

[English](README.md) | **[日本語](README.ja.md)** | [中文](README.zh.md)

---

Claude Code 向けのシステム管理・DevOps スキル集です。デプロイ、git ワークフロー、コードレビューを `/コマンド` 一つで自動化します。

## このスキルを使うメリット

- **`/deploy`** — SSH/SCP によるデプロイ。バックアップ必須、差分検出、構成に応じたキャッシュ処理、スモークテスト付き。停止時間はアプリとデプロイ方法に依存します。
- **`/commit-push`** — diff を分析して conventional commit メッセージを生成し、安全にプッシュ。「fix stuff」コミットとはお別れ。
- **`/create-pr`** — PR を作成し、[OpenAI Codex](https://chatgpt.com/codex) が自動レビュー。レビュー完了後、Claude がフィードバックを読み取り、同意した指摘を修正してプッシュし、マージを提案 — エンドツーエンドで完全自動化。
- **`/html`** — ライト／ダーク表示の自動切替と英語・簡体字中国語・日本語の内容を備えた**単一ファイルのアニメーション HTML** 解説を生成。標準では外部依存なし。CDN ライブラリを使う場合はバージョン固定とフォールバックが必要です。
- **`/codex`** — OpenAI Codex CLI への橋渡し。コードレビュー、設計相談、バグ調査、セキュリティ監査、セカンドオピニオン用。標準のガードはイベントをファイルに記録し、節目と最終ステータスを通知します。ライブ配信は明示的に要求した場合のみ。最終回答は実行ごとの結果ファイルに保存。diff の外側の cross-cutting な統合問題も指摘。
- **`/codexloop`** — Codex を使った反復レビュー＆修正ループ。Codex がレビュー → 合意した指摘を Claude が修正 → 再レビュー → きれいになるか正直な合意不能点に到達するまで継続。回数制限なし。
- **`/codex-test`** — ヘッドレス/無人のブラウザ・スモーク/e2e テストを Codex CLI にオフロード。隔離された Playwright ブラウザを操作（必要な場合のみログイン済み Chrome セッションに接続）し、フローが通るまでコードを修正して再実行可能。進捗をストリーミングし、PASS/FAIL の判定と加えた変更を報告。
- **`/ask-chatgpt-pro`** — ChatGPT のブラウザ UI で利用可能な最強の GPT Pro モデルに相談。重要な仕様、アーキテクチャ/移行判断、比較、ソース付き調査、批評に使い、その後ローカルで検証・適用します。
- **`/fleet-review`** — 10〜15 体の読み取り専用サブエージェントを並列展開し、コードベース全体をスキャンしてランク付き監査レポートを生成。言語非依存。純粋な計画フェーズ — ファイルは一切変更しない。
- **`/team`** — エージェントチームを編成して計画書・仕様書・大規模タスクを並列実装。作業を分解し、名前付きサブエージェントをスコープ別に起動し、成果物を統合。
- **`/finish-translation`** — プロジェクトの i18n フレームワーク（ARB・JSON/i18next・.strings・.xcstrings・gettext・YAML/Rails・Android XML・.resx）を自動検出し、翻訳の伝播・監査・ハードコード文字列検出を実行。
- **`/ask-grok`** — 既存の X Premium / SuperGrok サブスクリプション（APIキー不要）で Grok（xAI）にリアルタイムの Web・X/Twitter 情報を照会。「最新の〜は？」「速報」「ツールの最新バージョン」「Xで〜について何と言われている？」を公式 Grok CLI 経由で Grok にルーティングし、回答をソースリンク付きでそのまま表示。
- **`/cdp-chrome`** — Chrome 136+ で Chrome DevTools（CDP）ブラウザ自動化を**無人で**実行。専用のログイン済み Chrome インスタンスに `--browserUrl` で接続するため、「Allow remote debugging?」のネイティブ許可ダイアログが一切出ず、`chrome-devtools-mcp` / Puppeteer / Playwright が接続時にハングしなくなる。`cdp-chrome` ヘルパー（start / reseed / status / config）を同梱。macOS。
- **`/loop-builder`** — 「これを定期実行ジョブにしたい」から、きちんとハードニングされた無人ループへと導くガイド。スクリプトとエージェントどちらをワーカーにするか、cron / launchd / systemd タイマー / スケジュール済みエージェントのどれを監督者にするかを選び、セキュリティ契約付きのループ仕様を書き、ロック・冪等性・可観測性を備えたドライラン優先の実装を行い、有効化前にロールバックを用意し、事前登録したエビデンスゲートで検証しながらソーク運用（実データでの様子見運用）を行い、高リスクな自動化には人間の承認を伴う監査可能な arm トランザクションで変更系ループを稼働させる。デフォルトは静か——ページ通知は人間の即時対応が必要な障害のときだけ。
- **`/verify`** — コミット前に実物を動かして変更を検証。差分からチェックを選び、合否はコードの外（OS・HTTP・DB）で判定し、各チェックが失敗し得ることも確認、最後に `Verified:` トレーラーを出力。専用の verify スキルがないリポジトリでは、成功した手順からスキルを自動作成。
- **`/chief`** — 大規模な複数セッション作業の首席補佐官として動きます。多数の Orca セッションを指揮し、作業を Codex と Cursor に振り分け、テストゲートを厳密に保ち、デバイス、ディスク、利用枠を管理します。

## インストール

```bash
npx skills add zytakeshi/admin-skills
```

特定のスキルのみインストール:

```bash
npx skills add zytakeshi/admin-skills@deploy
npx skills add zytakeshi/admin-skills@commit-push
npx skills add zytakeshi/admin-skills@create-pr
npx skills add zytakeshi/admin-skills@html
npx skills add zytakeshi/admin-skills@codex
npx skills add zytakeshi/admin-skills@codexloop
npx skills add zytakeshi/admin-skills@codex-test
npx skills add zytakeshi/admin-skills@ask-chatgpt-pro
npx skills add zytakeshi/admin-skills@fleet-review
npx skills add zytakeshi/admin-skills@team
npx skills add zytakeshi/admin-skills@claude-context-sync
npx skills add zytakeshi/admin-skills@finish-translation
npx skills add zytakeshi/admin-skills@ask-grok
npx skills add zytakeshi/admin-skills@cdp-chrome
npx skills add zytakeshi/admin-skills@loop-builder
npx skills add zytakeshi/admin-skills@verify
npx skills add zytakeshi/admin-skills@chief
```

## 利用可能なスキル

| スキル | 説明 |
|--------|------|
| [deploy](skills/deploy/) | SSH/SCP でリモートサーバーにデプロイ。バックアップ、差分検出、キャッシュクリア、スモークテスト付き |
| [commit-push](skills/commit-push/) | 変更を分析し、コミットメッセージを生成、ステージ・コミット・プッシュを一括実行 |
| [create-pr](skills/create-pr/) | PR の全ライフサイクルを自動化: コミット、プッシュ、PR 作成、Codex レビュー待機、修正。マージは、最初の依頼で明示されているか、ユーザーの承認を得た場合にのみ実行 |
| [html](skills/html/) | 単一ファイルのアニメーション HTML 解説 — ライト／ダーク自動切替、英語・簡体字中国語・日本語、標準では外部依存なし |
| [codex](skills/codex/) | OpenAI Codex CLI へのブリッジ。コードレビュー・設計相談・セキュリティ監査・セカンドオピニオン。イベントを記録し、要求時にライブ進捗を配信 |
| [codexloop](skills/codexloop/) | Codex を使った反復レビュー＆修正ループ。きれいになるか正直な合意不能点まで継続 |
| [codex-test](skills/codex-test/) | ヘッドレス/無人のブラウザ・スモーク/e2e テストを Codex CLI にオフロード — Playwright 優先（隔離ブラウザ）、コード修正＆再実行可、PASS/FAIL を報告 |
| [ask-chatgpt-pro](skills/ask-chatgpt-pro/) | ChatGPT ブラウザ UI の GPT Pro モデルに相談。重要な仕様、アーキテクチャ/移行判断、比較、ソース付き調査、批評に使い、ローカルで検証・適用 |
| [fleet-review](skills/fleet-review/) | 10〜15 体の読み取り専用サブエージェントを並列展開し、コードベース全体を監査。純粋な計画フェーズで、言語非依存 |
| [team](skills/team/) | エージェントチームを編成して並列実装。作業分解 → 名前付きサブエージェントをスコープ別に起動 → 成果物を統合 |
| [claude-context-sync](skills/claude-context-sync/) | Claude の全体・プロジェクト単位のコンテキストや選択したメモリを Codex 用の安全なメモに一方向で同期 |
| [finish-translation](skills/finish-translation/) | i18n フレームワークを自動検出し、全ロケールへの翻訳伝播・監査・ハードコード文字列検出を実行 |
| [ask-grok](skills/ask-grok/) | 公式 Grok CLI（サブスク OAuth、APIキー不要）で Grok（xAI）にリアルタイム Web・X/Twitter 情報を照会 — 最新リリース、速報、Xの反応を、ソースリンク付きでそのまま表示 |
| [cdp-chrome](skills/cdp-chrome/) | Chrome 136+ で Chrome DevTools（CDP）自動化を無人実行 — `--browserUrl` で専用のログイン済み Chrome に接続し、「Allow remote debugging?」ダイアログを根絶。`cdp-chrome` ヘルパー（start / reseed / status / config）同梱。macOS |
| [loop-builder](skills/loop-builder/) | 無人自動化ループ（cron / launchd / systemd タイマー / スケジュール済みエージェント / デーモン）の設計・構築・テスト・ソーク・安全な稼働化 — ワーカー/スーパーバイザー選定、セキュリティ契約、ドライラン優先、ロールバック準備、エビデンスゲート付きソーク、監査可能な arm トランザクション |
| [verify](skills/verify/) | コミット前に実物で検証：差分からチェック選択、外部の合否シグナル、壊れたビルドで失敗するか確認、`Verified:` トレーラー、プロジェクト用 verify スキルを自動生成 |
| [chief](skills/chief/) | 複数セッションの大規模作業を首席補佐官として運営:作業の振り分け、ゲートの厳守、デバイス・ディスク・利用枠の管理 |

## 使い方

インストール後、Claude Code で以下のスキルを使用できます:

- `/deploy` — デプロイワークフローを実行
- `/commit-push` — 変更を分析、コミット、プッシュ
- `/create-pr` — Codex コードレビュー付き PR を作成
- `/html` — 単一ファイルのアニメーション HTML 解説ページを構築
- `/codex` — OpenAI Codex CLI を呼んでレビュー / 相談
- `/codexloop` — Codex 反復レビュー＆修正ループ
- `/codex-test` — ヘッドレスのブラウザ・スモーク / e2e テストを Codex にオフロード
- `/ask-chatgpt-pro` — ChatGPT ブラウザ UI の GPT Pro モデルに高リスク判断や調査を相談
- `/fleet-review` — 10〜15 体の並列サブエージェントでコードベース監査
- `/team` — エージェントチームを起動してマルチファイルタスクを実装
- `/claude-context-sync` — 選択した Claude のコンテキストを Codex 用メモに同期
- `/finish-translation` — 全ロケールの翻訳を同期 / 監査
- `/ask-grok` — Grok からライブ Web・X 情報を取得し、ソース付きでそのまま表示
- `/cdp-chrome` — 無人の Chrome DevTools 自動化をセットアップ（専用のログイン済み Chrome、許可ダイアログなし）
- `/loop-builder` — 定期実行の自動化ループを設計・ハードニングし、安全に稼働させる
- `/verify` — 変更が動くことを検証し、その方法を記録

## 関連プロジェクト

- [sing-box-skills](https://github.com/zytakeshi/sing-box-skills) — sing-box のソースビルド + v2ray/clash 購読を Sing-box 設定に変換するスキル
- [statusline4claudecode](https://github.com/zytakeshi/statusline4claudecode) — Claude Code 用カスタムステータスライン。トークン使用量、コスト、モデル情報をリアルタイム表示
