---
wbs_task: "none"
slug: "attention-raise-window"
created: "2026-12-08"
updated: "2026-12-09"
status: "✅ 完成"
archived: "2026-12-09"
current_phase: 6
mode: "standard"
files:
  - ".claude/logs/attention-raise-probe/**"
  - "tools/vscode-claude-attention/**"
  - ".claude/hooks/attention-notify.sh"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/hooks/tests/README.md"
  - ".claude/hooks/README.md"
  - ".claude/settings.json"
  - ".gitignore"
  - ".gitattributes"
  - ".claude/skills/worktree-orchestration/SKILL.md"
  - ".claude/guides/WORKFLOW.md"
  - "README.md"
  - "scripts/copy-template.sh"
  - "scripts/copy-template.ps1"
---

# 需要你時把 VS Code 視窗拉到最上層（自己的擴充套件，分得出權限確認與問問題）

## 為什麼做

前一份計畫（`adhoc-2026-12-08-attention-notify.md`，已結案）只發 Windows toast；使用者在別的程式裡常沒注意到 toast，要的是 VS Code 視窗直接跳到最上層，而且三種情況（權限確認、問問題、做完了）要能逐項開關。
現在的 toast 靠別人的擴充套件 `tangentyh.vscode-terminal-osc-notifier-enhanced`，它不會拉視窗；hook 又把「權限確認」和「問問題」都發成同一句「需要你回應」，擴充套件分不出來。
做法：複製該擴充套件（MIT）改成本 repo 的 `tools/vscode-claude-attention/`，同時負責 toast 與拉視窗；hook 改成三種情況各發一句固定本文。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無（模板 repo 沒有架構文件資料流節）。路徑一句話：hook stdout 的 `terminalSequence`（OSC 777，本文換成三句固定字串）→ Claude Code 寫進 terminal → 本機（UI 端）的 `vscode-claude-attention` 擴充套件解析 → toast ＋（依設定）PowerShell 呼叫 user32 把**發出通知那個 terminal 所在的 VS Code 視窗**拉到最上層。另新增一條 hook 內部資料：`PermissionRequest` 寫 `MAIN_CLAUDE/taskmaster-data/.attention-perm-<session_id>`，隨後的 `Notification` 讀它決定本文

## 怎麼做

**可平行**：階段 1、2（都沒有依賴；階段 1 只寫 `.claude/logs/attention-raise-probe/**` 與 `tools/vscode-claude-attention/**`，階段 2 只寫 hook、`settings.json`、`run-tests.sh`、`.gitignore`、SKILL.md，無交集）。階段 1 要使用者在場，實作者可以在等使用者操作時做階段 2。其餘循序：3 讀 1 的原版事實與 2 的本文字串；4 讀 1 的方法結論與 3 的模組；5 打包 4 的成果；6 是使用者實機驗收

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 實測"]
    p1["原版原始碼與事實"]
    p2["拉視窗探針與結論"]
  end
  subgraph s2["階段 2 hook 分辨兩種等待"]
    p3["權限／問題標記"]
  end
  subgraph s3["階段 3 改名、分類與設定"]
    p4["改名與設定"]
    p5["通知分類"]
  end
  subgraph s4["階段 4 拉視窗"]
    p6["拉到正確的視窗"]
  end
  subgraph s5["階段 5 打包、排除、文件"]
    p7["VSIX 與不複製到新專案"]
    p8["文件"]
  end
  subgraph s6["階段 6 實機驗收"]
    p9["使用者實機確認"]
  end
  p1 -.-> p4
  p2 -.-> p6
  p3 -.-> p5
  p4 -.-> p5
  p5 -.-> p6
  p6 -.-> p7
  p6 -.-> p8
  p7 -.-> p9
  p8 -.-> p9
  class p1,p2,p3,p4,p5,p6,p7,p8,p9 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 原版原始碼與事實 | 1 | `tools/vscode-claude-attention/**` | 原版的 `extensionKind`、讀 terminal 資料用的 API、toast 怎麼發、設定與指令清單、上游 commit SHA 寫進「發現與決策」 |
| p2 | 拉視窗探針與結論 | 1 | `.claude/logs/attention-raise-probe/**` | 開兩個 VS Code 視窗，從 W1 觸發 → 使用者確認跳上來的是 W1 不是 W2；選定的方法寫進「發現與決策」 |
| p3 | 權限／問題標記 | 2 | `.claude/hooks/attention-notify.sh`, `.claude/hooks/tests/run-tests.sh`, `.claude/settings.json`, `.gitignore`, `.claude/skills/worktree-orchestration/SKILL.md` | 標記是 6 秒前的 `q` + Notification `permission_prompt` → `terminalSequence` 本文是「有問題要你回答」；沒有標記 →「需要你確認」 |
| p4 | 改名與設定 | 3 | `tools/vscode-claude-attention/**` | `package.json` 的 `extensionKind` 等於 `["ui"]`，所有設定鍵與指令 id 都以 `claudeAttention.` 開頭 |
| p5 | 通知分類 | 3 | `tools/vscode-claude-attention/**`, `.claude/hooks/tests/run-tests.sh` | `classify({title:"Claude Code · shop", body:"有問題要你回答"})` → `"question"`；標題是 `Other` → `null` |
| p6 | 拉到正確的視窗 | 4 | `tools/vscode-claude-attention/**` | 工作區名稱含 `'; Remove-Item x` → PowerShell 的參數列裡找不到這串字，只出現在環境變數 `CLAUDE_ATTN_HINT` |
| p7 | VSIX 與不複製到新專案 | 5 | `tools/vscode-claude-attention/*.vsix`, `scripts/copy-template.sh`, `scripts/copy-template.ps1`, `.gitattributes`, `.claude/hooks/tests/run-tests.sh` | `copy-template.sh` 建出的新專案沒有 `tools/` |
| p8 | 文件 | 5 | `.claude/guides/WORKFLOW.md`, `.claude/hooks/README.md`, `.claude/hooks/tests/README.md`, `README.md`, `tools/vscode-claude-attention/README.md` | WORKFLOW.md「需要你時的通知」寫明裝了新的要移除 `tangentyh.vscode-terminal-osc-notifier-enhanced`，以及 Enter 可能核准權限確認的風險 |
| p9 | 使用者實機確認 | 6 | （無檔案，使用者實機操作） | 三種事件各自 toast ＋ 跳視窗；從 `raiseWindow.events` 拿掉 `permission` 後權限確認只 toast（使用者確認） |

### 階段 1: 實測：從擴充套件拉到正確的 VS Code 視窗（需要使用者在場） ✅
- **依賴**：無
- [x] 取得原版：`git clone https://github.com/tangentyh/vscode-terminal-osc-notifier-enhanced` 到 scratchpad，`git rev-parse HEAD` 記下 SHA，再把工作樹（不含 `.git/`）原封不動複製到 `tools/vscode-claude-attention/`。VM 連不到 GitHub 時請使用者在 Windows 下載 zip 上傳，並在「發現與決策」記下 SHA 或下載日期 — 驗證：`diff -r <clone> tools/vscode-claude-attention -x .git` 沒有差異
- [x] 讀原版，把下列事實寫進「發現與決策」（給階段 3、4 照用；主模型已查證，見「發現與決策」F1–F6 那筆）：
  - F1 `package.json` 的 `extensionKind`（說明寫「parsing happens on the client side」，預期是 `["ui"]`）
  - F2 怎麼讀到 terminal 輸出：用哪個 API（例如 `TerminalShellExecution.read()`），有沒有 `enabledApiProposals`
  - F3 toast 怎麼發（VS Code API、PowerShell、或 npm 套件）；點 toast 怎麼回到 terminal（是否用 `vscode.env.asExternalUri` ＋ `registerUriHandler`，URI 有沒有帶 `windowId`）
  - F4 `contributes.configuration` 全部設定鍵與預設值、`contributes.commands` 全部指令 id
  - F5 語言與建置（JS 或 TS、有沒有 bundler）、`dependencies` 有哪些、既有測試怎麼跑
  - F6 `LICENSE` 的著作權行全文
  — 驗證：「發現與決策」有 F1–F6 六筆
