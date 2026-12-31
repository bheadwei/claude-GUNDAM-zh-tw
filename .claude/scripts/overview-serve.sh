#!/bin/bash
# overview-serve.sh — 起／停專案圖解的本機伺服器（ADR-2026-11-12-003 第 2、3、4 節）
#
#   bash .claude/scripts/overview-serve.sh [<工作目錄>]          確保伺服器在跑，印網址（stdout 最後一行一定是網址）
#   bash .claude/scripts/overview-serve.sh --stop [<工作目錄>]   經 POST /<token>/.shutdown 關掉；沒在跑也 exit 0
#   bash .claude/scripts/overview-serve.sh --rotate [<工作目錄>] 關掉、刪 .serve-keep、重起（換新 token，網址外洩時用；會開瀏覽器）
#
# 預設只有本機連得到。要讓內網其他電腦直接開（遠端主機），在這台機器建一次設定檔，之後所有專案共用：
#   mkdir -p ~/.config/taskmaster && echo <這台機器的內網 IP> > ~/.config/taskmaster/overview-host
# 改完先 --stop 再重跑才生效；防火牆要自己放行（ADR-2026-12-31-001）。
#
# 網址固定：token 與 port 記在 overview/.serve-keep，重起沿用（ADR-2026-11-16-001）。
#
# 只在「新起」時開瀏覽器；伺服器已在跑只印網址。開瀏覽器失敗不影響 exit code。
# 沒有 Python 3.7 以上、或起不來時印 file:// 路徑與原因，exit 0。沒有 project.json 什麼都不印。
# 環境變數：OVERVIEW_SERVE_PYTHON（指定直譯器，指定了就只試它）、OVERVIEW_SERVE_PLATFORM（覆寫 uname -s，測試用）；其餘見 overview-serve.py。
#
# Windows Git Bash：用 nohup … & 起原生 python.exe，shell 結束後會不會被收掉未實測（ADR 第 5 節待實測）。
# 若實測不通過，依 ADR 改試 `cmd //c start "" /b <python> …`、再試 PowerShell Start-Process。

STOP=0 ROTATE=0 WORK=""
for a in "$@"; do
    case "$a" in
        --stop) STOP=1 ;;
        --rotate) ROTATE=1 ;;
        *) WORK="$a" ;;
    esac
done
WORK_ROOT="${WORK:-$PWD}"

