---
agent: security-infrastructure-auditor
date: 2026-12-29-1051
area: security
target: feat/project-boundary-gate 未 commit 的漏洞修正（delete-scope.sh、rm-state-gate.sh、run-tests.sh 新增案例）
severity: high
status: findings
---

# 複審：前次發現大多補上，H4 只補一部分；新報 1 HIGH、5 MEDIUM、6 LOW，先不要合併

## TL;DR
- 擋合併的是 N1：迴圈或 if 裡的 `pushd` 沒被看到，`for d in …; do pushd "$d"; rm -rf node_modules; popd; done` 不表態。
- H4 還漏 `then . ./.env`、`read -r D<conf`、`printf -vD`。
- 沒有發現誤回 allow。刪 scratchpad 時路徑寫成 `$'x'` 或用續行，由 ask 變 allow，目標確實在 scratchpad 裡，是對的。
- 新報的洞在 HEAD 版就有，是前次漏報或修正沒蓋到的，不是這次修正造成的。

## 範圍與方法
- 只審 `git diff HEAD`；`KNOWN-GAPS.md` 已列的不重報。前次報告：`security-infrastructure-auditor-2026-12-28-1821.md`。
- source 三支 lib 後呼叫 `delete_gates`，與 HEAD 版逐案對照，只判斷不執行。N1、N2（兩種）、N3、N4 另經 `pre-tool-use.sh` 本體確認。
- 假專案放在 scratchpad 裡，所以測試端把它排除在暫存區判斷之外；被審的程式沒有改。
- 沒有第三方依賴，依賴掃描不適用。

## 前次發現

| 項目 | 狀態 | 說明 |
|---|---|---|
| H1 | 部分 | 原案例都 ask；`$r=cmd /c rd …`（等號沒空格）仍漏，見 N3 |
| H2 | 已補上 | 續行、then/do、`$(…)`、反引號、`time`、`VAR=值`、完整路徑都 ask |
| H3 | 已補上 | 原案例都 ask；同類的 `!(…)` 是新發現 N6 |
| H4 | 部分 | 原案例都 ask；另有寫法仍沿用舊值，見 N2 |
| M1、M2、M3、M5 | 已補上 | M5 在 Git Bash 的實際路徑這台驗不到 |
| M6 | 已補上 | 15 個目標開 1 次 readlink；101 個 0 次、0.1 秒內 ask |
| L1–L4 | 已補上 | |

## 新發現

### High

**N1. 不在段首的 `pushd`／`popd` 沒讓相對路徑失效** — `delete-scope.sh:50`
- 不表態：
  - `for d in /other/a /other/b; do pushd "$d"; rm -rf node_modules; popd; done`（project）
  - `if [ -d /other ]; then pushd /other; rm -rf dist; fi`（project）
  - `for d in /other/a; do pushd "$d"; find . -name '*.log' -delete; popd; done`（strict、project）
- 同樣寫法換成 `cd` 會 ask。
- 修法：該行的比對改成 `case "${t:1}" in cd|pushd|popd) _DS_BASE_OK=0 ;; esac`。

### Medium

**N2. H4 的剩餘寫法** — `rm-state-gate.sh:247`、`:251`
- project 下不表態，位置用舊的 `dist`：
  - `D=dist; if [ -f .env ]; then . ./.env; fi; rm -rf "$D"`（`source` 相同）
  - `D=dist; read -r D<conf; rm -rf "$D"`、`read -r D<<<"$X"`、`IFS=, read -r A D<conf`
  - `D=dist; printf -vD %s /other; rm -rf "$D"`
- strict 下 `D` 先設成 scratchpad 路徑時也不表態。
- 修法：`:247` 段首是 `then do else { !` 時改看第二個字；`:251` 的樣式改成 `^(-v)?([A-Za-z_][A-Za-z0-9_]*)([<>].*)?$`，取第 2 組。

**N3. PowerShell 等號沒空格的賦值** — `delete-scope.sh:441-448`
- 不表態：`$r=Remove-Item C:\Other\x`、`$null=Remove-Item C:\Other\x -Recurse -Force`、`$r=cmd /c rd /s /q C:\Other\x`。
- 同一類、較少見：`return Remove-Item …`、`$h.r = Remove-Item …`、`. Remove-Item …`、`start cmd '/c rd …'`、`saps cmd …`。
- 修法：等號黏在變數上時，把等號後面的字當成指令名繼續往下判斷；`return`、`.` 跳過；case 加 `start|saps`。

