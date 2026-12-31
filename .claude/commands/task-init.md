---
description: 專案初始化，建立 WBS 任務清單、分析複雜度、選擇開發模式。
---

# 專案初始化

## 功能

分析專案需求，建立工作分解結構 (WBS)，配置開發策略。

## 初始化流程

### 互動原則（CRITICAL）

**必須遵守 `.claude/rules/interactive-qa.md`**：

- 使用 `AskUserQuestion` 工具，一次一題逐題詢問
- **在記憶中收集所有問答**，全部結束後再**一次性**用 `Write` 寫入 `.claude/qa-history/YYYY-MM-DD-HHMMSS-task-init.md`
- 若 `.claude/qa-history/` 不存在則先建立
- 問題順序：先基礎資訊 → 再需求澄清 → 最後確認設定
- 依使用者答案動態調整後續問題內容

### 步驟 0: 開發情境選擇（關鍵分流）

**最先問這一題**，決定後續流程深度。用 `AskUserQuestion`：

**題目：** 這是什麼類型的開發？

| 選項 | 說明 |
|------|------|
| **demo** | 快速驗證想法、個人實驗、< 1 天完成。產 brief + WBS，文件最少 |
| **mvp (Recommended)** | 內部工具、小型產品、< 1 週。產 brief、PRD、架構文件 + WBS，文件先行避免發散 |
| **full** | 正式產品、跨團隊協作、> 1 週。同 mvp，再依專案特性加威脅模型、runbook |

**所有模式都會產出 brief 與 WBS**，差別在先產哪幾份文件（見 `/docs-init` 的模式表）。這題答案影響：
- 步驟 2 需求澄清的題數（demo 精簡、mvp/full 完整）
- 步驟 4 自動執行階段是否先跑 `/docs-init`
- 最終 WBS 的拆解顆粒度

### 步驟 1: 基礎資訊收集（逐題詢問）

依序用 `AskUserQuestion` 問以下題目，**每次呼叫只問 1 題**：

1. **專案名稱** — 預設選項：沿用目錄名稱 / 自訂
2. **專案簡述** — 一句話描述用途（通常用 Other 自填）
3. **主要語言** — 選項：Python / TypeScript / Go / Java（依專案線索排序，最可能的放第一個並標 Recommended）
4. **GitHub 設定** — 選項：新建 repo / 連接現有 / 跳過

### 步驟 2: 需求澄清（依情境調整深度）

同樣用 `AskUserQuestion` 逐題問，依步驟 1 答案調整問題內容。**題數依步驟 0 的情境選擇**：

**demo 模式**（只問必要的，產 brief 用）：
1. **核心問題** — 解決什麼問題？
2. **核心功能** — 最重要的 3 個功能？
3. **成功標準** — 用什麼判斷做出來了？（量化優先）

**mvp / full 模式**（完整 5 題）：
1. **核心問題** — 解決什麼問題？
2. **核心功能** — 最重要的 3-5 個功能？（可 multiSelect 或 Other 自填）
3. **技術約束** — 偏好框架 / 部署環境 / 特殊限制
4. **規模需求** — 預期用戶量與效能目標
5. **時程資源** — 時間線與資源限制

### 步驟 2.5: UI 風格選擇（條件式）

**觸發條件：** 若步驟 1 或步驟 2 答案中偵測到下列前端關鍵字之一，則執行本步驟，否則跳過：

- 語言：TypeScript / JavaScript
- 框架關鍵字：React, Vue, Next, Nuxt, Svelte, Angular, Remix, Astro
- 類型關鍵字：前端, Web App, 網站, 網頁, UI, 介面, 儀表板, Dashboard, Landing Page, HTML, CSS, Tailwind, mobile app

**執行：**

1. 用 `AskUserQuestion` 問一題快速分流：

   **題目：** 偵測到前端需求，要設定 UI 風格嗎？

   | 選項 | 說明 |
   |------|------|
   | **快速選 (Recommended)** | 從 5 個熱門風格快速挑（apple/linear/stripe/notion/claude） |
   | **完整流程** | 進入 `/ui-style` 完整互動（含分類/混搭） |
   | **稍後設定** | 跳過，之後用 `/ui-style` 自行設定 |

2. 依答案分流：

   **快速選：** 再問一題從 5 個選項挑，寫入 `ui-style.json`（mode: single）
   
   **完整流程：** 直接呼叫 `/ui-style` 指令完整流程
   
   **稍後設定：** 不建立 `ui-style.json`，前端任務將使用 `ui-style-compliance` skill 的 fallback 預設風格

### 步驟 2.6: Package Manager 選擇（條件式）

**觸發條件：** 若步驟 1 主要語言為 TypeScript / JavaScript，或步驟 2 / 2.5 偵測到前端關鍵字（同步驟 2.5 的清單），則執行本步驟，否則跳過。

**執行：**

