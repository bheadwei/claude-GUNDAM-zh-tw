#!/bin/bash
# template-update.sh — 模板有新版時，開對話提醒一次
#
# 被 source：只定義前景的 template_update_notice（只讀寫本機檔、不連網）。
# 直接執行 `template-update.sh <快取檔> <lock 編號>`：背景檢查，查完寫快取，下次開對話才看得到。
# 快取一行：v1 <檢查時間> <lock 編號或 -> <落後數或 -> <已提醒 0/1>
# 語法限 bash 3.2。逃生門：TEMPLATE_UPDATE_CHECK=off

# 測試用 TEMPLATE_UPDATE_URL 換成本機 repo
_TU_URL="${TEMPLATE_UPDATE_URL:-https://github.com/bheadwei/claude-GUNDAM-zh-tw.git}"
_TU_HASH='^[0-9a-f]{40}$'

# 快取內容不可信：任何一欄格式不對就整行不用
_tu_read_cache() {
    local v="" t="" c="" b="" n="" rest=""
    TU_T="" TU_C="" TU_B="-" TU_N=0
    [ -f "$1" ] || return 1
    IFS=' ' read -r v t c b n rest < "$1" 2>/dev/null || true
    n="${n%$'\r'}"
    [ "$v" = v1 ] && [ -z "$rest" ] || return 1
    [[ $t =~ ^[1-9][0-9]{0,11}$ ]] || return 1
    [ "$c" = - ] || [[ $c =~ $_TU_HASH ]] || return 1
    [[ $b =~ ^(-|[1-9][0-9]{0,8})$ ]] || return 1
    [[ $n =~ ^[01]$ ]] || return 1
    TU_T="$t" TU_C="$c" TU_B="$b" TU_N="$n"
}

_tu_write_cache() { # <檔> <時間> <lock 編號> <落後數> <已提醒>
    mkdir -p "${1%/*}" 2>/dev/null
    { printf 'v1 %s %s %s %s\n' "$2" "$3" "$4" "$5" > "$1.$$"; } 2>/dev/null \
        && mv -f "$1.$$" "$1" 2>/dev/null && return 0
    rm -f "$1.$$" 2>/dev/null
    return 1
}

