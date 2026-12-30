#!/usr/bin/env bash
# gd-extras.test.sh — scripts/lib/gd-extras.sh（根目錄的補充）的測試，透過 gd-engine.sh 執行
#
# 全部在 mktemp -d 的沙箱裡：假模板 repo、假專案、假家目錄。不連網。
#
# 用法：bash scripts/gd-extras.test.sh
# 退出碼：0 = 全過，1 = 有失敗

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGINE="$REPO/scripts/lib/gd-engine.sh"

PASS=0; FAIL=0; SKIP=0
# mktemp 失敗時 cd "" 會留在目前資料夾，結束時的 rm -rf 就刪到它
D="$(mktemp -d)" && [ -n "$D" ] || exit 1
T="$(cd "$D" && pwd -P)" || exit 1
trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT

ok()    { PASS=$((PASS + 1)); printf '  ✓ %s\n' "$1"; }
bad()   { FAIL=$((FAIL + 1)); printf '  ✗ %s\n' "$1"; printf 'rc=%s\n%s\n' "${RC:-}" "${OUT:-}" | head -40 | sed 's/^/      /'; }
skip()  { SKIP=$((SKIP + 1)); printf '  - 略過：%s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# 從 git hook 觸發時會帶 GIT_DIR，它蓋過 git -C，會寫進真的 repo
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
unset GD_TEMPLATE GD_REF USERPROFILE BASH_ENV
mkdir -p "$HOME" "$T/tmp"
git config --global commit.gpgsign false
git config --global core.excludesFile "$HOME/global-ignore"
printf '.mcp.json\n.claude/worktrees/\n' >"$HOME/global-ignore"

gitq() { git -c init.defaultBranch=main "$@" >/dev/null 2>&1; }
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" >"$1"; }

TPL="$T/模 板"
gitq init "$TPL"
git -C "$TPL" config core.autocrlf false
commit() { gitq -C "$TPL" add -A -f; gitq -C "$TPL" commit -m "$1"; git -C "$TPL" rev-parse HEAD; }
put "$TPL/.claude/agents/a.md" "a v1"
put "$TPL/scripts/update-template.sh" "update v1"
put "$TPL/.mcp.json.linux.example" "example v1"
put "$TPL/.worktreeinclude" "worktreeinclude v1"
V1="$(commit v1)"
cp "$REPO/.gitignore" "$TPL/.gitignore"
gitq -C "$TPL" rm -f .mcp.json.linux.example
V2="$(commit v2)"

GLOB='.claude/taskmaster-data/overview/**'
SET_VSCODE="{\"liveServer.settings.ignoreFiles\": [\"$GLOB\"]}"
project() { mkdir -p "$1"; put "$1/.claude/agents/a.md" "a v1"; put "$1/.vscode/settings.json" "$SET_VSCODE"; }

N=0
run() {  # $1=目標，$2=dry-run，其餘是參數；環境變數 YES、ANSWER（標準輸入）可覆寫
    local dest="$1" dry="$2"; shift 2
    SRC="$T/src"
    if [ ! -d "$SRC" ]; then
        mkdir -p "$SRC"
        git -C "$TPL" -c core.autocrlf=false -c core.eol=lf archive --format=tar "$V2" | tar -xf - -C "$SRC"
    fi
    N=$((N + 1)); GT="$T/tmp/$N"; mkdir -p "$GT"
    printf %s "${ANSWER:-}" >"$GT/answer"
    OUT="$(cd "$T" && GD_TEMPLATE="$TPL" GD_COMMIT="$V2" GD_SRC="$SRC" GD_DEST="$dest" GD_TMP="$GT" \
        GD_DRY_RUN="$dry" GD_YES="${YES:-0}" GD_SHALLOW=0 "$BASH" "$ENGINE" "$@" 2>&1 <"$GT/answer")"; RC=$?
}
yes_run() { YES=1 run "$@"; }
run_while() {  # $1=停在確認那一步時要執行的函式，$2=目標
    N=$((N + 1)); GT="$T/tmp/$N"; mkdir -p "$GT"; : >"$GT/out"
    {
        i=0
        while ! grep -qF '[y/N]' "$GT/out" && [ $i -lt 300 ]; do sleep 0.1; i=$((i + 1)); done
        "$1" >/dev/null 2>&1
        echo y
    } | (cd "$T" && GD_TEMPLATE="$TPL" GD_COMMIT="$V2" GD_SRC="$SRC" GD_DEST="$2" GD_TMP="$GT" \
        GD_DRY_RUN=0 GD_YES=0 GD_SHALLOW=0 "$BASH" "$ENGINE" >"$GT/out" 2>&1); RC=$?
    OUT="$(cat "$GT/out")"
}
anywhere() { printf '%s\n' "$OUT" | grep -qF -- "$1"; }
snap() { (cd "$1" && find . -exec ls -ld {} + | sort && find . -type f -exec cksum {} + | sort); }
is() { [ "$(cat "$1" 2>/dev/null)" = "$2" ]; }
backup() { find "$1/.claude-backups" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -n 1; }
starts_with() { head -c "$(wc -c <"$2" | tr -d ' ')" "$1" | cmp -s - "$2"; }
count_line() { LC_ALL=C tr -d '\r' <"$1" | LC_ALL=C grep -cxF -- "$2"; }
crs() { LC_ALL=C tr -cd '\r' <"$1" | wc -c | tr -d ' '; }
lines() { grep -c '' "$1"; }
second_run_is_quiet() {
    before="$(snap "$1")"
    run "$1" 0
    [ "$RC" -eq 0 ] && anywhere 已是最新 && [ "$(snap "$1")" = "$before" ]
}

echo "▶ 1. 新專案的 .gitignore"
check "模板的 .gitignore 列了 hook 的三個狀態檔" '[ "$(for l in .full-suite-warned .last-verify .merge-round-open; do count_line "$REPO/.gitignore" ".claude/taskmaster-data/$l"; done | tr "\n" " ")" = "1 1 1 " ]'
P="$T/新 專案"
yes_run "$P" 0
G="$P/.gitignore"
check "秘密的規則都在" '[ "$RC" -eq 0 ] && [ "$(for l in .mcp.json ".env*" "!.env.example" .claude/settings.local.json .claude/worktrees/ .claude-backups/ node_modules/; do count_line "$G" "$l"; done | sort -u)" = 1 ]'
check "只跟模板有關的行與它們的說明都拿掉" '[ -s "$G" ] && ! grep -qE "claude/tests|\.mcp\.json\..*example|壓力測試|判讀後|^pic/|^workshop/" "$G"'
check "其餘照模板，順序不變" '[ -s "$G" ] && ! diff "$REPO/.gitignore" "$G" | grep -q "^>"'
check "沒有連續空行，也沒有留下沒內容的標題" 'awk "/^\$/ { if (b) exit 1; b = 1; next } { b = 0 }" "$G" && [ "$(grep -c "^# =====" "$G")" = "$(grep -c "^# =====" "$REPO/.gitignore")" ]'
check "不產生 settings.local.json" '[ ! -e "$P/.claude/settings.local.json" ]'
check "第二次 → 已是最新、沒有變動" 'second_run_is_quiet "$P"'
rm "$G"
run "$P" 0
check "使用者刪掉 .gitignore → 不補回" '[ "$RC" -eq 0 ] && anywhere 已是最新 && [ ! -e "$G" ]'
yes_run "$P" 0 --take .gitignore
check "--take 拿回來的也不含只跟模板有關的行" '[ "$RC" -eq 0 ] && [ "$(count_line "$G" .mcp.json)" = 1 ] && ! grep -q "^workshop/" "$G"'

echo "▶ 2. 既有專案的 .gitignore"
P="$T/crlf"; project "$P"; G="$P/.gitignore"
printf 'node_modules/\r\n# \351\377 bytes\r\n.mcp.json\r\n.claude/taskmaster-data/.current-task\r\n!keep.log\r\nmy-rule' >"$G"
cp "$G" "$T/before"
before="$(snap "$P")"
run "$P" 1
check "--dry-run → 列出要補的行，不寫" '[ "$RC" -eq 0 ] && anywhere .gitignore && anywhere .claude/taskmaster-data/.last-verify && ! anywhere .current-task-x && [ "$(snap "$P")" = "$before" ]'
yes_run "$P" 0
check "CRLF、檔尾沒換行、非 UTF-8 → 原內容一個 byte 都不變" '[ "$RC" -eq 0 ] && starts_with "$G" "$T/before" && [ "$(count_line "$G" my-rule)" = 1 ]'
check "補的行也是 CRLF" '[ "$(crs "$G")" = "$(lines "$G")" ]'
check "補了缺的 .claude/ 開頭的行與 .claude-backups/，已有的不重複" '[ "$(for l in .claude/taskmaster-data/.current-task .claude/taskmaster-data/.last-verify .claude/settings.local.json .claude/worktrees/ ".claude/sessions/auto-precompact-*.md" .claude-backups/; do count_line "$G" "$l"; done | tr "\n" " ")" = "1 1 1 1 1 1 " ]'
check "例外行、只跟模板有關的行、其他規則不補" '! tail -c +"$(($(wc -c <"$T/before") + 1))" "$G" | LC_ALL=C tr -d "\r" | LC_ALL=C grep -vE "^\$|^#|^\.claude/|^\.claude-backups/" | grep -q . && ! grep -q "claude/tests" "$G"'
check "先備份" 'cmp -s "$T/before" "$(backup "$P")/old/.gitignore"'
check "重跑不重複" 'second_run_is_quiet "$P"'
cp -R "$(backup "$P")/old/." "$P/"
check "照結尾的方法還原 → .gitignore 跟原本相同" 'cmp -s "$T/before" "$G"'

P="$T/no-mcp"; project "$P"; printf 'dist/\n' >"$P/.gitignore"
yes_run "$P" 0
check "缺 .mcp.json → 只提醒一行，不加（不受全域設定影響）" '[ "$RC" -eq 0 ] && [ "$(printf "%s\n" "$OUT" | grep -c "\.mcp\.json")" = 1 ] && [ "$(count_line "$P/.gitignore" .mcp.json)" = 0 ] && [ "$(count_line "$P/.gitignore" .claude/worktrees/)" = 1 ]'
check "LF 的檔補的也是 LF" '[ "$(crs "$P/.gitignore")" = 0 ]'
P="$T/wide"; project "$P"; printf '/.claude\n.claude-backups\n.mcp*\n' >"$P/.gitignore"
cp "$P/.gitignore" "$T/before"
yes_run "$P" 0
check "已用更廣的寫法忽略 → 不補、不提醒" '[ "$RC" -eq 0 ] && cmp -s "$P/.gitignore" "$T/before" && ! anywhere .mcp.json'
P="$T/negate"; project "$P"
printf '.mcp.json\n.claude/*\n!.claude/taskmaster-data/\n!.claude/worktrees/\n!.claude/sessions/\n!.claude/sessions/auto-precompact-keep.md\n!.claude/settings.local.json\n' >"$P/.gitignore"
yes_run "$P" 0
check "專案用 ! 留進版控的 → 不補回忽略，並說明" '[ "$RC" -eq 0 ] && [ "$(for l in .claude/worktrees/ ".claude/sessions/auto-precompact-*.md" .claude/settings.local.json; do count_line "$P/.gitignore" "$l"; done | sort -u)" = 0 ] && printf "%s\n" "$OUT" | grep "用 !" | grep -qF .claude/worktrees/'
check "…其他的照補" '[ "$(count_line "$P/.gitignore" .claude/taskmaster-data/.last-verify)" = 1 ]'
P="$T/longer"; project "$P"
printf '!.mcp.json.example\n!.claude/settings.local.json.example\n!.claude/taskmaster-data/.current-task-mode\n' >"$P/.gitignore"
yes_run "$P" 0
check "例外行只是名字更長 → 照樣提醒 .mcp.json、照補；真的用 ! 留下的不補" '[ "$RC" -eq 0 ] && anywhere "沒有忽略 .mcp.json" && [ "$(for l in .claude/settings.local.json .claude/taskmaster-data/.current-task .claude/taskmaster-data/.current-task-mode; do count_line "$P/.gitignore" "$l"; done | tr "\n" " ")" = "1 1 0 " ] && printf "%s\n" "$OUT" | grep "用 !" | grep -q "：.claude/taskmaster-data/.current-task-mode$"'
P="$T/empty"; project "$P"; : >"$P/.gitignore"
yes_run "$P" 0
check "空的 .gitignore → 補上，開頭沒有空行" '[ "$RC" -eq 0 ] && [ -n "$(head -n 1 "$P/.gitignore")" ] && [ "$(count_line "$P/.gitignore" .claude-backups/)" = 1 ]'
P="$T/utf16"; project "$P"; printf '\377\376d\0i\0s\0t\0\n\0' >"$P/.gitignore"; cp "$P/.gitignore" "$T/before"
yes_run "$P" 0
check "UTF-16 的 .gitignore → 不動並說明" '[ "$RC" -eq 0 ] && cmp -s "$P/.gitignore" "$T/before" && anywhere UTF-16'

echo "▶ 3. 不碰的檔與舊檔清理"
P="$T/keep"; project "$P"
put "$P/.worktreeinclude" "自己的"; put "$P/.claude/settings.local.json" '{"自己的":1}'
put "$P/scripts/update-template.sh" "update v1"; put "$P/.mcp.json.linux.example" "example v1"
put "$P/scripts/deploy.sh" deploy
yes_run "$P" 0
check ".worktreeinclude、settings.local.json 已存在 → 不變" '[ "$RC" -eq 0 ] && is "$P/.worktreeinclude" 自己的 && is "$P/.claude/settings.local.json" "{\"自己的\":1}"'
check "沒改過的舊腳本與 .mcp.json 範本 → 清掉，有備份" '[ ! -e "$P/scripts/update-template.sh" ] && [ ! -e "$P/.mcp.json.linux.example" ] && [ -f "$(backup "$P")/old/scripts/update-template.sh" ]'
check "自己寫的 scripts/deploy.sh → 保留" 'is "$P/scripts/deploy.sh" deploy'
P="$T/keep2"; project "$P"; put "$P/scripts/update-template.sh" "改過的"
yes_run "$P" 0
check "改過的舊腳本 → 保留" '[ "$RC" -eq 0 ] && is "$P/scripts/update-template.sh" 改過的'

echo "▶ 4. .vscode/settings.json"
S=.vscode/settings.json
MANUAL="\"liveServer.settings.ignoreFiles\": [\"$GLOB\"]"
if command -v jq >/dev/null 2>&1; then
    key() { jq -c '."liveServer.settings.ignoreFiles"' "$1/$S" | tr -d '\r'; }
    P="$T/vs-new"; put "$P/.claude/agents/a.md" "a v1"
    run "$P" 1
    check "沒有 → 預覽列出會新增，--dry-run 不寫" '[ "$RC" -eq 0 ] && anywhere "$S" && ! anywhere "[dry]" && [ ! -e "$P/.vscode" ]'
    yes_run "$P" 0
    check "沒有 → 建立，帶 Live Server 的預設值" '[ "$RC" -eq 0 ] && [ "$(key "$P")" = "[\".vscode/**\",\"**/*.scss\",\"**/*.sass\",\"$GLOB\"]" ]'
    check "第二次 → 已是最新" 'second_run_is_quiet "$P"'
    P="$T/vs-array"; project "$P"
    printf '{\r\n    "z": 1,\r\n    "liveServer.settings.ignoreFiles": [\r\n        "**/*.ts"\r\n    ],\r\n    "a": 4\r\n}\r\n' >"$P/$S"
    cp "$P/$S" "$T/before"
    yes_run "$P" 0
    check "既有陣列 → 附加在尾端，其他鍵與順序不變" '[ "$RC" -eq 0 ] && [ "$(key "$P")" = "[\"**/*.ts\",\"$GLOB\"]" ] && [ "$(jq -c "[keys_unsorted, .z, .a]" "$P/$S" | tr -d "\r")" = "[[\"z\",\"liveServer.settings.ignoreFiles\",\"a\"],1,4]" ]'
    check "CRLF 與 4 格縮排保留，先備份" '[ "$(crs "$P/$S")" = "$(lines "$P/$S")" ] && sed -n 2p "$P/$S" | grep -q "^    \"z\"" && cmp -s "$T/before" "$(backup "$P")/old/$S"'
    P="$T/vs-tab"; project "$P"; printf '{\n\t"a": 1\n}\n' >"$P/$S"
    yes_run "$P" 0
    check "沒有這個鍵 → 加上並帶預設值，tab 縮排保留" '[ "$RC" -eq 0 ] && [ "$(jq "[.a, (.\"liveServer.settings.ignoreFiles\" | length)] | add" "$P/$S" | tr -d "\r")" = 5 ] && [ "$(sed -n 2p "$P/$S" | tr "\t" T)" = "T\"a\": 1," ]'
    for c in '{\n  // 我的設定\n  "a": 1\n}\n' '{"a": 1,}\n' '{"liveServer.settings.ignoreFiles": "**/*.ts"}\n'; do
        P="$T/vs-manual"; rm -rf "$P"; project "$P"; printf "$c" >"$P/$S"; cp "$P/$S" "$T/before"
        yes_run "$P" 0
        check "有註解、尾逗號或不是陣列 → 不變，印出手動要加的那行：$(printf '%s' "$c" | cut -c1-24)" '[ "$RC" -eq 0 ] && cmp -s "$P/$S" "$T/before" && anywhere "$MANUAL"'
    done
    printf '{\n  // 我的設定\n  "liveServer.settings.ignoreFiles": ["%s"]\n}\n' "$GLOB" >"$P/$S"
    run "$P" 0
    check "有註解但已手動加好 → 不再提醒" '[ "$RC" -eq 0 ] && ! anywhere "$MANUAL"'
else
    for i in 1 2 3 4 5 6 7 8 9 10; do skip "沒有 jq"; done
fi
cat >"$T/nojq" <<'EOS'
command() { if [ "$*" = "-v jq" ]; then return 1; fi; builtin command "$@"; }
EOS
P="$T/vs-nojq"; project "$P"; put "$P/$S" '{"a": 1}'
BASH_ENV="$T/nojq" yes_run "$P" 0
check "沒有 jq → 不變，印出手動要加的那行，其他照常" '[ "$RC" -eq 0 ] && is "$P/$S" "{\"a\": 1}" && anywhere "$MANUAL" && [ -f "$P/.gitignore" ]'

echo "▶ 5. docs/ 舊檔名"
A=docs/12_frontend_architecture.md; A2=docs/frontend-architecture.md
I=docs/17_frontend_information_architecture.md; I2=docs/frontend-information-architecture.md
docs() {
    project "$1"
    put "$1/$A" "# 前端架構"
    put "$1/$I" "見 [前端架構](./12_frontend_architecture.md)"
    printf '[IA](./17_frontend_information_architecture.md)；112_frontend_architecture.md、12_frontend_architecture.md.bak 不是。\r\n看 12_frontend_architecture.md.' >"$1/docs/sub.md"
    put "$1/docs/sub/note.md" "[IA](../17_frontend_information_architecture.md)"
    put "$1/docs/無關.md" "無關"
    put "$1/README.md" "docs/12_frontend_architecture.md"
}
repo() { gitq init "$1"; git -C "$1" config core.autocrlf false; gitq -C "$1" add -A; gitq -C "$1" commit -m init; }
P="$T/文 件"; docs "$P"; repo "$P"
cp -R "$P/docs" "$T/docs-before"
before="$(snap "$P")"
run "$P" 1
check "--dry-run → 列出改名與會更新連結的檔，不改名" '[ "$RC" -eq 0 ] && anywhere "$A → $A2" && anywhere "$I → $I2" && anywhere docs/sub.md && ! anywhere docs/無關.md && [ "$(snap "$P")" = "$before" ]'
yes_run "$P" 0
check "只有舊檔 → 改名、舊檔不留" '[ "$RC" -eq 0 ] && is "$P/$A2" "# 前端架構" && [ -f "$P/$I2" ] && [ ! -e "$P/$A" ] && [ ! -e "$P/$I" ]'
check "連結換成新檔名；相似的檔名、CRLF、檔尾沒換行都不變" 'is "$P/$I2" "見 [前端架構](./frontend-architecture.md)" && printf "[IA](./frontend-information-architecture.md)；112_frontend_architecture.md、12_frontend_architecture.md.bak 不是。\r\n看 frontend-architecture.md." | cmp -s - "$P/docs/sub.md"'
check "docs/ 以外的檔不改" 'is "$P/README.md" docs/12_frontend_architecture.md'
check "git 追蹤的檔 → 保留歷史（暫存區是改名）" '[ "$(git -C "$P" status --porcelain | grep -c "^R")" = 2 ]'
check "改到的檔都有備份，沒改的不備份" '(cd "$T/docs-before" && rm 無關.md) && diff -r "$T/docs-before" "$(backup "$P")/old/docs"'
check "結尾說明還原後新舊檔名都會在" 'printf "%s\n" "$OUT" | grep -A6 "^還原" | grep -qF "$A2"'
check "第二次 → 已是最新" 'second_run_is_quiet "$P"'
P="$T/docs-both"; docs "$P"; put "$P/$A2" 新的; before="$(snap "$P/docs" | grep -v sub.md | grep -v 17_)"
yes_run "$P" 0
check "新舊檔名都在 → 兩份都不動並提醒；另一份照常改名，連結沒變就不列出" '[ "$RC" -eq 0 ] && ! anywhere "${I}：連結" && is "$P/$A" "# 前端架構" && is "$P/$A2" 新的 && anywhere "都在" && [ -f "$P/$I2" ] && is "$P/$I2" "見 [前端架構](./12_frontend_architecture.md)"'
P="$T/docs-lock"; docs "$P"; repo "$P"; : >"$P/.git/index.lock"
yes_run "$P" 0
check "git mv 失敗 → 不中止，改用一般改名，後面照做" '[ "$RC" -eq 0 ] && [ -f "$P/$A2" ] && [ ! -e "$P/$A" ] && [ -f "$P/.claude/template.lock" ]'
P="$T/docs-nogit"; docs "$P"
yes_run "$P" 0
check "不是 git repo → 一樣改名" '[ "$RC" -eq 0 ] && [ -f "$P/$A2" ] && [ ! -e "$P/$A" ]'

P="$T/docs-paths"; project "$P"; put "$P/$A" x
cat >"$P/docs/a.md" <<'EOS'
要換：./12_frontend_architecture.md docs/12_frontend_architecture.md ../docs/12_frontend_architecture.md /docs/12_frontend_architecture.md `12_frontend_architecture.md` 參考:12_frontend_architecture.md
不換：archive/12_frontend_architecture.md ./archive/12_frontend_architecture.md ../12_frontend_architecture.md 舊/12_frontend_architecture.md
不換：https://x.test/docs/12_frontend_architecture.md https://x.test/?f=docs/12_frontend_architecture.md
EOS
put "$P/docs/old/12_frontend_architecture.md" 另一份
put "$P/docs/old/b.md" "./12_frontend_architecture.md ../12_frontend_architecture.md ../../docs/12_frontend_architecture.md"
yes_run "$P" 0
check "只換指到 docs/ 那個檔的連結；別的資料夾、網址不換" '[ "$RC" -eq 0 ] && is "$P/docs/a.md" "要換：./frontend-architecture.md docs/frontend-architecture.md ../docs/frontend-architecture.md /docs/frontend-architecture.md \`frontend-architecture.md\` 參考:frontend-architecture.md
不換：archive/12_frontend_architecture.md ./archive/12_frontend_architecture.md ../12_frontend_architecture.md 舊/12_frontend_architecture.md
不換：https://x.test/docs/12_frontend_architecture.md https://x.test/?f=docs/12_frontend_architecture.md"'
check "子資料夾照它自己的位置判斷" 'is "$P/docs/old/b.md" "./12_frontend_architecture.md ../frontend-architecture.md ../../docs/frontend-architecture.md" && is "$P/docs/old/12_frontend_architecture.md" 另一份'
P="$T/docs-readonly"; docs "$P"; chmod 444 "$P/docs/sub.md"
if [ ! -w "$P/docs/sub.md" ]; then
    cp -R "$P/docs" "$T/docs-ro"
    yes_run "$P" 0
    check "有舊連結的檔不能改 → 改名與連結整組不做，說明是哪個檔，其他照常" '[ "$RC" -eq 0 ] && diff -r "$T/docs-ro" "$P/docs" && printf "%s\n" "$OUT" | grep 沒有改名 | grep -qF docs/sub.md && [ -f "$P/.gitignore" ]'
    chmod 000 "$P/docs/sub.md"
    run "$P" 0
    check "docs/ 有檔讀不到 → 一樣整組不做並說明" '[ "$RC" -eq 0 ] && [ -f "$P/$A" ] && anywhere 沒有改名'
else
    skip "這個環境的權限擋不住寫入"; skip "這個環境的權限擋不住讀取"
fi
P="$T/docs-backslash"; docs "$P"
# Windows 的檔名不能有反斜線
if [ -z "$(command -v cygpath)" ] && put "$P/docs/a\\tb.md" "無關" 2>/dev/null; then
    put "$P/docs/a\\tb.md" "./12_frontend_architecture.md"
    yes_run "$P" 0
    check "檔名含反斜線又有舊連結 → 整組不做並說明，其他照常完成" '[ "$RC" -eq 0 ] && [ -f "$P/$A" ] && [ ! -e "$P/$A2" ] && printf "%s\n" "$OUT" | grep 沒有改名 | grep -qF "a\\tb.md" && [ -f "$P/.claude/template.lock" ]'
    put "$P/docs/a\\tb.md" "無關"
    yes_run "$P" 0
    check "檔名含反斜線但沒有舊連結 → 照常改名" '[ "$RC" -eq 0 ] && [ -f "$P/$A2" ]'
else
    skip "這個平台的檔名不能有反斜線"; skip "這個平台的檔名不能有反斜線"
fi

echo "▶ 6. 只有根目錄的補充時"
P="$T/only"; project "$P"; yes_run "$P" 0; printf 'dist/\n' >"$P/.gitignore"
rm -rf "$P/.claude-backups"
before="$(snap "$P")"
run "$P" 0
check "要先問；不能問 → 非 0、不變" '[ "$RC" -ne 0 ] && ! anywhere 已是最新 && ! anywhere 沒有要變更的檔 && [ "$(snap "$P")" = "$before" ]'
ANSWER=$'n\n' run "$P" 0
check "回答 n → 不變" '[ "$RC" -ne 0 ] && [ "$(snap "$P")" = "$before" ]'
ANSWER=$'y\n' run "$P" 0
check "回答 y → 補上，結尾算進更新" '[ "$RC" -eq 0 ] && [ "$(count_line "$P/.gitignore" .claude-backups/)" = 1 ] && anywhere "更新 1、"'
P="$T/take"; docs "$P"; printf 'dist/\n' >"$P/.gitignore"; put "$P/.claude/agents/a.md" 改過; rm -r "$P/.vscode"
yes_run "$P" 0 --take .claude/agents/a.md
check "--take → 三項都略過" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/a.md" "a v1" && is "$P/.gitignore" dist/ && [ ! -e "$P/.vscode" ] && [ -f "$P/$A" ]'

echo "▶ 7. 預覽之後變動、寫入失敗"
P="$T/race"; docs "$P"; printf 'dist/\n' >"$P/.gitignore"
meddle() { echo late >>"$P/.gitignore"; echo late >>"$P/docs/sub.md"; put "$P/$S" '{"late": 1}'; }
rm -r "$P/.vscode"
run_while meddle "$P"
check "剛改過的 .gitignore、剛建立的 settings.json → 不動並列出，備份不留舊的" '[ "$RC" -eq 0 ] && is "$P/.gitignore" "dist/
late" && is "$P/$S" "{\"late\": 1}" && anywhere "預覽之後又變動過" && [ ! -e "$(backup "$P")/old/.gitignore" ]'
check "docs/ 有檔剛改過 → 改名與連結整組不做，免得連結對不上" '[ -f "$P/$A" ] && [ ! -e "$P/$A2" ] && is "$P/$I" "見 [前端架構](./12_frontend_architecture.md)"'
yes_run "$P" 0
check "再跑一次 → 全部做完" '[ "$RC" -eq 0 ] && [ -f "$P/$A2" ] && grep -q late "$P/docs/sub.md" && [ "$(count_line "$P/.gitignore" late)" = 1 ] && [ "$(count_line "$P/.gitignore" .claude-backups/)" = 1 ] && second_run_is_quiet "$P"'

files() { (cd "$1" && find . -type f ! -path './.claude-backups/*' -exec cksum {} + | sort -k3); }
broken() { docs "$1"; printf 'dist/\n' >"$1/.gitignore"; }
P="$T/once"; broken "$P"; yes_run "$P" 0; files "$P" >"$T/files-once"
mkdir -p "$T/fake"
for at in 1 2 3 4 5; do
    P="$T/broken$at"; broken "$P"; echo 0 >"$T/count.n"
    printf '#!/usr/bin/env bash\nread -r n <"%s"; n=$((n + 1)); echo "$n" >"%s"\n[ "$n" -lt %s ] || { echo "mv: No space left on device" >&2; exit 1; }\nexec "%s" "$@"\n' \
        "$T/count.n" "$T/count.n" "$at" "$(command -v mv)" >"$T/fake/mv"
    chmod +x "$T/fake/mv"
    PATH="$T/fake:$PATH" yes_run "$P" 0; first="$RC"; said="$OUT"
    yes_run "$P" 0
    check "第 $at 次搬檔起都失敗 → 說做到哪裡，重跑的結果與一次跑完相同" '[ "$first" -ne 0 ] && printf "%s" "$said" | grep -q 沒有做完 && [ "$RC" -eq 0 ] && files "$P" >"$T/files-again" && cmp -s "$T/files-once" "$T/files-again"'
done

P="$T/renamed-then-broken"; broken "$P"
printf '#!/usr/bin/env bash\ncase "$*" in *template.lock*) exit 1 ;; esac\nexec "%s" "$@"\n' "$(command -v mv)" >"$T/fake/mv"
PATH="$T/fake:$PATH" yes_run "$P" 0; first="$RC"
yes_run "$P" 0
check "上次改名後才中斷 → 重跑的還原說明仍提到改過名的檔，各一次" '[ "$first" -ne 0 ] && [ "$RC" -eq 0 ] && [ "$(printf "%s\n" "$OUT" | grep 新舊檔名 | grep -cF "$A2")" = 1 ] && [ "$(printf "%s\n" "$OUT" | grep 新舊檔名 | grep -cF "$I2")" = 1 ] && ! anywhere "No such file"'

P="$T/late"; broken "$P"
printf '#!/usr/bin/env bash\n[ -e "%s" ] || { : >"%s"; echo late >>"%s"; echo late >>"%s"; }\nexec "%s" "$@"\n' \
    "$T/late-done" "$T/late-done" "$P/.gitignore" "$P/docs/sub.md" "$(command -v mv)" >"$T/fake/mv"
PATH="$T/fake:$PATH" yes_run "$P" 0
check "寫入期間才存檔 → 不蓋掉、列出，docs/ 整組不做" '[ "$RC" -eq 0 ] && is "$P/.gitignore" "dist/
late" && grep -q late "$P/docs/sub.md" && [ -f "$P/$A" ] && [ ! -e "$P/$A2" ] && anywhere "預覽之後又變動過"'

echo "▶ 8. 符號連結與權限"
if ln -s x "$T/probe" 2>/dev/null && [ -L "$T/probe" ]; then
    P="$T/links"; project "$P"; mkdir "$T/外面"
    docs "$T/外面/p"; mv "$T/外面/p/docs" "$T/外面/docs"; ln -s "$T/外面/docs" "$P/docs"
    put "$T/外面/ignore" "dist/"; ln -s "$T/外面/ignore" "$P/.gitignore"
    rm -r "$P/.vscode"; mkdir "$T/外面/vs"; ln -s "$T/外面/vs" "$P/.vscode"
    outside="$(snap "$T/外面")"
    yes_run "$P" 0
    check ".gitignore、.vscode、docs 是連結 → 專案外都不動，其他照常" '[ "$RC" -eq 0 ] && [ "$(snap "$T/外面")" = "$outside" ] && [ -L "$P/.gitignore" ] && [ -L "$P/.vscode" ] && [ -f "$P/.claude/template.lock" ] && anywhere .vscode/settings.json'
else
    skip "這個平台建不出符號連結"
fi
P="$T/readonly"; project "$P"; printf 'dist/\n' >"$P/.gitignore"; chmod 444 "$P/.gitignore"
if [ ! -w "$P/.gitignore" ]; then
    yes_run "$P" 0
    check "唯讀的 .gitignore → 不動並說明" '[ "$RC" -eq 0 ] && is "$P/.gitignore" dist/ && anywhere "不能讀寫"'
else
    skip "這個環境的權限擋不住寫入"
fi
P="$T/mode"; project "$P"; printf 'dist/\n' >"$P/.gitignore"; chmod 640 "$P/.gitignore"
mode() { ls -l "$1" | cut -c1-10; }
m="$(mode "$P/.gitignore")"
yes_run "$P" 0
check "原本的權限保留" '[ "$RC" -eq 0 ] && [ "$(lines "$P/.gitignore")" -gt 1 ] && [ "$(mode "$P/.gitignore")" = "$m" ]'

echo
echo "通過 ${PASS}／失敗 ${FAIL}／略過 $SKIP"
[ "$FAIL" -eq 0 ]
