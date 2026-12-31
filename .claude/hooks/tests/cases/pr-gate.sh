# lib/pr-gate.sh 的案例。由 run-tests.sh 的「PR 閘門」那節載入，不能單獨執行。

PG="$SANDBOX/prg"
PGD="$PG/.claude/taskmaster-data"
PG_WT="$SANDBOX/prg wt"
PG_LV="$PGD/.last-verify"
PG_WARNED="$PGD/.pr-gate-warned"

pgit() { git -C "$PG" -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@" >/dev/null 2>&1; }
# pg_commit <檔> <內容> <訊息>
pg_commit() { mkdir -p "$PG/$(dirname "$1")"; printf '%s\n' "$2" > "$PG/$1"; pgit add -f "$1"; pgit commit -qm "$3"; }
# pg_plan <mode> <status> <wbs_task>；內文那行 mode 不在 frontmatter，不該被讀到
pg_plan() { printf -- '---\nwbs_task: "%s"\nstatus: "%s"\nmode: "%s"\n---\n# 計畫\n\nmode: "critical"\n' "$3" "$2" "$1"; }
# pg_run <指令> [工具] [cwd] [ENV=VAL…]
pg_run() {
    local c="$1" t="${2:-Bash}" d="${3:-$PG}"
    shift; [ $# -gt 0 ] && shift; [ $# -gt 0 ] && shift
    run pre-tool-use.sh "$(jq -nc --arg c "$c" --arg t "$t" --arg d "$d" '{tool_name:$t,tool_input:{command:$c},cwd:$d}')" \
        CLAUDE_PROJECT_DIR="$PG" "$@"
}
# pg_verified <checkout> <result> <clean> <suite> —— 紀錄指向目前的 HEAD
pg_verified() {
    mkdir -p "$1/.claude/taskmaster-data"
    printf 'sha=%s result=%s clean=%s suite=%s secrets=yes spec=yes profile=pre-pr at=2026-12-31T10:00\n' \
        "$(git -C "$1" rev-parse HEAD)" "$2" "$3" "$4" > "$1/.claude/taskmaster-data/.last-verify"
}
pg_clean() { rm -f "$PG_LV" "$PG_WARNED" "$PGD/.current-task-mode"; }
# pg_on <分支> —— 切過去並清掉狀態檔
pg_on() { pgit checkout -q "$1"; pg_clean; }
pg_branch() { pgit checkout -q -b "$1" "${2:-main}"; pg_clean; }
pg_remote() { pgit config remote.origin.url "$1"; }
expect_silent() { expect_eq "$1" "" "$2"; }
# expect_notice <名稱> <子字串> <輸出> —— 只提醒：沒有 permissionDecision，兩個欄位都有字
expect_notice() {
    local got
    got=$(printf '%s' "$3" | jq -r '[(.hookSpecificOutput.permissionDecision // "none"), ((.systemMessage // "") | length > 0), (.hookSpecificOutput.additionalContext // "")] | map(tostring) | join("|")' 2>/dev/null)
    case "$got" in "none|true|"*"$2"*) ok "$1" ;; *) ng "$1" "只提醒，含「$2」" "${3:-（空輸出）}" ;; esac
}

reset
mkdir -p "$PG"
git -c init.defaultBranch=main init -q "$PG"
printf '.claude/logs/\n.claude/taskmaster-data/.*\n' > "$PG/.gitignore"
pgit add -f .gitignore
pg_commit seed x init
mkdir -p "$PGD" "$PG/.claude/logs"
pg_remote https://github.com/o/r.git
pgit update-ref refs/remotes/origin/main main

