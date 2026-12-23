# GuiEcad UI Automation ヘルパー
# 使い方: 各 PowerShell 呼び出しの冒頭で dot-source する。
#   . "C:\Users\kojif\Desktop\生産物\gui_ecad\.claude\skills\guiecad-ui-automation\helpers.ps1"
# PowerShellツールはコマンド間でシェル状態が持続しないため、呼び出しごとに再読込が必要。

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Drawing

if (-not ("GuiEcadNative" -as [type])) {
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class GuiEcadNative {
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
    [DllImport("user32.dll")]
    public static extern void mouse_event(uint dwFlags, int dx, int dy, uint dwData, UIntPtr dwExtraInfo);
    [DllImport("user32.dll")]
    public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);
    public const uint MOUSEEVENTF_LEFTDOWN = 0x02;
    public const uint MOUSEEVENTF_LEFTUP = 0x04;
    public const uint MOUSEEVENTF_WHEEL = 0x0800;
    public static void Click(int x, int y) {
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(200);
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(80);
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(200);
    }
    public static void Scroll(int x, int y, int delta) {
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(150);
        mouse_event(MOUSEEVENTF_WHEEL, 0, 0, (uint)delta, UIntPtr.Zero);
        System.Threading.Thread.Sleep(150);
    }
}
"@
}

function Get-GuiEcadProcess {
    Get-Process -Name "GuiEcad.App" -ErrorAction SilentlyContinue
}

function Get-GuiEcadRoot {
    $proc = Get-GuiEcadProcess
    if (-not $proc) { throw "GuiEcad.App process not found. Launch it first: dotnet run --project src/GuiEcad.App" }
    [System.Windows.Automation.AutomationElement]::FromHandle($proc.MainWindowHandle)
}

function Set-GuiEcadForeground {
    $proc = Get-GuiEcadProcess
    if (-not $proc) { throw "GuiEcad.App process not found." }
    [GuiEcadNative]::SetForegroundWindow($proc.MainWindowHandle) | Out-Null
    Start-Sleep -Milliseconds 300
}

# Name / AutomationId / ControlType の任意組み合わせで要素を1件検索する。
# 例: Find-GuiEcadElement -Name "行＋" -ControlType ([System.Windows.Automation.ControlType]::Button)
function Find-GuiEcadElement {
    param(
        [string]$Name,
        [string]$AutomationId,
        [System.Windows.Automation.ControlType]$ControlType
    )
    $root = Get-GuiEcadRoot
    $conditions = New-Object System.Collections.Generic.List[System.Windows.Automation.Condition]
    if ($Name) { $conditions.Add((New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, $Name))) }
    if ($AutomationId) { $conditions.Add((New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $AutomationId))) }
    if ($ControlType) { $conditions.Add((New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, $ControlType))) }
    if ($conditions.Count -eq 0) { throw "Specify at least one of -Name / -AutomationId / -ControlType" }
    $cond = $conditions[0]
    for ($i = 1; $i -lt $conditions.Count; $i++) {
        $cond = New-Object System.Windows.Automation.AndCondition($cond, $conditions[$i])
    }
    $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)
}

# InvokePattern（ボタン等）→ 失敗時 SelectionItemPattern（RadioButton/TreeItem等）の順で試す。
function Invoke-GuiEcadElement {
    param([Parameter(Mandatory)]$Element)
    $ip = $null
    if ($Element.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$ip)) {
        $ip.Invoke(); return $true
    }
    $sip = $null
    if ($Element.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$sip)) {
        $sip.Select(); return $true
    }
    return $false
}

