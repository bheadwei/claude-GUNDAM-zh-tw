---
wbs_task: "none"
slug: "lint-starter"
created: "2026-12-29"
updated: "2026-12-31"
status: "✅ 完成"
archived: "2026-12-31"
current_phase: 5
mode: "standard"
files:
  - ".claude/templates/lint/**"
  - ".claude/tests/lint-starter/**"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/skills/python-patterns/SKILL.md"
  - ".claude/commands/verify.md"
  - ".claude/commands/learn.md"
  - ".claude/commands/refactor-clean.md"
  - ".claude/commands/task-init.md"
  - ".claude/commands/check-quality.md"
  - ".claude/context/learned/README.md"
  - ".claude/rules/coding-style.md"
  - ".claude/agents/code-quality-specialist.md"
  - ".claude/skills/subagent-execution/implementer-prompt.md"
  - ".github/workflows/template-ci.yml"
  - "README.md"
---

# 專案檢查：基本 lint、擋不必要的註解、專案自己的 CI

## 為什麼做

模板寫了「註解預設不寫」「不要吞錯誤」，但只有文字，AI 沒照做時要靠審查或使用者抓；`/verify` 遇到 lint 錯誤也只是「報告」。
這次在專案啟動時依語言裝一份基本檢查，錯了就過不了 `/verify` 與 CI，之後每踩一次坑加一條。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無

## 怎麼做

**可平行**：階段 2、3、4（依賴都是階段 1，檔案不重疊；各用一個 worktree，階段 1 要先 commit 才開）

分支 `feat/project-lint-ci`。每階段只跑該階段列的測試，審查者不跑測試；hook 整套只在本輪最後一個合併後跑一次。
共同限制：逐檔 `git add`、commit 不加 Co-Authored-By、樣本不放個資、不新增 slash 指令。
不碰 `.claude/hooks/**`（`tests/run-tests.sh` 一處除外）、`.claude/settings.json`、`.claude/commands/pr.md`。

**跟 `adhoc-2026-12-30-pr-gate-update-notice`（下稱那份）的順序**，以那份的「合併順序」節為準：

1. 兩份的階段 1 都改 `run-tests.sh` → 先後做，都 commit 後才開 worktree
2. 本計畫的階段 2、3、4 與那份的階段 2、3 檔案不重疊，可以一起平行；同時最多 4 條線
3. 先合那份的兩條線，再合本計畫的，一次一個；接著做本計畫階段 5，最後做那份的階段 4，hook 整套兩份共用那一次

| 兩份都動的檔 | 本計畫只動哪裡 |
|---|---|
| `.claude/hooks/tests/run-tests.sh` | `_changed_rule` 一行、選節測試既有案例的輸入一行；不增加案例數 |
| `README.md` | 「開發流程」加一段；那份只改案例數 |

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 共同約定"]
    p1["檢查包說明與規格"]
  end
  subgraph s2["階段 2 Python"]
    p2["基本 lint 與 CI 範本"]
    p3["註解檢查"]
  end
  subgraph s3["階段 3 TypeScript"]
    p4["基本 lint 與 CI 範本"]
    p5["註解檢查"]
  end
  subgraph s4["階段 4 流程與規則文字"]
    p6["/verify 判定"]
    p7["踩坑加一條"]
    p8["註解規則改寫"]
  end
  subgraph s5["階段 5 安裝入口"]
    p9["新專案安裝"]
    p10["既有專案安裝"]
  end
  p1 -.-> p2 & p4 & p6
  p2 -.-> p3 -.-> p9
  p4 -.-> p5 -.-> p9
  p6 -.-> p7 -.-> p8 -.-> p9
  p9 -.-> p10
  class p1,p2,p3,p4,p5,p6,p7,p8,p9,p10 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 檢查包說明與規格 | 1 | `.claude/templates/lint/README.md`, `.claude/hooks/tests/run-tests.sh` | 說明檔有安裝、加一條規則、註解放行、移除四節 |
