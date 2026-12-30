---
wbs_task: "none"
slug: "template-one-command"
created: "2026-12-29"
updated: "2026-12-30"
status: "✅ 完成"
archived: "2026-12-30"
current_phase: 8
mode: "standard"
files:
  - ".claude/taskmaster-data/plans/INDEX.md"
  - "scripts/**"
  - ".github/workflows/template-ci.yml"
  - ".claude/context/devteam/.gitkeep"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/hooks/tests/README.md"
  - ".claude/hooks/session-start.sh"
  - ".claude/hooks/README.md"
  - ".claude/scripts/overview.sh"
  - ".claude/scripts/check-counts.sh"
  - ".claude/commands/task-status.md"
  - ".claude/commands/verify.md"
  - ".claude/skills/project-docs/SKILL.md"
  - ".claude/skills/e2e-testing/browser-check.md"
  - ".claude/agents/ui-builder.md"
  - ".claude/guides/WORKFLOW.md"
  - ".claude/guides/MCP_CONFIGS.md"
  - ".claude/README.md"
  - ".claude/context/decisions/KNOWN-GAPS.md"
  - ".claude/context/learned/2026-12-28-copy-fallback-prunes-destination.md"
  - "tools/vscode-claude-attention/README.md"
  - ".mcp.json.linux.example"
  - ".mcp.json.windows.example"
  - ".gitignore"
  - "CLAUDE.md"
  - "README.md"
---

# 一個指令 `gd`：把模板裝到新專案、更新到既有專案

## 為什麼做

現在要先切到模板目錄、記得用哪一支腳本，模板停在舊分支時還會不聲不響地裝到舊版。
專案裡改過的模板檔會被直接蓋掉，也查不出裝的是哪一版。
`.mcp.json` 範本每個專案都要複製、填一次，模板流程實際用到的是 context7、playwright、firecrawl。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無

## 怎麼做

**可平行**：階段 2、5（依賴都是階段 1，檔案不重疊；各用一個 worktree）

**開工條件**：階段 1～5 可先做，跟 `feat/overview-elk-layout` 只有 `INDEX.md` 重疊。階段 6 要等它合併進 main、本分支併入最新 main 後才開始，因為兩邊都改 `run-tests.sh`、`check-counts.sh`、`hooks/tests/README.md`、`session-start.sh`、`overview.sh`（使用者 2026-12-29 同意）。
**與 `adhoc-2026-12-29-lint-starter.md` 的先後**：建議本計畫先做。兩份都改 `INDEX.md`、`run-tests.sh`、`verify.md`、`template-ci.yml`、`README.md`，不能同時開工；那份提到的 `update-template` 開工時改成 `gd`。

**共同限制**：每階段只跑該階段列的測試，審查者不跑測試，hook 整套只在階段 8 跑一次。Windows 與 macOS 的行為只能靠 CI 驗；推上 GitHub、開 PR 前先問使用者。測試一律用假模板與假專案，不碰真實專案、真實的家目錄與真實的 Claude 設定。

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 取得最新版"]
    p1["gd 入口與路徑檢查"]
  end
  subgraph s2["階段 2 判斷與預覽"]
    p2["逐檔判斷與預覽"]
  end
  subgraph s3["階段 3 寫入"]
    p3["備份、寫入、清舊檔"]
    p4["版本紀錄"]
  end
  subgraph s4["階段 4 根目錄補充"]
    p5["根目錄的檔"]
  end
  subgraph s5["階段 5 每台電腦一次"]
    p6["安裝 gd"]
    p7["設定三個 MCP"]
  end
  subgraph s6["階段 6 換掉舊腳本"]
    p8["移除舊腳本與改引用"]
  end
  subgraph s7["階段 7 移除 MCP 範本"]
    p9["刪範本、改說明"]
  end
  subgraph s8["階段 8 實測"]
    p10["真實專案複本與整套測試"]
  end
  p1 -.-> p2 -.-> p3 -.-> p4 -.-> p5 -.-> p8
  p1 -.-> p6 -.-> p7 -.-> p8 -.-> p9 -.-> p10
  class p1,p2,p3,p4,p5,p6,p7,p8,p9,p10 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | gd 入口與路徑檢查 | 1 | `scripts/gd.sh`, `scripts/gd.test.sh`, `.github/workflows/template-ci.yml`, `.claude/taskmaster-data/plans/INDEX.md` | 模板停在舊分支 → 仍取得最新 main 的內容，工作區不變 |
