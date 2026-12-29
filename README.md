# Claude Code 全面開發配置

> **版本:** v6.1 | **更新:** 2026-12-09 | **平台:** Windows（需 Git Bash）/ Linux / macOS

人類主導的文檔導向智能協作開發平台。

---

## 快速開始

### 前置需求

| 平台 | 必要軟體 |
|---|---|
| Windows | **Git Bash**（Git for Windows 附帶）+ `jq` **1.7.1 以上**（`winget install jqlang.jq`） |
| Linux | `bash` **4 以上**（各發行版內建即符合）+ `jq` **1.7.1 以上**（`apt install jq`） |
| macOS | `bash` **4 以上**（內建是 3.2，需 `brew install bash`）+ `jq` **1.7.1 以上**（`brew install jq`） |

> bash 最低 4：多支 hook 用了關聯陣列與 `mapfile`。macOS 內建 `/bin/bash` 是 3.2，`brew install bash` 後確認 `command -v bash` 解析到新版（Apple Silicon 是 `/opt/homebrew/bin/bash`、Intel 是 `/usr/local/bin/bash`）；`session-start.sh` 偵測到 3.x 會警告。

> jq 最低 1.7.1，`session-start.sh` 版本過舊時會警告。Debian 12、Ubuntu 22.04 以前 apt 只有 1.6，要從 [jq releases](https://github.com/jqlang/jq/releases) 手動下載執行檔放進 PATH；Ubuntu 24.04 起 apt 版本即為 1.7.1。

> `.claude/hooks/*.sh` 與 `statusline.sh` 皆為 bash 腳本。Windows 原生 PowerShell 無法執行，**必須裝 Git Bash**。

> 想在 Claude 需要你（權限確認、問問題、長任務做完）時收到系統通知與把 VS Code 拉到最上層：見 `.claude/guides/WORKFLOW.md`「需要你時的通知」。擴充套件每台電腦裝一次，vsix 在本 repo 的 `tools/vscode-claude-attention/`。

### 開新專案

```bash
# Git Bash / Linux / macOS / WSL
bash scripts/copy-template.sh /path/to/new-project

# Windows PowerShell（只用於複製，hooks 仍需 Git Bash 執行）
powershell -ExecutionPolicy Bypass -File scripts\copy-template.ps1 D:\projects\my-app
```

複製腳本會自動排除 `settings.local.json`、`taskmaster-data/`、`logs/`、`sessions/`、
`context/`、`coordination/`、`workshop/`、根目錄 `scripts/`（模板自己的維護腳本）、根目錄 `tools/`（VS Code 擴充套件，每台電腦裝一次）與本 repo 的
`CLAUDE.md`——手動 `cp -r` 會把這些專案專屬資料一起帶走，造成新專案被舊資料污染。

```bash
cd /path/to/new-project

# 1. 複製對應平台的 MCP 範本並填入 API keys
cp .mcp.json.windows.example .mcp.json  # Windows
cp .mcp.json.linux.example .mcp.json    # Linux / macOS

# 2. 啟動 Claude Code
claude

# 3. 初始化（先選開發情境 demo / mvp / full → 產文件 → 生 WBS）
/task-init

# 4. 開發循環
/task-next → /plan → /tdd → /verify
```

### 更新既有專案

模板改版後，用 `update-template` 把最新資產同步過去——**只更新模板擁有的檔案，
完全不碰該專案的 WBS、plan、時間紀錄、session 與問答歷史**。

```bash
bash scripts/update-template.sh /path/to/project --dry-run   # 先預覽
bash scripts/update-template.sh /path/to/project             # 實跑（自動備份到 .claude-backups/）
```

| 分類 | 涵蓋 | 行為 |
|---|---|---|
| SYNC | `agents/ commands/ rules/ skills/ hooks/ guides/ templates/ ui/ scripts/` | 覆寫（加 `--prune` 才刪除多出來的舊檔） |
| MERGE | `context/ coordination/` | 只補骨架，**永不刪除**既有報告與交接 |
| PRESERVE | `taskmaster-data/ sessions/ logs/ qa-history/ settings.local.json` + 專案自己的 `CLAUDE.md`、根目錄 `scripts/`、`.mcp.json.*.example` | 完全不碰 |

上表 SYNC 的 `scripts/` 是 `.claude/scripts/`。根目錄 `scripts/` 與 `.mcp.json.*.example` **不同步也不刪**——
舊版同步過去的 `scripts/update-template.*`、`copy-template.*`、`check-counts.sh` 與 mcp 範例若用不到，手動刪掉即可。

可選參數：`--prune`（清掉目標多出來的模板舊檔）、`--claude-only`（只更新 `.claude/`）、
`--no-backup`。PowerShell 版本為 `scripts\update-template.ps1 -Destination <path> -DryRun`。

> **更新後記得跑一次 `/task-status`**——若該專案的 `wbs.md` 還是舊版面（沒有「現況」區），
> 它會提議轉換成新版面，長內容搬到該去的檔案（一次性遷移，不丟資料）。

> **更新後要重開 Claude Code session**，新的 hook 接線才會生效。`.claude/settings.json` 會被覆寫，
> 專案自己的設定請放 `settings.local.json`（覆寫前的版本在 `.claude-backups/`）。
> VS Code 擴充套件不隨 update 走，每台電腦從本 repo 的 `tools/vscode-claude-attention/` 裝一次，
> 步驟見 `.claude/guides/WORKFLOW.md`「需要你時的通知」。

---

## 目錄結構

```
claude_v2026/
├── CLAUDE.md                         # 模板本身的開發須知（不複製到新專案）
├── .mcp.json.windows.example         # MCP 範本（Windows）
├── .mcp.json.linux.example           # MCP 範本（Linux / macOS）
├── scripts/                          # copy-template / update-template（.sh + .ps1）、sync-ui-sources（不帶到專案）
├── tools/                            # VS Code 擴充套件 Claude Attention（通知＋拉視窗，vsix 進版控，每台電腦裝一次，不帶到專案）
└── .claude/
    ├── README.md                     # 配置目錄詳細說明
    ├── settings.json                 # 主設定（權限、StatusLine、Hooks）
    ├── statusline.sh                 # StatusLine 腳本
    │
    ├── rules/        ( 6 個)         # 自動載入規則（每次對話注入）
    ├── agents/       (14 個)         # 專業 Agent 定義
    ├── commands/     (29 個)         # Slash Commands
    ├── skills/       (31 個)         # 按需載入（不佔常駐 context）
    ├── hooks/                        # Hook 腳本 + lib/ + 2123 案例回歸測試
    ├── scripts/                      # context-gc.sh（報告輪替）、check-counts.sh（文件計數一致性）、overview.sh（專案圖解）
    ├── ui/           (104 種風格)     # 設計系統 DESIGN.md（/ui-style 選用）
    │
    ├── guides/                       # 參考文件（不自動載入）
    │   ├── WORKFLOW.md               # 開發流程指南
    │   ├── MECHANISMS.md             # 各套機制權威對照
    │   ├── MODELS.md                 # 模型選擇策略
    │   ├── MCP_CONFIGS.md            # MCP Server 推薦清單
    │   ├── PAUSE_RESUME_GUIDE.md     # 暫停/恢復 SOP
    │   └── STATUSLINE_GUIDE.md       # StatusLine 客製化手冊
    │
    ├── context/                      # Agent 跨 session 報告
    │   ├── decisions/                # ADR（architect 自動產出 + /adr）
    │   └── learned/                  # 踩過的坑、可重用 pattern（長期累積）
    ├── coordination/                 # Agent 間工作交接（handoff）
    ├── taskmaster-data/              # WBS、plans/、時間日誌、overview/（專案圖解產物，不進 git）
    ├── sessions/                     # /save-session 儲存
    ├── qa-history/                   # 問答紀錄
    ├── logs/                         # Hook 執行 log
    ├── templates/                    # 初始化與 WBS 版面範本（/task-init、WBS 相關指令讀）、overview/（圖解畫面原檔）
    ├── tests/skill-compliance/       # 壓力測試：模型會不會照 skill 做
```

---

## 開發流程

```
/task-init                                          ← 第一題：demo / mvp / full
    │
    ├─ demo  → /docs-init --demo  → docs/00_brief.md
    ├─ mvp   → /docs-init --mvp   → ＋ docs/prd.md、docs/architecture.md
    └─ full  → /docs-init --full  → 同 mvp（碰認證／金流／個資時加威脅模型；可選 runbook）
         ↓
   WBS（從文件反推，避免發散）
         ↓
/task-next  ──→  判定任務模式  ──→  （觸及架構決策才）architect → ADR
     │            quick / standard / critical
     ↓
  quick     → 直接寫 → /verify quick
  standard  → /plan → /tdd → /verify
  critical  → /plan → /tdd（每階段加安全審查）→ /verify pre-pr
     ↓
/verify  →  標 WBS ✅ + plan 歸檔  →  /pr  →  /deploy
```

**任務分級（quick / standard / critical）由 hook 強制**，不靠自律：`pre-tool-use.sh`
在你要寫程式碼檔時檢查 `.current-task-mode`，未判級直接擋下。逃生門為
`/suggest-mode off` 或環境變數 `TASKMODE_GATE=off`。規範見 `.claude/rules/task-mode.md`。

**Plan 持久化**：`/plan` 寫入 `taskmaster-data/plans/`、`/tdd` 按階段接續、
`/verify` PASS 後標 WBS ✅ 並歸檔至 `plans/archive/`。WBS（What）與 Plan（How）
職責分工與雙向連結見 `plan-format` skill。

**Agent 交接鏈**：11 個 agent 完成後會寫報告到 `context/<area>/` 並對需要後續處理者
建立 handoff，`post-agent-report.sh` 掃到 pending 交接即注入提示。接力見 `using-taskmaster` skill，
誰會建 handoff 見 `.claude/coordination/README.md`。

**專案圖解**：用瀏覽器看整個專案的兩張圖——**專案地圖**（模組＋燈號＋本次改動＋本次 plan 預計動的模組）
與**任務圖**（每份 plan 的部件做了沒）。骨架掃程式碼（沒有架構文件、文件不照模板寫也畫得出來，對不上的列成落差）、
進度看 WBS／plan、模組說明按需請 `documentation-specialist` 寫；架構文件第 4 節的自動段與 `/task-status` 的一頁現況
由同一份資料產生。網址由 `/task-status` 最後一行印出
（或 `bash .claude/scripts/overview.sh --print-path`）。不用手動重產：寫 wbs／plan／架構文件或程式碼檔時
hook 在背景更新，畫面每 3 秒自己重讀（現況分頁的即時資料每 2 秒）。地圖可拖曳平移、縮放（放大會顯示更多細節）、
雙擊模組聚焦，左下角有小地圖可跳轉；點模組可展開看內部檔案與 import，右側欄列出它參與的資料流；
產物在 `taskmaster-data/overview/`，不進 git。網址是 `/task-status` 起的本機伺服器（`overview-serve.sh`，只綁 127.0.0.1、網址帶 token、閒置 30 分鐘自動結束；需要 Python 3.7 以上，沒有就退回 `file://`）。網址固定、可加書籤；外洩時跑 `bash .claude/scripts/overview-serve.sh --rotate` 換一個。SSH 遠端開發在自己電腦用 `ssh -L <port>:127.0.0.1:<port> <主機>` 轉發 port 後貼上網址（VS Code Remote 會自動轉發）。用 Live Server 開也不會閃（`copy-template`／`update-template` 會在目標的 `.vscode/settings.json` 讓它忽略地圖資料夾；工作區根不是專案根時 glob 對不到，仍會閃）。
關閉用環境變數 `OVERVIEW=off`。使用方式見 `.claude/guides/WORKFLOW.md`「想看整體長什麼樣」，
產生器與設定見 `.claude/scripts/overview.sh` 檔頭。

### 指令速查（29 個）

| 階段 | 指令 | 用途 |
| :--- | :--- | :--- |
| 專案級 | `/task-init` | 初始化（選情境 → 產文件 → 生 WBS） |
| | `/docs-init` | 規格文件產出（`--demo` / `--mvp` / `--full`） |
| | `/task-next` | 取下一個任務（判定模式、可選平行 worktree） |
| | `/task-add` | 追加新功能到既有 WBS（自動拆解、接編號、算依賴） |
| | `/task-status` | 查看進度（含 plan 連結與里程碑歸檔） |
| | `/time-log` | 開發時間報表 |
| 功能級 | `/plan` | 規劃實作步驟並持久化 |
| | `/tdd` | Red-Green-Refactor（自動載入當前 plan） |
| | `/build-fix` | 修復建置/型別錯誤 |
| 品質級 | `/verify` | 全面驗證（quick / full / pre-pr） |
| | `/e2e` | Playwright E2E 測試 |
| | `/check-quality` | 品質評估 + Agent 路由推薦 |
| | `/refactor-clean` | 死碼清理（分批移除、每批測試） |
| 交付級 | `/pr` | 建立 PR（分析完整 commit 歷史 + 測試計畫） |
| | `/deploy` | 部署（先安全把關再委派 deployment-expert） |
| | `/deps` | 依賴維護（依風險分批升級） |
| UI 前端 | `/ui-style` | 選擇/切換 UI 風格（104 種設計系統） |
| | `/ui-site` | 網站雛形產生器（Q&A → IA 文檔 + 多頁骨架 + tokens） |
| | `/ui-page <path>` | 單頁深化（讀 IA、Q&A 補細節、委派 ui-builder） |
| 環境設定 | `/pm-choose` | 選擇 Node.js 套件管理器（bun / pnpm / npm） |
| | `/pm-switch` | 切換已設定的 PM（附遷移指引） |
| 知識沉澱 | `/adr` | 記錄技術決策（為什麼選 A 不選 B） |
| | `/learn` | 擷取可重用 pattern（存成 skill 或 learned 筆記） |
| | `/save-session` | 儲存 session 狀態供下次恢復 |
| 輔助 | `/hub-delegate` | 手動委派單一 Agent |
| | `/agent-log` | 查看 subagent 活動軌跡與交接決策 |
| | `/suggest-mode` | 調整建議/注入密度（off / low / medium / high） |
| | `/template-check` | 檢查專案文件是否符合 project-docs 範本 |

> 程式碼審查用 **Claude Code 內建的 `/code-review`**（支援 `ultra` 多 agent 雲端審查、
> `--fix`、`--comment`、指定 PR/分支）。本模板不自建，舊有的 `/review-code` 已刪除。

---

## Agent（14 個）

| Agent | Model | 用途 |
| :--- | :--- | :--- |
| planner | opus | 功能規劃、階段拆解、持久化 plan |
| architect | opus | 架構設計、技術選型 → **自動產 ADR** |
| security-infrastructure-auditor | opus | OWASP Top 10、秘密偵測、依賴與基礎設施安全 |
| debug-investigator | opus | 執行期 bug 根因調查（先重現再定因） |
| code-quality-specialist | sonnet | 程式碼品質與安全審查 |
| test-automation-engineer | opus | 實作後測試補強 |
| e2e-validation-specialist | sonnet | Playwright 端到端驗證 |
| refactor-cleaner | sonnet | 死碼清理與合併 |
| conflict-resolver | opus | git 合併衝突自動解（設計決策才交人） |
| deployment-expert | opus | 部署、CI/CD、IaC、上線監控 |
| ui-builder | opus | 前端 UI 產出（嚴格遵循 DESIGN.md） |
| build-error-resolver | opus | 建置/型別錯誤最小差異修復 |
| documentation-specialist | sonnet | 程式碼改動後同步 README、架構文件、runbook |
| skill-curator | opus | Skill 擴充維護、UI 素材庫盤點與新增 |

通用任務退回 Claude Code **內建的 `general-purpose`**——本模板不自訂它，同名會 shadow
掉內建版，換來的是更小的工具集。

---

## Rules（6 個，自動載入）

每次對話自動注入。從 15 條瘦身至 5 條（v5.3 砍到 6、v5.5 把重複 `pr.md` 與
`coding-style.md` 的 `git-workflow` 整檔拆掉），2026-09-09 以「只留與模型預設行為不同的
約束」重寫 `git-workflow` 補回一條——常駐規則的成本是**注意力稀釋**，
「只在特定情境才該生效」的規則被淹沒後反而失效，因此改搬成按需載入的 skill。

| 規則 | 強制內容 |
| :--- | :--- |
| **task-mode** | 任務分級 quick / standard / critical，由 `pre-tool-use.sh` 硬性強制 |
| **git-workflow** | 先開分支再寫程式、多 session ref 驗證、destructive 前打 backup tag（由 `lib/git-backup-gate.sh` 強制） |
| **agent-orchestration** | general-purpose 退路、依模式委派、反模式、平行的底線（路由與接力在 `using-taskmaster` skill） |
| **coding-style** | 克制原則、**註解預設不寫**、先研究再實作、不可變性、依職責拆檔（800 行只是警訊）、commit 格式 |
| **interactive-qa** | `AskUserQuestion` 一次一題、問答歷史落檔 |
| **security** | commit 前安全檢查清單、秘密管理、事件回應 |

### 從 rules 移出的去向

| 原 rule | 現在在哪 |
| :--- | :--- |
| testing | `testing-standards` skill |
| plan-persistence | `plan-format` skill |
| ui-design + pencil-design-location | `ui-style-compliance` skill |
| package-manager | `node-package-manager` skill |
| development-workflow | `python-uv` + `node-package-manager` skill + task-mode |
| bash-cwd | `pre-tool-use.sh` 硬擋裸 `cd` + coding-style 一句話 |
| patterns / performance | 併入 coding-style ／ `guides/MODELS.md` |

> 從舊版更新的專案，若 `rules/` 還留著上表左欄的檔案，**請刪除**——它們會自動載入並跟新規則衝突。

語言/生態專屬的規範改用 skill（`python-uv`、`python-patterns`、`node-package-manager` 等），依需要載入。

---

## Skills（31 個，按需載入）

不佔常駐 context，由 `description` 的觸發條件決定何時載入。**唯一例外是第一個**。
下面只列常用的幾個，完整清單見 `.claude/skills/INDEX.md`（唯一來源）。

### 常駐注入

| Skill | 用途 | 啟動時機 |
| :--- | :--- | :--- |
| **using-taskmaster** | 強制委派專業 agent 的命令 + Red Flags 反合理化表 + 路由表 + 動工前先讀坑 | **每個 session 由 `session-start.sh` 全文注入** |

為什麼要反其道而行：Claude Code 內建的立場是「非必要不開 Agent」，
而 slash command 算 skill、能滿足它的例外條件——所以 `/refactor-clean` 派得動 `refactor-cleaner`，
但自然語言（「整理更新文件」）派不動任何人。這個 skill 就是補上那張授權。

### 專案約定（原為常駐 rule）

| Skill | 用途 | 啟動時機 |
| :--- | :--- | :--- |
| **testing-standards** | 覆蓋率門檻（依任務模式分級）、TDD 流程、測試反模式 | 寫/修測試、`/tdd`、決定覆蓋率目標 |
| **plan-format** | plan 格式、命名、`files:` 欄、與 WBS 的職責分工與雙向連結 | `/plan` `/tdd` `/verify` `/task-next`，或動 `plans/` |
| **ui-style-compliance** | UI 三階段強制檢查 + Pencil `.pen` 落地 `design/` | 寫前端頁面/元件、`/ui-site` `/ui-page`、呼叫 pencil MCP 前 |
| **node-package-manager** | bun/pnpm/npm 由使用者決定，含指令對照與 lock 衝突處理 | 跑任何 npm/pnpm/bun 指令、動 package.json 前 |
| **python-uv** | Python 一律 uv，禁 pip/poetry | 跑 Python 套件/環境指令、建 Python 骨架前 |

### 領域知識包

| Skill | 用途 |
| :--- | :--- |
| **project-docs** | 6 份專案文件（brief、PRD、架構文件、WBS、plan、ADR）的分工、各份不寫什麼與範本（**5 份範本自帶於 skill 內**）；demo/mvp/full 只決定先產哪幾份 |
| **doc-diagrams** | 架構文件的關係圖另附一張手寫 SVG，mermaid 照留當正本 |
| **deep-research** | 多源深度研究（MCP 串接） |
| **e2e-testing** | Playwright E2E 測試模式 |
| **cost-aware-llm-pipeline** | LLM API 成本優化（模型路由 + 預算追蹤） |
| **mcp-builder** | MCP Server 開發指南（FastMCP / MCP SDK） |
| **database-migrations** | DB Migration 安全模式（zero-downtime DDL） |
| **postgres-patterns** | PostgreSQL 速查表（Index、型態、RLS） |

要新增 skill 時委派 **`skill-curator`**——它會先查官方文檔、寫觸發式
`description`、接線到相關 agent、同步 `INDEX.md`，最後跑 `check-counts.sh` 驗証。

---

## MCP Server（8 個）

| Server | 用途 | 備註 |
| :--- | :--- | :--- |
| brave-search | 網路搜尋 | |
| context7 | 即時套件文檔查詢 | |
| firecrawl | 網頁爬取與深度研究 | |
| github | GitHub PR/Issue 操作 | |
| playwright | 瀏覽器自動化與 E2E | |
| sequential-thinking | 鏈式推理 | |
| memory | 跨 session 記憶 | |
| pencil | 設計檔（.pen）編輯/產生 | **需本機先安裝 Pencil 擴充元件**（Cursor / VS Code）。Windows 範本用 `${USERPROFILE}` 自動解析；Linux/macOS 需自行填 binary 路徑 |

更多可用 server 見 `.claude/guides/MCP_CONFIGS.md`。

---

## 專案文件範本（5 份）

一個專案只有 6 份文件，各回答一個問題。範本自帶於 `project-docs` skill 的 `templates/`，
由 `/docs-init` 依 demo／mvp／full 決定先產哪幾份（ADR-2026-11-05-004）。

| 文件 | 路徑 | 範本 |
| :--- | :--- | :--- |
| brief | `docs/00_brief.md` | `02` 上半 |
| PRD | `docs/prd.md` | `02` 下半（編號情境＋用語表） |
| 架構文件 | `docs/architecture.md` | `05`（第 1–3、5 節由 architect 撰寫；第 4 節由專案地圖從程式碼自動產生） |
| WBS | `.claude/taskmaster-data/wbs.md` | `.claude/templates/wbs.template.md` |
| plan | `.claude/taskmaster-data/plans/` | `plan-format` skill |
| ADR | `docs/decisions/` | `04` |
| 威脅模型（條件式） | `docs/threat-model.md` | `20` |
| runbook（選配） | `docs/runbook.md` | `14` |

`12`、`17` 屬 `/ui-site` 的 UI 鏈，不算文件體系。

---

## 版本記錄

| 版本 | 日期 | 變更 |
| :--- | :--- | :--- |
| v6.1 | 2026-12-09 | **需要你時的通知＋拉視窗**（權限確認、問問題、長回合做完時跳系統通知，Windows 把發出通知的 VS Code 視窗拉到最上層，可關閉或逐項選）、自有擴充套件 `tools/vscode-claude-attention/`（vsix 進版控，每台電腦裝一次）、`copy-template` 排除 `tools/`、`pic/`、`.playwright-mcp/`、hooks 回歸測試 → 1718 案例 |
| v6.0 | 2026-11-05 | **專案圖解**（`overview.sh` 產專案地圖與任務圖）、**hook 測試依改動挑節**（`--changed`，整套只在 `pre-pr` 與 CI 跑）、**平行開發只在最後一個合併跑整套**、平行開發閘門與 `conflict-resolver` agent、git 三條鐵律（先開分支、動 ref 前確認、destructive 前打 backup tag）、UI 風格 69→104 份、`tdd-guide` 改為 `tdd-workflow` skill、移除備份池 `custom-rule&skill/`、hooks 回歸測試 137→994 案例 |
| v5.5 | 2026-09-07 | **worktree 平行開發修正**（hook 改用 `resolve-roots.sh` 分辨 worktree）、接上原生 worktree 支援與 `/worktree`、`.gitignore` 細分（規格與計畫進版控）、**CI**（`template-ci.yml`、`check-counts.sh`）、`spec-convergence` 規格收斂、`/task-init` 需求回述、`writing-extensions` skill、hooks 回歸測試 127→137 案例 |
| v5.4 | 2026-09-07 | **自然語言也能派 agent**（session 開始全文注入 `using-taskmaster`）、**坑閘門**（寫到有紀錄的檔先貼教訓）、**執行型委派**（`subagent-execution`：逐階段派 implementer＋審查＋修復迴圈）、報告稽核改延後檢查、agent 統一回傳狀態碼、**文件債關卡**（`.doc-impact`）、hooks 回歸測試 63→127 案例 |
| v5.3 | 2026-08-14 | **任務分級改由 hook 強制**、rules 15→6（其餘改按需 skill）、agent 交接鏈（自動寫報告＋handoff）、新增 `debug-investigator` 與 `/task-add` `/pr` `/deps` `/adr` `/deploy` `/agent-log`、`update-template` 更新既有專案、UI 擴充至 69 種、模型更新至 Claude 5 家族、hooks 63 案例回歸測試 |
| v5.2 | 2026-04-23 | 文件先行流程（`/task-init` 選 demo/mvp/full → `/docs-init` 產文件 → WBS 從文件反推）、Package Manager 選擇系統、Pencil MCP 接入與 `.pen` 檔強制落地 `design/` |
| v5.1 | 2026-04-20 | Plan 持久化系統（`/plan` 寫入 `plans/`、`/tdd` 接續階段、`/verify` 驗收歸檔）、模型別名收租、settings.json 權限改 uv |
| v5.0 | 2026-04-13 | Skills 精簡、Rules 精簡、Hooks 精簡、文檔整合到 guides/、新增 project-docs skill |
| v4.4 | 2026-04-08 | Context 系統啟用、MECHANISMS.md、Hook 健壯性修正 |
| v4.3 | 2026-03-24 | 開發時間追蹤、`/time-log`、StatusLine 持久化 |
| v4.2 | 2026-03-16 | 跨平台支援（Windows/Linux） |
| v4.0 | 2026-03-16 | 全面升級：13 Agent、16 Commands、StatusLine |