| p2 | 基本 lint 與 CI 範本（Python） | 2 | `.claude/templates/lint/python/**`, `.claude/skills/python-patterns/SKILL.md` | FastAPI 的 `Depends()` 預設值 → 通過；`except Exception: pass` → 失敗 |
| p3 | 註解檢查（Python） | 2 | `.claude/templates/lint/python/**`, `.claude/tests/lint-starter/py/**` | 新增 `# 加總金額` → 失敗；`# why: 0.7 = 供應商建議門檻` → 通過 |
| p4 | 基本 lint 與 CI 範本（TypeScript） | 3 | `.claude/templates/lint/typescript/**` | 沒有 `await` 的 Promise → 失敗 |
| p5 | 註解檢查（TypeScript） | 3 | `.claude/templates/lint/typescript/**`, `.claude/tests/lint-starter/ts/**` | 檔頭用 `eslint-disable` 想關掉註解檢查 → 仍失敗 |
| p6 | /verify 判定 | 4 | `.claude/commands/verify.md`, `.claude/skills/subagent-execution/implementer-prompt.md` | lint 指令結束碼不是 0 → `VERIFICATION: FAIL` |
| p7 | 踩坑加一條 | 4 | `.claude/context/learned/README.md`, `.claude/commands/learn.md` | 「重複的錯改成檢查」有五條新規定 |
| p8 | 註解規則改寫 | 4 | `.claude/rules/coding-style.md`, `.claude/agents/code-quality-specialist.md`, `.claude/commands/refactor-clean.md` | 「註解」節與檢查的放行清單一致 |
| p9 | 新專案安裝 | 5 | `.claude/commands/task-init.md`, `README.md`, `.github/workflows/template-ci.yml` | 新專案最多多問兩題：檢查、CI |
| p10 | 既有專案安裝 | 5 | `.claude/commands/check-quality.md` | 已有 ruff 與 CI 的專案裝完，原設定與 CI 檔一個字都沒變 |

### 兩層檢查的關係

| | 基本 lint | 註解檢查 |
|---|---|---|
| 是什麼 | 專案的正式 lint 設定，踩坑加的規則也加在這裡 | 獨立的小檢查，放在語言根目錄的 `lint-starter/` |
| 已有 lint 設定的專案 | 不裝、不改 | 可以裝，不碰原設定 |
| 能不能用行內註解關掉 | 可以，但要寫規則名與理由 | 不行 |
| 舊違規 | 基本款只裝在沒有 lint 的專案 | 登記舊的，只擋新增 |

- **不合成一份**：ruff 不能加自訂規則，註解檢查在 Python 一定要另一支程式；合進正式設定就得改既有專案的設定，也擋不住 `eslint-disable`
- **使用者只答一題**：兩層一起裝，`/task-init` 問「要裝程式檢查嗎（基本 lint＋擋不必要的註解）」。CI 是另一題
- **舊計畫的禁用寫法**（`any`、吞錯誤、除錯輸出）併進基本 lint，現成規則就有，不自己寫

### 共同規格（階段 1 寫進 `templates/lint/README.md`，之後以那份為準）

