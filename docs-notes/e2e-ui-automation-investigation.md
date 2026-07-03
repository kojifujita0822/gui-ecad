# E2Eテスト自動化（UI操作自動化）調査 — 2026-07-03（忍者）

> 実装は殿の裁可待ちで**保留**。本書は将来着手する際の起点として記録する。
> 調査の発端は「実機確認の工数が多い」という殿からの指摘、および `.claude/skills/guiecad-ui-automation`
> （PowerShell + UI Automation による手動実機検証の効率化スキル）整備後の次の一手の検討。

## (1) 背景・目的

忍者役の実機確認は、これまで dotnet run でアプリを起動し、PowerShell + Windows UI Automation
（`System.Windows.Automation`）で座標クリックに頼らずボタン・シートタブ等を操作し、ステータスバーの
テキストを直読みする形で行ってきた（`.claude/skills/guiecad-ui-automation` 参照）。この手動フローを
xUnit テストとしてコード化・自動化できれば、忍者による人手の実機検証の一部を機械的な回帰テストに
置き換えられ、工数削減につながるのではないか——という着想から調査した。

調査対象は大きく2点：
- 既存の専用UIテストフレームワーク（WinAppDriver等）を導入する価値があるか
- CI（GitHub Actions）でのGUIテスト実行が現実的か

## (2) 各ツール評価 — いずれも新規導入は非推奨

