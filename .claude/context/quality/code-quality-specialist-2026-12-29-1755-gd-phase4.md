---
agent: code-quality-specialist
date: 2026-12-29-1755
area: quality
target: beaa022（階段 4）、33560a1（階段 3 修正）、scripts/gd.sh 的 quote
severity: medium
status: findings
---

# gd 階段 4 審查與階段 3 複審：通過，0 CRITICAL／HIGH、1 MEDIUM、6 LOW、0 CUT

## TL;DR
沒找到寫到專案外、做一半後接不上的情況。階段 3 的 M1～M3、L1、L2、L4 都已修好（M1 剩一個很窄的情況，見 L1）。
建議先修 M1：.gitignore 有 `!.mcp.json.example` 這類例外行時，缺 .mcp.json 不會提醒。
沒有跑測試套件；用暫存資料夾重現。macOS、Git Bash 沒有實測。

## MEDIUM
- M1 gd-extras.sh judge_ignore 的 `index(k, prefix) == 1` — 只比開頭，`!.mcp.json.example` 被當成「刻意留下 .mcp.json」，`!.claude/settings.local.json.example` 同理。前者完全不提醒，後者不補規則還說是使用者留的（已重現，git add 會加入兩個檔）

## LOW
- L1 gd-engine.sh saved_since_stamp — 寫入期間換上修改時間較舊的檔（cp -p、還原備份）仍會被蓋掉，沒有備份（已重現）
- L2 gd-engine.sh print_restore — 上次只差版本紀錄沒寫，重跑時印出 `cat: …/todo: No such file`（已重現）
- L3 同一情況下，上次改過名的 docs 檔不再提示還原後新舊檔名都會在（已重現）
- L4 gd-extras.sh replace_doc_names — `archive/12_….md` 與外部網址裡的同名檔也被換掉，連結失效（已重現，有備份）
- L5 gd-extras.sh plan_docs — 唯讀的 md 有舊連結時仍照樣改名，那份的連結失效，訊息也沒說（已重現）
- L6 gd-extras.sh plan_docs＋gd-engine.sh copy_files — docs/ 有檔名含 `\t` 這類反斜線又有舊連結時，GNU tar 找不到檔，gd 每次都停在準備階段（已重現，專案沒有變更）

## CUT
無

## 建議的後續 Agent
無（沒有建 handoff）
