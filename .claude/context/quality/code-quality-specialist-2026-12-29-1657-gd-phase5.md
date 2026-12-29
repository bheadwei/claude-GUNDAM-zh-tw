---
agent: code-quality-specialist
date: 2026-12-29
area: quality
target: scripts/lib/gd-setup.sh、scripts/gd-setup.test.sh（a7ab800..774bab0）
severity: medium
status: findings
---

# gd 階段 5 審查：通過，6 個 MEDIUM、6 個 LOW、3 個 CUT

## TL;DR
沒有 CRITICAL／HIGH。更換金鑰的預檢與還原設計正確；最該先修 M1、M2、M3。

## MEDIUM
- M1 gd-setup.sh:309-312、379 — 在 Claude Code session 內執行時 add-json 從標準輸入會被拒，腳本卻叫人 claude update
- M2 gd-setup.sh:20、66-84、327 — 用別名安裝後重跑 `<別名> --setup`，名稱退回 gd
- M3 gd-setup.sh:8、38、316、338、416 — 繼承到已匯出的 KEY／new 等同名變數，金鑰會進子程式環境
- M4 gd-setup.sh:389-391 — remove 回非 0 就說「沒有變更」，沒有確認原設定還在
- M5 gd-setup.sh:456-459 — .mcp.json 路徑打錯不重問，直接照預設新增，之後無法再搬
- M6 gd-setup.test.sh:68 — 假 claude 對 gd-check-* 永遠成功，預檢失敗、移除失敗、還原也失敗三條分支沒測

## LOW
- L1 gd-setup.sh:230-242 — --api-key 後面的 YOUR_ 佔位字被當成真金鑰
- L2 gd-setup.sh:155、178 — 目標是資料夾時誤報已安裝；啟動檔沒有執行權限時誤報已是最新
- L3 gd-setup.sh:427-432 — 選 r 時若來源檔有金鑰就直接採用，沒有說明
- L4 gd-setup.test.sh:133、277 — 沒測 CLAUDE_CONFIG_DIR 未設；「專案」沒有真的被搜尋
- L5 gd-setup.test.sh:21 — skip 算進通過數
- L6 計畫「發現與決策」仍寫同名行為與 cmd /c 還沒查證

## CUT
- gd-setup.sh:171-175、gd-setup.sh:163-164、gd-setup.sh:36/59/206/525

## 建議的後續 Agent
無
