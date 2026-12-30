---
agent: code-quality-specialist
date: 2026-12-29-1819
area: quality
target: fix/windows-delete-gate（git diff 50be3ec 242f090）
severity: medium
status: findings
---

# 刪除閘門在一種連結情境少問一次，其餘無阻擋問題

## TL;DR
CRITICAL 0、HIGH 0、MEDIUM 1、LOW 1。可合併；MEDIUM 是相對 50be3ec 的退步，修法很小，建議一併修。

## 範圍
- **檢查目標**: delete-scope.sh、check-counts.sh、run-tests.sh、template-ci.yml
- **觸發原因**: 合併前審查三個 commit
- **參考資料**: 未讀先前報告；未跑測試套件（呼叫端已跑過）

## 發現

### Medium
- `.claude/hooks/lib/delete-scope.sh:179` — worktree 路徑解析後覆蓋掉登記的原路徑。
  - 觸發：worktree 登記在 `<root>/dir/x/wt`，之後 `wt`（或中間某層）被搬到專案外，原處留 symlink／junction。執行 `Remove-Item dir -Recurse`。
  - 後果：解析後的 worktree 在專案外，第 201 行 `continue` 跳過；`$loc/*/.git` 只看一層，結果不詢問。連結被刪、worktree 失聯；舊版 Windows PowerShell 可能跟著 junction 刪到內容（此點未實測）。
  - 實測（scratchpad，停用 scratchpad 豁免）：50be3ec 回 ask，242f090 不表態。
  - 最小修法：解析後與原路徑兩種都留著比對。
    `for ((i = 0; i < nw; i++)); do _ds_fold "${_DS_WT[i]}"; w=$REPLY; _ds_fold "${real[i+2]%$'\r'}"; _DS_WT[i]=$REPLY; _DS_WT+=("$w"); done`（`w` 已是 local；第 180 行的索引用 nw，不受影響）。並補一個「連結指到專案外」的案例。

### Low
- `.claude/hooks/tests/run-tests.sh:392` — heredoc 分隔字含 `-`、空白、`.` 等（`<<'END-OF'`、`<<'E F'`）時只擷取前半段，結束行永遠比不到。
  - 後果：`__fn` 停在 1，該節剩下的內容全被收進 `__o` 並 eval，沒選中的節被執行（拆份時重複計數、有副作用）。目前本檔沒有這種寫法。
  - 最小修法：引號形式另外擷取整個引號內文字（`<<-?'([^']+)'`、`<<-?"([^"]+)"`），或迴圈結束時 `__fn=1` 就報錯 exit 2。

## 查過、不列為問題
- readlink／cygpath 行數與索引：worktree 在 ask、nw、i+2、i+2+nw 一致；解析失敗或行數不足一律 ask；零個 worktree 正常。要錯位而不問需要「一個失敗加一個含換行的解析結果」同時發生，過於人為。
- --shard：每節恰好指派一次，各機器排序結果一致。
- windows-needed：跳過的 run 算成功、基準前移，但每段被跳過的差異都是 NONE，歸納成立；force push 後取 tree diff 仍成立，物件抓不到則照跑；gh 失敗照跑；節標題沒有「→ 不跑」。
- NONE 清單：有些 NONE 檔被 hook 測試讀取（.gitignore、部分 commands／agents／skills 的 md），改它們時 Windows 不跑，但 Ubuntu 仍跑整套。scripts 的 update-template.ps1／copy-template.ps1 不在 hook 測試裡。
- concurrency：以 ref 分組，main push 與 PR 不互相取消。
- 注入與權限：ref_name 走 env；權限最小。
- bash 4.4 的 declare -f 輸出已實測；5.2 未驗證。

## 建議的後續 Agent
無（不建 handoff）。

## 度量
- 檢查檔案數: 7
- CRITICAL 0 | HIGH 0 | MEDIUM 1 | LOW 1
