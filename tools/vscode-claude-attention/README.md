# Claude Attention

Claude Code 需要你時（權限確認、問問題、做完了），發 Windows 通知，並可把發出通知的 VS Code 視窗拉到最上層。

改自 [tangentyh/vscode-terminal-osc-notifier-enhanced](https://github.com/tangentyh/vscode-terminal-osc-notifier-enhanced)（commit `fadd632475c43fa65cd94357d8170a07426ebfd8`，v0.1.6，MIT）。原作者 Pan Wenbo 的署名在 `LICENSE`。

> **風險：你在打字時視窗突然跳上來，你按下的 `Enter` 可能直接核准權限確認畫面的預設選項。**
> 不放心就把 `claudeAttention.raiseWindow.events` 拿掉 `permission`，或把 `claudeAttention.raiseWindow.enabled` 設成 `false`。

## 它做什麼

Claude Code 的 hook（`.claude/hooks/attention-notify.sh`）在需要你時送 OSC 777 到 terminal，標題 `Claude Code · <專案名>`，本文三句：

| 本文 | 分類 | 時機 |
|---|---|---|
| `需要你確認` | `permission` | 權限確認 |
| `有問題要你回答` | `question` | AskUserQuestion 約 6 秒沒回答、MCP 要你輸入 |
| `做完了` | `done` | 回合至少 30 秒才結束（hook 端門檻 `ATTENTION_NOTIFY_MIN_SEC`） |

擴充套件解析這段 OSC，發 toast；在 Windows 上另外依視窗標題把發出通知的那個 VS Code 視窗拉到最上層。

## 安裝

每台電腦裝一次、所有專案共用；用模板建的新專案與 `update-template` 都不會帶這個 vsix，要從模板 repo 取得。

1. 裝在**本機**（Windows 那端）的 VS Code。擴充套件是 `extensionKind: ["ui"]`，Remote-SSH 視窗也會跑在本機端。
2. 用 Remote-SSH 時，在檔案總管對 VM 上的 `vscode-claude-attention-0.1.0.vsix` 按右鍵，選 `Install Extension VSIX`，會裝到「LOCAL - INSTALLED」，不需要先下載到 Windows。本機 VS Code 則用 `Extensions: Install from VSIX...`。
3. **移除 `tangentyh.vscode-terminal-osc-notifier-enhanced`**，否則同一件事會跳兩則 toast。
4. 設定放**本機 VS Code 的使用者設定**（不是 VM 的設定、不是專案 `.env`）。hook 端的開關（`ATTENTION_NOTIFY=off`、`ATTENTION_NOTIFY_MIN_SEC`）放跑 Claude Code 那台機器的 `~/.claude/settings.json` 的 `env`，見 `.claude/guides/WORKFLOW.md`「需要你時的通知」。

## 設定

拉視窗：

| 設定 | 預設 | 說明 |
|---|---|---|
| `claudeAttention.raiseWindow.enabled` | `true` | `false` 就不拉視窗，只發 toast |
| `claudeAttention.raiseWindow.events` | `["permission","question","done"]` | 哪些事件要拉視窗 |

```json
{
  "claudeAttention.raiseWindow.enabled": true,
  "claudeAttention.raiseWindow.events": ["question", "done"]
}
```

toast（沿用原版設定，只是鍵名前綴由 `terminalNotification.` 改成 `claudeAttention.`，預設值不變，舊設定不會自動帶過來）：

| 新鍵名 | 原版鍵名 | 預設 | 說明 |
|---|---|---|---|
| `claudeAttention.preferOsNotifications` | `terminalNotification.preferOsNotifications` | `true` | 用系統通知；`false` 只用 VS Code 內的通知 |
| `claudeAttention.notifierPath` | `terminalNotification.notifierPath` | 空 | 只有 macOS：指定 terminal-notifier 2.x 的路徑，改了要重載視窗 |
| `claudeAttention.showVsCodeNotification` | `terminalNotification.showVsCodeNotification` | `true` | 系統通知之外也跳 VS Code 內的通知 |
| `claudeAttention.ignoreProgressOsc9_4` | `terminalNotification.ignoreProgressOsc9_4` | `true` | 忽略 `OSC 9;4`（進度回報） |
| `claudeAttention.skipWhenActive` | `terminalNotification.skipWhenActive` | `false` | VS Code 有焦點且正是發出通知的那個 terminal 時不跳（建議開） |
| `claudeAttention.sound` | `terminalNotification.sound` | `default` | 通知音；空字串或 `none` 表示無聲 |
| `claudeAttention.soundOsx` / `soundWindows` | `terminalNotification.soundOsx` / `soundWindows` | 空 | 各平台覆寫 `sound` |
| `claudeAttention.timeout` | `terminalNotification.timeout` | `0` | 系統通知幾秒後自動消失；`0` 不自動消失；Windows 不支援自訂 |

指令：

- `Claude Attention: Enable`／`Disable`：暫停或恢復解析 terminal 輸出。
- `Claude Attention：3 秒後測試拉視窗`（`claudeAttention.testRaise`）：叫出指令選單執行後，切到別的視窗，3 秒後看這個 VS Code 視窗有沒有被拉上來。

## 平台支援

| 平台 | toast | 拉視窗 |
|---|---|---|
| Windows | 有 | 有（只有這個平台實測過） |
| macOS | 有 | 沒有 |
| Linux | 有 | 沒有 |

macOS／Linux 沒做拉視窗：macOS 沒有機器可以實測；Linux 的視窗管理器（尤其 Wayland）多半會擋程式搶焦點，行為無法保證。寫了卻驗不了的程式不放進來。

Windows 拉視窗的流程：用 PowerShell 載入 user32，依視窗標題找發出通知的那個 VS Code 視窗並拉到最上層。對不到唯一視窗、或腳本出錯時，改用 `vscode://` deep link，這只在前景是別的 VS Code 視窗、或這個視窗自己被最小化時有效。

## 疑難排解

- **看 Output**：View → Output，右上選「Claude Attention」，拉視窗的過程與錯誤都記在這裡。
- **Output 出現 `腳本錯誤`**：公司電腦的 AppLocker 或 PowerShell Constrained Language Mode 會擋 `Add-Type`。擴充套件會自動改用 deep link，但 deep link 只在前景是別的 VS Code 視窗、或自己被最小化時有效；前景是瀏覽器之類的其他程式時拉不上來，只剩 toast。
- **視窗拉不上來**：先用 `claudeAttention.testRaise` 測，切到別的視窗等 3 秒。再看 Output。
- **跳兩則 toast**：沒移除 `tangentyh.vscode-terminal-osc-notifier-enhanced`，或 Claude Code 內建通知也開著（見 WORKFLOW.md）。

## 測試

```sh
npm test
```

## 重建 vsix

`.vsix` 是建置產物但進版控；**改了 `src/`、`media/`、`package.json`、`README.md` 或 `CHANGELOG.md` 就要重打包並一起 commit**（README 與 CHANGELOG 也會打進 vsix，當成擴充套件詳情頁），否則 repo 裡的 vsix 與原始碼不一致。

```sh
# Node 24（開發時用 v24.13.0）
cd tools/vscode-claude-attention
npm ci
npm test
npx --yes @vscode/vsce@4.1.1 package --allow-missing-repository -o vscode-claude-attention-0.1.0.vsix
```

改 `version` 時，輸出檔名跟著改，並刪掉舊的 `.vsix`，資料夾裡只留最新一版；`.claude/guides/WORKFLOW.md` 與本檔的安裝說明也寫了檔名，一併改。
`vscode:prepublish` 會先 typecheck、build、複製 node-notifier 的 vendor 執行檔，所以 vsix 內含這些執行檔（Windows toast 用的 SnoreToast 等）。

## 授權

MIT。上游：<https://github.com/tangentyh/vscode-terminal-osc-notifier-enhanced>，commit `fadd632475c43fa65cd94357d8170a07426ebfd8`。原作者 Pan Wenbo 的版權宣告保留在 `LICENSE`。
