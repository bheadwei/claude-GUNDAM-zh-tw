#!/usr/bin/env bash
# gd-setup.sh — 每台電腦跑一次：安裝 gd 指令、設定三個 MCP
#
# 由 gd.sh --setup 呼叫。環境變數：GD_TEMPLATE、GD_TMP；參數：[--name <別名>]
# 語法限 bash 3.2（macOS 內建）。

# 這支會經手金鑰：繼承到的 xtrace、allexport 要先關掉
set +x +a
set -euo pipefail
# 呼叫端若匯出過同名變數，之後賦值會沿用匯出屬性，金鑰就進了子程式
unset entry updated old new have from json v env head value KEY ANSWER SOURCE

die() { echo "❌ $*" >&2; exit 1; }

WIN=0
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) WIN=1 ;; esac

posix_path() {
    if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi
}

NAME=gd
while [ $# -gt 0 ]; do
    case "$1" in
        --name) [ $# -ge 2 ] || die "--name 後面要接值"; NAME="$2"; shift ;;
        *) die "不認得的選項：$1" ;;
    esac
    shift
done
case "$NAME" in
    ''|-*|.*|*[!A-Za-z0-9._-]*) die "別名只能用英數字、點、底線、減號，且不能以點或減號開頭：$NAME" ;;
esac
[ -n "${HOME:-}" ] || die "沒有 HOME，無法安裝"
[ -n "${GD_TEMPLATE:-}" ] && [ -n "${GD_TMP:-}" ] || die "請用 gd.sh --setup 執行"
# claude 是在空的暫存目錄執行，相對路徑會指錯地方
case "${CLAUDE_CONFIG_DIR:-}" in
    ''|/*|[A-Za-z]:*|\\*) ;;
    *) export CLAUDE_CONFIG_DIR="$PWD/$CLAUDE_CONFIG_DIR" ;;
esac

RC=0

# 讀到 EOF 之後一律當成拒絕

ANSWER=""
NO_INPUT=0
ask() {  # $1=提示，$2=secret 代表不顯示輸入
    ANSWER=""
    [ "$NO_INPUT" = 0 ] || return 1
    printf '%s' "$1"
    if [ "${2:-}" = secret ]; then
        IFS= read -r -s ANSWER || [ -n "$ANSWER" ] || NO_INPUT=1
        echo
    else
        IFS= read -r ANSWER || [ -n "$ANSWER" ] || NO_INPUT=1
    fi
    [ "$NO_INPUT" = 0 ] || { echo "（沒有回答，視為否）"; return 1; }
    ANSWER="${ANSWER%$'\r'}"
}
confirm() {
    ask "$1 [y/N] " || return 1
    case "$ANSWER" in y|Y) return 0 ;; esac
    return 1
}

BIN="$HOME/.local/bin"
LAUNCHER="$BIN/$NAME"

squote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

launcher_body() {
    printf '#!/usr/bin/env bash\n# gd-launcher-v1\nT=%s\n' "$(squote "$1")"
    cat <<'EOF'
if [ ! -d "$T" ]; then
    echo "❌ 找不到模板資料夾：$T" >&2
    echo "   搬到別處的話，到新位置執行：bash <(git show refs/remotes/origin/main:scripts/gd.sh) --setup" >&2
    exit 1
fi
f="$(mktemp "${TMPDIR:-/tmp}/gd-launch.XXXXXX")" || exit 1
trap 'rm -f "$f"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
if ! (cd "$T" && git show refs/remotes/origin/main:scripts/gd.sh) >"$f"; then
    echo "❌ 讀不到模板的 origin/main:scripts/gd.sh：$T" >&2
    exit 1
fi
setup=0; named=0
for a in "$@"; do
    case "$a" in --setup) setup=1 ;; --name) named=1 ;; esac
done
if [ "$setup$named" = 10 ]; then
    n="${0##*/}"
    set -- "$@" --name "${n##*\\}"
fi
GD_TEMPLATE="$T" "$BASH" "$f" "$@"
EOF
}

