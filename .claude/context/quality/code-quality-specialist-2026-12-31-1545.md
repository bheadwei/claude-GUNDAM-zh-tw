---
agent: code-quality-specialist
date: 2026-12-31-1545
area: quality
target: git diff be1af6d..0ffa48f（pr-gate.sh、pre-tool-use.sh、pr.md、cases/pr-gate.sh）
severity: low
status: resolved
---

# PR／MR 閘門階段審查：第 2 輪複審通過，剩 LOW

## TL;DR
第 2 輪複審（0ffa48f..7157983）：上一輪 HIGH 與 MEDIUM 1–5 已修好，無新 CRITICAL／HIGH，可以合併。
下方「發現」是第 1 輪原文；複審結果與剩餘 LOW 見文末。

## 範圍
- **檢查目標**: 上列 diff
- **觸發原因**: 階段 2 審查
- **參考資料**: plan adhoc-2026-12-30-pr-gate-update-notice.md（be1af6d 版）。依指示未跑整節測試，只在暫存目錄做最小重現

## 發現

### Critical / High
- `.claude/hooks/lib/pr-gate.sh:249,294`、`.claude/hooks/pre-tool-use.sh:240-241` — [HIGH] git 失敗或 lib 載不到時放行，hooks.log 與畫面都沒有訊息。
  Evidence: 用假 git 讓 `git grep` 回 128，critical 分支、無紀錄跑 `gh pr create --fill` → 無輸出，hooks.log 只有 `pre-tool: Bash gh pr create --fill`。
  同類：第 249 行 `git diff base...src` 失敗（例如 shallow clone 找不到 merge base）直接 `return 1`；第 294 行 `git grep` 的結束碼沒看；source 失敗被 `2>/dev/null || true` 吞掉。
  → 這幾處放行前 `log "pr gate: <原因>，放行"`（git grep 結束碼 1 是沒有命中，不算失敗），補一個案例。

### Medium
- `.claude/hooks/lib/pr-gate.sh:454` — `git checkout`／`switch` 用 `return 0` 整個退出：
  (a) `git push && git checkout main`、`git push; git switch -` 會丟掉前面那次推送的提醒（規格只說「前面有」）；
  (b) `git checkout -- package-lock.json && gh pr create` 在 critical、無紀錄時放行，但路徑還原並沒有換分支。皆已重現。
  → 改成只讓之後的段落判斷不了（break），帶 `--` 的路徑還原略過。
- `.claude/hooks/lib/pr-gate.sh:341` — 來源是別的分支時讀目前 checkout 的 `.last-verify`。在 worktree 驗過、從主 checkout 跑 `gh pr create --head <該分支>` 會被擋並說「沒有驗證紀錄」（程式碼判讀，未重現）；訊息的下一步也沒提要到那個 worktree。
- `.claude/hooks/lib/pr-gate.sh:400` — `URL="$(gh pr create --fill)"` 放行（已重現；不加引號的版本會擋）。`bash -c` 同。階段 4 的 KNOWN-GAPS「包在引號裡」要明寫這個形式。
- `.claude/hooks/tests/cases/pr-gate.sh`「前面有 git switch → 放行」— 當下紀錄有效，拿掉 switch 處理也照樣通過，是空測試。應在無紀錄的 critical 分支上測。
- `.claude/hooks/tests/cases/pr-gate.sh` — 「前面有 merge／rebase／cherry-pick／pull」只測了 commit；「純數字 wbs_task 不比對」沒有案例。

### Low / Info
- `pr-gate.sh:396-404` — `(cd /別處 && ls); (gh pr create)` 第二個子 shell 沿用第一個的目錄而放行；`pushd src; popd; gh pr create` 放行。皆已重現。
- `pr-gate.sh:107-117` — `winpty gh pr create`、`sudo gh pr create` 放行（winpty 在 Windows Git Bash 常見）。
- `pr-gate.sh:231-235` — 任務編號如 `3.2` 會對到「bash 3.2 相容」這類 commit 訊息，舊的歸檔 critical plan 可能造成誤擋。符合規格字面，屬規格風險。
- `pr-gate.sh:417,495` — 未證實：bash 4.0–4.3 在 `set -u` 下展開空陣列可能中止整支 hook，連後面的 rm_gate 也不跑。本機只有 4.4。`rm-state-gate.sh` 有用 `${a[@]+...}` 防這件事。

