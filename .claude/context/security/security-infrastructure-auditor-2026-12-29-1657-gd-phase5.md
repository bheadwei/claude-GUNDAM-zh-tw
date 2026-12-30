---
agent: security-infrastructure-auditor
date: 2026-12-29-1657
area: security
target: a7ab800..774bab0（scripts/lib/gd-setup.sh、scripts/gd-setup.test.sh）
severity: high
status: findings
---

# gd --setup 階段 5 安全稽核：HIGH 1、MEDIUM 4、LOW 10

## TL;DR
- 正常流程下，金鑰沒有出現在參數、畫面、暫存檔、模板或專案；例外是使用者環境已 export 同名變數（M3）。
- 測試檔在 mktemp 失敗時會把目前資料夾當沙箱，結束時 rm -rf（H1）。
- 更換金鑰中途按 Ctrl-C 會留下含金鑰的 gd-check-* 項目（M2）。

## 發現

### Critical / High
- **H1** `gd-setup.test.sh:16-17` — `cd ""` 會成功，mktemp 失敗時 T 變成目前資料夾，EXIT 時刪除它。`gd.test.sh:16` 同一寫法 → 先單獨取得 mktemp 結果，失敗就 exit。

### Medium
- **M1** `gd-setup.sh:341-356` — 搬來的 command／args／env 未顯示就寫入 user 層級 → 與預設套件不同時顯示並另外確認。
- **M2** `gd-setup.sh:374-387` — 測試新增與移除之間中斷，gd-check-* 留在設定裡 → 中斷時清理，啟動時也清理。
- **M3** `gd-setup.sh:8,38,316,338,375,416` — 已 export 的同名變數保留 export 屬性，金鑰進子程式環境 → 開頭 unset。
- **M4** `gd-setup.sh:551` — npx 在使用者目前資料夾執行，會採用該處 .npmrc 的 registry → 改在空目錄執行。

### Low
- **L1** `gd-setup.sh:79` — origin/main 可被同名 tag 蓋過 → refs/remotes/origin/main。
- **L2** `gd-setup.sh:106,123,155` — 目標是資料夾時誤報已安裝；失效的符號連結會被取代；只要含標記字串就視為自己的檔。
- **L3** `gd-setup.sh:155` — 暫存檔名可預測，權限跟著 umask（000 時為 777）。
- **L4** `gd-setup.sh:225` — 名稱未濾 C1 控制字元與雙向文字字元。
- **L5** `gd-setup.sh:387-399` — remove 與 add 之間被強制終止或斷電，原設定遺失；未知欄位也會被 CLI 丟掉。
- **L6** Claude Code 的 backups/ 仍留舊金鑰（600）→ 提醒到供應商撤銷。
- **L7** `gd-setup.sh:292,295` — 相對路徑的 CLAUDE_CONFIG_DIR 使設定寫進暫存目錄。
- **L8** `gd-setup.sh:493` — 暫存目錄上層的 .mcp.json 會讓項目誤判為已設定。
- **L9** `gd-setup.sh:103` — gd.cmd 的 %* 遇到 &、% 可能被 cmd 重新解讀（未在 Windows 驗證）。
- **L10** `gd-setup.test.sh:96` — 建假 repo 時會讀真實的全域 git 設定。

## 供應鏈
沒有執行漏洞掃描：不連網，且這三個套件不在專案 lock 檔。**無法確認，需要人工查證**：
@upstash/context7-mcp@latest、@playwright/mcp@latest、firecrawl-mcp（未指定版本），查 npm 與 GitHub Advisory／OSV。

## 驗證方式
沒跑測試套件。以假家目錄、假金鑰、無網路的命名空間執行實際腳本與 claude 2.1.358；暫存已清除。
