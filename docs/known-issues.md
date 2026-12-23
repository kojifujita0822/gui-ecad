# 既知の不具合（未修正・保留）

> 修正を試みたが解決に至らず、影響が限定的なため保留と判断したものを記録する。
> 新たに保留判断が下った不具合は本ファイルに追記する。

## 枠ラベル編集の早期確定バグ（2026-07-01 保留 → **2026-07-03 解消済み**）

**解消（2026-07-03・ラウンド10）**: `OnFrameLabelBoxLostFocus` にデバウンス＋フォーカス奪い返し方式を実装して解消。編集開始から 250ms 以内の LostFocus は #6179 由来の偽の委譲とみなして確定せず、`DispatcherQueue.TryEnqueue` で非同期にフォーカスを取り戻す（奪い返しは2回まで）。ラウンド9の `TryCancel`（移動中の割り込み）と異なり、移動完了後の新規 Focus 要求のためフレームワークの再強行と競合しない。実機ログで「編集開始47ms後に #6179 の LostFocus 発生 → 奪い返し成功 → 編集継続」を確認。意図的なクリック離脱（時間窓経過後）の通常確定、193テスト回帰なしも確認済み。詳細は [docs-notes/keyboard-input-fix-plan.md](../docs-notes/keyboard-input-fix-plan.md) ラウンド10参照。以下は保留時点の記録。

**症状**: 枠ラベル（`FrameLabelBox`）をダブルクリックで編集開始した直後に別操作（クリック等）を行うと、文字を入力する前に空ラベルのまま確定されてしまう場合がある。

**原因**: WinUI3 側の既知バグ（[microsoft-ui-xaml Issue #6179](https://github.com/microsoft/microsoft-ui-xaml/issues/6179)、Microsoft 側 not planned＝修正されない方針）。要素が `PointerPressed` を処理していても、対応する `PointerReleased` 発生後にフォーカスがタブオーダー内の別要素（本アプリでは右パネル・プロパティタブの `ScrollViewer`）へ暗黙的に移ってしまう。アプリコードの `Focus()` 呼び出しを一切経由しないフレームワーク側の挙動のため、アプリ側のコードを追っても原因箇所が見つからない。

**試した対応と結果**:
- Commit 系メソッド（`CommitFrameLabel` 等）でのフォーカス明示復帰 → 効果なし（そもそもフォーカスが奪われるのは Commit 呼び出しより前）
- `OnPointerPressed` のガード漏れ修正（`_editingFrame is null` 追加） → 効果なし（2 回目クリックは元々ガード対象の分岐を通らないことが判明）
- `RefreshPropertiesPanel` 冒頭でのフォーカス退避 → 効果なし（1 回目クリックのみで実行され、時系列上は無関係と判明）
- 退避先 `FocusSinkButton` の `IsHitTestVisible=True` 化 → 効果なし（同じ `ScrollViewer` へのフォーカス移動を確認）

**影響範囲**: 機器名・コメント・行コメントの編集確定では同種の問題は解消済み（`FocusSinkButton` へのフォーカス退避で対応、実機確認済み）。枠ラベルのみ、上記 WinUI3 側バグにより未解決。

**実用上の影響**: 限定的（ダブルクリックで編集を開始した直後に別操作をしなければ発生しない）。空ラベルのまま確定された場合も、再度ダブルクリックすれば通常通り編集・入力可能。

**詳細調査の経緯**: [docs-notes/keyboard-input-fix-plan.md](../docs-notes/keyboard-input-fix-plan.md) ラウンド4〜8を参照。ラウンド9（2026-07-03）で`LosingFocus`割り込み案（`TryCancel`/`TrySetNewFocusedElement`）を実機検証したが、フレームワークが移動を強行し直す新たな副作用（キーボード配置モードの2回目以降のEnter配置が効かなくなる）が判明したため再度保留。
