---
agent: code-quality-specialist
date: 2026-12-29-1841
area: quality
target: git diff a2e26f7 8abfe10（.claude/templates/overview/index.html、.claude/hooks/tests/run-tests.sh）
severity: high
status: findings
---

# 專案地圖 ELK 排版階段 5 審查：WARNING（HIGH 1、MEDIUM 2、LOW 3）

## TL;DR
新增模組或改 id 時，重排期間仍閃回舊版面，驗收條目只做到一半。
位置穩定只在 D2 的 m03 驗過；D3 上同樣操作會換層或換順序。thoroughness=100 讓主執行緒卡 1 到 3 秒。

## 範圍
- 檢查目標：上列 diff；規格為 plan 階段 5
- 沒有跑 hook 測試。另用 node 直接呼叫 8abfe10 的 elk.bundled.js 量排版（資料用 el_data 產生，框高照 measure() 的公式推算，非瀏覽器實測）

## 發現

### Critical / High
- [HIGH] `.claude/templates/overview/index.html`（elkLayout，`MODS.every(known('m:')) && GB.every(known('g:'))`）
  - 觸發：已有 ELK 版面時，新資料多一個模組或群組、或模組／群組改 id。
  - 後果：條件不成立，整張圖先跳回 pos 版面（寬很多、線穿框），約 0.3 到 1.8 秒後再跳回 ELK；視圖倍率不變，所以畫面內容整個位移。
  - 規格：驗收「資料變動導致重排 → 新版面算完前，模組座標維持上一版 ELK 的座標」；測試只驗了框變高（keep 案例）。
  - 最小修法：舊模組沿用舊座標，沒有舊座標的新模組暫放在上一版範圍右側；或新版面算完前不重畫主地圖。若決定接受閃動，要在「發現與決策」寫明並改驗收條文。同時補「多一個模組，pending 時舊模組座標不變」的測試。

### Medium
- [MEDIUM] `index.html`（elkGraph 的 `node`，height 用實際框高 m.h）與 `run-tests.sh` 穩定性案例
  - 觸發：D3（51 模組）中 m00 的改動檔從 0 變 6（1、2 個不會）。逐一試 51 個模組，有 6 個（m00 m01 m02 m03 m04 m06）會讓層或同層順序改變；D2、D4 各 40 個都是 0。
  - 後果：改了幾個檔，地圖上的模組換位置。
  - 測試只試 D2 的 m03，驗收字面通過，但沒蓋到雙向、循環、hub 的圖。
  - 最小修法：照 plan 列的備案，給 ELK 的高度固定取 6 列滿的高度（仍與 hub 下限取大者），繪製用實際高度；穩定性案例加跑 D3。改了之後要重跑「線不穿框」。這也讓改動檔數不再進快取鍵，少掉下一條的多數卡頓。
- [MEDIUM] `index.html`（ELK_ROOT 的 `'elk.layered.thoroughness': '100'`）
  - 觸發：每次快取鍵改變（開頁、模組改動檔數在 0 到 6 列之間變動、連線增減）。elk.bundled.js 沒有 Worker，跑在主執行緒。
  - 後果：拖曳、縮放、點擊整個停住。本 VM node 實測 100 對 7：D3 1216/361ms、D4 1843/318ms、60 模組 2887/335ms、80 模組 2394/324ms；D4 事件迴圈最長停頓 1092ms。超過原本預期的約 1.2 秒。
  - 最小修法：降低 thoroughness，重跑「線不穿框」挑仍過的最小值（降低後是否仍六項為 0 我沒驗）；不能降就把實測耗時寫進「發現與決策」並讓使用者決定。

### Low / Info
- [LOW] `index.html`（elkPlace(old)）— 框變高時用舊座標配新高度，同層間距只有 36px、框最多長高約 240px，重排完成前框會互相重疊。修法：沿用舊版面時框高也沿用舊值，或隨固定高度的修法一併解決大部分。
- [LOW] `run-tests.sh` drag 案例 `acted: OP === "drag" ? pan().x !== 0 : ...` — 全圖置中後 pan().x 本來就不是 0，恆真；拖曳事件失效時這一欄抓不到（只能靠 kept）。修法：拖曳前記 pan().x，比較差值為 80。
- [LOW] plan「發現與決策」沒有階段 5 的紀錄：版面寬度各選項的倍率、位置穩定量測、箭頭改用拉高框（而非 mergeEdges／edgeEdge）的理由都沒寫，plan 原文要求記錄。

## 沒發現問題的項目
- D3 線數 64→63：雙向合併另有斷言（pair 1 條、兩端箭頭、其他線無起點箭頭），退路版仍驗 51／63，不是放寬。
- keys、back 兩案例看倍率：誤設 moved 或 Ctrl 沒擋下都會讓斷言失敗。
- 1.3 倍、12px、36px、crossings ≤ 62 沒有放寬；倍率比較四組都有。
- 競態：晚到的舊結果由 key !== ELKC.want 丟掉；兩次 layout 都失敗時走 elkDone(key, null) 退回 pos 版面，快取住不重試。
- 模組刪除、群組改名不會產生缺座標；換群組只在重排期間暫時畫在舊群組框內。
- 合併線不影響圖例篩選、右側欄連線清單；主地圖選取本來就不強調連線。
- hub 拉高後框、點擊範圍、縮圖、群組框、退路版面都用同一個 m.h。
- 快取鍵不含群組名稱與連線標籤。Ctrl/⌘ 早退只影響組合鍵。分隔字元碰撞要 id 含 `>m:`，實際不會發生。

## 建議的後續 Agent
- test-automation-engineer：HIGH 那條缺的測試要和修法一起寫。本次依呼叫端「只寫報告」沒有建 handoff。

## 度量
- 檢查檔案數: 2（另讀 plan）
- CRITICAL 0 | HIGH 1 | MEDIUM 2 | LOW 3
