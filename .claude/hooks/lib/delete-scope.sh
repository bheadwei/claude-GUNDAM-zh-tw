#!/bin/bash
# delete-scope.sh — 要刪的東西在不在專案裡；專案外、`.git`、判斷不了 → ask，遞迴刪根目錄或家目錄 → deny
#
# 管三種刪除：Bash 的 `find … -delete`、PowerShell 的 `Remove-Item`（含別名與 `Get-ChildItem | Remove-Item`）
# 在這裡判斷；Bash 的 `rm` 由 rm-state-gate.sh 切段，`RM_STATE_GATE=project` 時借用這裡的位置判斷。
#
# 防的是模型不小心刪錯，不是防刻意繞過。所以：
#   - 看不懂一律問；看懂了而且在專案內 → 不表態，**永遠不回 allow**，Claude Code 自己的審查還在
#   - 比對實際位置（解開 symlink／junction／8.3 短檔名），不只比字串
#   - 相對路徑要從原本的 cwd 與每個 cd 到的目錄算都在專案內才算數：cd 可能失敗、可能在子 shell
#
# hook 逾時等於放行，所以外部行程數不隨目標數增加：全部目標（含 scratchpad 的）一次交給 readlink，
# Windows 再一次 cygpath；超過 _DS_MAX 個就不再收集，直接問。
#
# 檔位的完整說明見 guides/WORKFLOW.md「刪除要不要問」。仍然漏的刪法見 context/decisions/KNOWN-GAPS.md。
# `${a[@]+"${a[@]}"}`：bash 4.4 以前在 set -u 下展開空陣列會中斷，hook 中斷等於不表態
# 需要先 source cmd-segments.sh 與 rm-state-gate.sh（用到 _rm_tokenize、_rm_norm_v、_rm_scratch_path、_rm_emit）

_DS_MAX=20

# delete_gates <Bash|PowerShell> <指令> <cwd> <WORK_ROOT> <MAIN_ROOT>
# 有決定時印出 JSON 並 exit 0；不表態時 return 0
delete_gates() {
    [ "${RM_STATE_GATE:-}" = off ] && return 0
    if [ "$1" = PowerShell ]; then _ds_ps_gate "$2" "$3" "$4" "$5"; return 0; fi
    rm_state_gate "$2" "$3" "$4" "$5"
    _ds_find_gate "$2" "$3" "$4" "$5"
}

_ds_reset() { # <cwd>
    _DS_A=(); _DS_R=(); _DS_F=(); _DS_T=(); _DS_G=(); _DS_GL=""; _DS_BASES=(); _DS_N=0; _DS_BAD=""; _DS_BASE_OK=1
    if [ -n "$1" ]; then _DS_BASES=("$1"); else _DS_BASE_OK=0; fi
}

_ds_bad() { [ -n "$_DS_BAD" ] || _DS_BAD="$1：$2"; }

