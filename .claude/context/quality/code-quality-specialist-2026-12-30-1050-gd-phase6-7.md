---
agent: code-quality-specialist
date: 2026-12-30-1050
area: quality
target: a537772..4c99c7a（gd 階段 6、7）
severity: medium
status: findings
---

# gd 階段 6、7 審查：通過，0 CRITICAL／HIGH、5 MEDIUM、3 LOW、3 CUT

## TL;DR
舊腳本與 `.mcp.json` 範本都清乾淨了，CI 的 `templating` job 沒找到會因環境失敗的地方，測試不碰真實家目錄。
建議合併前順手修 M1～M4：都是「照說明或提示做，得不到說的結果」，各改一兩行。
沒有跑測試套件。M2～M4、L2 用暫存資料夾與假家目錄重現；Windows、macOS、GitHub runner 沒有實測，靠讀程式判斷。

## 規格合規

| 驗收 | 結果 |
|---|---|
| 舊腳本名稱只剩歷史紀錄與清理清單 | 達成。另外只出現在測試的假資料，合理 |
| 新專案開 session 出現 `/task-init`、不出現風格庫提醒 | 有測試（run-tests.sh「初始化狀態」節），也有對照組，不是空跑 |
| WORKFLOW 不再說 settings.json 會整份蓋掉 | 達成 |
| 「要改」都不再提範本、「要保留」沒有 diff | 達成 |
| 新專案放入 `.mcp.json` 後 `git add -A` 不追蹤 | 行為成立（已重現），但沒有直接的測試，見 M5 |
| README 的 MCP 一節只列實際會用到的 | 達成 |

沒有多做。PowerShell 語法 job 保留、測試用 commit 編號、案例總數未更新，依主模型裁決不列。

## MEDIUM

- **M1** `README.md:30-32` — 寫「已經有就不用 clone」，接著就跑 `bash scripts/gd.sh --setup`。既有使用者的 clone 還沒有這個檔，會得到 No such file。計畫「使用方式」表第 2 列有給這種情況的指令，README 漏了。
  修法：補一行 `git fetch origin main && bash <(git show origin/main:scripts/gd.sh) --setup`
- **M2** `README.md:44` — `gd D:\projects\my-app` 在 PowerShell 可用，在 Git Bash 反斜線會被 shell 吃掉。已重現：預覽的目標變成 `<目前資料夾>/D:projectsmy-app`，回答 y 就裝到錯的地方。上一節才叫 Windows 使用者開 Git Bash。
  修法：寫成 `gd 'D:\projects\my-app'`，兩種 shell 都能用
- **M3** `.claude/scripts/overview.sh:1682` — 提示「跑 gd 補齊」，但有版本紀錄的專案缺這個檔時，gd 會當成使用者刪的、不補回。已重現：印「你刪掉的，不補回」與「已是最新」，檔案仍不在。
  修法：改成 `gd <專案路徑> --take .claude/scripts/overview-scan.sh`（沒有紀錄時也可用）
- **M4** `.claude/hooks/session-start.sh:392-393,401` — 註解說「gd 帶來新版畫面 → 背景產生一次」，靠 `-nt` 比修改時間。gd 從 `git archive` 取檔並用 `tar -xpf`（`gd-engine.sh:586`）保留時間，裝好的檔是模板 commit 的時間，不是安裝時間。專案只要在那個 commit 之後產過地圖，就不會重產，使用者開 session 仍看到舊畫面，要等下次寫 wbs、計畫或程式碼。已重現時間與 `-nt` 的結果。`run-tests.sh:4451` 用 `touch 2099` 所以測不到。
  修法：`copy_files` 放 `stage/` 時加 `-m`（用安裝時間），並補一個案例
- **M5** `.github/workflows/template-ci.yml:263` — 階段 7 驗收「`.mcp.json` 放入後不進版控」沒有直接測試；`gd-extras.test.sh:101` 只驗 `.gitignore` 有這一行。
  修法：把 `.mcp.json` 加進這步建立的檔與 `want_ignored`。已有間接測試，不建 handoff

## LOW

- **L1** `CLAUDE.md:27`、`WORKFLOW.md:265` — 「已進 main」不夠準確：gd 取的是 `origin/main`，只在本機合併、還沒推上 GitHub 的也裝不到。修法：改成「已推上 GitHub 的 main」
- **L2** `MCP_CONFIGS.md:47` — `-e` 只說放在 `--` 前面。放在名稱前面時，claude 2.1.358 會把名稱當成環境變數而報錯（已重現）。修法：寫「放在 `<名稱>` 後面、`--` 前面」，附完整一行
- **L3** `README.md:71-80` — 表格沒提 gd 會把 `docs/` 兩個舊檔名改名並更新連結，也沒提「你刪掉的模板檔不補回」。兩者預覽都會列出。修法：各補一列

## CI 與測試隔離（沒有發現問題）

- `templating`：抓完整歷史；用 `git rev-parse HEAD` 的編號，PR 的合併 commit 也成立；寫入前先建 `.claude/sessions`；找不到內容不同的舊版會明確失敗，不會空跑
- `gd`、`hooks` job 是淺歷史：新專案不查歷史；既有專案那組的檔內容不同於模板，淺歷史只多一行警告
- `gd.test.sh` 第 11 組與 `run-tests.sh` 都用假家目錄，並在裡面設 `safe.directory`；`USERPROFILE`、`GD_TEMPLATE` 都清掉
- 刪掉的案例（.gitignore 補行、docs 改名、.vscode 接線、目標原有檔不變、根目錄 scripts 不帶）在 `gd-extras.test.sh`、`gd.test.sh`、`gd-engine.test.sh` 都有對應

## CUT

- [CUT] `scripts/lib/vscode-live-server.sh:11-13,25,43` 的 `--dry-run` 選項，連同 `run-tests.sh:5502-5507` 兩組案例 — 唯一的呼叫端 `gd-extras.sh:155` 不傳它，只剩測試在用
- [CUT] `scripts/lib/gd-extras.sh:16` 的 `!\.mcp\.json\.` 樣式 — 模板 `.gitignore` 已經沒有這一行，永遠比不到
- [CUT] `run-tests.sh:1481`「新專案沒有 CLAUDE_TEMPLATE.md」— 模板已無此檔，gd 只裝模板有的檔，恆真；`gd.test.sh` 第 11 組也驗了整個根目錄清單

## 建議的後續 Agent
無
