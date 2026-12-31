# 開發工作流指南

## 系統由五層組成

| 層 | 數量 | 何時生效 | 可否略過 |
|---|---|---|---|
| **Hooks** | 11 | 事件觸發，機器執行 | 只有明確逃生門 |
| **Rules** | 6 | 每個 session 全量載入 | 否（但靠模型遵守） |
| **Skills** | 31 | 情境觸發，按需載入 | 是（需被想起來） |
| **Commands** | 29 | 使用者主動叫 | — |
| **Agents** | 14 | 委派時啟動 | — |

**設計原則**：能交給機器的交給 hook；任何任務都適用的才常駐 rule；
領域專屬知識放 skill 按需載入。

---

## Phase 0：一次性初始化

```bash
/task-init          # 選情境 → 自動觸發 /docs-init → 從文件反推 WBS
```

| 情境 | 適用 | `/docs-init` 先產 |
|---|---|---|
| **demo** | 快速驗證、< 1 天 | brief、WBS（PRD 等第一條情境出現才建） |
| **mvp** | 內部工具、< 1 週 | brief、PRD、架構文件、WBS |
| **full** | 正式產品、跨團隊 | 同 mvp；碰到認證、金流、個資時加威脅模型；詢問是否要 runbook |

文件只有 6 份（brief、PRD、架構文件、WBS、plan、ADR），各份的路徑與分工見 `project-docs` skill。

**核心原則**：文件先行，WBS 從文件反推，避免「越做越發散」。

初始化過程會條件式分流：偵測到前端 → `/ui-style`；偵測到 Node → `/pm-choose`。

獨立使用：`/docs-init [--demo|--mvp|--full]`

---

## Phase 1：任務循環

### 有 WBS 的正規路徑

```
/task-next
   │  取任務、問任務模式 → 寫入 .current-task + .current-task-mode
   ▼
┌──────────── 依模式分流 ────────────┐
│ quick     直接寫 → /verify quick    │  跳過 plan 與 TDD
│ standard  /plan → /tdd → /verify    │  門檻見 testing-standards
│ critical  /plan（必要）→ /tdd        │  （只算改到的檔）
│           → /verify pre-pr          │  審查節奏見 rules/task-mode.md
│           → /pr（把關鏈不可跳過）   │
└─────────────────────────────────────┘
   ▼
/verify 通過 → WBS 標 ✅ → plan 歸檔 → 問要不要接下一個任務
```

### 多階段 plan：兩種執行方式

`standard`/`critical` 且 plan 有 ≥2 階段時，`/tdd` 會問一題：

```
[Recommended] 逐階段派 implementer subagent
    每階段一個全新 subagent + 階段審查 + 有界修復迴圈，過程記進帳本
我直接照 plan 實作
    主模型照 tdd-workflow skill 逐階段做 RED → GREEN → 重整
```

選第一個走 `subagent-execution` skill：

```
準備：建立/接續帳本 plans/<plan 同名>.progress.md → 讀相關的坑
   ▼
每階段：記 BASE commit → 派 implementer（明確指定 model）→ 讀狀態碼
        → 規格合規審查 + code-quality-specialist → 有問題進修復迴圈
   ▼
修復迴圈上限 5 輪：R1-R3 交回同一個 implementer；R4-R5 換新的 + 升級模型
   ▼
全部階段完成 → /verify（帳本隨 plan 一起歸檔）
```

三個關鍵設計：

- **帳本是復原地圖**：第一行寫 `# 執行帳本 — plan: <路徑>` 當身分。context 被壓縮後
  **相信帳本與 `git log`，不要相信記憶**——帳本點名的 commit 在 git 裡真的存在
- **裁決而非停等**：跑起來之後不問人。衝突自己決定並記成
  `Ruling: <決定> — <理由> — <錯了的代價>`。只有四件事會停：不可逆操作、安全敏感、
  副作用超出 plan 的 `files:` 範圍、全部完成
- **每次派工都指定 `model`**：機械任務 `haiku`、整合判斷 `sonnet`、架構 `opus`。
  但**回合數比單價貴**——便宜模型來回五次比貴模型一次做對更貴，規格模糊時直接上一級

### 做到一半想加功能

```
/task-add
   │  問要加什麼 → 自動拆解成 1~N 行、接上編號、算依賴與預估
   ▼
預覽 → 確認 → 寫回 wbs.md → 問要不要現在開始
```

不用記這個指令也行，三個地方會主動提起：
`/task-next` 在待辦清空時 · `/verify` 在 ad-hoc plan 完成時 · 你說「想加功能…」時關鍵字提示。

