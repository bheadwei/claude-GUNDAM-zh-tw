---
agent: code-quality-specialist
date: 2026-12-31-1522
area: quality
target: git diff 8784e80..9476058（模板新版提醒，階段 3）
severity: medium
status: findings
---

# 階段 3「模板新版提醒」審查通過，有 2 項 MEDIUM 安全性/測試、1 項 MEDIUM 測試、1 項 LOW

## TL;DR
無 CRITICAL／HIGH；階段 3 的驗收逐條達成，沒有多做。建議合併前順手修 SSH 未設 BatchMode。未跑測試。

## 範圍
- **檢查目標**: lib/template-update.sh、session-start.sh、tests/cases/template-update.sh
- **觸發原因**: 階段審查
- **參考資料**: adhoc-2026-12-30-pr-gate-update-notice.md 規格二與階段 3

## 發現

### Critical / High
- 無

### Medium
- `.claude/hooks/lib/template-update.sh:103` — 背景檢查沒有設 SSH 的 BatchMode（`scripts/gd.sh` 的 fetch_main 有）。使用者全域 git 設定有 `url."git@github.com:".insteadOf https://github.com/` 時會改走 ssh。最小重現（假 ssh 記參數）：`ssh -o SendEnv=GIT_PROTOCOL git@github.com git-upload-pack 'bheadwei/claude-GUNDAM-zh-tw.git'`，沒有 BatchMode。推論（未證實）：可能在終端機問 passphrase／主機金鑰，或經 ssh-agent 跳鑰匙圈解鎖。建議比照 fetch_main 設 GIT_SSH_COMMAND（BatchMode=yes）；BatchMode 擋不住 agent，若要完全不碰鑰匙圈可再限制 GIT_ALLOW_PROTOCOL=https:file（代價是這類使用者收不到提醒）。
- `.claude/hooks/tests/cases/template-update.sh:98` — 只斷言 credential.helper 與低速參數；GIT_TERMINAL_PROMPT、GIT_ASKPASS、SSH_ASKPASS、GCM_INTERACTIVE（lib:104）刪掉測試仍會過。讓記錄用的假 git 一併記下這些環境變數。
- `.claude/hooks/tests/cases/template-update.sh:39` — 「只提醒一次」只測到 24 小時內。把 lib:92 的 $seen 改成 0，隔天會重複提醒，現有案例不會失敗。補：已提醒＋時間設為 25 小時前 → 再開兩次都不提醒。

### Low / Info
- `.claude/hooks/lib/template-update.sh:70` — 快取時間在未來（時鐘曾調快、或內容被改成 999999999999）時 now - TU_T 為負，永遠不再檢查。已重現。改成 TU_T 大於 now 也算到期。
- 未驗證：bash 3.2 與 Windows Git Bash 只做靜態閱讀（printf %(%s)T 有 date 後備、空陣列展開與 timeout 偵測寫法正確）；Windows CI 屬階段 4。

## 建議的後續 Agent
- 無

## 度量
- 檢查檔案數: 3
- 通過: 驗收 11 項 | 警告: 4 | 失敗: 0