| ツール | メンテナンス状況 | WinUI3対応 | 判断根拠（一次情報） |
|---|---|---|---|
| **WinAppDriver** | 実質停滞。最終正式リリース v1.2.1（2020-11-05）、以降5年更新なし。Open issue 約1,154件 | 非対応 | Microsoft担当者自身が "paused" と発言（[#1550](https://github.com/microsoft/WinAppDriver/issues/1550)）。WinUI3のウィンドウクラス名 `WinUIDesktopWin32WindowClass` を検出できないバグが2020年提起のまま未解決（[#1261](https://github.com/microsoft/WinAppDriver/issues/1261)） |
| **FlaUI** | 継続中だがリリースは緩やか。直近コミット2026-06、正式リリース v5.0.0 は2025-02から更新なし | 非公式・部分対応 | README未記載、WinUI3対応の要望Issue [#402](https://github.com/FlaUI/FlaUI/issues/402)（2021〜）がOpenのまま未解決。要素消失の未解決Issue（[#651](https://github.com/FlaUI/FlaUI/issues/651), [#575](https://github.com/FlaUI/FlaUI/issues/575)） |
| **Appium Windows Driver** | ラッパー自体は活発（月数回リリース）だが実体はMicrosoft製 `WinAppDriver.exe` への薄いプロキシ | 非対応（基盤と同じ制約） | README自体が代替（Nova Windows Driver）への移行を推奨している |

Microsoft公式は、E2E UI自動化の後継ツールを特に提示しておらず、単体テスト
（`[UITestMethod]`/MSTest等）中心の案内に留まる（[Test apps built with WinUI3](https://learn.microsoft.com/en-us/windows/apps/develop/testing/)）。
2026年新設の [AI-assisted testing](https://learn.microsoft.com/en-us/windows/apps/develop/ai-assisted/testing)
もUI Automation（UIA3系統）依存であり、後述(3)の制約を同様に受ける。

## (3) 構造的制約 — Win2D CanvasControl の描画は自動化の埒外

いずれのツールを使っても、**GuiEcadのラダー図描画領域（Win2D `CanvasControl`）は「単一の画像要素」
としてしか UI Automation ツリーに現れない**。これはツール選定とは独立した構造的な制約である。

- Microsoft公式ドキュメント（[Custom automation peers](https://learn.microsoft.com/en-us/windows/apps/design/accessibility/custom-automation-peers)）:
  Canvas等は既定でAutomation Peerを持たず、`OnCreateAutomationPeer` の独自実装がない限り内部要素は
  一切公開されないと明記。
- Win2D側Issue（[#491](https://github.com/microsoft/Win2D/issues/491)）も同様の制約を裏付ける。

このため、**自動化で拾えるのは名前付きUI要素（ツールバー・パレット・ステータスバー等）とステータス
バー直読みの層のみ**であり、ラダー図の実際の描画結果（記号の位置・線の接続等）そのものの検証は
自動化の対象外に留まる。目視・スクリーンショット確認は今後も必要（家老評価より）。
「実機確認の一部自動化」であって全廃ではない、という前提を関係者間で共有しておく。

## (4) 推奨プラン

外部依存を増やさず（CLAUDE.md「不要な外部依存を追加しない」と整合）、既に整備済みの
`guiecad-ui-automation` スキル（PowerShell + `System.Windows.Automation`）の操作パターンを、
そのまま xUnit の C# テストプロジェクトへ移植する方針を推奨する。

1. `tests/GuiEcad.UiTests`（新規、`net8.0-windows`）を作成し、`UIAutomationClient`/`UIAutomationTypes`
   を参照に追加する。
2. スキルで確立済みの操作パターン（AutomationId/Name検索 → `InvokePattern`/`SelectionItemPattern` →
   ステータスバー `AutomationElement.Current.Name` 直読み）を C# ヘルパークラスへ移植する。
   - ウィンドウ位置は起動のたびに変わる点、ツールパレットの一部要素（「選択」等）は
     `RadioButton` 自体の `Name` が空でText子要素から親を辿る必要がある点、拡大/縮小等アイコンのみ
     のボタンは `BoundingRectangle` 位置で識別する必要がある点など、スキル整備中に得た実測の知見を
     引き継ぐこと。詳細は `.claude/skills/guiecad-ui-automation/SKILL.md` 参照。
3. まずローカルの `dotnet test` 実行で、実機確認作業の一部（ツールバー操作・シート切替・ステータス
   バー検証等）を自動テスト化する。
4. CI（GitHub Actions）統合は **未実証・要検証**。追加調査の結果、GitHub-hosted `windows-latest`
   (x64) ランナーは対話的（autologon/コンソール）セッションで動作している実挙動が一次情報から
   確認できた（[actions/runner-images #14049](https://github.com/actions/runner-images/issues/14049),
   [#629](https://github.com/actions/runner-images/issues/629)）。ただし公式ドキュメントに明言はなく、
   状況証拠ベースであり、GuiEcad（WinUI3）が実際にCI上で確実に起動・描画する保証ではない。
   `windows-11-arm` ランナーは現時点で非対話的/headless という既知の非対称ケースが報告中
   （同Issue #14049）。self-hosted runnerをWindowsサービス化した場合はSession 0相当で非対話的と
   なりGUIは描画されない（サービス化しない前提なら該当しない）。
   → CI統合は 3. でローカルのUIテストが安定運用できてから、実機（windows-latest runner）で
   実証した上で判断する。

### 出典一覧
- https://github.com/microsoft/WinAppDriver （Issues: #1550, #1261, #2044, #1953）
- https://github.com/FlaUI/FlaUI （Issues: #402, #651, #575）
- https://github.com/appium/appium-windows-driver
- https://learn.microsoft.com/en-us/windows/apps/develop/testing/
- https://learn.microsoft.com/en-us/windows/apps/develop/ai-assisted/testing
- https://learn.microsoft.com/en-us/windows/apps/design/accessibility/custom-automation-peers
- https://github.com/microsoft/Win2D/issues/491
- https://docs.github.com/actions/using-github-hosted-runners/about-github-hosted-runners
- https://github.com/actions/runner-images/issues/14049
- https://github.com/actions/runner-images/issues/629
- https://github.com/actions/runner-images/issues/3180
- https://github.com/actions/runner/blob/main/src/Runner.Listener/Configuration/NativeWindowsServiceHelper.cs
- https://github.com/orgs/community/discussions/67003
- https://github.com/orgs/community/discussions/36704

## (5) 現時点の結論

- 調査・プランともに家老評価済み（3ツールとも非推奨の判断、Win2Dキャンバスの制約整理は妥当と評価）。
- **実装（`tests/GuiEcad.UiTests` 新設等）は殿判断により保留**。着手可否・時期は別途判断する。
- 本書は保留中の調査記録であり、将来着手する際はこのプラン（4）を起点として侍が実装する想定。
