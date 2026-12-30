---
agent: code-quality-specialist
date: 2026-12-29
area: quality
target: scripts/lib/gd-engine.sh、scripts/gd-engine.test.sh、.claude/context/devteam/.gitkeep
severity: medium
status: findings
---

# gd 階段 2 審查：通過，3 個 MEDIUM、4 個 LOW、1 個 CUT

## TL;DR
沒有 CRITICAL／HIGH。沒找到「改過的內容」被分到 update 或 delete 的情況。
階段 3 寫入前先修 M1；M2 要決定規則。沒有跑測試套件，用暫存資料夾的最小重現驗證。

## MEDIUM
- M1 gd-engine.sh:165 — 檔名含 tab 沒略過，清單錯位，符號連結保護失效（已重現 update 與 add 兩種）
- M2 gd-engine.sh:280 — 有紀錄時，從備份放回的已移除模板檔，下次又被列為刪除（已重現；符合共同規格第 6 點）
- M3 gd-engine.test.sh — 檔名含換行、CR、tab 沒有測試；空檔、只有 CR 的檔也沒有

## LOW
- L1 gd-engine.sh:177 — 有不能讀的資料夾時，find 的其他錯誤被一起略過
- L2 gd-engine.sh:143 — 上層資料夾不能進入時，當成專案不存在，全部列為新增（已重現）
- L3 gd-engine.sh:99、127 — tr、sed 沒設 LC_ALL=C，macOS 遇到不合法位元組會中止（未在 macOS 實測）
- L4 gd-engine.sh:279、292 — 模板只改檔名大小寫時，大小寫不分的檔案系統會先刪舊檔、新檔不裝，下次才補（只看程式路徑）

## CUT
- 區塊分隔標題：gd-engine.sh:18、69、88、138、221、300；gd-engine.test.sh:38

## 建議的後續 Agent
無
