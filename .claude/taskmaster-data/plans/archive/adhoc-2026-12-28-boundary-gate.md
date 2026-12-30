---
wbs_task: "none"
slug: "boundary-gate"
created: "2026-12-28"
updated: "2026-12-30"
status: "✅ 完成"
archived: "2026-12-30"
current_phase: 3
mode: "critical"
files:
  - ".claude/hooks/lib/delete-scope.sh"
  - ".claude/hooks/lib/rm-state-gate.sh"
  - ".claude/hooks/pre-tool-use.sh"
  - ".claude/settings.json"
  - ".claude/hooks/tests/run-tests.sh"
  - ".claude/hooks/tests/README.md"
  - ".claude/hooks/README.md"
  - ".claude/guides/WORKFLOW.md"
  - ".claude/context/decisions/KNOWN-GAPS.md"
  - "README.md"
---

# 刪除只防專案外：RM_STATE_GATE 加一個 project 檔位

## 為什麼做

現在除了 hook 狀態檔與 scratchpad，其他 `rm` 一律要人按確認，連 `node_modules`、`dist` 也問，開發自動化一直被打斷。
反過來，`find … -delete` 與 PowerShell 的 `Remove-Item` 刪到專案外卻完全不問。
使用者固定用 auto mode，要的是「專案外一定問，專案內交給 auto mode 審查」，而且能隨模板帶走、之後可以再調。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無（只改 PreToolUse hook 的判斷，沒有跨服務流程）

## 怎麼做

**可平行**：無（三個階段都改 `run-tests.sh`，階段 2 用到階段 1 的位置判斷，階段 3 的文件要等行為定案）

### 檔位（唯一規格）

| 值 | 專案內 | 專案外、`.git`、別的 worktree、判斷不了 | 根目錄／家目錄／整個磁碟（遞迴刪） |
|---|---|---|---|
| `strict`（預設；未設定、`on`、不認得的值都算） | `rm` 照現在一律問（狀態檔與 scratchpad 除外）；`find -delete`、PowerShell 不表態 | 問 | 拒絕 |
| `project` | 不表態，交回 Claude Code 原本的流程（auto mode 就是分類器） | 問 | 拒絕 |
| `off` | 不表態 | 不表態 | 不表態 |

- `project` **不會對專案檔回 `allow`**：判斷失誤時還有 Claude Code 自己的審查。代價是一般模式下專案內的 `rm` 仍會跳確認
- 「專案內」＝當前 checkout（`WORK_ROOT`）底下，不含根目錄本身、`.git`、裡面第一或第二層有 `.git` 的目錄、`.claude/worktrees/`
- 在 worktree 裡，主 checkout 的檔案算專案外

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 收緊專案外"]
    p1["位置判斷"]
    p2["find 與 PowerShell"]
    p3["災難性刪除直接拒絕"]
  end
  subgraph s2["階段 2 project 檔位"]
    p4["專案內不表態"]
    p5["兩層變數、純文字的 rm"]
  end
  subgraph s3["階段 3 文件與切換"]
    p6["文件、案例數、切換說明"]
  end
  p1 -.-> p2
  p1 -.-> p4
  p4 -.-> p5
  p2 -.-> p6
  p3 -.-> p6
  p5 -.-> p6
  class p1,p2,p3,p4,p5,p6 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 位置判斷 | 1 | `.claude/hooks/lib/delete-scope.sh`, `.claude/hooks/tests/run-tests.sh` | 專案內的連結指到專案外、刪連結底下的檔 → 判成專案外 |
| p2 | find 與 PowerShell | 1 | `.claude/hooks/lib/delete-scope.sh`, `.claude/hooks/pre-tool-use.sh` | PowerShell `Remove-Item -Recurse <專案外路徑>` → ask |
| p3 | 災難性刪除直接拒絕 | 1 | `.claude/hooks/lib/delete-scope.sh`, `.claude/settings.json` | `rm -rf /*` → deny；`rm -rf /tmp/foo` → ask，不是 deny |
| p4 | 專案內不表態 | 2 | `.claude/hooks/lib/rm-state-gate.sh` | `project` 下 `rm -rf src` → 不表態；沒設定時 → ask |
| p5 | 兩層變數、純文字的 rm | 2 | `.claude/hooks/lib/rm-state-gate.sh` | `project` 下 `grep -n 'rm -rf' a.sh` → 不表態；`bash -c 'rm x'` → ask |
| p6 | 文件、案例數、切換說明 | 3 | `.claude/hooks/README.md`, `.claude/guides/WORKFLOW.md`, `.claude/hooks/tests/README.md`, `.claude/context/decisions/KNOWN-GAPS.md`, `README.md` | `check-counts.sh --tests <CI Ubuntu 的數字>` 通過 |

