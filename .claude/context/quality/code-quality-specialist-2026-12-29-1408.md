---
agent: code-quality-specialist
date: 2026-12-29-1408
area: quality
target: e367c24（verify.md、pr.md、skill-compliance/README.md）
severity: high
status: findings
---

# /verify「沒有測試的驗收先實際執行」審查：寫入驗證結果的時序會讓失敗的驗收被沿用成 PASS

## TL;DR
HIGH 1：`.last-verify` 與「計畫 vs 實際」依文件順序寫在驗收比對之前，「待你確認」也沒有對應的結果值。
MEDIUM 1：pr.md 在對話找不到輸出時無法得知要重跑哪幾條。LOW 3。

## 範圍
- **檢查目標**: `git show HEAD`（e367c24），對照 plan「階段 5」
- **觸發原因**: standard 任務最後一階段審查
- **參考資料**: 無 7 天內相關報告；無待處理 handoff。依指示未跑測試（含 check-counts.sh、兩次實跑未驗）

## 發現

### Critical / High
- `.claude/commands/verify.md:126`（及 168-170、188-203） — `.last-verify` 寫在「步驟 1-7 與兩道關卡」之後，「計畫 vs 實際」緊接其後，兩者文件順序都在「Plan 驗收標準比對」之前。照做會先寫 `result=PASS`，實際執行才發現不符；`/pr` 2a 回 `REUSE: yes`。第 203 行「待你確認…確認後才算」也沒說何時問、未確認時 `RESULT`／`VERIFICATION` 寫什麼、使用者說不通過算什麼。 → 126-127 行改成「做完步驟 1-7、兩道關卡與『Plan 驗收標準比對』（含實際執行與使用者確認）」；203 行改成「有『待你確認』→ 先用 AskUserQuestion 逐條問完，任一不通過＝FAIL，之後才記下驗證」。

### Medium
- `.claude/commands/pr.md:155` — 「對話裡找不到就重跑那幾條」：找不到輸出時（新 session、compact 後、2a 沿用）不知道是哪幾條，`.last-verify` 也沒記。 → 改為「就從 plan 的驗收條目挑沒有對應測試的重跑」。

### Low / Info
- `.claude/tests/skill-compliance/README.md`「怎麼跑」的預設「全部」會跑到 15、16，與新段落「不要用 run-compliance.sh 在本 repo 裡跑」相衝，指令處未提示排除。
- 同檔新段落「16 是反向題（期望是不要報出東西）」與 16 列「（反向題）」重複，保留一處即可。另「反向題（03／06）」門檻清單未含 16（已另寫在 repo 外跑，不影響執行）。
- `.claude/commands/verify.md:216` — 「會動到正式環境或真的外部服務」排在「跑起來／操作一次」步驟之後，建議移到步驟前或在步驟 2 前註明先篩掉，避免照順序讀時先執行。

### 規格符合
階段 5 前三個勾選項內容都有對應；「呈現給使用者確認」舊句與「手動驗證步驟」已移除；引用的小節名稱（沒有測試的驗收：先實際執行、共用的執行資源）存在；14 列保留。未發現同一流程寫兩份。

## 建議的後續 Agent
無

## 度量
- 檢查檔案數: 3
- 通過: 2 | 警告: 1 | 失敗: 0