> **為什麼要先過 WBS**：直接跳 `/plan` 會讓那一行永遠不存在，
> plan 就被迫兼差當 backlog（這正是「plan 感覺很像 WBS」的成因）。
> WBS = 還有什麼要做（一行）；Plan = 這件事怎麼做（一份檔）。

### 東西壞了

直接說「這個壞了 / 沒反應 / 為什麼會這樣」，會委派 **debug-investigator**。
它的價值是**不讓人跳步**：

```
穩定重現（最常被跳過）→ 二分縮小是哪一層 → 寫下可證偽的假設
   → 寫重現測試（RED）→ 修根因不修症狀 → 驗證 + 記錄排除過的假設
```

無法重現時它會停下來回報，不會瞎猜——「無法重現」本身是情報，不是失敗。
建置/型別錯誤走另一條（`build-error-resolver`，不需調查，直接最小差異修）。

### WBS 太大包時

一個里程碑的任務全部完成 → `/verify` 會問要不要歸檔：

```
wbs.md          只留活躍里程碑 + 「現況」摘要（長度跟「還沒做完的事」掛鉤）
wbs-archive.md  已完成里程碑的完整任務列（含實際耗時，可回顧估準不準）
```

版面（每格一行、依里程碑分節、長內容該搬去哪）的唯一來源是 `.claude/templates/wbs.template.md`。

編號**永不重用**，`/task-add` 會同時掃兩個檔決定新編號。
`/task-status` 顯示「活躍 8 ・已歸檔 34」，`/time-log` 找不到任務時會回查歸檔。

### 想看整體長什麼樣（專案圖解）

`/task-status` 先印一頁現況（進行中、阻塞、下一個、落差），最後一行印出
`file:///…/taskmaster-data/overview/index.html`，瀏覽器打開有兩頁：
**專案地圖**（模組＋燈號＋本次改動＋本次 plan 預計動的模組）與**任務圖**（每份 plan 的部件做了沒、改了哪些檔）。
資料從哪來：

- **骨架掃程式碼**：模組、依賴線、路由數由 `overview-scan.sh` 從程式碼掃出，沒有架構文件、文件不照模板寫也畫得出來；
  架構文件的模組表與程式碼對不上的地方，頁首列成「落差 N 項」
- **進度看 WBS／plan**：燈號來自 WBS 狀態；WBS 沒有模組欄時依 plan 的 `files:` 推斷，`/task-status` 會提議寫回
- **說明按需**：模組的一句白話說明不會自動產生，`/task-status` 問過你才請 `documentation-specialist` 寫，程式改過才標過期
- **同一份資料產生其他出口**：架構文件第 4 節的自動段（`/verify`、`/task-status` 時改寫兩個標記之間）與一頁現況，
  都和畫面讀同一份資料，不會三份各說各話

不用手動重產——寫 wbs／plan／架構文件或程式碼檔時 hook 在背景更新（程式碼檔 30 秒內只重掃一次），畫面每 3 秒自己讀一次（現況分頁的即時資料每 2 秒）。
地圖可拖曳平移、滾輪或右下角按鈕縮放（放大會顯示更多細節，「全圖」或 Esc 回到全貌）、
雙擊模組聚焦；左下角的小地圖可點選或拖曳跳轉，上方可勾「只看本次改動」。
點模組後右側欄有「展開內部」與「參與的資料流」：展開看模組裡的檔案、誰 import 誰、框外碰了哪些模組／資料庫／套件，
資料流清單的每一條都連到架構文件；`Esc` 或麵包屑的「全圖」回到全圖。
兩份產物（`data.js`、`overview.md`）都不進 git。

**網址怎麼來**：`/task-status` 會起一個本機伺服器（`.claude/scripts/overview-serve.sh`，預設只綁 127.0.0.1、
網址帶 token、閒置 30 分鐘自己結束），最後一行是 `http://127.0.0.1:<port>/<token>/index.html`，要整段複製。
網址固定（同一個專案重起也一樣），可加書籤；外洩時跑 `bash .claude/scripts/overview-serve.sh --rotate` 換一個。新起時會自動開瀏覽器；已在跑只印網址。需要 Python 3.7 以上，沒有時退回 `file://` 路徑。
VS Code 的 Simple Browser（Ctrl+Shift+P → `Simple Browser: Show`）貼網址也能看。
建議用 `/task-status` 給的網址；用 Live Server 開也不會閃了（模板已在 `.vscode/settings.json` 讓它忽略地圖資料夾）。VS Code 工作區根若不是專案根（multi-root、開上一層資料夾），glob 對不到，Live Server 仍會閃。

