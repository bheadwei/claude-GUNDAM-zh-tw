---
wbs_task: "none"
slug: "overview-elk-layout"
created: "2026-12-17"
updated: "2026-12-30"
status: "✅ 完成"
archived: "2026-12-30"
current_phase: 6
mode: "standard"
files:
  - ".claude/scripts/overview.sh"
  - ".claude/hooks/session-start.sh"
  - ".claude/scripts/check-counts.sh"
  - ".claude/templates/overview/index.html"
  - ".claude/templates/overview/elk.bundled.js"
  - ".claude/templates/overview/elkjs-LICENSE.md"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/hooks/tests/fixtures/overview/**"
  - ".claude/hooks/tests/README.md"
  - ".claude/qa-history/*-overview-elk-review.md"
---

# 專案地圖改用 ELK 排版：線不穿框、不疊在一起

## 為什麼做

專案地圖（`.claude/templates/overview/index.html`）的模組位置由 `overview.sh` 依依賴深度分欄、每欄最多 4 個（`overview.sh:1621-1633`），
畫面再把框到框直接連線（`index.html` 的 `layout()`／`edgePath()`，約 397-456 行）。結果線會穿過中間的框、疊在同一水平線上被框蓋住：
messy-fullstack＋LARGE 有 12 次穿框，600 檔壓力測試有 263 次穿框、177 次交叉。使用者看過 ELK 版的實測結果後，決定導入 ELK（elkjs）排版。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無（模板 repo 沒有架構文件資料流節）。新增的檔案流向只有一句：`overview.sh` 的 `copy_page` 除了 `index.html` 也把 `elk.bundled.js` 複製到 `taskmaster-data/overview/`，頁面用 classic `<script src>` 載入它。

## 怎麼做

**可平行**：無（階段 1、2 都改 `overview.sh`；階段 1、2、3 都改 `run-tests.sh`；4、5 都改 `index.html`）

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 mermaid frontmatter"]
    p1["5.1 圖開頭的 frontmatter 跳過"]
  end
  subgraph s2["階段 2 帶上 ELK"]
    p2["ELK 檔與授權、守門"]
    p3["複製與開 session 補產"]
  end
  subgraph s3["階段 3 量線的尺"]
    p4["edge-check 量穿框與交叉"]
  end
  subgraph s4["階段 4 主地圖改用 ELK"]
    p5["ELK 排版與退路"]
    p6["快取與縮放保留"]
  end
  subgraph s5["階段 5 版面調校"]
    p7["位置穩定與群組順序"]
    p8["循環線與箭頭間距"]
  end
  subgraph s6["階段 6 審閱與文件"]
    p9["截圖審閱與說明"]
  end
  p2 -.-> p3
  p3 -.-> p5
  p4 -.-> p5
  p5 -.-> p6
  p6 -.-> p7
  p6 -.-> p8
  p1 -.-> p9
  p7 -.-> p9
  p8 -.-> p9
  class p1,p2,p3,p4,p5,p6,p7,p8,p9 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 5.1 圖開頭的 frontmatter 跳過 | 1 | `.claude/scripts/overview.sh`, `.claude/hooks/tests/run-tests.sh` | 5.1 的 mermaid 開頭是 `---`／`config:`／`  layout: elk`／`---` → 模組分組與沒有 frontmatter 時相同（沒有模組落到 `_ungrouped`） |
| p2 | ELK 檔與授權、守門 | 2 | `.claude/templates/overview/elk.bundled.js`, `.claude/templates/overview/elkjs-LICENSE.md`, `.claude/scripts/check-counts.sh` | 範本目錄缺 `elk.bundled.js` → `check-counts.sh` 失敗，訊息含該檔路徑 |
| p3 | 複製與開 session 補產 | 2 | `.claude/scripts/overview.sh`, `.claude/hooks/session-start.sh`, `.claude/hooks/tests/run-tests.sh` | 跑完 `overview.sh` → `overview/elk.bundled.js` 與範本 `cmp` 相同 |
| p4 | edge-check 量穿框與交叉 | 3 | `.claude/hooks/tests/fixtures/overview/edge-check.js`, `.claude/hooks/tests/run-tests.sh`, `.claude/hooks/tests/README.md` | 一條線從 A 直穿 B 到 C → `through` 為 1、`throughList` 是 `["A->C 穿 B"]` |
| p5 | ELK 排版與退路 | 4 | `.claude/templates/overview/index.html`, `.claude/hooks/tests/run-tests.sh`, `.claude/hooks/tests/fixtures/overview/**` | 40 模組／52 線的測試資料 → `data-layout="elk"`，穿框、交叉、框重疊、群組框重疊都是 0 |
| p6 | 快取與縮放保留 | 4 | `.claude/templates/overview/index.html`, `.claude/hooks/tests/run-tests.sh` | 輪詢換一份只有 `generatedAt` 不同的 data.js → `data-elk-runs` 仍是 1 |
| p7 | 位置穩定與群組順序 | 5 | `.claude/templates/overview/index.html`, `.claude/hooks/tests/run-tests.sh` | 只把一個模組的改動檔數從 0 改成 6 → 每個模組的層與同層上下順序都不變 |
| p8 | 循環線與箭頭間距 | 5 | `.claude/templates/overview/index.html`, `.claude/hooks/tests/run-tests.sh` | a→b 與 b→a 同時存在 → 畫面上只有一條 a、b 之間的線，兩端都有箭頭 |
| p9 | 截圖審閱與說明 | 6 | `.claude/qa-history/*-overview-elk-review.md`, `.claude/hooks/tests/README.md` | 使用者看過三組資料的截圖後回答「確認」，記進 qa-history |

### 階段 1: mermaid frontmatter 不再讓整張圖被丟掉 ✅
- **依賴**：無
- [x] `overview.sh` 的 `parse_block`（約 1074 行）：決定 `kind` 之前，第一個非空行是 `---` 就進入 frontmatter 狀態，直到下一個 `---` 為止的行全部跳過；frontmatter 沒有收尾 → `kind` 維持 null（整塊不算 flow，與現在一樣丟掉） — 驗證：`bash .claude/hooks/tests/run-tests.sh --changed main`（只跑挑到的節）
- [x] `run-tests.sh` 的「overview.sh — 專案地圖」節加案例（用既有 `ov_arch` 的寫法造 5.1） — 驗證：同上
- **預估**：45min
- **驗收**：
  - 5.1 的 mermaid 區塊開頭是 `---`、`config:`、`  layout: elk`、`---`，接著 `flowchart LR` 和三個 subgraph → `.modules[].group` 與同一張圖拿掉 frontmatter 時完全相同，沒有模組是 `_ungrouped`
  - 5.1 的第一行是 `%%{init: {"layout": "elk"}}%%` → 分組同上（這條現在就會過，補成回歸測試）
  - frontmatter 只有開頭的 `---`、沒有收尾 → 這個區塊不被選為 5.1 容器圖（與現在行為相同），`overview.sh` exit 0
  - frontmatter 之後的 `a --- b` 仍畫成一條 a→b 的連線（`---` 只在區塊開頭才當 frontmatter）
- **注意**：不改 `mermaid_blocks`，只改 `parse_block`；frontmatter 裡的 YAML 一律不解讀

### 階段 2: 把 ELK 帶進模板（檔案、授權、複製、補產、守門） ✅
- **依賴**：無
- [x] 用 `cp` 放入 `.claude/templates/overview/elk.bundled.js`（elkjs **0.12.2** 的 `lib/elk.bundled.js`，1,649,276 bytes）。來源：實測時解出的 `/tmp/claude-1000/s/579187375566/scratchpad/map-elk/vendor/pkg/package/lib/elk.bundled.js`；scratchpad 被清掉的話在 scratchpad 跑 `npm pack elkjs@0.12.2` 再解開。**不要用 Write 寫這個檔、不改它的任何一個字**。sha256 記進「發現與決策」 — 驗證：`wc -c` 為 1649276
- [x] 放入 `.claude/templates/overview/elkjs-LICENSE.md`：上游 `LICENSE.md` 原文（EPL-2.0 全文），一字不改 — 驗證：`head -1` 為 `# Eclipse Public License - v 2.0`
- [x] `overview.sh` 的 `copy_page`（259-269 行）：範本目錄有 `elk.bundled.js` 時，內容不同才 `cp` 到暫存檔再 `mv` 進 `$OUT/elk.bundled.js`（照 index.html 的寫法）；內容相同不動、不 touch（補產條件只看存不存在） — 驗證：`run-tests.sh` 的 overview.sh 節
- [x] `session-start.sh` 約 400 行的補產條件多一個「或」：範本有 `elk.bundled.js` 且 `$_OV_OUT/elk.bundled.js` 不存在 → 補產。理由：`update-template` 的 rsync 保留來源 mtime，畫面原檔不一定比輸出新 — 驗證：`run-tests.sh` 約 4069 行那組
- [x] `check-counts.sh` 的專案圖解守門（約 497-536 行）：範本目錄缺 `elk.bundled.js` 或缺 `elkjs-LICENSE.md` → 各記一個失敗。守門註解寫明「elkjs 0.12.2，EPL-2.0（上游為 `EPL-2.0 OR GPL-3.0-or-later`，取 EPL-2.0）；檔案不可修改」。`index.html` 的 128KB 上限不涵蓋這個檔 — 驗證：`bash .claude/scripts/check-counts.sh`
- [x] `run-tests.sh`：overview.sh 節的沙箱（約 3391-3394 行）也複製 elk 檔；check-counts 節（約 5256 行）加兩個缺檔案例；約 1406 行「真的用 copy-template.sh 建新專案」那組加一條斷言 — 驗證：`bash .claude/hooks/tests/run-tests.sh --changed main`
- **預估**：1.5h
- **驗收**：
  - 範本目錄有 `elk.bundled.js` → 跑完 `overview.sh`，`overview/elk.bundled.js` 與範本 `cmp` 相同
  - 先把 `overview/elk.bundled.js` 的 mtime 設成 2000-01-01、範本沒變再跑一次 → mtime 仍是 2000-01-01
  - 範本目錄沒有 `elk.bundled.js` → `overview.sh` exit 0、照常產出 `index.html` 與 `data.js`、輸出目錄沒有 `elk.bundled.js`
  - 已有 `data.js`（內容 `sentinel`）、範本 `index.html` 不比輸出新、輸出目錄沒有 `elk.bundled.js` → `session-start.sh`（`OVERVIEW_SYNC=1`）重產：`data.js` 的 `.schema` 為 2，輸出目錄有 `elk.bundled.js`
  - 同上但範本目錄也沒有 `elk.bundled.js` → 不重產，`data.js` 仍是 `sentinel`
  - 範本目錄缺 `elk.bundled.js` → `check-counts.sh` 失敗，訊息含 `.claude/templates/overview/elk.bundled.js`；缺 `elkjs-LICENSE.md` → 失敗，訊息含該檔路徑
  - `copy-template.sh` 建出的新專案有 `.claude/templates/overview/elk.bundled.js` 與 `elkjs-LICENSE.md`
- **注意**：`copy-template.{sh,ps1}`、`update-template.{sh,ps1}` **不用改**：整個 `.claude/templates/` 原本就整包複製／同步（sh 的 `EXCLUDES`、ps1 的 `$excludeDirs`／`$excludeFiles` 都沒排它，`SYNC_CLAUDE_DIRS` 含 `templates`）。以 copy-template 那條斷言把關；若有人日後把 `*.js` 加進排除清單會紅

### 階段 3: 量線的尺——edge-check.js 進 hook 測試 ✅
- **依賴**：無
- [x] 新增 `.claude/hooks/tests/fixtures/overview/edge-check.js`：整份是一個函式 `(g) => {...}`（與 `qa-check.js` 同款，可原樣貼進 Playwright `browser_evaluate`）。帶 `g`（`{mods:[{id,x,y,w,h}], groups:[{x,y,w,h}], edges:[{from,to,pts:[[x,y],…]}]}`）就量 `g`；不帶就從 `#world` 讀主地圖的 `.mod > rect.box`、`rect.grp`、`path.edge`（世界座標；`M`／`L` 直接取點，`C` 曲線切成 16 段折線）。回傳 `{layout, mods, edges, through, throughList, crossings, modOverlap, groupOverlap}`。幾何判法照實測的 `tools/metrics.js`：穿框用 Liang–Barsky、框內縮 1px、排除線自己的起訖框；交叉排除交點落在任一模組框外擴 4px 內（端點匯流）；`throughList` 只留前 6 筆
- [x] `run-tests.sh` 新節「overview 地圖排版 — 線不穿框（headless chrome）」，節內寫到 `overview.sh` 與 `index.html`（讓 `_changed_rule` 的 `=overview.sh` 挑得到）。內含：(a) 有 node 時用 node `eval` 這支檔、餵手造幾何的單元案例；(b) 一個 jq 產生器 `el_data`，造三組 data.js：**D1** 6 模組／3 群組／5 線（web→api→db 的鏈）、**D2** 40 模組／6 群組／52 線（固定公式、不用亂數）、**D3** = D2 再加 a↔b 雙向、a→b→c→a 三角循環、一個被 10 條線指向的模組 hub。每個模組都帶 `pos`，模擬 `overview.sh` 的分欄（群組內第 i 個放 `{col: 群組序×2 + floor(i/4), row: i%4}`），退路版面才會跟真實資料一樣出現跨欄穿框；(c) 用 `nw_page` 同款 awk 把 edge-check 與一小段驅動（等 `#world` 畫好、把結果寫進 `<pre id="result">`）注入範本複本 — 驗證：`bash .claude/hooks/tests/run-tests.sh 線不穿框`
- [x] `hooks/tests/README.md` 的「專案圖解的測試資料與畫面檢查」補 `edge-check.js` 的用法一段 — 驗證：人讀
- **預估**：1.5h
- **驗收**：
  - 一條水平線從 A 右緣到 C 左緣、中途直穿 B → `through` 為 1、`throughList` 為 `["A->C 穿 B"]`
  - 同樣的起訖改成從 B 上方繞過的 L 形折線 → `through` 為 0
  - 線的端點落在自己的起訖框內 → 不算穿框（`through` 為 0）
  - 兩條線呈 X 交叉、交點離所有框都超過 4px → `crossings` 為 1；交點在某框外 2px 內 → `crossings` 為 0
  - 兩個模組框重疊 1px → `modOverlap` 為 1；只是共用一條邊 → 0；兩個群組框重疊 → `groupOverlap` 為 1
  - 現行頁面（沒有 ELK）載入 D2 → `mods` 為 40、`edges` 為 52、`through` ≥ 1（尺量得到現況的問題）
- **注意**：`qa-check.js` 不改：它的七項是「全部 0 才過」的人工審閱清單，線的指標另放一支，免得退路版面在人工審閱時永遠紅。D1／D2／D3 用 jq 現造，不跑 `gen-large.sh`＋`overview.sh`（Windows 上會慢到不能用）

### 階段 4: 主地圖改用 ELK 排版（含退路與快取） ✅
- **依賴**：階段 2, 3
- [ ] `index.html`：`<script src="elk.bundled.js"></script>` 放在 `data.js` 之前（classic script；頁首註解補一行「排版用 elkjs 0.12.2（EPL-2.0，授權檔 elkjs-LICENSE.md）；沒有這個檔時退回 overview.sh 的 pos 版面」）。照原型 `index-elk.html`（`tools/make-elk.js` 的三處替換）實作：`layout()` 末尾建 ELK 圖（群組當 compound node、`hierarchyHandling: INCLUDE_CHILDREN`、`edgeRouting: ORTHOGONAL`、`direction: RIGHT`、寬高沿用 `measure()`）、群組內 spacing 在**每個群組節點的 layoutOptions 各設一次**、`draw()` 的主地圖連線改畫 ELK 折線（`stroke-linejoin:round`）；拿不到 ELK 結果的線退回 `edgePath()` — 驗證：`bash .claude/hooks/tests/run-tests.sh 線不穿框`
- [ ] 非同步：先用 `pos` 版面畫，ELK 算完再重畫。快取鍵 = 模組 id／群組／寬高＋連線 from/to＋群組順序；鍵相同直接套快取（同步、不閃）、不再呼叫 `layout()`；算到一半資料又變 → 舊結果丟掉、只套最新鍵的結果
- [ ] ELK 算完時：使用者沒動過視圖（沒拖曳、沒滾輪、沒雙擊聚焦）才重新縮放成全圖；動過就保留目前縮放與平移。內部圖（`INNER`）開著時只存快取、不重畫主地圖
- [ ] 退路：`window.ELK` 不存在或 `layout()` reject → 保留 `pos` 版面，`console.error` 一次，不顯示錯誤給使用者
- [ ] 測試用的狀態放在 `<html>` 的 data 屬性（`--dump-dom` 讀得到）：`data-layout` = `pending`／`elk`／`fallback`，`data-elk-runs` = 本頁呼叫 ELK `layout()` 的次數。不加 `window.__elk` 之類的全域物件
- [ ] `run-tests.sh` 的「線不穿框」節：測試頁目錄要一起放 `elk.bundled.js`；加 D1／D2 與退路、快取、縮放、內部圖案例。慢的 ELK 用注入的 `window.ELK` 替身（`layout()` 晚 2 秒才 resolve）模擬 — 驗證：同上
- [ ] `wc -c .claude/templates/overview/index.html` 改前改後各量一次記進「發現與決策」；超過 112KB 照 ADR-2026-11-12-001 回報主模型，不自行瘦身 — 驗證：`bash .claude/scripts/check-counts.sh`
- **預估**：3h
- **驗收**：
  - D1、D2 各開頁 → `data-layout="elk"`，edge-check 的 `through`、`crossings`、`edgeOverlap`、`loose`、`modOverlap`、`groupOverlap` 都是 0，模組數與線數等於資料
  - D4（沒挑過的密圖）開頁 → `data-layout="elk"`，40 模組、66 線，`through`、`edgeOverlap`、`loose`、`modOverlap`、`groupOverlap` 都是 0，`crossings` 少於退路版面的 96
  - 測試頁目錄沒有 `elk.bundled.js` → `data-layout="fallback"`、畫面上的 `.mod` 數等於模組數、`window.onerror` 沒有被觸發
  - 注入一個 `layout()` 會 reject 的 `window.ELK` → `data-layout="fallback"`、`.mod` 數等於模組數
  - ELK 版畫好後輪詢換一份只改 `generatedAt` 的 data.js → `data-elk-runs` 仍是 1，每條 `.edge` 的 `d` 屬性與換之前相同
  - 輪詢換一份多一個模組的 data.js → `data-elk-runs` 變成 2，edge-check 六項仍為 0
  - 第一次開頁、ELK 算完 → `qa-check.js` 的 `offStage` 為 0（自動縮放成全圖）
  - ELK 版畫好、模擬一次滾輪放大後換一份多一個模組的 data.js → 重排完成後 `#world` 的縮放倍率與換之前相同（沿用 `keep-state.js` 量 `zl` 的方式）
  - 用晚 2 秒的 ELK 替身、在它 resolve 前展開某模組的內部圖 → resolve 之後 `<html>` 仍有 `v-inner`，畫面仍是內部圖
  - `check-counts.sh` 的專案圖解守門照綠（≤ 128KB、沒有外部網址、沒有 module script、token 區外沒有 hex）
- **注意**：headless chrome 的 `--virtual-time-budget` 要夠 ELK 跑完（實測 D2 規模約 300ms 實際時間），斷言前等 `data-layout` 變成 `elk`／`fallback`，不要用固定延遲。原型裡 ELK 算完就 `fitted = false` 重縮放，會打壞既有「換 data.js 縮放不變」的測試——這就是上面「沒動過視圖才重新縮放」那條的由來。既有 chrome 測試（約 3545 行、6329 行）只複製 `index.html`，會走退路版面，照舊會過

### 階段 5: 版面調校——位置穩定、群組順序、循環線、箭頭間距 ✅
- **依賴**：階段 4
- [x] 位置穩定：先用實際框高（框高隨本次改動檔數變，最多 6 列＋「還有 N 個」）。layered 的分層與同層排序只看圖的結構與輸入順序，框高只影響 y 與走線通道，預期層與順序不變；量出來不成立 → 改成「給 ELK 的高度固定取 6 列滿的高度、畫的時候用實際高度」，並把量到的位移寫進「發現與決策」
- [x] 群組順序：試 `elk.layered.considerModelOrder.strategy`（`NODES_AND_EDGES`／`PREFER_EDGES`）與 `considerModelOrder.components`；ELK 圖的 children 依 `d.groups` 順序、群組內依 `d.modules` 順序放入
- [x] 循環：同一對模組雙向的兩條線合成一條、兩端都畫箭頭（`marker-start` 用反向的箭頭 marker）；`data-from`／`data-to` 照第一條（圖例篩選的變淡判斷在約 704 行，兩端都看，對合併線一樣成立，不用改）；右側欄等讀 `D.edges` 的地方不動，合併只發生在繪製。三個以上的循環試 `elk.layered.cycleBreaking.strategy`（`GREEDY`／`DEPTH_FIRST`／`MODEL_ORDER`），挑全圖外框最小、且 edge-check 六項仍為 0 的那個
- [x] 整張圖太寬：階段 4 的 D4 在 1440 寬開頁只能縮到 17%，字看不見、上下大片空白。試 `elk.aspectRatio`、群組換行（`elk.layered.wrapping.strategy`）或 `direction: DOWN`，挑開頁縮放倍率最大、且 edge-check 除 `crossings` 外仍為 0 的；各選項的倍率記進「發現與決策」
- [x] 階段 4 審查的 4 點：地圖沒顯示時（或 Ctrl／Cmd 加 +／-）按鍵不可算「動過視圖」；補「回全圖後自動縮放」與「拖曳後重排不縮放」的測試；按著滑鼠時算完、接著拖動畫面不跳；重排期間沿用上一版座標，不先閃回舊版面（還沒有上一版時才用舊版面）
- [x] 箭頭擠：同一個框進很多線時試 `elk.layered.mergeEdges: true`（同側入口合成一點），或加大 `elk.spacing.edgeEdge`；挑能過下面那條驗收、全圖外框較小的
- [x] `run-tests.sh`「線不穿框」節：D3 案例＋穩定性案例（同一頁換兩份 data.js 比座標）＋無互連群組案例 — 驗證：`bash .claude/hooks/tests/run-tests.sh 線不穿框`
- **預估**：3h
- **驗收**：
  - D2 只把一個模組的改動檔數從 0 改成 6（框變高）→ 每個模組所在的層（依框左緣 x 由小到大的名次）不變、同一層內由上到下的順序不變
  - D1（web→api→db）→ 三個群組框的左緣 x 由小到大依序是 web、api、db
  - 三個群組之間沒有任何連線 → 群組框的閱讀順序（先比上緣 y、相差 < 40px 再比左緣 x）與 `data.groups` 的順序相同
  - a→b 與 b→a 同時存在 → 主地圖上連接 a、b 的 `.edge` 只有 1 條，同時有 `marker-start` 與 `marker-end`
  - a→b→c→a 三角循環 → edge-check 六項為 0，全圖外框的寬、高各不超過「同一份資料拿掉 c→a」的 1.3 倍
  - 模組 hub 有 10 條線進入 → 進入 hub 的箭頭端點兩兩距離 ≥ 12px（箭頭寬 7×1.6≈11.2px），或全部落在同一點（合併入口）
  - 同一群組、同一層的兩個模組框 → 上下間距 ≥ 36px（群組內 spacing 有生效）
  - D2、D4 在 1440 寬開頁 → 全圖縮放倍率不低於退路（舊）版面的倍率
  - 停在現況分頁按 +／- 或 Ctrl + - 後切到地圖 → 所有群組都在畫面內
  - 資料變動導致重排 → 新版面算完前，模組座標維持上一版 ELK 的座標
  - D3 → edge-check 六項都是 0；D4 → `crossings` 以外五項是 0，`crossings` 不高於階段 4 完成時的數字
- **注意**：1.3 倍、12px、36px 是規劃時的門檻；實測證明不合理要調，把新值與理由寫進「發現與決策」再改驗收，不要悄悄放寬。選項名稱已在 0.12.2 的 `elk.bundled.js` 裡確認存在，行為沒有查文件，以實測為準

### 階段 6: 截圖審閱與說明 ✅
- **依賴**：階段 1, 5
- [x] 用 headless chrome 截 D1、D2、D3 與 messy-fullstack（`MAKE_FIXTURE_LARGE=1` 跑過 `overview.sh` 的真實輸出）四組 × 1440 寬淺色，再挑 D2 補 390 寬與深色各一張；每張跑 `qa-check.js` 與 `edge-check.js`，數字一起交給主模型 — 驗證：兩支的結果都全 0／false
- [x] 主模型用 `AskUserQuestion` 給使用者看截圖：確認（Recommended）／要改（直接輸入要改的地方）。結果寫 `.claude/qa-history/YYYY-MM-DD-HHMMSS-overview-elk-review.md` — 驗證：檔案存在
- [x] `hooks/tests/README.md` 確認階段 3 的段落與最終行為一致 — 驗證：人讀。`.claude/README.md` 26、34 行補 `elk.bundled.js`（排版函式庫，EPL-2.0）**不在本線做**：文件線（`feat/doc-diagram-svg`）也改這個檔，留到兩條都合併後在主 checkout 補
- [x] ADR 改由主模型在開工前於 main 寫一份兩條線合併的（`.claude/context/decisions/ADR-2026-12-17-001-diagram-clarity.md`），本線不另寫 — 使用者 2026-12-17 決定
- **預估**：1h
- **驗收**：
  - 四組截圖的 `qa-check.js` 七項全為 0／false、`edge-check.js` 除 `crossings` 外全為 0（`crossings` 列出數字給使用者看）
  - 使用者對截圖回答「確認」，記進 `qa-history`；回答「要改」→ 回到階段 5，不合併
- **注意**：不要把 1.6MB 的 `elk.bundled.js` 內嵌進 artifact 做審閱，用截圖

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| 600 檔專案的地圖（40 模組、52 線） | 線穿過框 263 次、線交叉 177 次，很多線疊在同一水平線被框蓋住 | 穿框 0、線不疊在一起，交叉大幅減少（連線稀疏時可到 0），線走框與框之間的直角通道 |
| messy-fullstack＋LARGE（11 模組、12 線） | 線穿過框 12 次 | 穿框 0 |
| 兩個模組互相 import | 兩條線各畫一次，回頭那條繞外圍 | 一條線、兩端都有箭頭 |
| 架構文件 5.1 的 mermaid 開頭寫 frontmatter（`layout: elk`） | 整張圖被丟掉，模組全部變「未分組」 | 照常讀出分組與連線 |
| 開頁 | 立刻畫好（但線會穿框） | 先畫舊版面，約 0.5–0.9 秒（40–51 模組）後換成 ELK 版面；同一份資料再輪詢不重排 |
| 還沒拿到 `elk.bundled.js` 的舊專案 | — | 照舊版面畫，不報錯；下次開 session 自動補上 |

## 發現與決策

- 2026-12-17 實測（另一條線先做，產出在 `/tmp/claude-1000/s/579187375566/scratchpad/map-elk/`，會被清，關鍵數字抄在這裡）：原型 `index-elk.html` 由 `tools/make-elk.js` 從原檔改出；`tools/metrics.js` 在 shop-clean、messy-fullstack＋LARGE、600 檔三組量到 ELK 版穿框、交叉、框重疊、群組框重疊全為 0（原版 0／12／263 次穿框、600 檔交叉 177）。ELK 單次排版 183–291ms，開頁到畫好 large 組約 150ms → 620ms；原型只讓 index.html 多約 4KB
- 2026-12-17 決策：`elk.bundled.js` 放成**獨立檔**、不內嵌——1.6MB 遠超 index.html 的 128KB 護欄（ADR-2026-11-12-001），內嵌也會讓 index.html 無法閱讀。ADR-2026-11-12-001 列的「多一個檔」成本（`copy_page` 多一條、`session-start.sh` 補產多一條、`check-counts.sh` 守門擴到另一個檔）由階段 2 一次付清
- 2026-12-17 決策：放在 `.claude/templates/overview/`，`copy-template`／`update-template`（sh 與 ps1）整包帶 `templates/`，不用改；以 copy-template 的測試斷言把關
- 2026-12-17 授權：`package.json` 的 `license` 是 `EPL-2.0 OR GPL-3.0-or-later`，`LICENSE.md` 內文是 EPL-2.0（已查證）。取 EPL-2.0；檔案原樣散布、附授權全文即可，**不能改檔內容**（改了就要以 EPL 釋出修改）。授權檔放在範本旁（`elkjs-LICENSE.md`），不放 `.claude/ui/_licenses/`——那個目錄綁 `_sources.json` 與 `sync-ui-sources.sh`，是 UI 風格來源的授權
- 2026-12-17 決策：保留 `overview.sh` 的 `pos` 計算當「ELK 算完前的暫時位置／沒有 ELK 時的退路」。`run-tests.sh` 約 3450 行檢查 `pos.col` 的測試、`shop-clean.golden`（不含座標）都不受影響
- 2026-12-17 範圍外：邊標籤（ELK 排得了，但主地圖資料的 label 目前全空，另開）；模組內部圖與任務圖的排版不動；ELK 結果不存 `localStorage`（每次開頁重算一次，0.2–0.6 秒）
- 2026-12-17 範圍外、待主模型確認：`overview.sh` 自己產生的 mermaid（`overview.md` 與架構文件自動段，約 1827／1912／1993 行）要不要加 `layout: elk` 設定，看文件那條線的結論；要做的話改的是 `overview.sh`（本線的檔），另開一個小階段或小計畫
- 2026-12-17 `overview-serve.py` 對所有檔回 `Cache-Control: no-store`，每次開頁會重新下載 1.6MB 的 `elk.bundled.js`；本機與 SSH port 轉發可接受，不改
- 2026-12-17 規劃時沒量現行 `index.html` 的大小（最後一筆紀錄是 2026-11-12 的 91,702 bytes，之後還有改動）；階段 4 改前先量
- 2026-12-17 建議 `/adr`：「為什麼不用 dagre、不自己寫避線、不內嵌」三個月後會有人問。本 repo 的 ADR 放 `.claude/context/decisions/`
- 2026-12-29 `elk.bundled.js`（elkjs 0.12.2）sha256 `f17e0d78eb2b7262907c4503376399f75a4c6e78cfbc6ad677c94a3def5cd54c`；計畫寫的舊暫存路徑已不存在，改用 `npm pack elkjs@0.12.2` 重新取得，大小相同
- 2026-12-29 EPL-2.0 3.1(a) 要求附上原始碼取得方式，只附授權全文不夠 → 新增 `elkjs-SOURCE.md`，由 `check-counts.sh` 守門
- 2026-12-29 ELK 分群排版不保證交叉 0（兩群各 7 個模組的單調圖就排出 7 個），穿框與框重疊則都是 0。D2 是挑過、排得到 0 的圖 → 另加 D4（固定公式、看到 ELK 結果前就定案、不挑），交叉只要求少於現行版面
- 2026-12-29 尺原本量不到「線疊在同一水平線」→ 加 `edgeOverlap`。現行版面基準（through／crossings／edgeOverlap）：D1 0／0／0、D2 59／59／1、D3 78／60／4、D4 79／96／9；框重疊都是 0
- 2026-12-29 尺再加 `loose`（線端沒接在自己的框上）：線整條畫到空白處時其他項目全是 0，ELK 的座標換算錯了會漏掉
- 2026-12-29 階段 4 的測試把 `/tmp` 寫滿（42GB）：`cc_pad` 補到 100000 bytes，index.html 超過後變成負數，`head -c` 不會停。已修，見 `context/learned/2026-12-29-head-c-negative-fills-disk.md`
- 2026-12-29 階段 4 量測：D1–D3 六項全 0；D4 `crossings` 62（舊版面 96）、其餘 0。`index.html` 97,705 → 101,924 bytes（低於 112KB）
- 2026-12-29 「現況分頁」節的 3 個真伺服器案例在這台 VM 失敗或卡住，與地圖無關：改動前的版本一樣卡，連只有一行字的頁面用 Chrome 158 `--headless=new --virtual-time-budget` 開 `http://127.0.0.1` 也 4 次都卡住。這 3 項看 CI
- 2026-12-29 階段 5 開頁倍率（D1／D2／D3／D4，1440 寬）：舊版面 53.4／22.3／15.6／22.3%；階段 4 的 RIGHT 44.6／14.2／15.6／16.5%；只加 `aspectRatio` 沒有變化；DOWN 52.7／17.2／18.5／18.8%；`SEPARATE_CHILDREN` 跨群組的線沒有路徑，不能用。採 RIGHT＋`MULTI_EDGE` 折行＋`aspectRatio` 2：53.7／27.1／24.6／36.2%，D1–D3 六項全 0、D4 `crossings` 60
- 2026-12-29 箭頭間距 ELK 選項解不了 → 框高至少 13×（進入線數＋1），只有進入線 8 條以上的框會變高
- 2026-12-29 位置穩定：D2 的 40 個模組逐一變高，層與順序都不變，最大位移 x 48px、y 273px；審查發現 D3 有 6 個模組會換層或換順序 → 改用計畫的備案：給 ELK 的高度固定取 6 列滿的高度
- 2026-12-29 `index.html` 101,924 → 104,084 bytes（低於 112KB）
- 2026-12-29 審查 R1 後改版（`7d410e5`）。「固定高度」備案試了約 1,500 組參數，D2／D3／D4 最好只有 17.3／15.5／20.2%，低於舊版面 → 主模型決定不用，改挑一組換層不敏感的參數、仍用實際框高：262 案單一模組變高＋每張圖 100 次多模組變動，換層或換順序 0 案。這是實測結果，不是結構保證
- 2026-12-29 新參數的開頁倍率 D1–D4：53.7／26.0／18.7／24.2%（都高於舊版面，但 D3、D4 低於 `8abfe10` 的 24.6／36.2%）；`thoroughness` 100 → 30，單次排版 D2／D3／D4 245／288／403ms（原 178／973／1154ms）；D4 `crossings` 61。取捨理由：畫面不卡、模組不換位置比全圖大一點重要，兩種倍率下模組名都看不清
- 2026-12-29 `index.html` 104,084 → 105,645 bytes
- 2026-12-29 更正耗時：245／288／403ms 是暖機後的值。複審用 node 量，開頁第一次 D2／D3／D4 約 0.5／0.7／0.9 秒，60–80 模組 1.0–1.4 秒（改版前 2.4–2.9 秒）
- 2026-12-29 複審 R2 通過，已知小問題：縮放 55% 以上、改動檔數變多時，重排完成前（約一次排版的時間）檔名會超出舊框、蓋到下面的框。階段 6 若要改畫面就一起修，否則記技術債
- 2026-12-29 階段 6 截圖：D1／D2／D3／messy-fullstack＋LARGE（11 模組）1440 淺色、D2 深色、D2 390 寬，六項線與七項畫面檢查全 0；開頁倍率 54／26／19／41%。390 寬要用內嵌框拍（Chrome 視窗最窄 500，直接截會看起來被切掉）
- 2026-12-29 待使用者決定：低於 55% 時改成「放大模組名稱、狀態只留顏色圓點」（只做了截圖示意，沒改產品程式）
- 2026-12-30 使用者決定地圖先做到這裡：新排版合併，放大模組名稱與深色框線不做（`.claude/qa-history/` 的 overview-elk-review）。LOW「重排期間檔名超出框」記為技術債；深色模式的模組框與群組底色接近，同樣不處理
