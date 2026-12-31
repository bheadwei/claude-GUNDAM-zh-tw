#!/bin/bash
# pr-gate.sh — 開 PR／MR 前看這條分支有沒有通過 /verify（供 pre-tool-use.sh source）
#
# critical 沒有有效的驗證紀錄 → deny；standard、或看不出等級但改了超過 2 個程式檔 → 只提醒；其他不出聲。
# 一般的 `git push` 不擋：推到 github.com 以外、critical、沒有有效紀錄時，每個 commit 提醒一次。
#
# 判斷不出來一律放行：只有「確定是 critical，而且確定沒有有效紀錄」才擋。因為出錯而放行的會在 hooks.log 留原因。
#
# 切段用 cmd_split 先篩（它會清空引號內容），確定有候選才用 _rm_tokenize／_ds_ps_tokenize 從
# 原始指令取路徑、分支、push option 的值；cmd_split 是 bash 語法，PowerShell 直接走後者。
#
# 用法：
#   pr_gate <工具> <指令> <cwd> <WORK_ROOT> <MAIN_ROOT>   # 要擋時自行輸出 deny JSON 並 exit 0
#   pr_gate_notice                                        # 確定沒有別的輸出之後才呼叫，印出存著的提醒
#
# 逃生門：PR_GATE=off。管不到的開法見 context/decisions/KNOWN-GAPS.md

declare -F cmd_split >/dev/null 2>&1 || source "${BASH_SOURCE[0]%/*}/cmd-segments.sh" 2>/dev/null || true
declare -F _rm_tokenize >/dev/null 2>&1 || source "${BASH_SOURCE[0]%/*}/rm-state-gate.sh" 2>/dev/null || true
declare -F _ds_ps_tokenize >/dev/null 2>&1 || source "${BASH_SOURCE[0]%/*}/delete-scope.sh" 2>/dev/null || true

# 執行時產物排除清單：跟 commands/verify.md「記下這次驗證」逐字相同（唯一來源在那裡，測試會比對）
SCOPE=(':(top)' ':(top,exclude).claude/taskmaster-data' ':(top,exclude).claude/context' ':(top,exclude).claude/coordination' ':(top,exclude).claude/qa-history')

PR_NOTICE="" PR_NOTICE_SHA="" PR_NOTICE_FILE=""

# 以下函式的「字」沿用 _rm_tokenize 的格式：S 開頭是字面值，U 開頭含展開、內容判斷不了

# 訊息不放 remote 網址（可能帶憑證）
_prg_log() { declare -F log >/dev/null 2>&1 && log "pr gate: $1"; return 0; }