**N4. PowerShell 專挑 `.git` 的刪除** — `delete-scope.sh:366`
- 不表態：`gci -Recurse -Force -Filter .git | Remove-Item -Recurse -Force`、`gci -Force -Include .git | …`、`Remove-Item * -Include .git -Recurse -Force`。`.git` 被當成有效的篩選條件。
- Bash 的 `find` 有 `gitpat`，PowerShell 沒有。
- 修法：`filt)` 遇到 `.git` 或 `.git*` → `_ds_bad`。

**N5. 管線中段換掉目標** — `delete-scope.sh:464-474`
- 不表態：`gci src | ForEach-Object { Join-Path 'C:\Other' $_.Name } | Remove-Item -Recurse`、`gci src | % { "C:\Other\$($_.Name)" } | Remove-Item`、`gci l.txt | Get-Content | Remove-Item`。
- 只看管線第一段是不是 `gci`，中間的段沒檢查。
- 修法：中間段只接受 `where-object ? where select-object select sort-object sort`，其他 → `_ds_bad`。

**N6. `!(…)` 被切開** — `rm-state-gate.sh:124`
- 不表態（project）：`shopt -s extglob⏎rm -rf !(src)`、`rm -rf !(.git|src)`。目標變成字面的 `!`，實際會刪掉專案裡其他所有東西。
- 要先開 extglob 而且換行才成立，所以不列 HIGH。
- 修法：`rm` 段的最後一個字是 `!`、`*`、`?`、`+`、`@` 結尾，而且緊接 `(` → 標成判斷不了。

### Low
- **N7** `rm-state-gate.sh:270-288`：單行很長時字數比對隨長度平方變慢。含 rm 的單行 32 KB 2.7 秒、64 KB 10.6 秒、約 110 KB 的指令 27–42 秒。HEAD 版一樣，不是倒退；多行 heredoc 已修好（150 KB 從 43.6 秒降到 2.1 秒）。修法：單行超過約 30 KB 直接當成有判斷不了的 rm。
- **N8** `delete-scope.sh:220`：`find . -path '*/.git*' -delete` → 不表態，會清掉 `.git` 內容。修法：`gitpat` 也認 `.git*`。
- **N9** `delete-scope.sh:162-163`：專案根的 `rm -rf w*`、`rm -rf s*` → 不表態，即使比對得到含 worktree 或別的儲存庫的目錄。修法：根目錄的萬用字元用 `compgen -G` 展開後比對。
- **N10** `rm-state-gate.sh:97-112`：`echo "${x//'"'/}"; rm -rf /other; echo "${y//'"'/}"` → 不表態（project），中間的 rm 被當成引號內文字。少見。
- **N11** `delete-scope.sh:416-446`：`$o = 'src'` 之後用 `[string]$o = …`、`${o} = …`、`Set-Variable o …`、`. .\env.ps1` 改掉 → 仍用 `src`。
- **N12** 少見的 `find`：`find src -files0-from l.txt -delete`、`find . ! \( \( -name a \) -name b \) -delete` → 不表態（`delete-scope.sh:233`、`:236`）。

### 變嚴、不危險
- `find ~ -type d -empty -delete` 由 ask 變 deny，訊息寫「會遞迴刪除家目錄」，與實際不符。
- `cmd /c rmdir /s /q node_modules`、`bash -c "rm -rf dist"`（PowerShell）在專案內也會問；`D=dist; export D; rm -rf "$D"` 也會問。
- `KNOWN-GAPS.md` 寫 `sudo`／`xargs` 裡的 `find -delete` 管不到，現在會 ask，該行要改；`bash -c` 仍管不到。

## 測試案例
- 抽出新增的 `dsx` 案例共 109 個，現在的 lib 全過，HEAD 版有 83 個不過。
- 逐一關掉 27 項修正，每一項都至少有一個案例變紅，沒有找到「功能壞掉也會過」的。
- 缺的是上面 N1–N6 的案例。

## 修法試驗
N1、N2 與 N3 的等號部分在 scratchpad 的 lib 副本上試過：對應案例變 ask，109 個案例仍全過。N4–N12 的修法沒試。

## 沒驗證
- `cygpath`、junction、8.3 短檔名、Git Bash 的 UNC、Windows 上的耗時：這台是 Linux，要靠 CI 的 Windows 測試。
- PowerShell 語意依語法推論，這次沒有用 PowerShell 執行。
- 沒有跑 `run-tests.sh`，也沒有執行任何刪除指令。

## 建議的後續 Agent
- 主模型修完後交 **code-quality-specialist** 重驗。這次不建 handoff。

## 度量
- 檢查檔案數: 3
- 新發現: High 1 | Medium 5 | Low 6