### 階段 1: 收緊專案外的刪除（strict 與 project 都生效） ✅
- **依賴**：無
- [x] 新增 `lib/delete-scope.sh`：一次收全部目標、只開一次 `readlink`（Windows 再一次 `cygpath`），比對**實際位置**；任何一步失敗 → 當成判斷不了
- [x] 相對路徑要從「原本的 cwd」與「每個 cd 到的目錄」算都在專案內才算數（cd 可能失敗、可能在子 shell）
- [x] `find -delete` 與 PowerShell `Remove-Item`（含別名、`Get-ChildItem | Remove-Item`）：專案外或判斷不了 → ask，專案內不表態，不會回 allow
- [x] 遞迴刪根目錄、家目錄、磁碟根 → deny；`settings.json` 加四條沒有萬用字元的 deny 當保底（hook 失效時）
- **驗收**：
  - `find /tmp/foo -name '*.log' -delete`、`find $D -delete`、`find -L src -name x -delete` → ask
  - `find . -name '*.pyc' -delete`、`find src -name '*.log' -delete` → 不表態；`find . -delete`、`find . -type f -delete` → ask
  - `grep -rn 'find / -delete' docs`、`git push origin --delete x` → 不表態
  - PowerShell `Remove-Item -Recurse -Force C:\Other\x`、`del ..\x`、`ri D:\other\a, src\b`、`Remove-Item $x`、`foreach ($f in $l) { Remove-Item $f }`、`Get-Content l.txt | Remove-Item`、刪專案根、刪 `.git\index.lock` → ask
  - PowerShell `rm src/a.py`、`Remove-Item dist\* -Recurse`、`$p = 'src/a.py'; Remove-Item $p`、`Get-ChildItem src -Filter *.log | Remove-Item`、`Remove-Item Env:\FOO` → 不表態
  - `rm -rf /`、`rm -rf /*`、`rm -r -f ~/*`、`rm -rf "$HOME"`、`rm -rf C:/`、`rm -rf -- D:/*` → deny
  - `rm -rf /tmp/foo`、`rm -rf C:/Other/x`、`rm -rf ~/x`、`rm -rf "~"` → ask；`grep 'rm -rf /' a.sh` → 不是 deny
  - `RM_STATE_GATE=off`：以上全部不表態
  - 專案內 symlink 指到專案外：刪連結底下的檔 → 專案外；worktree 裡刪主 checkout 的檔 → 專案外；主 checkout 刪 `.claude/worktrees/w1/…` → 不算專案內
  - `settings.json` 的 deny 含上述四條，而且沒有任何 `Bash(rm` 開頭又含 `*` 的規則

### 階段 2: `project` 檔位 ✅
- **依賴**：階段 1
- [x] `rm_state_gate`：目標不是狀態檔／scratchpad 時，`project` 改交給位置判斷；全部在專案內 → 不表態，否則 ask 並寫出是哪個路徑、為什麼
- [x] 尾端萬用字元（`dist/*`）看它所在的目錄；`N=…; W=$N/x` 這種兩層變數可代入；一條超過 20 個目標 → ask
- [x] 指令只是文字提到 rm（`grep`、`echo`、`git commit -m`，含引號結束字的 heredoc 訊息）→ 不表態
- [x] 被問的原因寫進 `logs/hooks.log`，之後調檔位時有依據
- **驗收**：
  - 原本 rm 權限節的案例期望值一條都不改，全部通過
  - `RM_STATE_GATE` 未設、`on`、`strict`、`Project`、`xyz`：`rm src/a.py` → ask
  - `project`：`rm -rf src`、`rm src/a.py docs/b.md`、`rm -rf dist && npm run build`、`rm -rf dist/*` → 不表態
  - `project`：刪專案外、`rm -rf .`、`rm -rf *`、`rm -rf "<專案根的上層>"`、`rm .git/index.lock`、`rm -rf .GIT`、`rm -rf .claude/worktrees/w1`、一內一外 → ask
  - `project`：`rm -rf $X`、`rm ../x`、`cd /other; rm -rf src`、`pushd /other; rm -rf a` → ask
  - `project`：`N=<專案>/src; W=$N/ae; rm -rf $W` → 不表態；`N=/other; …` → ask
  - `project`：`grep -n 'rm -rf' a.sh`、`git commit -m "rm old file"`、heredoc commit 訊息 → 不表態；strict → ask
  - `project`：`bash -c 'rm x'`、`echo "$(rm x)"`、`ls | xargs rm`、`echo 'rm x' | sh`、`echo 'rm x' > a.sh`、`rg --pre 'rm' x`、`find src -exec rm {} \;` → ask
  - 狀態檔與 scratchpad 在 `project` 下仍是 allow；與專案檔一起刪 → 不表態