pg_branch crit
pg_commit .claude/taskmaster-data/plans/archive/9.1-pay.md "$(pg_plan critical '✅ 完成' 9.1)" 'docs: 計畫'
pg_commit src/pay.py a 'feat: 付款'
pg_branch crit2
pg_commit .claude/taskmaster-data/plans/9.2-auth.md "$(pg_plan critical '🔄 進行中' 9.2)" 'docs: 計畫'
pg_commit src/auth.py a 'feat: 登入'
pg_branch std
pg_commit .claude/taskmaster-data/plans/9.3-x.md "$(pg_plan standard '🔄 進行中' 9.3)" 'docs: 計畫'
pg_commit src/x.py a 'feat: x'
pg_branch few
pg_commit src/1.py a 'feat: 1'; pg_commit src/2.py a 'feat: 2'; pg_commit README.md a 'docs: r'
pg_branch many few
pg_commit src/3.py a 'feat: 3'
pg_branch docs
pg_commit docs/a.md a 'docs: a'; pg_commit docs/b.md a 'docs: b'; pg_commit docs/c.md a 'docs: c'
pg_branch todo
pg_commit .claude/taskmaster-data/plans/9.4-y.md "$(pg_plan critical '⏳ 未開始' 9.4)" 'docs: 新計畫'
pg_commit src/y.py a 'feat: 別的小修正'

# 等級與驗證紀錄
pg_on crit
o=$(pg_run 'gh pr create --fill')
expect_decision "critical plan 已歸檔、沒有紀錄 → deny" deny "$o"
expect_contains "擋下的訊息有 plan 檔名" "9.1-pay.md" "$o"
expect_contains "擋下的訊息有下一步" "/verify pre-pr" "$o"
# pg_logged <名稱> <子字串> —— 前一次 hook 在 hooks.log 留了原因；看完清空
PG_LOG="$PG/.claude/logs/hooks.log"
pg_logged() { expect_contains "$1" "$2" "$(cat "$PG_LOG" 2>/dev/null)"; : > "$PG_LOG"; }
: > "$PG_LOG"
for c in 'git switch other && gh pr create' 'git checkout -b other && gh pr create' 'git checkout other && gh pr create' 'git checkout other -- && gh pr create'; do
    expect_silent "$c → 判斷不了，放行" "$(pg_run "$c" Bash "$PG" BRANCH_SWITCH_GATE=off)"
    pg_logged "  並記 log" "pr gate: "
done
for c in 'git checkout -- package-lock.json && gh pr create' 'git checkout HEAD -- a.py 2>/dev/null; gh pr create' \
    'git checkout HEAD a.py && gh pr create' 'git checkout . && gh pr create' 'gh pr create; git checkout main'; do
    expect_decision "$c → 沒有換分支，照擋" deny "$(pg_run "$c")"
done
pg_on crit2
o=$(pg_run 'gh pr create --fill')
expect_decision "critical plan 還在 plans/、沒有紀錄 → deny" deny "$o"
expect_contains "還在 plans/ 的檔名也寫出來" "9.2-auth.md" "$o"

pg_branch crit-v crit
pg_verified "$PG" PASS yes full
expect_silent "PASS clean suite=full 且 sha 是 HEAD → 放行" "$(pg_run 'gh pr create --fill')"
pg_verified "$PG" PASS yes changed
expect_silent "suite=changed 也算" "$(pg_run 'gh pr create --fill')"
pg_commit .claude/taskmaster-data/wbs.md '✅' 'docs: 標完成'
expect_silent "驗證後只 commit wbs.md → 仍有效" "$(pg_run 'gh pr create --fill')"
o=$(pg_run 'git commit -am x && gh pr create --fill')
expect_decision "紀錄有效，但同一條指令前面有 git commit → deny" deny "$o"
expect_contains "訊息要求拆成兩步" "拆成兩步" "$o"
for c in merge rebase cherry-pick pull; do
    expect_contains "紀錄有效，但前面有 git $c → 擋下並要求拆成兩步" "拆成兩步" \
        "$(pg_run "git $c other && gh pr create --fill" Bash "$PG" MERGE_NOFF_GATE=off GIT_BACKUP_GATE=off)"
done
for c in 'glab mr create --fill' 'git push -o merge_request.create'; do
    expect_silent "有效紀錄：$c → 放行" "$(pg_run "$c")"
done
pg_commit src/a.py b 'fix: 又改了'
o=$(pg_run 'gh pr create --fill')
expect_decision "驗證後又 commit src/a.py → deny" deny "$o"
expect_contains "訊息列出驗證後改的檔" "src/a.py" "$o"
for i in 1 2 3 4 5 6; do echo b > "$PG/src/n$i.py"; done
pgit add -A; pgit commit -qm 'fix: 多檔'
o=$(pg_run 'gh pr create --fill')
expect_eq "驗證後改的檔最多列 5 個" 5 \
    "$(printf '%s' "$o" | jq -r .hookSpecificOutput.permissionDecisionReason | grep -oE 'src/[a-z0-9]+\.py' | wc -l | tr -d ' ')"

