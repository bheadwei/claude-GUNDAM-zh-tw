---
name: doc-diagrams
description: Use when 使用者說「圖重疊」「線擠成一團」「這張圖畫清楚一點」「圖要放簡報／PDF／GitHub」，/docs-init 或 architect 寫完架構文件後使用者選了產 SVG 版，或 architect 回報「關係圖已改、對應 SVG 已過期」時。適用任何 md 裡的 mermaid graph／flowchart 關係圖（架構文件、ADR、設計提案、README）；sequenceDiagram 不適用。
---

# 文件的圖：mermaid 當正本，另附一張給人看的 SVG

mermaid 自動排版在節點一多時，線會擠成一束、穿過框。解法是**兩份並存**：

- **mermaid 是正本**：專案地圖從它讀分組與連線，不能刪、內容不改
- **SVG 是給人看的**：由你照 `rules.md` 逐框手寫，不用排版工具產生

適用 `graph`／`flowchart`。`sequenceDiagram` 是固定欄位排版，照舊只用 mermaid。

架構文件裡 `<!-- overview:generated:start -->`／`<!-- overview:generated:end -->` 之間的圖**不套雙軌寫法**：
那段由專案地圖重產，寫進去的圖片會被蓋掉。要給人看的是使用者自己寫的那張關係圖；沒有的話先問使用者要不要在標記外另開一節。

## 雙軌寫法（唯一來源）

SVG 放在 md 旁邊的 `diagrams/`，檔名 `<文件檔名>-<英文短名>.svg`
（`docs/architecture.md` 的容器圖 → `docs/diagrams/architecture-containers.svg`）。
圖片在上，原 mermaid 整塊收進 `<details>` 在下：

````markdown
![<圖名>](diagrams/<檔名>.svg)

<details>
<summary>mermaid 正本（專案地圖讀這段）</summary>

```mermaid
graph TD
    …原內容一字不改…
```

</details>
````

- `<summary>` 後與 `</details>` 前的空行不能省，省了 GitHub 不會渲染裡面的 mermaid
- mermaid 不要用 `---` 設定開頭（專案地圖會讀不到這張圖）；扣掉 `%%` 開頭的行，第一行必須是 `graph` 或 `flowchart`。要指定排版用 `%%{init: …}%%`
- 一份 mermaid 拆成兩張 SVG 時，兩張圖片連續放在同一個 `<details>` 上方
- 不要把圖片與 mermaid 分到兩個標題底下，也不要在中間插別的 mermaid

## 流程

1. **讀 mermaid**，列出群組、節點、邊。節點名看不懂或邊沒有標籤時，從同一份文件的表格與內文找；找不到就問使用者，不要編
2. **先排欄列格子，再算座標**：哪些排同一列、哪些要上下對齊、每條線走哪條空白。排法見 `rules.md`「版面」
3. **照 `rules.md` 手寫 SVG**，從 `example.svg` 的寫法改。節點多時可以在 scratchpad 寫一次性腳本算座標，腳本不進 repo，正本是 SVG 檔
4. **自查**，有問題就修 SVG 再跑，直到印出 `OK 0 個問題`：

   ```bash
   bash .claude/skills/doc-diagrams/scripts/svg-diagram.sh lint docs/diagrams/<檔名>.svg
   ```

   - 每行是 `<代碼> <元素 id> <說明>`。`E-TEXT-OVERFLOW` 的字寬是保守估算，寧可加寬框也不要忽略
   - exit 3（找不到 Python）→ 改用 `rules.md` 的「人工檢查清單」逐項過
   - 腳本不比對 mermaid：節點與邊有沒有漏畫，還是要對著 mermaid 數一遍
   - 有轉 PNG 的工具（`rsvg-convert`、headless Chromium）就再轉一張用 Read 看
5. **改 md** 成雙軌寫法，請使用者看圖
6. **蓋章**，記下這張 SVG 是照哪一版 mermaid 畫的（`/verify` 靠它提醒過期）。重畫後要再蓋一次：

   ```bash
   bash .claude/skills/doc-diagrams/scripts/svg-diagram.sh stamp docs/<文件>.md docs/diagrams/<檔名>.svg
   ```

   圖還沒跟上 mermaid 時不要蓋，那會把過期的圖標成一致

## 維護

- 改顯示名稱：只改 SVG 裡那一處文字，再檢查寬度放不放得下。mermaid 的節點 id 也改了，就連同 `node`、`edge`、`label` 的 id 一起改
- 加節點：格子有空位就放進去；沒有空位時約要重畫三分之一，**整張重排，不硬塞**
- 改了 mermaid 就要處理 SVG：同一次改完，或明講「SVG 已過期」並問使用者要不要重畫

## 出處

`rules.md` 是改寫，沒有整段複製。查證日期 2026-12-28。

| 上游 | 網址 | 授權 | 取用的部分 |
|---|---|---|---|
| diagram-design（Cathryn Lavery；commit `987b526`，2026-12-26） | https://github.com/cathrynlavery/diagram-design | MIT（Copyright (c) 2025 Cathryn Lavery） | 4px 格線、密度 4/10、強調色只用 1–2 處、線只走直角、線不穿過非端點的框、標籤要有底色 |

沒有取用它的 HTML 模板、CSS 與字型：`<img>` 顯示 SVG 時載入不了外部字型。
結構約定、中文字寬估算、雙軌寫法是本模板自己定的。

## 相關

- `rules.md` — 版面、SVG 技術、結構約定、人工檢查清單
- `example.svg` — 合格的完整範例
- `scripts/svg-diagram.sh` — `lint` 幾何檢查、`stamp`／`drift` 比對 mermaid 有沒有改過（只用 Python 標準庫）
- `.claude/skills/project-docs/SKILL.md` — 這份內容該寫進哪份文件
