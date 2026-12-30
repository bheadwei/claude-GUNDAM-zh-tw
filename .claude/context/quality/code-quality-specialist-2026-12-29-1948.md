---
agent: code-quality-specialist
date: 2026-12-29-1948
area: quality
target: git diff 8abfe10 7d410e5（.claude/templates/overview/index.html、.claude/hooks/tests/run-tests.sh）
severity: low
status: findings
---

# 專案地圖排版階段 5 複審：通過（CRITICAL 0、HIGH 0、MEDIUM 0、LOW 2）

## TL;DR
上一輪 HIGH 與位置穩定已修好，獨立抽樣沒有任何模組換層或換順序。
剩兩個 LOW：重排期間框內文字會超出框；「0.4 秒內」只在暖機後、51 模組以下成立。

## 範圍
- 檢查目標：上列 diff
- 觸發原因：複審 code-quality-specialist-2026-12-29-1841.md
- 沒跑 hook 測試，沒開瀏覽器；排版用 node v24 呼叫 7d410e5 的 elk.bundled.js

## 發現

### Critical / High / Medium
無。

### Low
- `.claude/templates/overview/index.html:523`（elkHold 沿用舊框高，draw 在 645-652 照新內容畫）
  - 觸發：改動檔數增加（例如 0 到 6）而重排還沒完成，且縮放 >= 55%。
  - 後果：框高 104，檔名列畫到 y 約 330，超出框約 200px 壓在下面的框上；WBS 列（y=m.h-14）和第一個檔名重疊。持續一次排版的時間。上一輪「框重疊」只修掉框本身，新測試只量 rect，抓不到。
  - 最小修法：elkHold 裡 b.h < m.h 時標記該模組，draw 對它略過 info、檔案列與 taskRow（下次重畫清掉標記）。
- `.claude/templates/overview/index.html:367-379`、plan adhoc-2026-12-17-overview-elk-layout.md:233（耗時說法）
  - 觸發：開頁（冷啟動），或模組數 60 以上。
  - 後果：主執行緒停頓比紀錄長。實測冷啟動 D2 509-531ms、D3 656-707ms、D4 750-912ms、60 模組 957-1141ms、80 模組 1119-1432ms；暖機後 D2/D3 240-400ms、D4 490-580ms、60 模組 490-780ms、80 模組 670-1440ms。
  - 最小修法：把紀錄改成上述數字（commit 訊息不必改寫）。不需改程式。

## 上一輪逐條
- HIGH 閃回舊版面：已修。
- MEDIUM 位置穩定：已修。D3 逐一改 6、8 檔（無 info 列）與 3、8 檔（有 info 列）各 51 次，0 個變動、六項全 0；D2、D4 逐一改 6 檔 0 個變動；D2/D3/D4 隨機同時改 5 個模組共 90 次 0 個變動。
- MEDIUM 耗時：卡頓降到原本約三分之一到一半；「0.4 秒內」說法不完全成立（見 LOW）。
- LOW 重排期間框重疊：框已修，框內文字仍會超出（見 LOW）。
- LOW drag 恆真斷言：已修。

## 沒發現問題的項目
- elkHold：新舊混群、刪模組、換群組、未分組、無群組、多個新模組都不缺座標；新群組依群組排序、間距足夠，不互壓。換群組或整群改 id 時，重排期間模組可能在群組框外或留空框，屬暫時狀態。舊連線端點座標沿用，不會畫到空白處。
- elkDone 失敗也重置 fitted：只在新快取鍵算完時呼叫一次；同鍵輪詢走快取路徑，不會反覆跳動。
- 穩定性、pending、reject 測試：有 runs=2、taller、pending、41 模組等前置斷言，沒看出恆真。

## 建議的後續 Agent
- 無。沒有建 handoff。

## 度量
- 檢查檔案數: 2
- CRITICAL 0 | HIGH 0 | MEDIUM 0 | LOW 2
