---
name: guiecad-ui-automation
description: Launch and drive the GuiEcad WinUI3 desktop app (dotnet run --project src/GuiEcad.App) for real-machine UI verification using Windows UI Automation — invoke toolbar/palette buttons and sheet tabs by Name/AutomationId, read status bar text directly, capture window screenshots. GuiEcad（ラダー図CADアプリ）の実機確認・忍者役の検証作業で使う。座標クリックの試行錯誤を避け、UI Automation経由で確実に操作する。
---

# GuiEcad 実機確認スキル

WinUI3 デスクトップアプリ GuiEcad を実機操作して検証するための手順。
**座標ベースのマウスクリックは DPI・レイアウト変動でズレて誤操作を招くため使わない。**
ボタン等の固定UIは UI Automation の `Name`/`AutomationId` で直接呼び出すこと。

## 0. 前提・既知の制約

- `SendInput`/`SendKeys` によるキーボード送信（矢印キー・Esc等）は **このアプリに届かない**。
  検証操作は全てマウス（クリック・ホイール）または UI Automation の Invoke/Selection で代替する。
- ツールバーボタン（行＋・列－等）や「選択」ツール等は座標クリックすると容易にズレて誤操作
  （誤配置・意図しないメニュー展開）を招く。**必ず `Invoke-GuiEcadButton` 等の Name/AutomationId
  経由の関数を使う。**
  - ツールパレットの「選択」「a接点」等は RadioButton だが、**RadioButton自体の Name は空文字列**
    で、表示ラベルは中の Text 子要素に付いている。`Invoke-GuiEcadButton` はまず Name 直接一致
    （Button/RadioButton）を試し、失敗したら Text ラベルから親をたどって RadioButton/Button を
    見つけるフォールバックを自動で行うので、通常は意識せず `-Name "a接点"` のように呼べばよい。
- **ウィンドウの起動位置は毎回変わりうる**（実測: ある起動では `26,26`、別の起動では `208,208`）。
  絶対座標のハードコードは次回起動で確実にズレる。キャンバス内のセル位置指定など座標クリックが
  避けられない場面では、必ず `Invoke-GuiEcadCanvasClick`（ウィンドウ左上からの相対座標）を使うこと。
- ステータスバー等のテキストは **スクリーンショットを撮って目視するより、
  `Get-GuiEcadStatusText` で `AutomationElement.Current.Name` を直接読む方が速く正確**。
  スクリーンショットは「見た目（描画内容）そのものの確認」が必要な場面に限定する。
- **`SetCursorPos` によるカーソル移動は本アプリの `PointerMoved` に届かない**（実測 2026-07-03:
  ステータスバーの行列表示が更新されない）。移動イベントが必要な操作（ドラッグ・ホバー）は
  `Move-GuiEcadCursorAbs`（`mouse_event` の MOVE|ABSOLUTE）を使うこと。ドラッグ（枠作成・
  範囲選択等）は `Invoke-GuiEcadDrag`、ダブルクリック（枠ラベル編集等）は
  `Invoke-GuiEcadDoubleClick` を使う（アプリのダブルクリックは自前検出・プレス間隔 400ms 未満が
  条件のため、`GuiEcadNative.Click` 2回では間隔が長すぎて成立しない）。

## 1. 起動

```powershell
cd "C:\Users\kojif\Desktop\生産物\gui_ecad"
dotnet build src/GuiEcad.App/GuiEcad.App.csproj -r win-x64   # 事前ビルド確認（任意）
dotnet run --project src/GuiEcad.App &                        # バックグラウンド起動
```
起動完了まで数秒待つ（`Get-GuiEcadProcess` が `$null` でなくなるまで）。

## 2. ヘルパーの読み込み

**PowerShell 呼び出しごとに冒頭で dot-source する**（シェル状態は呼び出し間で持続しないため）:

```powershell
. "C:\Users\kojif\Desktop\生産物\gui_ecad\.claude\skills\guiecad-ui-automation\helpers.ps1"
```

