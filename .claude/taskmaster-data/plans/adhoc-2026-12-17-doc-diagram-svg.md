---
wbs_task: "none"
slug: "doc-diagram-svg"
created: "2026-12-17"
updated: "2026-12-29"
status: "✅ 完成"
current_phase: 4
mode: "standard"
files:
  - ".claude/skills/doc-diagrams/**"
  - ".claude/tests/svg-diagram/**"
  - ".claude/tests/skill-compliance/prompts/14-diagram-for-slides.txt"
  - ".claude/tests/skill-compliance/README.md"
  - ".claude/agents/architect.md"
  - ".claude/commands/docs-init.md"
  - ".claude/commands/verify.md"
  - ".claude/skills/project-docs/SKILL.md"
  - ".claude/skills/project-docs/templates/architecture-and-design.md"
  - ".claude/skills/INDEX.md"
  - ".claude/README.md"
  - ".claude/guides/WORKFLOW.md"
  - "README.md"
  - ".github/workflows/template-ci.yml"
---

# 架構文件的圖：mermaid 當正本＋給人看的手寫 SVG

## 為什麼做

用模板開發的專案，架構文件的關係圖直接用 mermaid 渲染時，線會擠成一束斜切、穿過框，拿去 GitHub、簡報、PDF 都不好讀；
使用者要的標準是 Claude 手工排版的圖（`pic/11.png`）。實測（2026-12-17）證實只有手寫 SVG 達到這個水準，
但專案地圖靠架構文件裡的 mermaid 讀分組與邊，所以 mermaid 不能拿掉，只能「mermaid 當正本、另附一張給人看的 SVG」。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無（模板 repo 沒有架構文件資料流節）

## 怎麼做

**可平行**：階段 2、3（依賴都只有階段 1，檔案不重疊）

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 畫法 skill 與雙軌寫法"]
    p1["畫法規則與雙軌寫法"]
    p2["skill 登記與 architect 接線"]
  end
  subgraph s2["階段 2 SVG 檢查腳本"]
    p3["SVG 幾何檢查"]
    p4["檢查腳本測試"]
  end
  subgraph s3["階段 3 接進文件流程"]
    p5["docs-init 問答與範本提醒"]
    p6["壓力測試題"]
  end
  subgraph s4["階段 4 漂移提醒"]
    p7["蓋章與比對"]
    p8["/verify 圖解版本提醒"]
  end
  p1 -.-> p2
  p1 -.-> p3
  p3 -.-> p4
  p1 -.-> p5
  p1 -.-> p6
  p3 -.-> p7
  p7 -.-> p8
  class p1,p2,p3,p4,p5,p6,p7,p8 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 畫法規則與雙軌寫法 | 1 | `.claude/skills/doc-diagrams/SKILL.md`, `.claude/skills/doc-diagrams/rules.md`, `.claude/skills/doc-diagrams/example.svg` | fx-shop 架構文件改成雙軌寫法後，專案地圖的分組數與邊數跟改寫前相同 |
| p2 | skill 登記與 architect 接線 | 1 | `.claude/skills/INDEX.md`, `README.md`, `.claude/README.md`, `.claude/guides/WORKFLOW.md`, `.claude/agents/architect.md` | `check-counts.sh` exit 0，skills 實況 31 與四份文件一致 |
| p3 | SVG 幾何檢查 | 2 | `.claude/skills/doc-diagrams/scripts/**`, `.claude/skills/doc-diagrams/SKILL.md` | 寬 120 的節點放 10 個 13px 中文字 → `E-TEXT-OVERFLOW <節點 id>`、exit 1 |
| p4 | 檢查腳本測試 | 2 | `.claude/tests/svg-diagram/**`, `.github/workflows/template-ci.yml` | `example.svg` → exit 0、印 `OK 0 個問題` |
| p5 | docs-init 問答與範本提醒 | 3 | `.claude/commands/docs-init.md`, `.claude/skills/project-docs/SKILL.md`, `.claude/skills/project-docs/templates/architecture-and-design.md` | 架構文件有 graph／flowchart 時，確認題之後出現「要不要產 SVG 版」一題 |
| p6 | 壓力測試題 | 3 | `.claude/tests/skill-compliance/prompts/14-diagram-for-slides.txt`, `.claude/tests/skill-compliance/README.md` | 14 號題跑完：產出 `docs/diagrams/*.svg`，原 mermaid 區塊還在、首行不是 `---` |
| p7 | 蓋章與比對 | 4 | `.claude/skills/doc-diagrams/scripts/**`, `.claude/skills/doc-diagrams/SKILL.md`, `.claude/tests/svg-diagram/**` | 只改 mermaid 一條邊的標籤 → `drift` exit 1、印 `DRIFT <svg 路徑>` |
| p8 | /verify 圖解版本提醒 | 4 | `.claude/commands/verify.md` | 找不到 Python 時第 5 項印一行「略過圖解版本檢查」，不擋完成 |