| p2 | 逐檔判斷與預覽 | 2 | `scripts/lib/gd-engine.sh`, `scripts/gd.test.sh`, `.claude/context/devteam/.gitkeep` | 使用者改過的檔列在「你改過」，不列在「會更新」 |
| p3 | 備份、寫入、清舊檔 | 3 | `scripts/lib/gd-engine.sh`, `scripts/gd.test.sh` | 使用者自己加的 skill → 更新後內容不變 |
| p4 | 版本紀錄 | 3 | `scripts/lib/gd-engine.sh`, `scripts/gd.test.sh` | 連跑兩次 → 第二次沒有任何變更 |
| p5 | 根目錄的檔 | 4 | `scripts/lib/gd-engine.sh`, `scripts/lib/gd-extras.sh`, `scripts/gd.test.sh` | 既有 `.gitignore` 的原內容一個 byte 都不變 |
| p6 | 安裝 gd | 5 | `scripts/lib/gd-setup.sh`, `scripts/gd-setup.test.sh` | PATH 已有別的 `gd` → 不覆寫並提示換名 |
| p7 | 設定三個 MCP | 5 | `scripts/lib/gd-setup.sh`, `scripts/gd-setup.test.sh` | 已有同名設定 → 不呼叫新增 |
| p8 | 移除舊腳本與改引用 | 6 | `scripts/**`, `.claude/hooks/tests/run-tests.sh`, `.claude/hooks/tests/README.md`, `.claude/hooks/session-start.sh`, `.claude/hooks/README.md`, `.claude/scripts/overview.sh`, `.claude/scripts/check-counts.sh`, `.claude/commands/task-status.md`, `.claude/commands/verify.md`, `.claude/skills/project-docs/SKILL.md`, `.claude/guides/WORKFLOW.md`, `.claude/context/decisions/KNOWN-GAPS.md`, `.claude/context/learned/2026-12-28-copy-fallback-prunes-destination.md`, `.github/workflows/template-ci.yml`, `tools/vscode-claude-attention/README.md`, `CLAUDE.md`, `README.md` | 現行文件不再叫人跑舊腳本 |
| p9 | 刪範本、改說明 | 7 | `.mcp.json.linux.example`, `.mcp.json.windows.example`, `.gitignore`, `README.md`, `.claude/README.md`, `.claude/guides/MCP_CONFIGS.md`, `.claude/agents/ui-builder.md`, `.claude/skills/e2e-testing/browser-check.md`, `.claude/hooks/tests/run-tests.sh` | 專案的 `.mcp.json` 仍不進 git |
| p10 | 真實專案複本與整套測試 | 8 | `.claude/hooks/tests/README.md`, `README.md` | 三個平台的 CI 全綠 |

### 使用方式（完成後）

| 情況 | 指令 |
|---|---|
| 每台電腦第一次 | 模板 clone 下來後，在模板資料夾 `bash scripts/gd.sh --setup`（Windows 在 Git Bash 執行這一次） |
| 同上，但模板停在舊分支、沒有 `scripts/gd.sh` | 在模板資料夾 `git fetch origin main && bash <(git show origin/main:scripts/gd.sh) --setup`，不必切分支 |
| 新專案或更新 | `gd <專案路徑>`；已經在專案裡就只打 `gd` |
| 只看會變什麼 | `gd <專案路徑> --dry-run` |
| 改用模板版（放棄自己的修改，或把刪掉的檔拿回來） | `gd <專案路徑> --take <檔案>` |

另外只有兩個給自動化用的選項：`--yes`（不問）、`--offline`（不連線，用本機已有的版本）。舊的 `--prune`、`--no-backup`、`--claude-only` 不再提供：清舊檔已內建、備份固定做、根目錄的檔也受同樣保護。

### 共同規格

**1. 內容從 git 取，不從模板的工作區取。** `git fetch origin main` 後，把 `origin/main` 那個 commit 用 `git archive` 解到暫存目錄，再執行**裡面那份** `gd-engine.sh`。所以模板停在哪個分支、有沒有未 commit 的變更都不影響，也不會動到；沒進版控的檔（日誌、個人設定）不可能帶出去。

**2. 哪些檔歸模板管**，只寫在 `gd-engine.sh` 一個函式裡：

| 類別 | 範圍 |
|---|---|
| 受管 | `.claude/` 下的 `agents commands rules skills hooks guides output-styles plugins templates ui scripts`；`.claude/` 的 `statusline.sh`、`statusline-debug.sh`、`settings.json`、`README.md`、`logs/.gitignore`；`context/`、`coordination/` 裡的 `README.md`、`_*.md`、`.gitkeep`；根目錄 `.gitattributes` |
| 只在沒有時建立 | `.gitignore`、`.worktreeinclude` |
| 只清不裝 | `.claude/hooks/tests/`、`.claude/tests/`；舊版帶進根目錄的 `scripts/{copy,update}-template.*`、`scripts/check-counts.sh`、`scripts/sync-ui-sources*`、`scripts/lib/vscode-live-server.*`、`CLAUDE_TEMPLATE.md`、`.mcp.json.*.example` |
| 不碰 | 其餘全部。`.mcp.json`、`.env*`、`settings.local.json`、`CLAUDE.md`、`README.md` 不讀、不改、不刪 |

**3. 版本紀錄** `.claude/template.lock`，要進專案的版控，換一台電腦才判斷得出來。純文字：格式版本、模板 commit，接著每行「git 內容編號＋兩個空格＋相對路徑」，依路徑排序。不記來源網址、電腦路徑、使用者名稱。

