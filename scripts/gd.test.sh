#!/usr/bin/env bash
# gd.test.sh — scripts/gd.sh 的測試
#
# 全部在 mktemp -d 的沙箱裡：假模板 repo、本機 bare repo 當 origin、假家目錄，
# gd-engine.sh／gd-setup.sh 是只記錄收到什麼的假版本。最後一組例外，用這個 checkout 已 commit 的內容真的裝。不連網。
#
# 用法：bash scripts/gd.test.sh
# 退出碼：0 = 全過，1 = 有失敗

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO/scripts/gd.sh"

PASS=0; FAIL=0; SKIP=0
# mktemp 失敗時 cd "" 會留在目前資料夾，結束時的 rm -rf 就刪到它
D="$(mktemp -d)" && [ -n "$D" ] || exit 1
T="$(cd "$D" && pwd -P)" || exit 1
trap 'rm -rf "$T"' EXIT

ok()    { PASS=$((PASS + 1)); printf '  ✓ %s\n' "$1"; }
bad()   { FAIL=$((FAIL + 1)); printf '  ✗ %s\n' "$1"; printf 'rc=%s\n%s\n' "${RC:-}" "${OUT:-}" | head -20 | sed 's/^/      /'; }
skip()  { SKIP=$((SKIP + 1)); printf '  - 略過：%s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# 從 git hook 觸發時會帶 GIT_DIR，它蓋過 git -C，會寫進真的 repo
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GD_LOG="$T/log"
unset GD_TEMPLATE GD_REF USERPROFILE
mkdir -p "$HOME" "$T/tmp" "$T/elsewhere"
git config --global commit.gpgsign false

# Git Bash 不會替含單引號的路徑轉成 Windows 格式，測試自己呼叫 git 時先轉好
if command -v cygpath >/dev/null 2>&1; then
    git() {
        local a args=()
        for a in "$@"; do
            case "$a" in "$T"/*) a="$(cygpath -m "$a")" ;; esac
            args+=("$a")
        done
        command git "${args[@]}"
    }
fi
gitq() { git -c init.defaultBranch=main "$@" >/dev/null 2>&1; }

# ── 假的 origin：c0 沒有任何腳本（舊分支用）、v1、v2 ──
ORIGIN="$T/origin.git"
W="$T/writer"
gitq init --bare "$ORIGIN"
gitq init "$W"
echo old >"$W/README.md"
gitq -C "$W" add README.md
gitq -C "$W" commit -m c0
C0="$(git -C "$W" rev-parse HEAD)"

mkdir -p "$W/scripts/lib"
cp "$SCRIPT" "$W/scripts/gd.sh"
cat >"$W/scripts/lib/gd-engine.sh" <<'EOF'
{
    echo "CALLED=engine"
    for v in GD_TEMPLATE GD_COMMIT GD_SRC GD_DEST GD_TMP GD_DRY_RUN GD_YES GD_SHALLOW; do
        eval "printf '%s=%s\n' $v \"\${$v-<unset>}\""
    done
    for a in "$@"; do printf 'ARG=%s\n' "$a"; done
    echo "VERSION=$(cat "$GD_SRC/VERSION")"
    echo "CR=$(tr -cd '\r' <"$GD_SRC/VERSION" | wc -c | tr -d ' ')"
    [ -d "$GD_TMP" ] && [ -w "$GD_TMP" ] && : >"$GD_TMP/probe" && echo "TMP_OK=1"
} >"$GD_LOG"
echo "預覽：假 engine"
if [ "${FAKE_READ:-0}" = 1 ]; then read -r line; echo "STDIN=$line" >>"$GD_LOG"; fi
if [ "${FAKE_INT:-0}" = 1 ]; then kill -INT "$PPID"; kill -INT "$$"; sleep 5; fi
exit "${FAKE_RC:-0}"
EOF
cat >"$W/scripts/lib/gd-setup.sh" <<'EOF'
{
    echo "CALLED=setup"
    echo "GD_TEMPLATE=$GD_TEMPLATE"
    echo "GD_TMP=$GD_TMP"
    for a in "$@"; do printf 'ARG=%s\n' "$a"; done
    [ -d "$GD_TMP" ] && [ -w "$GD_TMP" ] && echo "TMP_OK=1"
} >"$GD_LOG"
if [ "${FAKE_READ:-0}" = 1 ]; then read -r line; echo "STDIN=$line" >>"$GD_LOG"; fi
exit "${FAKE_RC:-0}"
EOF
echo v1 >"$W/VERSION"
gitq -C "$W" add scripts VERSION
gitq -C "$W" commit -m v1
gitq -C "$W" remote add origin "$ORIGIN"
gitq -C "$W" push origin main

# 名稱含 $ 與單引號：給人照貼的指令要跳脫得對
TPL="$T/模 板 \$HOME's"
gitq clone "$ORIGIN" "$TPL"
gitq -C "$TPL" checkout -b old "$C0"
echo dirty >>"$TPL/README.md"
echo untracked >"$TPL/untracked.txt"

echo v2 >"$W/VERSION"
gitq -C "$W" commit -am v2
gitq -C "$W" push origin main
V2="$(git -C "$W" rev-parse HEAD)"

# 安裝好的啟動檔會把 gd.sh 取到暫存檔再帶 GD_TEMPLATE 執行
GD="$T/launched-gd.sh"
cp "$SCRIPT" "$GD"

IN=/dev/null
run_at() {  # $1=cwd，$2=腳本，其餘是參數
    local cwd="$1" script="$2"; shift 2
    rm -f "$GD_LOG"
    OUT="$(cd "$cwd" && TMPDIR="$T/tmp" "$BASH" "$script" "$@" 2>&1 <"$IN")"; RC=$?
}
run() { GD_TEMPLATE="$TPL" run_at "$T/elsewhere" "$GD" "$@"; }
answer() { printf '%s\n' "$@" >"$T/answer"; IN="$T/answer"; }
val() { sed -n "s/^$1=//p" "$GD_LOG" 2>/dev/null | head -1; }
args() { sed -n 's/^ARG=//p' "$GD_LOG" 2>/dev/null | tr '\n' '|'; }
called() { [ -f "$GD_LOG" ]; }
tmp_clean() { [ -z "$(ls -A "$T/tmp")" ]; }

PROJ="$T/專 案"

echo "▶ 1. 模板停在舊分支、有未 commit 與未追蹤的檔"
snapshot() {
    git -C "$TPL" branch --show-current
    git -C "$TPL" rev-parse HEAD
    git -C "$TPL" status --porcelain
    cat "$TPL/README.md" "$TPL/untracked.txt"
}
before="$(snapshot)"
run "$PROJ"
check "exit 0" '[ "$RC" -eq 0 ]'
check "engine 拿到的是 origin 最新 main 的內容" '[ "$(val VERSION)" = v2 ] && [ "$(val GD_COMMIT)" = "$V2" ]'
check "模板的分支、status、檔案內容不變" '[ "$(snapshot)" = "$before" ]'

echo "▶ 2. engine 介面（共同規格第 8 點）"
check "GD_TEMPLATE 是模板主目錄" '[ "$(val GD_TEMPLATE)" -ef "$TPL" ]'
check "GD_SRC、GD_TMP 是兩個不同的暫存目錄、GD_TMP 可寫" '[ -n "$(val GD_SRC)" ] && [ "$(val GD_SRC)" != "$(val GD_TMP)" ] && [ "$(val TMP_OK)" = 1 ]'
check "GD_DEST 是目標絕對路徑，gd 不先建立" '[ "$(val GD_DEST)" = "$PROJ" ] && [ ! -e "$PROJ" ]'
check "旗標預設都是 0、沒有參數" '[ "$(val GD_DRY_RUN)$(val GD_YES)$(val GD_SHALLOW)" = 000 ] && [ -z "$(args)" ]'
check "正常結束後暫存目錄不殘留" 'tmp_clean'
run "$PROJ" --dry-run --yes --take "a.md" --take ".claude/b c.md"
check "--dry-run／--yes 變成 1" '[ "$(val GD_DRY_RUN)$(val GD_YES)" = 11 ]'
check "--take 可重複、值原樣傳" '[ "$(args)" = "--take|a.md|--take|.claude/b c.md|" ]'
run_at "$T/elsewhere" "$GD" "$PROJ"
check "沒有 GD_TEMPLATE、腳本位置與目前資料夾都不是模板 → 停下" '[ "$RC" -ne 0 ] && ! called'
GD_TEMPLATE="$TPL" run_at "$T/elsewhere" "$GD" "../elsewhere/新的"
check "相對路徑換成絕對路徑" '[ "$(val GD_DEST)" = "$T/elsewhere/新的" ]'
FAKE_RC=7 run "$PROJ"
check "engine 非 0 → 同一個結束碼" '[ "$RC" -eq 7 ]'
check "engine 失敗後暫存目錄不殘留" 'tmp_clean'
answer "回答內容"
FAKE_READ=1 run "$PROJ"
check "標準輸入留給 engine 讀" '[ "$(val STDIN)" = "回答內容" ]'
IN=/dev/null
FAKE_INT=1 run "$PROJ"
check "Ctrl-C → 非 0 且暫存目錄不殘留" '[ "$RC" -ne 0 ] && called && tmp_clean'
GD_REF="$C0" run "$PROJ"
check "版本裡沒有 engine → 非 0、暫存目錄不殘留" '[ "$RC" -ne 0 ] && ! called && tmp_clean && printf "%s" "$OUT" | grep -qF "裡沒有 scripts/lib/gd-engine.sh"'
git -C "$TPL" config core.autocrlf true
run "$PROJ"
check "模板設 core.autocrlf=true，解出的內容仍不含 CR" '[ "$(val CR)" = 0 ]'
git -C "$TPL" config --unset core.autocrlf

echo "▶ 3. 選項"
for opt in --prune --no-backup --claude-only --nope; do
    run "$PROJ" "$opt"
    check "$opt 報錯、不執行" '[ "$RC" -ne 0 ] && ! called'
done
run "$PROJ" --take
check "--take 缺值報錯" '[ "$RC" -ne 0 ] && ! called'
run "$PROJ" "$T/another"
check "兩個路徑報錯" '[ "$RC" -ne 0 ] && ! called'
run "$PROJ" --name x
check "沒有 --setup 的 --name 報錯" '[ "$RC" -ne 0 ] && ! called'

echo "▶ 4. --setup 與三種執行方式"
answer "y"
FAKE_READ=1 run --setup --name mygd
check "setup 收到 --name，GD_TEMPLATE、GD_TMP 正確" '[ "$(val CALLED)" = setup ] && [ "$(args)" = "--name|mygd|" ] && [ "$(val GD_TEMPLATE)" -ef "$TPL" ] && [ "$(val TMP_OK)" = 1 ]'
check "標準輸入留給 setup 讀" '[ "$(val STDIN)" = y ]'
IN=/dev/null
FAKE_RC=5 run --setup
check "setup 的結束碼原樣傳回、沒有多餘參數" '[ "$RC" -eq 5 ] && [ -z "$(args)" ] && tmp_clean'
run --setup --dry-run
check "--setup 不接受 --dry-run" '[ "$RC" -ne 0 ] && ! called'
run --setup "$PROJ"
check "--setup 不接受專案路徑" '[ "$RC" -ne 0 ] && ! called'

TPL2="$T/tpl2"
gitq clone "$ORIGIN" "$TPL2"
run_at "$T/elsewhere" "$TPL2/scripts/gd.sh" "$PROJ"
check "從 repo 裡的檔執行 → 用腳本所在的 repo" '[ "$RC" -eq 0 ] && [ "$(val GD_TEMPLATE)" -ef "$TPL2" ]'
rm -f "$GD_LOG"
OUT="$(cd "$TPL" && TMPDIR="$T/tmp" "$BASH" <(git -C "$TPL" show origin/main:scripts/gd.sh) --setup 2>&1 </dev/null)"; RC=$?
check "bash <(git show …) --setup → 用目前資料夾（停在舊分支也行）" '[ "$RC" -eq 0 ] && [ "$(val CALLED)" = setup ] && [ "$(val GD_TEMPLATE)" -ef "$TPL" ]'
check "bash <(git show …) 後模板分支與檔案不變" '[ "$(snapshot)" = "$before" ]'
WT="$TPL2/.claude/worktrees/wt"
gitq -C "$TPL2" worktree add -b wt "$WT"
OUT="$(cd "$WT" && TMPDIR="$T/tmp" "$BASH" <(git -C "$WT" show origin/main:scripts/gd.sh) --setup 2>&1 </dev/null)"; RC=$?
check "從模板的 worktree 執行 → GD_TEMPLATE 是主目錄" '[ "$RC" -eq 0 ] && [ "$(val GD_TEMPLATE)" -ef "$TPL2" ]'
GD_TEMPLATE="$T/elsewhere" run_at "$TPL2" "$GD" "$PROJ"
check "GD_TEMPLATE 不是模板 repo → 停下，不改用別的" '[ "$RC" -ne 0 ] && ! called'

echo "▶ 5. 目標檢查"
refused() {  # $1=說明，$2=目標
    run "$2"
    check "$1 → 拒絕" '[ "$RC" -ne 0 ] && ! called && printf "%s" "$OUT" | grep -qF "目標不"'
}
refused "假家目錄" "$HOME"
refused "/" "/"
refused "模板本身" "$TPL"
TWT="$TPL/.claude/worktrees/x"
gitq -C "$TPL" worktree add -b x "$TWT" "$V2"
refused "模板底下的 worktree" "$TWT"
refused "模板底下還不存在的資料夾" "$TPL/new/deep"
refused "用 .. 繞回模板" "$T/elsewhere/nope/../../${TPL##*/}"
refused "用 .. 繞回假家目錄" "$HOME/sub/.."
gitq -C "$TPL" worktree add -b outside "$T/outside-wt" "$V2"
refused "放在模板外面的模板 worktree" "$T/outside-wt"
gitq clone "$ORIGIN" "$T/second-clone"
refused "模板的第二份 clone" "$T/second-clone"
refused "第二份 clone 底下還不存在的資料夾" "$T/second-clone/new/deep"
gitq clone --separate-git-dir="$T/sep.git" "$ORIGIN" "$T/sep"
refused "git 目錄分開放的模板" "$T/sep"
if ln -s "$HOME" "$T/link-home" 2>/dev/null && [ -L "$T/link-home" ]; then
    refused "指到假家目錄的符號連結" "$T/link-home"
    ln -s "$TPL/scripts" "$T/link-tpl"
    refused "指到模板內的符號連結接 .." "$T/link-tpl/.."
else
    skip "這個平台建不出符號連結"; skip "這個平台建不出符號連結"
fi
: >"$T/afile"
refused "目標是檔案" "$T/afile"
mkdir "$T/profile"
USERPROFILE="$T/profile" run "$T/profile"
check "USERPROFILE → 拒絕" '[ "$RC" -ne 0 ] && ! called'

echo "▶ 6. 省略路徑"
P1="$T/proj git"; gitq init "$P1"; mkdir -p "$P1/src/deep"
GD_TEMPLATE="$TPL" run_at "$P1/src" "$GD"
check "在 專案/src 只打 gd → 停下並印出專案根目錄" '[ "$RC" -ne 0 ] && ! called && printf "%s" "$OUT" | grep -qF "gd '\''$P1'\''"'
check "src/ 底下沒有多出 .claude/" '[ ! -e "$P1/src/.claude" ]'
GD_TEMPLATE="$TPL" run_at "$P1" "$GD"
check "在專案根目錄只打 gd → 目標是它" '[ "$RC" -eq 0 ] && [ "$(val GD_DEST)" = "$P1" ]'
GD_TEMPLATE="$TPL" run_at "$P1/src" "$GD" .
check "明確給路徑 → 照做" '[ "$RC" -eq 0 ] && [ "$(val GD_DEST)" = "$P1/src" ]'
P2="$T/proj-nogit"; mkdir -p "$P2/.claude" "$P2/src"
GD_TEMPLATE="$TPL" run_at "$P2/src" "$GD"
check "沒有 git、有 .claude/ 的專案子資料夾 → 停下" '[ "$RC" -ne 0 ] && ! called && printf "%s" "$OUT" | grep -qF "gd '\''$P2'\''"'
mkdir -p "$HOME/.claude" "$HOME/fresh"
GD_TEMPLATE="$TPL" run_at "$HOME/fresh" "$GD"
check "家目錄的 .claude/ 不算專案根目錄" '[ "$RC" -eq 0 ] && [ "$(val GD_DEST)" = "$HOME/fresh" ]'

echo "▶ 7. Windows 路徑"
if command -v cygpath >/dev/null 2>&1; then
    run "$(cygpath -w "$T/win 專案")"
else
    mkdir -p "$T/fakebin"
    cat >"$T/fakebin/cygpath" <<EOF
#!/usr/bin/env bash
case "\$1 \$2" in
    '-u D:\\work\\my app') echo "$T/win 專案" ;;
    -u\ *) printf '%s\n' "\$2" ;;
    *) printf '%s\n' "\$2" ;;