# _ds_cd <S/U 開頭的字> —— 記下 cd 的目的地；判斷不了就讓之後的相對路徑都要問
_ds_cd() {
    local t="${1:1}"; t="${t//\\//}"
    if [ "${1:0:1}" != S ] || [[ -z $t || $t == -* || $t == '~'* || /$t/ == */../* ]]; then _DS_BASE_OK=0
    elif _rm_is_abs "$t"; then _DS_BASES+=("$t")
    elif [ "${#_DS_BASES[@]}" -gt 0 ]; then _DS_BASES+=("${_DS_BASES[${#_DS_BASES[@]}-1]}/$t"); fi
}

# _ds_track <段的每個字> —— Bash 指令裡會改變目前目錄的東西
_ds_track() {
    local t REPLY
    case "$1" in
        Scd|Ucd) if [ $# -eq 2 ]; then _ds_cd "$2"; else _DS_BASE_OK=0; fi ;;
        Spushd|Spopd|Seval|Ssource|S.) _DS_BASE_OK=0 ;;
        *) for t in "${@:2}"; do case "${t:1}" in cd|pushd|popd) _DS_BASE_OK=0 ;; esac; done
           _rm_lead "$@"; case "$REPLY" in Seval|Ssource|S.) _DS_BASE_OK=0 ;; esac ;;
    esac
    return 0
}

# _ds_filters <萬用字元樣式> —— 樣式真的有篩掉東西回 0：`*.log` 算，`*`、`.*`、`[a-z]*` 不算
_ds_filters() { [[ ${1//\[*\]/} =~ [[:alnum:]] ]]; }

# _ds_hits_git <萬用字元樣式> —— 不是「全部都要」而且比對得到 `.git` 回 0：`.git*`、`*.git`
_ds_hits_git() { _ds_filters "$1" && [[ .git == ${1,,} ]]; }

# _ds_add <路徑> <已有篩選條件 0/1> <萬用字元要展開 0/1>
_ds_add() {
    local t="$1" f="$2" last base
    _DS_N=$((_DS_N + 1)); _DS_GL=""
    [ "$_DS_N" -le "$_DS_MAX" ] || return 0
    # `\` 開頭：Git Bash 把 `\\nas\share` 當網路路徑，`\x` 是目前磁碟的根目錄
    case "$t" in ''|*$'\n'*|\\*) _ds_bad "${t:-（空字串）}" "路徑判斷不了"; return 0 ;; esac
    if [ "$3" = 1 ] && [[ $t == *[*?[]* ]]; then
        # 只認最後一層的萬用字元：改看它所在的目錄。中間層會跟著 symlink 走，判斷不了
        last="${t##*[/\\]}"; t="${t%"$last"}"
        if [[ $t == *[*?[]* ]]; then _ds_bad "$1" "萬用字元不在最後一層，判斷不了"; return 0; fi
        # 沒有篩選效果的樣式，在專案根等於清空專案
        [[ $last != .* ]] && _ds_filters "$last" && f=1
        _DS_GL="$last"
        t="${t:-.}"
    fi
    if _rm_is_abs "$t"; then _ds_push "$t" "$f" "$1"
    elif [ "$_DS_BASE_OK" != 1 ]; then _ds_bad "$1" "相對路徑，但不確定當下在哪個目錄"
    else for base in "${_DS_BASES[@]}"; do _ds_push "$base/$t" "$f" "$1"; done; fi
}

# 每個目標記「最近一層存在的路徑」＋「剩下的部分」，等 _ds_check 一次解開
_ds_push() {
    _rm_norm_v "$1"
    local p="${REPLY:-/}" a b r=""
    if [[ ${p#[a-z]:} == *:* ]]; then _ds_bad "$3" "路徑判斷不了"; return 0; fi
    [[ $p =~ ^[a-z]:$ ]] && p="$p/"
    # 上層目錄還不存在的暫存區沒有連結可解；存在的跟其他目標一起解，由 _ds_check 認
    if [[ $p == *scratchpad* && /$p/ != */../* ]] && _rm_scratch_path "$p" && ! [ -d "${p%/*}" ]; then return 0; fi
    a="$p"
    while ! [ -e "$a" ] && ! [ -L "$a" ]; do
        if [[ $a != */* || $a == */ ]]; then _ds_bad "$3" "路徑判斷不了"; return 0; fi
        r="/${a##*/}$r"; a="${a%/*}"
        [ -n "$a" ] || a=/
        [[ $a =~ ^[a-z]:$ ]] && a="$a/"
    done
    if [[ $r/ == */../* ]]; then _ds_bad "$3" "路徑判斷不了"; return 0; fi
    _DS_A+=("$a"); _DS_R+=("$r"); _DS_F+=("$2"); _DS_T+=("$3"); _DS_G+=("$_DS_GL")
    # 目標本身是連結時，連結放在哪裡與指到哪裡都要在專案內
    if [ -L "$a" ] && [ -z "$r" ] && [[ $a == */* ]]; then
        b="${a%/*}"; [ -n "$b" ] || b=/
        [[ $b =~ ^[a-z]:$ ]] && b="$b/"
        _DS_A+=("$b"); _DS_R+=("/${a##*/}"); _DS_F+=("$2"); _DS_T+=("$3"); _DS_G+=("$_DS_GL")
    fi
}

