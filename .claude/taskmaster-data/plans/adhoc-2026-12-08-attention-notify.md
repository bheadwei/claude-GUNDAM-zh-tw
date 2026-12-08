---
wbs_task: "none"
slug: "attention-notify"
created: "2026-12-08"
updated: "2026-12-08"
status: "✅ 完成"
current_phase: 5
mode: "standard"
files:
  - ".claude/hooks/attention-notify.sh"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/hooks/tests/README.md"
  - ".claude/hooks/README.md"
  - ".claude/settings.json"
  - ".claude/logs/attention-probe*"
  - ".gitignore"
  - ".claude/skills/worktree-orchestration/SKILL.md"
  - ".claude/guides/WORKFLOW.md"
  - "README.md"
---

# 需要你時發通知、不把視窗拉到最上層

## 為什麼做

使用者在 Windows 的 VS Code 用 Remote-SSH 進 Linux VM，在內建 terminal 跑 Claude Code；Claude 要權限確認、問問題、或做完長任務時，使用者在別的程式裡不會發現。
把視窗拉到最上層又會讓正在別處打字的按鍵誤打進權限確認畫面。
hook 跑在 VM 上碰不到本機視窗，所以改由 hook 回傳 `terminalSequence`（OSC 777），讓 Claude Code 寫進自己的 terminal，再由本機 VS Code 擴充套件轉成 Windows 系統通知。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無（模板 repo 沒有架構文件資料流節）。新增的路徑一句話：hook stdout 的 JSON `terminalSequence` → Claude Code 寫到自己的 terminal → 本機 VS Code 擴充套件 `tangentyh.vscode-terminal-osc-notifier-enhanced` 攔下 OSC 777 → Windows 系統通知。沒有 ADR，見「發現與決策」最後一筆

## 怎麼做

**可平行**：無（階段 2、3 都改 `attention-notify.sh`；階段 3、4 都改 `run-tests.sh`；階段 1、5 要使用者本人操作）

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 實測"]
    p1["探針與實測結論"]
  end
  subgraph s2["階段 2 通知核心"]
    p2["事件對通知文字"]
    p3["標題清理與逃生門"]
  end
  subgraph s3["階段 3 回合計時"]
    p4["做完了通知與門檻"]
  end
  subgraph s4["階段 4 接線與文件"]
    p5["settings.json 接線"]
    p6["設定說明"]
  end
  subgraph s5["階段 5 實機驗收"]
    p7["使用者實機確認"]
  end
  p1 -.-> p2
  p1 -.-> p3
  p2 -.-> p4
  p3 -.-> p4
  p4 -.-> p5
  p4 -.-> p6
  p5 -.-> p7
  p6 -.-> p7
  class p1,p2,p3,p4,p5,p6,p7 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 探針與實測結論 | 1 | `.claude/logs/attention-probe*` | 從 VM 上的 hook 回傳 `terminalSequence` → 使用者確認本機跳出 Windows 通知（Q1–Q8 結論寫進「發現與決策」） |
| p2 | 事件對通知文字 | 2 | `.claude/hooks/attention-notify.sh`, `.claude/hooks/tests/run-tests.sh` | Notification `permission_prompt` → stdout 的 `terminalSequence` 是 `ESC]777;notify;Claude Code · shop;需要你回應BEL` |
| p3 | 標題清理與逃生門 | 2 | `.claude/hooks/attention-notify.sh`, `.claude/hooks/tests/run-tests.sh` | 專案資料夾名 `a;b"c\d` 加 ESC → 標題是 `Claude Code · abcd` |
| p4 | 做完了通知與門檻 | 3 | `.claude/hooks/attention-notify.sh`, `.claude/hooks/tests/run-tests.sh`, `.gitignore`, `.claude/skills/worktree-orchestration/SKILL.md` | 計時檔是 45 秒前、Stop → 通知「做完了」；10 秒前 → 沒有輸出 |
| p5 | settings.json 接線 | 4 | `.claude/settings.json`, `.claude/hooks/tests/run-tests.sh` | `Notification`、`Stop`、`UserPromptSubmit` 各有一條 `attention-notify.sh`，`PreToolUse`、`SubagentStop` 沒有 |
| p6 | 設定說明 | 4 | `.claude/hooks/README.md`, `.claude/guides/WORKFLOW.md`, `README.md`, `.claude/hooks/tests/README.md` | WORKFLOW.md 的設定節寫明 env 放 `~/.claude/settings.json`（跑 Claude Code 那台機器），不是專案 `.env` |
| p7 | 使用者實機確認 | 5 | （無檔案，使用者實機操作） | 使用者在別的程式打字時 Claude 跳出權限確認 → 收到通知、按鍵沒有打進確認畫面（使用者確認） |