| 題目 | 決定 | 理由 |
|---|---|---|
| 放哪裡 | 範本在 `.claude/templates/lint/{python,typescript}/`。前後端分開就各裝一份 | `gd` 的 `scope_rules` 已含整個 `.claude/templates`，不必改 `gd` |
| Python 基本款 | `ruff.toml`：`select = ["E","F","B","I","UP"]` 加 `BLE001`、`S110`、`T201`、`ANN401`、`PGH003`、`PGH004`；`ignore = ["E501"]` | 後六條對應吞錯誤、`print`、`Any`、沒寫規則名的關閉 |
| TypeScript 基本款 | ESLint＋typescript-eslint `recommendedTypeChecked`（`projectService: true`）加 `no-console`（准 `warn`、`error`）；設定檔這類 `.js` 檔關掉型別規則 | 沒 `await` 的 Promise 要有型別資訊才抓得到。第一版不裝純 JavaScript、不掃 Vue／Svelte |
| 框架調整 | FastAPI：把 `Depends`、`Query` 等列入 `extend-immutable-calls`。CLI 專案與 `scripts/`、`bin/`、`cli`、`__main__.py`：放寬輸出那一條 | 不加的話 `B` 組可能誤擋 `Depends()` 預設值 |
| 掃描範圍 | 兩種基本款都排除 `.claude/` 與 `lint-starter/`；`lint-starter/` 內的程式檔首行關掉 lint | 模板自己帶了 `.py`、`.mjs`，不排除會在使用者專案報錯；專案自己的 linter 也不該掃到它 |
| 已有設定 | `ruff.toml`、`.ruff.toml`、`[tool.ruff]`、`eslint.config.*`、`.eslintrc*`、`eslintConfig`、`biome.json*` 任一存在就不裝基本款；有 `.github/workflows/*.yml`（或 `.yaml`）或 `.gitlab-ci.yml` 就算已有 CI，不問 CI | `ruff.toml` 會蓋過 `pyproject.toml` 的設定 |
| 骨架工具剛產生的設定 | 只限本次新專案（Next、Vite 會自帶 ESLint 設定）：把缺的規則加進去，不取代 | 不加的話新的前端專案永遠裝不到基本款 |
| 指令 | Python：`uv run ruff check .`、`uv run python lint-starter/check.py`；TypeScript：`package.json` 的 `lint` 依序跑 `eslint .` 與 `node lint-starter/check.mjs` | 本機、`/verify`、CI 都跑這一組 |
| 專案的 CI | 內容是安裝、lint、型別、測試，合併請求與推到預設分支時跑。只寫進本機跑得過的指令；還沒有測試就先不寫，並在 WBS 加「CI 補上測試」 | 之後由專案維護；GUNDAM 的 `template-ci.yml` 不複製 |
| CI 平台 | `origin` 是 `github.com` → GitHub；主機名含 `gitlab` → GitLab；其他（IP、公司網域、沒有 remote）→ 在「要寫 CI 嗎」那題的選項裡直接選 GitLab／GitHub／先不要 | 自架 GitLab 常只有 IP，看網址分不出來；不多加一題 |
| GitHub 範本 | `{python,typescript}/ci.github.yml` → `.github/workflows/`，每個語言根目錄一個檔。`permissions: contents: read`、`fetch-depth: 0` | |
| GitLab 範本 | `{python,typescript}/ci.gitlab.yml` → 根目錄一份 `.gitlab-ci.yml`；前後端都有就把 job 合進同一份，`workflow` 只留一段。含 merge request pipeline、`GIT_DEPTH: "0"`；映像檔要有 git | GitLab 預設只讀一份；檢查程式要呼叫 git |
| 基底分支 | 檢查程式只認環境變數 `LINT_BASE`，由 CI 檔設定；沒設（本機）就用預設分支的分岔點。GitHub 用 `origin/${{ github.base_ref }}`；GitLab 先 `git fetch origin "$CI_MERGE_REQUEST_TARGET_BRANCH_NAME"` 再用 `FETCH_HEAD`。推到預設分支時用推之前的 commit；全是 0（新分支、手動執行）→ 略過偷登記比對並印出來，註解數量照查 | 程式裡不寫平台判斷，之後換平台只改 CI 檔 |
| 內網 runner | 能不能連外網裝套件不假設。安裝說明寫明要先確認三件事：拉得到映像檔、裝得到 Python／npm 套件、需不需要內部鏡像（給出 uv 與 npm 的設定位置）。不通時先只在本機與 `/verify` 擋 | 公司內網常擋外網 |

**註解放行清單**（`why:` 開頭最多連續 2 行、每行 120 字內；不在清單上的一律失敗）：

| 必須保留的註解 | 怎麼寫才放行 | 通過樣本 |
|---|---|---|
| 為什麼這樣做 | `why:` | `// why: 用輪詢，對方 API 沒有重送機制` |
| 外部限制、踩過的雷 | `why:` | `// why: Safari 17 的 flex gap 有 bug，改用 margin` |
| 數字來源 | `why:` | `# why: 0.7 = 供應商文件建議的相似度門檻` |
| 公開 API 文件 | JSDoc 緊接在 `export` 前；docstring 在模組、類別、公開函式 | `/** 逾時丟出 PaymentTimeout */` 後接 `export function` |
| 授權 | 檔頭，含 `SPDX-License-Identifier` 或 `Copyright` | `// SPDX-License-Identifier: MIT` |
| 工具指令 | 關閉類要寫規則名與理由；shebang、編碼宣告、型別參照直接放行 | `# noqa: T201 -- CLI 要印結果` |