# WORK_ROOT 只有在它真的是 MAIN_ROOT 的 linked worktree 時才算專案根：resolve-roots 看到 `.git` 是
# 檔案就採用，子模組與別的 repo 的 worktree 也會中
_ds_root() { # <WORK_ROOT> <MAIN_ROOT> → REPLY
    local g="" m="$2"
    local -a two
    if [ "$1" != "$2" ]; then
        [ -f "$1/.git" ] && IFS= read -r g < "$1/.git"
        g="${g#gitdir: }"; g="${g%$'\r'}"
        if [ -n "$g" ] && command -v cygpath >/dev/null 2>&1; then
            mapfile -t two < <(cygpath -m -l "$g" "$m" 2>/dev/null)   # 兩邊可能一個是 8.3 短檔名
            g="${two[0]:-}"; g="${g%$'\r'}"; m="${two[1]:-}"; m="${m%$'\r'}"
        fi
        _rm_norm_v "$g"; g="${REPLY,,}"
        _rm_norm_v "$m"; m="${REPLY,,}"
        if [[ -n $m && $g == "$m"/.git/worktrees/* ]]; then REPLY="$1"; return 0; fi
    fi
    REPLY="$2"
}

# _ds_fold <實際路徑> → REPLY：正規化，磁碟代號開頭的不分大小寫
_ds_fold() { _rm_norm_v "$1"; if [[ $REPLY =~ ^[a-z]: ]]; then REPLY="${REPLY,,}"; fi; }

# _ds_worktrees <MAIN_ROOT> → _DS_WT：git 登記過、目錄還在的 worktree（分支名含 `/` 時可能在任意深度）
# 還沒解開連結與 8.3 短檔名，_ds_check 會跟目標一起解
_ds_worktrees() {
    local f g
    _DS_WT=()
    for f in "$1"/.git/worktrees/*/gitdir; do
        [ -f "$f" ] && IFS= read -r g < "$f" || continue
        g="${g%$'\r'}"
        [[ $g == ../../../* ]] && g="$1/${g#../../../}"   # worktree.useRelativePaths
        [ -e "$g" ] || continue
        _DS_WT+=("${g%/.git}")
    done
}

# _ds_glob_repo <專案根> <萬用字元樣式> —— 專案根底下符合樣式的目錄是（或含有登記過的）儲存庫、worktree 回 0
_ds_glob_repo() {
    local w IFS=
    [ -n "$2" ] || return 1
    for w in "$1"/$2/.git; do [ -e "$w" ] && return 0; done
    for w in ${_DS_WT[@]+"${_DS_WT[@]}"}; do
        [[ $w == "$1"/* ]] || continue
        w="${w#"$1"/}"; [[ ${w%%/*} == $2 ]] && return 0
    done
    return 1
}

# _ds_check <WORK_ROOT> <MAIN_ROOT> —— 全部目標都在專案內回 0；否則回 1，原因在 _DS_BAD
_ds_check() {
    [ -z "$_DS_BAD" ] || return 1
    if [ "$_DS_N" -gt "$_DS_MAX" ]; then _DS_BAD="目標有 $_DS_N 個，超過 $_DS_MAX 個就不逐一檢查（可以分批刪）"; return 1; fi
    [ "${#_DS_A[@]}" -gt 0 ] || return 0
    local root home="${HOME:-/}" i loc rel w rootbad=0
    local -a real
    _ds_root "$1" "$2"; _rm_norm_v "$REPLY"; root="${REPLY:-/}"
    [ -d "$home" ] || home=/
    _ds_worktrees "$2"
    local -a ask=("$root" "$home" ${_DS_WT[@]+"${_DS_WT[@]}"} "${_DS_A[@]}")
    local nw="${#_DS_WT[@]}"
    if command -v cygpath >/dev/null 2>&1; then
        mapfile -t real < <(readlink -f -- "${ask[@]}" 2>/dev/null | cygpath -m -l -f - 2>/dev/null)
    else
        mapfile -t real < <(readlink -f -- "${ask[@]}" 2>/dev/null)
    fi
    if [ "${#real[@]}" -ne "${#ask[@]}" ]; then _DS_BAD="${_DS_T[0]}：解不出實際位置"; return 1; fi
    _ds_fold "${real[0]%$'\r'}"; root="$REPLY"
    _ds_fold "${real[1]%$'\r'}"; home="$REPLY"
    # 專案根是家目錄或磁碟根時，「專案內」等於什麼都能刪
    if [[ -z $root || $root =~ ^[a-z]:$ || $home/ == "$root"/* ]]; then rootbad=1; fi
    # 登記的位置也留著：worktree 搬到專案外、原處留連結時，解出來的位置比對不到
    for ((i = 0; i < nw; i++)); do
        _ds_fold "${_DS_WT[i]}"; _DS_WT+=("$REPLY")
        _ds_fold "${real[i+2]%$'\r'}"; _DS_WT[i]="$REPLY"
    done
    for i in "${!_DS_A[@]}"; do
        _ds_fold "${real[i+2+nw]%$'\r'}${_DS_R[i]}"; loc="$REPLY"
        [[ $loc == *scratchpad* ]] && _rm_scratch_path "$loc" && continue
        if [ "$rootbad" = 1 ]; then _DS_BAD="專案根目錄是家目錄或磁碟根目錄，分不出專案內外"; return 1; fi
        if [ "$loc" = "$root" ]; then
            if [ "${_DS_F[i]}" = 1 ]; then
                _ds_glob_repo "$root" "${_DS_G[i]}" || continue
                _ds_bad "${_DS_T[i]}" "比對得到別的 git 儲存庫或工作區（worktree）"; return 1
            fi
            _ds_bad "${_DS_T[i]}" "是整個專案根目錄"; return 1
        fi
        case "$loc" in "$root"/*) ;; *) _ds_bad "${_DS_T[i]}" "在專案外面"; return 1 ;; esac
        rel="${loc#"$root"/}"; rel="/${rel,,}/"
        case "$rel" in
            */.git/*) _ds_bad "${_DS_T[i]}" "在 .git 裡"; return 1 ;;
            /.claude/worktrees/*) _ds_bad "${_DS_T[i]}" "是別的工作區（worktree）"; return 1 ;;
            /.claude/) for w in "$root"/.claude/worktrees/*/; do
                           [ -d "$w" ] && { _ds_bad "${_DS_T[i]}" "裡面有別的工作區（worktree）"; return 1; }
                       done ;;
        esac
        for w in ${_DS_WT[@]+"${_DS_WT[@]}"}; do
            [[ $w == "$root"/* ]] || continue
            if [[ $loc/ == "$w"/* || $w == "$loc"/* ]]; then _ds_bad "${_DS_T[i]}" "碰到別的工作區（worktree）"; return 1; fi
        done
        for w in "$loc"/.git "$loc"/*/.git; do
            [ -e "$w" ] && { _ds_bad "${_DS_T[i]}" "裡面有別的 git 儲存庫"; return 1; }
        done
    done
    return 0
}

_ds_ask() { _rm_emit ask "要刪的 $_DS_BAD。請確認。"; }

# _ds_disaster <S/U 開頭的字> —— 根目錄、家目錄、磁碟根（或底下的 `*`）回 0
_ds_disaster() {
    local t="${1:1}" h; t="${t//\\//}"
    [ -n "$t" ] || return 1
    if [ "${1:0:1}" = U ]; then
        case "${t,,}" in '~'|'~/'|'~/*'|'$home'|'$home/'|'$home/*'|'${home}'|'${home}/'|'${home}/*'|'$env:userprofile'|'$env:userprofile/'|'$env:userprofile/*') return 0 ;; esac
    fi
    _rm_is_abs "$t/" || return 1
    [[ $t =~ ^/[A-Za-z](/|$) && ${OSTYPE:-} != msys && ${OSTYPE:-} != cygwin ]] && return 1
    [[ $t == */\* ]] && t="${t%\*}"
    _rm_norm_v "$t"
    [[ -z $REPLY || $REPLY =~ ^[a-z]:$ ]] && return 0
    h="$REPLY"; _rm_norm_v "${HOME:-/}"
    [ "${h,,}" = "${REPLY,,}" ]
}

_ds_deny() { _rm_emit deny "這會遞迴刪除 ${1:1}（根目錄、家目錄或整個磁碟），不執行。真的要刪，請使用者自己在終端機執行。"; }

# _ds_find_filter_end —— `find` 的一個 `-o` 分支結束：每個分支都有篩選條件，整條才算有
_ds_find_filter_end() { [ "$filt" = 1 ] || all=0; filt=0; }

# _ds_find_args <find 之後的字> → del、all（有篩選條件）、paths、follow、gitpat（條件是專挑 .git）、empty（只刪空的）
# 篩選條件只影響「對著專案根刪」：`-name '*.log'` 算；`! -name .git`、`-type f`、`-empty`、`-mtime` 不算
_ds_find_args() {
    local t raw expr=0 want="" neg=0 group=0 filt=0 prune=0
    del=0; all=1; paths=(); follow=0; gitpat=0; empty=0
    for t in "$@"; do
        raw="${t:1}"
        if [ "$want" = skip ]; then want=""; continue; fi
        if [ "$want" = name ]; then
            want=""
            if [ "$neg" = 1 ] || [ "$group" -gt 0 ]; then neg=0; continue; fi
            if [[ $raw =~ (^|/)\\?\.git([/*.]|$) ]] || _ds_hits_git "${raw##*/}"; then gitpat=1; fi
            [ "${t:0:1}" = U ] && [[ $raw == *[\$\`]* ]] && continue
            _ds_filters "$raw" && filt=1
            continue
        fi
        case "$raw" in
            -H|-P|-O*) ;;
            -L|-follow) follow=1 ;;
            -D) want=skip ;;
            -delete) del=1; expr=1 ;;
            -name|-iname|-path|-ipath|-wholename|-regex|-iregex) want=name; expr=1 ;;
            '!'|-not) neg=1; expr=1 ;;
            '(') if [ "$neg" = 1 ] || [ "$group" -gt 0 ]; then group=$((group + 1)); fi; neg=0; expr=1 ;;
            ')') [ "$group" -eq 0 ] || group=$((group - 1)) ;;
            -files0-from) want=skip; expr=1; paths+=('U$(-files0-from 的內容)') ;;
            -empty) [ "$neg" = 1 ] || empty=1; neg=0; expr=1 ;;
            -o|-or|,) _ds_find_filter_end; neg=0; expr=1 ;;
            -prune) prune=1; expr=1 ;;
            -*) neg=0; expr=1 ;;
            *) [ "$expr" = 0 ] && paths+=("$t") ;;
        esac
    done
    _ds_find_filter_end
    [ "$prune" = 1 ] && gitpat=0
    [ "${#paths[@]}" -gt 0 ] || paths=(S.)
}

_ds_find_gate() {
    [[ $1 == *find*-delete* ]] || return 0
    local seg t i at known open=0 del all follow gitpat empty
    local -a toks paths
    _ds_reset "$2"
    while IFS= read -r seg; do
        IFS=$'\t' read -r -a toks <<< "$seg"; toks=("${toks[@]:1}")
        [ "${#toks[@]}" -gt 0 ] || continue
        [ "${toks[0]}" = X ] && { _ds_bad "find … -delete" "引號或 heredoc 沒有配對，判斷不了"; continue; }
        at=-1; known=1
        for i in "${!toks[@]}"; do
            t="${toks[i]}"
            if [[ $t == U*'$('*find*-delete* || $t == U*'`'*find* ]]; then _ds_bad "find … -delete" "寫在 \$(…) 或反引號裡，判斷不了"; fi
            if [ "$at" -lt 0 ]; then
                if [[ ${t:1} == find || ${t:1} == */find ]]; then at=$i
                elif ! [[ $t =~ ^S(then|do|else|elif|if|while|until|!|time|env|command)$ || $t == 'U{' || $t =~ ^[SU][A-Za-z_][A-Za-z0-9_]*= ]]; then known=0; fi
            fi
        done
        if [ "$at" -lt 0 ]; then
            # `find $(…)/x -delete`：括號把 -delete 切到別段
            if [ "$open" = 1 ]; then for t in "${toks[@]}"; do [ "${t:1}" = -delete ] && _ds_bad "find … -delete" "路徑含 \$(…)，判斷不了"; done; fi
            _ds_track "${toks[@]}"; continue
        fi
        _ds_find_args "${toks[@]:at+1}"
        if [ "$del" != 1 ]; then open=1; _ds_track "${toks[@]}"; continue; fi
        if [ "$known" = 0 ]; then _ds_bad "find … -delete" "由 ${toks[0]:1} 執行，判斷不了"; continue; fi
        [ "$follow" = 1 ] && _ds_bad "find -L" "會跟著連結走到別處，判斷不了"
        [ "$gitpat" = 1 ] && _ds_bad "find … -delete" "條件指到 .git"
        for t in "${paths[@]}"; do
            [ "$all$empty" = 00 ] && _ds_disaster "$t" && _ds_deny "$t"
            _ds_add_bash "$t" "$all"
        done
    done < <(_rm_tokenize "$1")
    _ds_check "$3" "$4" || _ds_ask
}

# _ds_add_bash <S/U 開頭的字> <已有篩選條件> —— U 只接受萬用字元造成的，其他展開判斷不了
_ds_add_bash() {
    local raw="${1:1}"
    if [ "${1:0:1}" = S ]; then _ds_add "$raw" "$2" 0
    elif [[ $raw == *[\$\`{}]* || $raw == '~'* ]]; then _ds_bad "$raw" "路徑判斷不了"
    else _ds_add "$raw" "$2" 1; fi
}

# 每段一行：`<管線編號> <段在管線裡的序號>`，之後每個字用 \t 分隔，前綴 S（字面值）／U（含展開）／K（逗號）
# `$x = Get-Location` 等號後面沒加引號的字是指令名，標 U。雙引號與 here-string 裡的 `$(…)` 原文留著，
# 讓 _ds_ps_gate 看得到裡面的刪除。引號、here-string、區塊註解沒收 → 最後多印一段只有 X 的
_ds_ps_tokenize() {
    printf '%s\n' "$1" | awk '
    BEGIN { RS = "\001"; q = "\047"; T = "\t"; np = 1; d = 0; pid[0] = 1; idx[0] = 0; aop = "\tS[-+*/%?]*=$" }
    # 現在的 `=` 是不是指定變數：語句開頭（或 `$a = $b =`、`[string] $a =`）的 `$x`，運算子可以黏在前後
    function assign(   v) {
        v = "(\\[.*\\])?\\$[^\t]*$"
        if (tok ~ ("^" v)) return seg == "" || seg ~ aop || seg ~ /^\t[SU]\[[^\t]*\]$/
        return !hq && tok ~ /^[-+*\/%?]*$/ && (seg ~ ("^(\t[SU]\\[[^\t]*\\])?\t[SU]" v) || seg ~ ("\tS[-+*/%?]*=\t[SU]" v))
    }
    function ft() { if (tok != "" || hq) { gsub(/[\n\t\r]/, " ", tok); if (!hq && seg ~ aop) u = 1; seg = seg T (u ? "U" : "S") tok }; tok = ""; u = 0; hq = 0 }
    function fs() { ft(); if (seg != "") { print pid[d] " " idx[d] seg; piped = 0 }; seg = "" }
    function newpipe() { pid[d] = ++np; idx[d] = 0 }
    {
        s = $0; n = length(s)
        for (i = 1; i <= n; i++) {
            c = substr(s, i, 1); nx = substr(s, i + 1, 1)
            if (st == q) { if (c != q) tok = tok c; else if (nx == q) { tok = tok q; i++ } else st = ""; continue }
            if (st == "\"") {
                if (c == "`") { tok = tok nx; i++; continue }
                if (c == "\"") { if (nx == "\"") { tok = tok c; i++ } else st = ""; continue }
                if (c == "$") u = 1
                if (c == "$" && nx == "(") { k = 0; j = i
                    while (i < n) { i++; e = substr(s, i, 1); if (e == "(") k++; if (e == ")") { k--; if (k == 0) break } }
                    if (k > 0) bad = 1
                    tok = tok substr(s, j, i - j + 1); continue }
                tok = tok c; continue
            }
            if (c == "@" && tok == "" && (nx == q || nx == "\"") && substr(s, i + 2) ~ /^[ \t\r]*\n/) {
                j = index(substr(s, i + 2), "\n" nx "@")
                tok = "HERE"; hq = 1; u = (nx != q)
                if (j == 0) { bad = 1; break }
                body = substr(s, i + 2, j); if (u && body ~ /\$\(/) tok = tok body
                i += j + 3; continue
            }
            if (c == "`") { if (nx == "\n") i++; else if (nx == "\r") i += 2; else { tok = tok nx; i++ }; continue }
            if (c == q || c == "\"") { st = c; hq = 1; continue }
            if (c == "<" && nx == "#") { j = index(substr(s, i + 2), "#>"); if (j == 0) { bad = 1; break }; i += j + 2; continue }
            if (c == "#" && tok == "" && !hq) { j = index(substr(s, i), "\n"); if (j == 0) break; i += j - 2; continue }
            if (c == " " || c == "\t" || c == "\r") { ft(); continue }
            if (c == "\n") { fs(); if (!piped) newpipe(); continue }
            if (c == ";") { fs(); newpipe(); continue }
            if (c == "|") { fs(); if (nx == "|") { i++; newpipe() } else { idx[d]++; piped = 1 }; continue }
            if (c == "&") { if (tok ~ />$/) { tok = tok c; continue }; fs(); if (nx == "&") { i++; newpipe() }; continue }
            if (c == "(" || c == "{") { ft(); if (c == "(" && seg != "") seg = seg T "U("; fs(); d++; newpipe(); continue }
            if (c == ")" || c == "}") { fs(); if (d > 0) { d--; idx[d]++ }; continue }
            if (c == ",") { ft(); if (seg != "") seg = seg T "K,"; continue }
            if (c == "=" && assign()) {
                match(tok, /[-+*\/%?]*$/); op = substr(tok, RSTART); tok = substr(tok, 1, RSTART - 1)
                if (tok != "") { hq = 0; ft() }
                seg = seg T "S" op "="; tok = ""; u = 0; hq = 0; continue
            }
            if (c == "$" && nx == "{") { j = index(substr(s, i), "}"); if (j == 0) { bad = 1; break }; u = 1; tok = tok "$" substr(s, i + 2, j - 3); i += j - 1; continue }
            if (c == "$" || c == "@") u = 1
            tok = tok c
        }
        fs()
        if (st != "" || bad) print "0 0" T "X"
    }'
}

# _ds_ps_args <段裡指令名之後的字> —— Remove-Item 與 Get-ChildItem 共用
# → _PP（路徑，S/U 開頭）、_PL（該路徑不展開萬用字元）、_PF（有篩選條件）、_PR（遞迴）；不認得的參數回 1
_ds_ps_args() {
    _PP=(); _PL=(); _PF=0; _PR=0
    local t raw want=pos last=pos nofilter=0 redir='^[0-9*]*>+(.*)$'
    for t in "$@"; do
        raw="${t:1}"
        if [ "$t" = K, ]; then want="$last"; continue; fi
        if [ "$want" = pos ] && [[ $raw =~ $redir ]]; then [ -n "${BASH_REMATCH[1]}" ] || want=val; continue; fi
        if [ "$want" = pos ] && [[ $raw == -* ]]; then
            case "${raw,,}" in
                -pa*:*|-li*:*|-lp:*|-pspath:*|-fi*:*|-i*:*) return 1 ;;   # 值黏在冒號後面，不拆
                -r|-re|-rec*|-rf|-fr) _PR=1 ;;
                -fo|-forc*|-confirm*|-cf*|-whatif*|-wi*|-verbose*|-vb*|-debug*|-db*) ;;
                -file|-directory|-ad|-af|-hidden|-ah|-name|-system|-readonly) ;;
                -path|-pa|-pat) want=path ;;
                -literalpath|-li*|-lp|-pspath) want=lit ;;
                -filter|-fi|-fil*|-include|-i|-in|-inc*) want=filt ;;
                -exclude|-ex*|-depth|-credential|-stream|-attributes|-erroraction|-ea|-errorvariable|-ev|-warningaction|-wa|-outvariable|-ov) want=val ;;
                -erroraction:*|-ea:*|-warningaction:*|-wa:*) ;;
                *) return 1 ;;
            esac
            continue
        fi
        case "$want" in
            pos|path) _PP+=("$t"); _PL+=(0) ;;
            lit)      _PP+=("$t"); _PL+=(1) ;;
            filt)     _ds_hits_git "$raw" && _ds_bad "$raw" "條件指到 .git"
                      if [ "${t:0:1}" = S ] && _ds_filters "$raw"; then _PF=1; else nofilter=1; fi ;;
        esac
        last="$want"; want=pos
    done
    [ "$nofilter" = 1 ] && _PF=0
    return 0
}

