#!/usr/bin/env bash
# gd.sh — 把模板裝到新專案、更新到既有專案
#
# 內容一律從模板的 origin/main 取，不從工作區取。
# 語法限 bash 3.2（macOS 內建）。

set -euo pipefail

# 從 git hook 執行時會帶 GIT_DIR，它蓋過 git -C，會操作到別的 repo
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)

usage() {
    cat <<'EOF'
用法：
  gd [<專案路徑>] [--dry-run] [--yes] [--offline] [--take <檔案>]...
  gd --setup [--name <別名>] [--offline]
EOF
}

die() { echo "❌ $*" >&2; exit 1; }
# 給使用者照貼的指令用
quote() { printf "'%s'" "$(printf '%s' "$1" | LC_ALL=C sed "s/'/'\\\\''/g")"; }

SETUP=0; DRY_RUN=0; YES=0; OFFLINE=0; SHALLOW=0
DEST_ARG=""
TAKE_ARGS=()
SETUP_ARGS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --setup)   SETUP=1 ;;
        --dry-run) DRY_RUN=1 ;;
        --yes)     YES=1 ;;
        --offline) OFFLINE=1 ;;
        --take|--name)
            [ $# -ge 2 ] || { usage >&2; die "$1 後面要接值"; }
            if [ "$1" = --take ]; then TAKE_ARGS+=(--take "$2"); else SETUP_ARGS+=(--name "$2"); fi
            shift ;;
        -*) usage >&2; die "不認得的選項：$1" ;;
        *)
            [ -z "$DEST_ARG" ] || { usage >&2; die "只能給一個專案路徑"; }
            DEST_ARG="$1" ;;
    esac
    shift
