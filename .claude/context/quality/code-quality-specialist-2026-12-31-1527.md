---
agent: code-quality-specialist
date: 2026-12-31-1527
area: quality
target: git diff be1af6d..6dc102d（Python 檢查包，lint-starter 階段 2）
severity: medium
status: findings
---

# Python 檢查包審查：驗收達成，無 CRITICAL/HIGH

## TL;DR
通過。階段 2 各條驗收都有對應案例，未見超出範圍的功能。
4 個 MEDIUM（註解繞過、合併指令被誤擋、解析不了的檔無法排除、GitLab MR 誤紅）、4 個 LOW、1 個 CUT。

## 範圍
- **檢查目標**: check.py、ruff.toml、兩份 CI 範本、py/run.sh 與樣本、python-patterns skill
- **觸發原因**: 階段審查
- **參考資料**: be1af6d 的 templates/lint/README.md 與 plan「階段 2」。未重跑整份測試（呼叫端回報 91 項全過）；缺陷用 Python 3.10 在 scratchpad 重現

## 發現
行號指 6dc102d 的 `.claude/templates/lint/python/`。

### Critical / High
- 無

### Medium
- `lint-starter/check.py:57,171` — `CODING` 不看欄位且 `[-\w.]+` 收中文。第 2 行 `b = a + 1  # coding: 加總金額` 實測通過。修法：要求前面只有空白，名稱限 `[-A-Za-z0-9_.]+`。
- `lint-starter/check.py:41-55,173` — 同一行需要 mypy 與 ruff 兩個放行時，兩種順序實測都失敗（`HIDDEN` 擋第二個指令）。可改寫成上一行 `# ruff: ignore[F401] -- 理由`。修法：逐段比對指令，每段都有理由才放行；或在失敗訊息/README 寫明改法。
- `lint-starter/check.py:192-199` — 任一 `.py` 解析不了（樣板檔、故意寫壞的 fixture）就 exit 2，`--register` 也一樣，且沒有排除方式。實測 `def f(:` 得 rc=2。既有專案有這種檔就裝不起來。
- `ci.gitlab.yml:16-17`、`lint-starter/check.py:295` — MR 拿目標分支最新點比總數。分支開出後 main 清掉 1 個並 `--prune`，沒新增註解的分支得到「從 1 增加到 2」（實測 rc=1；本機預設用分岔點則 rc=0）。rebase 可解。與 README 規格一致，屬規格面取捨。

### Low / Info
- `lint-starter/check.py:253,288` — 語言根目錄改名（backend→server）後基底查無登記檔，視為第一次安裝；同時新增註解並 `--register` 實測 rc=0。
- `lint-starter/check.py:159-162` — `why:` 中間隔一個空行即可接第 3、4 行（實測通過）。
- `lint-starter/check.py:40-47` — 規則名不驗證真偽，`x = 1  # noqa: ZZ999 -- 加總金額` 實測通過。規格只要求「規則名＋理由」，交給審查。
- `.claude/tests/lint-starter/py/run.sh`（CI 範本段）— `LINT_BASE` 運算式只檢查兩個子字串存在，三元式兩邊寫反仍全過。建議比對整個字串。

### 已裁決項的最小改法：函式內單獨字串
走訪時記「目前在函式本體」，進 `ClassDef` 重設為否；函式本體內（含 if/for/try）除第一句外的 `Expr(str|bytes|f-string)` 視為違規，併入 `violations()`。已用 3.10 驗證。
- 不擋：模組層與類別層（屬性說明字串），這兩處仍可繞。
- 會誤擋：`__init__` 內 `self.y = 1` 下方的實例屬性說明字串（Sphinx autodoc 會讀）。

### CUT
- [CUT] `.claude/tests/lint-starter/py/run.sh` `check "$C" --nope` 案例 — 測的是 argparse 的行為

## 建議的後續 Agent
無（風險路徑都有測試，不建 handoff）

## 度量
- 檢查檔案數: 47
- CRITICAL 0 | HIGH 0 | MEDIUM 4 | LOW 4
