---
agent: code-quality-specialist
date: 2026-12-29-1518
area: quality
target: 620a949..492c938 (feat/overview-elk-layout)
severity: medium
status: findings
---

# 專案地圖階段 1（frontmatter）與階段 2（帶入 elkjs）審查：PASS

## TL;DR
無 CRITICAL／HIGH。階段 1、2 驗收都有對應測試且測到行為，沒有越權。
MEDIUM 一項：散布 EPL-2.0 編譯檔，缺「原始碼在哪裡取得」的聲明。

## 範圍
- **檢查目標**: overview.sh、session-start.sh、check-counts.sh、run-tests.sh、elkjs-LICENSE.md（elk.bundled.js 只查大小、雜湊、CR、標頭字串，未讀內容）
- **觸發原因**: 階段審查
- **參考資料**: plan adhoc-2026-12-17-overview-elk-layout.md。依指示未跑測試

## 發現

### Critical / High
- 無

### Medium
- `.claude/templates/overview/elkjs-LICENSE.md`（整組散布檔）— EPL-2.0 第 3.1(a) 節要求：以非原始碼形式散布時，須附聲明告知原始碼依本授權提供、以及如何取得。
  elk.bundled.js 是編譯產物，檔內只有 Kiel University 版權行與 SPDX 標記，沒有任何來源網址；授權全文與 check-counts.sh 註解也沒有。
  建議：在範本旁另加說明檔（不改 LICENSE 原文與 js），寫「elkjs 0.12.2，未修改；原始碼依 EPL-2.0 提供：https://github.com/kieler/elkjs（ELK 本體 https://github.com/eclipse-elk/elk）」，並納入 check-counts 守門與 copy-template 斷言。版本 tag 與網址寫入前先核對。
  另可在根目錄 README 註明本模板 MIT，但此檔例外（EPL-2.0）。計畫中「原樣散布、附授權全文即可」的結論需一併修正。

### Low / Info
- `.claude/scripts/overview.sh:263-264` — `cp` 成功但 `mv` 失敗、或 `cp` 中途失敗（磁碟滿、Windows 上目標被占用）時，`overview/.elk.tmp-<pid>`（最大 1.6MB）留著不清，且每次重試用新 pid。不會產生壞的 `elk.bundled.js`。可在兩步後補 `|| rm -f`。與 index.html 既有寫法相同。
- `.claude/scripts/check-counts.sh:505` — 只檢查檔案存在；「不可修改」沒有機器把關。sha256 目前只記在 plan。非驗收要求。

### 逐項結論
- 規格合規：階段 1 四條、階段 2 七條均有測試。沒有範圍外改動。
- frontmatter 狀態機：CRLF 由 `lines`（overview.sh:992）去掉 `\r`；`---` 只在第一個非空行觸發；收尾後的 `---` 不再進入；未收尾則 kind 維持 null。`parse_block` 只有一個呼叫端。
- 補產：正常情況補一次即停。只有複製持續失敗（或主流程在 copy_page 前就失敗）時才會每個 session 在背景重跑一次，不影響開 session，可接受。
- 相容性：新增的 bash 語法、`cmp`／`cp`／`mv`、jq 寫法沒有發現 Git Bash 或 bash 3.2 問題（靜態判讀，未實機驗證）。
- 檔案完整性：1,649,276 bytes，sha256 與 plan 記錄相符，無 CR 字元。

## 建議的後續 Agent
- 無

## 度量
- 檢查檔案數: 6
- CRITICAL 0 / HIGH 0 / MEDIUM 1 / LOW 2