- [x] 寫探針擴充套件到 `.claude/logs/attention-raise-probe/`（`logs/` 不進版控，用完即刪）：`package.json`（`name: claude-attention-raise-probe`、`publisher: local-probe`、`extensionKind: ["ui"]`、`engines.vscode` 跟原版相同）、`extension.js`、`raise.ps1`。四個指令：
  - `probe.info`：在 Output 頻道「Raise Probe」印出 `vscode.workspace.name`、`vscode.env.remoteName`、`vscode.env.uriScheme`、`await vscode.env.asExternalUri(vscode.Uri.parse(uriScheme + "://local-probe.claude-attention-raise-probe/raise"))` 的結果，以及 PowerShell 用 `EnumWindows` 列出 `Code.exe` 所有可見頂層視窗的 hwnd、標題、`IsIconic`（順便確認 `Get-Process Code` 的 `MainWindowTitle` 是不是只有一個視窗）
  - `probe.raiseA`（只用 deep link）：等 5 秒 → `vscode.env.openExternal(上面那個帶 windowId 的 URI)`
  - `probe.raiseB`（標題比對 ＋ user32）：等 5 秒 → PowerShell `EnumWindows` 找標題含 `vscode.workspace.name` 的 Code 視窗（用 `.Contains()`，**不用 `-like`**：`[SSH: host]` 的方括號是 `-like` 的萬用字元）；剛好一個才動手：`IsIconic` → `ShowWindow(h, 9)`；`SetForegroundWindow` → `GetForegroundWindow` 比對；不同才補 Alt（`keybd_event(0x12…)` 按下放開）再試一次
  - `probe.raiseC`（PowerShell 取得前景權 ＋ deep link）：等 5 秒 → PowerShell 先補 Alt，再 `Start-Process` 那個帶 windowId 的 URI（讓 VS Code 自己聚焦對的視窗；新啟動的 Code.exe 由取得前景權的行程啟動）
  - 每個 raise 指令印出：方法、PowerShell 耗時 ms、結束後 `GetForegroundWindow` 的標題
  - 動態值（URI、標題提示）一律用環境變數傳給 `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File raise.ps1`，不拼進指令字串
  — 驗證：`(cd .claude/logs/attention-raise-probe && npx --yes @vscode/vsce@4.1.1 package --allow-missing-repository --skip-license -o probe.vsix)` 產出 `probe.vsix`
- [x] **請使用者**在 Remote-SSH 視窗（W1，開本 repo）用「Extensions: Install from VSIX...」裝 `probe.vsix` — 驗證：**請使用者確認**擴充套件清單裡它在「本機 - 已安裝」（LOCAL）而不是「SSH: <host>」。不在本機的話，試「Install in Local」或把 vsix 下載到 Windows 再裝，記下哪個做法有效（階段 5 的文件照抄）
- [x] （定案 B 後不需要 `windowId`；改由 B 的 Output 確認標題能唯一對到視窗，見「發現與決策」2026-12-09）**請使用者**另開一個 VS Code 視窗 W2（另一個資料夾，本機或遠端都可），兩邊各跑 `probe.info`，把 Output 貼回 — 驗證：記下兩個視窗的 `asExternalUri` 結果有沒有 `windowId=` 且值不同、`workspace.name` 長什麼樣（含不含 `[SSH: host]`）、`EnumWindows` 的標題能不能唯一對到 W1
- [x] **請使用者**對 A、B、C 三個方法各做三種情境（在 W1 執行指令後 5 秒內切換）：①切到記事本並持續打字 ②切到 W2 ③把 W1 最小化 — 驗證：**請使用者確認**每一格的結果是「W1 到最上層」「只閃工作列」「跳錯視窗（W2）」「沒反應」之一，九格結果寫成表格放進「發現與決策」
- [x] **請使用者**從 W2 執行 `probe.raiseB`（或選定的方法），5 秒內切到 W1 — 驗證：**請使用者確認**跳上來的是 W2（每個視窗只拉自己）
- [x] 依九格結果定案：**第一個三種情境全過的方法**，順序 A → C → B（A 不需要 PowerShell、C 不需要比對標題、B 最後）；都不過 → 回報 `BLOCKED`，附九格表與備案（例如只用 `FlashWindowEx` 閃工作列），由主模型問使用者 — 驗證：「發現與決策」有一筆「拉視窗方法定案」含理由與 PowerShell 耗時
- [x] （2026-12-09 已清：使用者已移除探針、主模型已刪資料夾；原本延到階段 5 收尾：`raise.ps1` 是階段 4 的參考實作）清理：`rm -rf .claude/logs/attention-raise-probe`；**請使用者**在 VS Code 解除安裝 probe — 驗證：`ls .claude/logs/attention-raise-probe` 不存在；使用者確認已移除
- **預估**：2h（含等使用者操作）
- **驗收**：
  - 從 W1 觸發、W2 在前景 → 使用者確認 W1 到最上層、W2 沒有被拉（選定的方法）
  - W1 最小化時觸發 → 使用者確認 W1 還原並到最上層（選定的方法）
  - 在 Remote-SSH 視窗用 Install from VSIX 裝 `extensionKind: ["ui"]` 的 vsix → 記錄它落在本機還是 SSH 端（使用者確認），以及有效的安裝做法
  - 「發現與決策」有 F1–F6、九格結果表、方法定案三類紀錄
- **注意**：F2 若用到 `enabledApiProposals`（proposed API），一般 vsix 在正式版 VS Code 裝了也不能用 → 停下來回報 `BLOCKED`，不要硬做。F1 若不是 `ui`，階段 3 改成 `["ui"]` 前先確認 F2 的 API 在 UI 端可用（探針可以多加一個指令驗）