**4. 比對用 git 的內容編號，不用 sha256 工具。** 模板端用 `git ls-tree` 直接取得，專案端用 `git hash-object --no-filters --stdin-paths` 一次算完。這樣沒有 `sha256sum`／`shasum` 的平台差異，也不用逐檔開程式。對不上而且含 CR 的檔，去掉 CR 再算一次；所以 CRLF 不會被誤認成修改。

**5. 每個受管檔的判斷**（由上往下，第一個符合的生效；「原版」是版本紀錄裡的那一筆）：

| 狀況 | 做法 |
|---|---|
| 路徑本身或上層資料夾是符號連結 | 不動，列出 |
| 專案的內容＝新版 | 不動，只更新紀錄 |
| 專案沒有這個檔，紀錄也沒有 | 新增 |
| 專案沒有這個檔，但紀錄有（使用者刪的） | 不補回，列出 |
| 專案的內容＝原版 | 更新成新版 |
| 專案的內容≠原版，模板沒改 | 保留，列在「你改過」 |
| 兩邊都改 | **保留使用者的**，新版放到 `.claude-backups/<時間>/new/<路徑>` 供比較，列在「兩邊都改」 |
| 新版已移除，專案的內容＝原版 | 備份後刪除 |
| 新版已移除，專案的內容≠原版 | 保留，列出，從紀錄移除 |
| 不在紀錄、不在新版（沒有紀錄的專案還要不在模板歷史） | 使用者自己的檔，不動 |

寫完後，紀錄一律記**這次的新版**，包含保留使用者內容的檔。所以同一個衝突只報一次，之後列在「你改過」；模板再改那個檔時才會再報。使用者刪掉的檔也留在紀錄裡，下次才不會被當成新檔補回。

**6. 第一次更新、沒有版本紀錄的專案。** 沒有原版可比，改查模板的 git 歷史：這個路徑曾有過哪些內容。專案的內容跟**任何一個歷史版本**相同，就是沒改過，可以更新或清掉；都不同，就當成「兩邊都改」，保留並列出。誤判只會多保留，不會多覆寫。有紀錄之後就只看紀錄；新版有、紀錄裡沒有的檔才查歷史。**有紀錄時，不在紀錄也不在新版的檔一律當成使用者的，不刪**：可能是使用者從備份放回來的。

**7. 停下來的情況**：

| 狀況 | 做法 |
|---|---|
| 抓不到最新版 | 印原因、本機已有版本的 commit 與日期，問要不要用；不能問的環境沒帶 `--offline` 就停 |
| 專案裝的版本不是這次版本的祖先（可能裝回舊的） | 警告並問，預設不繼續；`--yes` 不能略過 |
| 目標是家目錄、根目錄、模板本身或模板底下 | 直接拒絕。家目錄的 `.claude/` 是 Claude Code 的使用者設定 |
| 省略路徑，而目前在專案的子資料夾 | 停下，印出專案根目錄與要打的指令；明確給路徑則照做 |
| 不能問的環境沒帶 `--yes` | 只印預覽，以非 0 結束 |

**8. 三支腳本之間的介面**（階段 2、5 平行開發的依據，要改先改這裡）：

| 項目 | 約定 |
|---|---|
| 模板位置 | 環境變數 `GD_TEMPLATE`（安裝好的啟動檔會帶）→ `gd.sh` 自己所在的 repo → 目前資料夾所在的 repo；一律換算成主目錄，並確認它是模板 repo |
| 版本 | 環境變數 `GD_REF`（測試用，指定就不抓取），否則 `origin/main` |
| `gd.sh` 呼叫 engine | `bash <暫存>/scripts/lib/gd-engine.sh`，環境變數：`GD_TEMPLATE`、`GD_COMMIT`（完整 commit）、`GD_SRC`（解開的模板內容）、`GD_DEST`（目標絕對路徑，可能還不存在）、`GD_TMP`（可寫的暫存目錄，由 `gd.sh` 清）、`GD_DRY_RUN`、`GD_YES`、`GD_SHALLOW`（都是 0 或 1）；參數只有 `--take <檔案>`，可重複 |
| `gd.sh` 呼叫 setup | `bash <暫存>/scripts/lib/gd-setup.sh`，環境變數：`GD_TEMPLATE`、`GD_TMP`；參數是 `--setup` 以外的其餘參數（目前只有 `--name <別名>`） |
| 互動 | 兩支都從標準輸入讀回答，結束碼由 `gd.sh` 原樣傳回；子程式不自己刪 `GD_TMP` |
| 已安裝的判斷 | 啟動檔 `~/.local/bin/<名稱>` 內含固定字串 `gd-launcher-v1`。`gd.sh` 在更新成功後找不到含這個字串的檔，就提醒一行 |
| `D:\…` 路徑 | 由 `gd.sh` 轉換，engine 與 setup 只會收到 POSIX 路徑 |