1. 用 `AskUserQuestion` 問一題快速分流：

   **題目：** 這個專案要用哪個 Node.js package manager？

   | 選項 | 說明 |
   |------|------|
   | **bun (Recommended)** | 最快安裝/執行、內建 TS 與 test runner、ESM-first |
   | **pnpm** | 硬連結節省磁碟、嚴格依賴隔離、monorepo 友善 |
   | **npm** | 官方內建、相容性最高、CI 平台預設 |
   | **稍後設定** | 跳過，之後用 `/pm-choose` 自行設定 |

2. 依答案分流：

   **bun / pnpm / npm：** 直接呼叫 `/pm-choose` 完成完整流程（含 lock 檔偵測與衝突處理），或簡化為直接 Write `package-manager.json`（若無 lock 檔衝突）
   
   **稍後設定：** 不建立 `package-manager.json`，第一次需要跑 Node 指令時會由 `node-package-manager` skill 自動觸發 `/pm-choose`

### 步驟 2.6b: 程式檢查與 CI（條件式）

**觸發條件：** 主要語言是 Python 或 TypeScript，或前後端含其中之一；否則跳過。
裝什麼、怎麼裝的唯一來源是 `.claude/templates/lint/README.md`，問之前先讀它的「安裝」。

用 `AskUserQuestion` 依序問（**這兩題跟步驟 1 的「GitHub 設定」無關，選「跳過」也要問**）：

1. **要裝程式檢查嗎？**（基本 lint＋擋不必要的註解）— 選項：安裝 (Recommended) ／ 不要。
   已有 lint 設定 → 題目寫明「只加註解檢查，不動原設定」
2. **要替這個專案寫一份 CI 嗎？**（每次推送自動跑同一組檢查）— 選項：GitHub ／ GitLab ／ 不要。
   依 README「專案的 CI」判斷平台，判得出來的放第一個標 Recommended。
   已有 CI、或第 1 題選「不要」→ 不問

兩題都「不要」→ 不新增任何檔案。

### 步驟 2.7: 需求收斂與回述（**不可略過**）

步驟 2 收集了需求，但**收集不等於理解對了**。這一步的存在理由很具體：
文件從這些答案產出、WBS 又從文件反推，所以**步驟 2 的任何誤解都會被放大兩次**。
在寫任何文件之前先把理解攤開來讓使用者改，成本最低。

#### 2.7a 補問兩題（步驟 2 沒問但一定要有）

用 `AskUserQuestion` 逐題問：

1. **明確不做什麼** — 這個版本**刻意不包含**什麼？
   - 說明裡寫「直接輸入即可，或選以下常見的排除項」
   - 常見選項：使用者權限分級 ／ 多語言 ／ 離線支援 ／ 第三方整合
   - **這題是防範圍蔓延最有效的一題。** 沒有 non-goals 的 PRD 沒辦法說「這不在範圍內」

2. **最大的未知或風險** — 你自己最不確定、或最可能出事的是哪一塊？
   - 常見選項：某個外部 API 的行為 ／ 資料量與效能 ／ 需求還會變 ／ 沒做過這種整合
   - 答案直接進 WBS 的「風險與阻塞」段，不必二次收集

**mvp / full 額外一題**（demo 跳過）：

3. **替代方案** — 若步驟 2 的技術約束提到了具體選型（框架／資料庫／服務），
   問「有考慮過別的嗎？為什麼不選？」。有答案就記進 brief 的「已否決的方案」，
   並提示之後可用 `/adr` 正式記錄。**沒答案就跳過，不要硬問。**

#### 2.7b 寫出 `docs/00_brief.md`

把步驟 1、2、2.7a 的答案整理成一份簡短的 brief（**不是 PRD**，是 PRD 的輸入）。
骨架的唯一來源是 `.claude/skills/project-docs/templates/project-brief-and-prd.md` 的**上半**——先讀它再寫，勿在此重述。

- 步驟 2 沒問到的段寫「未釐清」，不要編
- demo 模式的「成功標準」放進「成功長什麼樣」
- 使用者說「還不確定」的事誠實留在「仍未釐清」，不要為了讓文件好看而自己填答案

#### 2.7c 逐段回述並確認

**把 brief 的內容逐段唸回給使用者**，然後用 `AskUserQuestion` 問一題：

```
以上是我理解的需求。哪裡要修正？
  [Recommended] 都正確，繼續
  要修正某一段（直接說哪一段、怎麼改）
  重來一遍需求澄清
```

- 選「要修正」→ 改 brief 對應段落，**再回述一次**該段，確認後才往下
- 選「重來」→ 回步驟 2

> **為什麼一定要回述**：使用者答「核心功能是報表匯出」時，你可能理解成
> 「一個匯出按鈕」，他想的是「排程寄送 + 多格式 + 權限控管」。
> 這個落差在 PRD 寫完後才發現，代價是整份 WBS 重來。

### 步驟 3: 確認設定

