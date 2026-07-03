# 引き継ぎメモ（次回セッション向け）

> 最終更新: 2026-07-03（家老）。本セッションは家老・侍・忍者・隠密の4役で稼働。シート別位置記憶バグ修正・ステータスバー修正・役割運用の掟強化・E2E調査記録まで完了。

## 本セッションの成果（2026-07-03）

1. **シート別位置記憶バグ修正**（commit `b419de1`）
   - 不具合: セルカーソル位置・スクロール/ズームがシート別に記憶されず全シート共通（シート1で10行目へ移動→シート2切替でシート2も10行目）。
   - 修正: `SheetViewState`(record struct: Cursor/Zoom/PanX/PanY) と `_sheetViewStates`(Dictionary<Sheet, SheetViewState>) を新設（`_testSessions` と同じ非永続設計）。`SwitchToSheet`/`OnAddSheetBtn`/`OnDeleteSheetBtn` で退避・復元、削除時 Remove。`.GCAD` 非永続。
   - 検証: 忍者が実機で観点(1)〜(5)全合格（カーソル/スクロール/ズームのシート別記憶・復元、3シート以上の独立、削除後整合、追加後保持）。

2. **ステータスバー未更新バグ修正**（commit `b0d4ee7`）
   - 不具合（既存・上記機能で顕在化）: シート切替直後、ステータスバーの「行:列」「シートX/Y」だけが更新されず前シートの値が残留（作画モード時）。
   - 修正: `UpdateStatusPos(GridPos)` を新設（`OnPointerMoved`/`MoveFocusCell` の重複算出を括り出し）。`SwitchToSheet` 差替後に `UpdateStatusExtras()` を無条件呼び出し＋3箇所の復元後に `UpdateStatusPos` 呼び出し。**未定値(-1,-1)は「行: -  列: -」表示**（殿の仕様裁可）。
   - 検証: 忍者が UI Automation 直読み＋スクショで観点(A)〜(D)全合格。回帰なし。

3. **役割運用の掟を強化**（commit `13fb4dd`）
   - `samurai.md`: 【予定範囲の厳守・差し戻し】委譲範囲外の変更は理由が正当でも自分の一存で実装せず家老へ差し戻す。【再検証】侍は報告前に自差分を予定と照合、家老は受領後に差分を予定と再照合し通過分のみ先へ進める。
   - `karo.md`: 【判断・裁定の作法】家老が可否に迷ったら、殿へ上申する前にまず隠密へ再確認・再調査させる（判断の梯子: 家老裁定→迷えば隠密再確認→なお決し難ければ殿上申）。
   - 本セッションで早速適用: 侍の範囲外変更（OnAddSheetBtn対応）を家老裁量で妥当と判断し容認。

4. **WinUI3 将来性の情勢確認**（殿の下問に web 調査で回答）
   - **Build 2026 で Microsoft が WinUI3/Windows App SDK に明確に再コミット**（別後継を作る意図なし・WinCLI/WinUI Agent Plugin 等 AIツール投入）。当プロジェクトの WinUI3 続投判断はむしろ補強された。
   - 発表: WinUI3 は 2020 プレビュー→2021年11月 GA（Windows App SDK 1.0）。
   - 代替候補: 最有力 WPF（PDFsharp親和性・枯れた安定）、次点 Avalonia（クロス対応はオーバースペック）。全面移行は依然 100〜140人日で時期尚早（[ui-framework-migration-estimate.md](ui-framework-migration-estimate.md)）。

5. **UI自動テスト(E2E)基盤の調査記録**（commit `6a59d53`、[e2e-ui-automation-investigation.md](e2e-ui-automation-investigation.md)）
   - 専用フレームワーク（WinAppDriver/FlaUI/Appium Windows Driver）はいずれも WinUI3 非対応・非推奨と調査済み。
   - 方針: 外部依存を増やさず、`guiecad-ui-automation` スキルの操作パターンを `tests/GuiEcad.UiTests`（xUnit・System.Windows.Automation）へ移植。Win2Dキャンバス描画は自動化の埒外（目視/スクショ検分は残る＝一部自動化）。
   - **実装は殿判断で保留**（調査のみ完了）。docs/todo.md「テスト・検証基盤」に索引済み。

6. **WinUI Agent Plugin（win-dev-skills）調査 → 見送り**
   - Microsoft公式（MIT）の Claude Code/Copilot 向け AIスキル群（ID `winui@win-dev-skills`）。8スキル（setup/dev-workflow/design/code-review/ui-testing/packaging/wpf-migration/session-report）。
   - **見送り理由**（殿裁可）: 核心作業（Win2D自前描画・記号・PDF）への有用性が薄い、プレビュー品質＋**未署名バイナリのビルド時自動注入**、MVVMレビューが本プロジェクトの code-behind 中心設計と衝突、packaging が Inno Setup 配布と不適合。必要が生じれば将来再検討。

## 次回セッションへの申し送り

- **UI自動テスト(E2E)基盤**: 調査記録済み・実装は保留。着手するなら `tests/GuiEcad.UiTests` 新設から（ローカル dotnet test でツールバー/パレット/ステータスバー層を自動化、CI統合は未実証ゆえ後）。→ [e2e-ui-automation-investigation.md](e2e-ui-automation-investigation.md)
- **前回からの継続申し送り（なお有効）**:
  - **Undo直後の選択枠クリア漏れ**: 削除された要素の選択状態が別要素クリックまで残る（データは正常・実害なし）。本セッションでも再現確認。既知扱い据え置き。
  - **マウスレス配置機能の今後**: 非表示化のみ（コード残置）。再有効化 or 機能削除は未決定。
  - **枠ラベル早期確定バグ**: WinUI3側の既知バグ（[Issue #6179](https://github.com/microsoft/microsoft-ui-xaml/issues/6179)、Microsoft側not planned）由来で保留（[docs/known-issues.md](../docs/known-issues.md)）。
- **docs/todo.md**: 急ぎの新規タスクは特になし。三相動力回路の主回路用記号は実装済み（commit cee3a41）、残は意匠微調整（任意）。次の着手は次回冒頭で殿に確認すること。
- **役割運用**: 掟が強化された（`13fb4dd`）。侍は予定外変更を差し戻す。家老は判断の梯子（迷えば隠密再確認→なお決し難ければ殿上申）を用いる。
