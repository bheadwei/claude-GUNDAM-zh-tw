---
agent: code-quality-specialist
date: 2026-12-31-1454
area: quality
target: .claude/scripts/overview-serve.{py,sh}、.claude/hooks/tests/run-tests.sh（feat/overview-lan-host 未 commit diff）
severity: high
status: findings
---

# 專案圖解內網模式審查：程式行為正確，「擋公開 IP」沒有測試

## TL;DR
WARNING。1 HIGH（測試缺口）、1 MEDIUM、3 LOW，無 CRITICAL，無 CUT。
未設定時伺服器仍只聽 127.0.0.1；內網端只能讀。

## 範圍
- **檢查目標**: 上列 diff（文件僅對照）
- **觸發原因**: commit 前審查
- **參考資料**: ADR-2026-12-31-001。依指示未跑測試（呼叫端回報相關節 110 項全過）

## 發現

### 🔴 Critical / High
- `.claude/scripts/overview-serve.py:123`、`.claude/hooks/tests/run-tests.sh:6630` — [HIGH 測試缺口] 「拒絕公開 IP」沒有任何測試驗到。8.8.8.8／203.0.113.7／10.255.255.254 都不是本機位址，靠第 125 行試綁失敗就會退回。
  Evidence: 暫存副本拿掉 `not ip.is_private or` 後，8.8.8.8 與 203.0.113.7 的 load_lan_host() 仍回 None（Errno 99），四個案例照樣通過。日後該判斷被改壞，網卡上有公開 IP 的機器會把地圖開到外網而測試全綠。loopback、link-local 兩個條件也沒有案例。
  → 單元層替換 `Server` 讓試綁必定成功，斷言公開 IP、0.0.0.0、127.0.0.2、169.254.x 回 None，內網 IP 回原值。

### 🟡 Medium
- `.claude/scripts/overview-serve.sh:149` — .serve.err 只要非空就印「內網模式沒有開啟」，沒有設定檔也一樣（以前啟動成功時 stderr 直接丟掉）。
  Evidence: 無設定檔、用包一層先寫 `Error processing line 1 of x.pth` 到 stderr 的直譯器啟動，輸出第一行為「內網模式沒有開啟，只有本機連得到（Error processing line 1 of x.pth）」。內網模式成功時同樣情形會和內網網址互相矛盾。
  → overview-serve.py 的內網模式訊息加固定前綴，shell 只轉印帶前綴的行。

### 🟢 Low / Info
- `.claude/scripts/overview-serve.sh:169` — 未設定時的行為改變：有 DISPLAY 但沒裝 xdg-open、且不是經 SSH 的 Linux 桌面，以前只印網址，現在印「這台機器沒有桌面」加 ssh -L。提示不看 SSH_CONNECTION 是 ADR 明定，僅文字不準。
- `.claude/scripts/overview-serve.sh:73,160` — 伺服器在跑時機器換了內網 IP（DHCP），身分確認只打 127.0.0.1，會一直印舊 IP 的網址；每次呼叫又重置閒置計時，要 --stop 或閒置 30 分鐘才恢復。
- `.claude/scripts/overview-serve.py:115` — Windows PowerShell 5.1 以 `Set-Content -Encoding UTF8` 建設定檔會帶 BOM，IP 被判不能用；改 `encoding="utf-8-sig"`。

### 已查過、沒有可觀察的失敗
- 內網端：非 token 路徑與點開頭檔 404、POST .shutdown 以 self.server 擋下、其他方法 501。
- 舊版 .serve 沒有 host 欄位：HOST 為空，退回 127.0.0.1。
- 綁定：兩個位址任一被占就整組關掉換下一個 port。
- 關閉：第二個伺服器只 server_close 沒 shutdown，其執行緒會空轉（以 127.0.0.2 重現，關閉後 1 秒內耗 CPU 0.70 秒），但 main 隨即結束行程，實際影響可忽略；要收乾淨可在 close 前呼叫 lan.shutdown()。
- Python 3.7：用到的 API 皆可用（靜態判讀；Windows 與 3.7 未實跑）。

## 建議的後續 Agent
- **test-automation-engineer** — 補 load_lan_host 的過濾條件測試

## 度量
- 檢查檔案數: 3
- 通過: 2 | 警告: 1 | 失敗: 0