### 階段 2: hook 分辨「需要你確認」與「有問題要你回答」 ✅
- **依賴**：無
- [x] `attention-notify.sh` 新增 `PermissionRequest` 分支：用 bash 正則取 `tool_name`（取最左邊那個，跟 `hook_event_name` 同一寫法），是 `AskUserQuestion` 記 `q`，其他（含缺欄位）記 `p`；用 bash 內建把 `"<epoch> <q|p>"` 寫進 `$MAIN_CLAUDE/taskmaster-data/.attention-perm-<sid>`（sid 清理規則與 `.attention-turn-` 相同）；**永遠不輸出**（PermissionRequest 的輸出會被當成允許／拒絕決策） — 驗證：`bash .claude/hooks/tests/run-tests.sh attention-notify`
- [x] `Notification` 分支改對應表：`permission_prompt` → 讀標記，內容是 `q` 且 `0 ≤ 現在 − 時間 ≤ 60` →「有問題要你回答」，否則 →「需要你確認」；`elicitation_dialog` →「有問題要你回答」（不看標記）。Notification **不刪標記**（理由見「發現與決策」）。session_id 的擷取移到分支之前，Notification 路徑維持零外部行程（只用 `read`、`printf -v`、`[[ =~ ]]`）
- [x] `Stop`：原本 `rm -f "$AN_TURN"` 改成同一個 `rm` 一起刪 `.attention-perm-<sid>`；`UserPromptSubmit`（async）也刪它
- [x] 腳本檔頭註解同步新的對應表與「為什麼用 PermissionRequest 不用 PreToolUse」一句
- [x] `.claude/settings.json`：`PermissionRequest` 那一組加一條 `bash "$CLAUDE_PROJECT_DIR/.claude/hooks/attention-notify.sh"`，**`async: true`**（只寫標記、不輸出；與 `agent-events.sh` 並列）
- [x] `.gitignore`「執行時短命狀態」區加 `.claude/taskmaster-data/.attention-perm-*`；`worktree-orchestration` SKILL.md 狀態邊界表的 `MAIN_CLAUDE` 欄在 `.attention-turn-` 那列下加一列 `taskmaster-data/.attention-perm-<session_id>`，理由一句（跟計時檔同一套：session 的旗標、cwd 會移動） — 驗證：`git check-ignore -q .claude/taskmaster-data/.attention-perm-abc && echo ignored`
- [x] `run-tests.sh` attention-notify 節：既有的 `AN_NEED` 改成「需要你確認」、`elicitation_dialog` 那條改成「有問題要你回答」，補下列驗收
- **預估**：1.5h
- **驗收**（沙箱同前一份計畫：`CLAUDE_PROJECT_DIR` 指向名為 `shop` 的資料夾；`ESC`＝`\x1b`、`BEL`＝`\x07`；「標記 N 秒前的 q」＝檔案內容 `"<現在−N> q"`）：
  - `{"hook_event_name":"PermissionRequest","session_id":"s1","tool_name":"AskUserQuestion","tool_input":{}}` → stdout 為空、exit 0；`.attention-perm-s1` 內容符合 `^[0-9]+ q$`，時間與現在相差 ≤ 2 秒
  - PermissionRequest `tool_name` 是 `Bash` → 標記內容符合 `^[0-9]+ p$`；沒有 `tool_name` → 也是 `p`
  - 頂層 `tool_name` 是 `Bash`、排在前面，`tool_input` 裡另有巢狀物件 `{"tool_name":"AskUserQuestion"}` → 標記是 `p`
  - 標記 6 秒前的 q + `{"hook_event_name":"Notification","session_id":"s1","notification_type":"permission_prompt"}` → `terminalSequence` 等於 `$'\e]777;notify;Claude Code · shop;有問題要你回答\a'`
  - 標記 6 秒前的 p + permission_prompt → 本文「需要你確認」；沒有標記 →「需要你確認」
  - 標記恰好 60 秒前的 q →「有問題要你回答」；61 秒前 →「需要你確認」
  - 標記時間在未來 100 秒 →「需要你確認」；標記內容是 `abc` →「需要你確認」
  - s2 的標記 6 秒前 q、對 s1 送 permission_prompt →「需要你確認」
  - 先送 AskUserQuestion 的 PermissionRequest、再送 Bash 的 PermissionRequest，然後 permission_prompt →「需要你確認」（最後一筆為準）
  - 標記 6 秒前 q，連送兩次 permission_prompt → 兩次都是「有問題要你回答」，標記檔還在
  - `elicitation_dialog`（不論有沒有標記）→「有問題要你回答」
  - 標記存在 + Stop（不論回合長短）→ `.attention-perm-s1` 被刪；標記存在 + UserPromptSubmit → 被刪
  - PermissionRequest 的 `session_id` 是 `../../evil` → 寫的是 `taskmaster-data/.attention-perm-evil`，沙箱 `taskmaster-data/` 外沒有多出檔案
  - `cwd` 在 worktree 子目錄 → 標記寫在主 checkout 的 `taskmaster-data/`，worktree 裡沒有
  - `ATTENTION_NOTIFY=off` + PermissionRequest → 沒有產生標記
  - 標記 6 秒前 q，`PATH=/nonexistent` 用 `/bin/bash` 跑 permission_prompt → 輸出與有 PATH 時逐字相同、stderr 為空
  - `settings.json`：`PermissionRequest` 裡 `attention-notify.sh` 恰好 1 條且 `async == true`；`PreToolUse`、`SubagentStop`、`PostToolUse` 仍是 0 條；既有的 Notification／Stop 同步、UserPromptSubmit async 斷言照綠
- **注意**：`settings.json` 在 `_changed_rule` 是 ALL，本階段用關鍵字模式 `run-tests.sh attention-notify`，不要用 `--changed`，整套留給 `/verify`。不要用 `${x,,}`（「全體 hooks」節會擋）

### 階段 3: 擴充套件改名、通知分類與設定 ✅
- **依賴**：階段 1, 2
- [x] 改身分，避免跟原版衝突：`package.json` 的 `name` → `vscode-claude-attention`、`publisher` → `claude-gundam`、`displayName` → `Claude Attention（Terminal Notification Enhanced 改版）`、`description` 寫明改自原版、`version` → `0.1.0`；`extensionKind` 確定為 `["ui"]`（F1）；`contributes.configuration` 的鍵從原版命名空間（F4，例如 `terminalNotification.*`）改成 `claudeAttention.*`、後綴與預設值不變；`contributes.commands` 的 id 同樣改 `claudeAttention.*`；程式裡讀設定、註冊指令的字串一併改；URI handler 的 authority 跟著新的 extension id 走 — 驗證：`(cd tools/vscode-claude-attention && npm test)`
- [x] `LICENSE` 原文不動（保留原作者著作權行，F6）；`README.md` 先寫一段「改自 tangentyh/vscode-terminal-osc-notifier-enhanced（MIT，commit <SHA>）」，其餘留給階段 5
- [x] 新增設定：
  - `claudeAttention.raiseWindow.enabled`：boolean，預設 `true`，說明寫明「打字中視窗跳上來，Enter 可能核准權限確認的預設選項」
  - `claudeAttention.raiseWindow.events`：array，`items.enum` = `["permission","question","done"]`（`enumDescriptions`：權限確認／問問題（AskUserQuestion、MCP 要你輸入）／做完了），`uniqueItems: true`，預設三個全選
- [x] 新增不 import `vscode` 的純邏輯模組 `src/classify.<ext>`（`<ext>` 跟原版語言，F5）：
  - `classify({title, body})`：標題等於 `Claude Code` 或以 `Claude Code · ` 開頭，且本文**整串等於**三句之一才分類（`需要你確認`→`permission`、`有問題要你回答`→`question`、`做完了`→`done`），否則 `null`
  - `readRaiseConfig(raw)`：系統邊界的設定驗證；`enabled` 不是 boolean → `true`；`events` 不是陣列 → 三個全選；陣列裡不認得的值丟掉
  - `shouldRaise(category, config, {windowFocused})`：`category` 非 null、`enabled`、`events` 含它、而且視窗目前**沒有**焦點才回 `true`