done
if [ "$SETUP" = 1 ]; then
    [ -z "$DEST_ARG" ] && [ "$DRY_RUN$YES" = 00 ] && [ ${#TAKE_ARGS[@]} -eq 0 ] \
        || { usage >&2; die "--setup 只能搭配 --name、--offline"; }
else
    [ ${#SETUP_ARGS[@]} -eq 0 ] || { usage >&2; die "--name 只用於 --setup"; }
fi

posix_path() {
    if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi
}

# 不用 git -C：路徑含單引號或方括號時，Git Bash 不會轉成 Windows 格式，git 會找不到
git_in() { (CDPATH="" cd -- "$1" && shift && git "$@"); }

# 解開符號連結與 ..；路徑可以還不存在（macOS 沒有 realpath -m）
resolve_path() {
    local rest="$1" out="" comp link hops=0
    case "$rest" in /*) ;; *) rest="$PWD/$rest" ;; esac
    rest="${rest#/}"
    while [ -n "$rest" ]; do
        comp="${rest%%/*}"
        if [ "$rest" = "$comp" ]; then rest=""; else rest="${rest#*/}"; fi
        case "$comp" in
            ''|.) ;;
            ..) out="${out%/*}" ;;
            *)
                if [ -L "$out/$comp" ]; then
                    hops=$((hops + 1))
                    [ "$hops" -le 40 ] || die "符號連結繞圈：$1"
                    link="$(readlink "$out/$comp")"
                    case "$link" in /*) out=""; link="${link#/}" ;; esac
                    rest="$link${rest:+/$rest}"
                else
                    out="$out/$comp"
                fi ;;
        esac
    done
    printf '%s\n' "${out:-/}"
}

# $2 本身或任何一層上層就是 $1。用 -ef 比對，大小寫不分的檔案系統也成立
is_within() {
    local base="$1" p="$2"
    while :; do
        [ "$p" -ef "$base" ] && return 0
        case "$p" in /|.) return 1 ;; esac
        p="$(dirname "$p")"
    done
}

is_home() {
    [ -n "${HOME:-}" ] && [ "$1" -ef "$HOME" ] && return 0
    [ -n "${USERPROFILE:-}" ] && [ "$1" -ef "$(posix_path "$USERPROFILE")" ]
}

# 模板的主目錄可能停在還沒有 gd.sh 的舊分支，所以也查 ref
is_template() {
    local ref
    [ -f "$1/scripts/gd.sh" ] && return 0
    for ref in ${GD_REF:+"$GD_REF"} refs/remotes/origin/main HEAD; do
        git_in "$1" cat-file -e "$ref:scripts/gd.sh" 2>/dev/null && return 0
    done
    return 1
}

template_at() {
    local main
    main="$(git_in "$1" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
    [ -n "$main" ] || return 1
    main="$(posix_path "$main")"
    is_template "$main" || return 1
    printf '%s\n' "$main"
}

find_template() {
    local self="${BASH_SOURCE[0]:-}"
    if [ -n "${GD_TEMPLATE:-}" ]; then
        template_at "$(posix_path "$GD_TEMPLATE")" || die "GD_TEMPLATE 不是模板 repo：$GD_TEMPLATE"
        return
    fi
    # bash <(git show …) 時 self 是 /dev/fd/N，不是一般檔案
    if [ -f "$self" ] && template_at "$(dirname "$self")"; then return; fi
    template_at . || die "找不到模板 repo。請到模板資料夾執行，或設定 GD_TEMPLATE"
}

TEMPLATE="$(find_template)"

DEST=""
if [ "$SETUP" = 0 ]; then
    case "$DEST_ARG" in
        [A-Za-z]:[\\/]*|*\\*) DEST="$(posix_path "$DEST_ARG")" ;;
        *) DEST="$DEST_ARG" ;;
    esac
    if command -v cygpath >/dev/null 2>&1; then
        case "$DEST" in //*) die "不支援網路路徑，請先對應成磁碟代號：$DEST_ARG" ;; esac
    fi
    DEST="$(resolve_path "${DEST:-.}")"

    [ "$DEST" != / ] || die "目標不能是根目錄"
    if command -v cygpath >/dev/null 2>&1; then
        case "$(cygpath -m "$DEST")" in ?:|?:/) die "目標不能是磁碟根目錄：$DEST" ;; esac
    fi
    is_home "$DEST" && die "目標不能是家目錄（它的 .claude/ 是 Claude Code 的使用者設定）"
    while IFS= read -r wt; do
        if is_within "$(posix_path "$wt")" "$DEST"; then
            die "目標不能是模板本身或模板底下：$DEST"
        fi
    done < <(git_in "$TEMPLATE" worktree list --porcelain | sed -n 's/^worktree //p')
    [ ! -e "$DEST" ] || [ -d "$DEST" ] || die "目標不是資料夾：$DEST"
    # 模板的另一份 clone 不在上面的 worktree 清單裡
    d="$DEST"
    while [ ! -d "$d" ]; do d="$(dirname "$d")"; done
    if template_at "$d" >/dev/null; then
        die "目標不能是模板本身或模板底下（這個 repo 有 scripts/gd.sh）：$DEST"
    fi

    if [ -z "$DEST_ARG" ]; then
        d="$DEST"
        while ! is_home "$d"; do
            if [ -e "$d/.git" ] || [ -d "$d/.claude" ]; then
                [ "$d" = "$DEST" ] || die "目前在專案的子資料夾。專案根目錄是 $d
   要更新它請打：gd $(quote "$d")"
                break
            fi
            [ "$d" != / ] || break
            d="$(dirname "$d")"
        done
    fi
fi

# 抓取時不問帳密、連線太慢就放棄。用 subshell 讓這些環境變數不帶給子程式
fetch_main() (
    export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS="" GCM_INTERACTIVE=never
    ssh="${GIT_SSH_COMMAND:-$(git_in "$TEMPLATE" config core.sshCommand || true)}"
    # GIT_SSH_COMMAND 會蓋掉 GIT_SSH（例如 plink，也不吃 -o）
    if [ -n "$ssh" ] || [ -z "${GIT_SSH:-}" ]; then
        export GIT_SSH_COMMAND="${ssh:-ssh} -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3"
    fi
    git_in "$TEMPLATE" -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=15 \
        fetch --quiet --no-tags "$@" origin +refs/heads/main:refs/remotes/origin/main </dev/null
)

is_shallow() {
    [ "$(git_in "$TEMPLATE" rev-parse --is-shallow-repository)" = true ]
}

if [ -n "${GD_REF:-}" ]; then
    COMMIT="$(git_in "$TEMPLATE" rev-parse --verify --quiet "$GD_REF^{commit}")" \
        || die "找不到版本：$GD_REF"
else
    fetched=0
    if [ "$OFFLINE" = 0 ]; then
        echo "正在抓取最新版…（太久可按 Ctrl-C，改加 --offline 用本機已有的版本）" >&2
        if err="$(fetch_main 2>&1)"; then
            fetched=1
            if is_shallow; then fetch_main --unshallow >/dev/null 2>&1 || true; fi
        else
            echo "⚠️  抓不到最新版：" >&2
            printf '%s\n' "$err" >&2
        fi
    fi
    COMMIT="$(git_in "$TEMPLATE" rev-parse --verify --quiet 'refs/remotes/origin/main^{commit}')" \
        || die "本機也沒有抓過任何版本"
    if [ "$fetched" = 0 ]; then
        echo "本機已有的版本：$(git_in "$TEMPLATE" log -1 --date=short --format='%h（%cd）' "$COMMIT")" >&2
    fi
    if [ "$fetched$OFFLINE" = 00 ]; then
        answer=""
        if [ "$YES" = 0 ]; then
            printf '要用這個版本嗎？[y/N] ' >&2
            read -r answer || true
        fi
        case "$answer" in
            y|Y) ;;
            *) die "已停止，沒有任何變更（要直接用本機版本請加 --offline）" ;;
        esac
    fi
fi

if is_shallow; then
    SHALLOW=1
    echo "⚠️  模板的歷史不完整：無法辨認舊版，會多保留一些檔" >&2
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/gd.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
mkdir "$WORK/src" "$WORK/tmp"

# Windows 的 autocrlf 會讓 archive 輸出 CRLF
git_in "$TEMPLATE" -c core.autocrlf=false -c core.eol=lf archive --format=tar "$COMMIT" \
    | tar -xmf - -C "$WORK/src"

if [ "$SETUP" = 1 ]; then CHILD=gd-setup.sh; else CHILD=gd-engine.sh; fi
CHILD="$WORK/src/scripts/lib/$CHILD"
[ -f "$CHILD" ] || die "版本 ${COMMIT:0:7} 裡沒有 scripts/lib/${CHILD##*/}"

