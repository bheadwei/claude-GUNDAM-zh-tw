---
agent: code-quality-specialist
date: 2026-12-31-1543
area: quality
target: be1af6d..ee5e193（TypeScript 檢查包）
severity: low
status: resolved
---

# TypeScript 檢查包：4 個 HIGH 行為問題、1 個 HIGH 測試缺口

## TL;DR
阻擋項無 CRITICAL；HIGH 5 個：假指令註解可通過、語法錯誤時 --register/--prune 丟名額、登記檔負數抵銷、git 壞掉時略過比對、--no-inline-config 沒有測試守住。
結論 WARNING。

## 範圍
- 檢查目標: .claude/templates/lint/typescript/**、.claude/tests/lint-starter/ts/**
- 對照: 規格 be1af6d 的 README 與 plan 階段 3；Python 版 df6fdd8
- 方式: scratchpad 內裝 eslint 10.17.0、typescript-eslint 8.79.0、typescript 6.0.3 實測；未重跑整份測試

## 發現

### Critical / High
路徑省略前綴 .claude/templates/lint/typescript/

- `lint-starter/no-comment.mjs:7,19-25,80` — 指令格式不驗證。Evidence: `// eslint 加總金額 -- …`、`// eslint-disable 這裡初始化 -- …`、`//// eslint-disable-next-line 呼叫 API -- …`、`/// <reference 任意說明 />` 同檔 → rc 0。Fix: 行註解只認 disable-line／disable-next-line；目標須是規則名清單；reference 須含 path=/types=/lib=/no-default-lib=
- `lint-starter/check.mjs:56-60` — 語法錯誤時 --prune 刪掉該檔全部名額；--register 覆寫成 {}。Evidence: a.ts 登記 2，改成語法錯誤後 --prune → comments.json 只剩 b.ts；--register → `{}` 且印「已登記 0 個」。平常執行 rc 1 並誤印「收回名額 --prune」。Python 版 rc 2 不寫檔。Fix: register/prune 寫檔前用 --format json 預檢，fatalErrorCount>0 → Broken
- `lint-starter/check.mjs:24-29,122-124` — 不驗證登記數。Evidence: 基底總數 1；登記 a.ts=3、package.json=-2，a.ts 放 3 則註解 → rc 0。Fix: readRegistry 與基底解析都要求 0 以上整數，否則 Broken
- `lint-starter/check.mjs:99` — git 不存在或失敗時當成「不是 git repo」。Evidence: PATH 無 git，或假 git 回 128 dubious ownership，登記檔已 1→2 → 「略過偷登記比對」rc 0。Python 版 rc 2。Fix: 往上層找得到 .git 就 throw Broken
- 測試缺口 `lint-starter/check.mjs:47` — 沒有案例經 check.mjs 驗證行內關閉無效（run.sh:92 自己帶 --no-inline-config）。Evidence: 刪掉第 47 行後，檔頭 eslint-disable 的樣本 rc 由 1 變 0，run.sh 中執行 check.mjs 的案例沒有一個含 disable

### Medium
- `eslint.config.mjs:17` — tsconfig 未涵蓋的 .ts 報 "was not found by the project service"。最小處理：安裝說明加「把該檔加進 tsconfig include；有 rootDir 限制改用 allowDefaultProject 列該檔」。不可寫死在範本：與 tsconfig 重疊時會報 "also was found in the project service"（已實測）
- `lint-starter/no-comment.mjs:7` — 成對的 `/* eslint-enable no-console */` 被擋；Python 版 enable[] 放行
- `lint-starter/no-comment.mjs:47-54` — `/** */` 後接 `@D export class` 被擋。最小改法（已實測通過）：next?.value === 'export' 之外，加上 sourceCode.ast.body.some((n) => n.type.startsWith('Export') && n.declaration?.decorators?.[0]?.range[0] === next?.range[0])
- `lint-starter/no-comment.mjs` — 單獨一行字串 `'加總金額';` 通過（rc 0），Python 版會擋；規格的 TS 驗收未列

### Low / Info
- `lint-starter/comments.config.mjs:21` — `**/dist/` 使任何 dist 資料夾不查，Python 版不排除
- 登記的檔移進被忽略路徑後名額仍保留、不報（實測 rc 0）；Python 版會報
- `ci.github.yml:32`、`ci.gitlab.yml:26` — Vite 的 references 型 tsconfig 下 `tsc --noEmit` 不檢查任何檔（未實測）

## 建議的後續 Agent
- **test-automation-engineer** — 補 --no-inline-config 的案例

## 度量
- 檢查檔案數: 7 個程式／設定檔＋run.sh
- CUT: 0

## 第 2 輪複審（ee5e193..1b42be8）

結論: 通過，可以合併。上面的 TL;DR 與 HIGH 清單是第 1 輪的紀錄，HIGH-1 到 HIGH-5 均已修好。

| 項目 | 原重現的結果 | 移除修正後案例是否失敗 |
|---|---|---|
| HIGH-1 假指令 | 四則全被擋，rc 1 | 目標格式、reference：是；「行註解只認 disable-line／next-line」：否 |
| HIGH-2 語法錯誤 | 三種模式 rc 2，登記檔未變 | 是 |
| HIGH-3 負數 | rc 2；正數藏在未檢查的檔也擋下 | 是（目前與基底） |
| HIGH-4 git 壞掉 | 兩種情況 rc 2 | 是 |
| HIGH-5 --no-inline-config | rc 1 | 是 |

方式：新增段落與註解樣本段落抽成小型腳本，baseline 79/0，逐項改壞實作；未跑整份。

未發現新的 CRITICAL／HIGH。不擋合併的備註：
- `.claude/tests/lint-starter/ts/run.sh` — 兩處沒有案例守住：`no-comment.mjs` 的 LINE_DIRECTIVE 限制（缺 `// eslint-disable sum -- x` 這種樣本）、`check.mjs` 的 `--prune` 過濾（缺「檔案原地變成被忽略」的案例）。兩者行為實測正確
- `check.mjs` lint() — ESLint 結束碼 1 且沒有 JSON 輸出時 rc 2，但只印 JSON 解析堆疊，不印 ESLint 的 stderr（注入錯誤實測）
- Windows 路徑與並行執行只讀程式，未實測
- `no-comment.mjs` RULE_SETTINGS — 巢狀陣列選項的 `/* eslint no-console: ["error", { "allow": ["warn"] }] -- 理由 */` 被擋（本次引入，實測），罕見寫法