# cmd 檔用系統字碼頁讀，所以盡量寫成 %變數%，讓檔案裡沒有非 ASCII 字元
cmd_body() {
    local exe root var value
    root="$(cygpath -w /)"
    exe="${root%\\}\\bin\\bash.exe"
    exe="${exe//%/%%}"
    for var in LOCALAPPDATA USERPROFILE PROGRAMFILES; do
        value="${!var:-}"
        [ -n "$value" ] || continue
        if [ "${exe#"$value"\\}" != "$exe" ]; then
            exe="%$var%\\${exe#"$value"\\}"
            break
        fi
    done
    printf '@echo off\r\nrem gd-launcher-v1\r\n'
    if printf '%s' "$exe" | LC_ALL=C grep -q '[^ -~]'; then printf 'chcp 65001 >nul\r\n'; fi
    printf '"%s" "%%~dp0%s" %%*\r\n' "$exe" "$NAME"
}

# 只認第 2 行的標記，內文提到這個字串的別人腳本不算
is_ours() {
    local line
    [ -f "$1" ] || return 1
    line="$(head -n 2 "$1" 2>/dev/null | LC_ALL=C sed -n 2p | tr -d '\0\r')"
    [ "$line" = '# gd-launcher-v1' ] || [ "$line" = 'rem gd-launcher-v1' ]
}
is_foreign() { [ -f "$1" ] && ! is_ours "$1"; }

# 印出第一個不是我們裝的同名指令
other_command() {
    local d c IFS=:
    set -f
    for d in $PATH "$BIN"; do
        d="${d:-.}"
        if [ "$WIN" = 1 ]; then
            for c in "$d/$NAME" "$d/$NAME.exe" "$d/$NAME.cmd" "$d/$NAME.bat"; do
                if is_foreign "$c"; then set +f; printf '%s\n' "$c"; return 0; fi
            done
        elif [ -x "$d/$NAME" ] && is_foreign "$d/$NAME"; then
            set +f; printf '%s\n' "$d/$NAME"; return 0
        fi
    done
    set +f
    # 沒有執行權限的同名檔不在上面的結果裡，一樣不能蓋掉
    if is_foreign "$LAUNCHER"; then printf '%s\n' "$LAUNCHER"; return 0; fi
    return 1
}

# 照抄就能跑的指令；模板停在舊分支、還沒裝啟動檔時也要能用
rerun_command() {  # $1=要接在後面的參數
    if is_ours "$LAUNCHER" && [ -z "${1:-}" ]; then
        printf '%s --setup' "$(squote "$LAUNCHER")"
        return
    fi
    local extra="${1:-}"
    if [ -z "$extra" ] && [ "$NAME" != gd ]; then extra=" --name $NAME"; fi
    printf '(cd %s && bash <(git show refs/remotes/origin/main:scripts/gd.sh) --setup%s)' "$(squote "$GD_TEMPLATE")" "$extra"
}

# 子程式看不到互動 shell 的別名，只能從常見設定檔猜
alias_hint() {
    local f found=0
    for f in .zshrc .bashrc .bash_profile .profile .bash_aliases .zsh_aliases; do
        if grep -qsE "^[[:space:]]*alias[[:space:]]+$NAME=" "$HOME/$f"; then found=1; fi
    done
    if [ "$NAME" = gd ] && [ -d "$HOME/.oh-my-zsh" ]; then found=1; fi
    [ "$found" = 1 ] || return 0
    echo "⚠️  你的 shell 可能已經把 $NAME 設成別名（oh-my-zsh 的 git 外掛是 git diff），別名會蓋過這個指令。"
    echo "   可以改用別的名字：$(rerun_command " --name <別名>")"
}

path_hint() {
    local d IFS=:
    set -f
    for d in $PATH; do
        if [ -n "$d" ] && [ "$d" -ef "$BIN" ]; then set +f; return 0; fi
    done
    set +f
    echo "$BIN 不在 PATH。請把這行加進你的 shell 設定（~/.bashrc 或 ~/.zshrc）："
    echo '  export PATH="$HOME/.local/bin:$PATH"'
    if [ "$WIN" = 1 ]; then
        echo "PowerShell 與 cmd 要用的話，在 PowerShell 執行一次："
        echo "  [Environment]::SetEnvironmentVariable('Path', '$(cygpath -w "$BIN" | sed "s/'/''/g");' + [Environment]::GetEnvironmentVariable('Path','User'), 'User')"
    fi
}