```
開發情境：[demo/mvp/full]  ← 決定文件深度
專案結構：[簡易/標準/AI-ML]
建議密度：[high/medium/low]
複雜度：[依分析結果]
UI 風格：[primary 或 未設定（使用 fallback）]
Package Manager：[bun/pnpm/npm 或 未設定（首次 Node 指令時詢問）]
程式檢查：[基本 lint＋註解檢查／只加註解檢查／不裝]，CI：[GitHub／GitLab／不寫／已有，不動]
文件產出：[demo：docs/00_brief.md ／ mvp、full：再加 docs/prd.md、docs/architecture.md]
需求 brief：docs/00_brief.md（步驟 2.7 已確認）

確認？(y/N)
```

### 步驟 4: 自動執行

**執行順序關鍵**：先產文件，WBS 從文件反推。

1. **建立專案結構** — 參考 `.claude/templates/project-structures.md`，依步驟 3 選擇的類型套用
2. **生成 CLAUDE.md** — 參考 `.claude/templates/CLAUDE-md.template.md`，**只填入專案獨有資訊**（不重複 rules 內容）
3. **產出規格文件** — 依步驟 0 選擇的情境呼叫 `/docs-init`：
   - `demo` → `/docs-init --demo`（brief 已在步驟 2.7 產好，不再多產）
   - `mvp` → `/docs-init --mvp`（產 `docs/prd.md`、`docs/architecture.md`）
   - `full` → `/docs-init --full`（同 mvp，再依專案特性加威脅模型、runbook）
   - **以 `docs/00_brief.md` 為輸入**（步驟 2.7 產出且已逐段確認），docs-init 不重複問相同問題
4. **建立 WBS 任務清單** — **以步驟 3 的文件為依據**拆解任務，避免從空想拆 WBS 造成發散
5. **Python 專案環境初始化**（若主要語言為 Python）：
   - 使用 `uv init` 建立 `pyproject.toml`
   - 使用 `uv venv --python 3.12` 建立 `.venv` 虛擬環境
   - 使用 `uv add` 安裝基礎依賴
   - 產出 `requirements.txt`：`uv pip compile pyproject.toml -o requirements.txt`
   - **禁止使用 pip / poetry**
6. 初始化 Git + GitHub（如選擇）
7. **安裝程式檢查與 CI**（步驟 2.6b 有選才做）— 照 `.claude/templates/lint/README.md`「安裝」。
   - 某個語言根目錄還沒有 `pyproject.toml`／`package.json` → 那個語言先不裝，步驟 5 寫 WBS 時在第一個里程碑、
     緊接建骨架的任務之後加一項「裝程式檢查與 CI（照 `.claude/templates/lint/README.md`）」
   - 裝完在本機把每條指令跑一次，都通過才算裝好；寫進 CI 的只能是跑得過的指令
   - 有寫 CI → 印出該平台「紅燈要擋合併」的設定方式（README「專案的 CI」），那要使用者自己到網頁開
8. 配置 Agent 協調策略

### 步驟 5: 持久化 WBS（關鍵步驟）

**必須** 將 WBS 寫入檔案以跨 session 保存：

1. 建立目錄 `.claude/taskmaster-data/`（若不存在）
2. 將完整 WBS 寫入 `.claude/taskmaster-data/wbs.md`。
   **格式的唯一來源是 `.claude/templates/wbs.template.md`——先讀它再寫，勿在此重述。**
   建立時要做到的三件事：
   - 任務**依里程碑分節**（demo 也至少一個 `M1`），連結欄一律 `—`；負責欄填 `—`（使用者指名時才填人名）
   - **模組欄**取 `docs/architecture.md` 自動段（第 4 節，兩個 `overview:generated` 標記之間）模組表的 `id`：任務要動的程式落在哪一列的 `路徑`，就填那一列的 `id`。新專案還沒有程式碼、自動段是空的 → 一律 `—`，等有程式碼後由專案地圖的任務推斷與 `/task-status` 補上。舊專案沒有自動段、但有手寫的 5.5 模組表 → 照舊讀 5.5；兩者都沒有（含 demo）→ `—`。填法見範本第 2 節「模組」列
   - 依範本第 3 節算好「現況」區與檔頭的「總進度」
   - 已自動完成的任務（專案初始化、需求分析）標 `✅ <今天 MM-DD>`，不要在格子裡寫「自動完成」這類說明

3. 同時建立 `.claude/taskmaster-data/project.json`：

```json
{
  "name": "[專案名稱]",
  "created": "YYYY-MM-DD",
  "mode": "[demo/mvp/full]",
  "language": "[主要語言]",
  "wbsFile": ".claude/taskmaster-data/wbs.md",
  "docs": {
    "location": "docs/",
    "set": ["00_brief.md", "prd.md", "architecture.md"]
  }
}
```

`docs` 欄沿用 `/docs-init` 步驟 7 已寫入的值（`set` 是實際產出的檔），不要覆蓋成別的清單。

## 使用方式

```
/task-init                  # 互動式初始化
/task-init my-project       # 指定專案名稱
```

## 初始化完成後

```
專案初始化成功！
WBS 已儲存至 .claude/taskmaster-data/wbs.md

下一步:
  /task-next    取得第一個任務
  /plan         規劃實作步驟
  /task-status  查看 WBS 狀態
```