- **注意**：rm 權限節開頭要 `unset RM_STATE_GATE`，否則使用者把檔位寫進設定後，在 Claude Code 裡跑測試會整片變紅

### 階段 3: 文件、整套測試、切換說明 ✅
- **依賴**：階段 1, 2
- [x] `hooks/README.md`、`guides/WORKFLOW.md`（切換說明的唯一來源）、兩支腳本的檔頭、`KNOWN-GAPS.md` 記仍然漏的刪除方式
- [x] 整套測試只在這裡跑一次（背景）；案例數以 CI Ubuntu 為準更新
- [x] 模板的 `settings.json` 不設 `RM_STATE_GATE`；切換由使用者自己做，AI 不代改
- **驗收**：
  - `copy-template.sh` 建出的新專案有 `delete-scope.sh`，`settings.json` 的 deny 含四條
  - 新專案沒設 `RM_STATE_GATE` 時 `rm src/a.py` → ask
  - `check-counts.sh --tests <CI Ubuntu 的數字>` exit 0

## 回滾

- **體驗不好**：把 `RM_STATE_GATE` 改回 `strict` 或刪掉那行，重開 session。不用動程式
- **閘門誤擋到不能工作**：設 `RM_STATE_GATE=off`（`settings.json` 的四條 deny 仍在）
- **程式有問題**：revert 對應的 commit；已更新的專案用 `.claude-backups/` 還原

## 威脅

防的是模型**不小心**刪錯，不是防刻意繞過的指令。

| 情況 | 後果 | 對策 |
|---|---|---|
| 解析錯誤把專案外當成專案內 | 少問一次 | 只不表態、不回 allow，auto mode 審查還在；看不懂一律問 |
| hook 逾時，Claude Code 直接放行 | 閘門消失且沒有訊息 | 行程數不隨目標數增加，上限 20 個目標；四條 settings deny 保底 |
| 專案內的 symlink／junction 指到專案外 | 刪到別處 | 比對實際位置，不只比字串 |
| 別條線的 worktree、主 checkout | 刪掉別人沒提交的工作 | 都算專案外 |
| 檔位設定打錯字 | 以為有保護卻沒有 | 不認得的值一律 `strict` |

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| auto mode 下刪專案內的檔 | 每次都要按確認 | 切到 `project` 後 hook 不問，由 auto mode 審查；沒切之前照舊 |
| `find <專案外> -delete`、PowerShell 刪專案外 | hook 完全不問 | strict 與 project 都問 |
| `rm -rf /*`、`rm -rf ~` | 問；只有使用者這台電腦會直接拒絕 | 隨模板直接拒絕，而且不會連 `/tmp/…` 一起擋死 |
| `grep 'rm -rf'`、commit 訊息提到 rm、兩層變數 | 問 | `project` 不會因此問 |

## 發現與決策

- 2026-12-28 **使用者選簡化版**：原規劃的 `recoverable`（用 git 檢查救不救得回來）拿掉，專案內交給 auto mode。真的發生誤刪再加回來，位置判斷可以沿用
- 2026-12-28 **`project` 只不表態、不回 allow**：allow 是整條指令一起放行，而且會跳過 auto mode 審查
- 2026-12-28 **`Bash(rm -rf /*)` 不照抄進 `settings.json`**：規則裡的 `*` 比對任意字元，`rm -rf /tmp/…`、`rm -rf /d/專案/dist` 都會中，而 deny 蓋過 hook。改由 hook 逐一比對
- 2026-12-29 **階段 1、2 已實作、測試通過，但安全審查有 4 個 HIGH 未修**，所以還不算完成。待辦見 `adhoc-2026-12-28-boundary-gate.progress.md`
- 2026-12-29 **4 個 HIGH 與複審新報的 N1–N12 都修完**：複審兩輪，最後一輪只剩很少見的變形，記進 `KNOWN-GAPS.md`。Linux VM 整套 2030／0；新專案驗收三條通過
- 2026-12-29 **還沒驗到的**：Windows（UNC、junction、8.3 短檔名、耗時）、bash 4.0–4.3（空陣列在 `set -u` 下會中斷，已改寫法但沒有舊版可測）、mawk／BSD awk。Windows 要靠 CI，跑過才算完成
- 2026-12-29 **刪除節的測試目錄會讓專案地圖節失敗**：`dsp/`、`dso/` 沒清掉，被當成模組。只跑相關節看不出來，整套才會發現
- 2026-12-28 各階段不要用 `--changed`：`hooks/lib/*` 與 `settings.json` 在對應表裡都是「整套」