pg_on crit
while read -r r c s; do
    pg_verified "$PG" "$r" "$c" "$s"
    expect_decision "主 checkout 的紀錄 $r clean=$c suite=$s → deny" deny "$(pg_run 'gh pr create --fill')"
done <<'T'
FAIL yes full
PASS no full
PASS yes partial
T

pg_on std
expect_notice "standard、沒有紀錄 → 只提醒" "/verify" "$(pg_run 'gh pr create --fill')"
expect_notice "standard、glab → 只提醒" "/verify" "$(pg_run 'glab mr create --fill')"
expect_notice "standard、push option → 只提醒" "/verify" "$(pg_run 'git push -o merge_request.create')"
expect_notice "standard、前面有 git commit → 比照沒有紀錄" "/verify" "$(pg_run 'git commit -m x && gh pr create --fill')"
expect_decision "同一條指令有 rm → 只輸出 rm 的詢問" ask "$(pg_run 'gh pr create --fill; rm -rf src')"
pg_verified "$PG" PASS yes full
expect_silent "standard、有效紀錄 → 沒有輸出" "$(pg_run 'gh pr create --fill')"

pg_on many
expect_notice "看不出等級、3 個程式檔 → 提醒" "/verify" "$(pg_run 'gh pr create --fill')"
echo quick > "$PGD/.current-task-mode"
expect_silent "模式檔是 quick → 沒有輸出" "$(pg_run 'gh pr create --fill')"
echo critical > "$PGD/.current-task-mode"
o=$(pg_run 'gh pr create --fill')
expect_decision "模式檔是 critical → deny" deny "$o"
expect_contains "訊息寫出是從模式檔判的" ".current-task-mode" "$o"
expect_notice "來源是別的分支 → 不看這裡的模式檔" "standard" "$(pg_run 'gh pr create --head std')"
touch -t 202001010000 "$PGD/.current-task-mode"
expect_notice "模式檔過期 → 不算" "/verify" "$(pg_run 'gh pr create --fill')"
pg_on few
expect_silent "看不出等級、2 個程式檔加 1 個 .md → 沒有輸出" "$(pg_run 'gh pr create --fill')"
expect_decision "--head 指到 critical 分支 → 看那條分支" deny "$(pg_run 'gh pr create -H crit')"
expect_decision "glab -s 指到 critical 分支 → 看那條分支" deny "$(pg_run 'glab mr create -s crit')"
expect_decision "push option 推的是 critical 分支 → 看那條分支" deny "$(pg_run 'git push -o merge_request.create origin crit')"
pg_on docs
expect_silent "只改 .md → 沒有輸出" "$(pg_run 'gh pr create --fill')"
pg_on todo
expect_silent "只新增一份未開始的 critical plan → 不算" "$(pg_run 'gh pr create --fill')"

# plan 已在主線上，分支只靠 commit 訊息對到它
pg_on main
pg_commit .claude/taskmaster-data/plans/2.1-login.md "$(pg_plan critical '🔄 進行中' 2.1)" 'docs: 計畫'
pgit update-ref refs/remotes/origin/main main
pg_branch msg-hit; pg_commit src/l.py a 'feat: 2.1 登入'
o=$(pg_run 'gh pr create --fill')
expect_decision "commit 訊息寫「2.1 登入」→ critical" deny "$o"
expect_contains "訊息寫出對到的 plan" "2.1-login.md" "$o"
pg_branch msg-miss
pg_commit src/l.py a 'chore: 升到 v2.1'; pg_commit src/l.py b 'chore: 12.1 與 2.1.3 與 2.10'
expect_silent "commit 訊息只有 v2.1、12.1、2.1.3、2.10 → 不算" "$(pg_run 'gh pr create --fill')"