esac
EOF
    chmod +x "$T/fakebin/cygpath"
    PATH="$T/fakebin:$PATH" run 'D:\work\my app'
fi
check "D:\\… 先經 cygpath 轉成 POSIX 路徑" '[ "$RC" -eq 0 ] && [ "$(val GD_DEST)" = "$T/win 專案" ]'

if command -v cygpath >/dev/null 2>&1; then
    run '//server/share/app'
else
    PATH="$T/fakebin:$PATH" run '//server/share/app'
fi
check "Windows 網路路徑 → 停下，不當成本機路徑" '[ "$RC" -ne 0 ] && ! called && printf "%s" "$OUT" | grep -qF "網路路徑"'

REAL_GIT="$(type -P git)"
mkdir -p "$T/winbin"
cat >"$T/winbin/git" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do case "\$a" in /*"'"*) echo "收到沒轉換的路徑：\$a" >&2; exit 128 ;; esac; done
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$T/winbin/git"
PATH="$T/winbin:$PATH" run "$T/elsewhere/quote" --dry-run
check "模板路徑含單引號（Git Bash 不會轉換這種參數）→ 不把它當參數傳給 git" '[ "$RC" -eq 0 ] && called'

echo "▶ 8. origin 連不到"
git -C "$TPL" remote set-url origin "$T/不存在.git"
SHORT="$(git -C "$TPL" rev-parse --short origin/main)"
DATE="$(git -C "$TPL" log -1 --date=short --format=%cd origin/main)"
N="$T/nochange"; mkdir -p "$N"; echo keep >"$N/f"
answer n
run "$N"
check "輸入 n → 非 0、engine 沒執行、專案沒變" '[ "$RC" -ne 0 ] && ! called && [ "$(ls -A "$N")" = f ] && [ "$(cat "$N/f")" = keep ]'
IN=/dev/null
run "$N"
check "不能問且沒帶 --offline → 非 0，訊息含本機版本的 commit 與日期" '[ "$RC" -ne 0 ] && ! called && printf "%s" "$OUT" | grep -qF "$SHORT" && printf "%s" "$OUT" | grep -qF "$DATE"'
run "$N" --yes
check "--yes 不能代替 --offline" '[ "$RC" -ne 0 ] && ! called'
answer y "給 engine 的"
FAKE_READ=1 run "$N"
check "輸入 y → 用本機版本，剩下的輸入留給 engine" '[ "$RC" -eq 0 ] && [ "$(val VERSION)" = v2 ] && [ "$(val STDIN)" = "給 engine 的" ]'
IN=/dev/null
run "$N" --offline --dry-run
check "--offline --dry-run → 用本機版本印出預覽" '[ "$RC" -eq 0 ] && [ "$(val GD_COMMIT)" = "$V2" ] && [ "$(val GD_DRY_RUN)" = 1 ] && printf "%s" "$OUT" | grep -qF "預覽"'
GD_REF="$V2" run "$N"
check "GD_REF 指定版本就不抓取" '[ "$RC" -eq 0 ] && [ "$(val GD_COMMIT)" = "$V2" ] && ! printf "%s" "$OUT" | grep -qF "抓不到"'
git -C "$TPL2" remote set-url origin "$T/不存在.git"
git -C "$TPL2" update-ref -d refs/remotes/origin/main
GD_TEMPLATE="$TPL2" run_at "$T/elsewhere" "$GD" "$N" --offline
check "本機沒有任何版本 → 停下" '[ "$RC" -ne 0 ] && ! called && tmp_clean && printf "%s" "$OUT" | grep -qF "本機也沒有抓過任何版本"'
git -C "$TPL" remote set-url origin "$ORIGIN"
gitq -C "$TPL" fetch origin

run "$PROJ"
check "抓取前先印一行，連線卡住時看得到在做什麼" 'printf "%s" "$OUT" | grep -qF "正在抓取最新版"'
echo v3 >"$W/VERSION"; gitq -C "$W" commit -am v3; gitq -C "$W" push origin main
run "$PROJ" --offline
check "--offline → 不連線，用本機已有的版本" '[ "$RC" -eq 0 ] && [ "$(val GD_COMMIT)" = "$V2" ] && ! printf "%s" "$OUT" | grep -qF "正在抓取"'
mkdir "$T/other"; gitq init "$T/other"
GIT_DIR="$T/other/.git" run "$PROJ"
check "環境裡的 GIT_DIR 指到別的 repo → 不受影響" '[ "$RC" -eq 0 ] && [ "$(val VERSION)" = v3 ]'

echo "▶ 9. 淺層 clone"
case "$ORIGIN" in
    /*) URL="file://$ORIGIN" ;;
    *)  URL="file:///$ORIGIN" ;;
esac
command -v cygpath >/dev/null 2>&1 && URL="file:///$(cygpath -m "$ORIGIN")"
S="$T/shallow"; gitq clone --depth 1 "$URL" "$S"
GD_TEMPLATE="$S" run_at "$T/elsewhere" "$GD" "$PROJ"
check "淺層 clone → 補抓完整歷史，GD_SHALLOW=0" '[ "$RC" -eq 0 ] && [ "$(val GD_SHALLOW)" = 0 ] && [ "$(git -C "$S" rev-parse --is-shallow-repository)" = false ]'
S2="$T/shallow2"; gitq clone --depth 1 "$URL" "$S2"
git -C "$S2" remote set-url origin "$T/不存在.git"
GD_TEMPLATE="$S2" run_at "$T/elsewhere" "$GD" "$PROJ" --offline
check "補不到 → GD_SHALLOW=1 並提示" '[ "$RC" -eq 0 ] && [ "$(val GD_SHALLOW)" = 1 ] && printf "%s" "$OUT" | grep -qF "無法辨認舊版，會多保留一些檔"'

echo "▶ 10. 還沒跑過 --setup 的提醒"
HINT="還沒安裝 gd 指令"
run "$PROJ"
check "沒有啟動檔 → 更新照做，結尾提醒一行" '[ "$RC" -eq 0 ] && printf "%s\n" "$OUT" | tail -1 | grep -qF -- "$HINT"'
CMD="$(printf '%s\n' "$OUT" | sed -n 's/^提示：.*執行 //p')"
rm -f "$GD_LOG"
(cd "$T/elsewhere" && TMPDIR="$T/tmp" "$BASH" -c "$CMD") >/dev/null 2>&1 </dev/null || true
check "模板停在舊分支，照抄提醒的指令也能執行 setup" '[ "$(val CALLED)" = setup ] && [ "$(val GD_TEMPLATE)" -ef "$TPL" ]'
run "$PROJ" --dry-run
check "--dry-run 不提醒" '! printf "%s" "$OUT" | grep -qF -- "$HINT"'
FAKE_RC=3 run "$PROJ"
check "更新失敗不提醒" '! printf "%s" "$OUT" | grep -qF -- "$HINT"'
mkdir -p "$HOME/.local/bin"
echo "# 別人的 gd" >"$HOME/.local/bin/gd"
run "$PROJ"
check "別人的 gd 不算裝過" 'printf "%s" "$OUT" | grep -qF -- "$HINT"'
printf '#!/usr/bin/env bash\n# gd-launcher-v1\n' >"$HOME/.local/bin/mygd"
run "$PROJ"
check "有含 gd-launcher-v1 的啟動檔（任何名稱）→ 不提醒" '[ "$RC" -eq 0 ] && ! printf "%s" "$OUT" | grep -qF -- "$HINT"'

echo "▶ 11. 用真的模板內容裝到空資料夾與既有專案"
# 假家目錄蓋掉了使用者的 safe.directory
git config --global safe.directory '*'
REAL="$(git -C "$REPO" rev-parse HEAD)"
RT="$T/tmp [1]"; mkdir "$RT"
install() {
    OUT="$(cd "$T/elsewhere" && TMPDIR="$RT" GD_REF="$REAL" "$BASH" "$SCRIPT" "$1" --yes --offline 2>&1 </dev/null)"; RC=$?
}
has_template() {
    [ -f "$1/.claude/scripts/check-counts.sh" ] && [ -f "$1/.claude/scripts/context-gc.sh" ] \
        && [ -f "$1/.claude/ui/_licenses/voltagent-awesome-design-md.txt" ] && [ -f "$1/.gitattributes" ]
}
P="$T/真 新"
install "$P"
check "新專案 → 裝好，.claude/scripts/ 與 _licenses/ 都在" '[ "$RC" -eq 0 ] && has_template "$P"'
# .vscode/ 要有 jq 才會建
check "根目錄只有這幾項：沒有 scripts/、tools/、CLAUDE.md、CLAUDE_TEMPLATE.md、.mcp.json 範本" '[ "$(ls -A "$P" | grep -vx .vscode | LC_ALL=C sort | tr "\n" " ")" = ".claude .gitattributes .gitignore .worktreeinclude " ]'
check "沒有 scripts/sync-ui-sources.sh（session-start.sh 靠它判斷是不是模板 repo）" '[ -f "$REPO/scripts/sync-ui-sources.sh" ] && [ -d "$P/.claude" ] && [ ! -e "$P/scripts/sync-ui-sources.sh" ]'
check "暫存資料夾的路徑有空白與中括號 → 照樣完成，不留東西" '[ "$RC" -eq 0 ] && [ -z "$(ls -A "$RT")" ]'

P="$T/真 舊"; gitq init "$P"
for f in .env .env.local .mcp.json CLAUDE.md README.md LICENSE .vscode/launch.json .idea/a.xml \
    node_modules/a.js src/node_modules/b.js .venv/x __pycache__/x.pyc src/old.bak src/tmp/a.txt \
    workshop/a.txt .github/workflows/template-ci.yml scripts/mine.sh scripts/check-counts.sh pic/a.png tools/t.sh design/README.md \
    .claude/taskmaster-data/wbs.md .claude/sessions/s.md .claude/qa-history/q.md .claude/logs/l.log \
    .claude/context/quality/mine.md .claude/coordination/handoffs/h.md .claude/hooks/tests/mine.sh .claude/tests/mine.sh; do
    mkdir -p "$(dirname "$P/$f")"; echo "專案的 $f" >"$P/$f"
done
sums() { (cd "$P" && find . -type f -exec cksum {} + | LC_ALL=C sort); }
sums >"$T/sums-before"
install "$P"
sums >"$T/sums-after"
check "既有專案 → 裝好" '[ "$RC" -eq 0 ] && has_template "$P"'
check "專案原有的檔（含 .env、.git/、跟模板同名的）全部還在，內容不變" '[ -s "$T/sums-before" ] && [ -z "$(LC_ALL=C comm -23 "$T/sums-before" "$T/sums-after")" ]'
check "scripts/ 只有專案自己的，沒有 CLAUDE_TEMPLATE.md 與 .mcp.json 範本" '[ "$(ls -A "$P/scripts" | LC_ALL=C sort | tr "\n" " ")" = "check-counts.sh mine.sh " ] && ! ls -A "$P" | grep -qE "^(CLAUDE_TEMPLATE\.md|\.mcp\.json\..*)$"'

echo "▶ 12. macOS 內建的 bash 3.2"
# 3.2 在 UTF-8 下會把緊接在 $NAME 後面的非 ASCII 位元組當成變數名稱的一部分，要寫成 ${NAME}
BARE="$(cd "$REPO/scripts" && LC_ALL=C grep -anE '\$[A-Za-z_][A-Za-z0-9_]*[^ -~[:cntrl:]]' gd*.sh lib/*.sh || true)"
OUT="$BARE"
check "變數後面緊接中文的都有加大括號" '[ -z "$BARE" ]'

echo
echo "通過 ${PASS}／失敗 ${FAIL}／略過 $SKIP"
[ "$FAIL" -eq 0 ]
