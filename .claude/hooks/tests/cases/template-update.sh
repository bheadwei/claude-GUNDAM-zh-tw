# lib/template-update.sh 的案例。由 run-tests.sh 的「模板新版提醒」那節載入，不能單獨執行。

TU="$SANDBOX/tu"; rm -rf "$TU" "$SANDBOX/scripts"; mkdir -p "$TU/tmp" "$TU/bin" "$TU/slow"
TU_CACHE="$SANDBOX/.claude/taskmaster-data/.template-update"
TU_LOCK="$SANDBOX/.claude/template.lock"
TU_MARK="模板有新版"
TU_NOLOCK="沒有模板版本紀錄"

tu_git() { git -C "$TU/src" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }
tu_commit() { tu_git commit -q --allow-empty -m "$1"; tu_git rev-parse HEAD; }
git -c init.defaultBranch=main init -q "$TU/src"
TU_OLD=$(tu_commit c1); tu_commit c2 >/dev/null; TU_NEW=$(tu_commit c3)
tu_git checkout -q -b side; TU_SIDE=$(tu_commit side); tu_git checkout -q main
git -c init.defaultBranch=main clone -q --bare "$TU/src" "$TU/remote.git" 2>/dev/null

# 記下每次 git 呼叫再轉給真的 git
TU_REAL_GIT=$(command -v git)
printf '#!/usr/bin/env bash\necho "$* | ${GIT_TERMINAL_PROMPT-unset} [${GIT_ASKPASS-unset}] [${SSH_ASKPASS-unset}] ${GCM_INTERACTIVE-unset}" >> "%s"\nexec "%s" "$@"\n' "$TU/git.log" "$TU_REAL_GIT" > "$TU/bin/git"
# 只有第一次呼叫會睡：測試殺掉它之後，背景檢查就會失敗收工
printf '#!/usr/bin/env bash\n[ -e "%s" ] && exit 1\necho $$ > "%s"\nexec sleep 30\n' "$TU/slow.pid" "$TU/slow.pid" > "$TU/slow/git"
chmod +x "$TU/bin/git" "$TU/slow/git"

tu_run() { # [ENV=VAL ...]
    run session-start.sh '{}' TEMPLATE_UPDATE_URL="$TU/remote.git" TEMPLATE_UPDATE_SYNC=1 TMPDIR="$TU/tmp" "$@"
}
tu_ctx() { tu_run "$@" | jq -r '.hookSpecificOutput.additionalContext // ""' 2>/dev/null; }
tu_lock() { printf 'gd-lock 1\ncommit %s\n' "$1" > "$TU_LOCK"; }
tu_cache() { cat "$TU_CACHE" 2>/dev/null; }
tu_field() { awk -v n="$1" '{print $n}' "$TU_CACHE" 2>/dev/null; }
tu_gitcalls() { cat "$TU/git.log" 2>/dev/null | grep -c "${1:-.}" || true; }
tu_fresh() { reset; rm -f "$TU/git.log"; }

# 落後 2 個：第一次只寫快取、第二次提醒、第三次不再提
tu_fresh; tu_lock "$TU_OLD"
expect_not_contains "落後 2 個、第一次開 → 不提醒" "$TU_MARK" "$(tu_ctx)"
expect_eq "第一次開 → 快取寫下落後 2" "2" "$(tu_field 4)"
expect_eq "快取格式：v1 <時間> <lock 編號> <落後數> <已提醒>" "1" \
    "$(tu_cache | grep -cE "^v1 [0-9]+ $TU_OLD 2 0\$")"
out=$(tu_ctx)
expect_contains "第二次開 → 提醒，含 7 碼編號與落後數" \
    "模板有新版（你的 ${TU_OLD:0:7}，落後 2 個 commit）" "$out"
expect_contains "提醒要使用者自己跑 gd" "不要自己執行" "$out"
expect_not_contains "注入只放 7 碼編號" "${TU_OLD:0:8}" "$out"
expect_eq "提醒後標成已提醒" "1" "$(tu_field 5)"
expect_not_contains "第三次開 → 不提醒" "$TU_MARK" "$(tu_ctx)"
expect_eq "背景檢查的暫存資料夾有清掉" "" "$(ls -A "$TU/tmp")"

tu_fresh; tu_lock "$TU_OLD"; tu_ctx >/dev/null; tu_lock "$TU_NEW"
expect_not_contains "提醒之前先更新了 lock → 不提醒" "$TU_MARK" "$(tu_ctx)"

for tu_case in "等於 main 最新:$TU_NEW" "只在別的分支:$TU_SIDE" "遠端根本沒有:0123456789012345678901234567890123456789"; do
    tu_fresh; tu_lock "${tu_case##*:}"; tu_ctx >/dev/null
    expect_eq "lock ${tu_case%%:*} → 快取沒有落後數" "-" "$(tu_field 4)"
    expect_not_contains "lock ${tu_case%%:*} → 不提醒" "$TU_MARK" "$(tu_ctx)"
done