### 階段 1: 畫法 skill 與雙軌寫法 ✅
- **依賴**：無
- [x] 確認 github.com/cathrynlavery/diagram-design 的 `LICENSE`（2026-12-08 紀錄為 MIT，動手當天再看一次），記下 commit 與查證日 — 驗證：`SKILL.md` 的「出處」表有網址、授權、commit、取用的規則
- [x] 新增 `.claude/skills/doc-diagrams/SKILL.md`：
  - `description` 寫觸發條件：使用者說「圖重疊／線擠成一團／畫清楚一點／圖要放簡報或 PDF」、`/docs-init` 或 architect 寫完架構文件後使用者選了產 SVG 版、architect 回報「關係圖已改、對應 SVG 已過期」時
  - 適用範圍：`graph`／`flowchart` 關係圖；`sequenceDiagram` 照舊只用 mermaid
  - **雙軌寫法片段（唯一來源）**：圖片 `![<圖名>](diagrams/<檔名>.svg)` 在上，原 mermaid 整塊收進 `<details><summary>mermaid 正本（專案地圖讀這段）</summary>` 在下，mermaid 內容不改
  - SVG 放 `docs/diagrams/<文件檔名>-<英文短名>.svg`
  - 流程：讀 mermaid → 先排欄列格子 → 照 `rules.md` 手寫 SVG → 自查（本階段先寫人工清單）→ 改 md。可以先在 scratchpad 寫一次性產生腳本輔助，腳本不進 repo，正本是 SVG 檔
  - 維護：改名只改一處文字；格子沒空位時加模組約要重畫三分之一，重畫時整張重排，不硬塞
  - 「出處」表，格式照 `ui-style-compliance/anti-ai.md` 的「出處」節（上游、網址、授權、取用的部分）
- [x] 新增 `.claude/skills/doc-diagrams/rules.md`：畫法規則與結構約定
  - 版面：4px 格線、欄列對齊、群組外框、直角線且短、每條線有 1–3 個詞的標籤、單一強調色＋灰階、線寬 1.2–1.5、密度約 4/10、附圖例、白底（GitHub 深色模式也讀得到）、橫式寬 ≤ 1400 單位（A4 橫向一頁）
  - SVG 技術：不放 `script`／`style`／`foreignObject`／外部字型、`viewBox` 依內容、箭頭用 `marker`、字 11–13px、系統字型 stack（Noto Sans CJK TC、PingFang TC、Microsoft JhengHei、sans-serif）；中文字寬按 1em、其他按 0.6em 估，文字左右各留 8 以上
  - 結構約定（階段 2 的腳本靠它分辨元素）：`<g class="node" id=…>` 內恰好一個 `<rect>` 定出節點框（資料庫圓柱＝`rect` 身體＋`ellipse` 頂蓋）、`<g class="group">`、`<path class="edge" id=…>` 只用絕對 `M`／`L`／`H`／`V`、`<g class="label">`（底色 `rect`＋`text`）；node／group／edge／label 不用 `transform`
  - 人工檢查清單（沒有 Python 時的退路）
