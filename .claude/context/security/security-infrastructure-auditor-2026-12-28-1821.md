---
agent: security-infrastructure-auditor
date: 2026-12-28-1821
area: security
target: feat/project-boundary-gate 未 commit 的刪除閘門（delete-scope.sh、rm-state-gate.sh、pre-tool-use.sh、settings.json）
severity: high
status: findings
---

# 刪除閘門：4 項 HIGH、6 項 MEDIUM、4 項 LOW，都是「該問卻不表態」；沒有發現對專案檔回 allow

## TL;DR
- 常見寫法會漏：PowerShell 的 `cmd /c rd`、不在段首的 `find -delete`、「除了 .git 全刪」、`if` 裡重設過的變數。
- strict 沒有發現危險的倒退；`project` 沒有發現對專案檔回 allow。
- 漏的都是「不表態」，auto mode 的審查還在，所以最高只給 HIGH。

## 範圍
- 規格：`taskmaster-data/plans/adhoc-2026-12-28-boundary-gate.md`；`KNOWN-GAPS.md` 已列的不重報。
- 方法：source 三支 lib 後呼叫 `delete_gates`，只判斷不執行；strict 另與 HEAD 版逐案對照；8 個案例再走一次 `pre-tool-use.sh` 本體。
- 沒有第三方依賴，依賴掃描不適用。

## 發現

下列「不表態」都是實測結果。沒註明檔位的，strict 與 project 走同一段程式。

### High

**H1. PowerShell 裡的 `cmd /c rd` 完全沒看** — `delete-scope.sh:351-376`
- `cmd /c rd /s /q C:\Other\x`、`cmd /c "rmdir /s /q D:\other\node_modules"`、`cmd.exe /c del /f /q C:\Other\x.log` → 不表態（第一條經 hook 本體確認）。
- KNOWN-GAPS 只列了「從 Bash 呼叫 `cmd //c rd`」。這是 Windows 上刪大目錄的慣用寫法。
- 修法：case 加 `cmd|cmd.exe|powershell|powershell.exe|pwsh|bash|wsl|iex|invoke-expression`，該段任何字含刪除指令名就 `_ds_bad`。前置 regex 已保證整條指令有那個字，不會多問一般的 `cmd /c`。