### 階段 1: 取得最新版與路徑檢查 ✅
- **依賴**：無
- [x] `scripts/gd.sh`：解析參數、路徑檢查、抓最新版、解到暫存、執行裡面的 `gd-engine.sh`；`--setup` 轉給 `scripts/lib/gd-setup.sh`。抓取時關掉 git 的帳密詢問，連線太慢就放棄
- [x] 這台電腦還沒跑過 `--setup` → `gd <專案路徑>` 結尾提醒一行，不擋更新；`D:\…` 路徑轉換也在這裡做（共同規格第 8 點）
- [x] 語法限 bash 3.2：不用 `mapfile`、關聯陣列、`${x,,}`；空陣列照既有腳本的寫法展開
- [x] `scripts/gd.test.sh`：建假模板 repo（含一個假的 origin）與假專案。測試用環境變數 `GD_REF` 指定版本並略過抓取，不列進用法說明 — 驗證：`bash scripts/gd.test.sh`
- [x] `template-ci.yml` 加 job，在 Ubuntu、Windows（Git Bash）、macOS（`/bin/bash` 3.2）跑 `scripts/gd*.test.sh`
- **預估**：撰寫約 1 分鐘；測試來回沒有依據
- **驗收**：
  - 模板停在舊分支、有未 commit 與未追蹤的檔 → 取得的是 origin 的最新 main；模板的分支、`git status`、檔案內容前後相同
  - origin 連不到、輸入 n → 專案沒有任何變更；不能問且沒帶 `--offline` → 非 0 結束，訊息含本機版本的 commit 與日期
  - origin 連不到、帶 `--offline --dry-run` → 用本機已有的版本印出預覽
  - 目標是假家目錄、`/`、模板本身、模板底下的 worktree → 四種都拒絕，非 0 結束
  - 在 `專案/src` 只打 `gd` → 停下並印出專案根目錄，`src/` 底下沒有多出 `.claude/`
  - engine 收到的環境變數與參數、setup 收到的參數，與共同規格第 8 點一致；engine 以非 0 結束 → `gd.sh` 回同一個結束碼
  - 路徑含中文與空格 → 正常；中途失敗或按 Ctrl-C → 暫存目錄不殘留
- **注意**：模板可能是只抓了最近幾筆歷史的 clone，先補抓完整歷史；補不到就提示「無法辨認舊版，會多保留一些檔」

**測試檔分開**：`gd.test.sh` 只測入口；階段 2～4 的 engine 測試放 `scripts/gd-engine.test.sh`（下面各階段寫到 `gd.test.sh` 的 engine 案例都改放這裡），CI 的 `gd*.test.sh` 會自動跑到。

### 階段 2: 逐檔判斷與預覽 ✅
- **依賴**：階段 1
- [x] `scripts/lib/gd-engine.sh`：受管範圍、讀版本紀錄、查歷史、依共同規格第 5 點分類、印預覽。這個階段一律不寫檔
- [x] 查歷史用一次 `git log --raw` 取出全部「路徑＋內容編號」，要包含合併時才產生的版本；分類用 `awk` 一次做完，不逐檔開程式
- [x] 預覽依序印：模板版本（從哪版到哪版）、兩邊都改、會刪除、會更新、會新增、你改過、你刪掉的、使用者自己的檔（只印數量）。更新與新增超過 20 個時，只印每個資料夾的數量，`--dry-run` 才全列
- [x] 補 `.claude/context/devteam/.gitkeep`：目前只有複製腳本會建這個資料夾
- **預估**：撰寫約 1 分鐘；測試來回沒有依據
- **驗收**：
  - 共同規格第 5 點的表，每一列各一個案例，分到對應的類別
  - 沒有紀錄的專案，檔案內容等於模板三個版本前的內容 → 「會更新」；多加一行 → 「兩邊都改」
  - 沒有紀錄，裝過後來已移除的舊規則檔且沒改過 → 「會刪除」；改過 → 保留
  - 專案的檔全是 CRLF、內容沒改 → 沒有任何檔列在「你改過」
  - 有紀錄，使用者把某檔改回更舊的模板內容 → 列為「你改過」，不當成沒改
  - 紀錄裡被寫入 `../外面的檔` 或範圍外的路徑 → 忽略並警告，該檔不出現在任何動作清單
  - `--dry-run` 後，專案所有檔案的內容與清單不變
  - 新專案的安裝清單沒有 `CLAUDE.md`、`README.md`、`LICENSE`、`scripts/`、`tools/`、`hooks/tests/` 與任何實際報告
- **注意**：Git Bash 不會轉換從標準輸入傳給 git 的 `/d/…` 路徑，所以先進到專案目錄、只傳相對路徑