# ツールバー/パレットのボタン・ツール（RadioButtonのものも含む）を Name で直接押す（座標クリック不要・最も安定）
# 例: "行＋"（Button、Name はボタン自身に付く）
#     "選択"/"a接点"（ツールパレットは RadioButton。RadioButton自体の Name は空で、
#      表示ラベルは中の Text 子要素についている。この場合は Text から親の RadioButton/Button を辿る）
function Invoke-GuiEcadButton {
    param([Parameter(Mandatory)][string]$Name)
    $el = Find-GuiEcadElement -Name $Name -ControlType ([System.Windows.Automation.ControlType]::Button)
    if (-not $el) { $el = Find-GuiEcadElement -Name $Name -ControlType ([System.Windows.Automation.ControlType]::RadioButton) }
    if (-not $el) {
        # Text ラベル起点で親の Button/RadioButton を辿るフォールバック（ツールパレット向け）
        $labelEl = Find-GuiEcadElement -Name $Name -ControlType ([System.Windows.Automation.ControlType]::Text)
        if ($labelEl) {
            $walker = [System.Windows.Automation.TreeWalker]::RawViewWalker
            $ancestor = $walker.GetParent($labelEl)
            $depth = 0
            while ($ancestor -and $depth -lt 6) {
                $ct = $ancestor.Current.ControlType
                if ($ct -eq [System.Windows.Automation.ControlType]::RadioButton -or $ct -eq [System.Windows.Automation.ControlType]::Button) {
                    $el = $ancestor
                    break
                }
                $ancestor = $walker.GetParent($ancestor)
                $depth++
            }
        }
    }
    if (-not $el) { throw "Button/RadioButton '$Name' not found (direct match and label-ancestor fallback both failed)" }
    Invoke-GuiEcadElement -Element $el | Out-Null
}

# シートツリーの項目（例: "シート 1"）を選択する
function Select-GuiEcadSheet {
    param([Parameter(Mandatory)][string]$Name)
    $el = Find-GuiEcadElement -Name $Name -ControlType ([System.Windows.Automation.ControlType]::TreeItem)
    if (-not $el) { throw "Sheet tree item '$Name' not found" }
    Invoke-GuiEcadElement -Element $el | Out-Null
}

# ステータスバーの現在値を UI Automation から直接読む（スクリーンショット目視より確実・安価）
# Id: StatusMode / StatusPos / StatusSheet / StatusDirty / StatusWarn
function Get-GuiEcadStatusText {
    param([ValidateSet('StatusMode', 'StatusPos', 'StatusSheet', 'StatusDirty', 'StatusWarn')][string]$Id = 'StatusPos')
    $el = Find-GuiEcadElement -AutomationId $Id
    if (-not $el) { return $null }
    $el.Current.Name
}

# ツールバーボタンの画面上の正確な中心座標を取得（キャンバス内クリック等、座標が必要な場面用）
function Get-GuiEcadElementCenter {
    param([Parameter(Mandatory)][string]$Name, [System.Windows.Automation.ControlType]$ControlType)
    $el = if ($ControlType) { Find-GuiEcadElement -Name $Name -ControlType $ControlType } else { Find-GuiEcadElement -Name $Name }
    if (-not $el) { throw "Element '$Name' not found" }
    $r = $el.Current.BoundingRectangle
    [PSCustomObject]@{ X = [int]($r.X + $r.Width / 2); Y = [int]($r.Y + $r.Height / 2) }
}

# ウィンドウの現在位置・サイズ（起動のたびに変わりうるため、座標計算は必ずこれを基準にする）
function Get-GuiEcadWindowRect {
    $proc = Get-GuiEcadProcess
    if (-not $proc) { throw "GuiEcad.App process not found." }
    $rect = New-Object GuiEcadNative+RECT
    [GuiEcadNative]::GetWindowRect($proc.MainWindowHandle, [ref]$rect) | Out-Null
    [PSCustomObject]@{ Left = $rect.Left; Top = $rect.Top; Right = $rect.Right; Bottom = $rect.Bottom; Width = $rect.Right - $rect.Left; Height = $rect.Bottom - $rect.Top }
}

# キャンバス上のセルクリック等、座標が必要な操作専用（ツールバー等の固定要素には使わない — 座標ズレの原因になる）
# X,Y は画面絶対座標。ウィンドウ左上からの相対位置で指定したい場合は Invoke-GuiEcadCanvasClick を使う。
function Invoke-GuiEcadScreenClick {
    param([Parameter(Mandatory)][int]$X, [Parameter(Mandatory)][int]$Y)
    Set-GuiEcadForeground
    [GuiEcadNative]::Click($X, $Y)
}