pg_on main
pg_commit .claude/taskmaster-data/plans/7-n.md "$(pg_plan critical '🔄 進行中' 7)" 'docs: 計畫'
pgit update-ref refs/remotes/origin/main main
pg_branch msg-num; pg_commit src/n.py a 'fix: 修掉 7 個錯字'
expect_silent "wbs_task 是純數字 → 不比對 commit 訊息" "$(pg_run 'gh pr create --fill')"

# 本機 main 落後：critical plan 已在 origin/main，不算這條分支的
pg_branch behind-src
pg_commit .claude/taskmaster-data/plans/9.6-z.md "$(pg_plan critical '✅ 完成' 9.6)" 'docs: 別人的'
pg_commit src/z.py a 'feat: 別人的'
pgit update-ref refs/remotes/origin/main behind-src
pg_branch behind behind-src; pg_commit src/mine.py a 'fix: 我的'
expect_silent "本機 main 落後、critical 已在 origin/main → 不算" "$(pg_run 'gh pr create --fill')"
pgit update-ref refs/remotes/origin/release main
expect_decision "glab -b release → 用 release 當基底" deny "$(pg_run 'glab mr create -b release')"
expect_decision "gh --base=release → 用 release 當基底" deny "$(pg_run 'gh pr create --base=release')"
expect_decision "push option 的 target → 用 release 當基底" deny \
    "$(pg_run 'git push -o merge_request.create -o merge_request.target=release')"
expect_silent "gh -b 是內文，不影響基底" "$(pg_run 'gh pr create -b release')"
: > "$PG_LOG"
expect_silent "指定的目標分支本機沒有 → 判斷不了，放行" "$(pg_run 'gh pr create --base nope')"
pg_logged "  並記 log" "找不到目標分支"
expect_silent "--base 是變數 → 用預設基底" "$(pg_run 'gh pr create --base "$BASE"')"
pgit update-ref -d refs/remotes/origin/release

# 各種寫法
pg_on crit
while IFS= read -r c; do
    expect_decision "$c → deny" deny "$(pg_run "$(printf '%b' "$c")")"
done <<'T'
X=1 gh pr create
env X=1 gh pr create
timeout 60 gh pr create
winpty gh pr create
sudo -u me gh pr create
sudo -n gh pr create
sudo -g staff gh pr create
nice -n 5 gh pr create
URL="$(gh pr create --fill)"
echo "url: $(cd src && gh pr create --title "a b" --fill)"
URL="$(git push -o merge_request.create 2>&1)"
gh.exe pr create
gh pr new
gh -R o/r pr create
URL=$(gh pr create --fill)
gh pr \\\ncreate
gh pr create --draft
gh pr create --web
if true; then gh pr create; fi
git -C /tmp status && gh pr create
gh pr create --base "$BASE"
gh pr create --title "--help"
git push -u origin crit && gh pr create --fill
glab mr create --fill
glab mr new --draft
glab mr create --wip
glab mr create -H o/r
git push -o merge_request.create
git push --push-option=merge_request.create -o merge_request.draft
git push --push-option merge_request.create
git push -o "merge_request.create"
git push -u -o merge_request.create origin "$(git branch --show-current)"
T
c=$(cat <<'T'
gh pr create --title "feat: x" --body "$(cat <<'EOF'
## 摘要
it's done; gh pr create --help
EOF
)"
T
)
expect_decision "內文用 heredoc 帶 → deny" deny "$(pg_run "$c")"
expect_decision "整條包在 \"\$(…)\" 裡、內文用 heredoc 帶 → deny" deny "$(pg_run "URL=\"\$(${c//it\'s/it is})\"; echo \"\$URL\"")"
while IFS= read -r c; do
    expect_decision "PowerShell：$c → deny" deny "$(pg_run "$(printf '%b' "$c")" PowerShell)"
