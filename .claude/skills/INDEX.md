# Skills 索引

31 個 skill，**按需載入**（不佔常駐 context）。分兩類：從 rules 移出的專案約定、以及原有的領域知識包。

## 常駐注入（唯一的例外）

| Skill | 用途 | 啟動時機 |
| :--- | :--- | :--- |
| **using-taskmaster** | 強制委派專業 agent 的命令 + Red Flags 反合理化表 + 路由表 + 動工前先讀坑 | **每個 session 由 `session-start.sh` 全文注入**，不需被想起來 |

這個 skill 反其道而行——它是**唯一**常駐的，因為它要解決的問題正好是「軟規則會被
忽略」：`rules/agent-orchestration.md` 曾寫「有專業 agent 就優先委派」，對撞 Claude Code
內建的「非必要不開 Agent」預設會輸。SessionStart 的 `additionalContext` 注入不會。

> 實證：`/tdd` 這類 slash command 能成功派 agent（command 本身算 skill，等於取得授權；當時測的是 `/tdd` 派 `tdd-guide`，該 agent 已於 2026-10-15 退役），
> 但自然語言輸入（「整理更新文件」）不會。這個 skill 就是補上那張授權。

## 擴充這個模板時

| Skill | 用途 | 啟動時機 |
| :--- | :--- | :--- |
| **writing-extensions** | 該做成 hook／rule／skill／command／agent 的決策表、`description` 怎麼寫才會被喚起、怎麼壓力測試驗證真的生效 | 要加或改 `.claude/` 底下任何東西之前；`/learn` 產 skill 前；某條 rule／skill 一直被忽略時 |

這個模板實際踩過**四次「選錯層」**（把該用 hook 的事寫成文字規則），
佔了歷次修補的大半。決策表就是為此存在。

## 專案約定（原本是常駐 rule，改為按需）

這些內容以前每個 session 都載入、互相稀釋；現在只在相關情境載入。

| Skill | 用途 | 啟動時機 |
| :--- | :--- | :--- |
| **testing-standards** | 覆蓋率門檻（依任務模式、只算改到的檔）、**執行測試**（只跑相關檔、輸出只回摘要）、該測哪些邊界 | 寫/修/跑測試、決定覆蓋率目標、測試失敗 |
| **tdd-workflow** | 依程式性質決定多嚴格（邏輯先寫測試／接線後補／UI 截圖／試做先不寫）、從 plan 驗收條件推 RED、GREEN 過不了修實作不改測試 | `/tdd`、執行 plan 階段、implementer subagent、修根因已知的 bug |
| **plan-format** | plan 檔格式、命名、`files:` 欄、與 WBS 的職責分工 | `/plan`、`/tdd`、`/verify`、`/task-next`，或動 `plans/` 下的檔案 |
| **spec-convergence** | codebase／WBS 還符合當初規格嗎：漏做、範圍蔓延、描述失真三查，報告不自動改 PRD | 里程碑完成、`/verify pre-pr`、CR 累積、使用者問「還符合需求嗎」 |
| **worktree-orchestration** | worktree 的狀態隔離邊界、原生 `claude -w`、依序合併、清理判準 | `/task-next` 的平行開發、`/worktree`、派 `isolation: worktree` 的 agent 前 |
| **subagent-execution** | 逐階段派 implementer subagent 執行 plan：帳本、階段審查、有界修復迴圈、裁決而非停等 | `standard`/`critical` 且 plan 有 ≥2 階段時，由 `/tdd` 的「選執行方式」帶入 |
| **ui-style-compliance** | UI 三階段強制檢查（載入 DESIGN.md → 禁硬編碼 → 產出自檢）+ Pencil `.pen` 落地 `design/` | 寫任何前端頁面/元件、`/ui-site`、`/ui-page`、呼叫 pencil MCP 前 |
| **node-package-manager** | bun/pnpm/npm 由使用者決定，含指令對照與 lock 衝突處理 | 跑任何 npm/pnpm/bun 指令、動 package.json 或 lockfile 前 |
| **python-uv** | Python 一律 uv，禁 pip/poetry | 跑 Python 套件/環境指令、建 Python 專案骨架前 |

## 領域知識包