## 3. 基本操作パターン

```powershell
. "...\helpers.ps1"

# ツールバー/パレットボタンを押す（Name はボタンの表示テキスト）
Invoke-GuiEcadButton -Name "行＋"
Invoke-GuiEcadButton -Name "接続検査"

# シート切替
Select-GuiEcadSheet -Name "シート 1"

# ステータスバーの値を直接取得（画像を撮らずに検証できる）
Get-GuiEcadStatusText -Id 'StatusPos'    # 例: "行: 10  列: 1"
Get-GuiEcadStatusText -Id 'StatusSheet'  # 例: "シート 1 / 2"

# キャンバス内のセルをクリック（座標が必要な唯一のケース。ウィンドウ左上からの相対座標で指定）
Invoke-GuiEcadCanvasClick -RelativeX 430 -RelativeY 280

# マウスホイールでスクロール
Invoke-GuiEcadScroll -X 700 -Y 400 -Delta -120 -Times 5

# 見た目そのものを確認したい時だけスクリーンショット
Save-GuiEcadScreenshot -Path "$env:TEMP\claude\...\scratchpad\check1.png"
# → 保存後は Read ツールで画像を開いて目視確認する

# 検証後のクリーンアップ
Stop-GuiEcadApp
```

Undo/Redo/削除・拡大/縮小/四角(範囲選択) ボタンのように `Name` が空文字列（アイコンのみ）の要素は、
`Invoke-GuiEcadButton -Name` では見つからない（実測: 2026-07-03、`Invoke-GuiEcadButton -Name "拡大"`は失敗する）。
以下のように `ControlType.Button` で全件列挙し、`Name -eq ""` で絞り込んだ上で
`BoundingRectangle.X`（ツールバー内の並び順）でソートして識別する:

```powershell
$root = Get-GuiEcadRoot
$condBtn = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
$unnamed = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condBtn) |
  Where-Object { $_.Current.Name -eq "" } | Sort-Object { $_.Current.BoundingRectangle.X }
# 並び順（実測）: Undo, Redo, 削除, (Nameありの接続検査を挟み) 拡大, 縮小, 四角(範囲選択)
$zoomIn = $unnamed[3]   # 実測時のインデックス。並び順が変わっていないか都度目視確認すること
$ip = $null; $zoomIn.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$ip) | Out-Null
$ip.Invoke()
```

## 4. 既知の AutomationId（変更されうるため FindAll で都度確認推奨）

| AutomationId | 内容 |
|---|---|
| `BtnSelect` | 選択ツール（RadioButton） |
| `TestModeBtn` | ▶テストボタン |
| `ConnectivityToggle` | 接続検査ボタン |
| `ListControl` | シートツリー |
| `StatusMode` / `StatusPos` / `StatusSheet` / `StatusDirty` / `StatusWarn` | ステータスバー各要素 |
| `RightPanelTabView` / `PropertiesTab` | 右パネルタブ |
| `FocusSinkButton` | フォーカス退避用の非表示ボタン（キーボード入力バグ対策、docs/known-issues.md参照） |

要素一覧を再取得したい場合:
```powershell
. "...\helpers.ps1"
$root = Get-GuiEcadRoot
$root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) |
  ForEach-Object { "$($_.Current.ControlType.ProgrammaticName) Name='$($_.Current.Name)' Id='$($_.Current.AutomationId)'" }
```

## 5. トラブルシュート

- ボタンが見つからない (`throw "... not found"`) → アプリが起動しているか `Get-GuiEcadProcess`
  で確認。ダイアログ（確認メッセージ等）が前面に出て要素ツリーが変わっている可能性もある。
- クリックしても反応がない → `Set-GuiEcadForeground` を挟んでウィンドウをアクティブにしてから
  再試行（`Invoke-GuiEcadScreenClick`/`Invoke-GuiEcadScroll` は内部で自動的に行う）。