- [x] 接進原版處理 OSC 777 的地方：toast 照原版行為（含 `skipWhenActive` 等設定）；`classify` ＋ `shouldRaise` 的結果先只寫進 Output 頻道「Claude Attention」（拉視窗在階段 4 接）
- [x] 單元測試放 `tools/vscode-claude-attention/test/`，用 Node 內建 test runner（`node --test`；原版若已有測試方式就沿用，F5），`package.json` 的 `scripts.test` 指向它
- [x] `run-tests.sh`：①attention-notify 節加「hook 與擴充套件的本文對得上」漂移測試 ②`_changed_rule` 在 `*.md|docs/*…` 那行**之後**加 `tools/vscode-claude-attention/*) echo "=attention-notify" ;;`（改擴充套件只跑 attention-notify 節，README 仍走 `*.md` 的 NONE）
- **預估**：2h
- **驗收**：
  - `classify({title:"Claude Code · shop", body:"需要你確認"})` → `"permission"`；`"有問題要你回答"` → `"question"`；`"做完了"` → `"done"`
  - 標題是 `Claude Code`（沒有專案名）＋「做完了」→ `"done"`
  - 標題是 `Other App` ＋「需要你確認」→ `null`；標題是 `Claude Codex · x` → `null`
  - 本文是 `需要你確認 `（尾端空白）或 `需要你確認吧` → `null`
  - `readRaiseConfig({})` → `{enabled:true, events:["permission","question","done"]}`
  - `readRaiseConfig({events:["question","bogus"]})` → `events` 等於 `["question"]`；`events:"question"`（字串）→ 三個全選；`events:[]` → 空陣列
  - `shouldRaise("permission", {enabled:true, events:["question","done"]}, {windowFocused:false})` → `false`
  - `enabled:false` → 三種類別都回 `false`；`category` 是 `null` → `false`；`windowFocused:true` → `false`
  - 原版的 OSC 777 解析函式（F2，沒有獨立函式就抽出來）收到 `"\x1b]777;notify;Claude Code · shop;需要你確認\x07"` → `{title:"Claude Code · shop", body:"需要你確認"}`
  - 讀 `package.json`：`name` 不是 `vscode-terminal-osc-notifier-enhanced`、`publisher` 不是 `tangentyh`、`extensionKind` 深相等 `["ui"]`、`contributes.configuration` 的每個鍵與 `contributes.commands` 的每個 id 都以 `claudeAttention.` 開頭、`claudeAttention.raiseWindow.events` 的預設是 3 個值
  - `LICENSE` 含 F6 記下的原作者著作權行
  - run-tests 漂移測試：hook 實際輸出的三句本文（permission_prompt 無標記、permission_prompt 帶 q 標記、Stop 長回合）各自以引號包住的字面值出現在 `tools/vscode-claude-attention/src/classify.*` 裡
  - `printf 'tools/vscode-claude-attention/src/classify.js\n' | bash .claude/hooks/tests/run-tests.sh --changed - --dry-run` 列出 attention-notify 節、不是整套
- **注意**：原版若有既有測試，改名後要照綠。設定命名空間一改，使用者原本在 `terminalNotification.*` 的設定不會自動帶過來——階段 5 文件寫對照，不寫遷移程式

### 階段 4: 拉視窗（Windows） ✅
- **依賴**：階段 1, 3
- [x] **以下為 2026-12-09 依階段 1 定案 B 改寫的版本**（原本「C 為主、B 備援」與 deep link 參數的寫法作廢；理由見「發現與決策」2026-12-09）
- [x] `media/raise-window.ps1`（只用 ASCII；Windows PowerShell 5.1 讀無 BOM 檔用 ANSI）：
  - 讀 `$env:CLAUDE_ATTN_HINTS`（以換行分隔的標題提示）、`$env:CLAUDE_ATTN_CODE_PID`（extension host 的 `process.ppid`，即 VS Code 主行程）
  - user32 P/Invoke（`Add-Type`）：`EnumWindows`、`IsWindowVisible`、`GetWindowText(Length)`、`GetWindowThreadProcessId`、`GetForegroundWindow`、`SetForegroundWindow`、`ShowWindow`、`IsIconic`、`keybd_event`
  - 找視窗：只看 pid 等於 `CLAUDE_ATTN_CODE_PID` 的可見、有標題的頂層視窗（**不呼叫 `Get-Process`**，階段 1 量到它吃約 2 秒）；標題用 ` - ` 切段，**某一段整段等於** hint 才算命中（大小寫敏感，不用 `-like`、不用 `Contains`）；hint 依序試，第一個剛好命中一個視窗的才用
  - 拉：`IsIconic` → `ShowWindow(h, 9)`；plain `SetForegroundWindow` → 等 150 ms → `GetForegroundWindow` 比對；不同才 Alt（`keybd_event(0x12,…)` 按下放開）再試一次
  - 最後印一行 JSON：`{"ok":bool,"method":"plain|alt|none","matches":N}`（`none`＝沒有剛好一個命中，`matches` 是最後一個 hint 的命中數）
- [x] `src/raise-windows.ts`（純邏輯，不 import `vscode`，依賴全部注入）：
  - `windowTitleHints(workspaceName)` → `[name]`，若尾端有 ` [...]` 再加去掉它的資料夾名；空或 undefined → `[]`
  - `buildRaiseInvocation({scriptPath, hints, codePid, env})` → `{command:"powershell.exe", args:["-NoProfile","-NonInteractive","-ExecutionPolicy","Bypass","-File", scriptPath], env:{...env, CLAUDE_ATTN_HINTS: hints.join("\n"), CLAUDE_ATTN_CODE_PID: String(codePid)}, windowsHide:true, timeout:10000}`；動態值只走環境變數
  - `parseRaiseResult(stdout)`：取最後一個非空行解析 JSON；失敗 → `{ok:false, method:"error"}`
  - `createRaiser({platform, execFile, openExternal, log, scriptPath, codePid, env})` 回傳 `raise(hints)`：非 `win32` → 不呼叫 `execFile`，第一次寫一行「此平台不支援拉視窗」（之後不再寫）；`win32` → `execFile` 跑上面的呼叫；錯誤（`ENOENT`、非 0、逾時）只寫 log、不丟例外；結果 `method:"none"`（對不到唯一視窗）→ 呼叫一次 `openExternal()`（extension 端傳入的 deep link，階段 1 的 A）並寫 log 原因；hints 是空陣列 → 直接走 `openExternal`
- [x] extension 接線（`src/extension.ts`）：`shouldRaise` 為 true 才呼叫 `raise(windowTitleHints(vscode.workspace.name))`，不 await、不擋 toast；`openExternal` 注入 `() => vscode.env.openExternal(await vscode.env.asExternalUri(<uriScheme>://<extension.id>/raise))`；URI handler 收到 `/raise` 只寫 log、不改焦點（`/focus` 照原版）；Output 那行要反映實際動作（被 `skipWhenActive` 略過的通知記成略過，不要記 `shouldRaise=true` 卻沒拉）
- [x] 新增指令 `claudeAttention.testRaise`（title「Claude Attention：3 秒後測試拉視窗」）：等 3 秒後走一次拉視窗（看 `enabled`、不看 `events`、不看焦點），給使用者驗收與排錯用
- [x] 階段 3 審查帶過來的兩項：①測試斷言 `src/**/*.ts` 不含 `terminalNotification` ②`run-tests.sh` 漂移測試加標題：hook 實際輸出的標題以 `Claude Code · ` 開頭，且 `classify.ts` 有引號包住的 `Claude Code`
- **預估**：2h
- **驗收**：
  - `buildRaiseInvocation({scriptPath:"C:\\x\\raise-window.ps1", hints:["x'; Remove-Item C:\\ -Recurse #"], codePid:123, env:{A:"1"}})` → `args` 深相等 `["-NoProfile","-NonInteractive","-ExecutionPolicy","Bypass","-File","C:\\x\\raise-window.ps1"]`（所以不含 `Remove-Item`、`-Command`、`-EncodedCommand`）；`env.CLAUDE_ATTN_HINTS` 等於原字串；`env.CLAUDE_ATTN_CODE_PID === "123"`；`env.A === "1"`；`windowsHide` 是 `true`、`timeout` 是 `10000`
  - `windowTitleHints("claude-GUNDAM-zh-tw [SSH: remote-KM]")` → `["claude-GUNDAM-zh-tw [SSH: remote-KM]","claude-GUNDAM-zh-tw"]`；`"test"` → `["test"]`；`""`、`undefined` → `[]`
  - `parseRaiseResult('Add-Type...\n{"ok":true,"method":"plain","matches":1}\n')` → `{ok:true, method:"plain", matches:1}`；`"garbage"` → `{ok:false, method:"error"}`
  - 讀 `media/raise-window.ps1`：含 `SetForegroundWindow`、`GetForegroundWindow`、`ShowWindow`、`IsIconic`、`keybd_event`、`EnumWindows`、`GetWindowThreadProcessId`、`CLAUDE_ATTN_HINTS`、`CLAUDE_ATTN_CODE_PID`；不含 `-like`、`Get-Process`、`Invoke-Expression`；全檔 ASCII
  - `createRaiser({platform:"linux", ...})` 呼叫兩次 → `execFile` 0 次、log 恰好一行含「此平台不支援拉視窗」
  - `win32`、假 `execFile` 回 `ENOENT` 錯誤 → 不丟例外、log 有一行含 `ENOENT`、`openExternal` 0 次
  - `win32`、假 `execFile` 回 `{"ok":false,"method":"none","matches":2}` → `openExternal` 1 次、log 有一行寫明對不到唯一視窗
  - `win32`、假 `execFile` 回 `{"ok":true,"method":"alt","matches":1}` → `openExternal` 0 次；`execFile` 收到的 `env.CLAUDE_ATTN_HINTS` 是傳入的 hints 以換行相接
  - `src/**/*.ts` 不含 `terminalNotification`
  - `run-tests.sh attention-notify`：標題漂移斷言綠；把 `classify.ts` 的 `'Claude Code'` 改字後變紅（實作者手動驗一次，不留在 repo）
