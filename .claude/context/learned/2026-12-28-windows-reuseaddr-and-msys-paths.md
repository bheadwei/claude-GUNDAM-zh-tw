---
date: 2026-12-28
title: Windows 的 SO_REUSEADDR 會讓兩個伺服器綁同一個 port；MSYS 只轉換獨立的路徑參數
files:
  - ".claude/scripts/overview-serve.*"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/hooks/agent-events.sh"
symptom: "Windows 上同時開兩個專案的專案圖解，第二個印「本機伺服器起不來」並退回打不開的 file:///c/… 網址；測試裡路徑比對得到空字串，或 pwsh 找不到檔"
root-cause: "Python 的 HTTPServer 預設開 SO_REUSEADDR，在 Windows 上兩個都設了它的程式可以同時綁定同一個位址，所以不會換下一個 port。另外 Git Bash 只在 POSIX 路徑是獨立參數時轉成 C:/…，藏在 pwsh -Command 字串或 stdin JSON 裡的不轉，兩邊就對不上"
guard: "Windows 的伺服器類別設 allow_reuse_address = False。給 pwsh、瀏覽器網址、或拿來跟 jq --arg 比對前綴的路徑，先過 cygpath -m。測試要建立可離開原目錄執行的工具時寫 wrapper，不要 ln -s（Git Bash 會變成複製 exe，缺 DLL 跑不起來）"
severity: high
---

報告：`.claude/context/quality/debug-investigator-2026-12-28-1607.md`（B、D、E、F 群）。修法尚未套用。
