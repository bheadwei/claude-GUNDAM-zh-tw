---
agent: code-quality-specialist
date: 2026-12-29-1104
area: quality
target: feat/project-boundary-gate 未 commit 的第 2 輪修正（N1–N12）
severity: high
status: findings
---

# 第 2 輪複審：N1–N12 原案例全部會問；1 個 HIGH（bash 4.0–4.3 下 hook 中斷）

## TL;DR
- 本機（bash 4.4、gawk）N1–N12 的原案例都回 ask。
- HIGH：`"${_DS_WT[@]}"` 是空陣列時，`set -u` ＋ bash 4.4 以前會中斷，閘門變成不表態。依 bash 版本行為推定，本機沒有舊版可重現。
- 沒看到原本會問、現在不問的危險案例；沒看到日常指令比 HEAD 多問。

## HIGH

[HIGH] 沒有 linked worktree 時，bash 4.0–4.3 在 `_ds_check` 中斷
File: `.claude/hooks/lib/delete-scope.sh:195`（`:148` 相同）
Issue: `_ds_worktrees` 在沒有 worktree 時得到空陣列；`pre-tool-use.sh:38` 開了 `set -u`，bash 4.4 以前展開空陣列的 `[@]` 會報 unbound variable。hook 以非 0、非 2 結束，工具照常走。第一個目標在專案內就會走到這行，所以 `rm -rf dist /other` 這種指令對專案外那個目標沒有任何表態。`_DS_WT` 在 HEAD 不存在，是本批修正引入的。模板最低要求是 bash 4。
重現（需要 bash 4.0–4.3）：`bash-4.2 -c 'set -u; f(){ local -a a; a=(); for w in "${a[@]}"; do :; done; echo ok; }; f'`，預期輸出 `a[@]: unbound variable`。
實際輸出：未執行，本機只有 bash 4.4，也沒有含舊版 bash 的映像。
Fix: 兩處改成 `for w in ${_DS_WT[@]+"${_DS_WT[@]}"}; do`。
附註：`:509` 的 `"${_PP[@]}"` 有同樣寫法，HEAD 就有，可順手一起改。

## 逐項結果（strict 與 project）

| 項目 | 結果 |
|---|---|
| N1、N6、N11、N12 | 已修；變形都 ask |
| N2 | 已修。`"${x//\}/'"'}"; rm -rf /other; …` 這種刻意的引號組合 project 仍不表態（屬 N10） |
| N3 | 原案例已修。`$a,$b = Remove-Item`、`@{a=Remove-Item …}`、`throw Remove-Item` 仍不表態（少見） |
| N4 | 原案例已修。`gci -Filter:.git -Force \| ri -r -fo`（冒號寫法）兩檔位仍不表態 |
| N5 | 原案例已修。`gci src \| . { process { "/other" } } \| Remove-Item`（`& {}` 同）仍不表態 |
| N7、N8、N9、N10 | 已修（N9 另用假 worktree 驗過） |

表中仍不表態的變形都未達 HIGH，不要求再修一輪。

## 其他檢查
- awk：gawk 預設、`--posix`、`--traditional` 結果一致。mawk、BSD awk 本機沒有，看寫法沒發現會分歧的地方。
- `set -u`（bash 4.4）下全部案例結果不變。
- 日常指令：與 HEAD 相比只有放寬，沒有新增的詢問。
- `_rm_word_count` 單行上限：31,000 字的單行約 1.5 秒內回 ask。

## 沒驗證
Windows（cygpath、Git Bash）、bash 4.0–4.3、mawk、BSD awk；PowerShell 語意依語法推論。沒跑 `run-tests.sh`，沒執行任何刪除指令。
