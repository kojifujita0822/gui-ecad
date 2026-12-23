# .NET 10 移行プラン

対象: `github.com/kojifujita0822/gui-ecad`
現状: C# / .NET 8 / WinUI 3
構成: `GuiEcad.Core`（net8.0・Windows非依存）/ `GuiEcad.Pdf`（net8.0）/ `GuiEcad.App`（net8.0-windows10.0.26100.0・WinUI3本体）/ `GuiEcad.Tests`（net8.0）/ `GuiEcad.UiTests`（net8.0-windows10.0.19041.0）

> このプランはキーボード#6179バグとは**完全に独立**。移行してもあのバグには影響しない（別作業として扱う）。

---

## 前提・方針

- .NET 8 は 2026年11月 EOL。.NET 10 は LTS（〜2028年11月）。移行の第一の動機はEOL回避。
- Core / Pdf が Windows非依存で切り出せているため、**ボトムアップ（Core → Pdf → Tests → App → UiTests）**で上げるのが最も安全。
- 難所は `GuiEcad.App`（WinUI3）のみ。最大の関門は **Windows App SDK の .NET 10 対応**。
- フレームワーク移行と C# 14 機能採用は**別PR**に分ける（壊れたときの切り分けのため）。

---

## Phase 0：準備

- [ ] `feature/net10` ブランチ作成
- [ ] 現状（net8）でビルド＋テストが緑であることを基準として確認（比較基準）
- [ ] VS 2026 世代 + .NET 10 SDK を用意
- [ ] ルートに `global.json` を置き SDK バージョンを固定（8/10 切替事故の防止）

## Phase 1：Windows非依存プロジェクト（低リスク・ここで大半が片付く）

- [ ] `GuiEcad.Core` `net8.0` → `net10.0`
- [ ] `GuiEcad.Pdf` `net8.0` → `net10.0`（PDFsharp 6.2.4 の net10 動作をビルド確認）
- [ ] `GuiEcad.Tests` `net8.0` → `net10.0`
  - Microsoft.NET.Test.Sdk 17.8.0 → 17.12+ / xunit 2.5.3 → 2.9系 / coverlet 更新
- [ ] `dotnet test` が緑 → **コアロジック（回路モデル・CSV/ニーモニック解析・PDF出力）の .NET 10 動作保証OK**

> この時点でUIリスクゼロのまま、最大の安心（コアが10で動く確証）が得られる。

## Phase 2：GuiEcad.App（WinUI3・本丸）

- [ ] **Windows App SDK の net10 対応を確認**（`Microsoft.WindowsAppSDK 2.2.0` が対応か、必要なら最新 2.x へ）← ここがリスクの大半
- [ ] `Microsoft.Graphics.Win2D 1.4.0` / `Microsoft.Windows.SDK.BuildTools` を対応版へ
- [ ] `net8.0-windows10.0.26100.0` → `net10.0-windows10.0.26100.0`
  - `TargetPlatformMinVersion 10.0.17763.0` は据え置きでOK
- [ ] RID 指定（win-x64 等）でビルド → 警告・エラー解消
- [ ] スモーク確認:
  - [ ] Win2D 作画（CanvasControl）
  - [ ] MSIX 自己完結パッケージング（`WindowsAppSDKSelfContained`）
  - [ ] About ダイアログ（`Version` + 埋め込み CHANGELOG.md の動的取得）
  - [ ] 埋め込みパーツ（thermal-relay 等 `.gcadpart` リソース）

## Phase 3：UI テスト

- [ ] `GuiEcad.UiTests` `net8.0-windows10.0.19041.0` → `net10.0-windows10.0.19041.0`
- [ ] FlaUI.UIA3 4.0.0 / Test.Sdk を必要に応じ更新
- [ ] 実デスクトップセッションで FlaUI スモーク

## Phase 4：配布物の検証

- [ ] MSIX / installer を再生成、自己完結発行と `PublishReadyToRun` を確認
- [ ] `PublishTrimmed` は **False 維持**（WinUI3 はトリミング/AOT 非対応 → その恩恵は無い）
- [ ] Version 更新・CHANGELOG 追記

## Phase 5：仕上げ（任意・別PR）

- [ ] CI を .NET 10 SDK へ
- [ ] C# 14（`field` キーワード、拡張メンバー、null条件代入等）を段階採用

---

## 補足・注意

- 移行の効きどころは Win2D 描画・CSV/ニーモニック解析のランタイム性能と C# 14 の記述性。**AOT/トリミングによるサイズ縮小は WinUI3 では享受できない**点に注意。
- リスクの大半は Phase 2（Windows App SDK 対応確認）に集約。Phase 1 で先にコア動作保証を取ると精神的に楽。
- 依存ライブラリ（PDFsharp、FlaUI、将来的に MX Component 等）の net10 動作は移行前にビルド確認しておく。
