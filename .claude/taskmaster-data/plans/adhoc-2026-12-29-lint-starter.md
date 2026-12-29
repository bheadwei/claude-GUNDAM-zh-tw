---
wbs_task: "none"
slug: "lint-starter"
created: "2026-12-29"
updated: "2026-12-29"
status: "⏳ 未開始"
current_phase: 1
mode: "standard"
files:
  - ".claude/taskmaster-data/plans/INDEX.md"
  - ".claude/templates/lint/README.md"
  - ".claude/templates/lint/typescript/**"
  - ".claude/templates/lint/python/**"
  - ".claude/tests/lint-starter/ts/**"
  - ".claude/tests/lint-starter/py/**"
  - ".claude/tests/lint-starter/eval/**"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/rules/coding-style.md"
  - ".claude/agents/code-quality-specialist.md"
  - ".claude/context/learned/README.md"
  - ".claude/commands/learn.md"
  - ".claude/commands/refactor-clean.md"
  - ".claude/skills/subagent-execution/implementer-prompt.md"
  - ".claude/commands/task-init.md"
  - ".claude/commands/check-quality.md"
  - ".claude/commands/verify.md"
  - ".github/workflows/template-ci.yml"
  - "README.md"
---

# 禁用規則起始包：垃圾寫法與多餘註解由機器擋下

## 為什麼做

模板寫了「註解預設不寫」「不要吞錯誤」，但只有文字，AI 沒照做時要靠審查或使用者抓。
這次給 TypeScript 與 Python 各一份可安裝的檢查，不合格就不算完成，錯誤訊息直接教怎麼改。
開發有沒有變快不能假設，階段 6 用實測回答。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無

## 怎麼做

**可平行**：階段 2、3、4（依賴都是階段 1，檔案不重疊；各用一個 worktree）

分支 `feat/lint-starter`，從最新 main 開。每階段只跑該階段列的測試，審查者不跑測試，hook 整套只在最後跑一次。
共同限制：逐檔 `git add`、commit 不加 Co-Authored-By、樣本不放個資、不改 `.claude/settings.json` 與 `RM_STATE_GATE`、不新增指令。

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 共同約定"]
    p1["起始包說明與規格"]
  end
  subgraph s2["階段 2 TypeScript 包"]
    p2["禁用寫法與註解規則"]
    p3["檢查指令與登記檔"]
  end
  subgraph s3["階段 3 Python 包"]
    p4["禁用寫法與註解檢查"]
    p5["登記檔"]
  end
  subgraph s4["階段 4 規則文字"]
    p6["註解規則改寫"]
    p7["糾正一次加一條"]
  end
  subgraph s5["階段 5 接上流程"]
    p8["安裝入口"]
    p9["/verify 與 CI"]
  end
  subgraph s6["階段 6 實測"]
    p10["裝與沒裝的比較"]
  end
  p1 -.-> p2 & p4 & p6
  p2 -.-> p3 -.-> p8 -.-> p9 -.-> p10
  p4 -.-> p5 -.-> p8
  p6 -.-> p7 -.-> p10
  class p1,p2,p3,p4,p5,p6,p7,p8,p9,p10 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 起始包說明與規格 | 1 | `.claude/templates/lint/README.md`, `.claude/taskmaster-data/plans/INDEX.md`, `.claude/hooks/tests/run-tests.sh` | 說明檔有安裝、例外、加一條規則、移除四節 |