write_file() {  # $1=路徑，$2=內容
    local tmp
    tmp="$(mktemp "${1%/*}/.gd.XXXXXX")" || return 1
    printf '%s\n' "$2" >"$tmp" && chmod 755 "$tmp" && mv -f "$tmp" "$1" && return 0
    rm -f "$tmp"
    return 1
}

install_gd() {
    local other target body cmd="" current=1
    local targets=("$LAUNCHER")
    echo "── 1. 安裝 $NAME 指令 ──"
    [ "$WIN" = 0 ] || targets+=("$LAUNCHER.cmd")
    for target in "${targets[@]}"; do
        if [ -L "$target" ] || { [ -e "$target" ] && [ ! -f "$target" ]; }; then
            echo "❌ $target 是資料夾、符號連結或不是一般檔案，不動它。移開後重跑，或換一個名字。"
            RC=1
            return 0
        fi
    done
    if other="$(other_command)"; then
        echo "❌ 已經有別的 ${NAME}：${other}，不覆寫。"
        echo "   請換一個名字重跑：$(rerun_command " --name <別名>")"
        RC=1
        return 0
    fi
    alias_hint
    body="$(launcher_body "$GD_TEMPLATE")"
    [ -x "$LAUNCHER" ] && [ "$(cat "$LAUNCHER")" = "$body" ] || current=0
    if [ "$WIN" = 1 ]; then
        cmd="$(cmd_body)"
        [ -f "$LAUNCHER.cmd" ] && [ "$(cat "$LAUNCHER.cmd")" = "$cmd" ] || current=0
    fi
    if [ "$current" = 1 ]; then
        echo "$NAME 已是最新：$LAUNCHER"
    else
        echo "會寫這些檔："
        echo "  ${LAUNCHER}（記下模板位置 ${GD_TEMPLATE}，執行時從它的 origin/main 取 gd.sh）"
        [ "$WIN" = 0 ] || echo "  $LAUNCHER.cmd（讓 PowerShell 與 cmd 也能打 ${NAME}）"
        if ! confirm "要安裝嗎？"; then
            echo "沒有安裝 ${NAME}。"
            return 0
        fi
        if mkdir -p "$BIN" && write_file "$LAUNCHER" "$body" \
            && { [ "$WIN" = 0 ] || write_file "$LAUNCHER.cmd" "$cmd"; }; then
            echo "✅ 已安裝 $LAUNCHER"
            echo "開新的終端機後打 type ${NAME}，確認指到這個檔。"
        else
            echo "❌ 寫不進 $BIN"
            RC=1
            return 0
        fi
    fi
    path_hint
}

EMPTY="$GD_TMP/empty"
NODE=0
command -v node >/dev/null 2>&1 && NODE=1

# 只讀標準輸入，錯誤訊息一律丟掉：JSON 解析錯誤會帶出原文
JSON_JS='
const [mode, name, keyVar, pkg] = process.argv.slice(1);
let text = require("fs").readFileSync(0, "utf8").replace(/^\uFEFF/, "");
let newKey = "";
if (mode === "setkey") {
    const cut = text.indexOf("\n");
    newKey = text.slice(0, cut);
    text = text.slice(cut + 1);
}
const input = JSON.parse(text);
const argKeyed = keyVar === "CONTEXT7_API_KEY";
const hidden = /[\u0000-\u001f\u007f-\u009f\u061c\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]/g;
const clean = (s, max) => {
    s = String(s).replace(hidden, "?");
    return s.length > max ? s.slice(0, max) + "…（共 " + s.length + " 字）" : s;
};
const placeholder = v => String(v).startsWith("YOUR_");
const dropKeyArgs = (args, test) => args.filter((a, i) => {
    if (a === "--api-key") return !test(args[i + 1]);
    if (args[i - 1] === "--api-key") return !test(a);
    return !(String(a).startsWith("--api-key=") && test(String(a).slice(10)));
});
if (mode === "names") {
    process.stdout.write(Object.keys(input.mcpServers || {}).map(n => clean(n, 40)).join("\n"));
} else if (mode === "file" || mode === "user") {
    const servers = input.mcpServers || {};
    if (!Object.prototype.hasOwnProperty.call(servers, name) || !servers[name]) process.exit(3);
    const entry = Object.assign({}, servers[name]);
    if (mode === "file" && entry.env) {
        const env = {};
        for (const [k, v] of Object.entries(entry.env)) if (!placeholder(v)) env[k] = v;
        if (Object.keys(env).length) entry.env = env; else delete entry.env;
    }
    if (mode === "file" && argKeyed && Array.isArray(entry.args)) entry.args = dropKeyArgs(entry.args, placeholder);
    process.stdout.write(JSON.stringify(entry));
} else if (mode === "key") {
    const args = input.args || [];
    let value = (input.env || {})[keyVar] || "";
    if (argKeyed) args.forEach((a, i) => {
        if (a === "--api-key") value = args[i + 1] || value;
        else if (String(a).startsWith("--api-key=")) value = a.slice(10);
    });
    if (!placeholder(value)) process.stdout.write(String(value));
} else if (mode === "custom") {
    // 跟預設套件完全一樣就不印；不一樣就印出遮過金鑰的內容供確認
    let args = Array.isArray(input.args) ? input.args.map(String) : [];
    const env = input.env || {};
    const compared = argKeyed ? dropKeyArgs(args, () => true) : args;
    const base = pkg.replace(/@latest$/, "");
    const forms = [];
    for (const p of [base, base + "@latest"]) {
        forms.push(JSON.stringify(["npx", "-y", p]), JSON.stringify(["cmd", "/c", "npx", "-y", p]));
    }
    const standard = Object.keys(input).every(k => ["type", "command", "args", "env"].includes(k))
        && (input.type === undefined || input.type === "stdio")
        && Object.keys(env).every(k => k === keyVar)
        && forms.includes(JSON.stringify([input.command, ...compared]));
    if (standard) process.exit(0);
    const secretFlag = /^(-H|--?(api-?key|key|token|secret|password|header|auth[\w-]*))$/i;
    const mask = text => {
        let out = String(text);
        for (const v of Object.values(env)) if (String(v).length >= 4) out = out.split(String(v)).join("****");
        return out
            .replace(/=[^\s&|;]+/g, "=****")
            .replace(/(:\/\/)[^\/@\s]+@/g, "$1****@")
            .replace(/(bearer\s+)\S+/gi, "$1****")
            .replace(/(fc-|ctx7sk-|sk-|ghp_|github_pat_)[A-Za-z0-9_-]+/g, "$1****")
            .replace(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi, "****")
            .replace(/[A-Za-z0-9]{16,}/g, t => /\d/.test(t) ? "****" : t);
    };
    const lines = [];
    if (input.command !== undefined) lines.push("  指令：" + clean(mask(input.command), 300));
    if (args.length) lines.push("  參數：" + args.map((a, i) =>
        JSON.stringify(clean(secretFlag.test(args[i - 1] || "") ? "****" : mask(a), 500))).join(" "));
    if (input.url !== undefined) lines.push("  網址：" + clean(mask(input.url), 300));
    if (Object.keys(env).length) lines.push("  環境變數（只列名稱）：" + Object.keys(env).map(k => clean(k, 60)).join(" "));
    const rest = Object.keys(input).filter(k => !["type", "command", "args", "env", "url"].includes(k));
    if (rest.length) lines.push("  其他欄位：" + rest.map(k => clean(k, 40)).join(" "));
    if (input.type !== undefined && input.type !== "stdio") lines.push("  類型：" + clean(input.type, 20));
    process.stdout.write(lines.join("\n"));
} else if (mode === "setkey") {
    if (!input.command) process.exit(4);
    if (argKeyed && input.args) input.args = input.args.filter((a, i, all) =>
        a !== "--api-key" && all[i - 1] !== "--api-key" && !String(a).startsWith("--api-key="));
    input.env = Object.assign({}, input.env, { [keyVar]: newKey });
    process.stdout.write(JSON.stringify(input));
}
'
node_json() {
    MSYS2_ARG_CONV_EXCL='*' node -e "$JSON_JS" "$@" 2>/dev/null
}

package_of() {
    case "$1" in
        context7) echo '@upstash/context7-mcp@latest' ;;
        playwright) echo '@playwright/mcp@latest' ;;
        firecrawl) echo 'firecrawl-mcp' ;;
    esac
}
key_var() {
    case "$1" in
        context7) echo CONTEXT7_API_KEY ;;
        firecrawl) echo FIRECRAWL_API_KEY ;;
    esac
}

json_escape() {
    local v="$1"
    # 不加外層引號：bash 3.2 與新版對引號內的反斜線處理不同
    v=${v//\\/\\\\}
    v=${v//\"/\\\"}
    printf '%s' "$v"
}

default_json() {  # $1=名稱，$2=金鑰（可空）
    local head env=""
    if [ "$WIN" = 1 ]; then head='"command":"cmd","args":["/c","npx","-y",'; else head='"command":"npx","args":["-y",'; fi
    [ -z "$2" ] || env=",\"env\":{\"$(key_var "$1")\":\"$(json_escape "$2")\"}"
    printf '{"type":"stdio",%s"%s"]%s}' "$head" "$(package_of "$1")" "$env"
}

add_command() {  # 只用來顯示
    local run="npx -y"
    [ "$WIN" = 0 ] || run="cmd /c npx -y"
    echo "claude mcp add --scope user $1 -- $run $(package_of "$1")"
}

# 一律在空目錄跑，才不會把目前專案的 .mcp.json 當成電腦層級設定。輸出可能含金鑰，全部丟掉
claude_quiet() { (cd "$EMPTY" && claude "$@" >/dev/null 2>&1 </dev/null); }

add_json() {  # $1=名稱，$2=設定。走標準輸入，金鑰不會出現在程序清單
    printf '%s' "$2" | (cd "$EMPTY" && claude mcp add-json --scope user "$1" - >/dev/null 2>&1)
}

add_plain() (
    cd "$EMPTY"
    # Git Bash 會把參數 /c 改成 C:\。不用 MSYS_NO_PATHCONV：它連 CLAUDE_CONFIG_DIR 這類環境變數也不轉
    export MSYS2_ARG_CONV_EXCL='*'
    if [ "$WIN" = 1 ]; then
        claude mcp add --scope user "$1" -- cmd /c npx -y "$(package_of "$1")" </dev/null
    else
        claude mcp add --scope user "$1" -- npx -y "$(package_of "$1")" </dev/null
    fi
)

add_failed() {
    echo "❌ $1 設定失敗。可能是設定內容 claude 不接受，或 Claude Code 版本低於 2.1.327（執行 claude update 後重跑）。"
    RC=1
}

# 回傳 1 代表沒有輸入可讀，整個停下
ask_key() {  # $1=名稱；結果放 KEY
    KEY=""
    local note="選填"
    [ "$1" != firecrawl ] || note="可略過；沒有金鑰也能啟動，但功能與額度受限"
    ask "$1 的 API 金鑰（${note}，輸入不顯示，直接 Enter 略過）：" secret || return 1
    KEY="$ANSWER"
    case "$KEY" in
        *[[:cntrl:]]*) echo "金鑰裡有控制字元，當成略過。"; KEY="" ;;
    esac
}

key_later() {
    echo "  之後要補金鑰：執行下面這行，$1 選「更換金鑰」"
    echo "    $(rerun_command)"
}

SOURCE=""

source_entry() {  # $1=名稱
    [ -n "$SOURCE" ] || return 1
    node_json file "$1" <"$SOURCE"
}

# 搬來的指令會在每個專案執行，跟預設套件不同就要看過才收。回傳 1 代表不採用
accept_source() {  # $1=名稱，$2=設定
    local desc
    desc="$(printf '%s' "$2" | node_json custom "$1" "$(key_var "$1")" "$(package_of "$1")")" \
        || desc="  （內容無法顯示）"
    [ -n "$desc" ] || return 0
    echo "⚠️  $1：$SOURCE 裡的設定跟預設套件不同："
    printf '%s\n' "$desc"
    confirm "確定要照這份設定新增嗎？"
}

# 回傳 1 代表沒有輸入可讀，整個停下
add_from_source() {  # $1=名稱，$2=設定
    local name="$1" entry="$2" var have updated
    var="$(key_var "$name")"
    if [ -n "$var" ]; then
        have="$(printf '%s' "$entry" | node_json key "$name" "$var" || true)"
        if [ -z "$have" ]; then
            case "$entry" in
                *'"command"'*)
                    ask_key "$name" || return 1
                    if [ -n "$KEY" ]; then
                        updated="$(printf '%s\n%s' "$KEY" "$entry" | node_json setkey "$name" "$var")" && entry="$updated"
                    else
                        key_later "$name"
                    fi ;;
            esac
        fi
    fi
    if add_json "$name" "$entry"; then echo "✅ ${name}：已照 $SOURCE 的設定新增"; else add_failed "$name"; fi
}

add_new() {  # $1=名稱
    local name="$1" var entry
    var="$(key_var "$name")"
    KEY=""
    if entry="$(source_entry "$name")"; then
        if accept_source "$name" "$entry"; then
            add_from_source "$name" "$entry"
            return
        fi
        [ "$NO_INPUT" = 0 ] || return 1
    fi
    if [ -n "$var" ]; then ask_key "$name" || return 1; fi
    if [ -n "$KEY" ]; then
        if add_json "$name" "$(default_json "$name" "$KEY")"; then echo "✅ ${name}：已新增（含金鑰）"; else add_failed "$name"; fi
        return 0
    fi
    if add_plain "$name" >/dev/null; then
        echo "✅ ${name}：已新增"
        [ -z "$var" ] || key_later "$name"
    else
        echo "❌ $name 設定失敗"
        RC=1
    fi
}

CHECK=""
remove_check() { claude_quiet mcp remove --scope user "$CHECK"; }
interrupted() {
    remove_check || true
    echo
    echo "已中斷，原本的設定沒有動。"
    exit "$1"
}

# 用暫時名稱確認新舊兩份都加得回去
precheck() {  # $1=名稱，$2=原設定，$3=新設定
    local json
    remove_check || true
    for json in "$2" "$3"; do
        if ! add_json "$CHECK" "$json"; then
            remove_check || true
            echo "❌ $1：claude 不接受這份設定（需要 2.1.327 以上），原本的設定沒有動。"
            return 1
        fi
        if ! remove_check; then
            echo "❌ 暫時項目移不掉，請執行：claude mcp remove --scope user $CHECK"
            return 1
        fi
    done
}

# 移除再新增。預檢中斷要清掉暫時項目；動到原本那一項之後忽略中斷，做完為止
swap_entry() {  # $1=名稱，$2=原設定，$3=新設定
    local name="$1" old="$2" new="$3" result=0 removed=1
    CHECK="gd-check-$name"
    trap 'interrupted 130' INT
    trap 'interrupted 143' TERM
    trap 'interrupted 129' HUP
    if precheck "$name" "$old" "$new"; then
        trap '' INT TERM HUP
        claude_quiet mcp remove --scope user "$name" || removed=0
        if [ "$removed" = 0 ] && claude_quiet mcp get "$name"; then
            echo "❌ ${name}：移不掉原本的設定，沒有變更。"
            result=1
        elif [ "$removed" = 1 ] && add_json "$name" "$new"; then
            echo "✅ ${name}：已更換金鑰"
            echo "  如果是因為金鑰外洩才換：請到供應商那邊撤銷舊金鑰，Claude Code 自己的設定備份裡還有舊的。"
        elif add_json "$name" "$old"; then
            echo "❌ ${name}：更換失敗，已還原原本的設定。"
            result=1
        else
            echo "❌ ${name}：更換失敗，原本的設定也沒能還原。請重跑 --setup 重新設定。"
            result=1
        fi
    else
        result=1
    fi
    trap - INT TERM HUP
    return "$result"
}

# 上次被強制終止可能留下含金鑰的暫時項目
remove_leftovers() {
    local name
    for name in context7 firecrawl; do
        CHECK="gd-check-$name"
        if claude_quiet mcp get "$CHECK" && remove_check; then
            echo "  清掉上次中斷留下的暫時項目 $CHECK"
        fi
    done
}

user_config() {
    local dir="$HOME"
    if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
        dir="$(posix_path "$CLAUDE_CONFIG_DIR")"
    elif [ "$WIN" = 1 ] && [ -n "${USERPROFILE:-}" ]; then
        dir="$(posix_path "$USERPROFILE")"
    fi
    printf '%s/.claude.json\n' "$dir"
}

replace_key() {  # $1=名稱
    local name="$1" var cfg old new from=""
    var="$(key_var "$name")"
    cfg="$(user_config)"
    if ! { [ -f "$cfg" ] && old="$(node_json user "$name" <"$cfg")"; }; then
        echo "${name}：讀不到電腦層級的原設定（可能來自外掛或管理員），不動。"
        return 0
    fi
    case "$old" in
        *'"command"'*) ;;
        *) echo "${name}：原設定不是用指令啟動的（例如遠端網址），不動，請自行修改。"; return 0 ;;
    esac
    KEY=""
    if from="$(source_entry "$name")"; then
        KEY="$(printf '%s' "$from" | node_json key "$name" "$var" || true)"
        [ -z "$KEY" ] || echo "${name}：使用 $SOURCE 裡的金鑰。"
    fi
    if [ -z "$KEY" ]; then ask_key "$name" || return 1; fi
    if [ -z "$KEY" ]; then
        echo "${name}：沒有輸入金鑰，保留原設定。"
        return 0
    fi
    if ! new="$(printf '%s\n%s' "$KEY" "$old" | node_json setkey "$name" "$var")"; then
        echo "${name}：改不了原設定，不動。"
        return 0
    fi
    swap_entry "$name" "$old" "$new" || RC=1
}

ask_source() {
    local path others
    while :; do
        ask "要從既有的 .mcp.json 搬這三項嗎？輸入它的路徑（直接 Enter 不搬）：" || return 1
        path="$ANSWER"
        case "$path" in
            \"*\"|\'*\') path="${path#?}"; path="${path%?}" ;;
        esac
        [ -n "$path" ] || return 0
        case "$path" in
            "~/"*) path="$HOME/${path#??}" ;;
            [A-Za-z]:[\\/]*) path="$(posix_path "$path")" ;;
        esac
        if [ -f "$path" ] && others="$(node_json names <"$path")"; then break; fi
        echo "讀不了這個檔（不存在或不是合法的 JSON）：$path"
    done
    SOURCE="$path"
    others="$(printf '%s\n' "$others" | grep -vxE 'context7|playwright|firecrawl' | tr '\n' ' ' || true)"
    [ -z "${others// /}" ] || echo "這些不搬，需要的話自己用 claude mcp add 新增：$others"
}

warn_permissions() {
    local cfg
    [ "$WIN" = 0 ] || return 0
    cfg="$(user_config)"
    [ -f "$cfg" ] || return 0
    case "$(ls -ld "$cfg" | cut -c5,8)" in
        *r*) echo "⚠️  $cfg 別人也讀得到，裡面可能有金鑰。建議執行：chmod 600 \"$cfg\"" ;;
    esac
}

PLAYWRIGHT=0

setup_mcp() {
    local name existing=" " run
    echo
    echo "── 2. 設定 MCP（電腦層級，所有專案共用） ──"
    if ! command -v claude >/dev/null 2>&1; then
        echo "找不到 claude 指令。安裝 Claude Code 後自己執行這三行："
        [ "$WIN" = 0 ] || echo "（請在 PowerShell 或 cmd 執行；Git Bash 會把 /c 改掉）"
        for name in context7 playwright firecrawl; do
            echo "  $(add_command "$name")"
        done
        return 0
    fi
    if [ -n "${CLAUDE_CODE_CHILD_SESSION:-}" ]; then
        echo "目前在 Claude Code session 裡，claude 不允許從標準輸入傳設定。"
        echo "這一段跳過，請在一般終端機執行："
        echo "  $(rerun_command)"
        return 0
    fi
    command -v npx >/dev/null 2>&1 \
        || echo "⚠️  找不到 npx：這三個 MCP 要有 Node.js 才啟動得了，請另外安裝。"
    mkdir -p "$EMPTY"
    remove_leftovers
    for name in context7 playwright firecrawl; do
        if claude_quiet mcp get "$name"; then
            existing="$existing$name "
            [ "$name" != playwright ] || PLAYWRIGHT=1
            echo "  ${name}：已經設定（預設保留）"
        else
            echo "  ${name}：$(add_command "$name")"
        fi
    done
    echo "有金鑰或從 .mcp.json 搬過來的，改用 claude mcp add-json --scope user <名稱> -，設定從標準輸入傳。"
    warn_permissions
    if ! confirm "要設定嗎（或更換金鑰）？"; then
        echo "沒有變更 MCP 設定。"
        return 0
    fi
    if [ "$NODE" = 1 ]; then
        ask_source || return 0
    else
        echo "找不到 node：無法從 .mcp.json 搬設定，也無法更換既有的金鑰。"
    fi
    for name in context7 playwright firecrawl; do
        case "$existing" in
            *" $name "*)
                [ -n "$(key_var "$name")" ] && [ "$NODE" = 1 ] || continue
                ask "$name 已經設定。Enter 保留，r 更換金鑰：" || return 0
                case "$ANSWER" in r|R) replace_key "$name" || return 0 ;; esac ;;
            *)
                add_new "$name" || return 0
                [ "$name" != playwright ] || ! claude_quiet mcp get playwright || PLAYWRIGHT=1 ;;
        esac
    done
}

# @playwright/mcp 預設用系統的 Google Chrome
chrome_installed() {
    if [ -n "${GD_CHROME_PATH:-}" ]; then [ -f "$GD_CHROME_PATH" ]; return; fi
    local base
    if [ "$WIN" = 1 ]; then
        for base in "${LOCALAPPDATA:-}" "${PROGRAMFILES:-}" "$(printenv 'ProgramFiles(x86)' || true)" "$(printenv 'PROGRAMFILES(X86)' || true)"; do
            [ -n "$base" ] || continue
            [ ! -f "$(posix_path "$base")/Google/Chrome/Application/chrome.exe" ] || return 0
        done
        return 1
    fi
    [ -f /opt/google/chrome/chrome ] || [ -f "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" ]
}

check_browser() {
    [ "$PLAYWRIGHT" = 1 ] || return 0
    ! chrome_installed || return 0
    echo
    echo "── 3. Playwright 的瀏覽器 ──"
    echo "找不到 Google Chrome（Playwright MCP 預設用它）。安裝指令："
    echo "  npx -y @playwright/mcp@latest install-browser chrome"
    echo "（請在家目錄這類你信任的資料夾執行，不要在不信任的專案裡跑：那裡的 .npmrc 能換掉下載來源）"
    [ "$WIN" = 1 ] || echo "（Linux 上會用到 sudo，且只支援部分發行版；裝不起來就照發行版的方式裝 Google Chrome）"
    command -v npx >/dev/null 2>&1 || return 0
    confirm "要現在執行嗎？" || { echo "沒有下載。"; return 0; }
    mkdir -p "$EMPTY"
    (cd "$EMPTY" && npx -y @playwright/mcp@latest install-browser chrome) \
        || { echo "❌ 瀏覽器安裝失敗"; RC=1; }
}

install_gd
setup_mcp
check_browser
exit "$RC"