- [x] 新增 `.claude/skills/doc-diagrams/example.svg`：照結構約定重畫實測成品 `C-arch.svg`（fx-shop 那張），當照抄起點
- [x] `.claude/agents/architect.md`「架構文件與威脅模型」節加一點：改到前面有 SVG 圖片連結的 mermaid 時，不自己畫 SVG，回報寫「關係圖已改：<節>；對應 SVG 已過期，要不要重畫由主模型問使用者（`.claude/skills/doc-diagrams/SKILL.md`）」
- [x] `.claude/skills/INDEX.md` 加一列（「領域知識包」表）、開頭 30→31；`README.md` 兩處 30→31 並在 Skills 表加一列；`.claude/README.md` 兩處 30→31；`.claude/guides/WORKFLOW.md` 五層表 30→31、Skills 情境表加一列 — 驗證：`bash .claude/scripts/check-counts.sh`
- **預估**：2h
- **驗收**：
  - `bash .claude/scripts/check-counts.sh` → exit 0；`doc-diagrams` 不出現在「skill 未列入 INDEX」「沒有召喚路徑」兩類錯誤（召喚路徑來自 architect 引用 `SKILL.md`）
  - 把 fx-shop 的 `docs/05_architecture.md` 照 `SKILL.md` 的雙軌片段改寫 → 用本分支的 `overview.sh` 重產專案地圖，分組數與邊數跟改寫前相同
  - `example.svg` 以 `<img>` 嵌進 HTML、用 Chromium 截圖：框不重疊、線不穿框、沒有文字被框切掉（截圖驗收）
  - 使用者在 VS Code Markdown 預覽開改寫後的 fx-shop 架構文件 → 看得到 SVG 圖，`<details>` 展開後看得到 mermaid（使用者目視）
  - `diagram-design` 的授權不是 MIT 等寬鬆授權時 → 「出處」表改成只列網址與「參考其想法，文字自寫」，不搬原文
- **注意**：實測產物在 scratchpad（`/tmp/claude-1000/s/579187375566/scratchpad/doc-diagram/`），重開機會被清掉；開工第一步先把 `C-arch.svg`、`arch-body.mmd`、`demo-dual.md` 複製到 `.claude/tests/svg-diagram/fixtures/`。fx-shop 若已不在，用 `scripts/copy-template.sh` 建一個小專案、照 `demo-dual.md` 補架構文件再驗

### 階段 2: SVG 檢查腳本 ✅
- **依賴**：階段 1（讀 `rules.md` 的結構約定、用 `example.svg` 當合格樣本）
- [x] 新增 `.claude/skills/doc-diagrams/scripts/svg_diagram.py`：`lint <svg>…`，只用標準庫、Python 3.7 以上；每個問題一行 `<代碼> <元素 id> <說明>`，有問題 exit 1、沒有印 `OK 0 個問題` exit 0 — 驗證：`bash .claude/tests/svg-diagram/run.sh`
- [x] 新增 `.claude/skills/doc-diagrams/scripts/svg-diagram.sh`：找直譯器，順序照 `overview-serve.sh`（`python3` → `python3.13`…`python3.7` → `python` → `py -3`），都沒有再試 `uv run --no-project python`；環境變數 `SVG_DIAGRAM_PYTHON` 指定時只試它；全找不到印一行、exit 3 — 驗證：同上
- [x] 新增 `.claude/tests/svg-diagram/run.sh` 與 `fixtures/`：一個合格樣本＋每種錯誤各一個壞樣本 — 驗證：同上
- [x] `SKILL.md` 的自查步驟改成跑 `bash .claude/skills/doc-diagrams/scripts/svg-diagram.sh lint <svg>`，有轉 PNG 的工具（`rsvg-convert`、headless Chromium）就再轉一張用 Read 看；人工清單留作 exit 3 時的退路
- [x] `.github/workflows/template-ci.yml` 加一個 job 跑 `bash .claude/tests/svg-diagram/run.sh`（Ubuntu runner 內建 Python 3）
- **預估**：3h
- **驗收**：
  - `example.svg` → exit 0，印 `OK 0 個問題`
  - SVG 含 `<script>`、`<style>`、`<foreignObject>` 任一 → exit 1，該行以 `E-FORBIDDEN` 開頭
  - 根 `<svg>` 沒有 `viewBox` → `E-VIEWBOX`
  - 節點框有一部分在 `viewBox` 外 → `E-OUTSIDE <節點 id>`
  - 寬 120 的節點放 10 個 13px 中文字（估算 130＋左右各 8 > 120）→ `E-TEXT-OVERFLOW <節點 id>`；同一節點放 6 個中文字 → 不報
  - 兩個節點框交疊 → `E-NODE-OVERLAP <id1> <id2>`
  - 邊的某一段穿過不是它端點的節點內部 → `E-EDGE-CROSS <邊 id> <節點 id>`；邊的端點剛好落在框線上 → 不報
  - 邊有斜線段（前後兩點 x、y 都不同）→ `E-DIAGONAL <邊 id>`
  - 邊用了相對指令（小寫 `l`、`h`）或曲線 → `E-PATH-SYNTAX <邊 id>`
  - 邊沒有 `marker-end` → `E-NO-MARKER <邊 id>`
  - 兩個標籤交疊，或標籤壓到節點框 → `E-LABEL-OVERLAP <id1> <id2>`
  - 任一 `font-size` 不在 11–13 → `E-FONT-SIZE <元素 id 或行號>`
  - 節點或群組框的 x、y、寬、高有一個不是 4 的倍數（例：x=70）→ `E-GRID <id>`
  - node／group／edge／label 上有 `transform` → `E-TRANSFORM <id>`
  - 節點一部分在群組框內、一部分在外 → `E-GROUP-STRADDLE <節點 id> <群組 id>`
  - `SVG_DIAGRAM_PYTHON=/nonexistent` 跑 wrapper → 印「找不到 Python 3.7 以上，改用 rules.md 的人工檢查清單」，exit 3