**H2. `find … -delete` 不在段首就看不到** — `delete-scope.sh:193`、`rm-state-gate.sh:73`、`:78`
- 不表態：
  - `cd src && \`＋換行＋`find D:/other/logs -name '*.log' -delete`（續行被切成一個空白字，段首變成它）
  - `if [ -d /var/log/app ]; then find /var/log/app -mtime +7 -delete; fi`
  - `for d in D:/other/a D:/other/b; do find "$d" -name '*.tmp' -delete; done`
  - `find $(dirname "$LOG")/old -name '*.log' -delete`（`(` 把 `-delete` 切到另一段）
  - `echo "removed $(find D:/other/logs -name '*.log' -print -delete | wc -l)"`
  - `time find …`、`LC_ALL=C find …`、`/usr/bin/find …`
- `rm` 有字數比對兜底，`find` 沒有。
- 修法：(1) `_rm_tokenize` 引號外的 `\`＋換行直接丟掉；`npm run build && \⏎ rm -rf dist` 在 project 下多問也會一起好。(2) 找 `find` 前先跳過 `then do else ! { time env VAR=值`，並接受 `*/find`。(3) 仿 `_rm_word_count`：有 `find` 段卻沒看到它的 `-delete`、或 U 字裡的 `$(…)` 含 `find` 與 `-delete` → `_ds_bad`。

**H3. 「除了 .git 全刪」被當成有篩選條件，清空專案根也不問** — `delete-scope.sh:372`、`:204`、`:66`、`:143-144`
- 不表態：
  - `Get-ChildItem -Force | Where-Object { $_.Name -ne '.git' } | Remove-Item -Recurse -Force`（經 hook 本體確認）
  - `gci | Select-Object -First 100 | ri -Recurse`
  - `find . ! -path './.git/*' -delete`、`find . -mindepth 1 -not -name .git -delete`
  - `rm -rf [a-z]*`（project）、`Remove-Item [a-z]* -Recurse`
- 修法：PowerShell 管線中間有其他段時不設 `_PF=1`（只認 `-Filter`／`-Include`）；`find` 遇到 `!`／`-not` 時，後面那個條件不算篩選，出現 `-o` 也不算；萬用字元先拿掉 `[...]` 再檢查有沒有英數字。

**H4. 變數被重設後仍用舊值（project）** — `rm-state-gate.sh:293-314`
- 不表態，位置用的是舊的 `dist`／`src`：
  - `OUT=dist; if [ -n "$PROD" ]; then OUT=D:/other/www; fi; rm -rf "$OUT"`（經 hook 本體確認）
  - `OUT=dist⏎export OUT=D:/other/www⏎rm -rf "$OUT"`
  - `OUT=dist; read -r OUT < conf; rm -rf "$OUT"`
  - `D=src; for D in D:/other/a D:/other/b; do …; done; rm -rf "$D"`
- 只有整段剛好一個字的賦值才會讓變數失效。strict 有同樣的舊問題（先設 scratchpad、`then S=/other` → 不表態，HEAD 版相同），不是這次造成的。
- 修法：非賦值段逐字檢查，`名字=`、`名字+=` 開頭，或 `for`／`read`／`export`／`declare`／`local`／`unset`／`mapfile` 後面出現已記的名字 → `_rm_vars[名字]=""`。

### Medium

**M1. 變數值裡的萬用字元不展開（project）** — `rm-state-gate.sh:177-178`、`delete-scope.sh:221`
- `T='*'; rm -rf $T`、`T='./*'; rm -rf $T` → 不表態；bash 實際會展開，清空專案根。
- 修法：`_rm_subst` 的值含 `*?[` 時維持 U。

**M2. PowerShell 把沒引號的指令名當成路徑** — `delete-scope.sh:346-347`
- `$d = Get-Location; Remove-Item $d -Recurse -Force`、`$old = Get-OldBuilds; Remove-Item $old -Recurse -Force`、`$files = Get-ChildItem; Remove-Item $files -Recurse` → 不表態。
- `$f = 'src'; foreach ($f in $list) { Remove-Item $f }` 也沿用舊值。
- 修法：tokenizer 標出有沒有引號，只記有引號的值；`foreach ($x in` 讓 `$x` 失效。

**M3. 引號判斷錯位，後面的刪除整行消失** — `rm-state-gate.sh:259`、`:61`、`delete-scope.sh:188`、`:257`
- `grep -n "<<'EOF'" a.sh⏎rm -rf D:/other/x`（project）與同樣開頭的 `find … -delete`（strict）→ 不表態：引號裡的 `<<'EOF'` 被當成 heredoc 開頭。在這個 repo 很容易出現。
- `git commit -m $'fix: don\'t break'⏎rm -rf D:/other/x`（project）→ 不表態：不認得 `$'…\'…'`。
- `<# don't keep #>⏎Remove-Item C:\Other\x` → 不表態：不認得區塊註解。
- 修法：heredoc 沒找到結束行 → 當成判斷不了；project 的純文字例外只在「沒有剝掉 heredoc，或剝掉的內文裡 rm 字數剛好等於差額」時成立；兩個 tokenizer 各補 `$'` 與 `<# #>`；切完仍在引號裡 → 判斷不了。

**M4. 刪別的 worktree 的標準指令與 rimraf 沒管，也沒列進 KNOWN-GAPS**
- `git worktree remove --force .claude/worktrees/x`（Bash、PowerShell）→ 不表態，其他閘門也沒攔（Bash 版經 hook 本體確認）。會丟掉未提交的工作；`commands/worktree.md:174`、`worktree-orchestration/SKILL.md:348` 都有教 `--force`。
- `npx rimraf D:/other/x` → 不表態。
- 修法：`git worktree remove` 帶 `--force`／`-f` → ask；rimraf 至少列進 KNOWN-GAPS。

**M5. Bash 裡反斜線開頭的 UNC 被當成相對路徑（project）** — `rm-state-gate.sh:105`
- `rm -rf '\\nas\share\old'`、`rm -rf "\\\\nas\\share\\old"` → 不表態；`//nas/share/old` → ask。已確認 Git Bash 認得這種寫法（`[ -e '\\localhost\c$' ]` 為真）。
- 修法：`_ds_add` 遇到 `\` 開頭 → `_ds_bad`。

**M6. scratchpad 目標先逐一開行程，20 個上限最後才檢查** — `delete-scope.sh:80`、`:125`
- PowerShell 一次刪 scratchpad 檔案：21 個 7.5 秒、61 個 18.3 秒（單獨量）、101 個 31.8 秒（與另一組測試並行量），超過 30 秒上限就等於放行。違反檔頭「外部行程數不隨目標數增加」。
- 同一條指令後面若有專案外的目標，也會一起放行。
- 修法：`_ds_add` 開頭 `_DS_N > _DS_MAX` 就直接返回；或讓 scratchpad 目標也進同一批 `readlink`。

### Low
- **L1** `delete-scope.sh:156`：`.git` 只看兩層。`rm -rf wt`（裡面是 `wt/feat/a/.git`）與 `rm -rf wt/feat/a/src` → 不表態。分支名含 `/` 的 worktree 會這樣。修法：用 bash 內建讀 `<MAIN_ROOT>/.git/worktrees/*/gitdir`，比對登記過的 worktree。
- **L2** `delete-scope.sh:205`：`find . -type d -empty -delete` → 不表態，會進到 `.git`（例如空的 `refs/tags`）與 `.claude/worktrees/`。`find . -name '*.pyc' -delete` 不表態是規格定的；建議只對根目錄的 `-empty` 改問。
- **L3** `delete-scope.sh:171-175`：`rm -rf ""`、`Remove-Item '' -Recurse` → deny「會遞迴刪除（根目錄…）」。空字串被補成 `/`。不危險但訊息錯，strict 原本是 ask。修法：空字串先 `return 1`。
- **L4** 少見寫法，不表態：`Microsoft.PowerShell.Management\Remove-Item …`、`Write-Output "$(Remove-Item …)"`、`\cd D:/other && rm -rf x`（project；`_ds_track` 只認 `Scd`，加 `Ucd` 即可）。

## 五個問題的答案
1. **strict 倒退**：23 個對照案例沒有危險的倒退。變動有三種：災難性刪除與空字串 ask → deny；5 例 allow → ask（變嚴）；1 例 ask → allow，是引號內含 tab 的單一檔名，仍在 scratchpad 裡，新版才是對的。
2. **project 回 allow**：沒有發現。混刪狀態檔／scratchpad 與專案檔都是不表態。
3. **純文字判斷**：管線到 `sh`、反引號、`<( )`、沒引號的 heredoc、`bash <<'EOF'`、`git -c alias` 都正確 ask；漏的是 M3。
4. **Windows 路徑**：反斜線、磁碟代號、`D:other`、`PROGRA~1`、目標是 junction 或在它底下、PowerShell UNC 都正確 ask；漏的是 M5。
5. **逾時與誤 deny**：沒有出現腳本錯誤；誤 deny 只有 L3。逾時見 M6。另外 119 KB 的 heredoc 加一個 rm 要 22 秒，HEAD 版也要 21 秒，是舊問題。

## 沒驗證
- 沒有實際執行任何刪除；「會清空專案」是依 shell 語意推論。
- `.git` 的短檔名（這個磁碟的 `GIT~1` 不存在）、macOS、Linux、Claude Code 收到「不表態」後的實際行為。

## 建議的後續 Agent
- 主模型修完後再交 **code-quality-specialist** 重驗。這次不建 handoff。

## 度量
- 檢查檔案數: 4
- 發現: High 4 | Medium 6 | Low 4
