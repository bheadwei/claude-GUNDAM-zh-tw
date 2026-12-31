# 專案檢查包

新專案由 `/task-init`、既有專案由 `/check-quality` 照本檔安裝。裝完就是專案自己的檔案，之後由專案維護，`gd` 更新不會動到。

| | 基本 lint | 註解檢查 |
|---|---|---|
| 是什麼 | 專案的正式 lint 設定，踩坑加的規則也加在這裡 | 獨立的小檢查，放在語言根目錄的 `lint-starter/` |
| 已有 lint 設定的專案 | 不裝、不改 | 可以裝，不碰原設定 |
| 行內註解能不能關掉 | 可以，要寫規則名與理由 | 不行 |
| 舊違規 | 只裝在沒有 lint 的專案，沒有舊違規 | 登記舊的，只擋新增 |

「語言根目錄」＝ `pyproject.toml` 或 `package.json` 所在的資料夾。前後端分開就各裝一份。

## 安裝

### 1. 判斷裝哪些

- **已有 lint 設定就不裝基本 lint**：`ruff.toml`、`.ruff.toml`、`pyproject.toml` 的 `[tool.ruff]`、`eslint.config.*`、`.eslintrc*`、`package.json` 的 `eslintConfig`、`biome.json*` 任一存在
- **例外**：本次新專案由骨架工具（Next、Vite）剛產生的 ESLint 設定 → 把缺的規則加進去，不取代
- **已有 CI 就不寫 CI**：有 `.github/workflows/*.yml`／`*.yaml` 或 `.gitlab-ci.yml`。只印出要加的那幾行（檢查指令、完整歷史、`LINT_BASE`）
- 第一版不支援純 JavaScript 專案，不掃 Vue／Svelte 檔
- **ESLint 低於 9.24 的既有專案不裝註解檢查**（沒有登記功能），告訴使用者原因，不替他升級。ESLint 9 裝了之後，原本的 `eslint .` 會對 `lint-starter/` 多出警告；專案用 `--max-warnings 0` 時，把 `lint-starter/` 加進原設定的忽略清單（先問）
- 還沒有 `pyproject.toml`／`package.json` → 先不裝，在 WBS 第一個里程碑、建骨架之後加一項「裝程式檢查與 CI（照 `.claude/templates/lint/README.md`）」

### 2. 複製檔案

| 語言 | 範本 | 裝到語言根目錄的 |
|---|---|---|
| Python | `python/ruff.toml` | `ruff.toml` |
| Python | `python/lint-starter/` | `lint-starter/` |
| TypeScript | `typescript/eslint.config.mjs` | `eslint.config.mjs` |
| TypeScript | `typescript/lint-starter/` | `lint-starter/` |

- Python：`uv add --dev ruff`。`uv init` 產生的範例程式含 `print`，會被擋：刪掉那段範例
- TypeScript：`eslint`、`@eslint/js`、`typescript-eslint` 裝成開發依賴；**`typescript` 要低於 6.1**（typescript-eslint 8.x 的上限，直接裝最新版會拿到 7.x）。`package.json` 的 `lint` 寫 `eslint . && node lint-starter/check.mjs`；已有 `lint` 就接在後面
- **沒被 `tsconfig.json` 涵蓋的 `.ts`**（常見是 `vite.config.ts`、`scripts/`）會報 `was not found by the project service`：把它加進 `include`；不能加時才用 `projectService: { allowDefaultProject: [...] }` 逐檔列出
- **框架**：FastAPI 用 `extend-immutable-calls` 列出 `fastapi.Depends`、`fastapi.Query` 等，要寫完整名稱（範本已含）。CLI 專案與 `scripts/`、`bin/`、`cli`、`__main__.py` 放寬「不准印出」那一條

### 3. 登記舊註解

**每個專案安裝時都跑一次**，沒有舊註解也會產生空的登記檔；少了它，之後第一次登記會被當成剛安裝而放行。原始碼不會被改：

```bash
uv run python lint-starter/check.py --register     # Python
node lint-starter/check.mjs --register             # TypeScript
```

登記檔（`lint-starter/comments.json`）要進版控，路徑一律用 `/`。

### 4. 專案的 CI

- **平台**：`origin` 是 `github.com` → GitHub；主機名含 `gitlab` → GitLab；其他（IP、公司網域、沒有 remote）→ 請使用者選
- **GitHub**：`<語言>/ci.github.yml` → `.github/workflows/`，每個語言根目錄一個檔
- **GitLab**：`<語言>/ci.gitlab.yml` → 根目錄一份 `.gitlab-ci.yml`；兩種語言就把 job 合進同一份，`workflow` 只留一段
- 只寫本機跑得過的指令。還沒有測試就不寫測試那步，並在 WBS 加「CI 補上測試」
- 語言根目錄不是 repo 根目錄 → 設定工作目錄
- 紅燈要擋合併：GitHub 把檢查設成必要；GitLab 開 **Settings > Merge requests > Merge checks > Pipelines must succeed**

**內網 GitLab runner 先確認三件事**：拉得到映像檔、裝得到 Python／npm 套件、需不需要內部鏡像。uv 的鏡像設 `UV_INDEX_URL`（或 `pyproject.toml` 的 `[[tool.uv.index]]`），npm 設 `.npmrc` 的 `registry`。不通時先只在本機與 `/verify` 擋。

GitLab 版本需求：`workflow:rules` 12.5、`CI_COMMIT_BEFORE_SHA` 11.2、`CI_MERGE_REQUEST_TARGET_BRANCH_NAME` 11.6。

### 指令

本機、`/verify`、CI 都跑同一組：

