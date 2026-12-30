---
date: 2026-12-28
title: copy-template.sh 沒有 rsync 時，排除清單是對「目標」刪除，會刪掉目標原有的檔
files:
  - "scripts/copy-template.sh"
  - "scripts/update-template.sh"
  - "scripts/lib/gd-engine.sh"
symptom: "Git Bash 上把模板複製到已有內容的資料夾，目標自己的 .vscode/settings.json 不見，只剩 helper 重建的預設值（CI 與本機都重現）"
root-cause: "copy-template.sh:138-152 的備援方案先把整個模板 cp 進目標，再依 EXCLUDES 在目標裡刪除。分不出哪些是剛複製的、哪些是目標原有的。Git Bash 沒有內建 rsync，所以 Windows 一定走這條"
guard: "排除要在來源端或暫存區做完再複製進目標，不可以對目標依樣式刪除。改這段要有「目標原有的同名檔還在」的測試，並在沒有 rsync 的環境跑"
severity: critical
---

報告：`.claude/context/quality/debug-investigator-2026-12-28-1607.md`（C 群）。修法尚未套用。

實測到的只有 .vscode/ 被刪。依程式碼推論，EXCLUDES 的其他項目（.git/、.env、.mcp.json、CLAUDE.md、
node_modules/、根目錄 scripts/ 與 tools/ 等）走同一段迴圈，後果相同，但沒有實跑驗證。
