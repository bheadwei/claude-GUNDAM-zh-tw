---
agent: code-quality-specialist
date: 2026-12-29-1654
area: quality
target: bf9c142..e541f97（scripts/gd.sh、scripts/gd.test.sh、.github/workflows/template-ci.yml）
severity: high
status: findings
---

# gd 階段 1 審查：WARNING，2 個 HIGH

## TL;DR
- 目標檢查只認得「這個 repo 的 worktree 清單」，模板的另一份 clone、手動搬過的 worktree、separate-git-dir／submodule 形式的模板都會放行
- gd.test.sh 沒清 GIT_DIR；從 worktree 的 git hook 執行時會 commit、push 到真的 repo
- 沒跑任何測試套件；以 mktemp 沙箱重現，已清掉。Windows、macOS 未實測

## 範圍
- **檢查目標**: 上列 3 個檔
- **觸發原因**: 階段 1 完成後的階段審查（standard）
- **參考資料**: plan adhoc-2026-12-29-template-one-command 共同規格 1、7、8 與階段 1

## 發現

### 🔴 Critical / High
- `scripts/gd.sh:143` — 模板的另一份 clone 等情況沒被拒絕 → 另外檢查目標所在的 repo 是不是模板。Evidence：GD_TEMPLATE=A、目標=同 origin 的第二份 clone B2 → engine 被呼叫，GD_DEST=B2；`git worktree move` 以外方式搬走的 worktree、--separate-git-dir、submodule 同樣放行（後兩者的目標就是模板自己）
- `scripts/gd.test.sh:24` — 沒清 git 環境變數 → 開頭 unset `git rev-parse --local-env-vars` 列出的變數。Evidence：GIT_DIR 指向沙箱 victim repo，執行第 37-41、76-77 行同樣的指令 → victim 多出 c0，它的 origin/main 也被推上 c0；第 255 行同樣的指令改掉 victim 的 origin 網址

### 🟡 Medium
- `scripts/gd.sh:7` — 同樣沒清 git 環境變數：GIT_DIR=專案 → 誤報「不是模板 repo」；GIT_DIR=另一份模板 clone → 改用那一份，也帶給 engine
- `scripts/gd.sh:174` — lowSpeedTime 不管連線階段：對不回應的本機連接埠用同樣設定執行 git ls-remote，80 秒仍未放棄
- `scripts/gd.sh:57` — 開頭的 // 被壓成 /：//server/share/app → GD_DEST=/server/share/app。在 Git Bash 上會落到 Git 安裝目錄底下（Windows 端未證實）

### 🟢 Low / Info
- `scripts/gd.sh:217` — 只對 gd.sh 送 TERM／HUP 時，子程式會跑完才結束（暫存目錄有清）
- `scripts/gd.test.sh:21` — skip 算進通過數

### 可以刪掉的程式
- [CUT] scripts/gd.sh:47、94、128、164、212 區塊分隔標題
- [CUT] scripts/gd.test.sh:45、92 的 `2>/dev/null || : >…` — gd.sh 已存在，留著只會把複製失敗蓋掉

## 建議的後續 Agent
無

## 度量
- 檢查檔案數: 3
- HIGH 2 | MEDIUM 3 | LOW 2 | CUT 2