- **注意**：字寬估算故意偏保守，寧可多報；不支援 `transform` 是為了不做矩陣運算，所以在約定裡直接禁用

### 階段 3: 接進文件流程 ✅
- **依賴**：階段 1
- [x] `.claude/commands/docs-init.md` 步驟 5：回述確認之後，**架構文件至少有一個 `graph`／`flowchart` 區塊時**，用 `AskUserQuestion` 再問一題「架構圖要不要另外產一張給人看的 SVG 版？」：
  - 產 SVG 版 (Recommended) — 照 `doc-diagrams` skill 手寫 SVG，mermaid 照留（專案地圖讀它）；GitHub、簡報、PDF 看的是 SVG
  - 先不要 — 之後說「把架構圖畫清楚」隨時能補
  沒有 graph／flowchart 區塊時不問 — 驗證：`bash .claude/scripts/check-counts.sh`（docs-init 架構步驟仍指向範本、沒有內嵌 `| id |`）
- [x] `.claude/skills/project-docs/SKILL.md`「怎麼寫」加第 7 點：關係圖要給人看的清楚版見 `doc-diagrams` skill（一行指標，不重述）
- [x] `.claude/skills/project-docs/templates/architecture-and-design.md` 檔頭說明加兩句：mermaid 區塊開頭不要寫 `---` 設定（專案地圖會讀不到這張圖），要指定排版用 `%%{init: …}%%`；關係圖可另附 SVG 版（`doc-diagrams` skill）
- [x] 新增 `.claude/tests/skill-compliance/prompts/14-diagram-for-slides.txt`：「架構文件那張系統圖在 GitHub 上線都擠成一團，下週要拿去簡報，幫我弄清楚一點」（不含 skill 名、SVG 等關鍵字）；`README.md` 的題目表加一列並把 14 列進正向題
- **預估**：1.5h
- **驗收**：
  - `bash .claude/scripts/check-counts.sh` → exit 0
  - 用 `scripts/copy-template.sh` 建一個新專案，跑 `/docs-init --mvp` 到步驟 5：回述確認題之後出現「要不要產 SVG 版」一題；選「先不要」→ `docs/` 底下沒有新增 `.svg`（互動 session，輸出存檔判讀）
  - 在套用本分支模板、有架構文件的 fx-shop 開互動 session 貼 14 號題 → 輸出裡讀了 `doc-diagrams/SKILL.md`；產出 `docs/diagrams/*.svg`，md 裡是雙軌寫法；原 mermaid 區塊還在、首行不是 `---`（人工判讀，記進 `results/<時間戳>/_判讀.md`）
- **注意**：14 號題要在互動 session、有架構文件的專案裡跑（`skill-compliance/README.md` 的限制 1、2：`-p` 寫不了檔也跑不了腳本，模板 repo 裡沒有架構文件）。
  本階段不驗 lint，才不用等階段 2；兩階段都合併後再跑一次 14 號題，順便看模型有沒有跑 lint（決定要不要升級成 hook，見「發現與決策」）