### 階段 1: 實測（決定 async／同步與 payload 欄位） ✅
- **依賴**：無
- [x] Q2 已由主模型查證：`terminalSequence` 放在 hook 輸出 JSON **頂層**（v2.1.141+）；官方 hooks 文件原文 "Notification hooks can't block or modify notifications. Claude Code discards their systemMessage and continue fields but still emits terminalSequence"；Claude Code 2.1.339 的允許清單是 OSC 0/1/2/9/99/777 與 BEL。async hook 的輸出會不會被處理文件沒寫，留給第 A／B 輪實測
- [x] **不改 `.claude/settings.local.json`**（使用者決定）。探針的 hook 設定寫成 `.claude/logs/attention-probe-settings-A.json`（async）與 `-B.json`（同步），使用者用 `claude --settings <檔案>` 開新 session 載入；這份設定會跟專案設定合併，既有 hook 照常跑
- [x] 寫探針 `.claude/logs/attention-probe.sh`（`logs/` 不進版控）：把 stdin 原樣存成 `.claude/logs/attention-probe-<事件>-<epoch>.json`，stdout 回 `{"terminalSequence":"\u001b]777;notify;Probe;<事件> <async或sync>\u0007"}`（模式由第一個參數給）
- [x] 第 A 輪：在 `attention-probe-settings-A.json` 的 `hooks` 接 `Notification`、`PreToolUse` matcher `AskUserQuestion`、`Stop`，**全部 `async: true`**；**請使用者開一個新的 Claude Code session：`claude --settings .claude/logs/attention-probe-settings-A.json`**並依序：請 Claude 跑 `date`（不在 allow 清單 → 權限確認）、請 Claude 用 AskUserQuestion 問一題、隨便一輪對話讓它結束 — 驗證：**請使用者確認**每一步本機有沒有跳通知（Q1）
- [x] 第 B 輪：用 `attention-probe-settings-B.json`（**全部同步**，拿掉 `async`、`timeout: 5`）開新 session，同樣三步 — 驗證：**請使用者確認**（Q1）；另確認 AskUserQuestion 照常顯示、沒有被 PreToolUse 的 JSON 輸出當成決策擋掉（Q5）
- [x] 讀探針存下的 payload：Notification 的 `notification_type`／`message` 實際值與欄位名；AskUserQuestion 時有沒有**另外**觸發一次 Notification（有的話是哪個 `notification_type`）；權限確認的 Notification 是立即觸發還是延遲幾秒；Stop 的 payload 有沒有回合時長之類的欄位 — 驗證：結論寫進「發現與決策」（Q3、Q8）
- [x] 在探針設定檔的 `env` 放 `ATTENTION_PROBE_ENV=1`，探針把 `$ATTENTION_PROBE_ENV` 寫進存檔 — 驗證：存檔裡是 `1`（Q6：settings 的 `env` 會傳進 hook 行程；使用者層 `~/.claude/settings.json` 走同一個機制）
- [x] 問使用者 `/config` 的 `preferredNotifChannel` 現值；第 B 輪時有沒有同一件事收到兩則通知 — 驗證：**請使用者確認**（Q7）
- [x] 記下擴充套件裝在本機（UI 端）還是 `SSH: <host>`，以及使用者在 VS Code 設定了哪些 `terminalNotification.*` — 驗證：寫進「發現與決策」（給階段 4 的文件照抄）
- [~] （選做，未做，使用者在 Windows 本機跑 Claude Code 時）同步模式的 Notification 探針再跑一次 — 驗證：**請使用者確認**
- [x] 刪掉 `.claude/logs/attention-probe*` — 驗證：`ls .claude/logs/attention-probe*` 沒有東西；`git status` 沒有 `settings.local.json` 的變更
- **預估**：1h（含等使用者操作）
- **驗收**：
  - async 探針回傳 `terminalSequence` → 記錄本機有沒有跳通知；同步探針 → 記錄有沒有跳（兩者都由使用者確認）。結論決定階段 4 的接線：async 跳得出來就用 `async: true`，否則同步＋`timeout: 5`
  - 權限確認時 Notification payload 的 `notification_type` 實際值是 `permission_prompt`（不是的話照實際值改階段 2 的對應表）
  - PreToolUse `AskUserQuestion` 的 hook 只回 `terminalSequence` → 問題照常顯示，使用者可以作答
  - 實測全程沒有改動 `.claude/settings.local.json`
