# 交接：刪除只防專案外（`RM_STATE_GATE`）

更新：2026-12-29。計畫在 `adhoc-2026-12-28-boundary-gate.md`，分支 `feat/project-boundary-gate`，任務模式 critical。

**現況：功能寫完、相關測試通過，但安全審查找到 4 個 HIGH 還沒修，不能合併。** 整套測試還沒跑。

## 在另一台機器（VM）接手

```bash
git clone https://github.com/bheadwei/claude-GUNDAM-zh-tw.git
cd claude-GUNDAM-zh-tw
git switch feat/project-boundary-gate
bash --version && jq --version     # 要 bash 4 以上、jq 1.7.1 以上
```

**clone 帶不過去、所以寫在這裡的事：**

- **使用者的固定要求**：回覆用繁體中文、白話、先講結論；commit 訊息不加 `Co-Authored-By`；決策用 `AskUserQuestion` 一次一題
- **測試節奏**：每階段只跑自己那節，審查者不跑測試，整套留到最後跑一次
- **開 PR、合併、推 `main` 都要先問使用者**
- **commit 要逐檔 `git add`，不要 `git add .`**：原本那台用 `.git/info/exclude` 擋掉 `sessions/`、`context/quality/*`、`coordination/handoffs/*`，新的 clone 沒有這份設定，而 repo 是公開的
- **任務模式要重設**：寫程式前把 `critical` 寫進 `.claude/taskmaster-data/.current-task-mode`

**VM 是 Linux 時**：與 `cygpath`、junction、短檔名有關的測試會略過或走不同分支，M5（UNC 路徑）與 Windows 路徑的修正在 VM 上驗不到，要靠 CI 的 Windows job。

## 接手第一步

1. 讀 `.claude/context/security/security-infrastructure-auditor-2026-12-28-1821.md`：每個漏洞都有指令、行號、修法
2. 先把報告裡的指令加成測試（`run-tests.sh` 的「專案外刪除」「rm 檔位 project」兩節，用現成的 `dsx <期望> <工具> <指令>…`），確認會失敗
3. 改 `lib/delete-scope.sh`、`lib/rm-state-gate.sh`，再跑下面四節

```bash
bash .claude/hooks/tests/run-tests.sh 專案外刪除
bash .claude/hooks/tests/run-tests.sh "檔位 project"
bash .claude/hooks/tests/run-tests.sh "rm 權限"
bash .claude/hooks/tests/run-tests.sh "全體 hooks"
```

四節互不相依，可以同時跑。「rm 權限」節原有案例的期望值一條都不能改。

## 還沒做的

### 安全審查（都是「該問卻不表態」，沒有錯誤放行 `allow`）

| 編號 | 問題 |
|---|---|
| H1 | PowerShell 的 `cmd /c rd`、`powershell -Command`、`bash -c` 沒檢查 |
| H2 | `find … -delete` 不在段首就看不到：續行、`then`／`do` 後面、`$(…)` 裡、`time find` |
| H3 | 「除了 `.git` 全刪」被當成有篩選條件，清空專案根不會問 |
| H4 | 變數在 `if`／`for`／`read`／`export` 重設後仍用舊值（strict 也有，是舊問題） |
| M1–M3 | 變數值裡的萬用字元、PowerShell 未加引號的值、引號或 heredoc 判斷錯位 |
| M5、M6 | 反斜線開頭的 UNC 路徑；scratchpad 目標逐一開行程會逾時 |
| L1–L4 | 見報告 |

M4（`git worktree remove --force`、`npx rimraf`）不在計畫範圍，記進 `KNOWN-GAPS.md` 即可。

### 品質審查（報告不進版控，內容抄在這裡）

- **逾時等於放行**：`project` 下 `rm` 150 個目標跑 39 秒，超過 hook 上限 30 秒。`rm-state-gate.sh` 對每個目標開子行程跑 `_rm_subst`；改用 `REPLY` 回傳，或目標超過 20 個就先回 ask
- **`find / -delete`、`find ~ -delete` 是 ask，`WORKFLOW.md` 寫的是拒絕**：讓 `_ds_find_gate` 也做 `_ds_disaster` 判斷
- **「被問的原因寫進 hooks.log」那條測試，功能壞掉也會過**：改成比對 `delete gate [project] ask`
- 小問題：`ds()` 沒開 `set -u`；`project` 下 `git -C . commit -m "rm old"` 會多問；`delete-scope.sh` 的區塊分隔註解不符合 `coding-style.md`