| Skill | 用途 | 啟動時機 |
| :--- | :--- | :--- |
| **project-docs** | 6 份專案文件的分工、各份不寫什麼與範本（5 種範本自帶於 skill 的 `templates/`）；demo/mvp/full 只決定先產哪幾份 | `/docs-init`、`/task-init` 2.7b，或要寫 PRD／架構文件／ADR／威脅模型／runbook、要在 `docs/` 新增檔案時 |
| **doc-diagrams** | mermaid 關係圖當正本、另附一張手寫 SVG 給人看：雙軌寫法、畫法規則與範例圖 | 圖重疊／線擠成一團、圖要放簡報或 PDF、改了有 SVG 版的關係圖 |
| **deep-research** | 多源深度研究（MCP 串接） | 複雜問題調查 |
| **e2e-testing** | Playwright E2E 測試模式 | 測試關鍵使用者流程 |
| **cost-aware-llm-pipeline** | LLM API 成本優化（模型路由 + 預算追蹤） | 開發 AI 應用 |
| **mcp-builder** | MCP Server 開發指南（FastMCP / MCP SDK） | 串接外部 API 或服務 |
| **database-migrations** | DB Migration 安全模式（zero-downtime DDL） | Schema 變更、資料遷移 |
| **sql-patterns** | 關聯式通用原則 + **PG／MSSQL／SQLite 跨引擎差異對照** | 寫/調 SQL、選索引、**把作法從一個引擎搬到另一個** |
| **postgres-patterns** | PostgreSQL 速查表（Index、型態、RLS）—— PG 專屬深入層 | 專案用 PG 且要寫 SQL、設計 Schema |
| **nosql-patterns** | 文件型（MongoDB／Firestore）—— 存取模式先行、embed vs reference | 設計文件結構、Firestore 帳單變貴 |
| **python-patterns** | Pythonic 寫法、型別註記、PEP 8、效能陷阱 | 寫或審查 Python 程式碼 |
| **python-testing** | pytest 的**專案約定**：uv、目錄與 conftest、pyproject 設定、async、FastAPI 依賴覆寫、DB 隔離、patch 位置 | 用 pytest 寫、跑或修測試 |
| **api-design** | REST 介面：資源命名、狀態碼、分頁、版本、速率限制 | 設計或改 API 端點 |
| **backend-patterns** | **僅 Node／Express／Next.js** 的後端分層與 middleware | 專案後端是 Node（FastAPI 不適用） |
| **deployment-patterns** | CI/CD、rollback、零停機發布、上線前檢查 | 要部署或設 CI/CD |
| **docker-patterns** | 多階段建置、容器安全、volume、多服務編排 | 寫或改 Dockerfile／compose |
| **security-review** | 認證／輸入／秘密／金流 的審查清單與模式 | 碰認證、秘密、金流前 |
| **security-scan** | 掃 `.claude/` 設定本身的注入風險（**需 AgentShield**） | 稽核 hooks／MCP／settings |

## 使用者主動要求的 UI 工作（第三方收錄）

| Skill | 用途 | 啟動時機 |
| :--- | :--- | :--- |
| **unslop** | 把已經做出來、看起來像 AI 產出的畫面改版：照 `signs.md` 稽核 → 決定改多少 → 依間距、色彩、圖示、文案、字型、版面、細節、視覺、動態的順序修；附網站快照與前後對照影片腳本（需 Node、Playwright、ffmpeg）。作者 Damir Sokolovsky，CC BY 4.0，複製時保留署名 | 使用者說「unslop」「去 AI 感」「這頁看起來很 AI，幫我改版」「polish／redesign 這個畫面」 |
| **gmap-landing-page** | 從 Google 地圖商家連結蒐集資訊、評論與照片，逐題問答確認方向／素材／字型後產一頁式形象 landing page；不准編事實，缺的留 `【待提供：<項目>】` | 使用者貼 `maps.app.goo.gl`／`google.com/maps` 連結，或說「幫這間店做官網／形象頁」「提案給店家」；已有網站要改版的不適用 |

兩個都只給主模型用（列在 `check-counts.sh` 的 `MAIN_MODEL_ONLY`）：`gmap-landing-page` 靠 `AskUserQuestion`，
subagent 沒有這個工具；`unslop` 是使用者點名才跑的改版流程。

**`unslop` 與 `ui-style-compliance/anti-ai.md` 的分工**：`anti-ai.md` 是**寫任何前端時的常駐檢查**（產出前避開、產出後自檢），
是本模板反 AI 感規則的唯一來源；`unslop` 是使用者**主動要求**把既有畫面改版時才跑的完整流程。
原本相反的五處（字型數量、字重、等寬字、查不到的資料、方向確認）已在 2026-11-16 由使用者逐項裁決並改成一致，
對照表在 `unslop/SKILL.md`「在本模板中的調整」；仍有出入時以 `anti-ai.md` 為準。
已選定 DESIGN.md 時照 `anti-ai.md` 原則 2：DESIGN.md 與使用者的明確要求優先。

