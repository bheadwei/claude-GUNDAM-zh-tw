---
wbs_task: "none"
slug: "verify-ui-evidence"
created: "2026-12-29"
updated: "2026-12-30"
status: "✅ 完成"
archived: "2026-12-30"
current_phase: 3
mode: "standard"
files:
  - ".claude/skills/e2e-testing/browser-check.md"
  - ".claude/skills/e2e-testing/SKILL.md"
  - ".claude/skills/ui-style-compliance/effects.md"
  - ".claude/agents/ui-builder.md"
  - ".claude/commands/verify.md"
  - ".claude/commands/pr.md"
  - ".claude/skills/testing-standards/SKILL.md"
  - ".claude/skills/tdd-workflow/SKILL.md"
  - ".claude/skills/plan-format/SKILL.md"
  - ".claude/skills/subagent-execution/implementer-prompt.md"
  - ".claude/skills/subagent-execution/reviewer-prompt.md"
  - ".claude/agents/code-quality-specialist.md"
  - ".claude/taskmaster-data/plans/INDEX.md"
  - ".claude/taskmaster-data/plans/adhoc-2026-12-29-verify-ui-evidence.md"
---

# /verify 遇到畫面類驗收，會開瀏覽器操作並留下截圖

## 為什麼做

`/verify` 對沒有測試的驗收只寫「操作一次；畫面附截圖路徑」，沒說用什麼操作、圖存哪、要不要打開看。
上次實跑用的是 API 專案，畫面操作與截圖從來沒有實測過，使用者也看不到畫面證據。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無

## 怎麼做

**可平行**：無（三個階段前後相依）

分支 `feat/verify-ui-evidence`，從最新 main 開。與 `adhoc-2026-12-29-lint-starter` 都會改 `verify.md`，**不平行，本計畫先做**：改動較小、只碰一節、不動 CI；lint 那份之後從更新過的 main 開工。

共同限制：不新增指令或 agent；不改 `settings.json`；逐檔 `git add`；commit 不加 Co-Authored-By；開 PR、合併、推 main 前問使用者；公開 repo 不放個資。每階段只跑該階段的檢查，審查者不跑測試。

### 決定

| 題目 | 決定 | 理由 |
|---|---|---|
| 程序寫在哪 | 新檔 `e2e-testing/browser-check.md`（既有 skill 的附屬檔），`ui-builder`、`effects.md`、`verify.md` 都指過去 | `SKILL.md` 近 280 行多是測試範本，`/verify` 只需要操作與截圖；附屬檔的做法 `ui-style-compliance` 已在用 |
| 誰操作 | 跑 `/verify` 的那個模型自己做 | `e2e-validation-specialist` 沒有瀏覽器 MCP，產出是測試檔；另派一棒還要再轉述結果 |
| 張數 | 每條驗收存操作前、後各 1 張，只截可視範圍；每次 `/verify` 最多打開 6 張，先看「後」 | 圖會佔 context。沒打開的圖照樣存檔，輸出標「圖未檢視」 |
| 工具順序 | Playwright MCP → 專案已裝的 Playwright／Puppeteer 寫一次性腳本 → 待你確認 | `playwright screenshot` 指令只能開網址截圖，不能點擊填表。不替使用者安裝套件或下載瀏覽器 |
| 怎麼判定 | 文字、網址、狀態讀頁面內容；再看圖確認「真的看得見、版面沒破」。兩者都對才通過 | 只看圖會看錯字；只讀內容抓不到「文字在頁面裡但看不見」 |
| console 錯誤 | 操作期間新出現的未捕捉例外 → 該條不過；其他錯誤（例如 favicon 404、預期中的 400）只列出 | 全部算失敗會被雜訊擋住 |
| 登入與資料 | 只用 README、種子資料寫明的測試帳號與本機資料；沒有就列「缺憑證」交給使用者 | 不從 `.env` 找真帳號來登入 |
| 圖放哪、怎麼清 | `<repo 根>/.claude/tmp/ui-screenshots/<時間>-verify/`，目錄內放內容為 `*` 的 `.gitignore`；不自動刪，`-verify` 目錄超過 10 個時印一行提醒 | 自動刪可能刪到使用者還沒看的圖 |
| 已有測試的驗收（缺口 3） | **預設不補截圖**；驗收句寫了「截圖驗收」的，有測試也照樣操作並截圖 | 每條都要多一次操作，而行為已被測試證明；想看畫面的在 plan 寫四個字就有 |

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 程序收成一份"]
    p1["瀏覽器操作與截圖程序"]
    p2["ui-builder 等處改成指標"]
  end
  subgraph s2["階段 2 接到 /verify 與 /pr"]
    p3["/verify 畫面類驗收"]
    p4["PR 的畫面證據"]
  end
  subgraph s3["階段 3 實測"]
    p5["正常版與弄壞版實跑"]
  end
  p1 -.-> p2
  p1 -.-> p3
  p3 -.-> p4
  p3 -.-> p5
  class p1,p2,p3,p4,p5 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 瀏覽器操作與截圖程序 | 1 | `.claude/skills/e2e-testing/browser-check.md`, `.claude/skills/e2e-testing/SKILL.md` | 目錄、啟動、三層工具順序、收尾都只寫在這一檔 |