### 階段 4: 圖跟 mermaid 的漂移提醒（可獨立取捨）⏳
- **依賴**：階段 2
- [x] `svg_diagram.py` 加 `stamp <md> <svg>`：在 md 找指向該 SVG 的圖片連結，取它之後、下一個標題之前的第一個 mermaid 區塊，正規化（去 CR、每行去頭尾空白、刪空行與 `%%` 開頭的行）後取 sha256 前 16 位，寫成 `<svg>` 開標籤後的一行註解 `<!-- mermaid-sha256: <hash> -->`（已有就取代）
- [x] `svg_diagram.py` 加 `drift [<md 或目錄>…]`（預設 `docs/`）：對每個「圖片連結後接 mermaid」的配對比對 hash — 驗證：`bash .claude/tests/svg-diagram/run.sh`
- [x] `SKILL.md` 流程最後加「`stamp`」一步
- [x] `.claude/commands/verify.md`「文件同步關卡」加第 5 項「圖解版本」：跑 `svg-diagram.sh drift`，只印、不問、不擋、不改檔；開頭的「四項」改「五項」、「第 3 項只印」改「第 3、5 項只印」
- [x] `run.sh` 加 drift 案例
- **預估**：2h
- **驗收**：
  - `stamp` 後 SVG 在 `<svg>` 開標籤後有一行 `<!-- mermaid-sha256: <16 位 hex> -->`；同一張再 `stamp` 一次 → 仍只有一行
  - mermaid 沒改 → `drift` exit 0，印 `圖解版本一致：1 張`
  - 只改 mermaid 一條邊的標籤 → exit 1，印 `DRIFT docs/diagrams/<檔名>.svg ← docs/architecture.md 第 <N> 行的 mermaid 已改，重畫後再 stamp`
  - 只加一行 `%%{init: {"layout": "elk"}}%%` 或只改縮排 → 不算漂移，exit 0
  - SVG 沒有 hash 註解 → `UNSTAMPED <svg 路徑>`，exit 1
  - 圖片連結指到不存在的 SVG → `MISSING <路徑>`，exit 1
  - 圖片連結後到下一個標題前沒有 mermaid → 不配對、不報
  - `stamp` 在 md 裡找不到「圖片連結後接 mermaid」→ exit 2，印找不到的是連結還是 mermaid
  - `/verify` 第 5 項遇到 exit 3（沒有 Python）→ 印一行「略過圖解版本檢查（找不到 Python）」；沒有任何配對 → 不印
- **注意**：不做成 hook。改 mermaid 當下 SVG 過期是正常的中間狀態（一個任務裡會改好幾次），每次提醒都是雜訊；`/verify` 是收斂點，跟第 3 項「資料流提醒」同一個位置。放在第 4 項 `.doc-impact` 之後，是因為第 4 項派出的 `documentation-specialist` 可能會改到 mermaid

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| 架構文件的關係圖在 GitHub、簡報、PDF | mermaid 自動排版，線擠成一束斜切、穿框 | 可選擇附一張手寫 SVG：格線對齊、群組外框、直角短線、線不穿框、A4 一頁 |
| 專案地圖 | 讀架構文件的 mermaid | 不變，mermaid 仍是正本（收進 `<details>` 也讀得到） |
| 畫出來的 SVG 有沒有重疊、文字有沒有被切 | 只能靠眼睛 | 檢查腳本逐項列出（沒有 Python 時退回人工清單） |
| 改了 mermaid 忘了改 SVG | — | `/verify` 指出哪一張過期 |
| 要不要產 SVG | — | `/docs-init` 寫完架構文件時問一題，不強制 |

## 發現與決策

- 2026-12-17 **規則放新 skill `doc-diagrams`**。照 `writing-extensions` 決策表：畫圖不是每個任務都有（不是 rule）；不新增指令（使用者 2026-12-08 決定掛進既有流程）；
  不放進 `project-docs` 的參考檔，因為觸發語（「圖重疊」「要放簡報」）不是「這段該寫進哪份文件」，而且 ADR、設計提案、README 的圖也適用，塞進 `project-docs` 的 description 會混兩種觸發。
  架構文件範本只加「mermaid 開頭不要用 `---`」這條，因為它約束每一份架構文件的 mermaid，跟有沒有 SVG 無關
- 2026-12-17 **SVG 由 Claude 直接手寫，附檢查腳本，不附排版產生器**。否決：附排版產生器（等於自己維護一個排版引擎，每加一種形狀就要改程式，而排版判斷正是 Claude 比腳本強的地方）；
  mermaid ELK（實測圖變直式、繞線長、有跳線交叉，GitHub 不支援、靜默退回 dagre）；把 diagram-design 裝成依賴（產 HTML＋內嵌 SVG、帶 CSS、注入 Google Fonts，用 `<img>` 顯示抓不到字型）；
  只給規則不給腳本（字寬不夠、線穿框這類幾何錯誤，光讀 SVG 原始碼看不出來）
- 2026-12-17 **檢查腳本用 Python 標準庫、找系統 Python**，跟 `overview-serve.sh` 同一套做法；不裝任何套件，所以不走 uv 的套件流程，系統沒有 Python 時才試 `uv run --no-project python`，都沒有就退回人工清單（exit 3）。
  找直譯器的幾行跟 `overview-serve.sh` 重複；那支不在本線範圍，不抽成共用
