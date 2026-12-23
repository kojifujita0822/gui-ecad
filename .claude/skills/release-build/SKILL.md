---
name: release-build
description: GuiEcadプロジェクト（`C:\Users\kojif\Desktop\生産物\gui_ecad\`、WinUI 3/.NET 8、保守フェーズ）で、バージョンアップからテスト・publish・Inno Setupインストーラ生成までを完了させる標準手順。WinUI 3固有のビルド制約（Platform指定禁止・トリミング禁止）を踏むと古いバイナリ実行やNETSDK1102失敗につながるため、コマンドを厳密に固定する。
---

# GuiEcad Release Build（リリースビルド・インストーラ生成ワークフロー）

## Overview

GuiEcadプロジェクト（`C:\Users\kojif\Desktop\生産物\gui_ecad\`、WinUI 3/.NET 8、保守フェーズ）で、バージョンアップからテスト・publish・Inno Setupインストーラ生成までを完了させる標準手順。WinUI 3固有のビルド制約（Platform指定禁止・トリミング禁止）を踏むと古いバイナリ実行やNETSDK1102失敗につながるため、コマンドを厳密に固定する。

## Parameters

- **new_version** (required): 新バージョン番号（例: 1.0.8。現行はCHANGELOG.md先頭で確認）
- **changelog_entry** (required): CHANGELOG.mdに追記する変更内容（Keep a Changelog形式）
- **repo_root** (optional, default: "C:\Users\kojif\Desktop\生産物\gui_ecad"): プロジェクトルート

**Constraints for parameter acquisition:**
- If all required parameters are already provided, You MUST proceed to the Steps
- If any required parameters are missing, You MUST ask for them before proceeding
- When asking for parameters, You MUST request all parameters in a single prompt
- When asking for parameters, You MUST use the exact parameter names as defined

## Steps

### 1. バージョン更新
バージョン番号を2箇所同値で更新する。

**Constraints:**
- You MUST update `<Version>` in `src/GuiEcad.App/GuiEcad.App.csproj`（唯一のアプリ側変更箇所、About画面は動的取得）
- You MUST update `#define AppVersion` in `installer/GuiEcad_Setup.iss` to the same value because 2箇所が食い違うとインストーラ名と実体バージョンが乖離するため
- You MUST append the changelog_entry to `CHANGELOG.md` in Keep a Changelog format

### 2. テスト全件実行
リリース前の自動テストゲート。

**Constraints:**
- You MUST run `dotnet test GuiEcad.sln` and use exit code 0 as the success criterion, because 目視での「成功」報告は禁止されているため
- You MUST confirm the passing test count has not decreased from the known baseline（約171件）
- You MUST NOT modify distribution settings in csproj（`WindowsAppSDKSelfContained=true`, `WinUISDKReferences=false`, `PublishTrimmed=False`, `PublishReadyToRun`）because これらはWinUI 3配布の確定構成であり変更すると起動クラッシュや配布不能につながるため

### 3. publish
unpackaged self-contained でpublishする。

**Constraints:**
- You MUST run exactly:
  `dotnet publish src/GuiEcad.App/GuiEcad.App.csproj -c Release -r win-x64 --self-contained true -p:WindowsPackageType=None`
- You MUST NOT add `-p:Platform=x64` because 出力が `bin\x64\` の別ツリーになり古いバイナリを実行する事故の元になるため（Appは常に `-r win-x64` に統一）
- You MUST NOT enable `PublishTrimmed=True` because WinUI 3はトリミング非対応でNETSDK1102で失敗するため
- You MUST confirm the output exists at `src/GuiEcad.App/bin/Release/net8.0-windows10.0.26100.0/win-x64/publish/`

### 4. インストーラ生成
Inno Setupでインストーラを生成する。

**Constraints:**
- You SHOULD use the one-command script: `.\installer\build-installer.ps1`
- You MAY instead run manually: publish → `iscc installer\GuiEcad_Setup.iss`
- You MUST confirm the artifact `installer\GuiEcad_Setup_<version>.exe` was generated with the new version number

### 5. リリース前実機チェック
自動化できない実機確認を案内する。

**Constraints:**
- You MUST inform the user that `docs/test-plan.md` のP1実機チェックリスト（2.1〜2.16）が必要である, because WinUI 3のUI自動E2E（WinAppDriver/FlaUI/Appium）は非対応で自動化できないため
- You MUST NOT declare the release complete until the user confirms P1 checks, because DoDは「全テスト合格・0警告0エラー・P1全PASS・旧.gcad後方互換・PDF破綻なし」のため
- You SHOULD remind that unsigned EXE shows a SmartScreen warning on first launch（仕様。「詳細情報」→「実行」）

## Examples

### Example 1: パッチリリース
**Input:**
- new_version: "1.0.8"
- changelog_entry: "Fixed: PDFエクスポート時のフォント埋め込みエラーを修正"

**Expected Behavior:**
csprojとissを1.0.8に同期 → CHANGELOG追記 → `dotnet test` exit 0（171件） → publish（-r win-x64、Platform指定なし） → build-installer.ps1 → `GuiEcad_Setup_1.0.8.exe` 生成確認 → ユーザーへP1実機チェックを依頼。

## Troubleshooting

### Release ビルドが NETSDK1102 で失敗する
`PublishTrimmed=True` が紛れ込んでいないか確認する。WinUI 3はトリミング非対応、常にFalse。

### 修正したはずの挙動が直っていない
`-p:Platform=x64` でビルドした古いバイナリ（`bin\x64\` ツリー）を実行していないか確認する。`dotnet run --project src/GuiEcad.App` / `-r win-x64` に統一する。

### PDFで NullReferenceException
PDFsharp 6.2.4はカスタムリゾルバ経由の `.ttc` を直接読めない。TTC先頭フォントを単一sfntへ再構成して埋め込む（`ExtractSingleFont`）。

### 枠ラベルが空で確定される
WinUI 3側の既知バグ（microsoft-ui-xaml #6179、Microsoft側not planned）。対策は全て失敗しており「深追い禁止・保留」が確定判断。修正を試みない。