# 沒有 lock
tu_fresh
out=$(tu_ctx PATH="$TU/bin:$PATH")
expect_contains "沒有 lock → 提醒先跑 gd" "$TU_NOLOCK" "$out"
expect_contains "沒有 lock 的提醒寫出指令" "gd --dry-run" "$out"
expect_not_contains "沒有 lock、同一天再開 → 不提醒" "$TU_NOLOCK" "$(tu_ctx PATH="$TU/bin:$PATH")"
expect_eq "沒有 lock → 沒有啟動 git" "0" "$(tu_gitcalls)"

# 模板 repo 自己
tu_fresh; mkdir -p "$SANDBOX/scripts"; : > "$SANDBOX/scripts/sync-ui-sources.sh"
expect_not_contains "模板 repo → 不提醒" "$TU_NOLOCK" "$(tu_ctx)"
[ ! -e "$TU_CACHE" ] && ok "模板 repo → 不建快取檔" || ng "模板 repo → 不建快取檔" "不存在" "$(tu_cache)"
rm -rf "$SANDBOX/scripts"

# 24 小時節流
tu_fresh; tu_lock "$TU_OLD"; tu_ctx PATH="$TU/bin:$PATH" >/dev/null
tu_call=$(grep ls-remote "$TU/git.log" 2>/dev/null)
expect_eq "第一次開 → 啟動背景檢查" "1" "$(tu_gitcalls ls-remote)"
rm -f "$TU/git.log"; tu_ctx PATH="$TU/bin:$PATH" >/dev/null
expect_eq "24 小時內再開 → 不啟動背景檢查" "0" "$(tu_gitcalls)"
printf 'v1 %s %s - 0\n' "$(($(date +%s) - 90000))" "$TU_OLD" > "$TU_CACHE"
tu_ctx PATH="$TU/bin:$PATH" >/dev/null
expect_eq "25 小時前查過 → 啟動" "1" "$(tu_gitcalls ls-remote)"
tu_fresh; tu_lock "$TU_OLD"; printf 'v1 %s %s - 0\n' "$(($(date +%s) + 90000))" "$TU_OLD" > "$TU_CACHE"
tu_ctx PATH="$TU/bin:$PATH" >/dev/null
expect_eq "快取時間在未來（時鐘調過）→ 啟動" "1" "$(tu_gitcalls ls-remote)"

tu_fresh; tu_lock "$TU_OLD"; printf 'v1 %s %s 2 1\n' "$(($(date +%s) - 90000))" "$TU_OLD" > "$TU_CACHE"
expect_not_contains "已提醒過、隔天重新檢查 → 不提醒" "$TU_MARK" "$(tu_ctx)"
expect_eq "隔天重新檢查後仍記得落後數與已提醒" "2 1" "$(tu_field 4) $(tu_field 5)"
expect_not_contains "已提醒過、隔天檢查完再開 → 不提醒" "$TU_MARK" "$(tu_ctx)"

# 不會卡在帳密、低速會中止、不碰鑰匙圈
expect_contains "清掉 credential.helper" "-c credential.helper= " "$tu_call"
expect_contains "清掉 github.com 專屬的 helper" "-c credential.https://github.com.helper= " "$tu_call"
expect_contains "低速中止" "http.lowSpeedTime=15" "$tu_call"
expect_contains "不跳出帳密詢問" "| 0 [] [] never" "$tu_call"

# 使用者把 https 改寫成 ssh 時，不能啟動 ssh（會問 passphrase 或解鎖鑰匙圈）
mkdir -p "$TU/home" "$TU/sshbin"
printf '[url "git@example.invalid:"]\n\tinsteadOf = https://example.invalid/\n' > "$TU/home/.gitconfig"
printf '#!/usr/bin/env bash\n: > "%s"\nexit 1\n' "$TU/ssh.called" > "$TU/sshbin/ssh"; chmod +x "$TU/sshbin/ssh"
tu_fresh; tu_lock "$TU_OLD"
tu_ctx HOME="$TU/home" PATH="$TU/sshbin:$TU/bin:$PATH" TEMPLATE_UPDATE_URL=https://example.invalid/t.git >/dev/null
expect_eq "https 被改寫成 ssh → 有嘗試檢查" "1" "$(tu_gitcalls ls-remote)"
[ ! -e "$TU/ssh.called" ] && ok "https 被改寫成 ssh → 不啟動 ssh" || ng "https 被改寫成 ssh → 不啟動 ssh" "沒有呼叫" "有呼叫"

# 遠端網址不存在
tu_fresh; tu_lock "$TU_OLD"
out=$(tu_run PATH="$TU/bin:$PATH" TEMPLATE_UPDATE_URL="$TU/nope.git")
echo "$out" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' >/dev/null 2>&1 \
    && ok "遠端不存在 → session-start 照常輸出合法 JSON" \
    || ng "遠端不存在 → session-start 照常輸出合法 JSON" "合法 JSON" "${out:0:80}"
expect_not_contains "遠端不存在 → 沒有提醒" "$TU_MARK" "$out"
rm -f "$TU/git.log"
expect_not_contains "遠端不存在、再開 → 沒有提醒" "$TU_MARK" \
    "$(tu_ctx PATH="$TU/bin:$PATH" TEMPLATE_UPDATE_URL="$TU/nope.git")"
