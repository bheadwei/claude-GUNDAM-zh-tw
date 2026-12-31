---
wbs_task: "none"
slug: "pr-gate-update-notice"
created: "2026-12-30"
updated: "2026-12-31"
status: "✅ 完成"
archived: "2026-12-31"
current_phase: 4
mode: "standard"
files:
  - ".claude/hooks/lib/pr-gate.sh"
  - ".claude/hooks/lib/template-update.sh"
  - ".claude/hooks/pre-tool-use.sh"
  - ".claude/hooks/session-start.sh"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/hooks/tests/cases/**"
  - ".claude/hooks/tests/README.md"
  - ".claude/hooks/README.md"
  - ".claude/commands/pr.md"
  - ".claude/skills/worktree-orchestration/SKILL.md"
  - ".claude/guides/WORKFLOW.md"
  - ".claude/context/decisions/KNOWN-GAPS.md"
  - ".gitignore"
  - "README.md"
---

# 沒驗證就開 PR／MR 會被擋；模板有新版會提醒

## 為什麼做

`/pr` 會問要不要檢查，但直接跑 `gh pr create` 就繞過了，critical 任務也一樣；公司專案用內網自架的 GitLab，`/pr` 又只認得 `gh`。
另外，專案裝了模板之後，沒有任何地方會告訴使用者模板已經更新，要自己記得跑 `gd`。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無

## 怎麼做

**可平行**：階段 2、3（依賴都是階段 1，檔案不重疊；各用一個 worktree，合併時一次一個）

共同限制：不新增 hook 事件接線、不改 `settings.json`、不新增指令、不改 `verify.md`。
每階段只跑該階段列的節，審查者不跑測試；整套只在最後跑一次。
不要用 `--changed` 挑節：`hooks/lib/*` 在對應表裡一律是整套。

### 規格一：開 PR／MR 的檢查

以下「開 PR」包含 GitLab 的 MR，規則相同。

**結果**

| 這條分支的等級 | 有有效的驗證紀錄 | 沒有 |
|---|---|---|
| critical | 放行 | **擋下** |
| standard | 放行 | 放行，附一則提醒 |
| quick | 放行 | 放行，不出聲 |
| 看不出來 | 放行 | 程式檔超過 2 個 → 比照 standard；否則不出聲 |

commit 一律不管；一般的 `git push` 不擋，只有一種情況會提醒（見下方「一般的 `git push`」）。只改 `*.md` 或四個執行時產物目錄（`SCOPE`）的分支，沒有程式要驗，直接放行。

**怎麼知道等級**：取下列最高的一個。判準照 `pr.md` 2b，不看歸檔與否，所以 `/verify` 清掉模式檔也判得出來。

1. 這條分支動到的 plan 的 `mode:`，含 `archive/`。`status` 是 `⏳ 未開始` 的不算，否則只是把計畫 commit 進來也會被擋
2. plan 的 `wbs_task` 出現在分支的 commit 訊息裡。前後要有邊界，`v2.1`、`12.1` 不算 `2.1`
3. `.current-task-mode`，沒過期才算（沿用 `TASKMODE_TTL_HOURS`）

基底：指令指定的目標分支 → `origin/HEAD` → `main`。先用 `origin/<基底>`，沒有才用本機分支；本機分支常是舊的，會把別人已合併的 critical plan 算進來。

**有效的驗證紀錄**：`.last-verify` 同時符合下面三項。

- `result=PASS clean=yes`
- `suite` 是 `full` 或 `changed`；在 worktree 裡 `partial` 也算，因為那裡本來就不跑整套
- 紀錄的 sha 到要開 PR 的 commit 之間，`SCOPE` 以外沒有差異。**驗證後又改了程式碼並 commit → 失效**；只多了標 ✅、歸檔、報告的 commit → 仍有效

工作區沒 commit 的改動不看，它不會進 PR。只比內容、不比是不是祖先，所以只改 commit 訊息不必重驗。

**三種開法**

| | GitHub | GitLab（`glab`） | GitLab（只用 git） |
|---|---|---|---|
| 指令 | `gh pr create`、`gh pr new` | `glab mr create`、`glab mr new` | `git push` 帶 `-o`／`--push-option`（空格或 `=`）`merge_request.create` |
| 目標分支 | `--base`、`-B` | `--target-branch`、`-b` | `merge_request.target=<分支>` |
| 來源分支 | `--head`、`-H` | `--source-branch`、`-s` | 被推的那條，沒寫就是目前分支 |
| 草稿（照樣擋） | `--draft` | `--draft` | `merge_request.draft` |

短旗標兩邊意思不同（`gh` 的 `-b` 是內文，`glab` 的 `-H` 是來源專案），所以要分工具解析，不能共用一張表。

**各種寫法**（以 `gh` 為例，`glab` 相同）

| 寫法 | 處理 |
|---|---|
| `gh.exe`、前面有 `X=1`／`env`／`timeout 60`、`URL=$(gh pr create …)`、換行接續（`\` 與 PowerShell 的反引號） | 都認得，Bash 與 PowerShell 都管 |
| `cd <路徑> && gh pr create`、`(cd … && …)`、`Set-Location <路徑>; …` | 看那個路徑的 checkout。是別的專案 → 不管；路徑含變數、判斷不了 → 放行 |
| 前面有 `git -C <路徑> …` | 不影響，`gh`、`glab` 看的是目前目錄；`git -C <路徑> push -o …` 則看那個路徑 |
| 來源是別的分支 | 改看那條分支 |
| 同一條指令前面有 `git commit`／`merge`／`rebase`／`cherry-pick`／`pull` | hook 執行時還看不到新的 commit。critical → 擋，請拆成兩步；其他 → 比照沒有紀錄 |
| 前面有 `git switch`／`checkout` | 等級判斷不了 → 放行 |
| `--help`、`--dry-run`；`echo`、commit 訊息、heredoc 裡提到 | 不算開 PR |
| `--draft`、`--web` | 照樣算 |
| GitHub MCP 的 `create_pull_request`、`gh api`／`glab api`、網頁上開 | 這版不管，記進 `KNOWN-GAPS.md` |

**一般的 `git push`**（推完到網頁開 MR）：不擋，推送備份很常見。下面都成立才附一則提醒「這條分支是 critical，還沒有通過的驗證；開 MR 前先跑 `/verify pre-pr`」：

- remote 不是 `github.com`，分支是 critical，而且沒有有效的驗證紀錄
- 這個 commit 還沒提醒過（記在這個 checkout 的 `taskmaster-data/.pr-gate-warned`）
- 不是推 tag、不是刪遠端分支

先查便宜的（有沒有提醒過、remote 是哪裡），再算等級。成本只落在 `git push`，它本來就要等網路；不含 `push` 的指令不多開程式。
remote 網址可能帶憑證：只拿來取主機名，不進訊息、不寫 log。

**網頁上開 MR 擋不到。** 真正的強制點在 GitLab：專案有 CI，並勾選「Pipelines must succeed」，紅燈就不能合併。這道閘門只負責早一步發現。CI 範本由 lint 計畫負責。

**`/pr` 選哪個工具**：看 `origin` 的主機名。

| `origin` | 做法 |
|---|---|
| `github.com` | 用 `gh`，照現在的流程 |
| 其他，有 `glab` 而且已登入該主機 | `glab mr create` |
| 其他，沒有 `glab` 或沒登入 | 一般的 `git push`，把遠端回傳的開 MR 連結給使用者，並印出確認過的標題與內容讓他貼上 |

沒有 `glab` 時不用 push option 直接建立：push option 不能含換行，`/pr` 的多段內容放不進去。遠端沒回傳連結就只給專案網址（去掉憑證）與分支名。
`gh auth status` 失敗只影響 GitHub 那一列，不再讓整個流程停下。

**判斷不出來一律放行**：沒有 `jq`、不是 git repo、找不到基底、缺檔。只有「確定是 critical，而且確定沒有有效紀錄」才擋。

**擋下的訊息**要有：從哪裡判成 critical（plan 檔名或模式檔）、差在哪（沒有紀錄／上次是 FAIL／上次只跑部分測試／驗證後改了哪些檔，最多列 5 個）、下一步：

1. 跑 `/verify pre-pr`，有沒 commit 的改動先 commit 再跑
2. PASS 後重試同一條指令；走 `/pr` 會連把關鏈一起做
3. 等級判錯：請使用者決定，AI 不要自己改 `mode` 或關閘門

**逃生門**：`PR_GATE=off`（設定檔的 `env`，重開 session 生效）；立即生效的是既有的 `/suggest-mode off`。

### 規格二：模板新版提醒

**開對話時（前景，只讀本機檔、不連網）**

| 情況 | 做什麼 |
|---|---|
| 模板 repo 自己（`_IS_TEMPLATE_REPO`） | 什麼都不做 |
| 沒有 `.claude/template.lock` | 提醒「這個專案沒有版本紀錄，先跑一次 `gd`」，一天最多一次，不連網 |
| 快取說「你裝的是 L，落後 N 個 commit」，而且 L 仍是現在 lock 裡的編號，還沒提醒過 | 提醒一次，標成已提醒 |
| 距上次檢查滿 24 小時 | 先寫下檢查時間，再啟動背景檢查，不等它 |

**背景檢查**

1. `git ls-remote` 取 main 最新編號，跟 lock 相同 → 結束
2. 不同 → 只抓 main 的 commit 歷史到暫存資料夾（`--bare --filter=tree:0 --single-branch`），看 lock 的編號在不在歷史裡
3. 在 → 寫下落後幾個 commit；**不在 → 不提醒**，那是用 `GD_REF` 裝的或還沒推上 main 的版本
4. 任何一步失敗 → 不出聲，隔天再試

所以提醒是「前一次檢查的結果」，最快在下一次開對話時出現。

- **不卡住**：`GIT_TERMINAL_PROMPT=0`、`GIT_ASKPASS=`、`SSH_ASKPASS=`、`GCM_INTERACTIVE=never`、`-c credential.helper=` 加 `-c credential.https://github.com.helper=`（兩個都要，才不會碰到鑰匙圈）、低速中止照 `gd.sh` 的 `fetch_main`；有 `timeout` 指令再加 20 秒上限
- **快取檔**：主 checkout 的 `taskmaster-data/.template-update`，一行 `v1 <檢查時間> <lock 編號> <落後數或 -> <已提醒 0/1>`。放主 checkout 是因為模板版本屬於整個專案，每個 worktree 各查一次沒有意義
- **注入內容**只放 7 碼編號與數字，兩者都先驗格式；lock 其他內容不進對話
- **逃生門**：`TEMPLATE_UPDATE_CHECK=off`。測試用 `TEMPLATE_UPDATE_URL` 換成本機 repo、`TEMPLATE_UPDATE_SYNC=1` 改前景

提醒文字：`模板有新版（你的 abc1234，落後 12 個 commit）。請在這次回覆告訴使用者一次：到專案根目錄跑 gd --dry-run 可先預覽，跑 gd 更新。不要自己執行。`

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 共用檔先改好"]
    p1["測試入口與狀態檔登記"]
  end
  subgraph s2["階段 2 開 PR／MR 的檢查"]
    p2["認出開 PR／MR 的指令"]
    p3["等級與驗證紀錄判斷"]
    p4["/pr 流程對齊"]
  end
  subgraph s3["階段 3 新版提醒"]
    p5["背景檢查"]
    p6["開對話時提醒"]
  end
  subgraph s4["階段 4 文件與整套測試"]
    p7["說明、已知缺口、案例數"]
  end
  p1 -.-> p2 -.-> p3 -.-> p4 -.-> p7
  p1 -.-> p5 -.-> p6 -.-> p7
  class p1,p2,p3,p4,p5,p6,p7 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 測試入口與狀態檔登記 | 1 | `.claude/hooks/tests/run-tests.sh`, `.claude/hooks/tests/cases/**`, `.gitignore`, `.claude/skills/worktree-orchestration/SKILL.md` | 改 `cases/pr-gate.sh` → 只挑到 PR 閘門那節 |
| p2 | 認出開 PR／MR 的指令 | 2 | `.claude/hooks/lib/pr-gate.sh`, `.claude/hooks/pre-tool-use.sh`, `.claude/hooks/tests/cases/pr-gate.sh` | `glab mr create`、`git push -o merge_request.create` → 認得；`echo "gh pr create"` → 不算 |
| p3 | 等級與驗證紀錄判斷 | 2 | `.claude/hooks/lib/pr-gate.sh`, `.claude/hooks/tests/cases/pr-gate.sh` | critical plan 已歸檔、沒有紀錄 → deny |
| p4 | /pr 流程對齊 | 2 | `.claude/commands/pr.md` | critical 且沒有可沿用的紀錄 → 先跑 `/verify pre-pr` 再走把關鏈 |
| p5 | 背景檢查 | 3 | `.claude/hooks/lib/template-update.sh`, `.claude/hooks/tests/cases/template-update.sh` | lock 的 commit 不在 main 歷史裡 → 不提醒 |
| p6 | 開對話時提醒 | 3 | `.claude/hooks/session-start.sh` | 落後 2 個 commit → 下次開對話提醒一次，再開一次不提醒 |
| p7 | 說明、已知缺口、案例數 | 4 | `.claude/hooks/README.md`, `.claude/guides/WORKFLOW.md`, `.claude/context/decisions/KNOWN-GAPS.md`, `.claude/hooks/tests/README.md`, `README.md` | `check-counts.sh --tests <CI Ubuntu 的數字>` → exit 0 |

### 階段 1: 共用檔先改好，讓兩條線不互撞 ✅
- **依賴**：無
- [x] `run-tests.sh` 在「全體 hooks」那節之前加兩節，內容只有一行載入：「pre-tool-use.sh — PR 閘門（lib/pr-gate.sh）」載入 `cases/pr-gate.sh`、「session-start.sh — 模板新版提醒（lib/template-update.sh）」載入 `cases/template-update.sh` — 驗證：`bash .claude/hooks/tests/run-tests.sh --list`
- [x] 建兩個案例檔，先放一條會通過的案例
- [x] 「初始化狀態只看 project.json」那節用 `gd` 建的新專案有 lock，兩處執行 `session-start.sh` 都加 `TEMPLATE_UPDATE_CHECK=off`，測試才不會連外網
- [x] `.gitignore` 加 `.claude/taskmaster-data/.template-update*`、`.claude/taskmaster-data/.pr-gate-warned`；`worktree-orchestration` 狀態表加兩列：前者留主 checkout，後者跟著 worktree
- **預估**：Claude 約 2 分鐘
- **驗收**：
  - 把 `.claude/hooks/tests/cases/pr-gate.sh` 餵給 `--changed - --dry-run` → 挑到 PR 閘門那節，不是整套
  - 跑 `run-tests.sh 'PR 閘門' '模板新版提醒'` → 兩節都執行、失敗數 0
- **注意**：做完要先 commit 再開 worktree，否則兩條線拿不到這個入口

### 階段 2: 沒驗證就開 PR／MR 的檢查 ✅
- **依賴**：階段 1
- [x] 先查 GitLab 官方文件：`glab mr create` 的旗標與別名、三個 push option 的名稱、`glab auth status` 指定主機的寫法。跟規格不同就以文件為準，記進「發現與決策」；另查 push option 的值能不能含換行（`/pr` 不用 push option 的理由靠這點）
- [x] 在 `cases/pr-gate.sh` 寫失敗案例：真的 git repo、有 `origin/main`、critical plan 放 `archive/`
- [x] `lib/pr-gate.sh`：切段用 `cmd_split`；路徑、分支、push option 的值要回頭看原始指令，因為切段會清空引號內容。plan 用一次 `git grep` 從要開 PR 的 commit 讀，不逐檔開程式
- [x] `pre-tool-use.sh` 用 bash 內建字串比對先篩：有 `gh`＋`pr` 或 `glab`＋`mr`，而且有 `create`／`new`；或有 `git`＋`push`。都不符合就不載入這支。擋下排在 git 閘門與整套測試閘門之後、`rm_gate` 之前；**提醒先存著，等 `rm_gate` 沒有輸出才印**，一次只能輸出一個 JSON
- [x] 提醒用 `additionalContext` 加 `systemMessage`，不設 `permissionDecision`，免得跳過原本的權限確認
- [x] `pr.md`：critical 而且 `REUSE: no` → 先跑 `/verify pre-pr`（它會寫紀錄）再走把關鏈；開頭加一句「直接跑建立指令由 `lib/pr-gate.sh` 檢查」
- [x] `pr.md` 照「`/pr` 選哪個工具」改前置檢查、步驟 4、步驟 5（`gh pr checks` 只給 GitHub，GitLab 給 pipeline 頁面或 `glab ci status`）。查不到公開或私有時照舊當公開；不用會印出 token 的參數
- **預估**：Claude 約 12–15 分鐘，含測試來回
- **驗收**（`bash .claude/hooks/tests/run-tests.sh 'PR 閘門'`）：
  - critical plan 在 `plans/` 或 `archive/`、沒有 `.last-verify` → deny，訊息含 plan 檔名與 `/verify pre-pr`
  - `PASS clean=yes suite=full` 且 sha 是 HEAD → 放行；之後 commit `src/a.py` → deny，訊息列出 `src/a.py`；之後只 commit `taskmaster-data/wbs.md` → 放行
  - 紀錄是 `FAIL`、`clean=no`、主 checkout 的 `suite=partial` → 三者都 deny；worktree 裡的 `suite=partial` → 放行
  - standard、沒有紀錄 → 沒有 `permissionDecision`，`additionalContext` 含 `/verify`；模式檔是 quick → 沒有輸出
  - 看不出等級：改 3 個 `.py` → 提醒；改 2 個 → 沒有輸出；只改 `.md` → 沒有輸出
  - 分支只新增一份 `⏳ 未開始` 的 critical plan → 放行；本機 `main` 落後、critical plan 已在 `origin/main` → 不算這條分支的
  - `wbs_task: "2.1"` 的 critical plan：commit 訊息寫「2.1 登入」→ critical；寫「升到 v2.1」→ 不算
  - `X=1 gh pr create`、`URL=$(gh pr create --fill)`、`gh pr \`換行`create`、PowerShell 的 `gh pr create`、`gh pr create --draft` → deny
  - GitLab、critical、沒有紀錄：`glab mr create --fill`、`glab mr new --draft`、`git push -o merge_request.create`、`git push --push-option=merge_request.create -o merge_request.draft`、`git push -o "merge_request.create"` → deny；有效紀錄 → 放行；standard → 只提醒
  - `glab mr create -b release`、`git push -o merge_request.create -o merge_request.target=release` → 用 `release` 當基底；`gh pr create -b "說明"` → 基底不受影響
  - `glab mr list`、`glab mr create --help`、`echo "glab mr create"` → 沒有輸出
  - remote 是 `http://10.0.0.5/g/p.git`、critical、沒有紀錄：`git push` → 放行並附提醒；同一個 HEAD 再推 → 沒有輸出；新 commit 後再推 → 又提醒一次
  - 同上，但 remote 是 `github.com`、分支是 standard、紀錄有效、或推的是 tag → 沒有輸出
  - remote 是 `http://user:SECRET@10.0.0.5/g/p.git` → 輸出、`hooks.log`、狀態檔都沒有 `SECRET`
  - `cd "<worktree 路徑>" && gh pr create` → 讀那個 worktree 的紀錄；`cd <別的 repo> && …`、`cd $D && …` → 放行
  - critical 且紀錄有效時，`git commit -am x && gh pr create` → deny，訊息要求拆成兩步
  - `echo "gh pr create"`、`git commit -m "gh pr create 說明"`、`gh pr create --help`、`gh pr view` → 沒有輸出
  - `PR_GATE=off`、`.suggest-mode` 是 `off`、沒有 `origin` 也沒有 `main` → 放行
  - `pr-gate.sh` 的 `SCOPE` 那行跟 `verify.md`、`pr.md` 逐字相同
  - 用假的 PATH 記錄外部程式：`ls -la`、`git status` 的次數跟改之前一樣；`gh pr create` 全程不超過 20 個；已提醒過的 `git push` 最多多 8 個
  - 照 `pr.md` 走一次：`origin` 是內網 IP、沒有 `glab`、`gh` 沒登入 → 不停下，走 push 加連結那條（推到本機 bare repo，不碰真實專案）
- **注意**：pre-tool-use 開頭會把指令前 60 字寫進 `hooks.log`，這是既有行為；上面 `SECRET` 那條測的是 remote 設定裡的網址。「在不在 worktree」要看 `<root>/.git` 是不是檔案，不要用 `IN_WORKTREE`；`claude -w` 開的 session 裡它是 0（`KNOWN-GAPS.md`）

### 階段 3: 模板新版提醒 ✅
- **依賴**：階段 1
- [x] 在 `cases/template-update.sh` 寫失敗案例，用本機 bare repo 當遠端
- [x] `lib/template-update.sh`：被載入時只提供前景函式，直接執行時做背景檢查。模板網址只寫在這裡
- [x] `session-start.sh` 在 `_IS_TEMPLATE_REPO` 之後呼叫，要早於「尚未初始化」那個 `finish`。背景寫法照同檔的專案圖解段，輸出全部導掉
- **預估**：Claude 約 5–7 分鐘，含測試來回
- **驗收**（`bash .claude/hooks/tests/run-tests.sh '模板新版提醒'`）：
  - lock 落後 2 個 commit：第一次開 → 不提醒、快取寫下 2；第二次開 → 提醒，含 7 碼編號與「2」；第三次開 → 不提醒
  - 提醒之前先更新了 lock → 不提醒（快取記的是舊編號）
  - lock 等於 main 最新 → 不提醒；lock 的 commit 只在別的分支、或遠端根本沒有 → 不提醒
  - 沒有 lock → 提醒先跑 `gd`，同一天再開 → 不提醒，而且沒有啟動 git
  - 有 `scripts/sync-ui-sources.sh`（模板 repo）→ 不提醒、不建快取檔
  - 24 小時內再開 → 不啟動背景檢查；25 小時前查過 → 啟動
  - 遠端網址不存在 → 沒有提醒、`session-start.sh` 照常輸出合法 JSON、當天不再重試
  - 假的 `git` 睡 30 秒、不設 `TEMPLATE_UPDATE_SYNC` → 開對話的時間跟關掉檢查時相差不到 1 秒
  - lock 是 CRLF → 照樣讀得到編號；第二行寫 `commit --output=x` → 當成讀不到版本，不提醒，內容不出現在注入裡
  - 在 worktree 裡開 → 快取寫在主 checkout
  - `TEMPLATE_UPDATE_CHECK=off` → 不提醒、不建快取檔
- **注意**：`session-start.sh` 與它載入的檔要能在 bash 3.2 跑，取時間不能只靠 `printf '%(%s)T'`。Windows 的 `System32\timeout.exe` 是另一個程式，要先確認拿到的是 Git Bash 那支

### 階段 4: 文件、整套測試、PR ✅
- **依賴**：階段 2, 3
- [x] `hooks/README.md` 的檔案清單與兩支 hook 的說明；`WORKFLOW.md` 逃生門表加 `PR_GATE`、`TEMPLATE_UPDATE_CHECK`
- [x] `KNOWN-GAPS.md`：GitHub MCP、`gh api`／`glab api`、網頁開 PR／MR（強制點是 GitLab CI 加「Pipelines must succeed」）、寫在 git 設定裡的 `push.pushOption`、包在引號或 `bash -c` 裡的 `gh pr create`、plan 沒進版控而且模式檔已清掉時認不出 critical、hook 逾時等於放行
- [x] 整套測試跑一次（放背景）；開 PR、合併前都先問使用者；案例數以 CI Ubuntu 為準更新
- **預估**：Claude 約 3 分鐘，不含整套測試與 CI 的時間
- **驗收**：
  - 用 `gd` 建的新專案有 `lib/pr-gate.sh`、`lib/template-update.sh`，沒有 `hooks/tests/`；`scope_rules` 不用改
  - 既有專案跑 `gd` 後，`.gitignore` 多了 `.template-update*` 與 `.pr-gate-warned` 兩行
  - CI 的 Windows 工作裡這兩節通過
  - `check-counts.sh --tests <CI Ubuntu 的數字>` → exit 0

### 跟 `adhoc-2026-12-29-lint-starter.md` 的合併順序

| 共同的檔 | 各改哪裡 | 怎麼合 |
|---|---|---|
| `hooks/tests/run-tests.sh` | 這份：加兩節、改「初始化狀態」那節兩行。那份：`_changed_rule` 一行 | 位置不同，應可自動合併 |
| `README.md` | 這份：只改案例數。那份：補一句安裝說明 | 位置不同，應可自動合併 |

`verify.md`、`task-init.md`、`learned/README.md`、`templates/lint/**`、`template-ci.yml` 這份都不碰。

1. 兩份的階段 1 都改 `run-tests.sh`，**先後做、不要平行**，都 commit 之後才開 worktree
2. 這份的階段 2、3 與那份的階段 2、3、4 檔案不重疊，可以平行；同時最多 4 條線
3. 先合這份的兩條線，再合那份的，一次一個，每次照 `/verify` 的合併關卡
4. 兩份都合完、那份的階段 5 也做完，才做這份的階段 4，**整套測試兩份共用一次**

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| critical 任務直接跑 `gh pr create` | 開得出去 | 擋下，並寫出差什麼、下一步做什麼 |
| 驗證通過後又改了程式碼再開 PR | 沒有人發現 | critical 擋下並列出改了哪些檔 |
| standard 任務沒驗證就開 PR | 沒有提醒 | PR 照開，附一則提醒 |
| 在 GitLab 用 `glab` 或 push option 開 MR | 沒有檢查 | 跟 GitHub 一樣：critical 擋、standard 提醒 |
| critical 還沒驗證就推到 GitLab | 沒有提醒 | 照推，提醒開 MR 前先驗證 |
| 在 GitLab 專案跑 `/pr` | 只認得 `gh` | 有 `glab` 就直接建立，沒有就推送並給開 MR 的連結 |
| 模板有新版 | 要自己記得 | 開對話時提醒一次，寫出落後幾個 commit |
| 沒有版本紀錄的舊專案 | 不知道要先跑 `gd` | 開對話時提醒 |

## 發現與決策

- 2026-12-31 PR #9 合併（merge=4937147），CI 20 項全部通過，含 Windows；Ubuntu 實跑 2427 項。Windows 第一次跑時有 1 個測試只認 `/tmp/` 路徑，改成比對 git 回的路徑
- 2026-12-31 整套測試 2306 通過、0 失敗（Linux，8 份同時跑 135 秒）。文件裡的案例數等 PR 的 Ubuntu CI 出來再改；`svg-diagram` 測試在這台要用 Python 3.7 以上跑（系統 `python3` 是 3.6.8）

- 2026-12-31 **`glab` 與 push option 已查官方文件，規格的旗標表正確**：`glab mr create`／`mr new`，`-b/--target-branch`、`-s/--source-branch`、`--draft`（`--wip` 同義，也要認）、`-d` 是描述不是草稿、`-H` 是來源專案、`-h/--help`；`merge_request.create`、`.target`（11.10）、`.draft`（15.0）。push option 的值不能含換行；`glab auth status --hostname <主機>`
- 2026-12-30 **standard 的提醒會在 PR 開出去之後才被看到**：官方文件寫 `PreToolUse` 的 `additionalContext` 跟工具結果一起送達。要在開之前就看到，只能擋一次或跳確認，兩者都不是「只提醒」
- 2026-12-30 **不用 async hook 送提醒**：官方文件寫 async 的結果要等下一輪對話才送達，`-p` 模式結束時還會被砍掉，而且要多一個事件接線。改成背景查完寫快取，下次開對話時讀
- 2026-12-30 **不只比編號相不相同**：`GD_REF` 裝的版本跟 main 一定不同，光比相同與否會叫使用者裝回舊版。所以不同時再確認 lock 的編號在 main 歷史裡
- 2026-12-30 **現在的 `/pr` 在 critical 時不一定會寫驗證紀錄**：它直接走把關鏈，而把關鏈不寫 `.last-verify`。只加閘門不改 `pr.md`，照流程走的人會被擋，所以兩個要一起改
- 2026-12-30 **GitHub MCP 這版不管**：模板沒有附 GitHub MCP。要加時注意 `settings.json` 的 matcher：含 `.*` 就整串變成不錨定的正規表示式，`Edit` 會連 `NotebookEdit` 一起中，所以要另開一組，不能接在現有那串後面
- 2026-12-30 **測試案例放 `hooks/tests/cases/`**：全寫在 `run-tests.sh` 的話兩條線會改同一個檔，不能平行。這個資料夾不會裝到專案
- 2026-12-30 **已實測（Linux）**：repo 公開，清空 HOME 不帶憑證 `ls-remote` 成功，0.59 秒；`--bare --filter=tree:0` 抓 main 歷史 0.93 秒、376 KB；`gh pr new` 是 `gh pr create` 的別名
- 2026-12-30 `-c credential.helper=` 不會清掉 `gh` 設的 `credential.https://github.com.helper`；公開 repo 不需要憑證，實測沒有呼叫到它。要保險就改用 `-c credential.https://github.com.helper=`
- 2026-12-30 **使用者決定**：standard 事後提醒可以；critical 的草稿也擋；看不出等級照規格；GitHub MCP 不管
- 2026-12-30 **加上 GitLab**：使用者的公司專案都在內網自架的 GitLab（remote 是 IP），開發機沒裝 `glab`。只認 `gh` 的話，這道檢查在公司等於沒有作用
- 2026-12-30 **一般的 `git push` 只在 critical 提醒**：standard 也提醒的話，每次備份推送都會出現。critical 開發中每個新 commit 推一次仍會提醒一次，嫌吵就設 `PR_GATE=off` 或改成整條分支只提醒一次
- 2026-12-30 **還沒查證**：Windows 上的實際耗時；`glab` 的旗標與 push option 名稱是憑印象寫的，階段 2 第一步查文件；GitLab 實機（含內網 IP 主機、push 後回傳的連結）沒測
- 2026-12-30 其他進行中的計畫沒有相同的 PRD 情境編號
