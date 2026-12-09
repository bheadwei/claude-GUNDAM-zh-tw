---
agent: code-quality-specialist
date: 2026-12-09-1057
area: quality
target: feat/attention-notify 階段 4（2466c58..5ad3708）：raise-window.ps1、raise-windows.ts、extension.ts 接線、標題漂移測試
severity: medium
status: resolved
---

# 階段 4 審查：PASS，無 CRITICAL／HIGH

## TL;DR
ps1 逐項檢查沒有語法或 PowerShell 陷阱問題（自動變數、單元素陣列、IntPtr 比較、try 內 exit、stdout 最後一行 JSON），注入面安全。
MEDIUM 3：catch 沒帶錯誤訊息、error／PowerShell 失敗不退回 deep link、連續通知沒有 in-flight 去重。主模型裁決三項都修（加一輪小修，不重審）。（agent 未落檔，本報告由主模型依其回報補寫。）

## 範圍
- **檢查目標**: `git diff 2466c58..5ad3708`
- **觸發原因**: standard 任務的階段審查（plan `adhoc-2026-12-08-attention-raise-window` 階段 4）
- **參考資料**: plan 階段 4（2026-12-09 改寫版）

## 發現

### 🔴 Critical / High
- 無

### 🟡 Medium
- `media/raise-window.ps1` catch 只輸出 `method:"error"`：公司電腦 Add-Type 被 CLM／AppLocker 擋時看不出原因 → JSON 加 `error` 欄位（例外型別＋截短、濾成 ASCII 的訊息），TS log 寫出
- `src/raise-windows.ts` `createRaiser`：只有 `none` 退回 deep link，`error` 與 execFile 失敗不退回 → Add-Type 被擋的環境功能全失效
- 沒有 in-flight 去重：Notification 與 Stop 幾乎同時到會並行兩個 PowerShell，合成兩次 Alt、`openExternal` 兩次

### 🟢 Low / Info
- `command` 用裸字 `powershell.exe`，CreateProcess 先找 cwd → 可改用 `%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe`
- `matches` 只回報最後一個 hint 的命中數，診斷可能誤導
- ps1 只有靜態測試（VM 無 PowerShell），PR 描述要寫明僅在使用者 Windows 以探針驗過
- 未測：execFile 同步拋錯、`method:"error"` 的 log、並行兩次呼叫

## 建議的後續 Agent
- 無

## 度量
- 檢查檔案數: 7
- 通過: 5 個指定審查面向 | 警告: MEDIUM 3、LOW 4 | 失敗: 0