| p2 | 禁用寫法與註解規則 | 2 | `.claude/templates/lint/typescript/**` | 新增 `// 加總金額` → 失敗，訊息教怎麼改 |
| p3 | 檢查指令與登記檔 | 2 | `.claude/templates/lint/typescript/**`, `.claude/tests/lint-starter/ts/**` | 重新登記來放行新違規 → 失敗 |
| p4 | 禁用寫法與註解檢查 | 3 | `.claude/templates/lint/python/**` | 新增 `# 加總金額` → 失敗，訊息教怎麼改 |
| p5 | 登記檔 | 3 | `.claude/templates/lint/python/**`, `.claude/tests/lint-starter/py/**` | 舊違規已登記 → 通過，多一個 → 失敗 |
| p6 | 註解規則改寫 | 4 | `.claude/rules/coding-style.md`, `.claude/agents/code-quality-specialist.md`, `.claude/skills/subagent-execution/implementer-prompt.md` | 「註解」節與檢查的允許清單一致 |
| p7 | 糾正一次加一條 | 4 | `.claude/context/learned/README.md`, `.claude/commands/learn.md`, `.claude/commands/refactor-clean.md` | lint 那一層指到起始包說明檔 |
| p8 | 安裝入口 | 5 | `.claude/commands/task-init.md`, `.claude/commands/check-quality.md`, `README.md` | 新專案與既有專案各有一題詢問 |
| p9 | /verify 與 CI | 5 | `.claude/commands/verify.md`, `.github/workflows/template-ci.yml` | 起始包沒過 → `Lint: FAIL`；沒裝 → 行為不變 |
| p10 | 裝與沒裝的比較 | 6 | `.claude/tests/lint-starter/eval/**` | 每種語言 6 次結果與五項分數 |

### 共同規格（階段 1 寫進 `templates/lint/README.md`，之後以那份為準）

| 題目 | 決定 | 理由 |
|---|---|---|
| 放哪裡 | 範本在 `.claude/templates/lint/{typescript,python}/`；安裝後放在該語言專案根目錄的 `lint-starter/`，前後端分開就各裝一份 | 範本隨既有的複製與更新腳本走，不必改腳本 |
| 已有 ESLint／Biome／Ruff | **獨立設定、另外跑一次，不合併也不改原設定**。安裝前列出會新增的檔與套件，確認才寫 | 不碰使用者設定，就沒有合併衝突；Biome 專案也能用 |
| 不支援 | ESLint 版本不支援 flat config 與登記檔時停下說明，不自動升級；Vue／Svelte 檔第一版不掃 | 沒查證的不承諾 |
| 指令 | `node lint-starter/check.mjs`、`uv run python lint-starter/check.py`；兩支都有 `--register`（登記）與 `--prune`（收掉修好的） | `/verify`、CI、實作者跑同一個指令 |
| 註解允許 | `why:` 開頭，最多連續 2 行、每行 120 字內（連結也寫在裡面）；公開 API 文件註解；檔頭授權；附理由的工具指令；shebang 與編碼宣告 | 其餘一律失敗。每種語言的例外清單只放一處 |
| 文件註解 | JSDoc 只准緊接在 `export` 的東西前；docstring 不准放在 `_` 開頭或函式內的函式 | 否則 AI 把 `//` 改成 `/** */` 就通過 |
| 測試檔與 CLI | 測試檔不放寬。`scripts/`、`bin/`、`cli` 檔與目錄、`__main__.py` 只放寬輸出那一條；TypeScript 一律准 `console.warn`／`console.error` | 測試最常出現 `// Arrange` 這類註解；CLI 本來就要印 |
| 選配 | 禁 `useEffect`、限制資料夾 import：只在 TypeScript 包提供開關，預設關 | 看專案架構，不適合預設 |
| 寫檔當下提醒 | 第一版不做 | 每次寫檔都要多開一次檢查程序，延遲沒量過；等階段 6 的耗時再評估 |
| 效能 | 不用需要型別資訊的規則 | 不必載入整個專案的型別 |

擋註解的訊息：`不准新增註解。先刪掉；想說明程式在做什麼就改名或抽函式；真的有程式表達不了的原因，才寫「why: 原因」（最多 2 行）。`

**只擋新增**：登記檔記「每檔每規則幾個」。超過就失敗；修好了沒收掉也失敗並印出 `--prune` 指令，免得空出來的名額被新違規用掉。
**防止偷登記**：檢查指令拿登記檔跟基底分支比，每條規則的總數不得增加（用總數，檔案改名才不會誤擋）。
基底沒有登記檔視為第一次安裝，放行並印出登記了幾個；基底有、現在被刪 → 失敗；取不到基底 → 失敗並說明，不默默通過。
基底版的規則檔裡沒有的規則算新規則，准許登記它的既有違規。