## 實作者的五點決定
1. `--base "$BASE"` 當成沒指定：可接受。目標非預設分支時可能把別人的 critical plan 算進來（誤擋方向），應記 KNOWN-GAPS。
2. 目標分支找不到 → 放行：合理（規格「找不到基底」），但應寫 log。
3. 純數字 wbs_task 不比對：合理，但比規格寬、也與 pr.md 2b 不同，需記進「發現與決策」並補案例。
4. 來源是別的分支不看模式檔：合理。
5. 同指令有開 PR／MR 就不另印 push 提醒：合理。

## 其他查核
- 指令內容：沒有 eval；分支名只以 `refs/...` 前綴傳給 for-each-ref；提醒與 deny 內容只含驗證過的值與 repo 內名稱。
- `.last-verify` 欄位順序、SCOPE 與 verify.md 一致；pr.md 流程不會被自己的閘門擋死。
- bash 最低需求是 4（README），`local -A` 不算問題。jq 用法簡單；Windows 未實跑。
- 一般指令：只有預篩命中（含 git…push，或 gh…pr 加 create／new）才載入。

## 建議的後續 Agent
無（未達「有風險行為完全沒測試」的 handoff 門檻）

## 度量
- 檢查檔案數: 4
- 通過: 3 | 警告: 1 | 失敗: 0

## 第 2 輪複審（0ffa48f..7157983）

| 上一輪 | 結果 | 查法 |
|---|---|---|
| HIGH 出錯放行沒 log | 已修 | git diff／git grep 失敗、lib 載不到都有 log 與案例（讀碼） |
| M1 checkout／switch 提早退出 | 已修 | 重現：push 後切分支仍提醒；`checkout -- <檔>` 照擋 |
| M2 讀錯 `.last-verify` | 已修 | 讀碼與案例 |
| M3 `"$(gh pr create)"` | 已修 | 重現：deny，含巢狀與換行 |
| M4 switch 空測試 | 已修 | 改在無紀錄的 critical 分支上 |
| M5 缺案例 | 已修 | merge／rebase／cherry-pick／pull、純數字 wbs_task |

案例是否會因功能壞掉而失敗：讀碼判定，沒有做突變、沒跑整節。

### 剩餘（LOW，不擋合併，複審未發現 CRITICAL／HIGH）
- `pr-gate.sh` `_prg_expand`：`"$(…)"` 裡再用單引號寫 `$(gh pr create)`（例 `git commit -m "$(printf '%s' '用 $(gh pr create) 開')"`）會誤擋。已重現。
- `pr-gate.sh` `_prg_expand`：`"\\$(gh pr create)"`（偶數個反斜線）bash 會執行，卻放行；`cases/pr-gate.sh:259` 把它列為應該沒有輸出，期望寫反了。已用 bash 確認會執行。
- `pr-gate.sh` `_prg_lead`：`sudo -n gh pr create`、`sudo -g <群組> gh …` 放行（`-n` 被當成吃值的旗標）。已重現。
- `"$(cd /tmp && ls) $(gh pr create)"` 放行（與上一輪的相鄰子 shell 同類，未修）。
- `_prg_expand` 耗時：200 行含 `$(` 的內文 0.17 → 0.43 秒；需逐個切段的最壞情況 100 個 1.6 秒（Linux）。Windows 開行程慢很多，數量大時可能逼近 30 秒逾時（未實測）。
- `pr-gate.sh` 檔頭「因此放行的會在 hooks.log 留原因」說得太滿：`cd $D`、`--head "$B"` 等按設計放行的沒有 log。