MAIN_ROOT=""
GCD=$(git -C "$WORK_ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
[ -n "$GCD" ] && MAIN_ROOT=$(cd "$GCD/.." 2>/dev/null && pwd)
[ -n "$MAIN_ROOT" ] || MAIN_ROOT=$(cd "$WORK_ROOT" 2>/dev/null && pwd)
[ -n "$MAIN_ROOT" ] || exit 0

DATA="$MAIN_ROOT/.claude/taskmaster-data"
[ -f "$DATA/project.json" ] || exit 0
OV="$DATA/overview"
mkdir -p "$OV" 2>/dev/null || exit 0
SERVE="$OV/.serve"
LOCK="$OV/.serve.lock"
SELF="${BASH_SOURCE[0]}"; [[ $SELF == */* ]] || SELF="./$SELF"
SCRIPT_DIR="$(cd "${SELF%/*}" && pwd)"

# 讀 .serve 的欄位（Python 寫成單行 JSON）
serve_field() { sed -n "s/.*\"$1\": *\"\{0,1\}\([A-Za-z0-9._-]*\).*/\1/p;/\"$1\"/q" "$SERVE" 2>/dev/null; }

# http_status <port> <GET|POST> <路徑> —— 印狀態碼，連不上印空
http_status() {
    local line
    line=$( { exec 3<>"/dev/tcp/127.0.0.1/$1" \
        && printf '%s %s HTTP/1.0\r\nHost: 127.0.0.1\r\nContent-Length: 0\r\n\r\n' "$2" "$3" >&3 \
        && IFS= read -r -t 3 line <&3 && printf '%s' "$line"; } 2>/dev/null )
    set -- $line
    printf '%s' "${2:-}"
}

# 讀 .serve，身分確認通過才設 HOST／PORT／TOKEN 並回 0
running() {
    HOST=$(serve_field host) PORT=$(serve_field port) TOKEN=$(serve_field token)
    [ -n "$PORT" ] && [ -n "$TOKEN" ] && [ "$(http_status "$PORT" GET "/$TOKEN/.serve-id")" = 200 ]
}

url() { printf 'http://%s:%s/%s/index.html' "${HOST:-127.0.0.1}" "$PORT" "$TOKEN"; }

fallback() {
    local p="$OV/index.html"
    command -v cygpath >/dev/null 2>&1 && p=$(cygpath -m "$p")
    echo "$1"
    echo "file:///${p#/}"
    exit 0
}

stop_server() {
    if running; then
        http_status "$PORT" POST "/$TOKEN/.shutdown" >/dev/null
        for ((k = 0; k < 20; k++)); do
            [ -f "$SERVE" ] || break
            sleep 0.1
        done
    fi
    [ -f "$SERVE" ] && ! running && rm -f "$SERVE"
}

if [ "$STOP" -eq 1 ]; then
    stop_server
    exit 0
fi

if [ "$ROTATE" -eq 1 ]; then
    stop_server
    if running; then
        echo "關不掉正在跑的伺服器（pid 見 $SERVE），沒有換 token；先結束那個程序再重跑 --rotate" >&2
        exit 1
    fi
    rm -f "$OV/.serve-keep"
fi

if running; then
    echo "$(url)"
    exit 0
fi

LOCKED=0
trap '[ "$LOCKED" = 1 ] && rm -rf "$LOCK"' EXIT
for ((i = 1; i <= 100; i++)); do
    if mkdir "$LOCK" 2>/dev/null; then LOCKED=1; echo $$ > "$LOCK/pid"; break; fi
    if running; then echo "$(url)"; exit 0; fi
    holder=$(sed -n '1p' "$LOCK/pid" 2>/dev/null)
    # 持有者已死就立刻清鎖重拿；還活著絕不偷，等到上限後退回 file://。
    # 沒有 pid 檔（剛 mkdir 還沒寫、或舊格式殘留）等滿上限才當成殘留清掉
    if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then rm -rf "$LOCK"; continue; fi
    if [ "$i" = 100 ] && [ -z "$holder" ]; then rm -rf "$LOCK"; continue; fi
    sleep 0.1
done
if [ "$LOCKED" != 1 ]; then
    if mkdir "$LOCK" 2>/dev/null; then LOCKED=1; echo $$ > "$LOCK/pid"
    else fallback "別的行程正在啟動伺服器，改用檔案開啟；稍後再跑一次即可取得網址"; fi
fi

if running; then echo "$(url)"; exit 0; fi

py_ok() { [ "$($1 -c 'import sys;print(sys.version_info>=(3,7))' 2>/dev/null)" = True ]; }
PY=""
if [ -n "${OVERVIEW_SERVE_PYTHON:-}" ]; then
    py_ok "$OVERVIEW_SERVE_PYTHON" && PY=$OVERVIEW_SERVE_PYTHON
else
    for c in python3 python3.13 python3.12 python3.11 python3.10 python3.9 python3.8 python3.7 python "py -3"; do
        case "$c" in python3.*) command -v "$c" >/dev/null 2>&1 || continue ;; esac
        if py_ok "$c"; then PY=$c; break; fi
    done
fi
[ -n "$PY" ] || fallback "找不到 Python 3.7 以上，改用檔案開啟；SSH 遠端請改用 Live Preview"

rm -f "$SERVE" "$OV/.serve.err"
PID=$( umask 077; nohup $PY "$SCRIPT_DIR/overview-serve.py" "$OV" >/dev/null 2>"$OV/.serve.err" </dev/null & echo $! )

STARTED=0
for ((k = 0; k < 30; k++)); do
    if [ -f "$SERVE" ] && running; then STARTED=1; break; fi
    kill -0 "$PID" 2>/dev/null || { [ -f "$SERVE" ] && running && STARTED=1; break; }
    sleep 0.1
done
if [ "$STARTED" != 1 ]; then
    reason=$(sed -n '$p' "$OV/.serve.err" 2>/dev/null)
    fallback "本機伺服器起不來${reason:+（$reason）}，改用檔案開啟；SSH 遠端請改用 Live Preview"
fi
lan_err=$(sed -n 's/^lan-mode: //p' "$OV/.serve.err" 2>/dev/null)
[ -n "$lan_err" ] && echo "內網模式沒有開啟，只有本機連得到（$lan_err）"
rm -f "$OV/.serve.err"

URL=$(url)
opened=0
open_with() { ( "$@" >/dev/null 2>&1 </dev/null & ); opened=1; }
PLATFORM="${OVERVIEW_SERVE_PLATFORM:-$(uname -s 2>/dev/null)}"
if [ -n "${BROWSER:-}" ]; then
    open_with "$BROWSER" "$URL"
else
    case "$PLATFORM" in
        Linux)
            if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && command -v xdg-open >/dev/null 2>&1; then
                open_with xdg-open "$URL"
            fi ;;
        Darwin) open_with open "$URL" ;;
        MINGW*|MSYS*|CYGWIN*) open_with cmd //c start "" "$URL" ;;
    esac
fi
# 不看 SSH_CONNECTION：herdr、tmux 這類常駐終端機裡它是空的，人卻在遠端
if [ "$opened" = 0 ] && [ "${HOST:-127.0.0.1}" = 127.0.0.1 ]; then
    echo "沒有自動開瀏覽器。瀏覽器在別台電腦時，在那台電腦另開終端機轉發 port 後貼上網址："
    echo "ssh -L $PORT:127.0.0.1:$PORT <你的主機>"
fi
echo "$URL"