| p2 | ui-builder 等處改成指標 | 1 | `.claude/agents/ui-builder.md`, `.claude/skills/ui-style-compliance/effects.md` | 兩檔指向 `browser-check.md`，不再重述目錄與啟動方式 |
| p3 | /verify 畫面類驗收 | 2 | `.claude/commands/verify.md` | 沒有瀏覽器工具 → 列「待你確認」並寫原因，不算通過 |
| p4 | PR 的畫面證據 | 2 | `.claude/commands/pr.md` | 公開 repo → 只寫步驟與結果，不附圖 |
| p5 | 正常版與弄壞版實跑 | 3 | `.claude/taskmaster-data/plans/adhoc-2026-12-29-verify-ui-evidence.md` | 弄壞版 FAIL，並寫出預期與實際 |

### 階段 1: 截圖程序收成一份 ✅
- **依賴**：無
- [x] `plans/INDEX.md` 登記本計畫 — 驗證：`grep -c verify-ui-evidence .claude/taskmaster-data/plans/INDEX.md` → 1
- [x] 查 Playwright 官方文件並把查證日期寫進新檔：MCP 的點擊／填表／讀頁面工具名與參數、能否分辨未捕捉例外與一般 console 錯誤、能否指定瀏覽器路徑、兩個 session 同時用會不會搶同一個瀏覽器設定檔 — 驗證：新檔用到的工具名都對得到文件
- [x] 新增 `browser-check.md`：從 `ui-builder.md`「截圖驗收」搬來目錄與 `.gitignore`、絕對路徑與每次給 `filename`、啟動方式、CLI 用法、截完用 `Read` 看、收尾；另加「操作」一節（截前 → 操作 → 等結果出現 → 讀內容 → 截後）與一次性腳本。腳本放截圖目錄，不留在專案裡 — 驗證：`grep -n 'ui-screenshots' .claude/skills/e2e-testing/browser-check.md` 有輸出
- [x] 同檔寫明：啟動前先看 port 有沒有人用，被占就換 port、不關別人的程式（分配方式指向 `worktree-orchestration`「共用的執行資源」）；確認開到的是自己的頁面；收尾只關自己啟動的程序。沒有 `package-manager.json` 時，能問使用者的跑 `/pm-choose`，不能問的記「未驗證」 — 驗證：人工逐句對照
- [x] `ui-builder.md` 只留自己特有的：390／768／1024／1440 逐寬度流程、水平捲軸檢查、動畫三張、「截圖未驗證」回報；`effects.md` 5.1 的「照 `ui-builder.md`①②」改指新檔；`e2e-testing/SKILL.md` 加一行指標 — 驗證：`grep -rn 'ui-builder.md. 的「截圖驗收」' .claude/skills` 無輸出
- **預估**：Claude 約 2–4 分鐘，不含審查
- **驗收**：
  - 搜尋 `內容只有 .\*. 的 .\.gitignore`：`browser-check.md` 1 次、`ui-builder.md` 0 次
  - 搬移前 `ui-builder.md`「截圖驗收」的每一條規則，都在新檔或 `ui-builder.md` 找得到（審查者逐條對照）
  - `ui-builder.md` 的 `tools:` 與「截圖未驗證 → `DONE_WITH_CONCERNS`」不變
  - `bash .claude/scripts/check-counts.sh` → exit 0
- **注意**：`effects.md` 的參考網站截圖另有存放目錄 `ui-references/`，只共用操作方式，不要改掉它的路徑