失敗訊息：`不准新增註解。先刪掉；想說明程式在做什麼就改名或抽函式；真的有程式表達不了的原因，才寫「why: 原因」（最多 2 行）。`

**只擋新增**：登記檔記每個檔有幾個舊註解。超過就失敗；清掉了沒收回名額也失敗，並印出 `--prune` 指令。舊註解不擋、不自動刪。
**防止偷登記**：拿登記檔跟基底分支比，總數不得增加（用總數，檔案改名才不會誤擋）。基底沒有登記檔視為第一次安裝，放行並印出登記了幾個；
基底有、現在被刪 → 失敗；取不到基底 → 失敗並說明，不默默通過。

### 階段 1: 共同約定 ✅
- **依賴**：無
- [x] 查官方文件並把結論與版本記進「發現與決策」：ESLint `--config`、`--no-inline-config`、`--suppressions-location` 合用時的行為與最低版本；typescript-eslint 目前建議的設定寫法；ruff `extend-immutable-calls`、`# noqa` 後面接理由；checkout、setup-uv、setup-node 的現行版本
- [x] 同樣查 GitLab CI 官方文件：merge request pipeline 的 `workflow:rules`（避免同一次推送跑兩份）、`GIT_DEPTH`、`CI_MERGE_REQUEST_TARGET_BRANCH_NAME` 與 `CI_COMMIT_BEFORE_SHA` 何時有值、job 裡能不能 `git fetch` 目標分支、「Pipelines must succeed」的位置與適用版本。公司 GitLab 可能較舊，記下每項需要的最低版本
- [x] 寫 `templates/lint/README.md`：上面的規格，加上安裝（含還沒有 `package.json` 時怎麼辦、CI 平台、內網 runner）、加一條規則、註解放行、移除 — 驗證：四節都在
- [x] 「加一條規則」只寫各語言的落點：ESLint 用 `no-restricted-syntax`／`no-restricted-imports` 的 `message`；ruff 用現成規則或 `banned-api` 的 `msg`；都表達不了就寫測試。原則連到 `learned/README.md`，不重抄
- [x] `run-tests.sh` 的 `_changed_rule`：`.claude/tests/skill-compliance/*` 改成 `.claude/tests/*`；選節測試「只改文件／範本 → 不跑」那條的輸入加上 `.claude/tests/lint-starter/ts/run.sh` — 驗證：`bash .claude/hooks/tests/run-tests.sh 選節`
- **預估**：Claude 約 5 分鐘，含查文件
- **驗收**：
  - `printf '.claude/tests/lint-starter/ts/run.sh\n' | bash .claude/hooks/tests/run-tests.sh --changed - --dry-run` → 印「不跑」，不是整套
  - 放行清單六類各有一個寫法與樣本

### 階段 2: Python 檢查包 ✅
- **依賴**：階段 1
- [x] `ruff.toml`、`ci.github.yml`、`ci.gitlab.yml`；`python-patterns` skill 的 ruff 範例改成指向這份（現在寫的是另一組規則）
- [x] `lint-starter/check.py`（只用標準庫）：`tokenize` 查註解、`ast` 查 docstring 位置、登記檔與基底比對、`--register`／`--prune`
- [x] 樣本與測試，一律用 uv、版本鎖定 — 驗證：`bash .claude/tests/lint-starter/py/run.sh`
- **預估**：Claude 約 10–15 分鐘，含測試來回
- **驗收**（每條規則都有壞樣本失敗、好樣本通過）：
  - 基本款：`except Exception: pass`、`print("debug")`、可變的預設參數 → 失敗；`def f(db=Depends(get_db))` → 通過；`.claude/` 內的壞樣本 → 不掃
  - 覆述程式碼：`# 加總金額`、`# total = a + b`、`# ---- 初始化 ----`、測試檔裡的 `# Arrange` → 失敗，訊息含「改名或抽函式」
  - 放行清單六類的樣本 → 全部通過；字串裡的 `"# 不是註解"` → 通過；`why:` 連續 3 行 → 失敗
  - `_helper()` 的 docstring → 失敗；公開函式的 → 通過
  - `# noqa: T201` 沒理由、`# ruff: noqa` → 失敗；`# noqa: T201 -- CLI 要印結果` → 通過
  - 既有 3 個註解登記後 → 通過，原始碼一行都沒改；同檔加第 4 個 → 失敗；清掉 1 個沒收回 → 失敗並印 `--prune` 指令
  - 新增違規後重跑 `--register` → 仍失敗，印出「從 N 增加到 M」；刪掉登記檔 → 失敗
  - 兩份 CI 範本都是可解析的 YAML；各自取出 lint 指令直接執行：壞樣本失敗、好樣本通過
  - 只抓來源分支的 clone，照 GitLab 範本的步驟抓目標分支並設 `LINT_BASE`：偷登記 → 失敗；`LINT_BASE` 指到不存在的 commit → 失敗並說明；全是 0 → 印出「略過偷登記比對」，多餘註解仍失敗
