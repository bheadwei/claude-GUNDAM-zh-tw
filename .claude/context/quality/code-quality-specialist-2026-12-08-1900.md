---
agent: code-quality-specialist
date: 2026-12-08-1900
area: quality
target: attention-notify 階段 2（PermissionRequest 標記）
severity: medium
status: findings
---

# attention-notify 階段 2：無 CRITICAL／HIGH，1 項文件漏同步

## TL;DR
- 競態、殘留標記、解析、session_id 清理、settings 接線都沒找到 >80% 的問題；attention-notify 節 83 項全過。
- MEDIUM：`.claude/guides/WORKFLOW.md:232` 還寫舊字串「需要你回應」，與腳本不一致。

## 範圍
- 檢查目標：attention-notify.sh、tests/run-tests.sh（attention-notify 節）、settings.json、hooks/README.md、.gitignore、worktree-orchestration SKILL.md
- 只跑 `run-tests.sh attention-notify`

## 發現

### Critical / High
無。

### Medium
- `.claude/guides/WORKFLOW.md:232` — 仍寫「→『需要你回應』」，實際已是「需要你確認」／「有問題要你回答」。README 說設定步驟的唯一來源是 WORKFLOW.md，這份最該同步 → 改成兩句新本文與 q／p 判斷。

### Low / Info
- 標記只在 PermissionRequest 寫入、Notification 讀取，且每次 permission_prompt 之前都有一次 PermissionRequest 覆寫，所以 6 秒內答掉的 q 殘留不會污染下一次 Bash 確認（最後一筆為準，測試已覆蓋）。
- 殘餘風險（信心低、不列 HIGH）：若同一個 AskUserQuestion 等超過 60 秒後 Claude Code 再發一次 permission_prompt，會變成「需要你確認」。
- async 寫檔延遲對 6 秒間隔可忽略；tool_name 用最左比對，tool_input 內的 JSON 字串引號是跳脫過的，不會誤命中。
- 時間相依測試已處理：`an_aged` 跨秒重試，60 秒邊界不會偶發失敗。

## 度量
- 檢查檔案數: 6（+WORKFLOW.md 交叉檢查）
- 通過: 83 | 失敗: 0