**在 SSH 遠端機器上開發時**：伺服器跑在遠端，本機瀏覽器要經 port 轉發才連得到。
用 VS Code Remote 開的終端機跑 `/task-status`，port 會自動轉發、瀏覽器在本機打開；
沒有桌面的機器上 `/task-status` 會多印一行 `ssh -L <port>:127.0.0.1:<port> <你的主機>`，在自己電腦另開終端機執行後貼上網址。

不想每次轉發，可以在遠端機器開**內網模式**（每台機器做一次，所有專案共用；沒設定的機器不受影響）：

```bash
mkdir -p ~/.config/taskmaster && echo <遠端機器的內網 IP> > ~/.config/taskmaster/overview-host
bash .claude/scripts/overview-serve.sh --stop   # 正在跑的要先關，下次 /task-status 才會套用
```

之後 `/task-status` 直接印 `http://<內網 IP>:<port>/…`，點了就能開。防火牆擋住時要自己放行 port（從 8765 起，每個同時開的專案多用一個）。
開啟後，內網裡**拿到完整網址的人**都看得到地圖，而且是沒加密的 HTTP；關閉就刪掉那個檔再 `--stop`。

關閉伺服器：`bash .claude/scripts/overview-serve.sh --stop`。

舊專案用 `gd` 更新後，下一次開 session 就會自動產生第一份。
產生器與資料格式見 `.claude/scripts/overview.sh` 檔頭（唯一來源）。

### Ad-hoc 路徑（沒跑 /task-next，直接叫我改東西）

這條路以前是斷的——沒人判級、也不會產計畫。現在由 hook 保證：

```
你：「幫我改掉 X」
   ▼
我開始寫程式碼檔
   ▼
PreToolUse 閘門攔截（.current-task-mode 不存在）
   ▼
我判級 + 用一句話宣告理由 + 寫入模式檔
   ▼
你可以當場一句話否決（「這要 standard」）
   ▼
依該模式繼續
```

**閘門只攔程式碼檔**（`.ts/.py/.go/.sh/.sql/…`）。
`.md`、`.json`、`docs/`、`.claude/**`、依賴與建置產物一律放行。
純問答、檢視、研究不觸發。

---

## Phase 2：收尾與交付

```bash
/verify pre-pr      # 完整檢查 + 安全掃描
/code-review        # 需要時單獨跑審查（Claude Code 內建）
/pr                 # 開 PR：分析完整 commit 歷史 + 測試計畫，可選先跑把關鏈
/deploy             # 部署（強制先過 security 閘門）
/time-log           # 開發時間報表
/save-session       # 儲存 session 狀態
```

## 定期維護（不綁任務循環）

```bash
/deps               # 依賴維護：分批升級，每批測試後才 commit
/adr                # 記錄技術決策（為什麼選 A 不選 B）
/refactor-clean     # 死碼清理
/template-check     # 模板合規
```

`/deps` 建議每月或每個里程碑結束時跑，**不要在功能開發到一半跑**——
會混淆「是我改壞的還是升級弄壞的」。

---

## 什麼時候誰會自己跳出來

### Hooks（機器執行）

| 時機 | Hook | 做什麼 |
|---|---|---|
| Session 開始 | `session-start.sh` | **注入 `using-taskmaster`（強制委派指令）**、時間歸檔、模板偵測、log 輪替、jq 健檢、專案圖解沒產過就在背景補產 |
| 你送出訊息 | `user-prompt-submit.sh` | 依關鍵字路由：任務模式、**該委派哪個 agent（含 `subagent_type`）**、該載入哪個 skill |
| 我要寫檔/跑 Bash | `pre-tool-use.sh` | **任務模式閘門**、**坑閘門**、模式檔 TTL 過期清除、裸 `cd` 攔截、**刪除範圍**（專案外要問，見下方「刪除要不要問」） |
| Agent 完成 | `post-agent-report.sh` | 把 pending handoff 注入對話，提示接下一棒；**非同步啟動的 agent 記下報告期望，交由延後稽核** |
| 寫檔後 | `post-write.sh` | 記錄 WBS 變更歷史；**文件影響偵測**（改到 API／schema／對外介面時記進 `.doc-impact` 並提醒一次）；寫 wbs／plan／架構文件或程式碼檔時在背景重產專案圖解（程式碼檔節流 30 秒） |
| Context 將壓縮 | `pre-compact.sh` | 自動快照 |
| 我在等你回應／長回合做完 | `attention-notify.sh` | 權限確認 →「需要你確認」；AskUserQuestion 約 6 秒沒回答、MCP 要輸入 →「有問題要你回答」；回合 ≥ 30 秒做完 →「做完了」。回 OSC 777 給 terminal，本機的 Claude Attention 擴充套件轉成系統通知；要不要把視窗拉到最上層由擴充套件決定（設定見下方「需要你時的通知」） |