- **注意**：`extension.ts` 的接線（`getSetting` → `shouldRaise` → `raise`）需要 `vscode` 模組，不寫單元測試，由階段 6 實機驗收涵蓋；`enabled:false` 不拉視窗由階段 3 的 `shouldRaise` 測試與階段 6 涵蓋。公司電腦的 AppLocker／Constrained Language Mode 會擋 `Add-Type` → 拉不起來、toast 照常，階段 5 文件寫進「疑難排解」。補 Alt 會把一次 Alt 按下放開送給當下的前景程式，所以「先 plain、失敗才補」。VM 沒有 PowerShell，`.ps1` 只能靠靜態斷言＋階段 6 實機；延遲在階段 6 量，超過 3 秒再評估常駐 PowerShell 或快取編譯好的 DLL（要先問使用者）

### 階段 5: 打包、不複製到新專案、文件 ✅
- **依賴**：階段 2, 4
- [x] `tools/vscode-claude-attention/.vscodeignore` 排除 `test/`、原始碼地圖、開發設定；工具資料夾自己的 `.gitignore` 排除建置中間檔（`node_modules/` 根目錄已涵蓋）；打包 `(cd tools/vscode-claude-attention && npm ci && npm test && npx --yes @vscode/vsce@4.1.1 package --allow-missing-repository -o vscode-claude-attention-0.1.0.vsix)`，**`.vsix` commit 進 repo**，資料夾裡只留最新一版 — 驗證：`unzip -l tools/vscode-claude-attention/vscode-claude-attention-0.1.0.vsix`
- [x] （2026-12-09 主模型補）原版附帶檔：刪 `.github/`（上游發佈流程，放在子目錄也不會執行）與 `AGENTS.md`（上游給 AI 的開發說明，命名空間與流程都已過時，留著會誤導）；`CHANGELOG.md` 改成只有本版 `0.1.0` 一筆（改自上游 v0.1.6、改了什麼），並寫一句「之前的歷史見上游 repo」；`images/` 只留 `package.json`／README 有引用的檔 — 驗證：`grep -rn terminalNotification tools/vscode-claude-attention --include='*.md' --include='*.json'` 只剩 README 的新舊鍵名對照表
- [x] （2026-12-09 主模型補）README「疑難排解」：公司電腦 AppLocker／Constrained Language Mode 擋 `Add-Type` 時 Output 頻道會出現 `腳本錯誤`，會自動改用 deep link（只在前景是別的 VS Code 視窗或自己被最小化時有效）；怎麼看 Output 頻道「Claude Attention」；`claudeAttention.testRaise` 的用法；拉視窗只在 Windows 實測過
- [x] `.gitattributes` 的「二進位檔不處理」區加 `*.vsix binary`
- [x] 不複製到新專案：`scripts/copy-template.sh` 的 `EXCLUDES` 在 `"/pic/"` 旁加 `"/tools/"`（錨定根目錄，註解一句：擴充套件每台電腦裝一次、專案自己的 `tools/` 不受影響；ps1 要一致）；`scripts/copy-template.ps1` 在 `pic` 那段旁加 `/XD (Join-Path $sourcePath 'tools')`；`update-template.{sh,ps1}` **不用改**（只同步 `SYNC_CLAUDE_DIRS` 與根目錄 `.gitattributes`，碰不到 `tools/`）——實作時 grep 兩支確認後在「發現與決策」記一筆
- [x] `run-tests.sh`：用 `copy-template.sh` 真的建新專案的那組（「新專案沒有 scripts/sync-ui-sources.sh」旁）加一條「新專案沒有 `tools/`」
- [x] `tools/vscode-claude-attention/README.md`：安裝（Install from VSIX、裝在哪一端照階段 1、**裝了要移除 `tangentyh.vscode-terminal-osc-notifier-enhanced`，否則 toast 重複**）、設定表（`claudeAttention.raiseWindow.enabled`、`claudeAttention.raiseWindow.events`、沿用原版的 toast 設定及新舊鍵名對照）、Enter 風險、平台支援（Windows 拉視窗；macOS／Linux 只有 toast，理由）、測試（`npm test`）、重建步驟（Node 版本、`npm ci`、`npm test`、`npx --yes @vscode/vsce@4.1.1 package …`、改 `version` 並刪舊 vsix）、授權來源（上游網址、commit SHA、MIT、原作者署名在 `LICENSE`）
- [x] `.claude/guides/WORKFLOW.md`「需要你時的通知」改寫：第 1 步改成「裝本 repo 的 `tools/vscode-claude-attention/vscode-claude-attention-0.1.0.vsix`」並寫移除舊套件；新增「拉視窗」設定表與 JSON 範例（VS Code 使用者設定，**本機**那端）；Enter 風險放醒目位置；三句本文對三種情況；「不把視窗拉到最上層」那句刪掉；Hooks 表 `attention-notify.sh` 那列改成三句本文與「拉視窗由擴充套件決定」；「不會通知的情況」保留
- [x] `.claude/hooks/README.md`：檔案樹那行與功能表那列改：事件加 `PermissionRequest`（`async: true`，只寫標記）、新對應表、`.attention-perm-<session_id>` 的位置與 60 秒時限、Notification 不刪標記的理由一句、指向擴充套件 README
- [x] `.claude/hooks/tests/README.md`：attention-notify 那列的說明補「PermissionRequest 標記、三句本文、本文漂移測試」，案例數寫本節實際數字（全套總數照舊留給 `/verify` 的 `check-counts.sh --tests N`）
- [x] `README.md`：第 25 行指標改成「系統通知與把 VS Code 拉到最上層」；第 37–39 行的排除清單加 `tools/`
- [x] `bash .claude/scripts/check-counts.sh` — 驗證：exit 0
- **預估**：1.5h
- **驗收**：
  - `unzip -l` vsix 的清單有 `extension/package.json` 與 `extension/LICENSE`（或 `LICENSE.txt`），沒有 `extension/test/`
  - `unzip -p <vsix> extension/package.json | jq -r '.publisher + "." + .name'` → `claude-gundam.vscode-claude-attention`；`jq -c .extensionKind` → `["ui"]`
  - `git check-attr binary tools/vscode-claude-attention/vscode-claude-attention-0.1.0.vsix` → `binary: set`
  - `copy-template.sh` 建出的新專案沒有 `tools/` 目錄、仍有 `.claude/scripts/check-counts.sh`
  - `grep -c "'tools'" scripts/copy-template.ps1` ≥ 1，且位置在 `Join-Path $sourcePath`
  - WORKFLOW.md「需要你時的通知」小節找得到 `.vsix`、`Install from VSIX`、`tangentyh.vscode-terminal-osc-notifier-enhanced`、`claudeAttention.raiseWindow.enabled`、`claudeAttention.raiseWindow.events`、`Enter`、`需要你確認`、`有問題要你回答`、`做完了`，找不到「不把視窗拉到最上層」
  - hooks/README.md 的 attention-notify 那列找得到 `PermissionRequest`、`.attention-perm-`
  - `printf 'scripts/copy-template.sh\n' | bash .claude/hooks/tests/run-tests.sh --changed -` 全綠
  - `bash .claude/scripts/check-counts.sh` → exit 0