### 修完之後

1. 再派一次 `security-infrastructure-auditor` 複審（只審修正的 diff）
2. 整套測試跑一次（放背景，很久），更新 `README.md`、`WORKFLOW.md`、`hooks/tests/README.md` 的案例數，跑 `check-counts.sh --tests <數字>`
3. 用 `copy-template.sh` 建一個新專案，驗計畫階段 3 的驗收句
4. 把切換說明給使用者。**切到 `project`、刪 `settings.local.json` 的 deny 都由使用者自己做，AI 不代改**

## 確認有效的

2026-12-28 本機（Windows Git Bash）：專案外刪除 77/0、檔位 project 64/0、rm 權限 86/0、全體 hooks 33/0（通過／失敗）。
一次刪 20 個目標約 3–5 秒。

## 試過不行的

- gitdir 與主 checkout 路徑直接比字串：一邊可能是 8.3 短檔名。要一起過 `cygpath -m -l`
- 每階段用 `run-tests.sh --changed`：`hooks/lib/*` 會被對應成整套，直接指定節名
- `settings.json` 的 deny 寫 `Bash(rm -rf /*)`：`*` 比對任意字元，會連專案內的絕對路徑一起擋死，而且 hook 蓋不過 deny

## 其他三條線（都從 `main` 的 968c0b1 切出）

| 分支 | 狀態 | 還缺 |
|---|---|---|
| `claude/fix-ci-windows-failures-0f878c` | 完成（15d20de），已 push | 開 PR 或手動啟動 CI，確認 Windows 真的變綠 |
| `claude/doc-diagram-svg-f0b0e7` | 完成（d4e55e4），已 push；最後一批審查修正只跑測試、沒再審 | 確認 GitHub 上的顯示與新的 CI 檢查 |
| `claude/pstack-integration-plan-e01675` | 只有研究筆記（26230a6），已 push：該分支的 `.claude/context/planning/research-2026-12-28-pstack.md` | 使用者決定 A–E 收哪幾項，才寫計畫 |

- **建議合併順序**：CI 修復先，其他再跟上。每次合併後案例數都要重算
- **會衝突的檔**（2026-12-29 用 `git merge-tree` 兩兩試合併）：CI 修復＋架構圖 → `README.md`；架構圖＋本分支 → `plans/INDEX.md`；CI 修復＋本分支沒有衝突。解衝突派 `conflict-resolver`
- **CI 不會因為 push 分支而跑**：只有推 `main`、開 PR、或手動啟動（`gh workflow run template-ci --ref <分支>`）才會。跑一次約 2 小時 50 分
- **專案地圖 ELK 排版**（`adhoc-2026-12-17-overview-elk-layout.md`）未開始：跟 CI 修復都改 `overview.sh`，等它合併再開
- CI 修復時發現但沒修：`copy-template.sh`／`.ps1` 會把既有專案的 `.claude/settings.local.json` 覆寫成空白，原本的權限設定會遺失

### pstack 五項修正（等使用者選，選完才寫計畫）

| 代號 | 內容 |
|---|---|
| A | 審查要列出「可以刪掉的程式」，並清理一次 |
| B | 嚴重問題要寫出具體怎麼出錯，寫不出來就不擋進度 |
| C | 重複犯的錯優先用型別、lint 或測試擋，不只留文字提醒 |
| D | 沒有測試的驗收條件，AI 先自己實際執行並附結果，做不到才問使用者 |
| E | 用兩個問題判斷測試有沒有用：功能弄壞時會不會失敗、只改內部寫法時會不會照樣通過 |

那個 session 的建議：五項都收，先做 A＋B，再做 C＋E；D 會改 `verify.md`，等架構圖合併後再做。