done <<'T'
gh pr create --fill
gh pr `\ncreate
$url = gh pr create --fill
Set-Location src; gh pr create
T
while IFS= read -r c; do
    expect_silent "$c → 沒有輸出" "$(pg_run "$c")"
done <<'T'
gh pr view 1
gh pr create --help
gh pr create --dry-run
gh issue create --title "pr create"
echo "gh pr create"
echo "$(echo gh pr create)"
echo '"$(gh pr create)"'
echo "\$(gh pr create)"
git commit -m "gh pr create 說明"
glab mr list
glab mr create --help
echo "glab mr create"
git push --dry-run -o merge_request.create
T
expect_silent "commit 訊息用 \"\$(cat <<EOF)\" 帶、內文提到 → 沒有輸出" \
    "$(pg_run "$(printf '%s\n' 'git commit -m "$(cat <<'"'EOF'" 'docs: 說明' 'URL=$(gh pr create --fill)' 'EOF' ')"')")"
expect_silent "heredoc 內文提到 → 沒有輸出" "$(pg_run $'cat > a.md <<EOF\ngh pr create\nEOF')"

# 目錄
PG_OTHER="$SANDBOX/prg-other"
git -c init.defaultBranch=main init -q "$PG_OTHER"
pgit worktree add -q "$PG_WT" -b wt-crit crit
pg_verified "$PG_WT" PASS yes partial
expect_silent "cd 到 worktree：讀那裡的紀錄，suite=partial 也算" "$(pg_run "cd \"$PG_WT\" && gh pr create")"
expect_silent "cwd 就在 worktree 的子目錄 → 同上" "$(pg_run 'gh pr create' Bash "$PG_WT/src")"
expect_silent "git -C <worktree> push -o … → 看那個 worktree" "$(pg_run "git -C \"$PG_WT\" push -o merge_request.create")"
expect_silent "從主 checkout 用 --head 開 → 讀那條分支自己的 worktree 的紀錄" "$(pg_run 'gh pr create --head wt-crit')"
rm -f "$PG_WT/.claude/taskmaster-data/.last-verify"
pg_verified "$PG" PASS yes full
o=$(pg_run 'gh pr create --head wt-crit')
expect_decision "那個 worktree 沒有紀錄 → deny，不看目前這份" deny "$o"
expect_contains "訊息寫出要到哪個目錄跑" "$(git -C "$PG_WT" rev-parse --show-toplevel)" "$o"
expect_decision "(cd worktree && …)、那裡沒有紀錄 → deny" deny "$(pg_run "(cd \"$PG_WT\" && gh pr create)")"
rm -f "$PG_LV"
expect_silent "cd 到別的 repo → 不管" "$(pg_run "cd $PG_OTHER && gh pr create")"
expect_silent "Set-Location 到別的 repo → 不管" "$(pg_run "Set-Location '$PG_OTHER'; gh pr create" PowerShell)"
expect_silent 'cd $D → 判斷不了，放行' "$(pg_run 'cd $D && gh pr create')"
expect_decision "子 shell 裡的 cd 不影響後面" deny "$(pg_run "(cd $PG_OTHER && ls); gh pr create")"

# 出錯而放行要留 log
rm -f "$PG_LV"; : > "$PG_LOG"
PG_BADGIT="$SANDBOX/prg-badgit"; mkdir -p "$PG_BADGIT"
printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = grep ] && exit 128; done\nexec "%s" "$@"\n' "$(type -P git)" > "$PG_BADGIT/git"
chmod +x "$PG_BADGIT/git"
expect_silent "git grep 失敗 → 放行" "$(pg_run 'gh pr create' Bash "$PG" PATH="$PG_BADGIT:$PATH")"
pg_logged "  並記 log" "git grep"
pg_on docs; echo critical > "$PGD/.current-task-mode"; pgit checkout -q --orphan lone; pgit commit -qm lone
expect_silent "跟目標分支沒有共同起點 → 放行" "$(pg_run 'gh pr create')"
pg_logged "  並記 log" "git diff"
pg_on few
expect_silent "沒有 plan 命中（git grep 回 1）→ 沒有輸出" "$(pg_run 'gh pr create')"
expect_eq "  不記 log" "" "$(grep 'pr gate' "$PG_LOG")"
pg_on crit
mkdir -p "$SANDBOX/prg-hooks/lib"; cp "$HOOK_DIR/pre-tool-use.sh" "$SANDBOX/prg-hooks/"; cp "$HOOK_DIR"/lib/*.sh "$SANDBOX/prg-hooks/lib/"
rm -f "$SANDBOX/prg-hooks/lib/pr-gate.sh"
expect_silent "lib 載不到 → 放行" "$(HOOK_DIR="$SANDBOX/prg-hooks"; pg_run 'gh pr create')"
pg_logged "  並記 log" "pr-gate.sh"

# 逃生門與判斷不了
expect_silent "PR_GATE=off → 放行" "$(pg_run 'gh pr create' Bash "$PG" PR_GATE=off)"
echo off > "$PGD/.suggest-mode"
expect_silent ".suggest-mode 是 off → 放行" "$(pg_run 'gh pr create')"
rm -f "$PGD/.suggest-mode"
PG_NB="$SANDBOX/prg-nobase"
git -c init.defaultBranch=topic init -q "$PG_NB"
mkdir -p "$PG_NB/.claude/taskmaster-data" "$PG_NB/.claude/logs"
echo critical > "$PG_NB/.claude/taskmaster-data/.current-task-mode"
git -C "$PG_NB" -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q --allow-empty -m x
expect_silent "沒有 origin 也沒有 main → 放行" "$(pg_run 'gh pr create' Bash "$PG_NB" CLAUDE_PROJECT_DIR="$PG_NB")"

# 一般的 git push
pg_branch push crit
expect_silent "push 到 github.com → 沒有輸出" "$(pg_run 'git push')"
pg_remote http://10.0.0.5/g/p.git
expect_notice "push 到 GitLab、critical、沒有紀錄 → 提醒" "/verify pre-pr" "$(pg_run 'git push -u origin push 2>&1 | tail -3')"
expect_silent "同一個 HEAD 再推 → 沒有輸出" "$(pg_run 'git push')"
expect_notice "同一條指令先 commit 再推 → 推的是新 commit，照樣提醒" "/verify pre-pr" "$(pg_run 'git commit -m x && git push')"
pg_commit src/p.py a 'feat: p'
expect_notice "新 commit 後再推 → 又提醒一次" "/verify pre-pr" "$(pg_run 'git push')"
rm -f "$PG_WARNED"
expect_notice "推完才切分支 → 前面那次推送照樣提醒" "/verify pre-pr" "$(pg_run 'git push; git switch -')"
rm -f "$PG_WARNED"
expect_decision "同一條指令有 rm → 先輸出 rm 的詢問" ask "$(pg_run 'git push; rm -rf src')"
expect_notice "被 rm 的詢問蓋掉的提醒不算提醒過" "/verify pre-pr" "$(pg_run 'git push')"
rm -f "$PG_WARNED"; pgit tag v1
for c in 'git push origin v1' 'git push --tags' 'git push origin tag v1' 'git push origin :old' 'git push origin --delete old' 'git push -n' 'git stash push'; do
    expect_silent "$c → 沒有輸出" "$(pg_run "$c")"
done
pg_remote git@github.com:o/r.git
expect_silent "remote 是 git@github.com → 沒有輸出" "$(pg_run 'git push')"
pg_remote http://10.0.0.5/g/p.git
pg_verified "$PG" PASS yes full
expect_silent "紀錄有效 → 沒有輸出" "$(pg_run 'git push')"
pg_on std
expect_silent "standard 分支 push → 沒有輸出" "$(pg_run 'git push')"
pg_on push
pg_remote http://user:SECRET@10.0.0.5/g/p.git
o=$(pg_run 'git push')
expect_notice "remote 帶憑證 → 照樣提醒" "/verify pre-pr" "$o"
expect_eq "憑證不進輸出、log、狀態檔" "" "$(printf '%s' "$o" | grep -o SECRET; grep -rl SECRET "$PG/.claude" 2>/dev/null)"

# SCOPE 與外部程式數
pg_scope() { grep -m1 '^SCOPE=' "$1"; }
expect_eq "SCOPE 跟 verify.md 逐字相同" "$(pg_scope "$HOOK_DIR/../commands/verify.md")" "$(pg_scope "$HOOK_DIR/lib/pr-gate.sh")"
expect_eq "SCOPE 跟 pr.md 逐字相同" "$(pg_scope "$HOOK_DIR/../commands/pr.md")" "$(pg_scope "$HOOK_DIR/lib/pr-gate.sh")"

PG_BIN="$SANDBOX/prg-bin"
PG_CNT="$SANDBOX/prg-count"
mkdir -p "$PG_BIN"
for t in git jq awk sed grep cat tr stat date head tail wc dirname basename readlink rm mkdir sort uniq cut cygpath; do
    r=$(type -P "$t") || continue
    printf '#!/bin/bash\necho %s >> "%s"\nexec "%s" "$@"\n' "$t" "$PG_CNT" "$r" > "$PG_BIN/$t"
    chmod +x "$PG_BIN/$t"
done
# pg_count <指令> [ENV=VAL] → 這次 hook 開了幾個外部程式
pg_count() {
    : > "$PG_CNT"
    pg_run "$1" Bash "$PG" PATH="$PG_BIN:$PATH" "${@:2}" >/dev/null
    wc -l < "$PG_CNT" | tr -d ' '
}
expect_le() {
    [ "$3" -gt 0 ] && [ "$3" -le "$2" ] && ok "$1（$3）" || ng "$1" "1～$2" "$3：$(sort "$PG_CNT" | uniq -c | tr -s ' \n' ' ')"
}
for c in 'ls -la' 'git status'; do
    expect_eq "$c 不多開外部程式" "$(pg_count "$c" PR_GATE=off)" "$(pg_count "$c")"
done
pg_clean
expect_le "gh pr create 全程不超過 20 個外部程式" 20 "$(pg_count 'gh pr create --fill')"
pg_run 'git push' >/dev/null
n=$(pg_count 'git push' PR_GATE=off)
expect_le "已提醒過的 git push 最多多 8 個" $((n + 8)) "$(pg_count 'git push')"

# 照 pr.md 走一次：內網 IP、沒有可用的 glab、gh 沒登入
# pg_block <標記> → pr.md 裡第一行是該標記的 bash 區塊
pg_block() { awk -v m="$1" '/^```bash/ { getline; on = (index($0, m) == 1) } /^```$/ { on = 0 } on' "$HOOK_DIR/../commands/pr.md"; }
PG_BARE="$SANDBOX/prg-bare.git"
PG_NOCLI="$SANDBOX/prg-nocli"
git -c init.defaultBranch=main init -q --bare "$PG_BARE"
printf '#!/bin/sh\necho "View merge request: http://10.0.0.5/g/p/-/merge_requests/new"\n' > "$PG_BARE/hooks/post-receive"
chmod +x "$PG_BARE/hooks/post-receive"
pgit config remote.origin.pushurl "$PG_BARE"
mkdir -p "$PG_NOCLI"
# pg_cli <gh|glab> <exit code> —— 假的 CLI，auth status 一律回這個結束碼
pg_cli() { printf '#!/bin/sh\nexit %s\n' "$2" > "$PG_NOCLI/$1"; chmod +x "$PG_NOCLI/$1"; }
pg_md() { (cd "$PG" && PATH="$PG_NOCLI:$PATH" bash -c "$(pg_block "$1")" 2>&1); }
pg_cli gh 1; pg_cli glab 1
expect_contains "pr.md：內網主機、glab 與 gh 都沒登入 → TOOL=push" "TOOL=push" "$(pg_md '# pr:tool')"
o=$(pg_md '# pr:push')
expect_contains "pr.md：推送後印出遠端給的開 MR 連結" "http://10.0.0.5/g/p/-/merge_requests/new" "$o"
expect_eq "pr.md：分支真的推到遠端" "$(git -C "$PG" rev-parse HEAD)" "$(git -C "$PG_BARE" rev-parse refs/heads/push 2>/dev/null)"
rm -f "$PG_BARE/hooks/post-receive"
pg_commit src/q.py a 'feat: q'
o=$(pg_md '# pr:push')
expect_contains "pr.md：遠端沒給連結 → 印專案網址與分支名" "http://10.0.0.5/g/p push" "$o"
expect_eq "pr.md：專案網址去掉憑證" "" "$(printf '%s' "$o" | grep -o SECRET)"
pg_cli glab 0
expect_contains "pr.md：glab 已登入該主機 → TOOL=glab" "TOOL=glab" "$(pg_md '# pr:tool')"
pg_cli gh 0; pg_remote https://github.com/o/r.git
expect_contains "pr.md：github.com → TOOL=gh" "TOOL=gh" "$(pg_md '# pr:tool')"