- **注意**：`.vsix` 是建置產物進版控——每次改擴充套件程式都要重打包並 commit，否則 repo 裡的 vsix 與原始碼不一致。README 的重建步驟要寫「改了 `src/` 就要重打包」

### 階段 6: 實機驗收（使用者本人） ✅
- **依賴**：階段 5
- [x] **請使用者**在 Windows VS Code 移除 `tangentyh.vscode-terminal-osc-notifier-enhanced`，照 WORKFLOW.md 裝 repo 裡的 vsix，在 VM 上重開 Claude Code session（載入新的 settings.json） — 驗證：**請使用者確認**擴充套件在「本機 - 已安裝」
- [x] 開兩個 VS Code 視窗（W1 跑 Claude Code、W2 別的資料夾），W2 或別的程式在前景；請 Claude 跑一個要權限確認的指令 — 驗證：**請使用者確認** toast「需要你確認」、W1 跳到最上層（不是 W2）
- [x] 請 Claude 用 AskUserQuestion 問一題、6 秒以上不回答，切到別處 — 驗證：**請使用者確認** toast「有問題要你回答」（只有一則）、W1 跳上來
- [x] 用 `claude --settings '{"env":{"ATTENTION_NOTIFY_MIN_SEC":"5"}}'` 開 session，請 Claude 做一件自然要超過 5 秒的事（例如讀三個檔再摘要；**不要用 sleep**，Claude Code 會擋），切到別處 — 驗證：**請使用者確認** toast「做完了」、W1 跳上來
- [x] 把 W1 最小化再觸發一次任一事件 — 驗證：**請使用者確認** W1 還原並到最上層
- [x] 本機使用者設定 `"claudeAttention.raiseWindow.events": ["question","done"]`，再觸發權限確認 — 驗證：**請使用者確認**只有 toast、視窗不動；問問題仍會跳
- [x] `"claudeAttention.raiseWindow.enabled": false`，三種各觸發一次 — 驗證：**請使用者確認**三種都只有 toast
- [x] W1 本來就在前景時觸發 — 驗證：**請使用者確認**沒有閃動或重複 toast（照 `skipWhenActive`）
- [x] 跑 `claudeAttention.testRaise` 後 3 秒內切走 — 驗證：**請使用者確認** W1 跳上來
- [x] 用 `claude --settings '{"env":{"ATTENTION_NOTIFY":"off"}}'` 開 session 觸發權限確認 — 驗證：**請使用者確認**沒有 toast、沒有跳視窗
- **預估**：45min
- **驗收**：
  - 權限確認 → toast「需要你確認」＋ W1 到最上層；問問題 →「有問題要你回答」＋ W1；做完了（門檻 5 秒）→「做完了」＋ W1（使用者確認）
  - `raiseWindow.events` 拿掉 `permission` → 權限確認只 toast；`raiseWindow.enabled:false` → 三種都只 toast（使用者確認）
  - W2 在前景時，跳上來的是發出通知的 W1（使用者確認）
  - 只裝新套件時，每件事只有一則 toast（使用者確認）

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| 權限確認 | toast「需要你回應」，視窗不動 | toast「需要你確認」＋ VS Code 視窗跳到最上層（可關） |
| 問問題（AskUserQuestion、MCP 要輸入） | 跟權限確認同一句「需要你回應」，分不出來 | toast「有問題要你回答」＋跳視窗，可以單獨開關 |
| 長任務做完 | toast「做完了」 | toast ＋跳視窗（可單獨關） |
| 同時開多個 VS Code 視窗 | — | 跳上來的是發出通知的那個 VS Code 視窗（依視窗標題比對；對不到唯一視窗時改用 deep link）。只支援 Windows |
| 安裝 | 去 marketplace 裝別人的套件 | 每台電腦裝一次模板 repo 的 `.vsix`，同一個套件管 toast 與跳視窗；新專案與 update-template 不帶這個檔 |
| 設定 | 只有 hook 的 env | 本機 VS Code 設定：拉視窗總開關＋逐項選；hook 的 env 不變 |

## 發現與決策