# 模板版本屬於整個專案。`claude -w` 的 session 裡專案目錄就是 worktree，要從 .git 檔找回主 checkout
_tu_main_root() {
    local root="$1" line=""
    if [ -f "$root/.git" ]; then
        IFS= read -r line < "$root/.git" || true
        line="${line%$'\r'}"
        case "$line" in
            "gitdir: "*/.git/worktrees/*)
                line="${line#gitdir: }"; line="${line%/.git/worktrees/*}"
                case "$line" in /*|[A-Za-z]:*) root="$line" ;; *) root="$root/$line" ;; esac ;;
        esac
    fi
    printf '%s\n' "$root"
}

# template_update_notice <專案根目錄> —— 透過呼叫端的 note() 注入提醒
template_update_notice() {
    [ "${TEMPLATE_UPDATE_CHECK:-on}" != off ] || return 0
    local root lock cache now l1="" l2="" commit="-" seen=0 due=0
    root=$(_tu_main_root "$1")
    lock="$root/.claude/template.lock"
    cache="$root/.claude/taskmaster-data/.template-update"
    now=$(printf '%(%s)T' -1 2>/dev/null)
    [[ $now =~ ^[0-9]+$ ]] || now=$(date +%s)

    if [ -f "$lock" ]; then
        { IFS= read -r l1; IFS= read -r l2; } < "$lock" 2>/dev/null || true
        l1="${l1%$'\r'}"; l2="${l2%$'\r'}"
        [ "$l1" = "gd-lock 1" ] && [ "${l2%% *}" = commit ] && commit="${l2#commit }"
        [[ $commit =~ $_TU_HASH ]] || return 0
    fi

    _tu_read_cache "$cache" || true
    [ -n "$TU_T" ] && [ "$TU_T" -le "$now" ] && [ $((now - TU_T)) -lt 86400 ] || due=1

    if [ "$commit" = - ]; then
        if [ "$due" = 1 ] || [ "$TU_C" != - ]; then
            _tu_write_cache "$cache" "$now" - - 1 || return 0
            note "這個專案沒有模板版本紀錄（.claude/template.lock）。請在這次回覆告訴使用者一次：先到專案根目錄跑一次 gd（gd --dry-run 可先預覽）。不要自己執行。"
        fi
        return 0
    fi

    if [ "$TU_C" = "$commit" ]; then
        seen="$TU_N"
        if [ "$TU_B" != - ] && [ "$seen" = 0 ]; then
            note "模板有新版（你的 ${commit:0:7}，落後 ${TU_B} 個 commit）。請在這次回覆告訴使用者一次：到專案根目錄跑 gd --dry-run 可先預覽，跑 gd 更新。不要自己執行。"
            seen=1
            [ "$due" = 1 ] || _tu_write_cache "$cache" "$TU_T" "$commit" "$TU_B" 1
        fi
    fi

    [ "$due" = 1 ] || return 0
    # 先寫時間再檢查：檢查失敗也要隔天才重試
    _tu_write_cache "$cache" "$now" "$commit" - "$seen" || return 0
    if [ "${TEMPLATE_UPDATE_SYNC:-}" = 1 ]; then
        bash "${BASH_SOURCE[0]}" "$cache" "$commit" </dev/null >/dev/null 2>&1
    else
        ( nohup bash "${BASH_SOURCE[0]}" "$cache" "$commit" </dev/null >/dev/null 2>&1 & )
    fi
}

# 兩個 credential.helper 都清掉，才不會碰到鑰匙圈（gh 設的是 github.com 專屬那個）
_tu_git() {
    ${_TU_LIMIT[@]+"${_TU_LIMIT[@]}"} git -c credential.helper= -c credential.https://github.com.helper= \
        -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=15 "$@" </dev/null 2>/dev/null
}

_tu_check() { # <快取檔> <lock 編號>
    local cache="$1" commit="$2" latest behind
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_NAMESPACE
    export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS="" SSH_ASKPASS="" GCM_INTERACTIVE=never
    # 使用者的 insteadOf 可能把網址改成 ssh，那會問 passphrase 或解鎖鑰匙圈
    export GIT_ALLOW_PROTOCOL=https:file
    _TU_LIMIT=()
    # Windows 的 System32\timeout.exe 是另一個程式，不認得 --version
    timeout --version >/dev/null 2>&1 </dev/null && _TU_LIMIT=(timeout 20)

    latest=$(_tu_git ls-remote "$_TU_URL" refs/heads/main) || return 0
    latest="${latest%%[[:space:]]*}"
    [[ $latest =~ $_TU_HASH ]] && [ "$latest" != "$commit" ] || return 0

    _TU_TMP=$(mktemp -d "${TMPDIR:-/tmp}/tu.XXXXXX") || return 0
    trap 'rm -rf "$_TU_TMP"' EXIT
    _tu_git clone --quiet --bare --filter=tree:0 --single-branch --branch main --no-tags \
        "$_TU_URL" "$_TU_TMP/t.git" || return 0
    # 只比對清單：直接問不存在的物件，部分 clone 會再連網去抓
    _tu_git --git-dir="$_TU_TMP/t.git" rev-list refs/heads/main > "$_TU_TMP/commits" || return 0
    grep -qx "$commit" "$_TU_TMP/commits" || return 0
    behind=$(_tu_git --git-dir="$_TU_TMP/t.git" rev-list --count "$commit..refs/heads/main") || return 0
    [[ $behind =~ ^[1-9][0-9]*$ ]] || return 0

    _tu_read_cache "$cache" && [ "$TU_C" = "$commit" ] || return 0
    _tu_write_cache "$cache" "$TU_T" "$commit" "$behind" "$TU_N"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    [ $# -eq 2 ] && [[ $2 =~ $_TU_HASH ]] && _tu_check "$1" "$2"
    exit 0
fi