### 閘門的逃生門

| 方式 | 效果 |
|---|---|
| `/suggest-mode off` | 關閉閘門與所有建議注入 |
| `TASKMODE_GATE=off` | 環境變數，單次或整段 session 關閉 |
| `TASKMODE_TTL_HOURS=N` | 調整模式檔過期時間（預設 8h） |
| `PITFALL_GATE=off` | 只關坑閘門，保留任務模式閘門 |
| `DOC_SYNC_GATE=off` | 只關文件影響偵測與 `/verify` 的文件關卡 |
| `REPORT_AUDIT=off` | 只關 agent 報告稽核 |
| `PR_GATE=off` | 關掉「critical 沒通過 `/verify` 就擋開 PR／MR」與推送提醒 |
| `TEMPLATE_UPDATE_CHECK=off` | 關掉「模板有新版」的提醒與背景檢查（每天最多一次，只連 GitHub 讀版本） |
| `RM_STATE_GATE=project`／`off` | 放寬或關掉刪除確認，見下方「刪除要不要問」 |
| `ATTENTION_NOTIFY=off` | 關掉「需要你時的通知」（放使用者層 `~/.claude/settings.json` 的 `env`，見下方小節） |

### 刪除要不要問

由環境變數 `RM_STATE_GATE` 決定，管 Bash 的 `rm`、`find … -delete` 與 PowerShell 的 `Remove-Item`：

| 值 | 專案內 | 專案外、`.git`、別的 worktree、看不懂 | 遞迴刪根目錄／家目錄／整個磁碟 |
|---|---|---|---|
| `strict`（預設，沒設定就是它） | `rm` 一律問（hook 狀態檔與 scratchpad 暫存區除外）；`find -delete`、`Remove-Item` 不問 | 問 | 拒絕 |
| `project` | hook 不問，交給 Claude Code 原本的流程 | 問 | 拒絕 |
| `off` | 都不管 | 都不管 | 只剩 `settings.json` 的四條規則 |

`project` 是給固定用 **auto mode** 的人：專案內刪什麼由 auto mode 的審查模型判斷，它可能判斷錯，
所以未 commit 的檔與 `.env` 沒有固定規則保護。一般模式下專案內的 `rm` 仍會照常詢問。

**切換**（由使用者自己改，改完重開 session）：在設定檔最外層加 `"env": { "RM_STATE_GATE": "project" }`。

| 放哪裡 | 影響 |
|---|---|
| `.claude/settings.local.json` | 只有這個專案、這台電腦；`gd` 不會動它 |
| 模板 repo 的 `.claude/settings.json` | 推上 GitHub 的 `main` 之後，用 `gd` 建立或更新的專案都帶著走 |

不建議改在一般專案的 `.claude/settings.json`：之後 `gd` 更新時會保留你那份，模板新增的 hook 接線就不會自動加進去，要自己比對。想退回就刪掉那一行。
每次詢問的原因記在 `.claude/logs/hooks.log`（搜尋 `delete gate`），可以拿來判斷該不該換檔位。

### 坑閘門：同一個坑不踩第二次

`.claude/context/learned/` 的每份紀錄都有 `files:` glob。要寫入命中的檔案時，
`pre-tool-use.sh` **擋一次**並把 `symptom` / `root-cause` / `guard` 貼進對話，
讀完重試同一次編輯即通過（同一檔案一個 session 只擋一次）。

```
debug-investigator 找到根因
   ▼
必須寫一筆 learned/<slug>.md（frontmatter 四欄不能空）
   ▼
下次任何人（或 agent）要改 files: 命中的檔案
   ▼
PreToolUse 擋下 → 貼出教訓 → 重試通過
```

`files:` 寫錯或留空 = 這份紀錄永遠不會被觸發，等於沒寫。
坑修掉了就改掉／刪掉那份檔案，不要用 `PITFALL_GATE=off` 繞過——
留著過期紀錄比沒紀錄更糟，大家會學會忽略它。