- 2026-12-08 **用 `PermissionRequest` 記標記，不用 `PreToolUse AskUserQuestion`**（評估需求 4 的建議方向後改）。依據 `.claude/logs/live-events.jsonl`（`agent-events.sh` 早就 async 接了 PermissionRequest）：AskUserQuestion 每次都先有 `PermissionRequest tool=AskUserQuestion`、約 6 秒後才有 `Notification permission_prompt`（第 55→56、65→66、84→87 行）；真正的權限確認也一樣是 `PermissionRequest tool=Bash` 後 6 秒（第 44→45、114→115 行）。所以 PermissionRequest 對兩種等待**都會**觸發、而且帶 `tool_name`，每次覆寫標記就是「最近一次等待是哪一種」——不需要 PostToolUse 清除，也不會因為「6 秒內就回答、Notification 沒來」留下錯的標記（下一次真的權限確認會先覆寫成 `p`）。前一份計畫不用 PermissionRequest 的理由是「輸出會被當成決策」；這裡 async、永遠不輸出，沒有這個風險
- 2026-12-08 Notification **不刪標記**、時限 60 秒、Stop／UserPromptSubmit 才刪：刪檔要開 `rm` 外部行程，會破壞 Notification 路徑零外部行程；覆寫語意下也不需要刪。剩下的誤判只在「60 秒內有一則 permission_prompt 前面沒有 PermissionRequest」——目前沒觀察到這種情況。另一個已知邊界：背景 subagent 的權限確認與主線的 AskUserQuestion 同時在等時，以最後一筆 PermissionRequest 為準，可能標錯類別（只影響本文與要不要跳視窗）
- 2026-12-08 `elicitation_dialog`（MCP 要你輸入）歸「問問題」：它是請你填資料，不是核准動作
- 2026-12-08 **hook 與擴充套件的對應用「標題前綴＋本文整串相等」**，可以接受的理由：①Claude Code 的允許清單只有 OSC 0/1/2/9/99/777 與 BEL；OSC 0/1/2 會改 terminal 標題、OSC 9/99 在 iTerm2／kitty 等會多跳一則通知 ②在 OSC 777 多加一個欄位（`…;本文;kind=permission`），不認得的工具多半把第二個 `;` 之後全當本文，toast 會出現怪字 ③一個 `terminalSequence` 能不能放兩段序列沒查證，放錯整段被丟 ④在標題加 ASCII 標記會出現在所有人的 toast 上。本文只有三句固定字串、比對整串相等（不是包含），標題不是 `Claude Code` 開頭的一律不分類（別的程式的 OSC 777 照樣 toast、永遠不拉視窗）；漂移由 `run-tests.sh` 的測試抓（跑 hook 取實際本文，比對擴充套件 `src/classify.*` 的字面值），改擴充套件會經 `_changed_rule` 挑到這節
- 2026-12-08 設定命名空間改成 `claudeAttention.*`：兩個套件同時裝時同名設定與指令 id 會衝突（VS Code 只認先註冊的），過渡期一定會有兩個都裝的時候。代價是使用者原本的 `terminalNotification.*` 設定不會帶過來，文件寫對照。`raiseWindow.events` 照使用者說的用陣列（設定 UI 是清單加下拉，不是勾選框）
- 2026-12-08 `Get-Process Code` 的 `MainWindowTitle` 很可能每個行程只給一個視窗：VS Code 所有視窗都屬於同一個 Electron 主行程，使用者先前的實測剛好拉的是那一個。多視窗時要用 `EnumWindows` 或 deep link，所以列為階段 1 必測（`probe.info` 會一起印出來確認）
- 2026-12-08 PowerShell 用 `-File` 跑擴充套件內附的 `.ps1`，動態值走環境變數，不用 `-EncodedCommand`：①工作區名稱可能含引號，拼進指令字串是注入點 ②`-EncodedCommand` 是端點防護軟體的典型惡意特徵，公司電腦可能被擋或告警 ③`.ps1` 可以讓使用者手動執行來排錯。`.gitattributes` 會把 `.ps1` 轉成 CRLF，PowerShell 無所謂
- 2026-12-08 macOS／Linux 只保證 toast，拉視窗不做：這台沒有 Mac 可驗；Linux 的視窗管理器（尤其 Wayland）多有防搶焦點，行為無法保證；寫了驗不了的程式違反克制原則。例外：若階段 1 定案是 A（只用 `openExternal` deep link），那條路本來就跨平台，就讓它在 macOS／Linux 也走，文件標「未驗證」
- 2026-12-08 `copy-template` 排除整個根目錄 `/tools/`，不是只排 `/tools/vscode-claude-attention/`：只排子目錄會在新專案留下空的 `tools/`；模板根目錄的 `tools/` 定義上就是模板自己的工具。`update-template.{sh,ps1}` 只同步 `.claude/` 的幾個目錄與根目錄 `.gitattributes`，碰不到 `tools/`
- 2026-12-08 `.gitattributes` 加 `*.vsix binary`：檔案頭的 `* text=auto eol=lf` 雖然會把含 NUL 的檔判成二進位，明寫比較保險；`.gitattributes` 在 `SYNC_ROOT_FILES`，會同步到既有專案，這行對它們無害
- 2026-12-08 檔名 slug `attention-raise-window` 是 22 字元，超過 plan-format 的 20 字元建議；主模型指定了這個檔名，照用
- 2026-12-08 擴充套件的單元測試不在 `/verify` 依改動挑節的範圍（那張表只管 hook 測試）：漂移測試在 `run-tests.sh` 裡會被挑到；`npm test` 靠各階段的驗證指令與 `tools/vscode-claude-attention/README.md`
- 2026-12-08 建議階段 1 結束後跑 `/adr` 記錄三個有評估過替代方案的選型：改用自己的擴充套件（vs 保留原版＋另寫只拉視窗的小套件）、拉視窗方法（A／B／C 的實測結果）、hook 與擴充套件的本文契約（vs OSC 欄位、標題標記、兩段序列）。ADR 放 `.claude/context/decisions/`（模板 repo 的例外）
- 2026-12-08 **原版事實 F1–F6（主模型已查證，clone 自 https://github.com/tangentyh/vscode-terminal-osc-notifier-enhanced，commit `fadd632475c43fa65cd94357d8170a07426ebfd8`，v0.1.6）**：
  - F1 `extensionKind: ["ui"]` → Remote-SSH 下跑在本機
  - F2 用正式 API `vscode.window.onDidStartTerminalShellExecution` ＋ `execution.read()`（需要 Shell Integration）；**沒有 `enabledApiProposals`**，一般 vsix 可用
  - F3 toast 用 npm 套件 `node-notifier`（`scripts/copy-notifier-assets.js` 把它的 vendor 執行檔複製到頂層 `vendor/`，Windows 走 SnoreToast）；另有 VS Code toast（`showInformationMessage`，按鈕 Focus Terminal）。點擊回到 terminal 用 `vscode.env.asExternalUri` 產生帶視窗身分的 `vscode://<extId>/focus?tid=…` ＋ `registerUriHandler`（`src/terminal-focus.ts`）
  - F4 設定鍵：`terminalNotification.{ignoreProgressOsc9_4,notifierPath,preferOsNotifications,showVsCodeNotification,skipWhenActive,sound,soundOsx,soundWindows,timeout}`；指令：`terminalNotification.enable`／`.disable`
  - F5 TypeScript（`src/extension.ts`、`notifier.ts`、`osc-parser.ts`、`settings.ts`、`terminal-focus.ts`、`watchdog.ts`，共約 684 行），esbuild 打包到 `dist/`，`engines.vscode ^1.93.0`；**原版沒有測試**（無 `test` script）→ 階段 3 用 `node --test` 新增
  - F6 `LICENSE`：MIT，`Copyright (c) 2024 Pan Wenbo`
  - 注意：vsix 會內含 node-notifier 的 vendor 執行檔（SnoreToast.exe 等），commit 進 repo 前在階段 5 記下 vsix 大小與內含的執行檔清單
  - 階段 1 的「讀原版、寫 F1–F6」兩步因此已完成，只剩複製原始碼與拉視窗實測