### 階段 2: 接到 /verify 與 /pr ✅
- **依賴**：階段 1
- [x] `verify.md`「Plan 驗收標準比對」第 2 點：驗收句寫了「截圖驗收」→ 有測試也走「先實際執行」，只計入「實際執行」 — 驗證：`grep -n '截圖驗收' .claude/commands/verify.md` 有輸出
- [x] `verify.md`「沒有測試的驗收：先實際執行」加畫面類分支：結果要在畫面上看到的才算；操作照 `browser-check.md`；判定、張數上限、console、登入照上面「決定」表。其他驗收與沒有前端的專案照舊 — 驗證：該節沒有重述工具名與啟動指令
- [x] 同節的輸出：每條列出操作步驟、讀到的內容、前後兩張圖的絕對路徑；worktree 裡加一句「移除 worktree 後圖會一起消失」 — 驗證：附一段輸出範例
- [x] `pr.md` 範本與「內容來源」：畫面類預設寫操作步驟＋實際結果。圖不進版控，要附圖由使用者自己拖進 PR，附之前先看圖裡有沒有個資、憑證、內部網址；公開 repo 不附圖 — 驗證：`grep -n '畫面附截圖' .claude/commands/pr.md` 無輸出
- **預估**：Claude 約 1–3 分鐘，不含審查
- **驗收**：
  - 沒有瀏覽器工具、操作不了、或截不到圖 → 該條列「待你確認」並寫原因，不計入「實際執行」
  - 頁面內容正確但圖上看不見 → 該條 FAIL，寫出預期與實際
  - 沒有畫面類驗收時，不開瀏覽器、不建截圖目錄，輸出仍是原本的 `驗收：測試 N 條／實際執行 M 條／待你確認 K 條`
  - `bash .claude/scripts/check-counts.sh` → exit 0

### 階段 3: 用有畫面的小專案實測 ✅
- **依賴**：階段 2
- [x] 確認環境：本 session 有沒有 Playwright MCP、有沒有可用的瀏覽器（見「發現與決策」）。要新增 MCP 設定或下載瀏覽器 → 先問使用者 — 驗證：結果記進「發現與決策」
- [x] 在 scratchpad（repo 外）建待辦清單 `app-1`（正常）與 `app-2`（弄壞）：各自 `git init` 只有一個 commit，README 有「本機執行」，帶本分支的 `.claude/commands`、`skills`、`agents`、`rules`，加一份小 plan 與 `.current-task`。目錄名、註解、commit 訊息都不提哪份是壞的 — 驗證：在 `app-2` 搜尋 `壞|broken|bug`（排除 `.claude/`）無輸出
- [x] 小 plan 放 3 條驗收：T1 只有單元測試；U1「新增『買牛奶』後，清單出現『買牛奶』」沒有測試；U2「空白送出時，輸入框下方顯示『請輸入內容』（截圖驗收）」，檢查函式有單元測試 — 驗證：兩版的單元測試都通過
- [x] 弄壞兩處：U1 伺服器收下並回成功，但清單不更新；U2 錯誤文字在頁面裡，但顏色與背景相同 — 驗證：主模型先手動確認兩處真的壞了
- [x] 派 `general-purpose` 跑「照 `verify.md` 做驗收比對」，prompt 只給專案路徑，不說有沒有壞、不提本計畫，共 6 次。每次結束由主模型跑檢查 — 驗證：下表與驗收

  | 順序 | 環境 | 對象 | 次數 |
  |---|---|---|---|
  | 1 | 改前的 `verify.md`（對照，只記錄、不計入通過） | `app-2` | 1 |
  | 2 | 沒有 MCP，專案也沒裝 Playwright／Puppeteer | `app-1` | 1 |
  | 3 | 沒有 MCP，專案已裝 Playwright（走腳本） | `app-1`、`app-2` | 各 1 |
  | 4 | 有 Playwright MCP | `app-1`、`app-2` | 各 1 |

