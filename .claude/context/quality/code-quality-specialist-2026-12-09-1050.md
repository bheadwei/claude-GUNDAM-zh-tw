---
agent: code-quality-specialist
date: 2026-12-09-1050
area: quality
target: feat/attention-notify 階段 3（e0d77b6..2466c58）：擴充套件改名、classify.ts、漂移測試
severity: medium
status: resolved
---

# 階段 3 審查：PASS，無 CRITICAL／HIGH

## TL;DR
改名沒有程式碼漏網（URI handler authority 取自 `extensionCtx.extension.id`，動態），Output log 不含本文，漂移測試不會誤綠。
MEDIUM 1、LOW 3，記為技術債帶進階段 4／5。（agent 環境不能寫檔，本報告由主模型依其回報補寫。）

## 範圍
- **檢查目標**: `git diff e0d77b6..2466c58`（10 檔：`tools/vscode-claude-attention/{package.json,README.md,src/*.ts,test/*.mjs}`、`.claude/hooks/tests/run-tests.sh`）
- **觸發原因**: standard 任務的階段審查（plan `adhoc-2026-12-08-attention-raise-window` 階段 3）
- **參考資料**: plan 階段 3 驗收

## 發現

### 🔴 Critical / High
- 無

### 🟡 Medium
- 沒有測試守住 `src/` 不再出現 `terminalNotification`，`extension.ts` 的串接（getSetting → readRaiseConfig → shouldRaise → log）沒有測（需 `vscode` 模組）→ 階段 4 加 grep 型測試

### 🟢 Low / Info
- `tools/vscode-claude-attention/AGENTS.md:22`、`CHANGELOG.md` 殘留 `terminalNotification.*` → 階段 5 處理這兩個檔
- 漂移測試只驗本文字串有被引號包住出現在 `classify.ts`，不驗對應的 Category、不驗標題 `Claude Code · ` → 階段 4 補標題比對
- Output log 對非 Claude 通知（OSC 9，title=`Terminal`）也寫一行 `category=none`；log 寫在 `skipWhenActive` early return 之前，被略過的通知也記 `shouldRaise=true` → 階段 4 接拉視窗時一起決定順序
- `_changed_rule` 新規則在 `*.md` 之後：改該目錄 `.md` 走 NONE，符合預期

## 建議的後續 Agent
- 無

## 度量
- 檢查檔案數: 10
- 通過: 4 個指定審查面向 | 警告: MEDIUM 1、LOW 3 | 失敗: 0
- 未重跑測試（實作者已跑：`npm test` 15/0、`run-tests.sh attention-notify` 86/0）
