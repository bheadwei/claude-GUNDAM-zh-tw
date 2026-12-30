---
agent: code-quality-specialist
date: 2026-12-29-1553
area: quality
target: feat/overview-elk-layout 階段 3（git diff 2bd95fb -- .claude/hooks/tests）
severity: info
status: resolved
---

# 階段 3 量線的尺：規格達標，但 edgeOverlap 對曲線漏算

## TL;DR
結論 WARNING：CRITICAL 0、HIGH 1、MEDIUM 4、LOW 1。階段 3 六條驗收都有對應測試，沒有越權。
進階段 4 前應修 HIGH（曲線切段後的疊線量不到），建議一併補「線端點是否接在框上」與 D4 線數斷言。

## 範圍
- **檢查目標**: `.claude/hooks/tests/fixtures/overview/edge-check.js`、`run-tests.sh` 地圖排版節、`README.md`
- **觸發原因**: 階段 3 審查（standard）
- **參考資料**: 計畫 `adhoc-2026-12-17-overview-elk-layout.md`。未跑測試套件與 chrome；只用 node 餵小資料

## 發現

### Critical / High
- `.claude/hooks/tests/fixtures/overview/edge-check.js:102-112` — `edgeOverlap` 逐「線段對」判斷是否超過 8px。`C` 曲線切成 16 段後，
  同列的水平曲線（`edgePath()` 在 ya==yb 時就是一條直線）每段只有幾到幾十 px，長短兩線完全疊住也算不到。
  實測：600px 曲線蓋住 90px 曲線 → 0；改成兩點折線 → 1。違反檔頭合約「疊著走超過 8px」；階段 4「拿不到 ELK 結果的線退回
  edgePath()」的線疊在一起會照樣通過，計畫記的現行版面基準（0/0/0/9）也偏低。
  → 只在 `stacked` 內先把同向共線的連續點併掉（已在暫存複本驗證：同一案例變 1；不要在全域併，否則 `vertex` 單元案例會失去頂點），
  並加一個「曲線切段形式的疊線」單元案例。修後重量基準。

### Medium
- `edge-check.js:66-122` — 不檢查線的兩端是否接在 `from`／`to` 框上。整條線畫到空白處時各項全 0（實測）。
  階段 4 最容易出的錯是 ELK compound 圖的邊座標相對於容器、忘了加群組原點。→ 加 `loose`（起點離 from 框或終點離 to 框超過 4px 的線數），
  階段 4、5 驗收要求 0。這是規格外的新指標，由主模型決定。
- `run-tests.sh:7199-7200` — D4 只斷言 `mods` 40，沒斷言 `edges` 66。階段 4 的 D4 若少畫或沒畫線，through／crossings／edgeOverlap 全 0 通過。
  → 斷言 `"40 66"`。
- `edge-check.js:110` — `related` 只要兩線共用任一模組就排除，包含 a→b 與 b→c 頭尾相接、a↔b 反向；檔頭與計畫寫的是「起訖都不同」、
  理由是「共同起點或終點是合併出入口」。實測 a→b、b→c 疊 100px → 0。→ `e.from === f.from || e.to === f.to`；
  若刻意要排除頭尾相接，改檔頭註解寫明。
- `run-tests.sh:7190-7200` — 沒有任何斷言釘住 `read()` 的座標解析（transform、C 曲線）：只驗個數與 `through >= 1`，讀錯座標仍可能通過。
  → D1 加 `through crossings edgeOverlap modOverlap groupOverlap` 全 0（現行版面基準），D2 加 `modOverlap groupOverlap` 為 0。

### Low / Info
- `run-tests.sh:7200` — `.edgeOverlap | type == "number"` 恆真（除非整個沒有結果）。→ 改 `.edgeOverlap >= 1`（基準 9）。
- [CUT] 幾乎沒有可刪的；僅 `el_page` 的 `cat "$EL_EC" 2>/dev/null` 的導向多餘（檔案缺了應該看得到錯誤）。
- 穿框（Liang–Barsky、內縮 1px）與交叉（匯流、頂點、共用主幹）未發現會誤判的問題。
- 跨平台：`jq` 輸出有去 CR；heredoc 在 `$( )` 內沒有不成對引號（bash 3.2 可）；`file://$1` 與既有 chrome 測試寫法一致；
  缺 node／chrome 都明確印出略過。

## 建議的後續 Agent
無（不建 handoff）。

## 度量
- 檢查檔案數: 3
- 通過: 6（驗收條目） | 警告: 5 | 失敗: 1

## 第 2 輪複審（commit `1c684a6`）

結論：通過。上一輪六點與 CUT 全部已解決，沒有新的 CRITICAL／HIGH。

| 項目 | 結果 |
|---|---|
| HIGH 曲線疊線漏算 | 已解決。改加總法；600px 蓋 90px 曲線得 1；`pieces` 案例（舊寫法每對 ≤5px 會得 0）釘住 |
| M1 端點沒接框 | 已解決。`loose`；階段 4–6 驗收已納入 |
| M2 D4 沒斷言線數 | 已解決。`40 66` |
| M3 `related` 過寬 | 已解決。改成同起點或同終點；`chain` 案例得 1 |
| M4 `read()` 未釘住 | 已解決。D1 六項全 0 |
| LOW 恆真斷言 | 已解決。改 `edgeOverlap >= 1` |
| CUT `2>/dev/null` | 已解決 |

- 加總法誤報（node 實測）：垂直交叉的短段、15 度以上交叉、鏡像 S 曲線交叉、相距 3px 的平行曲線、同一條線的兩次遠距交叉，
  `edgeOverlap` 都是 0。夾角約 10 度以下的交叉會算疊線（兩線在 1px 內走超過 8px，畫面上本來就是疊著），不列為問題。
  `along` 補了 `Math.max(0, …)`，不重疊的小段不會扣掉合計。
- `loose` 適用性（靜態判讀）：退路版面 `edgePath()` 的三種走法端點都在框上或離框 2px；ELK 折線端點落在節點邊界。
  階段 5 若改成「給 ELK 固定高度、畫實際高度」而線接到實際框外，`loose` 會報，屬正確行為。
- 未跑測試套件與 chrome；D1／D4 在現行頁面的數值未親自驗證。