export GD_TEMPLATE="$TEMPLATE" GD_TMP="$WORK/tmp"
rc=0
# 不能用 exec：暫存目錄要等子程式結束後清掉
if [ "$SETUP" = 1 ]; then
    "$BASH" "$CHILD" ${SETUP_ARGS[@]+"${SETUP_ARGS[@]}"} || rc=$?
else
    export GD_COMMIT="$COMMIT" GD_SRC="$WORK/src" GD_DEST="$DEST" \
        GD_DRY_RUN="$DRY_RUN" GD_YES="$YES" GD_SHALLOW="$SHALLOW"
    "$BASH" "$CHILD" ${TAKE_ARGS[@]+"${TAKE_ARGS[@]}"} || rc=$?
fi

launcher_installed() {
    local f
    for f in "${HOME:-}"/.local/bin/*; do
        [ -f "$f" ] && grep -qsF gd-launcher-v1 "$f" && return 0
    done
    return 1
}

if [ "$rc" = 0 ] && [ "$SETUP$DRY_RUN" = 00 ] && ! launcher_installed; then
    echo "提示：這台電腦還沒安裝 gd 指令，執行 (cd $(quote "$TEMPLATE") && bash <(git show origin/main:scripts/gd.sh) --setup)"
fi
exit "$rc"