> 為什麼是「擋一次」而不是「溫和提示」：PreToolUse 事件**不支援**
> `additionalContext`（只認 `permissionDecision` / `permissionDecisionReason`），
> 非阻斷式提醒在這個 hook 點無法送達。這是 Claude Code 的機制邊界。

> TTL 存在的理由：`/verify` 完成任務時應清除模式檔，但那是靠自律的。
> TTL 是機器保證——就算沒清，逾時也會自動失效並重新要求判級。

### 報告稽核：非同步 agent 的延後檢查

`post-agent-report.sh` 原本在 PostToolUse 當下就 `find` 報告檔，但 Agent tool 常是
**非同步啟動**（`tool_response` 帶 `"status":"async_launched"`），那一刻 agent 根本還沒動工
→ 真有寫報告也被記成 WARN。而且只寫 log 不注入，等於沒有牙齒。

現在改成：

```
非同步啟動 → 只記下「報告期望」到 taskmaster-data/.report-expectations.jsonl
   ▼
後續對話邊界（UserPromptSubmit 或下一個 agent 完成）
   ▼
lib/check-report-expectations.sh 重新檢查
   ├─ 寬限期內（<120s）→ 安靜，不吵
   ├─ 報告已寫（-newermt 比對啟動時間，舊報告不算）→ 清除期望，log 記 OK
   ├─ 缺報告 → **經 additionalContext 注入**要求補寫（同一筆只吵一次）
   └─ 逾 30 分鐘 → 放棄追蹤，log 記 WARN
```

同步完成的 agent 仍走當下稽核（原行為）。

| 參數 | 預設 | 作用 |
|---|---|---|
| `REPORT_GRACE_SECONDS` | 120 | 幾秒內不檢查，避免 agent 還在跑就催 |
| `REPORT_DEADLINE_SECONDS` | 1800 | 超過就放棄追蹤 |
| `REPORT_AUDIT=off` | — | 完全關閉稽核 |

> `AREA` 對應表（agent → `context/<area>/`）必須與各 agent 檔的「寫入報告到」路徑一致。
> 改 agent 報告落點時要同步 `post-agent-report.sh`，否則稽核永遠找不到報告。

### 文件同步關卡：程式寫了、文件沒跟上

這是新需求與客戶 CR 最常見的失敗，而原因是結構性的——`documentation-specialist`
在任務完成路徑上**原本沒有位置**。`/verify` 只驗建置/型別/lint/測試，從不問文件。

```
你改到 src/api/reconcile/route.ts
   ▼
post-write.sh 認出這是「文件描述的對象」
   ├─ 記進 taskmaster-data/.doc-impact（去重累積）
   └─ 本任務第一次命中 → additionalContext 提醒一次（之後安靜）
   ▼
繼續實作（不要停下來處理文件）
   ▼
/verify 通過，準備標 WBS ✅
   ▼
讀 .doc-impact → 非空則**必須**問一題：
   ├─ 委派 documentation-specialist 同步（把整份清單放進 prompt）
   ├─ 我已經自己更新過了
   └─ 這次不需要（記錄原因）
   ▼
處理完才清除 .doc-impact 並標 ✅
```

**哪些檔案算「文件描述的對象」**：`*/api/*`、`*/routes/*`、`*/controllers/*`、
`*/handlers/*`、`*openapi*`、`*.proto`、`*.graphql`、`*schema*`、`*/migrations/*`、
`*/models/*`、`*/entities/*`、`*/dto/*`、`*/index.ts`、`*.d.ts`、`*/cli/*`、`.env.example`。

**排除**：`.claude/**`、`docs/**`（改文件本身不算文件債）、測試檔（`*test*`／`*spec*`／
`__tests__`／`fixtures`）、依賴與建置產物。

> 為什麼提醒只發一次：每改一個 API 檔就吵一次會被無視。真正的關卡在 `/verify`，
> 那裡才是「不處理就不能標完成」的地方。

### worktree 平行開發：狀態隔離邊界

官方文件明確寫著：**hook 路徑不會跟著 worktree 走**——`${CLAUDE_PROJECT_DIR}` 留在
session 啟動處，hook input JSON 的 `cwd` 才是 worktree 根。所以 hook 必須自己決定
每份狀態該讀哪個 root，由 `.claude/hooks/lib/resolve-roots.sh` 統一解析。

