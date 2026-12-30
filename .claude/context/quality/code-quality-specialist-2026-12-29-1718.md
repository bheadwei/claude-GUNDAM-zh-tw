---
agent: code-quality-specialist
date: 2026-12-29-1718
area: quality
target: git diff f160bc1 a2e26f7（overview/index.html、hooks/tests/run-tests.sh）；另看 f160bc1
severity: medium
status: findings
---

# 專案地圖改用 ELK 排版（階段 4）審查：通過，2 MEDIUM、2 LOW

## TL;DR
無 CRITICAL／HIGH，階段 4 的 10 條驗收都有對應且非恆真的斷言（靜態判讀，未跑測試）。
MEDIUM：按鍵可在地圖沒顯示時把 moved 設成 true；「內部圖開著時算完、回全圖自動縮放」與拖曳／雙擊沒有測試。

## 範圍
- 檢查目標：上列 diff（以 a2e26f7 行號為準）
- 觸發原因：階段 4 審查
- 參考資料：計畫 930fb24 的階段 4 與「發現與決策」；quality/ 無同主題舊報告

## 發現

### Critical / High
無。

### Medium
1. `.claude/templates/overview/index.html:808`（配合 870 的 keydown）— `touched()` 只排除內部圖，不管地圖有沒有顯示。
   - 觸發：頁面預設停在「現況」分頁，此時按 Ctrl+-／Ctrl++ 調瀏覽器縮放（keydown 不看修飾鍵），或直接按 -、+。
     `zoomAt` → `moved = true`（永久）。之後切到地圖：先以 pos 版面縮成全圖，ELK 算完因 moved 不重新縮放。
   - 後果：D2 的 ELK 版面寬約 7500、pos 約 4744（用同一份 elk.bundled.js 在 node 重算），6 個群組有 3 個落在畫面外。
   - 修法：`function touched() { if (!INNER && stage.clientWidth) moved = true; }`；keydown 另外在 `e.ctrlKey || e.metaKey` 時直接 return。
2. `.claude/hooks/tests/run-tests.sh:7311`（inner 案例）— 案例用 dblclick 開面板，`focusMod` 已把 moved 設成 true，
   所以 `index.html:773` 新增的 `leave()` 內 `firstFit()` 從沒被走到；刪掉它測試仍綠。
   另外「沒動過視圖」的三種操作只測了滾輪（7298），拿掉 `pointermove` 或 `focusMod` 的 `touched()` 也不會紅。
   - 修法：inner 案例改成單擊（pointerdown/up 不移動）開面板，回全圖後斷言 `qaCheck().offStage` 為 0；再加一個拖曳後重排、平移不變的案例。

### Low
3. `index.html:851`（配合 497）— ELK 算完前按住滑鼠（尚未移動超過 4px），此時算完會重新縮放；接著移動時
   `S = drag.tx + dx` 用的是縮放前的平移配上新倍率，畫面跳走。窗口只有開頁與重排的零點幾秒。
   修法：`drag.moved` 第一次成立時把 `drag.tx/ty` 改記成當下的 `S.tx/ty`。
4. `index.html:509` — 快取鍵一變（例如改動檔讓框變高），先整張畫回 pos 版面再換成 ELK 版面，資料常更新時畫面會來回跳，
   保留的平移縮放在這段時間對到別的位置。這是計畫字面要求的行為，列出供階段 5 考慮（重排期間沿用上一版座標）。

## 六項判斷
1. 驗收：10 條都有斷言且功能壞掉會紅。offStage 那條另確認過：拿掉 `fitted = false` 時 ELK 群組會超出畫面。
   stale 案例的先後順序成立（輪詢 3s，第二次在約 5s 完成、第一次 7s）。
2. 非同步：舊結果以 `key !== ELKC.want` 丟棄；快取鍵是整份 ELK 輸入，涵蓋所有影響版面的輸入；只存一筆、不會長大；
   live.js 只呼叫 renderNow，不觸發排版。問題僅上列 1、3、4。
3. 退路：載入失敗與 reject 都回 pos 版面，`console.error` 一次。缺 section 的線退回 `edgePath()`（沒有測試）；
   缺 startPoint 會在 `elkRead` 拋錯而走退路。缺節點座標沒有檢查，ELK 正常輸出不會發生，不列問題。
4. 跳脫：使用者資料只進 ELK 的 JSON id；路徑字串由座標組成、用 setAttribute，沒有新增 innerHTML。無問題。
5. 舊案例移到 noelk 頁面：D2（40／52、through ≥ 1）、D3、D4 斷言等價，沒有放寬。D1 兩條改量 ELK 頁面，符合新驗收。
6. 範圍：無超出範圍的改動；新增註解都是說明原因。f160bc1 的修正正確（補入位元組為 n+8，負數提前 return 並記失敗）。

附帶：index.html 97,705 → 101,924 bytes（低於 112KB）；計畫要求記進「發現與決策」，930fb24 版本尚未記。

## 建議的後續 Agent
無（不建 handoff：缺的是個別分支的測試，不是整條風險路徑沒測）。

## 度量
- 檢查檔案數: 2（另讀 edge-check.js、qa-check.js、keep-state.js、overview-serve.py）
- CRITICAL 0 / HIGH 0 / MEDIUM 2 / LOW 2