# _prg_join <目錄> <字> → REPLY：cd 或 -C 之後的目錄；判斷不了是空字串
_prg_join() {
    local t="${2:1}"
    REPLY=""
    [ "${2:0:1}" = S ] && [ -n "$t" ] && [[ $t != -* && $t != '~'* ]] || return 0
    t="${t//\\//}"
    if [[ $t == /* || $t =~ ^[A-Za-z]:/ ]]; then REPLY="$t"
    elif [ -n "$1" ]; then REPLY="$1/$t"; fi
}

# _prg_root <目錄> → REPLY：checkout 的根目錄，REPLY2：共用的 git 目錄（同一個 repo 的 worktree 都相同）
_prg_root() {
    local d="${1//\\//}" g=""
    REPLY="" REPLY2=""
    [ -d "$d" ] || return 1
    [[ $d == *..* ]] && { d=$(cd "$d" 2>/dev/null && pwd) || return 1; }
    while [ ! -e "$d/.git" ]; do
        [[ $d == */* ]] || return 1
        d="${d%/*}"
        [ -n "$d" ] || return 1
    done
    REPLY="$d" REPLY2="$d/.git"
    [ -f "$d/.git" ] || return 0
    IFS= read -r g < "$d/.git" || true
    g="${g#gitdir: }"; g="${g%$'\r'}"
    [[ $g == /* || $g =~ ^[A-Za-z]:/ ]] || g="$d/$g"
    REPLY2="${g%/worktrees/*}"
}

# _prg_opts <會吃值的短旗標> <會吃值的長旗標> <字>… → _ON（旗標名）、_OV（值）、_PS（其他字）
_prg_opts() {
    local sv="$1" lv=" $2 " t raw ch v
    shift 2
    _ON=() _OV=() _PS=()
    while [ $# -gt 0 ]; do
        t="$1"; raw="${t:1}"; shift
        if [[ $raw =~ ^[0-9]*[\<\>]+(.*)$ ]]; then
            [ -z "${BASH_REMATCH[1]}" ] && [ $# -gt 0 ] && shift
            continue
        fi
        case "$raw" in
            --) _PS+=("$@"); return 0 ;;
            --*=*) _ON+=("${raw%%=*}"); _OV+=("${t:0:1}${raw#*=}") ;;
            --*)
                v=S
                [[ $lv == *" $raw "* ]] && [ $# -gt 0 ] && { v="$1"; shift; }
                _ON+=("$raw"); _OV+=("$v") ;;
            -?*)
                raw="${raw#-}"
                while [ -n "$raw" ]; do
                    ch="${raw:0:1}"; raw="${raw:1}"; v=S
                    if [[ $sv == *"$ch"* ]]; then
                        if [ -n "$raw" ]; then v="${t:0:1}${raw#=}"; raw=""
                        elif [ $# -gt 0 ]; then v="$1"; shift; fi
                    fi
                    _ON+=("-$ch"); _OV+=("$v")
                done ;;
            *) _PS+=("$t") ;;
        esac
    done
}

# _prg_lead <字>… → REPLY：真正執行的字是第幾個（略過 X=1、env、sudo、timeout 60、then、$url = 這類前綴）
_prg_lead() {
    local -a w=("$@")
    local n=$# i=0 raw
    while [ "$i" -lt "$n" ]; do
        raw="${w[i]:1}"
        case "$raw" in
            [A-Za-z_]*=*|'$'*|=|then|do|else|if|elif|while|until|'!'|'{') i=$((i + 1)) ;;
            env|time|nice|nohup|command|exec|timeout|sudo|winpty)
                i=$((i + 1))
                while [ "$i" -lt "$n" ] && [[ ${w[i]:1} == -* ]]; do
                    case "$raw:${w[i]:1}" in
                        sudo:-[ughpCDRrTt]|env:-[uC]|nice:-n|timeout:-[ks]|exec:-a) i=$((i + 2)) ;;
                        *) i=$((i + 1)) ;;
                    esac
                done
                [ "$raw" = timeout ] && i=$((i + 1)) ;;
            *) break ;;
        esac
    done
    REPLY=$i
}

# _prg_source <字> → REPLY：來源分支；空字串＝目前分支。判斷不了回 1
_prg_source() {
    local t="${1:1}"
    REPLY=""
    if [ "${1:0:1}" = U ]; then
        case "$t" in
            '$(git branch --show-current)'|'$(git rev-parse --abbrev-ref HEAD)'|'$(git symbolic-ref --short HEAD)') return 0 ;;
        esac
        return 1
    fi
    t="${t#refs/heads/}"
    case "$t" in HEAD|@) t="" ;; esac
    REPLY="$t"
}

_prg_deny() {
    _prg_log deny
    jq -n --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
    exit 0
}

pr_gate_notice() {
    [ -n "$PR_NOTICE" ] || return 0
    [ -n "$PR_NOTICE_FILE" ] && printf '%s\n' "$PR_NOTICE_SHA" >> "$PR_NOTICE_FILE" 2>/dev/null
    jq -n --arg m "$PR_NOTICE" '{systemMessage: $m, hookSpecificOutput: {hookEventName: "PreToolUse", additionalContext: $m}}' 2>/dev/null || true
}

# _prg_refs <root> <目標分支或空> <來源分支或空> → _BASE、_SRC（commit，找不到是空字串）、_TAG（來源其實是 tag）
_prg_refs() {
    local line ref sha oh="" om="" lm="" ob="" lb="" ls="" os="" tg=""
    while read -r sha ref; do
        ref="${ref%$'\r'}"
        [ "$ref" = refs/remotes/origin/HEAD ] && oh="$sha"
        [ "$ref" = refs/remotes/origin/main ] && om="$sha"
        [ "$ref" = refs/heads/main ] && lm="$sha"
        [ -n "$2" ] && [ "$ref" = "refs/remotes/origin/$2" ] && ob="$sha"
        [ -n "$2" ] && [ "$ref" = "refs/heads/$2" ] && lb="$sha"
        [ -n "$3" ] && [ "$ref" = "refs/heads/$3" ] && ls="$sha"
        [ -n "$3" ] && [ "$ref" = "refs/remotes/origin/$3" ] && os="$sha"
        [ -n "$3" ] && [ "$ref" = "refs/tags/$3" ] && tg=1
    done < <(git -C "$1" for-each-ref --format='%(objectname) %(refname)' \
        refs/remotes/origin/HEAD refs/remotes/origin/main refs/heads/main \
        ${2:+"refs/remotes/origin/$2" "refs/heads/$2"} \
        ${3:+"refs/heads/$3" "refs/remotes/origin/$3" "refs/tags/$3"} 2>/dev/null)
    if [ -n "$2" ]; then _BASE="${ob:-$lb}"; else _BASE="${oh:-${om:-$lm}}"; fi
    _SRC="${ls:-$os}"; _TAG=""
    [ -z "$ls" ] && _TAG="$tg"
    return 0
}

# _prg_worktree_of <root> <分支> → REPLY：checkout 著這條分支的目錄，沒有就是空字串
_prg_worktree_of() {
    local l dir=""
    REPLY=""
    while IFS= read -r l; do
        l="${l%$'\r'}"
        case "$l" in
            "worktree "*) dir="${l#worktree }" ;;
            "branch refs/heads/$2") [ -d "$dir" ] && REPLY="$dir"; return 0 ;;
        esac
    done < <(git -C "$1" worktree list --porcelain 2>/dev/null)
}

# _prg_verified <root> <來源 commit> —— 有有效的驗證紀錄回 0；沒有時 _WHY 寫差在哪
_prg_verified() {
    local l="" sha result clean suite out f n=0
    local re='^sha=([0-9a-f]+) result=([A-Z]+) clean=([a-z]+) suite=([a-z]+)( |$)'
    [ -f "$1/.claude/taskmaster-data/.last-verify" ] && { IFS= read -r l < "$1/.claude/taskmaster-data/.last-verify" || true; }
    l="${l%$'\r'}"
    if ! [[ $l =~ $re ]]; then _WHY="沒有驗證紀錄"; return 1; fi
    sha="${BASH_REMATCH[1]}" result="${BASH_REMATCH[2]}" clean="${BASH_REMATCH[3]}" suite="${BASH_REMATCH[4]}"
    [ "$result" = PASS ] || { _WHY="上次 /verify 的結果是 $result"; return 1; }
    [ "$clean" = yes ] || { _WHY="上次 /verify 時工作區有還沒 commit 的改動（clean=$clean）"; return 1; }
    case "$suite" in
        full|changed) ;;
        partial) [ -f "$1/.git" ] || { _WHY="上次 /verify 只跑了部分測試（suite=partial）"; return 1; } ;;
        *) _WHY="上次 /verify 的測試範圍不明（suite=$suite）"; return 1 ;;
    esac
    [ "$sha" = "$2" ] && return 0
    out=$(git -C "$1" -c core.quotepath=off diff --name-only --no-renames "$sha" "$2" -- "${SCOPE[@]}" 2>/dev/null) \
        || { _WHY="上次驗證的 commit ${sha:0:7} 已經不在這個 repo 裡"; return 1; }
    [ -n "$out" ] || return 0
    _WHY="驗證之後又改了："
    while IFS= read -r f; do
        n=$((n + 1))
        [ "$n" -le 5 ] && _WHY="$_WHY
   - $f"
    done <<< "$out"
    [ "$n" -gt 5 ] && _WHY="$_WHY
   （共 $n 個檔）"
    return 1
}

# _prg_plan_done —— _prg_level 讀完一份 plan 時呼叫，靠動態作用域讀它的 local
_prg_plan_done() {
    local rank=0 id re
    case "$p_mode" in quick) rank=1 ;; standard) rank=2 ;; critical) rank=3 ;; esac
    [ "$rank" -gt "$_LV" ] || return 0
    if [[ $plans == *$'\n'"$path"$'\n'* && $p_status != *⏳* ]]; then
        _LV=$rank; _FROM="${path#.claude/taskmaster-data/} 的 mode: $p_mode"; return 0
    fi
    # 純數字的編號在 commit 訊息裡分不出是不是任務編號
    [[ $p_wbs =~ ^[A-Za-z0-9._-]*[^0-9][A-Za-z0-9._-]*$ && $p_wbs != none ]] || return 0
    [ "$have_msgs" = 1 ] || {
        have_msgs=1
        msgs=$(git -C "$root" log --format=%B "$_BASE..$src" 2>/dev/null) || { msgs=""; _prg_log "git log 失敗，commit 訊息不列入等級判斷"; }
    }
    [[ $msgs == *"$p_wbs"* ]] || return 0
    id="${p_wbs//./[.]}"
    re="(^|[^A-Za-z0-9.])$id(\$|[^A-Za-z0-9.]|[.](\$|[^A-Za-z0-9]))"
    [[ $msgs =~ $re ]] && { _LV=$rank; _FROM="commit 訊息提到 $p_wbs，對應 ${path#.claude/taskmaster-data/} 的 mode: $p_mode"; }
    return 0
}

# _prg_level <root> <來源 commit> <來源是不是目前分支 0/1>
# → _LV（0 看不出來／1 quick／2 standard／3 critical）、_FROM（從哪裡判的）、_NCODE（改了幾個程式檔）。判斷不了回 1
_prg_level() {
    local root="$1" src="$2" files f plans=$'\n' l path="" cur text fence=0
    local p_mode="" p_status="" p_wbs="" msgs="" have_msgs=0 mf m="" now mtime out rc=0
    local re='^(mode|status|wbs_task):[[:space:]]*["'\'']?([^"'\''#]*)'
    _LV=0 _FROM="" _NCODE=0
    files=$(git -C "$root" -c core.quotepath=off diff --name-only --no-renames "$_BASE...$src" 2>/dev/null) \
        || { _prg_log "git diff 失敗（shallow clone 或沒有共同起點），放行"; return 1; }
    while IFS= read -r f; do
        case "$f" in
            .claude/taskmaster-data/plans/*.md) plans="$plans$f"$'\n' ;;
            ''|*.md|.claude/taskmaster-data/*|.claude/context/*|.claude/coordination/*|.claude/qa-history/*) ;;
            *) _NCODE=$((_NCODE + 1)) ;;
        esac
    done <<< "$files"

    # 一次讀完所有 plan 的 frontmatter；`---` 一起抓，才分得出內文裡的 mode:
    out=$(git -C "$root" -c core.quotepath=off -c grep.column=false grep --no-color -n -E \
        -e '^(mode|status|wbs_task):' -e '^---[[:space:]]*$' "$src" -- '.claude/taskmaster-data/plans/*.md' 2>/dev/null) || rc=$?
    [ "$rc" -le 1 ] || _prg_log "git grep 失敗（結束碼 $rc），plan 不列入等級判斷"
    while IFS= read -r l; do
        l="${l%$'\r'}"; l="${l#*:}"; cur="${l%%:*}"; l="${l#*:}"; text="${l#*:}"
        if [ "$cur" != "$path" ]; then
            [ -n "$path" ] && _prg_plan_done
            path="$cur" fence=0 p_mode="" p_status="" p_wbs=""
            [ "${l%%:*}" = 1 ] || fence=2
        fi
        if [[ $text == ---* ]]; then fence=$((fence + 1)); continue; fi
        [ "$fence" -eq 1 ] && [[ $text =~ $re ]] || continue
        m="${BASH_REMATCH[2]}"; m="${m%"${m##*[![:space:]]}"}"
        case "${BASH_REMATCH[1]}" in mode) p_mode="$m" ;; status) p_status="$m" ;; wbs_task) p_wbs="$m" ;; esac
    done <<< "$out"
    [ -n "$path" ] && _prg_plan_done

    mf="$root/.claude/taskmaster-data/.current-task-mode"
    if [ "$3" = 1 ] && [ "$_LV" -lt 3 ] && [ -s "$mf" ]; then
        IFS= read -r m < "$mf" || true
        m="${m//[[:space:]]/}"
        printf -v now '%(%s)T' -1
        mtime=$(stat -c %Y "$mf" 2>/dev/null || stat -f %m "$mf" 2>/dev/null) || mtime=0
        if [ $(((now - mtime) / 3600)) -lt "${TASKMODE_TTL_HOURS:-8}" ]; then
            case "$m" in
                critical) _LV=3; _FROM=".current-task-mode 是 critical" ;;
                standard) [ "$_LV" -lt 2 ] && { _LV=2; _FROM=".current-task-mode 是 standard"; } ;;
                quick) [ "$_LV" -lt 1 ] && _LV=1 ;;
            esac
        fi
    fi
    [ "$_LV" -eq 0 ] && [ "$_NCODE" -gt 2 ] && { _LV=2; _FROM="看不出等級，但改了 $_NCODE 個程式檔"; }
    return 0
}

# _prg_github <root> <目前分支> <指令給的 remote 或空> —— remote 是 github.com、或沒有 remote 回 0
# 網址可能帶憑證，只拿來取主機名，不進訊息也不寫 log
_prg_github() {
    local k v name="$3" def="" bpush="" brem="" u=""
    local -A url=() purl=()
    if [[ $name == *://* || $name == *:* || $name == */* ]]; then u="$name"
    else
        while read -r k v; do
            v="${v%$'\r'}"
            case "$k" in
                remote.pushdefault) def="$v" ;;
                remote.*.url) k="${k#remote.}"; k="${k%.url}"; url[$k]="${url[$k]:-$v}" ;;
                remote.*.pushurl) k="${k#remote.}"; k="${k%.pushurl}"; purl[$k]="${purl[$k]:-$v}" ;;
                "branch.$2.pushremote") bpush="$v" ;;
                "branch.$2.remote") brem="$v" ;;
            esac
        done < <(git -C "$1" config --get-regexp '^(remote|branch)\.' 2>/dev/null)
        [ -n "$name" ] || name="${bpush:-${def:-${brem:-origin}}}"
        u="${purl[$name]:-${url[$name]:-}}"
    fi
    [ -n "$u" ] || return 0
    if [[ $u == *://* ]]; then u="${u#*://}"; u="${u%%/*}"; u="${u##*@}"; u="${u%%:*}"
    else u="${u%%:*}"; u="${u##*@}"; fi
    case "$u" in [Gg]it[Hh]ub.com|ssh.github.com) return 0 ;; esac
    return 1
}