```
主 checkout                          worktree（.claude/worktrees/<name>/）
──────────────────────────────       ──────────────────────────────
context/learned/    坑（共享知識）      .current-task
context/decisions/  ADR                .current-task-mode
context/<area>/     agent 報告          .doc-impact ＋ .doc-impact-notified
coordination/       agent 交接          .pitfall-seen
.suggest-mode       專案級設定          .report-expectations.jsonl
logs/ ＋ timelog    集中一處才查得到
```

`wbs.md` 與 `plans/` **不在上表**——它們是 git 追蹤的檔案，worktree 自然帶一份、
改動由 git 合併。這也是 `.gitignore` 必須讓它們進版控的原因：沒進版控的話
worktree 裡連 plan 都沒有，agent 不知道要實作什麼。

`resolve-roots.sh` 的關鍵是**往上走找 `.git`**——官方說 `cwd` 會隨 Claude 跑 `cd`
移動，所以它可能是 worktree 的深層子目錄。linked worktree 的 `.git` 是**檔案**
（主 checkout 是目錄），這就是判準。

> **踩過的坑**：worktree 住在 `.claude/worktrees/` 底下，所以 worktree 裡每個檔案的
> 絕對路徑都含 `/.claude/`。閘門原本用 `*/.claude/*` 放行（避免自鎖），結果把整個
> worktree 的檔案都放行了——任務模式閘門與坑閘門在 worktree 裡全部失效。
> 修法：排除判斷先相對化到當前 checkout root，樣式錨定開頭。由測試案例抓出。

完整程序（建立、派工、合併順序、清理判準）見 `worktree-orchestration` skill。
入口有兩個：`/task-next` 的平行選項（WBS 驅動）與 `/worktree`（臨時隔離）。

### 需要你時的通知

Claude 要你按權限確認、問你問題、或做完一輪長任務時，`attention-notify.sh` 回一段 OSC 777 給
Claude Code，Claude Code 寫進自己的 terminal，再由你本機 VS Code 裡的 Claude Attention 擴充套件
轉成系統通知，並可選擇把發出通知的 VS Code 視窗拉到最上層（只有 Windows）。
這一節是設定步驟的唯一來源；hook 的行為細節見 `.claude/hooks/README.md`，擴充套件細節見
模板 repo 的 `tools/vscode-claude-attention/README.md`。

> **風險：你在打字時視窗突然跳上來，你按下的 `Enter` 可能直接核准權限確認畫面的預設選項。**
> 不放心就把 `claudeAttention.raiseWindow.events` 拿掉 `permission`，或把 `claudeAttention.raiseWindow.enabled` 設成 `false`。

三種通知的本文：

| 本文 | 時機 |
|---|---|
| `需要你確認` | 權限確認 |
| `有問題要你回答` | AskUserQuestion 約 6 秒沒回答、MCP 要你輸入 |
| `做完了` | 回合至少 30 秒才結束（門檻見下方 `ATTENTION_NOTIFY_MIN_SEC`） |

如果 Claude Code 開著 auto mode（畫面下方 `auto mode on`），指令會自動核准、不會出現權限確認，自然不會有「需要你確認」通知；另外兩種照常。

**需要**：Claude Code v2.1.141 以上（`terminalSequence` 從這版開始）。

**1. 裝擴充套件**：vsix 在**模板 repo** 的 `tools/vscode-claude-attention/vscode-claude-attention-0.1.0.vsix`；
用 `gd` 建立或更新的專案都**不會**帶這個檔，要從模板 repo（clone 或取得那個檔）拿。
擴充套件**每台電腦裝一次**、所有專案共用；通知要送出的 hook 端隨 `gd` 已經裝在專案裡，不用另外裝。
裝在**本機**（Windows 那端）的 VS Code，Remote-SSH 視窗也一樣。做法（2026-12-09 實測）：
在 Remote-SSH 視窗的檔案總管對 VM 上的 `.vsix` 按右鍵，選 `Install Extension VSIX`，就會裝到
「LOCAL - INSTALLED」，不用先下載到 Windows。本機視窗則用擴充套件面板的 `Install from VSIX...`。
**裝了要移除 `tangentyh.vscode-terminal-osc-notifier-enhanced`**，否則同一件事會跳兩則 toast。

**2. 拉視窗設定**：放**本機 VS Code 的使用者設定**（Windows 那端，不是 VM 的設定、也不是專案 `.env`）：

| 設定 | 預設 | 效果 |
|---|---|---|
| `claudeAttention.raiseWindow.enabled` | `true` | `false` 就不拉視窗，只發 toast |
| `claudeAttention.raiseWindow.events` | `["permission","question","done"]` | 哪些事件要拉：`permission`＝需要你確認、`question`＝有問題要你回答、`done`＝做完了 |