| 語言 | 指令 |
|---|---|
| Python | `uv run ruff check .`、`uv run python lint-starter/check.py` |
| TypeScript | `package.json` 的 `lint`（`eslint .` 與 `node lint-starter/check.mjs`） |

## 加一條規則

同一種錯怎麼決定要不要改成檢查、改完怎麼證明有效，見 `.claude/context/learned/README.md`「重複的錯改成檢查」（唯一來源）。這裡只寫落點：

| 語言 | 由上往下，第一個做得到的就用 |
|---|---|
| TypeScript | 現成規則 → `no-restricted-imports` 或 `no-restricted-syntax`，正確做法寫在 `message` → 寫測試 |
| Python | ruff 現成規則 → `TID251`（`[lint.flake8-tidy-imports.banned-api]`），正確做法寫在 `msg` → 寫測試 |

規則加在專案的正式 lint 設定，不要加進 `lint-starter/`。

## 註解放行

預設不准新增註解。只有這六類可以留：

| 類別 | 怎麼寫才放行 | 範例 |
|---|---|---|
| 為什麼這樣做 | `why:` | `// why: 用輪詢，對方 API 沒有重送機制` |
| 外部限制、踩過的雷 | `why:` | `// why: Safari 17 的 flex gap 有 bug，改用 margin` |
| 數字來源 | `why:` | `# why: 0.7 = 供應商文件建議的相似度門檻` |
| 公開 API 文件 | JSDoc 緊接在 `export`（或它的裝飾器）前；docstring 在模組、類別、公開函式 | `/** 逾時丟出 PaymentTimeout */` 後接 `export function` |
| 授權 | 檔頭，含 `SPDX-License-Identifier` 或 `Copyright` | `// SPDX-License-Identifier: MIT` |
| 工具指令 | 關閉檢查的要寫規則名與理由；shebang、編碼宣告、型別參照直接放行 | `# noqa: T201 -- CLI 要印結果` |

- `why:` 最多連續 2 行，每一行都以 `why:` 開頭、120 字內（不含縮排）。前面不能有別的字
- 關閉檢查的寫法一律是「規則名＋` -- `＋理由」，`--` 前要有空白。Python 含 `# noqa`、`# type: ignore[代碼]`，以及 ruff 的 `# ruff: noqa`、`ignore[]`、`file-ignore[]`、`disable[]`；`enable[]` 是收尾，不用理由。`# type: ignore` 的理由要再加一個 `#`，否則 mypy 不認：`# type: ignore[import]  # -- 套件沒有型別檔`。同一行關兩種檢查時，每一段都要有理由。TypeScript 含 `eslint-disable*`、行內設定 `eslint 規則: 設定` 與 `@ts-expect-error`；`@ts-ignore`、`@ts-nocheck` 不放行；`eslint-enable 規則名` 是收尾，不用理由
- 私有函式（`_` 開頭）的 docstring、巢狀函式的 docstring、沒有 `export` 的 JSDoc、class 方法與 interface 欄位的 JSDoc，都不算公開 API 文件
- 函式裡單獨一行的字串也算註解（docstring 與 `'use server'` 這類指令除外）
- 清單外的工具指令（`prettier-ignore`、`# pragma: no cover`、`# fmt: off` 等）不放行；真的需要就改放行清單，並在 PR 說明原因
- 檢查只看格式。規則名是不是真的、理由有沒有意義，靠審查

失敗訊息固定是：

> 不准新增註解。先刪掉；想說明程式在做什麼就改名或抽函式；真的有程式表達不了的原因，才寫「why: 原因」（最多 2 行）。

### 登記檔怎麼擋

| 情況 | 結果 |
|---|---|
| 某個檔的註解數等於登記數 | 通過 |
| 超過登記數 | 失敗 |
| 少於登記數，或登記的檔已經刪掉 | 失敗，印出 `--prune` 指令。跑了才收回名額，之後不能再加回來 |
| 登記總數比基底多 | 失敗，印出「從 N 增加到 M」。用總數比，檔案改名才不會誤擋 |
| 基底沒有登記檔 | 視為第一次安裝，放行並印出登記了幾個 |
| 基底有、現在被刪掉 | 失敗 |

基底是「這條分支開出來的那個點」（分岔點），所以預設分支後來收回名額不會影響你。比哪個分支由環境變數 `LINT_BASE` 指定，檢查程式不判斷平台：

| `LINT_BASE` | 做法 |
|---|---|
| 沒設（本機） | 用遠端預設分支的分岔點；沒有 remote、或還沒推送過，就用本機的預設分支。不是 git repo、或還沒有任何 commit → 略過比對並印出來 |
| 有設、取得到 | 跟它與目前 commit 的分岔點比 |
| 全是 0（新分支、手動執行） | 略過比對並印出來，註解數量照查 |
| 有設但取不到，或找不到分岔點 | 失敗並說明（結束碼 2） |

CI 設定值：GitHub 的 PR 用 `origin/${{ github.base_ref }}`；GitLab 的 MR 先 `git fetch origin "$CI_MERGE_REQUEST_TARGET_BRANCH_NAME"` 再用 `FETCH_HEAD`；推到預設分支都用推之前的 commit。

結束碼：0 通過，1 有違規或登記問題，2 檢查本身跑不起來（檔案有語法錯誤、登記檔格式不對、git 執行失敗、取不到基底）。結束碼 2 時登記檔不會被改。

## 移除

1. 刪掉 `lint-starter/`，並從 `package.json` 的 `lint` 與 CI 拿掉 `lint-starter/check.*` 那一條
2. 不要基本 lint 的話，再刪 `ruff.toml` 或 `eslint.config.mjs` 與對應的開發依賴
3. 原始碼裡的 `why:` 可以留著，它只是普通註解