expect_eq "遠端不存在 → 當天不再重試" "0" "$(tu_gitcalls)"

# 背景檢查不卡住開對話
tu_fresh; tu_lock "$TU_OLD"
tu_t0=$(date +%s%N); tu_run TEMPLATE_UPDATE_CHECK=off >/dev/null
tu_t1=$(date +%s%N); tu_run TEMPLATE_UPDATE_SYNC= PATH="$TU/slow:$PATH" >/dev/null
tu_t2=$(date +%s%N)
tu_diff=$(( ((tu_t2 - tu_t1) - (tu_t1 - tu_t0)) / 1000000 ))
[ "$tu_diff" -lt 1000 ] && ok "git 卡 30 秒也不拖慢開對話" \
    || ng "git 卡 30 秒也不拖慢開對話" "差不到 1000 ms" "${tu_diff} ms"
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ -s "$TU/slow.pid" ] && break; sleep 0.1; done
[ -s "$TU/slow.pid" ] && ok "不設 SYNC → 背景檢查有啟動" || ng "不設 SYNC → 背景檢查有啟動" "假 git 被呼叫" "沒有"
[ -s "$TU/slow.pid" ] && kill "$(cat "$TU/slow.pid")" 2>/dev/null

# lock 內容不可信
tu_fresh; printf 'gd-lock 1\r\ncommit %s\r\n' "$TU_OLD" > "$TU_LOCK"; tu_ctx >/dev/null
expect_contains "lock 是 CRLF → 照樣讀得到編號" "你的 ${TU_OLD:0:7}，落後 2" "$(tu_ctx)"
tu_fresh; printf 'gd-lock 1\ncommit --output=x\n' > "$TU_LOCK"
out=$(tu_ctx PATH="$TU/bin:$PATH")
expect_not_contains "lock 版本不合格式 → 不提醒" "$TU_MARK" "$out"
expect_not_contains "lock 版本不合格式 → 不當成沒有 lock" "$TU_NOLOCK" "$out"
expect_not_contains "lock 內容不進注入" "--output" "$out"
expect_eq "lock 版本不合格式 → 沒有啟動 git" "0" "$(tu_gitcalls)"

# 快取內容不可信
tu_fresh; tu_lock "$TU_OLD"
printf 'v1 %s %s 9;x 0\n' "$(date +%s)" "$TU_OLD" > "$TU_CACHE"
expect_not_contains "快取落後數不是數字 → 不提醒" "$TU_MARK" "$(tu_ctx)"

# worktree：快取寫在主 checkout
tu_fresh
git -c init.defaultBranch=main init -q "$TU/proj"
git -C "$TU/proj" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m p
git -C "$TU/proj" worktree add -q "$TU/wt" -b wt 2>/dev/null
mkdir -p "$TU/proj/.claude" "$TU/wt/.claude"
printf 'gd-lock 1\ncommit %s\n' "$TU_OLD" > "$TU/proj/.claude/template.lock"
for tu_case in "主 checkout 啟動、cwd 在 worktree:$TU/proj" "claude -w（專案目錄就是 worktree）:$TU/wt"; do
    rm -rf "$TU/proj/.claude/taskmaster-data" "$TU/wt/.claude/taskmaster-data"
    printf '{"cwd":"%s"}' "$TU/wt" | env CLAUDE_PROJECT_DIR="${tu_case##*:}" TEMPLATE_UPDATE_URL="$TU/remote.git" \
        TEMPLATE_UPDATE_SYNC=1 TMPDIR="$TU/tmp" bash "$HOOK_DIR/session-start.sh" >/dev/null 2>&1
    [ -f "$TU/proj/.claude/taskmaster-data/.template-update" ] && [ ! -e "$TU/wt/.claude/taskmaster-data/.template-update" ] \
        && ok "${tu_case%%:*} → 快取寫在主 checkout" \
        || ng "${tu_case%%:*} → 快取寫在主 checkout" "只在主 checkout" "不在或寫到 worktree"
done

# 逃生門
tu_fresh; tu_lock "$TU_OLD"; printf 'v1 %s %s 2 0\n' "$(date +%s)" "$TU_OLD" > "$TU_CACHE"
expect_not_contains "TEMPLATE_UPDATE_CHECK=off → 不提醒" "$TU_MARK" "$(tu_ctx TEMPLATE_UPDATE_CHECK=off)"
tu_fresh
expect_not_contains "TEMPLATE_UPDATE_CHECK=off、沒有 lock → 不提醒" "$TU_NOLOCK" "$(tu_ctx TEMPLATE_UPDATE_CHECK=off)"
[ ! -e "$TU_CACHE" ] && ok "TEMPLATE_UPDATE_CHECK=off → 不建快取檔" \
    || ng "TEMPLATE_UPDATE_CHECK=off → 不建快取檔" "不存在" "$(tu_cache)"

reset; rm -rf "$TU"