### 階段 3: 寫入、備份、版本紀錄 ✅
- **依賴**：階段 2
- [x] 確認後才寫，預設「否」。順序：備份 → 新增與更新 → 刪除 → 最後寫 `template.lock`；備份失敗就中止
- [x] 備份只放這次會被改或刪的檔，在 `.claude-backups/<時間>/old/`；`.claude-backups/` 裡放一份內容為 `*` 的 `.gitignore`
- [x] 保留檔案原本的執行權限；檔案整批複製，不逐檔開程式
- [x] `--take <檔案>`（可重複）：只對指定檔改用模板版，先備份；檔案不歸模板管就拒絕
- [x] `settings.json` 或 `.claude/hooks/` 有檔落在「兩邊都改」→ 結尾第一行警告「新的 hook 可能沒有生效」，附兩份檔的位置
- [x] 結尾印：做了什麼、怎麼還原、要重開 Claude Code session、到專案跑 `/task-status`
- **預估**：撰寫約 1 分鐘；測試來回沒有依據
- **驗收**：
  - 不存在的路徑、確認後 → 建立並裝好；資料夾打錯字、回答 n → 資料夾沒有被建立
  - 使用者改過的 `agents/planner.md`，模板也改了 → 專案那份一個 byte 都不變，新版在 `.claude-backups/<時間>/new/`
  - 衝突過一次、模板沒再改 → 下次列在「你改過」；模板又改 → 再列一次「兩邊都改」
  - 使用者自己加的 `.claude/skills/my-skill/SKILL.md` → 更新後不變，即使同一批有檔案被清掉
  - `.mcp.json`、`.env`、`settings.local.json`、`CLAUDE.md`、`README.md`、`taskmaster-data/`、`context/quality/我的報告.md` → 前後內容相同；把 `.mcp.json` 設成不可讀，更新照樣成功
  - 沒改過的檔被更新 → `old/` 有原內容，複製回去就還原
  - `.claude/worktrees/` 內有 `.env` → 不會出現在備份裡
  - 使用者刪掉的 command → 更新後仍不存在；`--take` 後回來
  - `.claude/skills` 是指到專案外的符號連結 → 專案外沒有任何檔被改
  - 連跑兩次 → 第二次印「已是最新」，不建備份、`template.lock` 不變
  - 寫到一半中斷後重跑 → 結果與一次跑完相同，沒有檔被誤列為「你改過」
  - `template.lock` 內沒有來源網址與絕對路徑
- **注意**：這是唯一會刪使用者專案檔案的階段，審查時逐條看刪除條件

### 階段 4: 根目錄的補充 ✅
- **依賴**：階段 3
- [x] `scripts/lib/gd-extras.sh`：搬入現有 `update-template.sh` 的 `.gitignore` 補行與 `docs/` 舊檔名改名；`.vscode/` 沿用 `scripts/lib/vscode-live-server.sh`。三項都要出現在預覽、都先備份
- [x] 沒有 `.gitignore` → 放模板那份，去掉只跟模板有關的行。已有 → 只補缺少的 `.claude/` 開頭的行與 `.claude-backups/`，接在檔尾；缺 `.mcp.json` 那行時只提醒、不加，因為有些團隊會刻意提交它
- [x] 不再產生 `settings.local.json`：現在的複製腳本會覆寫既有的那份，而且預設允許專案裡所有 MCP。先 grep 確認沒有 hook 依賴它存在
- [x] 把 `run-tests.sh` 裡對應的案例搬進 `scripts/gd-extras.test.sh`（`run-tests.sh` 那邊階段 6 才刪）— 驗證：`bash scripts/gd-extras.test.sh`
- **預估**：撰寫約 1 分鐘；測試來回沒有依據
- **驗收**：
  - `.gitignore` 是 CRLF 且檔尾沒換行 → 原內容一個 byte 都不變，補的行也是 CRLF；重跑不重複
  - `.worktreeinclude` 已存在 → 不變
  - `.vscode/settings.json` 有註解 → 不變，印出手動要加的那行
  - `docs/` 新舊檔名都在 → 兩份都不動；只有舊檔 → 改名並更新連結；`--dry-run` → 不改名
  - 既有的 `settings.local.json` → 內容不變
  - 根目錄留著沒改過的舊版 `scripts/update-template.sh` 與 `.mcp.json.linux.example` → 清掉；改過的或自己寫的 `scripts/deploy.sh` → 保留