- **結論（2026-12-08，使用者實測）**：見「發現與決策」最後四筆——**同步＋`timeout: 5`**；**不接 PreToolUse `AskUserQuestion`**，問問題改由 Notification `permission_prompt` 涵蓋，本文改為「需要你回應」
- **注意**：若 Q2 查出某個事件不支援 `terminalSequence`，那個事件的通知拿掉並記進「發現與決策」；若三個事件都不支援 → 回報 `BLOCKED`，不要改做「拉視窗」或外部呼叫（需求明定不搶焦點、hook 碰不到本機）

### 階段 2: 通知核心（Notification） ✅
- **依賴**：階段 1
- [x] 新增 `.claude/hooks/attention-notify.sh`：用 bash 內建 `IFS= read -r -d '' INPUT` 讀 stdin（不開 `cat`）；用 `[[ =~ ]]` 從 payload 取 `hook_event_name`、`notification_type`、`session_id`（**不呼叫 jq**，所以有沒有 jq 行為都一樣）；`source lib/resolve-roots.sh` 後呼叫 `resolve_roots ""`（傳空字串＝只算 `MAIN_ROOT`，不開 jq 讀 `cwd`） — 驗證：`bash .claude/hooks/tests/run-tests.sh attention-notify`
- [x] 對應表（唯一來源在腳本裡）：`Notification` + `permission_prompt` 或 `elicitation_dialog` → 本文「需要你回應」（AskUserQuestion 也是走 `permission_prompt`，見「發現與決策」）；其他事件（含 `PreToolUse`）與其他類型（`idle_prompt`、`auth_success`、`elicitation_complete`、`elicitation_response`、缺欄位）→ 不輸出
- [x] 標題 `Claude Code · <MAIN_ROOT 的資料夾名>`（反斜線先換成 `/` 再取最後一段；取不到就只寫 `Claude Code`）。清理函式：刪掉 `[[:cntrl:]]`、`;`、`"`、`\`；**不截長度**（C locale 下按位元組截會切壞 UTF-8，資料夾名本來就有上限）。標題固定以 `Claude Code` 開頭、本文是固定中文，所以開頭一定不是數字
- [x] 輸出一行 `{"terminalSequence":"\u001b]777;notify;<title>;<body>\u0007"}`（頂層欄位），`exit 0`；`ATTENTION_NOTIFY=off` 時什麼都不做
- [x] `run-tests.sh` 新增一節，標題含檔名：`section "attention-notify.sh — 需要你時發通知（terminalSequence）"`（`_changed_rule` 的 `.claude/hooks/*.sh` → `=attention-notify.sh` 靠標題挑到這節，不用改對應表）
- **預估**：1.5h
- **驗收**（`CLAUDE_PROJECT_DIR` 指向名為 `shop` 的沙箱資料夾；`ESC`＝`\x1b`、`BEL`＝`\x07`）：
  - `{"hook_event_name":"Notification","session_id":"s1","notification_type":"permission_prompt","message":"Claude needs your permission to use Bash"}` → stdout 只有一行合法 JSON，`jq -r .terminalSequence` 等於 `$'\e]777;notify;Claude Code · shop;需要你回應\a'`，exit 0
  - `notification_type` 為 `elicitation_dialog` → 本文同樣是「需要你回應」
  - `notification_type` 為 `idle_prompt`、`auth_success`、`elicitation_complete`、`elicitation_response`、或沒有這個欄位 → stdout 為空、exit 0
  - `{"hook_event_name":"PreToolUse","tool_name":"AskUserQuestion",...}` → stdout 為空（不接這個事件；誤接也不發）
  - Notification payload 的 `message` 含 `\"notification_type\":\"idle_prompt\"`、真正的 `notification_type` 是 `permission_prompt` → 仍輸出「需要你回應」（跳脫過的字串騙不了判斷）
  - 專案資料夾名是 `a;b"c\d` 後面接一個 ESC 與一個換行 → 標題是 `Claude Code · abcd`，整個 `terminalSequence` 裡除了開頭的 ESC 與結尾的 BEL 沒有其他小於 0x20 的字元，`;` 恰好 3 個
  - 專案資料夾名是 `2026app` → 標題是 `Claude Code · 2026app`（第一個字元不是數字）
  - `CLAUDE_PROJECT_DIR='C:\work\shop'`（Windows 寫法）→ 標題是 `Claude Code · shop`
  - `ATTENTION_NOTIFY=off` + permission_prompt payload → stdout 為空、exit 0
  - `PATH=/nonexistent` 用 `/bin/bash` 跑（沒有 jq、沒有任何外部指令）+ permission_prompt payload → 輸出與有 jq 時逐字相同
  - 空輸入、`this is {not json`、`[1,2]` → stdout 為空、exit 0
- **注意**：不要用 `${x,,}` 這類大小寫轉換展開（「全體 hooks」那節會擋新增的）；不加 `set -e`。Windows 上每開一個行程約 170ms（KNOWN-GAPS），Notification 路徑要做到**零外部行程**

### 階段 3: 回合計時與「做完了」 ✅
- **依賴**：階段 2
- [x] `UserPromptSubmit`：把現在的 epoch 秒（`printf -v now '%(%s)T' -1`，取不到數字才退回 `date +%s`）寫進 `$MAIN_CLAUDE/taskmaster-data/.attention-turn-<sid>`；`<sid>` 是 payload 的 `session_id` 只留 `[A-Za-z0-9_-]`，空的用 `nosid`；目錄不存在才 `mkdir -p`。**永遠不輸出**（UserPromptSubmit 的 stdout 會被當成 context 注入） — 驗證：`bash .claude/hooks/tests/run-tests.sh attention-notify`
- [x] `Stop`：讀同一個檔，`now - start ≥ ATTENTION_NOTIFY_MIN_SEC`（預設 30；不是純數字就用 30）→ 輸出「做完了」；不論發不發都 `rm -f` 這個檔（同一回合 Stop 第二次不再發）。沒有檔、內容不是數字、時間倒退 → 不輸出
- [x] `.gitignore` 的「執行時短命狀態」區加一行 `.claude/taskmaster-data/.attention-turn-*`（`update-template.{sh,ps1}` 會自動把模板 `.gitignore` 裡 `.claude/taskmaster-data/` 開頭的行補進既有專案，不用改它們） — 驗證：`git check-ignore -q .claude/taskmaster-data/.attention-turn-abc && echo ignored`
- [x] `worktree-orchestration` SKILL.md 狀態邊界表的 `MAIN_CLAUDE` 欄加一列 `taskmaster-data/.attention-turn-<session_id>`，理由一句（見「發現與決策」2026-12-08 計時檔那筆）
- **預估**：1h
- **驗收**（沙箱裡先寫好計時檔再餵 Stop payload）：
  - `{"hook_event_name":"UserPromptSubmit","session_id":"s1","prompt":"hi"}` → stdout 為空；`$CLAUDE_PROJECT_DIR/.claude/taskmaster-data/.attention-turn-s1` 存在，內容是純數字、與現在相差 ≤ 2 秒
  - 計時檔是 45 秒前 + `{"hook_event_name":"Stop","session_id":"s1"}` → `terminalSequence` 等於 `$'\e]777;notify;Claude Code · shop;做完了\a'`，計時檔被刪掉
  - 計時檔是 10 秒前 + Stop → stdout 為空，計時檔被刪掉
  - 計時檔恰好 30 秒前 + Stop（預設門檻）→ 有輸出（門檻含等於）
  - `ATTENTION_NOTIFY_MIN_SEC=0`、計時檔是現在 → 有輸出
  - `ATTENTION_NOTIFY_MIN_SEC=abc`、計時檔 45 秒前 → 有輸出；10 秒前 → 沒有
  - 同一個 session 連續兩次 Stop（第一次 45 秒前有輸出）→ 第二次 stdout 為空
  - 沒有計時檔 + Stop → stdout 為空、exit 0；計時檔內容是 `abc` → stdout 為空
  - s1 的計時檔 45 秒前、s2 的 5 秒前，對 s2 送 Stop → 沒有輸出，s1 的計時檔還在
  - `session_id` 為 `../../evil` → 寫的是 `taskmaster-data/.attention-turn-evil`，沙箱的 `taskmaster-data/` 外面沒有多出任何檔案
  - `CLAUDE_PROJECT_DIR` 是主 checkout、payload 的 `cwd` 在 worktree 的子目錄 → 計時檔寫在主 checkout 的 `taskmaster-data/`，worktree 裡沒有
  - `ATTENTION_NOTIFY=off` + UserPromptSubmit → 沒有產生計時檔
- **注意**：若階段 1 Q8 查出 Stop payload 本來就有回合時長，改用它、不接 UserPromptSubmit、不建計時檔（.gitignore 與 SKILL.md 那兩步一併拿掉），並把這筆改記在「發現與決策」

### 階段 4: 接線與文件 ✅
- **依賴**：階段 3
- [x] `.claude/settings.json`：`Notification`、`Stop` 沒有 matcher 的那一組各加一條 `bash "$CLAUDE_PROJECT_DIR/.claude/hooks/attention-notify.sh"`，**同步＋`timeout: 5`、不設 `async`**（階段 1 實測：async 的 terminalSequence 不會被送出）；`UserPromptSubmit` 那組加一條 **`async: true`**（只寫計時檔、不輸出，不必拖慢送出）。`PreToolUse`、`SubagentStop` 不接 — 驗證：`bash .claude/hooks/tests/run-tests.sh attention-notify agent-events`（`settings.json` 在 `_changed_rule` 是 ALL，本階段**不要用 `--changed`**，整套留給 `/verify`）
- [x] `run-tests.sh` 的 attention-notify 節補 settings.json 斷言（見驗收）
- [x] `.claude/hooks/README.md`：檔案結構樹加一行、功能表加一列（事件／matcher、對應表、逃生門 `ATTENTION_NOTIFY=off`、`ATTENTION_NOTIFY_MIN_SEC`、計時檔位置、零外部行程與不用 jq 的理由、**這支會輸出**——和 agent-events 的「永遠無輸出」不同），設定步驟只寫指標指向 WORKFLOW.md
- [x] `.claude/guides/WORKFLOW.md`：五層表 `**Hooks** | 10` → `11`；「Hooks（機器執行）」表加一列；「閘門的逃生門」表加 `ATTENTION_NOTIFY=off`；新增小節「需要你時的通知」——**設定步驟的唯一來源**：
  - 本機 VS Code 裝 `tangentyh.vscode-terminal-osc-notifier-enhanced`（Terminal Notification Enhanced），裝在哪一端照階段 1 的實測
  - 建議開 `terminalNotification.skipWhenActive`（正在看那個 terminal 時不跳）
  - `ATTENTION_NOTIFY`、`ATTENTION_NOTIFY_MIN_SEC` 放**使用者層 `~/.claude/settings.json` 的 `env`**，附 JSON 範例；寫明「使用者層」指**跑 Claude Code 的那台機器**（Remote-SSH 時是 VM 上的 `~/.claude/settings.json`，Windows 本機跑時是 `%USERPROFILE%\.claude\settings.json`）；寫明**不是專案的 `.env` 檔**，hook 不讀 `.env`
  - Claude Code 內建通知（`/config` 的 `preferredNotifChannel`）同時開會重複，擇一（關內建或設 `ATTENTION_NOTIFY=off`）
  - 需要 Claude Code v2.1.141 以上（`terminalSequence` 從這版開始）
  - 不通知的情況：subagent 做完、`idle_prompt`、短於門檻的回合
- [x] `README.md`「前置需求」底下加一行指標：想在 Claude 需要你時收到通知 → 見 WORKFLOW.md「需要你時的通知」
- [x] `bash .claude/scripts/check-counts.sh` — 驗證：全數通過（hooks 數 11 對上 WORKFLOW.md）
- **預估**：1h
- **驗收**：
  - `jq '[.hooks.Notification[].hooks[] | select(.command|contains("attention-notify.sh"))] | length' .claude/settings.json` → `1`；`Stop`、`UserPromptSubmit` 同樣是 `1`
  - `PreToolUse`、`SubagentStop`、`PostToolUse` 裡找不到 `attention-notify.sh`
  - `UserPromptSubmit` 的 attention-notify 接線 `async == true`；`Notification`、`Stop` 的接線有 `timeout` 且 ≤ 5、沒有 `async`
  - 既有斷言「agent-events.sh 的接線全部 async: true」「PostToolUse 的 agent-events.sh 只有一條 matcher `*`」照綠
  - `printf '.claude/hooks/attention-notify.sh\n' | bash .claude/hooks/tests/run-tests.sh --changed - --dry-run` 列出「attention-notify.sh — 需要你時發通知」那節
  - `bash .claude/scripts/check-counts.sh` → exit 0
  - `grep` WORKFLOW.md「需要你時的通知」小節，找得到 `~/.claude/settings.json`、`"env"`、`ATTENTION_NOTIFY_MIN_SEC`、`tangentyh.vscode-terminal-osc-notifier-enhanced`、`terminalNotification.skipWhenActive`、`preferredNotifChannel`、`.env`
- **注意**：測試案例總數（`tests/README.md`、WORKFLOW.md、README.md 三處）在 `/verify` 跑完整套後用 `check-counts.sh --tests N` 一起更新，不在本階段手算

### 階段 5: 實機驗收（使用者本人） ✅
- **依賴**：階段 4
- [ ] **請使用者**在 VM 上重開 Claude Code session（載入新的 settings.json），VS Code 留在背景、在別的程式打字，然後請 Claude 跑一個要權限確認的指令 — 驗證：**請使用者確認**跳出通知、VS Code 沒有被拉到最上層、按鍵沒有打進確認畫面
- [ ] 點那則通知 — 驗證：**請使用者確認**跳回那個 terminal
- [ ] 請 Claude 用 AskUserQuestion 問一題、6 秒以上不回答 — 驗證：**請使用者確認**收到一則「需要你回應」（只有一則）
- [ ] 一輪超過 30 秒的任務、一輪幾秒的問答 — 驗證：**請使用者確認**前者收到「做完了」、後者沒有
- [ ] 派一個 subagent 做完 — 驗證：**請使用者確認**沒有因為 subagent 結束而跳通知
- [ ] 用 `claude --settings '{"env":{"ATTENTION_NOTIFY":"off"}}'` 開新 session 再觸發一次權限確認 — 驗證：**請使用者確認**沒有通知（不改 `settings.local.json`）
- **預估**：30min
- **驗收**：
  - 使用者在別的程式打字時 Claude 跳出權限確認 → 收到 Windows 通知、焦點不變、按鍵沒有進到確認畫面（使用者確認）
  - 超過門檻的回合結束 → 一則「做完了」；短回合 → 沒有（使用者確認）
  - `ATTENTION_NOTIFY=off` → 三種情況都沒有通知（使用者確認）

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| 權限確認 | 使用者在別的程式時不知道 Claude 在等；拉視窗的做法會讓按鍵誤打進確認畫面 | 跳 Windows 系統通知「需要你回應」，不搶焦點；點通知回到那個 terminal |
| AskUserQuestion 問問題 | 沒有任何提示 | 約 6 秒沒回答就通知「需要你回應」（同一則權限確認事件，不會重複） |
| 長任務做完 | 要自己切回來看 | 超過 30 秒（可調）的回合做完通知「做完了」；短回合、subagent 結束不通知 |
| 設定 | — | 零設定就生效；`ATTENTION_NOTIFY=off`／`ATTENTION_NOTIFY_MIN_SEC` 放使用者層 `~/.claude/settings.json` 的 `env` |

## 發現與決策

- 2026-12-08 序列格式：`ESC ] 777 ; notify ; <title> ; <body> BEL`。依據 Claude Code 2.1.339 binary 的錯誤訊息（allowlist 只放 OSC 0/1/2/9/99/777 與 BEL，OSC 9 本文不得以數字開頭，除非是 `9;4` 進度格式）；使用者已在 VS Code terminal 用 `printf '\033]777;notify;Claude Code;測試通知\007'` 實測跳出通知
- 2026-12-08 `idle_prompt` **不通知**：它在 Claude 做完、等輸入一段時間後觸發，和 Stop 的「做完了」是同一個狀態，會變成同一件事兩則通知；而且它不受 `ATTENTION_NOTIFY_MIN_SEC` 管，短回合也會吵，等於繞過使用者設的門檻。想讓短回合也通知就把門檻設 0
- 2026-12-08 `elicitation_dialog`（MCP server 要使用者輸入）一併通知「需要你回應」：它和權限確認一樣會卡住 Claude 等人。`auth_success`、`elicitation_complete`、`elicitation_response` 是事後告知，不通知
- 2026-12-08 計時檔放 **`MAIN_CLAUDE`**（`taskmaster-data/.attention-turn-<session_id>`），不放 `WORK_CLAUDE`：它是「這個 session 這一回合」的旗標，不是「這個 checkout 的任務」的旗標。hook 的 `cwd` 會跟著 Claude `cd` 或 `EnterWorktree` 在回合中途移動，用 `WORK_CLAUDE` 會讓 UserPromptSubmit 與 Stop 讀寫到不同 root、計時檔對不上；`CLAUDE_PROJECT_DIR` 在整個 session 固定。平行 session 之間靠檔名裡的 `session_id` 隔開，不靠 root。附帶好處：`resolve_roots ""` 不必開 jq 讀 `cwd`。KNOWN-GAPS 第一條（`claude -w` session 的 `CLAUDE_PROJECT_DIR` 指向 worktree）對這裡無害——同一個 session 仍然固定在同一處
- 2026-12-08 一個 session 一個計時檔、Stop 時 `rm -f`：共用一個檔會讓同一 checkout 的兩個 session 互相覆寫時間。session 在回合中途被砍掉會留下一個幾 bytes 的孤兒檔，接受，不另寫清理
- 2026-12-08 腳本**不呼叫 jq**、Notification 與 AskUserQuestion 路徑零外部行程：①三個平台、有沒有 jq 行為都一樣，不用定義降級 ②Windows 每開一個行程約 170ms，同步 hook 會直接拖慢權限畫面出現。只取 `hook_event_name`／`notification_type`／`tool_name`／`session_id` 這幾個簡單識別字，用 bash 正則就夠；通知文字固定，不讀 `message`（英文、內容不可控）
- 2026-12-08 ~~PreToolUse 新開 matcher `AskUserQuestion`~~ → 被階段 1 實測推翻，見下方。Notification／Stop／UserPromptSubmit 那幾組沒有 matcher，直接加在同一組
- 2026-12-08 用 `Notification` 的 `permission_prompt`，不用 `PermissionRequest` 事件：後者是給 hook 做允許／拒絕決策的，輸出 JSON 有被當成決策的風險；通知只需要前者
- 2026-12-08 標題帶專案資料夾名（`Claude Code · shop`）：使用者會同時開好幾個 VS Code 視窗，沒有名字分不出是哪一個在等
- 2026-12-08 不需要改 `copy-template.*`／`update-template.*`：新 hook 在 `.claude/hooks/` 底下會被同步；`settings.json` 在 `SYNC_CLAUDE_FILES`；`.gitignore` 的 `.claude/taskmaster-data/` 行由 update-template 自動補
- 2026-12-08 「OSC 777 經 terminalSequence 給本機擴充套件」是有評估過替代方案的選型（VM 上 `notify-send` 到不了本機、拉視窗違反需求、內建 `preferredNotifChannel` 在 Remote-SSH 的 VS Code terminal 能不能變成 Windows 通知沒驗證過且無法調整觸發時機、外部推播要網路與帳號），建議跑 `/adr` 記錄，ADR 放 `.claude/context/decisions/`（模板 repo 的例外）
- 2026-12-08 **階段 1 實測：async 不行、同步可以**。使用者在 VS Code Remote-SSH 的 terminal 跑兩輪探針：async 那輪 Notification／PreToolUse／Stop 三則通知都沒跳（payload 有收到，hook 有執行），同步（`timeout: 5`）那輪三則都跳。所以 Notification、Stop 必須同步；UserPromptSubmit 不輸出，照舊 async
- 2026-12-08 **階段 1 實測：AskUserQuestion 本身會觸發 Notification `permission_prompt`**，約在 PreToolUse 後 6 秒（兩輪都是：A 輪 PreToolUse→Notification 相隔 6.0 秒、B 輪 6.1 秒），`message` 一樣是 `Claude needs your permission`，跟真正的權限確認分不出來。原計畫的 PreToolUse 通知會讓同一個問題通知兩次，而且無法只略過「AskUserQuestion 帶出來的那則」。決定：**不接 PreToolUse**，本文統一為「需要你回應」。附帶好處：6 秒內就回答的不會被通知
- 2026-12-08 **階段 1 實測：payload 欄位**。Notification：`{session_id, cwd, prompt_id, hook_event_name:"Notification", message:"Claude needs your permission", notification_type:"permission_prompt"}`。Stop：有 `session_id`、`prompt_id`、`permission_mode`、`stop_hook_active`、`last_assistant_message`、`background_tasks`，**沒有回合時長** → 階段 3 照計畫用 UserPromptSubmit 計時。settings 的 `env` 會傳進 hook（`ATTENTION_PROBE_ENV=1` 六個存檔都讀到）。auto 模式下 `touch` 不跳權限確認，所以 B 輪的兩則 Notification 都來自 AskUserQuestion 與另一次確認
- 2026-12-08 **階段 1 實測：擴充套件與內建通知**。使用者本機 VS Code 裝 `tangentyh.vscode-terminal-osc-notifier-enhanced` 後，Remote-SSH 的 terminal 收得到通知；`preferredNotifChannel` 在 `~/.claude.json`、`~/.claude/settings.json` 都沒設，沒有重複通知。實測全程用 `claude --settings <檔案>`，沒有改 `.claude/settings.local.json`
- 2026-12-08 **階段 2 實作：反斜線只在 Windows 路徑才當分隔符**。計畫原寫「反斜線先換成 `/` 再取最後一段」，但這和驗收「資料夾名 `a;b"c\d` → 標題 `abcd`」互相矛盾（Linux 資料夾名可以含 `\`，一律換掉會只剩 `d`）。改成路徑以磁碟代號（`C:`）或 `\\` 開頭才把 `\` 換成 `/`；兩條驗收都過
- 2026-12-08 **階段 5 實機驗收（使用者）**：權限確認、問問題、短回合、`ATTENTION_NOTIFY=off` 都「基本上 OK」。「做完了」沒測到：Claude Code 本身擋長時間的 `sleep`，改用 `--settings '{"env":{"ATTENTION_NOTIFY_MIN_SEC":"5"}}'` 測，留到跳視窗那份計畫一起驗
- 2026-12-08 **使用者追加需求**：不只 toast，要把 VS Code 視窗拉到最上層；預設三種情況都跳，可整體關閉、可逐項選（權限確認／問問題／做完了）。做法：複製 Terminal Notification Enhanced（MIT）改成本機擴充套件。另開計畫，本計畫到此結案
