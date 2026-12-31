# Session: 2026-12-30

**開始時間:** 約 14:10
**最後更新:** 16:42
**專案:** claude-GUNDAM-zh-tw（開發模板本身）
**主題:** 規劃專案 lint／CI／PR 檢查／新版提醒，並用 `gd` 更新第一個真實舊專案

---

## 我們在建構什麼

讓規則由程式強制，不只是寫給 AI 看：新專案啟動時裝基本 lint、擋不必要的註解、產生該專案自己的 CI；`/verify` 遇到 lint error 就 FAIL；critical 沒驗證就擋下開 PR／MR；開始對話時提醒模板有新版。

這次只完成規劃，**還沒開始實作**。另外實際用 `gd` 把模板更新到一個公司舊專案（下稱專案 A）。

---

## 確認有效的部分（含證據）

- **模板 README 升 v6.2、分支清理、12-29 審查報告** -- 確認方式: PR #5、#6 已合併
- **兩份計畫** -- 確認方式: commit `3082663`、`f0ecca9`、`3250cc1`，已推上 GitHub；重疊檔只有 `run-tests.sh`、`README.md`
- **`gd` 更新專案 A 到 `39f040e`** -- 確認方式: 414 個模板檔有 412 個與模板相同，其餘 2 個為預期差異；再跑 `gd --dry-run` 顯示「沒有要變更的檔」；已 fast-forward 合進專案 A 的開發分支
- **查新版的做法可行** -- 確認方式: 不帶憑證 `git ls-remote` 0.59 秒；`--filter=tree:0` 抓 main 歷史 0.93 秒、376 KB
- **hook 耗時（Linux）** -- 確認方式: 實測改一個檔約 0.1 秒、送訊息約 0.14 秒；外部程式數分別為 19 與 33（其中 23 個是 `grep`）

---

## 未成功的部分（及原因）

- **`gd --setup` 裝 Chrome** -- 失敗原因: `ERROR: cannot install on rhel distribution - only Ubuntu and Debian are supported`。所以畫面截圖與 E2E 目前不能用
- **`git add .claude/template.lock`** -- 失敗原因: 專案 A 的 `.gitignore` 有 `.claude/*`，要用 `git add -f`；`gd` 沒有提醒

---

## 尚未嘗試的方法

- RHEL 裝 Chrome：`sudo dnf install -y https://dl.google.com/linux/direct/google-chrome-stable_current_x86_64.rpm`（新版不一定支援 RHEL 8）
- Windows 上 hook 變慢：先減少子程序，仍慢再把最常執行的幾支改用 Node

---

## 檔案當前狀態

| 檔案 | 狀態 | 備註 |
|------|------|------|
| `.claude/taskmaster-data/plans/adhoc-2026-12-29-lint-starter.md` | 計畫完成 | 5 階段，2、3、4 可平行，未實作 |
| `.claude/taskmaster-data/plans/adhoc-2026-12-30-pr-gate-update-notice.md` | 計畫完成 | 4 階段，2、3 可平行，未實作 |
| 專案 A 的開發分支 | 模板已更新 | `/task-status` 還沒測；是否已推上遠端未確認 |

---

## 已做的決策

- **不做「裝與沒裝」的 12 次實測** -- 原因: 已決定要裝
- **`/verify quick` 也跑 lint** -- 原因: 不跑的話 CI 才會發現
- **critical 沒驗證就擋（含草稿），standard 只在事後提醒，commit 不擋** -- 原因: 擋住高風險，不打斷開發
- **看不出等級時，程式檔超過 2 個才提醒** -- 原因: 減少誤報
- **GitHub MCP 與網頁開 PR 這版不管** -- 原因: 公司用自架 GitLab，網頁操作 hook 也擋不到
- **PR、CI 功能要同時支援 GitLab** -- 原因: 公司專案都在 GitLab
- **專案 CI 依該專案產生，不複製模板自己的 CI** -- 原因: 性質不同，由專案自己維護
- **不必要的註解列為正式檢查，舊註解只登記不擋** -- 原因: 只靠文字規則，AI 仍會寫
- **暫不包成 plugin** -- 原因: 帶不了 `rules/`，約 312 處路徑要改，也不能取代 `gd`
- **允許清單維持現狀** -- 原因: 一直詢問會打斷開發

---

## 阻礙與待解決問題

- `gd` 三個改善點要不要併入計畫，待使用者決定：`template.lock` 被忽略時提醒、RHEL 給正確的 Chrome 指令、列出仍提到已刪檔案的文件
- 專案 A 的 `CLAUDE.md`、`backend/README.md`、`design/README.md` 仍指到已刪除的規則檔
- GitLab CI 語法、`glab` 旗標、push option 名稱未查官方文件，已排在實作前先查
- 公司 GitLab runner 能不能連外網裝套件未知
- 手冊 artifact 的「成效沒有數據」「CI 範本」兩段不準確，實作完一起更正

---

## 確切的下一步

1. 專案 A：開新的 Claude Code 跑 `/task-status`，正常就刪掉 `chore/update-template`
2. 本 repo 在 `feat/project-lint-ci` 上：先問 `gd` 三個改善點要不要併入，再**依序**做兩份計畫的階段 1（都改 `run-tests.sh`，不能平行），commit 後開 worktree 平行做後續階段