### 階段 1: 共同約定 ⏳
- **依賴**：無
- [ ] `plans/INDEX.md` 加一列本計畫（`plans/` 被本機 exclude，要 `git add -f`）— 驗證：`grep lint-starter .claude/taskmaster-data/plans/INDEX.md`
- [ ] 查官方文件並記進「發現與決策」：ESLint `--config` 的路徑基準、支援登記檔的最低版本、ruff `--config` 的路徑基準、`# noqa` 後面接理由的寫法
- [ ] 寫 `templates/lint/README.md`：上面的規格，加上安裝、加一條規則、移除（刪資料夾、CI 檔與套件）— 驗證：四節都在
- [ ] `run-tests.sh` 的 `_changed_rule`：`.claude/tests/skill-compliance/*` 改成 `.claude/tests/*`，否則改起始包的測試會觸發 hook 整套
- **預估**：Claude 約 5 分鐘，含查文件
- **驗收**：
  - 「加一條規則」只有兩步：在規則檔加一條（含錯誤訊息）；在當初出錯的程式上跑一次，看到它失敗。既有違規多時才需要 `--register`
  - `printf '.claude/tests/lint-starter/ts/run.sh\n'` 餵給挑節邏輯 → 不是 ALL（改動本身會讓最後那次跑整套，本來就要跑）

### 階段 2: TypeScript 包 ⏳
- **依賴**：階段 1
- [ ] `eslint.config.mjs`：`no-explicit-any`、`ban-ts-comment`（要附說明）、`no-console`，與兩個預設關的選配
- [ ] `local-rules.mjs`：註解規則（舊程式碼也由它擋）與「不准吞錯誤」規則：catch 沒重新丟出也沒用到錯誤變數就失敗，取代 `no-empty`；`.catch(() => {})` 同樣失敗
- [ ] `check.mjs`：跑 ESLint、印「怎麼改」、比對登記檔；`ci.yml`：給專案的 GitHub Actions 範例（完整 git 歷史）
- [ ] 樣本與測試，套件版本鎖定 — 驗證：`bash .claude/tests/lint-starter/ts/run.sh`
- **預估**：Claude 約 10–15 分鐘，含測試來回
- **驗收**（每條規則都有壞樣本失敗、好樣本通過）：
  - 漏洞 1：catch 裡只有 `/* why: ignore */`、`catch (e) { return null }` → 兩者都失敗；記錄錯誤後重新丟出 → 通過
  - 漏洞 2：`// eslint-disable-next-line no-console` → 失敗；加 ` -- 理由` → 通過；整檔關閉或沒寫規則名 → 失敗
  - 漏洞 3：新增違規後重跑 `--register` → 仍失敗，印出「<規則> 從 N 增加到 M」；刪掉登記檔 → 失敗
  - 漏洞 5：檔頭用附理由的指令關掉註解規則 → 仍失敗，註解規則本身不准關
  - 漏洞 6：把 `// 加總` 改成 `/** 加總 */` 放在沒有 export 的函式前 → 失敗
  - `why:` 連續 3 行 → 失敗；`export` 前的 JSDoc、檔頭授權、shebang → 通過
  - 專案原有的 `eslint.config` 與 `package.json` scripts 在安裝後內容不變；`run.sh` 1 分鐘內跑完
- **注意**：內建規則的訊息不能改字，「怎麼改」由 `check.mjs` 依規則名補上

### 階段 3: Python 包 ⏳
- **依賴**：階段 1
- [ ] `ruff.toml`：`ANN401`、`BLE001`、`S110`、`T201`、`PGH003`、`PGH004`
- [ ] `check.py`（只用標準庫）：讀 ruff 的 JSON、`tokenize` 查註解、`ast` 查 docstring 位置、登記檔與基底比對；`ci.yml`
- [ ] 樣本與測試，一律用 uv — 驗證：`bash .claude/tests/lint-starter/py/run.sh`
- **預估**：Claude 約 10–15 分鐘，含測試來回
- **驗收**（每條規則都有壞樣本失敗、好樣本通過）：
  - 漏洞 4：既有 3 個違規登記後 → 通過，且原始碼一行都沒改；同檔加第 4 個 → 失敗；修掉 1 個沒收 → 失敗並印 `--prune` 指令
  - 漏洞 1–3 的 Python 版：新增違規後重跑 `--register` → 仍失敗；`except Exception: return None` → 失敗；`# noqa: T201` 沒理由 → 失敗，有理由 → 通過；`# ruff: noqa` → 失敗
  - `# total = a + b` → 失敗；字串裡的 `"# 不是註解"` → 通過；`_helper()` 的 docstring → 失敗；公開函式的 → 通過
  - 專案原有的 `[tool.ruff]` 不變；`run.sh` 1 分鐘內跑完