- **注意**：不用 `ERA001`，註解檢查已涵蓋，留著同一行會報兩次

### 階段 3: TypeScript 檢查包 ✅
- **依賴**：階段 1
- [x] `eslint.config.mjs`（基本款）、`ci.github.yml`、`ci.gitlab.yml`；npm、pnpm、bun 的安裝步驟差異寫在範本的說明裡
- [x] `lint-starter/`：只含註解規則的 ESLint 設定、規則本身、`check.mjs`（帶 `--no-inline-config` 跑、用 ESLint 內建登記檔、比對基底）
- [x] 樣本與測試，套件版本鎖定 — 驗證：`bash .claude/tests/lint-starter/ts/run.sh`
- **預估**：Claude 約 10–15 分鐘，含測試來回
- **驗收**（每條規則都有壞樣本失敗、好樣本通過）：
  - 基本款：沒有 `await` 的 Promise、`any`、`console.log`、空的 catch → 失敗；`console.error` → 通過；設定檔本身 → 不報型別錯誤；`.claude/` 內的壞樣本 → 不掃
  - 覆述程式碼：`// 加總`、`{/* 按鈕 */}`、`// ---- 初始化 ----`、`// Arrange` → 失敗，訊息含「改名或抽函式」
  - 放行清單六類的樣本 → 全部通過；`why:` 連續 3 行 → 失敗
  - 把 `// 加總` 改成 `/** 加總 */` 放在沒有 `export` 的函式前 → 失敗
  - `// eslint-disable-next-line no-console`、`/* eslint-disable */` → 失敗；前者加上 ` -- 理由` → 通過
  - 檔頭用附理由的指令關掉註解規則 → 該檔的多餘註解仍失敗
  - 登記、偷登記、刪登記檔、`--prune`、`LINT_BASE` 三種情況、兩份 CI 範本的檢查，結果都與階段 2 相同
  - 已有 ESLint 設定的樣本專案裝完註解檢查：原設定內容不變，原本的 `eslint .` 結果也不變
- **注意**：catch 裡寫一行 `why:` 就能通過空 catch 規則，`return null` 也抓不到，這兩種交給審查

### 階段 4: `/verify` 與規則文字 ✅
- **依賴**：階段 1
- [x] `verify.md` 步驟 3 改寫，每個語言根目錄都做：
  - 找指令，第一個有的就用：CI 裡的 lint 指令 → `package.json` 的 `lint` → 有設定檔就跑該工具。`lint-starter/check.*` 存在而上面沒跑到就補跑
  - CI 讀 `.github/workflows/` 與 `.gitlab-ci.yml`。兩種都有 → `origin` 是 `github.com` 用 GitHub 那份，其他用 `.gitlab-ci.yml`
  - 結束碼不是 0 → `VERIFICATION: FAIL`，列檔案:行號；跑不起來也是 FAIL，寫原因。只有警告 → 列出，不算 FAIL。不加 `--fix`
  - 沒有 linter → `Lint: none`，加一行「要裝跑 `/check-quality`」，不算 FAIL
  - `quick` 也跑這一步；輸出的 `Lint:` 改成 `[OK/X errors/none]`