```json
{
  "claudeAttention.raiseWindow.enabled": true,
  "claudeAttention.raiseWindow.events": ["question", "done"]
}
```

toast 本身的設定（`claudeAttention.skipWhenActive`、`sound`、`timeout` 等）沿用原版，見擴充套件 README。
建議開 `claudeAttention.skipWhenActive`：你正在看那個 terminal 時不跳。

**3. hook 端不用設定就生效**。要關掉或改門檻，放**使用者層 `~/.claude/settings.json` 的 `env`**：

```json
{
  "env": {
    "ATTENTION_NOTIFY": "off",
    "ATTENTION_NOTIFY_MIN_SEC": "60"
  }
}
```

| 變數 | 預設 | 效果 |
|---|---|---|
| `ATTENTION_NOTIFY` | （開） | `off` 關掉全部通知 |
| `ATTENTION_NOTIFY_MIN_SEC` | `30` | 回合至少幾秒才發「做完了」；`0` 表示每輪都發；不是純數字就用 30 |

- 「使用者層」指**跑 Claude Code 的那台機器**：Remote-SSH 時是 VM 上的 `~/.claude/settings.json`；
  在 Windows 本機跑時是 `%USERPROFILE%\.claude\settings.json`
- **不是專案的 `.env` 檔**：hook 不讀 `.env`。Claude Code 只把 settings 的 `env` 傳進 hook
- 放使用者層而不是專案 `.claude/settings.json`：通知是個人偏好，專案設定會進版控、影響全隊

**4. 別跟內建通知同時開**：Claude Code 內建通知（`/config` 的 `preferredNotifChannel`）也開著的話，
同一件事會收到兩則。擇一：關掉內建，或設 `ATTENTION_NOTIFY=off`。

**不會通知的情況**：subagent 做完、Claude 閒置等輸入（`idle_prompt`，跟「做完了」是同一件事）、
短於門檻的回合、6 秒內就回答的 AskUserQuestion。

### Skills（按需載入）

| 情境 | Skill |
|---|---|
| （每個 session 自動注入，不需想起來） | `using-taskmaster` — 強制委派 + 動工前先讀坑 |
| 寫前端頁面/元件、開 Pencil 設計稿 | `ui-style-compliance` |
| 跑 npm/pnpm/bun、動 package.json | `node-package-manager` |
| Python 套件/環境操作 | `python-uv` |
| 寫測試、決定覆蓋率門檻 | `testing-standards` |
| 建立或更新 plan 檔 | `plan-format` |
| 執行多階段 plan（standard/critical） | `subagent-execution` — 逐階段派 implementer + 帳本 |
| worktree 平行開發、狀態隔離邊界 | `worktree-orchestration` |
| 里程碑收尾、開 PR 前、問「還符合需求嗎」 | `spec-convergence` |
| 產專案文件 | `project-docs` |
| 關係圖重疊、要放簡報或 PDF | `doc-diagrams` |
| E2E 測試 | `e2e-testing` |
| DB schema 變更 | `database-migrations` / `postgres-patterns` |
| 開發 AI 應用 | `cost-aware-llm-pipeline` |
| 串接外部服務 | `mcp-builder` |
| 深度調查 | `deep-research` |

### Agent 鏈（依任務類型）

**路由表的唯一來源是 `using-taskmaster` skill（勿在此重述）。** 它由 `session-start.sh`
每個 session 全文注入，所以一定在主模型的 context 裡；本檔沒有這個待遇，抄一份只會漂開
——這裡原本那份就漂到「修 bug（建置/型別錯誤）」與「建置/型別錯誤」變成兩列同一件事。
`quick` 只派粗體那一棒、拒派要先宣告理由、Red Flags 反合理化表，也都在該 skill 裡。

鏈怎麼推進見 `using-taskmaster` skill；哪些 agent 會建 handoff 見 `.claude/coordination/README.md`；平行的判準見 `worktree-orchestration` skill。

---

## 指令速查

### 核心循環