### 階段 5: 每台電腦安裝一次 ✅
- **依賴**：階段 1
- [x] 先查官方文件與 `claude mcp add --help`、`claude mcp get --help`，確認參數、同名時的行為、Windows 要不要 `cmd /c`，記進「發現與決策」
- [x] `scripts/lib/gd-setup.sh`：先列出會做的每一件事與完整指令，問過才執行；兩部分分開問
- [x] 裝 `gd`：在 `~/.local/bin/` 放一個小啟動檔，內容只有模板位置與「從 `origin/main` 取出 `gd.sh` 執行」，模板停在舊分支也能用。該目錄不在 PATH → 印出要加的那行，不改使用者的 shell 設定
- [x] 啟動檔記的模板位置一律是主目錄（`git worktree list --porcelain` 的第一筆），不是執行時所在的 worktree，因為 worktree 之後會被刪。用 `bash <(git show …)` 執行時沒有腳本位置可推，改從目前資料夾找，並確認它是模板 repo；不是就停下說明
- [x] Windows 另放 `gd.cmd`，讓 PowerShell 與 cmd 也能打 `gd`；裡面寫死 Git Bash 的位置，因為 PowerShell 的 `bash` 可能是 WSL。`D:\…` 路徑由 `gd.sh` 轉換
- [x] 設定 MCP：`claude mcp add --scope user`，名稱固定 `context7`、`playwright`、`firecrawl`。檢查同名時在空的暫存目錄執行，並丟掉輸出，因為內容可能有金鑰
- [x] 金鑰（`context7` 選填、`firecrawl` 要不要必填先查文件）：可以直接輸入（畫面不顯示）、略過，或由使用者指定一份既有的 `.mcp.json` 搬過來。只有使用者指定時才讀那份檔，只取這三個名稱的設定，不印內容、不改原檔。含金鑰的設定用 `claude mcp add-json --scope user <名稱> -` 從標準輸入傳，金鑰不進命令列參數，也就不會出現在程序清單
- [x] 金鑰只存在 Claude Code 的使用者設定，不寫進模板資料夾或專案。重跑 `--setup` 時，已有的項目可選「保留」（預設）或「更換金鑰」，只顯示有沒有設定、不顯示內容；設定檔別人也讀得到時提醒收緊權限
- [x] 檢查 Playwright 找不找得到瀏覽器；找不到就說明並印出安裝指令，使用者同意才執行
- [x] `scripts/gd-setup.test.sh`：用假家目錄與假的 `claude` 指令 — 驗證：`bash scripts/gd-setup.test.sh`
- **預估**：撰寫約 1 分鐘；測試來回沒有依據
- **驗收**：
  - 回答 n → 假家目錄沒有新檔，`claude mcp add` 沒被呼叫
  - 已有 `context7`、沒有 `playwright` → 只新增 `playwright`；輸出不含既有設定的內容
  - `firecrawl` 的金鑰選「略過」→ 其他兩個照常設定，印出之後補金鑰的指令
  - 指定既有的 `.mcp.json` → 三個名稱的設定搬進電腦層級，其他名稱不搬並列出名稱；原檔不變；畫面與暫存目錄都找不到金鑰字串
  - 已有 `firecrawl`、選「更換金鑰」→ 只換這一項，其他設定不變；畫面不出現新舊金鑰
  - 跑完後在模板資料夾與專案裡搜尋測試用金鑰 → 找不到
  - 找不到瀏覽器、回答 n → 不下載，印出指令，其餘設定照常完成
  - 沒有 `claude` 指令 → 仍裝好 `gd`，印出之後要自己跑的三行，正常結束
  - PATH 上已有別的 `gd` → 不覆寫，提示用 `--name <別名>`；已有的是我們裝的 → 更新
  - 重跑一次 → 沒有重複設定
  - 模板的工作區沒有 `scripts/gd.sh`（停在舊分支）→ `gd --dry-run` 仍可執行；第一次安裝用 `bash <(git show origin/main:scripts/gd.sh) --setup` 也能完成，分支不變
  - 從模板的 worktree 執行 `--setup`，再刪掉該 worktree → `gd --dry-run` 仍可執行
  - 假的 `claude` 記下收到的參數 → 參數裡沒有測試用金鑰，標準輸入裡有
  - Windows CI：從 PowerShell 執行 `gd.cmd 'D:\…\含 空格' --dry-run` → 印出預覽，目標沒有變更