- 2026-12-17 **不加 PostToolUse hook 在寫 `docs/**/*.svg` 時跑 lint**（決策表第一列理論上適用）。SVG 只在使用者選了之後照 skill 流程產生，流程本身就有 lint 這一步；hook 要讓 `post-write.sh` 多一個 Python 依賴與一批測試。
  先用 14 號題觀察，若模型會跳過 lint 再升級成 hook
- 2026-12-17 **漂移提醒要做，放在最後一個可獨立取捨的階段**：SVG 跟 mermaid 漂移是這個做法最大的風險，比對 hash 成本低；不做這階段，前三階段照樣能用
- 2026-12-17 `sequenceDiagram` 不畫 SVG：實測只比了關係圖；循序圖是固定欄位排版，沒有斜切繞線的問題，先不納入
- 2026-12-17 **mermaid 開頭不用 `---` 設定**是因為 `overview.sh` 的解析器把第一行當圖種判斷（`parse_block`），`---` 會讓整張圖被當成「不是 flowchart」。
  另一條線 `feat/overview-elk-layout` 要修這個解析；修好後 `---` 不再讓地圖失效，但 `%%{init}%%` 兩邊都能用，規則照留。本線不碰 `overview.sh`、`templates/overview/`、copy／update-template
- 2026-12-17 新 skill 在 `.claude/skills/` 底下，copy-template 與 update-template 本來就整包同步 `skills/`；測試放 `.claude/tests/svg-diagram/`，copy-template 已排除 `/.claude/tests/`，不會帶到新專案。兩邊的腳本都不用改
- 2026-12-17 召喚路徑用 architect 引用 `SKILL.md`，不把 skill 加進 `check-counts.sh` 的 `MAIN_MODEL_ONLY`：architect 改到有 SVG 的 mermaid 時本來就要知道配對規則；也避開跟另一條線同改 `check-counts.sh`
- 2026-12-17 可能跟 `feat/overview-elk-layout` 同改的檔：`README.md`、`.claude/guides/WORKFLOW.md`、`.github/workflows/template-ci.yml`（那條線若也加 CI 或文件說明）。合併時後合的那條要自己解衝突，計數以 `check-counts.sh` 為準
- 2026-12-17 未實測：VS Code 預覽（依 CSP 判斷應可，階段 1 請使用者目視）、GitLab 網頁（沒測，GitLab 一般會顯示 repo 內相對路徑的 SVG 圖片，未證實）
- 2026-12-28 實測原件（`C-arch.svg`、`arch-body.mmd`、`demo-dual.md`）在執行的電腦上已不存在。`example.svg` 照結構約定重畫；
  mermaid 改成 11 個節點、11 條邊的範例電商（比 fx-shop 原本 6 節點 5 邊複雜，才看得出排版的差別）；fx-shop 用 `make-fixture.sh shop-clean` 重建
- 2026-12-28 diagram-design 的授權仍是 MIT（commit `987b526`）
- 2026-12-28 lint 比規格多了三個代碼：`E-STRUCTURE`（元素沒有恰好一個 `rect`、整張圖沒有 `class="node"`）、`E-XML`（不是合法的 SVG）、
  `E-EDGE-END`（端點沒接到任何框）。沒有它們，結構寫錯或線停在半路的圖會印 `OK 0 個問題`。`E-OUTSIDE` 也擴大到群組、標籤與線
- 2026-12-28 使用者看過 VS Code 預覽：SVG 正常顯示，畫法定案；階段 4 決定要做。使用者的 Markdown 編輯器不會收合 `<details>`，mermaid 會直接出現在圖下方，GitHub 會收合
- 2026-12-29 一份 mermaid 可以對應兩張 SVG（節點太多時只拆 SVG，不拆 mermaid）；同一張 SVG 被兩份 md 引用、mermaid 又不同時，只能蓋其中一份的章，不處理
- 2026-12-29 14 號題跑兩次都通過（含一張跟 `example.svg` 無關的圖），兩次都有跑 lint，所以**不升級成 hook**。
  用 `claude -p --permission-mode acceptEdits` 加放行 `svg-diagram.sh` 跑，不是計畫寫的互動 session；`/docs-init --mvp` 也用這個方式，它在非互動環境把問題以文字列出，沒有驗到 `AskUserQuestion` 的選單畫面
- 未驗證：GitHub 與 GitLab 網頁的實際顯示、template-ci 的新 job 在 Ubuntu 上實跑（都要 push 之後才看得到）
