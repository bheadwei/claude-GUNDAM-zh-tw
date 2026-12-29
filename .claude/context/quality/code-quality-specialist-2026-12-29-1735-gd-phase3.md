---
agent: code-quality-specialist
date: 2026-12-29-1735
area: quality
target: scripts/lib/gd-engine.sh、scripts/gd-engine.test.sh（ba6b1b4..673d713）
severity: medium
status: findings
---

# gd 階段 3 審查：通過，0 CRITICAL／HIGH、3 MEDIUM、5 LOW、0 CUT

## TL;DR
沒找到寫到專案外、備份不完整還繼續寫、或因版本紀錄錯誤而弄丟內容的情況。
唯一會永久弄丟內容的是 M1：最後一次比對之後、搬檔之前的空檔。建議階段 3 收尾前修。
沒有跑測試套件；用暫存資料夾的最小重現驗證。macOS、Git Bash 沒有實測。

## MEDIUM
- M1 gd-engine.sh:512-516、607、615 — 第二次 recheck 後只看檔案種類，不看內容。這段期間的存檔被覆寫或刪除，備份也沒有（已重現）
- M2 gd-engine.sh:775-778 — 「已是最新」提早結束時不清 .unfinished，之後刻意改回那一版的檔被當成沒改過而更新（已重現；有備份）
- M3 gd-engine.sh:648 — 未證實：bash 3.2 的 set -e 可能不因 ( ) 失敗而停，寫一半的 lock.tmp 會被換上去

## LOW
- L1 gd-engine.sh:654 — 還原指令用雙引號包路徑，路徑含 $ 時指令失效（已重現）
- L2 gd-engine.sh:578、652-657 — 中斷後重跑，結尾只印第二份備份的還原指令；照做後紀錄退回舊版，第一次寫好的檔下次變成「兩邊都改」（已重現）
- L3 gd-engine.sh:311 — 中斷時已新增、下一版又移除的檔，會被當成使用者的檔永遠留著（已重現）
- L4 gd-engine.sh:718-722 — 寫入中途失敗時不會跑到這段，已略過的檔仍在 old/，照說明還原會蓋掉使用者剛改的內容（只看程式路徑）
- L5 gd-engine.sh:298 — 專案的 .gitignore 有 lib/ 這類規則時，換一台電腦 clone 後 .claude/hooks/lib/ 會列成「你刪掉的」且不補回（只看程式路徑；符合規格第 5 點）

## CUT
無

## 建議的後續 Agent
無（沒有建 handoff）