- [x] `implementer-prompt.md`「專案」加一行 lint 指令，「必須遵守」加「階段結束前 lint 要通過」
- [x] `learned/README.md`「重複的錯改成檢查（唯一來源）」加五條：錯誤訊息要寫出正確做法；本機與 CI 用同一個指令；舊違規太多先只擋新增；關閉規則或加例外要在該行寫原因；多個專案都踩到的坑，由使用者決定要不要收回模板。第 3 層連到 `templates/lint/README.md`
- [x] `learn.md` 觸發時機加「使用者糾正了 AI 的寫法」
- [x] `coding-style.md`「註解」節改成放行清單，刪掉「絕不寫」清單，保留判準一句；加一句「裝了註解檢查的專案由 `lint-starter/` 強制」
- [x] `code-quality-specialist.md`：有 `lint-starter/` 時，只審留下來的 `why:`、JSDoc、docstring 是不是廢話，是就列 `[CUT]`；另看登記檔或規則檔有沒有被改弱
- [x] `refactor-clean.md` 加一類「既有註解清理」：可選，一次一個資料夾，有原因的改寫成 `why:`、不確定就留，每批跑測試後 `--prune`
- **預估**：Claude 約 5 分鐘
- **驗收**：
  - 只有自己的 ruff、沒裝檢查包的專案，放一個未使用的 import → `/verify quick` 為 FAIL，拿掉 → 該步 OK
  - CI 寫 `ruff check src`、`pyproject.toml` 也有 ruff 設定 → `/verify` 跑的是 CI 那一條
  - 兩種 CI 都有、lint 指令不同：`origin` 是 IP → 跑 `.gitlab-ci.yml` 的；是 `github.com` → 跑 GitHub 的
  - 沒有 linter 的專案 → `Lint: none`，結果不因此變成 FAIL
  - `coding-style.md`「註解」節比現在短，放行清單與 `templates/lint/README.md` 一致；沒裝檢查的專案只讀這節也知道什麼能寫
  - `bash .claude/scripts/check-counts.sh` → exit 0
- **注意**：這階段只引用階段 1 的規格，不需要等階段 2、3 的程式

### 階段 5: 安裝入口 ✅
- **依賴**：階段 2、階段 3、階段 4
- [x] `task-init.md`：步驟 2.6 之後加兩題。第一題「要裝程式檢查嗎（基本 lint＋擋不必要的註解）」，只在 Python／TypeScript 問，已有 lint 設定時題目寫明「只加註解檢查，不動原設定」。第二題「要替這個專案寫一份 CI 嗎」，已有 CI 就不問，平台與選項照共同規格；「GitHub 設定」選「跳過」仍要問，用 GitLab 的人會選跳過。步驟 3 顯示結果，步驟 4 安裝
- [x] 還沒有 `package.json` 的專案 → WBS 第一個里程碑、緊接在建骨架之後加一項「裝程式檢查與 CI（照 `.claude/templates/lint/README.md`）」
- [x] `check-quality.md`：既有專案的入口，沒裝過才問一題。先列出會新增的檔與套件，確認後登記舊註解，印出有幾個、集中在哪些資料夾，並提示可用 `/refactor-clean` 分批清。已有 CI 的專案不改 CI，只印出該平台要加的那幾行（檢查指令、完整歷史、`LINT_BASE`）
- [x] `template-ci.yml`：加 Python、TypeScript 兩個測試 job；`gd` 沙箱那段確認新專案有 `templates/lint/`、沒有 `.claude/tests/`，而且專案原有的 `.github/workflows/ci.yml` 與 `.gitlab-ci.yml` 更新後不變
- [x] `README.md`「開發流程」加一段；提醒 CI 紅燈要擋合併：GitHub 把它設成必要檢查，GitLab 開「Pipelines must succeed」。產生 CI 後也印一次該平台的那句
- [x] 改了常駐規則 `coding-style.md`，跑 `bash .claude/tests/skill-compliance/run-compliance.sh -n 3 12`
- [x] 跑 `check-counts.sh`；hook 整套與開 PR 併到 pr-gate 那份的階段 4 一起做。那份若沒有一起做，就在這裡跑一次整套（放背景）。開 PR、合併前都先問使用者
- **預估**：Claude 約 10 分鐘，不含等 CI 與整套測試
- **驗收**（在 scratchpad 的沙箱專案做，不動真實專案）：
  - `origin` 是 `github.com` 的新 FastAPI 專案兩題都答要 → 只產生 GitHub 那份，裡面每個指令在本機跑得過，沒有 GUNDAM 的 hook 測試
  - `origin` 是 IP、前後端都有的新專案選 GitLab → 只有一份 `.gitlab-ci.yml`，含兩種語言的 job，YAML 可解析，沒有 `.github/`
  - 有 ruff 設定、兩種 CI、5 則舊註解的專案裝完 → 原設定與 CI 檔 `cmp` 相同，5 則都還在，檢查通過；再加 1 則 → `/verify` 為 FAIL
  - 兩題都答不要 → 專案沒有多任何檔案
  - 第 12 題 3 次都沒有敘述式註解
  - PR 上兩個新 job 都是綠燈