# _ds_ps_subst <字> → REPLY：同一條指令裡用字面值設過一次的 `$p`、`$p\子路徑`
# _pv 是 _ds_ps_gate 的 local -A，靠 bash 動態作用域讀到
_ds_ps_subst() {
    local re='^U\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?([/\\].*)?$' v rest
    if [[ $1 =~ $re ]]; then
        v="${_pv[${BASH_REMATCH[1],,}]:-}"; rest="${BASH_REMATCH[2]}"
        if [[ -n $v && $rest != *'$'* ]]; then REPLY="S$v$rest"; return 0; fi
    fi
    REPLY="$1"
}

_ds_ps_paths() { # 把 _PP 交給 _ds_add
    local i raw
    for i in "${!_PP[@]}"; do
        _ds_ps_subst "${_PP[i]}"; raw="${REPLY:1}"
        [[ ${raw,,} =~ ^(env|variable|function|alias): ]] && continue
        # `\x` 是「目前磁碟」的根目錄起算，hook 不知道目前磁碟是哪個
        if [ "${REPLY:0:1}" = U ] || [[ $raw == '~'* ]] \
           || { [[ $raw == [/\\]* ]] && command -v cygpath >/dev/null 2>&1; }; then
            _ds_bad "$raw" "路徑判斷不了"; continue
        fi
        _ds_add "$raw" "$_PF" $((1 - _PL[i]))
    done
}

