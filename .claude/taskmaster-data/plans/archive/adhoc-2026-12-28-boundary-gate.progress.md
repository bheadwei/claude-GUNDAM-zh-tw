# 交接：刪除只防專案外（`RM_STATE_GATE`）

更新：2026-12-29。計畫在 `adhoc-2026-12-28-boundary-gate.md`，分支 `feat/project-boundary-gate`，任務模式 critical。

**現況：審查發現都修完，Linux 整套 2030／0。只差 CI 的 Windows 測試，通過後就能開 PR。**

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

## 還沒做的

1. CI 跑過 Windows（要等 `claude/fix-ci-windows-failures-0f878c` 先合併，否則 Windows 本來就是紅的）
2. CI 的案例數若與 2030 不同，更新 `README.md`、`WORKFLOW.md`、`hooks/tests/README.md`
3. 切到 `project`、刪 `settings.local.json` 的 deny 都由使用者自己做，AI 不代改

## 審查紀錄

- 2026-12-28 安全審查：4 HIGH（報告 `context/security/security-infrastructure-auditor-2026-12-28-1821.md`）→ 已修
- 2026-12-29 安全複審：N1–N12，1 HIGH（報告同目錄 `…-2026-12-29-1051.md`）→ 已修
- 2026-12-29 品質重驗：N1–N12 確認修好；新報 bash 4.0–4.3 空陣列中斷 → 已改，這行修正沒再審

## 確認有效的

2026-12-29 Linux VM（bash 4.4）：專案外刪除 215/0、檔位 project 132/0、rm 權限 104/0、全體 hooks 51/0、整套 2030/0（約 6 分鐘）。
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
| `claude/pstack-integration-plan-e01675` | 只有研究筆記（26230a6），已 push：該分支的 `.claude/context/planning/research-2026-12-28-pstack.md` | 無，接手分支是 `feat/pstack-five-fixes` |

- **建議合併順序**：CI 修復先，其他再跟上。每次合併後案例數都要重算
- **會衝突的檔**（2026-12-29 用 `git merge-tree` 兩兩試合併）：CI 修復＋架構圖 → `README.md`；架構圖＋本分支 → `plans/INDEX.md`；CI 修復＋本分支沒有衝突。解衝突派 `conflict-resolver`
- **CI 不會因為 push 分支而跑**：只有推 `main`、開 PR、或手動啟動（`gh workflow run template-ci --ref <分支>`）才會。跑一次約 2 小時 50 分
- **專案地圖 ELK 排版**（`adhoc-2026-12-17-overview-elk-layout.md`）未開始：跟 CI 修復都改 `overview.sh`，等它合併再開
- CI 修復時發現但沒修：`copy-template.sh`／`.ps1` 會把既有專案的 `.claude/settings.local.json` 覆寫成空白，原本的權限設定會遺失

### pstack 五項修正

分支 `feat/pstack-five-fixes`：A、B、C、E 已完成；D 會改 `verify.md`，等架構圖合併後再做。計畫在該分支的 `adhoc-2026-12-29-pstack-five-fixes.md`。
- 2026-12-30 CI run 52506865273 全部通過（含 Windows 8 份），階段 3 完成