## 為什麼 rule 要搬成 skill

常駐 rule 的成本是**注意力稀釋**，不只是 token：15 條規則全量載入時，
「只在特定情境才該生效」的規則會被淹沒（`task-mode.md` 的入口自動分級就是這樣失效的）。

搬成 skill 的代價是「要被想起來才會載入」，所以每個 skill 的 `description`
都寫成**觸發條件導向**（"MUST BE USED before …"），而不是內容摘要。
UI 與 Node 兩類另有 `user-prompt-submit.sh` 的關鍵字提示當第二層保險。

## 什麼該做成 Skill、什麼不該

**判準不是「這個主題重要嗎」，是「模型缺的是知識還是可執行的模式」。**

### 不做 Skill（模型已經會，或有更好的來源）

| 主題 | 為什麼不用 |
|---|---|
| Python 語法、PEP 8、pytest 用法 | 模型內建知識 |
| React/Vue/Angular 的框架模式 | 用 **context7 MCP** 查當前版本的官方文檔，比寫死在 skill 裡不會過期 |
| REST／GraphQL 的通則 | 模型內建；本模板的回應信封約定在 `api-design` 的「本模板的專案約定」 |
| Docker、通用安全概念 | 見 `rules/security.md` |
| Claude API／SDK | 已是 **Claude Code 內建 skill** |

### 做 Skill（有具體到值得記下來的操作模式）

留著的十八個領域包不是「主題重要」，是它們各自帶了**模型不會憑空產出的具體東西**：

| Skill | 帶的是什麼具體東西 |
|---|---|
| `project-docs` | 6 份文件各回答什麼、各份不寫什麼，以及 PRD 情境、架構文件自動段與資料流的實際骨架 |
| `doc-diagrams` | SVG 的欄列排法、中文字寬估算、可檢查的結構約定與一張完整範例 |
| `database-migrations` | zero-downtime DDL 的實際步驟順序（先加欄位再回填再切換） |
| `postgres-patterns` | RLS 政策與索引選擇的實際語法，不是「該加索引」這種通則 |
| `sql-patterns` | 同一件事在三個引擎的實際差別（加欄位在 PG 可能瞬間完成、SQLite 要重建整表） |
| `nosql-patterns` | embed vs reference 的判準、Firestore 計費跟資料模型是同一件事 |
| `python-patterns`／`python-testing` | 具體的 Pythonic 寫法對照；pytest 在這個模板專案裡的約定（uv、FastAPI `dependency_overrides` 要清、patch 被使用的地方） |
| `api-design` | 分頁／過濾／錯誤回應的實際格式，不是「要一致」這種通則 |
| `deployment-patterns`／`docker-patterns` | 多階段 Dockerfile、healthcheck、rollback 的實際寫法 |
| `security-review` | OWASP 項目對應的實際檢查點與修法 |
| `e2e-testing` | Page Object Model 的實際結構與 flaky 處理策略 |
| `cost-aware-llm-pipeline` | 模型路由與預算追蹤的實作骨架 |
| `mcp-builder` | FastMCP／MCP SDK 的 server 骨架 |
| `deep-research` | 多源交叉驗證的流程（不是「去查資料」，是查完怎麼比對與引用） |

**它們的常駐成本接近零** —— skill 只有 `description` 進 context，
本體要被喚起才載入。所以「留著」的代價很小。

> 舊版本檔這一節只寫了「不需要 Skill 的場景」，論點是「模型內建知識夠了」，
> 卻同時留著六個領域包——讀起來像自相矛盾。實際上兩邊的判準不同，
> 上面兩張表把它講清楚了。

## 擴充方式

要新增 skill → **委派 `skill-curator`**。它的內容來源優先序是：
先 grep 這個 repo 有沒有已驗證的作法 → 再用 `WebSearch` 查官方文檔。

> 曾經有一個 `.claude/custom-rule&skill/` 備份池（94 個 skill）供取材，
> 已於 v5.6 移除。理由：69/94 永久用不到，而取材是一次性動作；
> 留著的代價是第二套文件範本來源與一條防呆警告。要撈舊內容：
> `git log --diff-filter=D -- ".claude/custom-rule&skill/"`。