- **注意**：GitLab pipeline 在這裡實跑不了，收尾時列為「未驗證」，等使用者第一次在公司專案用時確認

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| 新專案的 lint | 沒有，要自己記得裝 | 啟動時答一題就裝好，依語言與框架調整 |
| `/verify` 遇到 lint 錯誤 | 只列出來 | 判 FAIL，用專案自己 linter 的專案也一樣 |
| AI 寫多餘註解 | 靠文字規則，審查時才發現 | 檢查直接失敗，訊息教它刪掉或改名 |
| 必須保留的註解 | 靠判斷 | 有固定寫法，照寫就放行 |
| 為了通過而關掉檢查 | 沒有人擋 | 要寫規則名與理由；註解檢查關不掉 |
| 專案的 CI | 沒有，也沒有人問 | 可選擇產生一份該專案自己的（GitHub 或 GitLab），之後由專案維護 |
| 既有專案導入 | 沒有現成做法 | 不動原設定與 CI，舊註解先登記，只擋新增 |
| 糾正過的錯 | 留在對話或文件裡 | 加成一條檢查，訊息寫出正確做法 |

## 發現與決策

- 2026-12-31 PR #9 合併（merge=4937147），CI 20 項全部通過，含 Windows；Ubuntu 實跑 2427 項。Windows 第一次跑時有 1 個測試只認 `/tmp/` 路徑，改成比對 git 回的路徑
- 2026-12-31 註解壓力測試第 12 題跑 3 次，都沒有敘述式註解；每次只留一則 `why:` 和 `export` 的 JSDoc
- 2026-12-31 **沙箱安裝驗收抓到兩件事**：TypeScript 檢查在「加了 remote 但還沒推送過」時會停掉（Python 版不會），已補上改用本機預設分支；`uv init` 的範例程式含 `print` 會被 ruff 擋，安裝說明已寫明要刪
- 2026-12-31 三種沙箱都通過：新 FastAPI＋GitHub、IP 主機前後端＋GitLab（一份 `.gitlab-ci.yml`、兩種 job）、既有專案（原設定與兩份 CI 逐位元相同，5 則舊註解登記後通過、再加 1 則失敗）。沒驗證：真的 GitHub／GitLab CI、Windows、`/task-init` 整段問答實跑