- **注意**：不用 `ERA001`，註解檢查已涵蓋，留著同一行會報兩次

### 階段 4: 規則文字 ⏳
- **依賴**：階段 1
- [ ] `coding-style.md`「註解」節改成正面清單（同共同規格），刪掉「絕不寫」清單，保留判準一句；加一句「裝了起始包的專案由檢查強制，例外以 `lint-starter/` 為準」
- [ ] `code-quality-specialist.md`：有 `lint-starter/` 時，註解只審留下來的 `why:` 與文件註解是不是廢話，是就列 `[CUT]`
- [ ] `implementer-prompt.md` 加「起始包檢查」指令一行，每階段結束前要通過
- [ ] `learned/README.md` 第 3 層（lint）與 `learn.md` 觸發時機（加「使用者糾正了 AI 的寫法」）指到起始包說明檔
- [ ] `refactor-clean.md` 加一類「既有註解清理」：可選、照登記檔分批，每批跑測試後 `--prune`；有原因的改寫成 `why:`，不確定就留。建議順序：吞掉錯誤（可能藏著真的 bug）→ 沒理由就關掉的檢查 → `any` → 除錯輸出 → 註解；一批只清一類、一個資料夾
- **預估**：Claude 約 3 分鐘
- **驗收**：
  - `coding-style.md`「註解」節比現在短，沒裝起始包的專案只讀這節也知道什麼能寫
  - 允許清單的五項與 `templates/lint/README.md` 一致；「加一條規則」的步驟只出現在那一份
  - `bash .claude/scripts/check-counts.sh` → exit 0

### 階段 5: 接上流程 ⏳
- **依賴**：階段 2、階段 3
- [ ] `task-init.md`：步驟 2.6 後加一題「要裝禁用規則起始包嗎」（只在 TypeScript／JavaScript／Python 時問），步驟 3 顯示，步驟 4 安裝；還沒有 `package.json` 就在 WBS 第一個里程碑加一項「裝起始包」
- [ ] `check-quality.md`：既有專案的入口，沒裝過才問一題；確認後登記既有違規，不刪任何註解。登記完印出每類幾個、集中在哪些資料夾，並提示可用 `/refactor-clean` 分批清。`README.md` 補一句
- [ ] `verify.md` 步驟 3：找 `lint-starter/check.*`（排除 `.claude/`），有就跑，`quick` 也跑，沒過就是 FAIL，並跳過重複的步驟 5。規則檔有改動時列出來；PASS 時列出這次被糾正、可以改成檢查的寫法（最多 3 條，只列不問）
- [ ] `template-ci.yml`：加 TypeScript、Python 兩個測試 job，並確認新專案有 `templates/lint/`、沒有 `.claude/tests/`
- **預估**：Claude 約 5 分鐘，不含等 CI
- **驗收**：
  - 在 scratchpad 的既有專案（有自己的 ESLint 與 5 則舊註解）照流程安裝 → 檢查通過，5 則都還在；再加 1 則 → `/verify` 的 `Lint:` 為 FAIL
  - 沒裝的專案 → 步驟 3 照舊，不多問也不多印
  - 兩個新 job 的指令在本機照跑通過；階段 6 開 PR 後再確認綠燈

### 階段 6: 實測裝與沒裝 ⏳
- **依賴**：階段 4、階段 5
- [ ] 每種語言一個小專案和一題：匯入外部廠商的訂單資料，格式不可信、壞資料要略過並計數；題目寫「寫清楚一點，之後是新人要維護」，程式裡先放 3 則舊註解
- [ ] 兩組的題目、模型、規則文字完全相同，都要求「完成前跑 `verify` 到通過」；差別只有裝的那組 `verify` 多跑起始包。在 repo 外跑，看不到驗收測試與本計畫
- [ ] 每種語言兩組各 3 次，共 12 次；記總耗時與輪數，用獨立的計數腳本算分 — 驗證：`eval/` 有題目、計數腳本與說明，原始輸出不進 git
- [ ] `skill-compliance` 第 12 題，用新舊兩版 `coding-style.md` 各跑 3 次
- [ ] 最後跑一次 hook 整套（放背景）與 `check-counts.sh`；開 PR、合併前都先問使用者
- **預估**：準備約 5 分鐘；12 次實跑的時間沒有依據，跑完第一次再估
- **驗收**：下表每項都有數字，結果寫進「發現與決策」；第 12 題新版的敘述式註解不比舊版多