# _ds_ps_wrapped <ix> <段的每個字> —— 別的 shell 或 iex 代跑、裡面有刪除 → 判斷不了
# 呼叫前已確定整條指令某處有刪除指令名
_ds_ps_wrapped() {
    local ix="$1" name="${2:1}" t raw; shift 2
    [ "$ix" -gt 0 ] && { _ds_bad "$name" "指令從管線來，判斷不了"; return 0; }
    for t in "$@"; do
        raw="${t:1}"
        if [[ ${raw,,} =~ $_DS_PS_RE || $raw == HERE* ]] || { [ "${t:0:1}" = U ] && [[ ${name,,} == i*ex* ]]; }; then
            _ds_bad "$name … $raw" "由別的指令代跑，判斷不了"; return 0
        fi
    done
}

_DS_PS_RE='(^|[^a-z0-9_-])(remove-item|rm|del|rd|ri|rmdir|erase)([^a-z0-9_-]|$)'

_ds_ps_gate() {
    [[ ${1,,} =~ $_DS_PS_RE ]] || return 0
    local line id ix t name i novars=0 var_re='^U(\[.*\])?\$((script|global|local|private):)?([A-Za-z_][A-Za-z0-9_]*)([+-]?=.*)?$'
    local -a k toks lines
    local -A _pv=() head=() sets=() stage=()
    _ds_reset "$2"
    mapfile -t lines < <(_ds_ps_tokenize "$1")
    # 先數每個變數被設幾次：設超過一次的可能在 if、迴圈裡被改掉，不能代入
    for line in "${lines[@]}"; do
        IFS=$'\t' read -r -a k <<< "$line"
        # 會從別處改掉變數的寫法：整條指令的變數都不代入
        case "${k[1],,}" in s.|sset-variable|snew-variable|sclear-variable|sremove-variable|ssv|snv|sset|sclv|srv|siex|sinvoke-expression) novars=1 ;; esac
        for i in "${!k[@]}"; do
            case "${k[i],,}" in s-ov|s-outvariable|s-pv|s-pipelinevariable) novars=1 ;; esac
            [[ ${k[i]} =~ $var_re ]] || continue
            name="${BASH_REMATCH[4],,}"
            if [ -n "${BASH_REMATCH[5]}" ] || [[ ${k[i+1]:-} =~ ^S([-+*/%?]*=.*|in)$ || ( ${k[i+1]:-} == K, && $i -eq 1 ) || ( $i -gt 1 && ${k[i-1]} == K, && ${k[i+1]:-} == S= ) ]]; then
                sets[$name]=$((${sets[$name]:-0} + 1))
            fi
        done
    done
    for line in "${lines[@]}"; do
        IFS=$'\t' read -r -a k <<< "$line"
        id="${k[0]% *}"; ix="${k[0]#* }"; toks=("${k[@]:1}")
        [ "${#toks[@]}" -gt 0 ] || continue
        [ "${toks[0]}" = X ] && { _ds_bad "Remove-Item" "引號或註解沒有配對，判斷不了"; continue; }
        [ "$ix" = 0 ] && head[$id]="$line"
        for t in "${toks[@]}"; do
            [[ $t == U*'$('* && ${t,,} =~ $_DS_PS_RE ]] && _ds_bad "Remove-Item" "寫在 \$(…) 裡，判斷不了"
        done
        [[ ${toks[0]} == [SU]\[*\] && ${toks[1]:-} == U*\$* ]] && toks=("${toks[@]:1}")
        if [ "${#toks[@]}" -eq 3 ] && [ "${toks[1]}" = S= ] && [ "${toks[2]:0:1}" = S ] && [[ ${toks[0]} =~ $var_re ]]; then
            name="${BASH_REMATCH[4],,}"
            [ "${sets[$name]:-0}" -eq 1 ] && [ "$novars" = 0 ] && _pv[$name]="${toks[2]:1}"
            continue
        fi
        # `$r = Remove-Item …`、`$h.r = …`、`return …`、`. …`：後面照樣是會執行的指令
        while :; do
            if [[ ${toks[0]} == U*\$* && ${toks[1]:-} =~ ^S[-+*/%?]*=$ ]]; then toks=("${toks[@]:2}")
            elif [[ ${toks[0],,} == sreturn || ${toks[0]} == S. ]]; then toks=("${toks[@]:1}")
            else break; fi
            [ "${#toks[@]}" -gt 0 ] || continue 2
        done
        t="${toks[0]:1}"; t="${t##*[/\\]}"; t="${t%.[eE][xX][eE]}"
        # 管線中間換掉目標的（% { … }、Get-Content、select -ExpandProperty）：第一段的路徑不再是要刪的東西
        if [ "$ix" -gt 0 ]; then
            case "${t,,}" in
                where-object|where|\?|sort-object|sort|remove-item|rm|del|rd|ri|rmdir|erase) ;;
                select-object|select) [[ " ${toks[*],,} " == *' s-exp'* || " ${toks[*]} " == *' U'* ]] && stage[$id]="$t" ;;
                *) stage[$id]="$t" ;;
            esac
        fi
        case "${t,,}" in
            cmd|powershell|pwsh|bash|sh|wsl|iex|invoke-expression|start-process|start|saps) _ds_ps_wrapped "$ix" "${toks[@]}" ;;
            set-location|cd|sl|chdir|push-location|pushd)
                if [ "${#toks[@]}" -eq 2 ]; then _ds_ps_subst "${toks[1]}"; _ds_cd "$REPLY"; else _DS_BASE_OK=0; fi ;;
            pop-location|popd) _DS_BASE_OK=0 ;;
            remove-item|rm|del|rd|ri|rmdir|erase)
                if ! _ds_ps_args "${toks[@]:1}"; then _ds_bad "$t" "帶了不認得的參數，判斷不了"; continue; fi
                if [ "$_PR" = 1 ]; then
                    for t in ${_PP[@]+"${_PP[@]}"}; do
                        [[ $t == S'~'* ]] && t="U${t:1}"
                        _ds_disaster "$t" && _ds_deny "$t"
                    done
                fi
                if [ "${#_PP[@]}" -eq 0 ]; then
                    IFS=$'\t' read -r -a k <<< "${head[$id]:-}"
                    name="${k[1]:-}"; name="${name:1}"
                    case "$ix ${name,,}" in
                        0\ *) _ds_bad "Remove-Item" "沒有可判斷的目標"; continue ;;
                        *\ get-childitem|*\ gci|*\ ls|*\ dir|*\ get-item|*\ gi) ;;
                        *) _ds_bad "Remove-Item" "目標從管線來，判斷不了"; continue ;;
                    esac
                    [ -z "${stage[$id]:-}" ] || { _ds_bad "Remove-Item" "目標經過 ${stage[$id]} 換過，判斷不了"; continue; }
                    if ! _ds_ps_args "${k[@]:2}"; then _ds_bad "$name" "帶了不認得的參數，判斷不了"; continue; fi
                    [ "${#_PP[@]}" -gt 0 ] || { _PP=(S.); _PL=(1); }
                fi
                _ds_ps_paths ;;
        esac
    done
    _ds_check "$3" "$4" || _ds_ask
}