- 2026-12-08 **原版已複製**到 `tools/vscode-claude-attention/`（工作樹不含 `.git/`，`diff -r <clone> tools/vscode-claude-attention -x .git` 無差異，commit `fadd632475c43fa65cd94357d8170a07426ebfd8`）。沒有跑 `npm install`、沒有建置（階段 1 只複製）。原版附帶 `.github/`、`.vscode/`、`AGENTS.md`、`CHANGELOG.md`、`images/`，要不要留由階段 3 決定
- 2026-12-08 **`.claude/logs/` 其實沒有整個不進版控**：`.claude/logs/.gitignore` 只排除 `*.log`、`*.jsonl`，其他檔案會出現在 `git status`。探針資料夾因此自帶一個內容為 `*` 的 `.gitignore`（`.vscodeignore` 把它與 `*.vsix` 排除在 vsix 外）；清理步驟 `rm -rf` 會一起刪掉
- 2026-12-08 **探針已打包**：`.claude/logs/attention-raise-probe/probe.vsix`（7003 bytes，內含 `extension.js`、`raise.ps1`、`package.json`、`readme.md`；vsixmanifest 有 `Microsoft.VisualStudio.Code.ExtensionKind = ui`）。與計畫的差異：①B 的標題提示依序試 `workspace.name` 與去掉尾端 `[...]` 的資料夾名，第一個剛好對到一個 Code 視窗的才用，所有提示的命中數都印出來 ②A 在 deep link 送出 2 秒後另跑一次唯讀的 PowerShell 回報前景視窗（不影響 A 本身）③每次都印 `Add-Type` 編譯耗時（給階段 4 估延遲）、`window.state.focused` 變化事件、URI handler 有沒有在**這個**視窗收到 `/raise` ④Code 視窗用行程名 `^Code` 過濾，另標出等於 extension host `ppid` 的主行程。`raise.ps1` 只用 ASCII（Windows PowerShell 5.1 讀無 BOM 檔案用 ANSI）、所有輸出用 `[Console]::Out.WriteLine` 直接寫 stdout（PowerShell 函式內的 `Write-Output` 會混進回傳值）。**VM 沒有 PowerShell，`raise.ps1` 沒有實際跑過**；`extension.js` 用假的 `vscode` 模組在 Linux 跑過四個指令（PowerShell 那段在非 Windows 會略過並寫一行）
- 2026-12-08 **`extensionKind: ["ui"]` 的 vsix 在 Remote-SSH 視窗安裝會落在本機**（讀 VS Code 原始碼判斷，待使用者實機確認）：`src/vs/workbench/services/extensionManagement/common/extensionManagementService.ts` 的 `installVSIX` → `getServersToInstall`：同時有本機與遠端伺服器時，`prefersExecuteOnUI(manifest)` 為真（`extensionKind` 是 `ui`）就**只裝本機伺服器**；`getManifest` 對 `vscode-remote:` 路徑會向遠端伺服器讀 manifest；本機伺服器的 `electron-browser/nativeExtensionManagementService.ts` `install()` 遇到非 `file:` 的 vsix 會先 `downloadVsix` 到本機暫存再安裝。所以兩種做法都走同一條路、都會裝到本機：檔案總管對 VM 上的 `.vsix` 按右鍵「Install Extension VSIX」（`extensions.contribution.ts` 的 `ExplorerContext` 選單，條件只要求副檔名 `.vsix` 且有本機或遠端伺服器），或命令面板「Extensions: Install from VSIX...」在遠端檔案對話框選 VM 上的路徑（同一個 `INSTALL_EXTENSION_FROM_VSIX_COMMAND_ID`）。不需要先下載到 Windows。來源是 `microsoft/vscode` main 分支 2026-12-08 的檔案；使用者的 VS Code 版本若很舊，行為以實機為準
- 2026-12-08 **給階段 5：原版的 `tools/vscode-claude-attention/.gitignore` 有 `*.vsix`、`vendor/`、`dist/`**，照現狀 `git add` 會靜默略過要 commit 的 `vscode-claude-attention-0.1.0.vsix`。階段 5 改這個 `.gitignore`（拿掉 `*.vsix` 或加 `!vscode-claude-attention-*.vsix`），驗證用 `git check-ignore -v` 確認 vsix 沒被忽略。原版 `.vscodeignore` 已排除 `src/**`、`**/*.ts`、`**/*.map`、`**/*.test.*`、`.github/`、`AGENTS.md`，階段 5 只需補 `test/`
- 2026-12-08 **階段 2 完成**：`run-tests.sh attention-notify` 該節 59 → 83 項全綠（新增 24 項，含 PermissionRequest 接線斷言）；`check-counts.sh` 725 項一致。測試用 `an_aged` 寫標記後立刻跑 hook、前後跨秒就重來（最多 5 次），「恰好 60 秒」才不會偶發失敗
- 2026-12-08 階段 2 實作與計畫的小差異：①Stop 在**沒有計時檔**時也刪標記（計畫寫「同一個 `rm` 一起刪」，但原本沒計時檔就提早 `exit`，會留下標記）；只有兩個檔至少一個存在才開 `rm`，多數 Stop 的行程數不變 ②Notification 讀標記時時間戳限 1–12 位數字，避免超長數字讓 bash 算術溢位 ③UserPromptSubmit 先刪標記再算時間，取不到時間也會刪
- 2026-12-08 **給階段 5**：`.claude/hooks/README.md` 檔案樹那行與功能表那列的「事件加 `PermissionRequest`（async、只寫標記）、新對應表、`.attention-perm-<session_id>`、60 秒、Notification 不刪標記的理由」已在階段 2 同步（CLAUDE.md：新增 hook 事件接線要同步 README），階段 5 只剩「指向擴充套件 README」。`.claude/guides/WORKFLOW.md` 第 232 行 Hooks 表仍寫「需要你回應」，照計畫留給階段 5 改
- 2026-12-09 **探針安裝與九格結果（使用者實機）**：檔案總管對 VM 上的 `probe.vsix` 按右鍵「Install Extension VSIX」就裝到 **LOCAL - INSTALLED**，不需要先下載到 Windows（與 2026-12-08 讀原始碼的判斷一致；階段 5 文件照寫這個做法）。九格：

  | 方法 | ①記事本在前景打字 | ②切到 W2 | ③W1 最小化 |
  |---|---|---|---|
  | A deep link | 只閃工作列 | W1 到最上層 | W1 到最上層 |
  | B 標題比對＋user32 | W1 到最上層（工作列也閃） | W1 到最上層 | W1 到最上層 |
  | C Alt＋deep link | 跳出非預期的設定畫面（使用者描述「跳出設定這怪怪的」） | 沒反應 | 沒反應 |

  A 擋不過「前景是別的程式」，這正是最常見的等待情境；C 不可用。**B 三格全過**，待反向測試（從 W2 執行 B 只拉 W2）後定案。Output 頻道紀錄未取得，①格的「工作列也閃」推測是 plain `SetForegroundWindow` 失敗、Alt 補救成功，未查證
- 2026-12-09 **拉視窗方法定案：B（標題比對＋user32），A、C 淘汰**。反向測試：從 W2（開資料夾 `test`）跑兩次 B，兩次都是 W2 上來（使用者確認）。Output 紀錄：
  - 四個 Code 視窗全屬同一個行程（pid 19972＝extension host 的 `ppid`），證實 `Get-Process` 的 `MainWindowTitle` 不能用來找視窗；比對時可以直接用 `ppid` 過濾，不必逐視窗 `Get-Process`
  - 前景是 W2 自己時 plain `SetForegroundWindow` 就成功（`method: plain`）；前景是記事本時 plain 回 `False`，補 Alt 後成功（`method: alt`），證實先 plain 後 Alt 的順序，也解釋了九格表①格「工作列也閃」
  - 標題格式是 `<目前分頁> - <workspace.name> - Visual Studio Code`，`workspace.name` 在遠端視窗含 ` [SSH: host]`；另有一個標題只有 `Visual Studio Code` 的視窗（沒開資料夾）。目前的 `Contains` 比對會讓 hint `test` 誤中別的視窗的分頁名，階段 4 改成整段相等
  - 延遲：從觸發到 VS Code 回報取得焦點，第一次 5.5 秒（`Add-Type` 2391 ms、PowerShell 總耗時 9421 ms），第二次 4.8 秒（`Add-Type` 428 ms、總耗時 5313 ms，腳本內 3006 ms）。主要成本是 PowerShell 啟動與逐視窗 `Get-Process`，階段 4 先砍後者
- 2026-12-09 **階段 4 的改寫**（取代原本「C 為主、B 為備援」）：見階段 4 第一條。標題對不到唯一視窗時退回 A（openExternal deep link），因為 A 在三種情境裡有兩種有效，總比什麼都不做好；不退回 C（使用者實測 C 會跳出非預期的設定畫面）。探針清理延到階段 5，`raise.ps1` 留作階段 4 參考；使用者可以先在 VS Code 移除探針
- 2026-12-09 **階段 5**：`update-template.{sh,ps1}` 不用改（實作者 grep 確認 `SYNC_CLAUDE_DIRS` 只含 `.claude` 內的目錄、`SYNC_ROOT_FILES` 只有 `.gitattributes`，碰不到 `tools/`）。vsix 2,139,111 bytes、23 檔，內含 node-notifier 的 `snoretoast-x64.exe`／`snoretoast-x86.exe`／`notifu.exe`／`notifu64.exe` 與 macOS `terminal-notifier`（使用者已同意 commit）。`tests/README.md` attention-notify 節案例數 70 是單跑該節時從節標題到結尾的勾數（靜態數 expect 呼叫會因迴圈與條件分支對不上）
- 2026-12-09 **階段 6 第一輪（使用者實機）全部成功**：移除舊套件與探針、從 repo 的 vsix 安裝到 LOCAL；`testRaise`、權限確認、AskUserQuestion、做完了（門檻 5 秒）、W1 最小化後觸發，W1 都跳上來（使用者回報「都有成功」，未逐項回報延遲秒數）
- 2026-12-09 **階段 6 第二輪（使用者實機）全部通過**：`raiseWindow.events: ["question","done"]` → 權限確認只有通知、不跳，拿掉後會跳；`raiseWindow.enabled: false` → 權限確認與問問題都只有通知；W1 在前景時觸發不閃動；`ATTENTION_NOTIFY=off` → 沒通知也不跳。注意：①第一輪的「權限確認」用 `curl` 測，但 `curl` 在 `.claude/settings.json` 的允許清單裡、不會跳權限確認，視窗是被「做完了」拉上來的；第二輪改用 `touch /tmp/…` 重測才真的測到權限確認 ②使用者的 Claude Code 開著 auto mode 時指令自動核准、不會有權限確認，測權限確認要先 `Shift+Tab` 切掉 ③使用者沒有回報延遲秒數、也沒有反映太慢，不做常駐 PowerShell