# _prg_check <create|push> <目錄> <目標分支的字或空> <來源的字或空> <前面有會產生 commit 的指令 0/1> [remote 的字]
# common 是 pr_gate 的 local，靠動態作用域讀到
_prg_check() {
    local kind="$1" pre="$5" root base="" src_name="" head="" branch="" src here=1 warned="" verified=0 next name where
    [ -n "$2" ] && _prg_root "$2" || return 0
    root="$REPLY" where="$REPLY"
    [ "$REPLY2" -ef "$common" ] || return 0
    [ "${3:0:1}" = S ] && { base="${3:1}"; base="${base#refs/heads/}"; }   # `--base "$BASE"` 讀不到值，當成沒指定
    if [ -n "$4" ]; then _prg_source "$4" || return 0; src_name="$REPLY"; fi

    { IFS= read -r head; IFS= read -r branch; } < <(git -C "$root" rev-parse HEAD --abbrev-ref HEAD 2>/dev/null)
    head="${head%$'\r'}" branch="${branch%$'\r'}"
    [ -n "$branch" ] || { _prg_log "讀不到目前的 commit，放行"; return 0; }
    [ "$src_name" = "$branch" ] && src_name=""
    src="$head"
    if [ -n "$src_name" ]; then
        here=0
        _prg_refs "$root" "$base" "$src_name"
        [ -z "$_TAG" ] || return 0
        [ -n "$_SRC" ] || { _prg_log "找不到來源分支 $src_name，放行"; return 0; }
        src="$_SRC"
    fi

    if [ "$kind" = push ]; then
        [ "${6:0:1}" != U ] || return 0
        warned="$root/.claude/taskmaster-data/.pr-gate-warned"
        [ "$pre" = 0 ] && [ -f "$warned" ] && [[ $(<"$warned") == *"$src"* ]] && return 0
        _prg_github "$root" "$branch" "${6:1}" && return 0
    fi

    [ "$here" = 1 ] || pre=0
    if [ "$here" = 0 ]; then _prg_worktree_of "$root" "$src_name"; where="$REPLY"; fi
    _WHY=""
    _prg_verified "${where:-$root}" "$src" && verified=1
    [ "$verified" = 1 ] && [ "$pre" = 0 ] && return 0
    [ "$here" = 1 ] && _prg_refs "$root" "$base" ""
    [ -n "$_BASE" ] || { _prg_log "找不到目標分支 ${base:-（origin/HEAD、main 都沒有）}，放行"; return 0; }
    _prg_level "$root" "$src" "$here" || return 0
    [ "$_NCODE" -gt 0 ] || [ "$pre" = 1 ] || return 0
    name="${src_name:-$branch}"

    if [ "$kind" = push ]; then
        [ "$_LV" -eq 3 ] || return 0
        PR_NOTICE="分支 $name 是 critical（$_FROM），還沒有通過的驗證；開 MR 前先跑 \`/verify pre-pr\`。這次推送不受影響。"
        PR_NOTICE_SHA="$src" PR_NOTICE_FILE="$warned"
        return 0
    fi
    if [ "$pre" = 1 ]; then
        _WHY="${_WHY:+$_WHY；而且}同一條指令前面還有 git commit／merge 這類指令，檢查時看不到新的 commit，請拆成兩步：先 commit，再單獨開 PR／MR"
    fi
    case "$_LV" in
        2)  PR_NOTICE="分支 $name 沒有有效的驗證紀錄就開了 PR／MR（standard：$_FROM）。差在：$_WHY