| 指令 | 用途 |
| :--- | :--- |
| `/task-init` | 專案初始化（選情境 → 產文件 → 生 WBS） |
| `/docs-init` | 文件產出（`--demo` / `--mvp` / `--full`） |
| `/task-next` | 取下一個任務（含任務模式選擇、平行任務偵測；待辦清空時提議 `/task-add`） |
| `/task-add` | 把新功能追加進 WBS（自動拆解、接編號、算依賴） |
| `/task-status` | 專案進度總覽（含 plan 階段進度） |
| `/plan [wbs-id]` | 規劃 → 寫入 `plans/<id>-<slug>.md` |
| `/tdd [mode]` | TDD 推進，自動載入 plan 按階段執行 |
| `/build-fix` | 修復建置/型別錯誤 |
| `/code-review` | 程式碼審查 |
| `/e2e` | E2E 測試 |
| `/verify [profile]` | 驗證（`quick`/`full`/`pre-commit`/`pre-pr`） |
| `/pr` | 建立 Pull Request（含把關與測試計畫） |
| `/deploy` | 部署（先過安全閘門） |
| `/deps` | 依賴維護（分批升級 + 每批測試） |
| `/adr` | 記錄技術決策與被否決的方案 |

### 環境設定

| 指令 | 用途 |
| :--- | :--- |
| `/ui-style` | 選擇/切換 UI 設計風格（單一或混搭） |
| `/ui-site` | 網站雛形（IA 文檔 + 多頁骨架 + tokens） |
| `/ui-page <path>` | 深化單一頁面 |
| `/pm-choose` · `/pm-switch` | Node 套件管理器選擇/切換 |
| `/suggest-mode` | 調整建議密度（也控制閘門開關） |
| `/worktree` | 臨時隔離工作區（開／看／依序合併／清理） |

### 觀測與輔助

| 指令 | 用途 |
| :--- | :--- |
| `/agent-log` | 查看 subagent 軌跡、報告、handoff |
| `/check-quality` | 專案品質評估 + agent 路由 |
| `/template-check` | VibeCoding 模板合規檢查 |
| `/refactor-clean` | 死碼清理 |
| `/time-log` | 開發時間報表 |
| `/learn` | 擷取可重用模式 |
| `/save-session` | 儲存 session 狀態 |

---

## 剩下的已知限制

1. **啟動 agent 的執行者永遠是主模型** —— hook 只能注入 context，無法直接呼叫 Agent 工具。
   這是 Claude Code 的機制邊界。目前用三層把「注入」做到夠強：
   SessionStart 全文注入 `using-taskmaster`（含 Red Flags 反合理化表）、
   `user-prompt-submit.sh` 的關鍵字路由（帶 `subagent_type`）、
   agent 完成後的 pending handoff 注入。
2. **skill 召回不是硬保證** —— 除了常駐注入的 `using-taskmaster`，其餘 13 個 skill
   仍是「要被想起來才載入」。兩層保險：`description` 寫成觸發條件導向、
   `user-prompt-submit.sh` 的關鍵字提示。要再硬一點的話，可以比照任務模式閘門，
   在 `pre-tool-use.sh` 加「寫 `.tsx/.vue/.css` 但未載入 `ui-style-compliance` → deny」，
   機制現成（坑閘門就是照這個模式做的）。
3. **執行型委派是選項不是預設** —— `subagent-execution` 需要 plan 有 ≥2 階段，
   而且由使用者在 `/tdd` 的「選執行方式」決定。沒有 plan 的 ad-hoc 路徑不適用。

### 尚未做的（已規劃）

- **plugin 化發佈** —— 把 `skills/ commands/ agents/ hooks/` 拆成 Claude Code plugin 走
  marketplace，改版號即自動更新（取代手動執行 `gd`）。
  代價：指令會變 `/taskmaster:task-next`；且 plugin 帶不了 `rules/`，需先把 rules 改寫成
  SessionStart 注入的 skill（`using-taskmaster` 已示範這個路徑）。
- **constitution（專案不變量）** —— `rules/` 是模板通用規範，缺「這個專案不可違反的原則」。

## 改動 hook 之後（模板 repo 限定）

專案不帶 `hooks/tests/`（`gd` 不裝），這節只適用於開發模板本身。

```bash
bash .claude/hooks/tests/run-tests.sh --changed <起點>   # 依改動挑節
bash .claude/hooks/tests/run-tests.sh                    # 整套 2177 案例
bash .claude/scripts/check-counts.sh --tests 2177         # 文件計數一致性（數字只能取整套的結果）
```

CI（`.github/workflows/template-ci.yml`）會在 push 與 PR 時自動跑整套與計數檢查，
加上 Windows/Git Bash 的回歸測試、shell 與 PowerShell 語法、`gd` 三平台測試與沙箱實跑。

整套 2427 個案例，全綠才算沒破壞閘門；什麼時候跑整套、什麼時候依改動挑，唯一來源是
`commands/verify.md` 步驟 4。詳見 `.claude/hooks/tests/README.md`。
