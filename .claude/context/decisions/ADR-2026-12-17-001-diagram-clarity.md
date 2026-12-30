---
status: 已接受
date: 2026-12-17
decision-makers: [使用者]
consulted: [general-purpose（兩份實測）, planner]
informed: []
---

# ADR-2026-12-17-001: 圖表清楚度——專案地圖改用 ELK 排版，架構文件另附手寫 SVG

## 背景

使用者要的圖是「能用且清楚、不重疊」，標準是 Claude 逐框排版的 artifact 圖（`pic/11.png`）。現況兩處都做不到：

- **專案地圖**（`templates/overview/index.html`）：`overview.sh:1621-1633` 依依賴深度分欄、每欄 4 個；
  `index.html` 的 `edgePath` 框到框直連。線會穿過其他框、疊在同一水平線上被框蓋住。
- **架構文件的 mermaid**：dagre 在群組與交叉多時線擠成一束斜切；ELK 線不穿框但圖變直式、繞線長。

兩處原因不同：地圖是腳本自動排、要 0 token 自動更新；文件是一次性寫、可以花 token 換品質。

## 決策驅動因素

* 線不穿框、不疊線，數字可量
* 文件要在 VS Code 預覽、GitHub/GitLab、專案地圖頁、簡報／PDF 四處都能看
* mermaid 是專案地圖讀分組與邊的來源，不能被取代
* 不引進執行期網路依賴（地圖用 file:// 或本機伺服器開）

## 考慮過的選項

| 選項 | 用在 | 結果 |
|---|---|---|
| A. 地圖繼續修自製排法（加避線） | 地圖 | ❌ 等於自己維護排版引擎，邊界情況會一直冒 |
| B. 地圖改用 elkjs（layered、群組 compound、直角走線） | 地圖 | ✅ 實測三組資料線穿框／交叉從 12、263／177 降到 0 |
| C. 文件 mermaid 加 `layout: elk` | 文件 | ❌ 圖變直式、繞線長、有跳線；GitHub 不支援（退回 dagre） |
| D. 文件另附 Claude 手寫 SVG，mermaid 留正本 | 文件 | ✅ 三版裡唯一達到 `11.png` 水準、A4 一頁 |
| E. 裝 diagram-design（cathrynlavery）當依賴 | 文件 | ❌ 產出帶 CSS 並注入 Google Fonts，`<img>` 顯示抓不到字型；README 自己說常改的文件用 Mermaid 較好 |
| F. 做 SVG 排版產生器 | 文件 | ❌ 同 A，等於維護排版引擎 |

實測產出（scratchpad，會被清）：數據已抄進兩份 plan 的「發現與決策」。

## 決策

**地圖選 B，文件選 D（借 E 的規則、不裝它）。**

- **地圖**：`elk.bundled.js`（elkjs 0.12.2，原樣）放 `templates/overview/` 成**獨立檔**、不內嵌——1.6MB 遠超
  ADR-2026-11-12-001 的 128KB 護欄。授權 EPL-2.0 全文放範本旁（不放 `.claude/ui/_licenses/`，那裡綁 UI 風格來源）。
  `overview.sh` 的舊位置計算保留，當 ELK 算完前的暫時位置與載入失敗時的退路。
  實作：`plans/archive/adhoc-2026-12-17-overview-elk-layout.md`。
- **文件**：mermaid 永遠是正本；給人看的場合在 md 上方放 `![](docs/diagrams/<名>.svg)`、mermaid 收進 `<details>`。
  新增 `doc-diagrams` skill 放畫法規則與雙軌寫法，附只用 Python 標準庫的 SVG 檢查腳本（文字溢出、線穿框、重疊）。
  `/docs-init` 寫完架構文件後問要不要產 SVG 版，推薦「產」。mermaid 改了而 SVG 沒跟上時 `/verify` 只印提醒、不擋。
  實作：`plans/adhoc-2026-12-17-doc-diagram-svg.md`。
- mermaid 若要指定排版，只能用 `%%{init: {"layout": "elk"}}%%`，**不用 `---` frontmatter**
  （現行 `overview.sh` 的 `parse_block` 會把整塊丟掉；修正歸地圖那份 plan 的階段 1）。
- `overview.sh` 自己產生的 mermaid 不加 ELK 設定（理由同 C）。

## 犧牲

1. 模板多帶 1.6MB；大型專案開頁到畫好約 150ms → 620ms；本機伺服器回 `no-store`，每次開頁重新下載
2. ELK 決定群組左右順序與位置，跟舊版不同；位置穩定性要靠地圖 plan 階段 5 調校
3. SVG 不會跟著 mermaid 自動更新，架構大改時要重畫（格子沒空位約重畫三分之一）；只靠 `/verify` 提醒
4. 機器沒有 Python 時，SVG 檢查退回人工清單

## 後果

* 好：地圖線不穿框可由 hook 測試量化守住；文件圖在四個觀看處都能看
* 壞：多一個第三方授權（EPL-2.0）要跟著散布；SVG 跑檢查目前只靠 skill 流程，模型可能跳過（合併後用 skill-compliance 第 14 題觀察，跳過就升級成 hook）