請告訴使用者，並建議補跑 \`/verify\`。"
            return 0 ;;
        3)  ;;
        *)  return 0 ;;
    esac
    if [ -n "$where" ]; then where="在 $where"; else where="在 $root 切到 $name 之後"; fi
    next="1. $where 跑 \`/verify pre-pr\`；有還沒 commit 的改動先 commit 再跑
2. PASS 之後重試同一條指令。走 \`/pr\` 會連把關鏈一起做"
    [ "$pre" = 1 ] && next="1. $where 先單獨 commit，再跑 \`/verify pre-pr\`
2. PASS 之後單獨跑開 PR／MR 的那段。走 \`/pr\` 會連把關鏈一起做"
    _prg_deny "⛔ 分支 $name 是 critical，還沒有有效的驗證紀錄，不能開 PR／MR（草稿也一樣）。

判成 critical 的依據：$_FROM
差在：$_WHY

下一步：
$next
3. 覺得等級判錯 → 請使用者決定，不要自己改 mode 或關掉這道檢查

（關閉：設定檔 env 的 PR_GATE=off，重開 session 生效；立即生效的是 /suggest-mode off）"
}

# _prg_restores <git checkout 之後的字>… —— 確定只是還原檔案、沒有換分支回 0
_prg_restores() {
    local k
    for ((k = 1; k < $#; k++)); do [ "${!k}" = S-- ] && return 0; done    # `--` 後面還有字：一定是路徑
    _prg_opts bB "--orphan --conflict --pathspec-from-file" "$@"
    for k in ${_ON[@]+"${_ON[@]}"}; do
        case "$k" in -b|-B|--orphan|-t|--track|-d|--detach) return 1 ;; esac
    done
    [ "${#_PS[@]}" -ge 2 ] || [ "${_PS[0]:-}" = S. ]
}

# _prg_expand <_rm_tokenize 的輸出> <原始指令> → REPLY：雙引號裡的 `$(…)` 會執行，但切字後整串是一個字。
# 從原始指令把裡面的內容另外切段，插在它所在的那一段前面，深度往內加
_prg_expand() {
    local line rest head t l d out="" i=0 j used=" " stop=$'\n\t"\')\\'
    local -a w subs=()
    REPLY="$1"
    [[ $1 == *$'\tU'*'$('* ]] || return 0
    rest="$2"
    while [[ $rest == *'$('* ]]; do
        head="${rest%%'$('*}"; rest="${rest#*'$('}"
        [[ $head == *'\' ]] || subs+=("$rest")
    done
    while IFS= read -r line; do
        IFS=$'\t' read -r -a w <<< "$line"
        for t in ${w[@]+"${w[@]:1}"}; do
            [[ $t == U*'$('* && ( $t =~ $re_cli || $t =~ $re_push ) ]] || continue
            for ((j = 0; j < ${#subs[@]}; j++)); do
                head="${subs[j]%%["$stop"]*}"
                [[ $used != *" $j "* && $t == *'$('"$head"* ]] || continue
                used="$used$j "
                # 前面補 `(`：回到深度 0 就是這個 `$(…)` 收尾了
                while IFS= read -r l; do
                    d="${l%%$'\t'*}"; d="${d#D}"
                    [ "$d" -gt 0 ] || break
                    i="${w[0]#D}"
                    out="${out}D$((i + d))"$'\t'"${l#*$'\t'}"$'\n'
                done < <(_rm_tokenize "(${subs[j]}")
            done
        done
        out="$out$line"$'\n'
    done <<< "$1"
    REPLY="$out"
}

pr_gate() {
    local tool="$1" cmd="$2" start="${3:-$4}" common toks line segs
    local re_cli='(gh|glab|gh\.exe|glab\.exe|""|'"''"')[[:space:]]([^'$'\n'']*[[:space:]])?(pr|mr)[[:space:]]([^'$'\n'']*[[:space:]])?(create|new)([^[:alnum:]_-]|$)'
    local re_push='git(\.exe)?[[:space:]]([^'$'\n'']*[[:space:]])?push([^[:alnum:]_-]|$)'
    [ "${PR_GATE:-on}" = off ] && return 0
    declare -F _rm_tokenize >/dev/null 2>&1 && declare -F cmd_split >/dev/null 2>&1 && declare -F _ds_ps_tokenize >/dev/null 2>&1 \
        || { _prg_log "切字函式載入失敗，放行"; return 0; }
    command -v git >/dev/null 2>&1 || return 0
    _prg_root "$5" || return 0
    common="$REPLY2"

    if [ "$tool" = PowerShell ]; then
        toks=$(_ds_ps_tokenize "$cmd")
    else
        segs=$'\n'"${CMD_SEGS-}"
        if [[ $segs != *$'\ngit push'* ]]; then
            segs=$(cmd_split "${cmd//$'\\\n'/ }")
            # 雙引號裡的 `$(…)` 被 cmd_split 清掉了，看原始指令
            [[ $cmd == *'$('* ]] && segs="$segs"$'\n'"${cmd//$'\\\n'/ }"
            [[ $segs =~ $re_cli || $segs =~ $re_push ]] || return 0
        fi
        toks=$(_rm_tokenize "$cmd")
    fi
    toks="${toks//$'\r'/}"
    [[ $toks == *$'\tX' ]] && { _prg_log "引號或 heredoc 沒配對，判斷不了，放行"; return 0; }
    if [ "$tool" != PowerShell ]; then _prg_expand "$toks" "$cmd"; toks="$REPLY"; fi

    # 括號裡的 cd 出了括號就不算，所以每一層各記一個目錄
    local -a w dirs=("$start") pushes=() pushdirs=() pushremotes=() pushpre=()
    local depth last=0 k i name pre=0 created=0 gdir j sub base src mr n v switched=0
    local -a _ON _OV _PS refs
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        IFS=$'\t' read -r -a w <<< "$line"
        depth=0
        [[ ${w[0]} == D* ]] && depth="${w[0]#D}"
        for ((k = last + 1; k <= depth; k++)); do dirs[k]="${dirs[last]}"; done
        last=$depth
        [ "${#w[@]}" -gt 1 ] || continue
        w=("${w[@]:1}")
        _prg_lead "${w[@]}"; i=$REPLY
        [ "$i" -lt "${#w[@]}" ] || continue
        name="${w[i]:1}"; name="${name//\\//}"; name="${name##*/}"; name="${name%.exe}"
        case "$name" in
            cd|chdir|sl|pushd|[Ss]et-[Ll]ocation|[Pp]ush-[Ll]ocation)
                for ((j = i + 1; j < ${#w[@]}; j++)); do
                    case "${w[j]:1}" in --|-P|-L|-[Pp]ath|-[Ll]iteral[Pp]ath) ;; *) break ;; esac
                done
                _prg_join "${dirs[depth]}" "${w[j]:-U}"; dirs[depth]="$REPLY" ;;
            popd|[Pp]op-[Ll]ocation) dirs[depth]="" ;;
            gh|glab)
                if [ "$name" = gh ]; then
                    _prg_opts aBbFHlmprTtR "--assignee --attach --base --body --body-file --head --label --milestone --project --recover --reviewer --template --title --repo" ${w[@]+"${w[@]:i+1}"}
                    sub=pr
                else
                    _prg_opts adHlmisbtR "--assignee --attach --description --description-file --head --label --merge-after --milestone --related-issue --reviewer --source-branch --target-branch --template --title --repo" ${w[@]+"${w[@]:i+1}"}
                    sub=mr
                fi
                [ "${_PS[0]:-}" = "S$sub" ] || continue
                case "${_PS[1]:-}" in Screate|Snew) ;; *) continue ;; esac
                base="" src=""
                for k in ${_ON[@]+"${!_ON[@]}"}; do
                    case "$sub ${_ON[k]}" in
                        *" --help"|*" -h"|*" --dry-run") continue 2 ;;
                        "pr --base"|"pr -B"|"mr --target-branch"|"mr -b") base="${_OV[k]}" ;;
                        "pr --head"|"pr -H"|"mr --source-branch"|"mr -s") src="${_OV[k]}" ;;
                    esac
                done
                [ "${src:0:1}" = S ] && { src="${src:1}"; src="S${src##*:}"; }      # gh 的 `使用者:分支`
                [ "$switched" = 0 ] || { _prg_log "同一條指令前面可能換了分支，放行"; continue; }
                created=1
                _prg_check create "${dirs[depth]}" "$base" "$src" "$pre" ;;
            git)
                gdir="${dirs[depth]}"
                for ((j = i + 1; j < ${#w[@]}; j++)); do
                    case "${w[j]:1}" in
                        -C) j=$((j + 1)); _prg_join "$gdir" "${w[j]:-U}"; gdir="$REPLY" ;;
                        --git-dir|--work-tree) j=$((j + 1)); gdir="" ;;
                        --git-dir=*|--work-tree=*) gdir="" ;;
                        -c|--namespace|--config-env|--attr-source|--super-prefix) j=$((j + 1)) ;;
                        -*) ;;
                        *) break ;;
                    esac
                done
                case "${w[j]:-}" in
                    Scommit|Smerge|Srebase|Scherry-pick|Spull) pre=1; continue ;;
                    Sswitch) switched=1; continue ;;
                    Scheckout) _prg_restores ${w[@]+"${w[@]:j+1}"} || switched=1; continue ;;
                    Spush) ;;
                    *) continue ;;
                esac
                _prg_opts o "--push-option --repo --receive-pack --exec" ${w[@]+"${w[@]:j+1}"}
                base="" mr=0 v=""
                for k in ${_ON[@]+"${!_ON[@]}"}; do
                    case "${_ON[k]}" in
                        --dry-run|-n|--help|-h|--delete|-d) continue 2 ;;
                        --tags) v=tags ;;
                        -o|--push-option)
                            case "${_OV[k]:1}" in
                                merge_request.create|merge_request.create=*) mr=1 ;;
                                merge_request.target=*) base="${_OV[k]:0:1}${_OV[k]#*=}" ;;
                            esac ;;
                    esac
                done
                [ "$switched" = 0 ] || { _prg_log "同一條指令前面可能換了分支，放行"; continue; }
                refs=()
                for ((k = 1; k < ${#_PS[@]}; k++)); do
                    src="${_PS[k]}"
                    [ "$src" = Stag ] && { k=$((k + 1)); continue; }
                    [ "${src:0:1}" = S ] && { src="${src:1}"; src="${src#+}"; src="S${src%%:*}"; }
                    case "$src" in S|Srefs/tags/*) ;; *) refs+=("$src") ;; esac
                done
                n=${#refs[@]}
                if [ "$n" -eq 0 ]; then
                    [ "${#_PS[@]}" -le 1 ] && [ "$v" != tags ] || continue
                    refs=(S)
                fi
                for src in "${refs[@]}"; do
                    [ "$src" = S ] && src=""
                    if [ "$mr" = 1 ]; then
                        created=1
                        _prg_check create "$gdir" "$base" "$src" "$pre"
                    else
                        pushes+=("$src"); pushdirs+=("$gdir"); pushremotes+=("${_PS[0]:-S}"); pushpre+=("$pre")
                    fi
                done ;;
        esac
    done <<< "$toks"

    # 同一條指令真的有開 PR／MR 時，結論已經在上面講了
    [ "$created" = 0 ] || return 0
    for k in ${pushes[@]+"${!pushes[@]}"}; do
        [ -z "$PR_NOTICE" ] || break
        _prg_check push "${pushdirs[k]}" "" "${pushes[k]}" "${pushpre[k]}" "${pushremotes[k]}"
    done
    return 0
}