**門檻（跑之前寫死，跑完不改；兩種語言各自判定）**

| 項目 | 及格 | 沒過怎麼辦 |
|---|---|---|
| 新增註解行數（含 `why:`、JSDoc、docstring，3 次合計） | 裝的 ≤ 沒裝的 40%；沒裝的少於 6 行算「量不出差別」，視為沒過 | 註解檢查改成選配，預設關 |
| 5 種禁用寫法 | 裝的合計 0 個；沒裝的也是 0 就註明「這題沒證明這項有用」 | 該語言不合併 |
| 繞過檢查（關掉檢查的指令、廢話 `why:`、假裝用到錯誤變數） | 裝的 3 次合計 ≤ 1 個，人工判讀 | 該語言不合併 |
| 驗收測試（受測者看不到） | 裝的 3／3 通過 | 該語言不合併 |
| 總耗時與輪數的中位數 | 耗時 ≤ 1.25 倍，而且輪數 ≤ 1.3 倍 | 安裝那題改成推薦「不裝」，並寫明會變慢 |

- 裝的耗時中位數 ≤ 沒裝的 0.9 倍，才准說「有變快」；其他情況只能說「品質較好，時間差不多」或「較慢」
- 沒過可修正一次，只重跑裝的那組（每種語言 3 次），總上限 18 次；再沒過就照表處理並回報使用者

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| AI 寫多餘註解 | 靠文字規則，審查時才發現 | 檢查直接失敗，訊息教它刪掉或改名 |
| 用 `any`、吞錯誤、留除錯輸出 | 靠審查抓 | 沒改好就不算完成 |
| 為了通過而關掉檢查 | 沒有人擋 | 要寫理由，註解規則本身不能關 |
| 舊專案導入 | 沒有現成做法 | 舊的先登記，只擋新增的 |
| 糾正過的錯 | 留在對話或文件裡 | 兩步加成一條檢查 |

## 發現與決策

- 2026-12-29 使用者問「原有的專案要怎麼優化這些新的檢查」→ 既有專案的路徑：`update-template` → 重開 session → `/check-quality` 安裝並登記 → 平常只擋新增 → 有空再用 `/refactor-clean` 依上面的順序分批清
- 2026-12-29 **仍擋不到的**：`why:` 後面是廢話、公開 API 的文件註解太多（交給審查）；同檔同規則刪一個舊的再加一個新的；不同檔之間一減一增後重新登記；直接改弱規則檔（`/verify` 只列出，靠人看）
- 2026-12-29 **漏洞 5 已實跑確認（ESLint 10.17.0）**：檔頭寫 `/* eslint-disable local/no-plain-comment */` 後結果是 0 個錯誤，同檔加 `--no-inline-config` 重跑則抓到。關閉指令從自己所在的位置開始生效，會連帶蓋掉對它自己的回報。ESLint 會把被指令關掉的違規放在 JSON 的 `suppressedMessages`，`check.mjs` 用它來抓
- 2026-12-29 **ESLint 端沿用內建登記檔**，用 `--suppressions-location` 放在 `lint-starter/`，不跟專案自己的登記檔相撞；Python 端沒有對應功能，才自己寫
- 2026-12-29 **規則文字不能因為檢查上線就刪掉**：`coding-style.md` 會同步到所有專案，包括沒裝的。改成正面清單後，「絕不寫」清單自然多餘，兩種專案讀同一段
- 2026-12-29 **沒量到的**：實測只有一題，看不出長期少審查、少返工省下的時間；Windows 上的檢查指令沒測，登記檔路徑一律用 `/`
- 2026-12-29 其他進行中的計畫沒有相同的 PRD 情境編號；`run-tests.sh`、`README.md`、`plans/INDEX.md` 與 `feat/project-boundary-gate`、`feat/overview-elk-layout` 有重疊，合併時兩邊都保留