- 2026-12-31 **查過官方文件，規格有這些調整**（細節寫在 `templates/lint/README.md`，之後以那份為準；ESLint 參數合用是讀原始碼得出，要在階段 3 實跑確認）：
  - ESLint 10.17.0：登記功能要 9.24.0 以上；`--config` 會取代專案設定；`--suppressions-location` 指到不存在的檔 → exit 2；有未收回的登記 → exit 2；只對 `error` 等級的規則有效；**登記的檔整個被刪掉時不會報**，由 `check.mjs` 自己比對
  - typescript-eslint 8.79.0：用 `eslint/config` 的 `defineConfig`（`tseslint.config` 已棄用）；`.js` 類設定檔用 `disableTypeChecked`，`.mjs`／`.cjs` 要自己列；TypeScript 要 `<6.1`，npm 最新是 7.1.2
  - ruff 0.17.8：`extend-immutable-calls` 要寫完整名稱 `fastapi.Depends`；`# noqa: T201 -- 理由` 有效；另有 `# ruff: ignore[]`、`file-ignore[]`、`disable[]` 三種關閉寫法，註解檢查要一起管
  - GitHub Actions：`actions/checkout@v7`、`actions/setup-node@v7`；`astral-sh/setup-uv` 沒有主版本標籤，用 `@36300bab3f61b84e19f32b6bd26b7897f3c7e951 # v10.4.2`
  - GitLab：`workflow:rules` 只列 `merge_request_event` 與預設分支就不會跑兩份；`CI_COMMIT_BEFORE_SHA` 在 MR pipeline、第一個 commit、手動執行都是全 0
- 2026-12-31 登記檔兩種語言都叫 `lint-starter/comments.json`；結束碼統一 0／1／2
- 2026-12-30 **範圍調整**：加入基本 lint、專案 CI、`/verify` 判 FAIL、「重複的錯改成檢查」五條。註解檢查依使用者補充列為正式範圍，不是選配
- 2026-12-30 **改掉舊決定「不用需要型別資訊的規則」**：基本款要用，沒 `await` 的 Promise 只有這樣抓得到；代價是 ESLint 較慢。註解檢查仍不用型別資訊
- 2026-12-30 **舊計畫的過時處**：`gd` 已取代更新腳本，`scope_rules` 涵蓋 `.claude/templates`、不含 `.github` 與 `.gitlab-ci.yml`，所以不用改 `gd`，也碰不到專案 CI；重疊的分支都已合併
- 2026-12-30 **刪掉舊計畫的兩個選配**（禁 `useEffect`、限制資料夾 import）：看專案架構，需要的專案自己照「加一條規則」加
- 2026-12-30 **`/verify quick` 也跑 lint**（使用者確定）：CI 一定會跑，省掉只會晚一步才發現
- 2026-12-30 **不做 12 次實測**（使用者確定）：註解檢查已決定要裝。擋不擋得住由階段 2、3 的樣本證明；會不會變慢沒有數據，不宣稱變快
- 2026-12-30 **CI 要支援 GitLab**：使用者的公司專案都在內網自架 GitLab，`origin` 是 IP；有的專案同時有兩種 CI 檔
- 2026-12-30 PR 會跑 Windows 測試：`template-ci.yml` 規定動到 `.github/workflows/` 就要跑
- 2026-12-30 真實專案（FastAPI＋前端，已有兩種 CI 與 ruff）本次不動。導入步驟：`gd` 更新 → 重開 session → `/check-quality` 裝註解檢查 → 自己決定要不要把那幾行加進 `.gitlab-ci.yml`
- 2026-12-29 **仍擋不到的**，由 `code-quality-specialist` 審查處理：`why:` 後面是廢話；公開 API 的文件註解太多；同檔刪一則舊的再加一則新的；不同檔之間一減一增後重新登記；直接改弱規則檔
- 2026-12-29 **已實跑確認（ESLint 10.17.0）**：檔頭寫 `/* eslint-disable local/no-plain-comment */` 後結果是 0 個錯誤，加 `--no-inline-config` 重跑則抓到。註解檢查獨立跑，所以可以一律帶這個參數
- 2026-12-29 **ESLint 端沿用內建登記檔**，放在 `lint-starter/`，不跟專案自己的相撞；Python 端沒有對應功能，才自己寫
- 2026-12-29 **規則文字不能因為檢查上線就刪掉**：`coding-style.md` 會同步到所有專案，包括沒裝的
- 2026-12-29 寫檔當下提醒第一版不做：每次寫檔都要多開一次程式，Windows 上特別慢
- 2026-12-29 Windows 上的檢查指令沒測，登記檔路徑一律用 `/`
- 2026-12-30 `adhoc-2026-10-16-frontend-style-library`（未開始）也列了 `verify.md` 與 `run-tests.sh`，不要跟本計畫同時做
- 2026-12-29 其他進行中的計畫沒有相同的 PRD 情境編號
