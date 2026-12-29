---
date: 2026-12-28
title: Windows 的 jq 輸出 CRLF，先寫檔再用 read 讀回來會多一個 \r
files:
  - ".claude/scripts/*.sh"
  - ".claude/hooks/*.sh"
  - ".claude/hooks/lib/*.sh"
symptom: "Windows 上 overview.sh --live 從不產生 live.js，.live-error 寫「live.jq 沒有輸出物件」；Linux 全部通過。CI 的 Windows job 因此有 99 條「實得：（空輸出）」"
root-cause: "Windows 版 jq（1.8.1、1.8.2）輸出 CRLF。overview.sh:502 用 IFS= read -r body 從 out.json 讀回來，結尾的 \\r 還在，:503 的 [[ $body == '{'*'}' ]] 永遠不成立。$(jq …) 不會踩到：Git Bash 的指令替換實測會去掉結尾的 \\r"
guard: "jq 的輸出只要經過檔案或管線再用 read／mapfile 讀，就要去掉 \\r（body=${body%$'\\r'} 或接 tr -d '\\r'）。改這類程式後在 Windows 實跑該節，不要只看 Linux 綠燈"
severity: high
---

報告：`.claude/context/quality/debug-investigator-2026-12-28-1607.md`（A 群）。修法尚未套用。

容易誤判成中文路徑或 8.3 短檔名的問題：受影響的測試沙箱剛好放在「即時 聚合/專 案」，但純 ASCII 路徑一樣失敗。
