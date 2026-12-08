---
agent: code-quality-specialist
date: 2026-12-08-1540
area: quality
target: feat/attention-notify 未 commit 改動（.claude/hooks/attention-notify.sh、settings.json 接線、run-tests.sh 新節、相關文件）
severity: low
status: resolved
---

# attention-notify 階段審查：通過，無 CRITICAL／HIGH

## TL;DR
attention-notify.sh 的輸出 JSON、控制碼清理、計時檔路徑、正則取欄位、同步效能、接線、文件都通過。
唯一 LOW（tests/README 寫 41、單跑本節印 59）經主模型查證是既有的「單跑節通過數灌水」問題，41 才是本節真實案例數，不改。
（agent 當時沒落檔，本報告由主模型依其回報補寫。）

## 範圍
- **檢查目標**: `.claude/hooks/attention-notify.sh`、`.claude/settings.json`、`.claude/hooks/tests/run-tests.sh` attention-notify 節、`.claude/hooks/README.md`、`.claude/guides/WORKFLOW.md`、`README.md`、`.claude/hooks/tests/README.md`、`.gitignore`、`.claude/skills/worktree-orchestration/SKILL.md`
- **觸發原因**: standard 任務的階段審查（plan `adhoc-2026-12-08-attention-notify` 階段 2–4）
- **參考資料**: plan「發現與決策」中的階段 1 實測結論

## 發現

### 🔴 Critical / High
- 無

### 🟡 Medium
- 無

### 🟢 Low / Info
- `.claude/hooks/tests/README.md` 涵蓋範圍表寫本節 41 例、單跑本節印 59 → 差的 18 例是既有問題：bash 4.4 上單跑節會連帶執行「handoff 注入」「handoff 自動歸檔」兩節本體（並印 `eval: syntax error near unexpected token '}'`）。41 正確，不改
- C locale 下資料夾名裡的 C1 控制字元（U+0085、U+009C）不被 `[[:cntrl:]]` 清掉；需惡意資料夾名才觸發，不列問題

## 建議的後續 Agent
- 無

## 度量
- 檢查檔案數: 10
- 通過: 7 個指定審查面向全過 | 警告: 1（LOW，已查證非問題） | 失敗: 0
- `run-tests.sh attention-notify`：全過；`check-counts.sh`：725 項一致