- **注意**：Git Bash 會把參數 `/c` 改成 `C:\`，呼叫 `cmd /c` 時要關掉路徑轉換；測試檢查假 `claude` 收到的仍是 `/c`

### 階段 6: 換掉舊腳本 ✅
- **依賴**：階段 4、階段 5
- [x] 刪除 `scripts/copy-template.{sh,ps1}`、`scripts/update-template.{sh,ps1}`、`scripts/lib/vscode-live-server.ps1`
- [x] `run-tests.sh`：刪掉兩節 `update-template`、一節 `copy-template.sh`，與 `vscode-live-server` 節裡接舊腳本和 ps1 的案例；「真的建一個新專案」那組改用 `GD_REF=HEAD` 的 `gd.sh`，連同 ELK 那條線加的斷言一起保留；`_changed_rule` 的對應列同步改
- [x] `sync-ui-sources.test.sh` 第 12 組移到 `gd.test.sh`；`template-ci.yml` 的沙箱實跑改用 `gd`，該 job 抓完整歷史；沒有其他 `.ps1` 時移除 PowerShell 語法 job
- [x] 改說明文字：`README.md`（開新專案、更新既有專案）、`CLAUDE.md`（四條連帶檢查改成「改 `gd-engine.sh` 的受管範圍」）、`WORKFLOW.md`、`hooks/README.md`、`task-status.md`、`verify.md`、`project-docs/SKILL.md`、`KNOWN-GAPS.md`、`tools/…/README.md`
- [x] 改程式裡的字：`session-start.sh` 註解、`overview.sh` 的「跑 update-template 補齊」、`check-counts.sh` 與 `sync-ui-sources.sh` 註解；`context/learned/2026-12-28-copy-fallback-…` 的 `files:` 加上 `gd-engine.sh`
- [x] 驗證：`bash scripts/gd.test.sh`、`bash .claude/hooks/tests/run-tests.sh "初始化狀態"`、`bash .claude/hooks/tests/run-tests.sh "vscode-live-server"`、`bash .claude/scripts/check-counts.sh`
- **預估**：撰寫約 1 分鐘；測試來回沒有依據
- **驗收**：
  - grep `copy-template|update-template` → 只剩歷史紀錄（`context/`、`qa-history/`、`plans/`、README 版本記錄）與 `gd-engine.sh` 的清理清單
  - `gd` 建出的新專案開 session → 出現 `/task-init` 提示，不出現風格庫同步提醒
  - `WORKFLOW.md` 不再說 `settings.json` 會整份蓋掉，改寫成新行為；仍建議個人設定放 `settings.local.json`
- **注意**：`session-start.sh` 靠專案沒有 `scripts/sync-ui-sources.sh` 判斷「不是模板 repo」；`gd` 不裝根目錄 `scripts/`，這個前提要有測試

### 階段 7: 移除 .mcp.json 範本 ✅
- **依賴**：階段 6
- [x] 刪除 `.mcp.json.linux.example`、`.mcp.json.windows.example`
- [x] 依下表改引用；`MCP_CONFIGS.md` 改寫成：`gd --setup` 設好的三個、需要時才裝的（`pencil` 隨它的編輯器擴充元件安裝）、怎麼用 `claude mcp add` 新增、專案的 `.mcp.json` 優先於電腦層級設定
- [x] 驗證：`bash .claude/scripts/check-counts.sh`、`bash scripts/gd.test.sh`
- **預估**：撰寫不到 1 分鐘；測試來回沒有依據
- **驗收**：
  - 下表「要改」的每一處都不再提範本；「要保留」的每一處都沒有 diff
  - `gd` 建出的新專案放入 `.mcp.json` → `git add -A` 後不在追蹤清單
  - README 的 MCP 一節只列實際會用到的，不再有 `brave-search`、`github`、`memory`、`sequential-thinking`

| 要改 | 要保留 |
|---|---|
| `README.md`：快速開始的複製步驟、更新分類表、目錄樹、MCP 一節 | `.gitignore` 的 `.mcp.json` |
| `.claude/guides/MCP_CONFIGS.md`、`.claude/README.md` 的兩行說明 | `.worktreeinclude` 的 `.mcp.json` |
| `.claude/agents/ui-builder.md` 第 23 行：改說「電腦層級或專案設定的名稱要是 `playwright`」 | `commands/worktree.md`、`worktree-orchestration/SKILL.md`：說的是使用者自己的 `.mcp.json` |
| `.claude/skills/e2e-testing/browser-check.md` 第 55 行：同時提電腦層級設定，仍不准自己改 | `security-scan/SKILL.md`：說的是掃描對象 |
| `.gitignore` 的 `!.mcp.json.*.example`；`run-tests.sh` `_changed_rule` 的 `.mcp.json.*` | `context/`、`plans/`、`qa-history/` 的歷史紀錄 |

### 階段 8: 實測與整套驗證 ✅
- **依賴**：階段 7
- [x] 請使用者指定一個既有專案，複製到暫存目錄，只對複本跑 `--dry-run` 與實跑；逐一看「兩邊都改」與「會刪除」是否合理。真實專案由使用者自己決定何時更新
- [x] hook 整套跑一次（放背景），把實際案例數寫回 `README.md` 與 `hooks/tests/README.md`；再跑 `check-counts.sh --tests <案例數>`
- [x] 問過使用者後推上去開 PR，看三個平台的 CI；合併前再問一次
- **預估**：Windows 整套約 50 分鐘（`run-tests.sh` 檔頭的紀錄）；其餘沒有依據
- **驗收**：
  - 複本更新後，不歸模板管的檔案內容與更新前全部相同
  - 複本再跑一次 → 「已是最新」
  - CI 全綠，含 Windows、macOS 的 `gd` 測試
  - 記下複本在 Linux 的耗時與 CI 上 Windows 的耗時，寫進「發現與決策」

### 這次不做

自動合併兩邊的修改、選擇裝哪一版、把專案退回舊版模板、圖形介面、一次更新多個專案、自動改 PATH、自動更新（每次都由使用者打指令）、改寫使用者現有的 `.mcp.json`、做成 Claude Code 外掛。

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| 新專案與更新 | 先切到模板目錄，再選兩支腳本之一 | 在哪都打 `gd <專案路徑>`，自動分辨 |
| 模板停在舊分支 | 不聲不響裝到舊版 | 一律用最新的 main；抓不到會問 |
| 專案裝的是哪一版 | 查不到 | `.claude/template.lock` 有記 |
| 自己改過的模板檔 | 直接被蓋掉，只能從備份找 | 保留，新版放旁邊供比較 |
| 模板移除的舊檔 | 手動刪，或 `--prune` 連自己加的一起刪 | 只清模板裝過而且沒改過的 |
| MCP | 每個專案複製範本、填金鑰 | 每台電腦設定一次，所有專案共用 |
| Windows 與 Linux 的邏輯 | 兩份要手動同步 | 同一份 |

## 發現與決策

- 2026-12-30 耗時：真實專案複本（6243 個檔）在 Linux 預覽 1.6 秒、更新 3.1 秒、重跑 2.4 秒。Windows 沒有單獨量更新的耗時，只知道四份 `gd` 測試在 CI 共約 11 分鐘
- 2026-12-30 PR #3 由使用者合併進 main（100f258）

- 2026-12-29 **sh 與 ps1 收成一份**：hook 在 Windows 本來就要 Git Bash，PowerShell 只需要安裝時產生的 `gd.cmd`
- 2026-12-29 **舊的四支腳本直接移除，不留轉呼叫**：留著要多維護四個檔，而且舊的 `--prune`、`--claude-only` 意思對不上。git 歷史找得回來
- 2026-12-29 **指令名用 `gd`**（使用者決定，取自 GUNDAM）：oh-my-zsh 的 git 外掛把 `gd` 設成 `git diff` 的別名，所以安裝時會檢查，並可用 `--name` 換名
- 2026-12-29 **兩邊都改時保留使用者的**：代價是新的 hook 接線可能沒生效，所以 `settings.json` 與 `hooks/` 有衝突時特別警告
- 2026-12-29 現況補充：`copy-template` 會覆寫既有專案的 `settings.local.json`、`README.md`、`LICENSE`、`.gitignore`（目標非空、回答 y 之後）；新設計都不會
- 2026-12-29 現況補充：`update-template` 的備份打包整個 `.claude/`，包含 `worktrees/`，裡面可能有 `.env` 複本；新的備份只放會變動的檔
- 2026-12-29 現況補充：`.claude/logs/.gitignore` 兩支腳本都沒帶，專案的日誌可能進版控；納入受管範圍後解決
- 2026-12-29 現況補充：`sync-ui-sources.test.sh` 不在 CI 裡，所以 `copy-template.ps1`、`update-template.ps1` 在 CI 只檢查過語法，沒有實跑過
- 2026-12-29 相關的坑：`learned/2026-12-28-copy-fallback-prunes-destination.md`（不可對目標依樣式刪除；本設計只刪內容比對得上的檔）、`2026-12-28-windows-reuseaddr-and-msys-paths.md`、`2026-11-09-test-sandbox-branch-name-…`（測試裡 `git init` 要指定分支名）
- 2026-12-29 **安裝方式使用者已確認**：每台電腦 `--setup` 一次，之後打 `gd`
- 2026-12-29 **三個待確認事項使用者已決定**：兩邊都改時保留專案那份；舊的四支腳本直接移除；三個 MCP 都預設設定。紀錄在 `qa-history/2026-12-29-163257-gd-command.md`
- 2026-12-29 查 `claude mcp add-json --help`（2.1.358）：`<json>` 填 `-` 會從標準輸入讀，所以金鑰不必放在命令列
- 2026-12-29 查證（2.1.358，假家目錄實測）：`claude mcp add`／`add-json` 遇到同名回 1、不覆寫；`claude mcp get` 會印出金鑰，所以輸出全丟；在 Claude Code session 裡（環境變數 `CLAUDE_CODE_CHILD_SESSION`）`add-json … -` 會被拒絕，所以 `--setup` 會跳過 MCP 段，要在一般終端機跑
- 2026-12-29 查證：context7 金鑰選填；firecrawl 沒有金鑰也能啟動但功能較少；Playwright MCP 預設用系統的 Google Chrome。Windows 是否仍需要 `cmd /c` 沒有確認，照原範本保留
- 2026-12-29 量測（Linux）：查完 521 個 commit 的歷史約 0.12 秒；新專案預覽全程約 0.7 秒，裝 411 個檔
- 2026-12-29 其他進行中的計畫沒有相同的 PRD 情境編號
- 2026-12-29 **預設設定三個 MCP**（使用者要求裝好模板就能用）：context7、playwright 有 agent 寫死名稱，firecrawl 給 `deep-research` 與 `/ui-style`。不預設 `github`（改用 `gh`）、`brave-search`（內建網路搜尋可用）、`memory` 與 `sequential-thinking`（模板沒有任何地方用到）
- 2026-12-29 「不讀 `.mcp.json`」的例外只有一個：使用者在 `--setup` 指定要從哪一份搬設定
