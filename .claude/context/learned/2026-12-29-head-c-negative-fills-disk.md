---
date: 2026-12-29
title: head -c 收到負數會一直讀 /dev/zero，把磁碟寫滿
files:
  - ".claude/hooks/tests/run-tests.sh"
symptom: "跑「專案圖解常數對範本」節時卡住不結束，/tmp 下的測試資料夾長到 42GB，其他指令都回 No space left on device"
root-cause: "cc_pad 用「目標大小 − 範本大小」算要補幾個 bytes。index.html 超過目標（100000）後變成負數，GNU head -c -N 的意思是「除了最後 N bytes 都印」，來源是 /dev/zero 就永遠不會結束"
guard: "補固定大小用 printf '%*s'，先檢查差值 ≥ 0，不要從 /dev/zero 用算出來的長度讀。跑會產生檔案的測試卡住時，先看 df 與 /tmp/tmp.*"
severity: high
---

停掉那個測試後 trap 會自己清掉資料夾，不用手動刪。