# ウィンドウ左上を原点とした相対座標でクリックする（ウィンドウ位置が起動のたびに変わっても安定）
function Invoke-GuiEcadCanvasClick {
    param([Parameter(Mandatory)][int]$RelativeX, [Parameter(Mandatory)][int]$RelativeY)
    $rect = Get-GuiEcadWindowRect
    Invoke-GuiEcadScreenClick -X ($rect.Left + $RelativeX) -Y ($rect.Top + $RelativeY)
}

# カーソル移動を PointerMoved としてアプリに届ける（実測 2026-07-03: SetCursorPos 単独では
# 本アプリの PointerMoved に届かない。mouse_event の MOVE|ABSOLUTE なら届く）。
# ドラッグ・ホバー等、移動イベント自体が必要な操作では必ずこちらを使う。
function Move-GuiEcadCursorAbs {
    param([Parameter(Mandatory)][int]$X, [Parameter(Mandatory)][int]$Y)
    Add-Type -AssemblyName System.Windows.Forms
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $ax = [int]($X * 65535 / $b.Width); $ay = [int]($Y * 65535 / $b.Height)
    [GuiEcadNative]::mouse_event(0x8001, $ax, $ay, 0, [UIntPtr]::Zero)  # MOVE|ABSOLUTE
}

# キャンバス上のドラッグ（枠作成・範囲選択・要素移動等）。座標は画面絶対座標。
function Invoke-GuiEcadDrag {
    param([Parameter(Mandatory)][int]$X1, [Parameter(Mandatory)][int]$Y1,
          [Parameter(Mandatory)][int]$X2, [Parameter(Mandatory)][int]$Y2, [int]$Steps = 12)
    Set-GuiEcadForeground
    Move-GuiEcadCursorAbs $X1 $Y1; Start-Sleep -Milliseconds 300
    [GuiEcadNative]::mouse_event([GuiEcadNative]::MOUSEEVENTF_LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 120
    for ($i = 1; $i -le $Steps; $i++) {
        Move-GuiEcadCursorAbs ([int]($X1 + ($X2 - $X1) * $i / $Steps)) ([int]($Y1 + ($Y2 - $Y1) * $i / $Steps))
        Start-Sleep -Milliseconds 30
    }
    Start-Sleep -Milliseconds 150
    [GuiEcadNative]::mouse_event([GuiEcadNative]::MOUSEEVENTF_LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 300
}

# ダブルクリック。アプリは自前検出（DoubleClickMs=400・プレス間隔で判定）のため、
# GuiEcadNative.Click 2回（間隔約480ms）では成立しない。down/up を短間隔で直接2回送る。
function Invoke-GuiEcadDoubleClick {
    param([Parameter(Mandatory)][int]$X, [Parameter(Mandatory)][int]$Y)
    Set-GuiEcadForeground
    Move-GuiEcadCursorAbs $X $Y; Start-Sleep -Milliseconds 300
    for ($i = 0; $i -lt 2; $i++) {
        [GuiEcadNative]::mouse_event([GuiEcadNative]::MOUSEEVENTF_LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 40
        [GuiEcadNative]::mouse_event([GuiEcadNative]::MOUSEEVENTF_LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 60
    }
}

function Invoke-GuiEcadScroll {
    param([Parameter(Mandatory)][int]$X, [Parameter(Mandatory)][int]$Y, [int]$Delta = -120, [int]$Times = 1)
    Set-GuiEcadForeground
    for ($i = 0; $i -lt $Times; $i++) { [GuiEcadNative]::Scroll($X, $Y, $Delta) }
}

function Save-GuiEcadScreenshot {
    param([Parameter(Mandatory)][string]$Path)
    $proc = Get-GuiEcadProcess
    if (-not $proc) { throw "GuiEcad.App process not found." }
    $hwnd = $proc.MainWindowHandle
    $rect = New-Object GuiEcadNative+RECT
    [GuiEcadNative]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
    $width = $rect.Right - $rect.Left
    $height = $rect.Bottom - $rect.Top
    $bmp = New-Object System.Drawing.Bitmap $width, $height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bmp.Size)
    $dir = Split-Path $Path
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    return $Path
}

function Stop-GuiEcadApp {
    $proc = Get-GuiEcadProcess
    if ($proc) { $proc | Stop-Process -Force; Write-Output "GuiEcad.App stopped" }
    else { Write-Output "GuiEcad.App already closed" }
}