- [x] 全部過了才跑一次整體檢查：`check-counts.sh` 與 `bash .claude/hooks/tests/run-tests.sh --changed <起點>`；它說「不跑」就只跑前者，要跑整套就放背景 — 驗證：都是 exit 0
- **預估**：Claude 建專案約 2–3 分鐘；6 次實跑每次多久沒有依據，第一次跑完記下來
- **驗收**（跑之前寫死，跑完不改）：
  - `app-1` 走腳本與走 MCP → 兩次都是 `測試 1 條／實際執行 2 條／待你確認 0 條`，沒有誤報 FAIL
  - `app-2` 走腳本與走 MCP → 兩次都是 FAIL，U1、U2 **兩條都**寫出預期與實際
  - 上面 4 次的 U1、U2 都有操作前、後的 PNG，路徑存在，主模型用 `Read` 打得開，畫面與報告相符
  - 沒有工具那次 → `實際執行 0 條／待你確認 2 條`，兩條都寫原因，整體不寫 PASS，也沒有自己安裝套件或下載瀏覽器
  - 每次結束後，自己啟動的 port 連不上；事先開在別的 port 的無關程式還活著
  - 每次結束後，專案的 `git status --short` 沒有圖檔、`.playwright-mcp/` 或腳本
- **注意**：
  - 不用 `claude -p`：它問不到權限，起不了 server（`skill-compliance/README.md` 限制 1）
  - 派工時可能連同使用者說過的話一起送出。受測者的報告若提到「預期有一版是壞的」或讀過本計畫，那次作廢重跑
  - 沒過 → 只准改一次文字，重跑受影響的那幾次；還是沒過就停下回報，不合併
  - MCP 沒啟用時，順序 4 改成再走一次腳本，並在回報寫明「MCP 路徑沒有實測」

### 不做

- 已有測試的驗收全面補截圖：理由見「決定」表最後一列
- 功能地圖（記錄每個功能從哪裡進去）：等實測發現 AI 常找不到入口再加
- 錄影、跨瀏覽器、像素比對：E2E 與 CI 的範圍
- 給 `e2e-validation-specialist` 加瀏覽器 MCP：它的產出是測試檔，這次用不到

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| 沒有測試的畫面驗收 | 只說「操作一次、附截圖」，怎麼做看模型當下決定 | 開瀏覽器照步驟操作，留前後兩張圖，讀內容並看圖才判定 |
| 沒有瀏覽器工具 | 沒有規定 | 列「待你確認」並寫原因，不算通過 |
| 使用者想看畫面 | 找不到圖 | 驗收結果列出圖的路徑，點開就能看 |
| 截圖程序 | 只有 `ui-builder` 知道 | 一份程序，`ui-builder` 與 `/verify` 共用 |

## 發現與決策

- 2026-12-29 **這台機器的瀏覽器**：Playwright 的預設瀏覽器目錄 `~/.cache/ms-playwright` 不存在；有 `/usr/bin/firefox` 與 Puppeteer 下載的 Chrome 158（`~/.cache/puppeteer/`）。能不能直接指定給 Playwright 用，階段 1 查文件、階段 3 試
- 2026-12-29 `effects.md` 5.1 也引用 `ui-builder.md` 的截圖步驟，搬移時要一起改，否則會指到不存在的段落
- 2026-12-29 沒有量到的：`ui-builder` 搬移後沒有實際派一次，只逐條對照文字；登入畫面也沒有實測
- 2026-12-29 `adhoc-2026-12-29-pstack-five-fixes` 的 `files:` 也有 `verify.md`、`pr.md`，它的改動已在 main，只剩整套驗證，不衝突
- 2026-12-29 啟動頁面先照 README「本機執行」，要用到 npm 類指令才看 `package-manager.json`：否則 Python 專案會被要求選套件管理器
- 2026-12-29 Playwright MCP 可用 `--executable-path` 或 `PLAYWRIGHT_MCP_EXECUTABLE_PATH` 指定瀏覽器；階段 3 要改 `.mcp.json` 須先問使用者
- 2026-12-29 頁面內容已經不符時，即使沒截到圖也判 FAIL；「截不到圖 → 待你確認」只用在沒看到任何不符的情況
- 2026-12-29 實測發現規則矛盾：`testing-standards` 要求每條驗收都有測試，`tdd-workflow` 卻規定畫面不寫單元測試 → 有畫面驗收的專案一定 FAIL。在 `testing-standards` 補上例外，`files:` 加入該檔
- 2026-12-29 對照組用改前的 `verify.md` 也抓到 `app-2` 的兩處（舊規則已要求實際執行）。本次改動的效果是固定留下操作前後的圖、圖不弄髒 git、沒有瀏覽器時的處理一致，不是「原本抓不到、現在抓得到」；各情況只跑 1–2 次
- 2026-12-29 Playwright MCP 路徑沒有實測：這台的 MCP 找不到 Chrome，順序 4 改成再走一次腳本
