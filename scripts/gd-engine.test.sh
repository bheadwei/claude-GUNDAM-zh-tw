#!/usr/bin/env bash
# gd-engine.test.sh — scripts/lib/gd-engine.sh 的測試
#
# 全部在 mktemp -d 的沙箱裡：假模板 repo、假專案、假家目錄。不連網。
#
# 用法：bash scripts/gd-engine.test.sh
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
unset GD_TEMPLATE GD_REF USERPROFILE
mkdir -p "$HOME" "$T/tmp"
git config --global commit.gpgsign false

gitq() { git -c init.defaultBranch=main "$@" >/dev/null 2>&1; }
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" >"$1"; }

# 假模板：v1 → v2 → v3 → v4（合併，另有只在合併時產生的內容）→ v5
TPL="$T/模 板"
C="$TPL/.claude"
gitq init "$TPL"
git -C "$TPL" config core.autocrlf false
commit() { gitq -C "$TPL" add -A; gitq -C "$TPL" commit -m "$1"; git -C "$TPL" rev-parse HEAD; }

for f in planner same mine both gone 中文\ 名; do put "$C/agents/$f.md" "$f v1"; done
put "$C/rules/old.md" "old v1"
put "$C/rules/old-edited.md" "old-edited v1"
put "$C/skills/a/SKILL.md" "a v1"
put "$C/skills/a/ref.md" "ref v1"
put "$C/hooks/h.sh" "h v1"
put "$C/hooks/tests/run-tests.sh" "tests v1"
put "$C/tests/t.md" "t v1"
put "$C/settings.json" "{}"
put "$C/README.md" "claude readme"
put "$C/context/README.md" "context readme"
put "$C/context/quality/_TEMPLATE.md" "report template"
put "$C/context/quality/.gitkeep" ""
put "$C/context/quality/2026-01-01-報告.md" "real report"
put "$C/coordination/handoffs/2026-01-01-real.md" "real handoff"
put "$C/taskmaster-data/wbs.md" "wbs"
put "$C/qa-history/q.md" "qa"
mkdir -p "$C/ui" "$C/logs"
printf 'PNG\0\r\n\0v1\r\n' >"$C/ui/x.png"
printf '*\n!.gitignore\n' >"$C/logs/.gitignore"
for f in CLAUDE.md README.md LICENSE tools/x.md scripts/gd.sh scripts/update-template.sh \
    .mcp.json.linux.example .gitignore .gitattributes .worktreeinclude; do
    put "$TPL/$f" "$f v1"
done
put "$TPL/.gitignore" ".mcp.json"
V1="$(commit v1)"
put "$C/agents/planner.md" "planner v2"
V2="$(commit v2)"
gitq -C "$TPL" checkout -b side
put "$C/agents/merged.md" "merged side"
commit side >/dev/null
gitq -C "$TPL" checkout main
put "$C/agents/planner.md" "planner v3"
put "$C/agents/merged.md" "merged main"
V3="$(commit v3)"
gitq -C "$TPL" merge side
put "$C/agents/merged.md" "merged evil"
V4="$(commit v4)"
put "$C/agents/planner.md" "planner v5"
put "$C/agents/merged.md" "merged v5"
put "$C/agents/both.md" "both v5"
put "$C/agents/gone.md" "gone v5"
put "$C/skills/a/SKILL.md" "a v5"
put "$C/agents/中文 名.md" "中文 名 v5"
put "$C/commands/new.md" "new v5"
rm "$C/rules/old.md" "$C/rules/old-edited.md"
V5="$(commit v5)"

SCOPE_RE='^([.]claude/(agents|commands|rules|skills|hooks|ui)/|[.]claude/(settings[.]json|README[.]md|logs/[.]gitignore|context/README[.]md|context/quality/(_TEMPLATE[.]md|[.]gitkeep))$|[.]gitattributes$|[.]gitignore$|[.]worktreeinclude$)'
install() {  # $1=版本，$2=目標；只放模板會裝的檔
    mkdir -p "$2"
    # 根目錄的補充另有 gd-extras.test.sh，這裡讓它沒有事要做
    put "$2/.vscode/settings.json" '{"liveServer.settings.ignoreFiles": [".claude/taskmaster-data/overview/**"]}'
    git -C "$TPL" archive --format=tar "$1" | tar -xf - -C "$2"
    (cd "$2" && rm -rf .claude/hooks/tests .claude/tests .claude/taskmaster-data .claude/qa-history \
        .claude/coordination .claude/context/quality/2026* CLAUDE.md README.md LICENSE tools scripts .mcp.json.linux.example)
}
lock() {  # $1=版本，$2=目標
    {
        printf 'gd-lock 1\ncommit %s\n' "$1"
        git -C "$TPL" -c core.quotePath=false ls-tree -r "$1" | awk -F'\t' '{split($1,a," "); print a[3] "  " $2}' \
            | grep -v '  \.claude/hooks/tests/' | awk -v re="$SCOPE_RE" '{p=substr($0,43)} p ~ re'
    } >"$2/.claude/template.lock"
}

N=0
prepare() {  # 解開這一版的模板內容，跟 gd.sh 一樣
    tpl="${TEMPLATE:-$TPL}"; commit="${COMMIT:-$V5}"
    SRC="$T/src-$commit"
    if [ ! -d "$SRC" ]; then
        mkdir -p "$SRC"
        git -C "$tpl" -c core.autocrlf=false -c core.eol=lf archive --format=tar "$commit" | tar -xf - -C "$SRC"
    fi
    N=$((N + 1)); GT="$T/tmp/$N"; mkdir -p "$GT"
}
engine() {
    local dest="$1" dry="$2"; shift 2
    (cd "$T" && GD_TEMPLATE="$tpl" GD_COMMIT="$commit" GD_SRC="$SRC" GD_DEST="$dest" GD_TMP="$GT" \
        GD_DRY_RUN="$dry" GD_YES="${YES:-0}" GD_SHALLOW="${SHALLOW:-0}" "$BASH" "$ENGINE" "$@" 2>&1)
}
run() {  # $1=目標，$2=dry-run，其餘是參數；環境變數 COMMIT、SHALLOW、YES、ANSWER（標準輸入）可覆寫
    prepare
    printf %s "${ANSWER:-}" >"$GT/answer"
    OUT="$(engine "$@" <"$GT/answer")"; RC=$?
}
run_while() {  # $1=停在確認那一步時要執行的函式，$2=目標，其餘是參數
    local hook="$1" dest="$2"; shift 2
    prepare
    : >"$GT/out"
    {
        i=0
        while ! grep -qF '[y/N]' "$GT/out" && [ $i -lt 300 ]; do sleep 0.1; i=$((i + 1)); done
        "$hook" >/dev/null 2>&1
        echo y
    } | engine "$dest" 0 "$@" >"$GT/out"; RC=$?
    OUT="$(cat "$GT/out")"
}
in_sec() {  # $1=分類標題，$2=路徑
    printf '%s\n' "$OUT" | awk -v t="$1" -v p="  $2" '/^[^ ]/ { s = (index($0, t) == 1) } s && index($0, p) == 1 { f = 1 } END { exit !f }'
}
anywhere() { printf '%s\n' "$OUT" | grep -qF -- "$1"; }
has_sec() { printf '%s\n' "$OUT" | grep -q "^$1"; }
row() { awk -F'\t' -v p="$1" '$2 == p' "$GT/plan.tsv"; }
snap() { (cd "$1" && find . -exec ls -ld {} + | sort && find . -type f -exec cksum {} + | sort); }

echo "▶ 1. 有版本紀錄：共同規格第 5 點的每一列"
P="$T/專 案"
install "$V1" "$P"; lock "$V1" "$P"
cp "$C/agents/planner.md" "$P/.claude/agents/planner.md"
echo edit >>"$P/.claude/agents/mine.md"
echo edit >>"$P/.claude/agents/both.md"
rm "$P/.claude/agents/gone.md"
echo edit >>"$P/.claude/rules/old-edited.md"
put "$P/.claude/skills/my-skill/SKILL.md" mine
before="$(snap "$P")"
run "$P" 1
check "exit 0" '[ "$RC" -eq 0 ]'
check "專案的內容＝新版 → 不列在任何動作" '! anywhere agents/planner.md && ! anywhere agents/same.md'
check "專案沒有、紀錄也沒有 → 會新增" 'in_sec 會新增 .claude/commands/new.md'
check "專案沒有、紀錄有 → 你刪掉的，不補回" 'in_sec 你刪掉的 .claude/agents/gone.md && ! in_sec 會新增 .claude/agents/gone.md'
check "專案的內容＝原版 → 會更新" 'in_sec 會更新 .claude/skills/a/SKILL.md'
check "內容≠原版、模板沒改 → 你改過，不在會更新" 'in_sec 你改過 .claude/agents/mine.md && ! in_sec 會更新 .claude/agents/mine.md'
check "兩邊都改 → 兩邊都改，不在會更新" 'in_sec 兩邊都改 .claude/agents/both.md && ! in_sec 會更新 .claude/agents/both.md'
check "新版已移除、內容＝原版 → 會刪除" 'in_sec 會刪除 .claude/rules/old.md'
check "新版已移除、內容≠原版 → 保留並列出" 'in_sec 模板已移除 .claude/rules/old-edited.md && ! in_sec 會刪除 .claude/rules/old-edited.md'
check "使用者自己的檔 → 只印數量" 'has_sec "你自己的檔：1 個" && ! anywhere my-skill'
check "中文與空格的檔名 → 照樣更新" 'in_sec 會更新 ".claude/agents/中文 名.md"'
check "--dry-run 後專案的內容與清單不變" '[ "$(snap "$P")" = "$before" ]'
order="$(printf '%s\n' "$OUT" | grep -oE '^(模板版本|兩邊都改|會刪除|會更新|會新增|你改過|你刪掉的|你自己的檔)' | tr '\n' ' ')"
check "預覽順序照計畫" '[ "$order" = "模板版本 兩邊都改 會刪除 會更新 會新增 你改過 你刪掉的 你自己的檔 " ]'
check "版本列印出從哪版到哪版" 'printf "%s\n" "$OUT" | grep "^模板版本" | grep -F "${V1:0:7}" | grep -qF "${V5:0:7}"'
check "只在沒有時建立的檔已存在 → 不列" '! anywhere .worktreeinclude && ! in_sec 會更新 .gitignore'
run "$P" 0
check "不能問、沒帶 --yes → 只印預覽、非 0、專案不變" '[ "$RC" -ne 0 ] && in_sec 會更新 .claude/skills/a/SKILL.md && anywhere --yes && [ "$(snap "$P")" = "$before" ]'

echo "▶ 2. 分類清單 plan.tsv"
run "$P" 1
blob() { git -C "$TPL" rev-parse "$1:$2"; }
TAB="$(printf '\t')"
check "更新列：分類、路徑、新版編號、權限、下次紀錄、說明" '[ "$(row .claude/skills/a/SKILL.md)" = "update$TAB.claude/skills/a/SKILL.md$TAB$(blob "$V5" .claude/skills/a/SKILL.md)${TAB}100644$TAB$(blob "$V5" .claude/skills/a/SKILL.md)$TAB-" ]'
check "內容相同的檔也有一列、記新版" '[ "$(row .claude/agents/planner.md | cut -f1,5)" = "same$TAB$(blob "$V5" .claude/agents/planner.md)" ]'
check "刪除列的下次紀錄是 -" '[ "$(row .claude/rules/old.md | cut -f1,3,5)" = "delete$TAB-$TAB-" ]'
check "每列 6 欄、路徑不重複、已排序" 'awk -F"\t" "NF != 6 || \$2 in s { exit 1 } { s[\$2] }" "$GT/plan.tsv" && cut -f2 "$GT/plan.tsv" | LC_ALL=C sort -c'

echo "▶ 3. 沒有版本紀錄"
P="$T/nolock"; install "$V2" "$P"
echo extra >>"$P/.claude/agents/both.md"
echo extra >>"$P/.claude/rules/old-edited.md"
put "$P/.claude/agents/merged.md" "merged evil"
put "$P/.claude/hooks/tests/run-tests.sh" "tests v1"
put "$P/.claude/tests/t.md" "t v1"
put "$P/.claude/tests/mine.md" "mine"
put "$P/scripts/update-template.sh" "scripts/update-template.sh v1"
put "$P/scripts/check-counts.sh" "使用者自己寫的"
put "$P/scripts/deploy.sh" "deploy"
put "$P/.gitattributes" "專案自己的"
run "$P" 1
check "內容等於三個版本前 → 會更新" '[ "$RC" -eq 0 ] && in_sec 會更新 .claude/agents/planner.md'
check "多加一行 → 兩邊都改" 'in_sec 兩邊都改 .claude/agents/both.md && ! in_sec 會更新 .claude/agents/both.md'
check "已移除的舊規則、沒改過 → 會刪除" 'in_sec 會刪除 .claude/rules/old.md'
check "已移除的舊規則、改過 → 保留並列出" 'in_sec 模板已移除 .claude/rules/old-edited.md && ! in_sec 會刪除 .claude/rules/old-edited.md'
check "合併時才產生的內容 → 會更新" 'in_sec 會更新 .claude/agents/merged.md'
check "只清不裝的檔、內容等於模板 → 會刪除" 'in_sec 會刪除 .claude/hooks/tests/run-tests.sh && in_sec 會刪除 .claude/tests/t.md && in_sec 會刪除 scripts/update-template.sh'
check "清單外或自己寫的同名檔 → 不刪" '! in_sec 會刪除 .claude/tests/mine.md && ! in_sec 會刪除 scripts/check-counts.sh && ! anywhere scripts/deploy.sh'
check "目標原有的 .gitattributes → 兩邊都改（保留）" 'in_sec 兩邊都改 .gitattributes'
SHALLOW=1 run "$P" 1
check "GD_SHALLOW=1 照樣能判斷，沒改過的才更新" 'in_sec 會更新 .claude/agents/planner.md && in_sec 兩邊都改 .claude/agents/both.md'
S="$T/shallow"
URL="file://$TPL"; command -v cygpath >/dev/null 2>&1 && URL="file:///$(cygpath -m "$TPL")"
gitq clone --depth 1 "$URL" "$S"
TEMPLATE="$S" SHALLOW=1 run "$P" 1
check "歷史不全 → 舊版當成兩邊都改、舊檔不刪" '[ "$RC" -eq 0 ] && in_sec 兩邊都改 .claude/agents/planner.md && ! in_sec 會更新 .claude/agents/planner.md && ! in_sec 會刪除 .claude/rules/old.md'

echo "▶ 4. CRLF"
crlf() { (cd "$1" && find . -type f ! -name '*.png' | while IFS= read -r f; do awk '{ printf "%s\r\n", $0 }' "$f" >"$T/x" && cat "$T/x" >"$f"; done); }
P="$T/crlf"; install "$V5" "$P"; lock "$V5" "$P"; crlf "$P"
run "$P" 1
check "全是 CRLF（含版本紀錄）、內容沒改 → 沒有任何動作" '[ "$RC" -eq 0 ] && ! has_sec 你改過 && ! has_sec 兩邊都改 && ! has_sec 會 && ! anywhere ⚠'
P="$T/crlf-old"; install "$V1" "$P"; crlf "$P"
printf '* -text\n*.md filter=boom\n' >"$P/.gitattributes"
git config --global filter.boom.clean 'touch "$HOME/boom"; cat'
run "$P" 1
check "沒有紀錄的 CRLF 專案 → 沒改過的照樣更新，不受專案的 .gitattributes 影響" 'in_sec 會更新 .claude/agents/both.md && ! in_sec 兩邊都改 .claude/agents && [ ! -e "$HOME/boom" ]'
git config --global --unset filter.boom.clean
P="$T/bin"; install "$V5" "$P"; lock "$V5" "$P"
printf 'PNG\0\n\0v1\n' >"$P/.claude/ui/x.png"
run "$P" 1
check "二進位檔少了 CR → 算改過" 'in_sec 你改過 .claude/ui/x.png'

echo "▶ 5. 有紀錄時只看紀錄"
P="$T/revert"; install "$V3" "$P"; lock "$V3" "$P"
put "$P/.claude/agents/planner.md" "planner v1"
put "$P/.claude/agents/same.md" "same v1"
COMMIT="$V3" run "$P" 1
check "改回更舊的模板內容、模板沒再改 → 你改過" 'in_sec 你改過 .claude/agents/planner.md && ! in_sec 會更新 .claude/agents/planner.md'
run "$P" 1
check "改回更舊的模板內容、模板又改 → 兩邊都改" 'in_sec 兩邊都改 .claude/agents/planner.md'
P="$T/partial"; install "$V3" "$P"; lock "$V3" "$P"
grep -v 'agents/planner' "$P/.claude/template.lock" >"$T/x" && cat "$T/x" >"$P/.claude/template.lock"
run "$P" 1
check "紀錄裡沒有的檔 → 查歷史，沒改過就更新" 'in_sec 會更新 .claude/agents/planner.md'

echo "▶ 6. 版本紀錄不可信"
P="$T/evil"; install "$V5" "$P"; lock "$V5" "$P"
put "$T/外面的檔" secret; put "$P/src/app.js" app; put "$P/.claude/settings.local.json" local
H="$(git hash-object --no-filters "$T/外面的檔")"
{
    for p in "../外面的檔" "$T/外面的檔" ".claude/agents/../../../外面的檔" ".claude/agents/..\\..\\x" \
        src/app.js .claude/settings.local.json CLAUDE.md .claude/hooks/tests/evil.sh .claude/template.lock; do
        printf '%s  %s\n' "$H" "$p"
    done
    echo "<<<<<<< HEAD"
    echo "1234  .claude/agents/short.md"
} >>"$P/.claude/template.lock"
run "$P" 1
check "範圍外、.. 、絕對路徑、格式不對 → 警告" '[ "$RC" -eq 0 ] && anywhere "⚠️  版本紀錄有 11 行"'
check "這些路徑不出現在分類清單" '! grep -qE "外面|app\.js|local|CLAUDE|evil|short|template\.lock|\\\\" "$GT/plan.tsv"'
check "其他行照常使用" '! has_sec 你改過 && ! has_sec 會'
P="$T/dup"; install "$V1" "$P"; lock "$V1" "$P"
{
    sed -n 1,2p "$P/.claude/template.lock"
    echo "$H  .claude/rules/old.md"
    sed 1,2d "$P/.claude/template.lock"
    echo "$H  .claude/skills/a/SKILL.md"
} >"$T/x" && cat "$T/x" >"$P/.claude/template.lock"
run "$P" 1
check "同一個檔有兩種編號 → 不覆寫也不刪" 'in_sec 兩邊都改 .claude/skills/a/SKILL.md && ! in_sec 會刪除 .claude/rules/old.md'
P="$T/newer"; install "$V1" "$P"; lock "$V1" "$P"
sed 's/^gd-lock 1$/gd-lock 2/' "$P/.claude/template.lock" >"$T/x" && cat "$T/x" >"$P/.claude/template.lock"
run "$P" 1
check "不認得的格式版本 → 停下，不判斷" '[ "$RC" -ne 0 ] && anywhere template.lock && ! has_sec 會'
P="$T/optinj"; install "$V5" "$P"; lock "$V5" "$P"
sed 's/^commit .*/commit --output=boom/' "$P/.claude/template.lock" >"$T/x" && cat "$T/x" >"$P/.claude/template.lock"
run "$P" 1
check "commit 那行不是編號 → 警告、不傳給 git" '[ "$RC" -eq 0 ] && anywhere ⚠ && [ ! -e "$T/boom" ] && [ ! -e "$TPL/boom" ]'

echo "▶ 7. 可能裝回舊版"
P="$T/rollback"; install "$V5" "$P"; lock "$V5" "$P"
COMMIT="$V3" run "$P" 1
check "專案的版本不是這次版本的祖先 → 警告" '[ "$RC" -eq 0 ] && anywhere "⚠️  可能裝回舊的版本"'
sed "s/^commit .*/commit $H/" "$P/.claude/template.lock" >"$T/x" && cat "$T/x" >"$P/.claude/template.lock"
run "$P" 1
check "模板裡找不到專案的版本 → 警告" '[ "$RC" -eq 0 ] && anywhere "⚠️  無法確認"'
P="$T/forward"; install "$V3" "$P"; lock "$V3" "$P"
run "$P" 1
check "正常往前更新 → 不警告" '[ "$RC" -eq 0 ] && ! anywhere ⚠'

echo "▶ 8. 不動，列出"
P="$T/blocked"; install "$V1" "$P"; lock "$V1" "$P"
rm "$P/.claude/skills/a/SKILL.md"; mkdir "$P/.claude/skills/a/SKILL.md"
rm -r "$P/.claude/commands" 2>/dev/null; echo file >"$P/.claude/commands"
run "$P" 1
check "資料夾佔住檔案路徑 → 不動" 'in_sec 不動 .claude/skills/a/SKILL.md && ! in_sec 會更新 .claude/skills/a/SKILL.md'
check "檔案佔住上層資料夾 → 不動" 'in_sec 不動 .claude/commands && ! in_sec 會新增 .claude/commands/new.md'
check "不動的檔保留原本的紀錄，沒有紀錄的不記" '[ "$(row .claude/skills/a/SKILL.md | cut -f5)" = "$(blob "$V1" .claude/skills/a/SKILL.md)" ] && [ "$(row .claude/commands/new.md | cut -f5)" = - ]'
P="$T/links"; install "$V1" "$P"; lock "$V1" "$P"
if ln -s x "$T/probe" 2>/dev/null && [ -L "$T/probe" ]; then
    mv "$P/.claude/skills" "$T/shared-skills"; ln -s "$T/shared-skills" "$P/.claude/skills"
    mv "$P/.claude/agents/both.md" "$T/both.md"; ln -s "$T/both.md" "$P/.claude/agents/both.md"
    run "$P" 1
    check "上層資料夾是符號連結 → 不動" 'in_sec 不動 .claude/skills && ! anywhere skills/a/SKILL.md && [ "$(row .claude/skills/a/SKILL.md | cut -f1)" = blocked ]'
    check "檔案本身是符號連結 → 不動" 'in_sec 不動 .claude/agents/both.md && ! in_sec 會更新 .claude/agents/both.md'
    P="$T/link-claude"; mkdir "$P"; ln -s "$T/links/.claude" "$P/.claude"
    run "$P" 1
    check ".claude 本身是符號連結 → 底下全部不動" '[ "$RC" -eq 0 ] && in_sec 不動 .claude && ! awk -F"\t" "\$2 ~ /^\.claude\// && \$1 != \"blocked\"" "$GT/plan.tsv" | grep -q .'
    TL="$T/tpl-link"; gitq clone "$TPL" "$TL"
    rm "$TL/.claude/agents/same.md"; ln -s both.md "$TL/.claude/agents/same.md"
    ln -s both.md "$TL/.claude/agents/link.md"
    gitq -C "$TL" add -A; gitq -C "$TL" commit -m link
    P="$T/from-link"; install "$V5" "$P"; lock "$V5" "$P"
    TEMPLATE="$TL" COMMIT="$(git -C "$TL" rev-parse HEAD)" run "$P" 1
    check "模板裡的符號連結 → 不裝，也不刪專案原有的檔" '[ "$RC" -eq 0 ] && ! in_sec 會新增 .claude/agents/link.md && ! in_sec 會刪除 .claude/agents/same.md && in_sec 不動 .claude/agents/same.md'
else
    skip "這個平台建不出符號連結"; skip "這個平台建不出符號連結"; skip "這個平台建不出符號連結"; skip "這個平台建不出符號連結"
fi
P="$T/unreadable"; install "$V1" "$P"; lock "$V1" "$P"
put "$P/.mcp.json" key; put "$P/.env" key; put "$P/CLAUDE.md" c; put "$P/README.md" r; put "$P/.claude/settings.local.json" l
chmod 000 "$P/.mcp.json" "$P/.env" "$P/CLAUDE.md" "$P/README.md" "$P/.claude/settings.local.json" "$P/.claude/agents/both.md" "$P/.claude/skills/a"
if [ ! -r "$P/.mcp.json" ]; then
    run "$P" 1
    check "不碰的檔設成不可讀 → 照樣完成，也不提到它們" '[ "$RC" -eq 0 ] && ! anywhere .mcp.json && ! anywhere settings.local.json && ! anywhere CLAUDE.md'
    check "受管的檔或資料夾不能讀 → 不動" 'in_sec 不動 .claude/agents/both.md && in_sec 不動 .claude/skills/a && ! in_sec 你刪掉的 .claude/skills'
    chmod 000 "$P/.claude/template.lock"
    run "$P" 1
    check "版本紀錄不能讀 → 停下，不當成沒有紀錄" '[ "$RC" -ne 0 ] && ! has_sec 會'
else
    skip "這個環境的權限擋不住讀取"; skip "這個環境的權限擋不住讀取"; skip "這個環境的權限擋不住讀取"
fi
chmod -R u+rwx "$P"
P="$T/case"; install "$V1" "$P"; lock "$V1" "$P"; put "$P/.claude/commands/NEW.md" "自己的"
if [ -e "$P/.claude/commands/new.md" ]; then
    run "$P" 1
    check "檔名只差大小寫 → 不當成新增" 'in_sec 不動 .claude/commands/new.md && ! in_sec 會新增 .claude/commands/new.md'
else
    skip "這個檔案系統分大小寫"
fi

P="$T/put-back"; install "$V5" "$P"; lock "$V5" "$P"
put "$P/.claude/rules/old.md" "old v1"
put "$P/.claude/hooks/tests/run-tests.sh" "tests v1"
run "$P" 1
check "有紀錄，從備份放回已移除的模板檔 → 當成使用者的，不刪" '[ "$RC" -eq 0 ] && ! has_sec 會刪除 && has_sec "你自己的檔：2 個"'
P="$T/odd"; install "$V1" "$P"; lock "$V1" "$P"
: >"$P/.claude/agents/same.md"
printf '\r\n\r\n' >"$P/.claude/agents/mine.md"
run "$P" 1
check "空檔、只有 CR 的檔 → 你改過" 'in_sec 你改過 .claude/agents/same.md && in_sec 你改過 .claude/agents/mine.md'
if [ -L "$T/probe" ] && touch "$T/tab${TAB}x" "$T/nl"$'\n'"x" "$T/cr"$'\r'"x" 2>/dev/null; then
    rm "$P/.claude/agents/both.md" "$P/.claude/agents/gone.md"
    ln -s "$T/both.md" "$P/.claude/agents/both.md"
    put "$P/.claude/agents/both.md${TAB}x" x
    put "$P/.claude/agents/gone.md"$'\n'"x" x
    put "$P/.claude/agents/planner.md"$'\r' x
    mv "$P/.claude/skills/a" "$T/shared-a"; ln -s "$T/shared-a" "$P/.claude/skills/a"
    put "$P/.claude/skills/a${TAB}b/x.md" x
    run "$P" 1
    check "符號連結旁有檔名含 tab 的檔 → 還是不動" '[ "$RC" -eq 0 ] && [ "$(row .claude/agents/both.md | cut -f1)" = blocked ] && [ "$(row .claude/skills/a/SKILL.md | cut -f1)" = blocked ]'
    check "檔名含換行、CR → 略過，不影響其他檔" '[ "$(row .claude/agents/gone.md | cut -f1)" = deleted ] && [ "$(row .claude/agents/planner.md | cut -f1)" = update ]'
else
    skip "這個平台建不出這種檔名"; skip "這個平台建不出這種檔名"
fi
P="$T/no-enter/專案"; install "$V1" "$P"; lock "$V1" "$P"
chmod 000 "$T/no-enter"
if [ ! -x "$T/no-enter" ]; then
    run "$P" 1
    check "上層資料夾不能進入 → 停下，不當成新專案" '[ "$RC" -ne 0 ] && ! has_sec 會新增 && anywhere "$T/no-enter"'
    chmod 755 "$T/no-enter"; chmod 000 "$P/.claude/skills/a"
    run "$P" 1
    check "有不能讀的資料夾 → 印出 find 的錯誤" '[ "$RC" -eq 0 ] && anywhere "⚠️  讀取專案時有錯誤" && anywhere find:'
    chmod 755 "$P/.claude/skills/a"
else
    skip "這個環境的權限擋不住讀取"; skip "這個環境的權限擋不住讀取"
fi
chmod 755 "$T/no-enter"

echo "▶ 9. 新專案"
P="$T/還沒 有/深"
run "$P" 1
cut -f2 "$GT/plan.tsv" >"$T/list"
check "目標不存在 → 全部是新增，目標沒有被建立" '[ "$RC" -eq 0 ] && [ "$(cut -f1 "$GT/plan.tsv" | sort -u)" = add ] && [ ! -e "$T/還沒 有" ]'
check "安裝清單沒有不該有的東西" '! grep -qE "^(CLAUDE\.md|README\.md|LICENSE|scripts/|tools/|\.mcp)|hooks/tests/|^\.claude/tests/|taskmaster-data|qa-history|2026" "$T/list"'
check "安裝清單有骨架檔與根目錄的檔" '[ "$(grep -cxE "\.claude/context/quality/(_TEMPLATE\.md|\.gitkeep)|\.claude/logs/\.gitignore|\.gitignore|\.gitattributes|\.worktreeinclude" "$T/list")" = 6 ]'
check "--dry-run 全列" 'in_sec 會新增 .claude/agents/planner.md'

echo "▶ 10. 超過 20 個"
TB="$T/big"; gitq clone "$TPL" "$TB"
i=0; while [ $i -lt 25 ]; do put "$TB/.claude/rules/r$i.md" "$i"; i=$((i + 1)); done
gitq -C "$TB" add -A; gitq -C "$TB" commit -m big
VB="$(git -C "$TB" rev-parse HEAD)"
P="$T/bigp"; install "$V5" "$P"; lock "$V5" "$P"
TEMPLATE="$TB" COMMIT="$VB" run "$P" 0
check "只印每個資料夾的數量" 'has_sec "會新增（25 個）" && in_sec 會新增 ".claude/rules/（25 個）" && ! anywhere r7.md'
TEMPLATE="$TB" COMMIT="$VB" run "$P" 1
check "--dry-run 才全列" 'in_sec 會新增 .claude/rules/r7.md'

echo "▶ 11. 目標的 git 狀態不影響結果"
P="$T/repo"; install "$V1" "$P"; lock "$V1" "$P"
run "$P" 1; cp "$GT/plan.tsv" "$T/plan-plain"
gitq init "$P"; git -C "$P" config core.autocrlf true
run "$P" 1
check "一般 git repo → 結果相同" '[ "$RC" -eq 0 ] && cmp -s "$T/plan-plain" "$GT/plan.tsv"'
rm -rf "$P/.git"
if gitq init --object-format=sha256 "$P" && [ -d "$P/.git" ]; then
    GIT_DEFAULT_HASH=sha256 run "$P" 1
    check "sha256 的 repo → 結果相同" '[ "$RC" -eq 0 ] && cmp -s "$T/plan-plain" "$GT/plan.tsv"'
else
    skip "這版 git 不支援 sha256"
fi

echo "▶ 12. 開程式的次數"
mkdir -p "$T/bin"
REAL_GIT="$(command -v git)"
cat >"$T/bin/git" <<EOS
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$T/git.log"
exec "$REAL_GIT" "\$@"
EOS
chmod +x "$T/bin/git"
counted() { : >"$T/git.log"; PATH="$T/bin:$PATH" run "$@"; }
raws() { grep -c -- --raw "$T/git.log"; }
P="$T/count"; install "$V1" "$P"
counted "$P" 1
check "沒有紀錄 → 歷史只查一次，git 總共不超過 12 次" '[ "$(raws)" = 1 ] && [ "$(wc -l <"$T/git.log")" -le 12 ]'
lock "$V1" "$P"
counted "$P" 1
check "全部都在紀錄裡 → 不查歷史" '[ "$RC" -eq 0 ] && [ "$(raws)" = 0 ]'

echo "▶ 13. 從 gd.sh 走完整條路"
mkdir -p "$TPL/scripts/lib"
cp "$REPO/scripts/gd.sh" "$TPL/scripts/gd.sh"
cp "$ENGINE" "$REPO/scripts/lib/gd-extras.sh" "$REPO/scripts/lib/vscode-live-server.sh" "$TPL/scripts/lib/"
VE="$(commit engine)"
P="$T/e2e"; install "$V1" "$P"; lock "$V1" "$P"
before="$(snap "$P")"
OUT="$(cd "$T" && TMPDIR="$T/tmp" GD_REF="$VE" GD_TEMPLATE="$TPL" "$BASH" "$REPO/scripts/gd.sh" "$P" --dry-run 2>&1 </dev/null)"; RC=$?
check "gd <專案> --dry-run → 印出預覽、exit 0、專案不變" '[ "$RC" -eq 0 ] && in_sec 會更新 .claude/agents/both.md && ! anywhere scripts/lib && [ "$(snap "$P")" = "$before" ]'

# v6：再改一次衝突過的檔，並加上權限、CRLF、hook 的案例
put "$C/agents/both.md" "both v6"
put "$C/agents/planner.md" "planner v6"
put "$C/settings.json" '{"v":6}'
put "$C/hooks/h.sh" "h v6"
printf '*.ps1 text eol=crlf\n*.png binary\n' >"$TPL/.gitattributes"
put "$C/scripts/win.ps1" "ps1 v6"
put "$C/scripts/tool.sh" "tool v6"
printf 'PNG\0\r\n\0v6\r\n' >"$C/ui/x.png"
commit v6 >/dev/null
gitq -C "$TPL" update-index --chmod=+x .claude/scripts/tool.sh .claude/hooks/h.sh
gitq -C "$TPL" commit -m v6x
V6="$(git -C "$TPL" rev-parse HEAD)"
gitq -C "$TPL" checkout -f .

files() { (cd "$1" && find . -type f ! -path './.claude-backups/*' ! -path './.git/*' -exec cksum {} + | sort -k3); }
is() { [ "$(cat "$1" 2>/dev/null)" = "$2" ]; }
backups() { find "$1/.claude-backups" -mindepth 1 -maxdepth 1 -type d 2>/dev/null; }
yes_run() { YES=1 run "$@"; }

echo "▶ 14. 新專案：確認才建立"
P="$T/新 案/深"
ANSWER=$'n\n' run "$P" 0
check "回答 n → 非 0，沒有留下任何資料夾" '[ "$RC" -ne 0 ] && anywhere "[y/N]" && [ ! -e "$T/新 案" ]'
ANSWER=$'\n' run "$P" 0
check "直接按 Enter → 預設不繼續" '[ "$RC" -ne 0 ] && anywhere 已停止 && [ ! -e "$T/新 案" ]'
run "$P" 0
check "讀到 EOF → 只印預覽、非 0、沒有建立" '[ "$RC" -ne 0 ] && in_sec 會新增 .claude && anywhere --yes && [ ! -e "$T/新 案" ]'
ANSWER=$'y\r\n' run "$P" 0
check "回答 y → 建立並裝好" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/planner.md" "planner v5" && is "$P/.claude/agents/中文 名.md" "中文 名 v5" && [ -f "$P/.gitignore" ] && [ ! -e "$P/CLAUDE.md" ]'
check "只有新增 → 不留備份資料夾" '[ "$RC" -eq 0 ] && [ ! -e "$P/.claude-backups" ]'
check "結尾說明重開 session 與 /task-status" 'anywhere 重開 && anywhere /task-status'
L="$P/.claude/template.lock"
check "版本紀錄：前兩行、每行格式、依路徑排序、LF" '[ "$(sed -n 1,2p "$L")" = "gd-lock 1
commit $V5" ] && ! sed 1,2d "$L" | grep -qvE "^[0-9a-f]{40}  [^ /].*$" && sed 1,2d "$L" | cut -c43- | LC_ALL=C sort -c && [ "$(tr -dc "\r" <"$L" | wc -c)" -eq 0 ]'
check "版本紀錄沒有網址、絕對路徑、使用者名稱" '[ -s "$L" ] && ! grep -qE "://|  /|@|\\\\" "$L" && ! grep -qF "$T" "$L"'
check "紀錄的內容跟專案的檔一致" '(cd "$P" && sed 1,2d .claude/template.lock | cut -c43- | git hash-object --no-filters --stdin-paths) >"$T/x" && [ -s "$T/x" ] && [ "$(sed 1,2d "$L" | cut -c1-40)" = "$(cat "$T/x")" ]'
before="$(snap "$P")"
run "$P" 0
check "第二次 → 已是最新、不用問、exit 0、一個檔都沒動" '[ "$RC" -eq 0 ] && anywhere 已是最新 && [ "$(snap "$P")" = "$before" ]'

echo "▶ 15. 更新既有專案"
P="$T/專案 更新"; install "$V1" "$P"; lock "$V1" "$P"
echo edit >>"$P/.claude/agents/planner.md"
echo edit >>"$P/.claude/agents/mine.md"
echo edit >>"$P/.claude/rules/old-edited.md"
rm "$P/.claude/agents/gone.md"
put "$P/.claude/skills/my-skill/SKILL.md" mine
put "$P/.claude/rules/my-rule.md" mine
put "$P/.claude/worktrees/w/.env" SECRET
put "$P/.claude/worktrees/w/.claude/agents/both.md" "both v1"
for f in .mcp.json .env CLAUDE.md README.md .claude/settings.local.json .claude/taskmaster-data/wbs.md \
    .claude/context/quality/我的報告.md src/app.js scripts/deploy.sh; do put "$P/$f" "自己的 $f"; done
cp -R "$P" "$T/原本"
files "$T/原本" >"$T/files-before"
chmod 000 "$P/.mcp.json"
yes_run "$P" 0
chmod 644 "$P/.mcp.json"
B="$(backups "$P")"
check "--yes → 不問就更新，.mcp.json 不可讀也成功" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/both.md" "both v5" && is "$P/.claude/commands/new.md" "new v5"'
check "兩邊都改 → 專案那份一個 byte 都不變，新版在 new/" 'cmp -s "$P/.claude/agents/planner.md" "$T/原本/.claude/agents/planner.md" && is "$B/new/.claude/agents/planner.md" "planner v5"'
check "使用者加的 skill、規則不變，沒改過的舊檔清掉、改過的留著" 'is "$P/.claude/skills/my-skill/SKILL.md" mine && is "$P/.claude/rules/my-rule.md" mine && [ ! -e "$P/.claude/rules/old.md" ] && cmp -s "$P/.claude/rules/old-edited.md" "$T/原本/.claude/rules/old-edited.md"'
files "$P" >"$T/files-after"
changed="$(diff "$T/files-before" "$T/files-after" | sed -n 's/^[<>] [0-9]* [0-9]* //p' | LC_ALL=C sort -u)"
check "變動的檔剛好就是預覽列的那幾個" '[ "$changed" = "./.claude/agents/both.md
./.claude/agents/merged.md
./.claude/agents/中文 名.md
./.claude/commands/new.md
./.claude/rules/old.md
./.claude/skills/a/SKILL.md
./.claude/template.lock" ]'
check "使用者刪掉的 → 不補回，但留在紀錄" '[ "$RC" -eq 0 ] && [ ! -e "$P/.claude/agents/gone.md" ] && grep -q "  .claude/agents/gone.md$" "$P/.claude/template.lock"'
check "模板已移除的 → 從紀錄移除" '! grep -q "rules/old" "$P/.claude/template.lock"'
check "備份只有被改、被刪的檔，沒有 worktrees 裡的東西" '[ "$(cd "$B/old" && find . -type f | LC_ALL=C sort)" = "./.claude/agents/both.md
./.claude/agents/中文 名.md
./.claude/rules/old.md
./.claude/skills/a/SKILL.md
./.claude/template.lock" ] && ! grep -rq SECRET "$P/.claude-backups"'
check "備份資料夾不進 git，沒有留下暫存檔" 'is "$P/.claude-backups/.gitignore" "*" && [ "$(ls "$B" | tr "\n" " ")" = "new old " ] && [ "$(ls -A "$P/.claude-backups" | wc -l)" -eq 2 ]'
check "結尾印還原方法" 'anywhere "cp -R" && anywhere "$B/old/."'
before="$(snap "$P")"
run "$P" 0
check "第二次 → 已是最新、不建備份、紀錄不變" '[ "$RC" -eq 0 ] && anywhere 已是最新 && [ "$(snap "$P")" = "$before" ]'
check "衝突過、模板沒再改 → 你改過" 'in_sec 你改過 .claude/agents/planner.md && ! has_sec 兩邊都改'
COMMIT="$V6" run "$P" 1
check "模板又改 → 再列一次兩邊都改" 'in_sec 兩邊都改 .claude/agents/planner.md'
cp -R "$B/old/." "$P/"
rm -f "$P/.claude/commands/new.md" "$P/.claude/agents/merged.md"
files "$P" >"$T/files-after"
check "照結尾的方法還原 → 跟更新前相同" '[ -n "$B" ] && cmp -s "$T/files-before" "$T/files-after"'

echo "▶ 16. 權限、換行、二進位、hook 警告"
P="$T/perm"; install "$V5" "$P"; lock "$V5" "$P"
chmod +x "$P/.claude/agents/both.md"; chmod -x "$P/.claude/hooks/h.sh"
echo edit >>"$P/.claude/settings.json"
COMMIT="$V6" yes_run "$P" 0
B="$(backups "$P")"
check "二進位檔原樣、.ps1 是 CRLF" '[ "$RC" -eq 0 ] && cmp -s "$C/ui/x.png" "$P/.claude/ui/x.png" && [ "$(tr "\r" R <"$P/.claude/scripts/win.ps1")" = "ps1 v6R" ]'
if touch "$T/noexec" && [ ! -x "$T/noexec" ] && chmod +x "$T/noexec" && [ -x "$T/noexec" ]; then
    check "執行權限：新檔照模板、更新時補上、使用者自己加的不拿掉" '[ -x "$P/.claude/scripts/tool.sh" ] && [ -x "$P/.claude/hooks/h.sh" ] && [ -x "$P/.claude/agents/both.md" ] && is "$P/.claude/agents/both.md" "both v6" && [ ! -x "$P/.claude/agents/planner.md" ]'
else
    skip "這個平台沒有執行權限"
fi
check "settings.json 兩邊都改 → 結尾第一行警告，附兩份檔的位置" 'printf "%s\n" "$OUT" | grep -A3 "^⚠️  新的 hook 可能沒有生效" | grep -qF "$B/new/.claude/settings.json" && printf "%s\n" "$OUT" | awk "/完成/ { d = NR } /新的 hook/ { h = NR } END { exit !(h && d && h < d) }"'
COMMIT="$V6" run "$P" 0
check "CRLF 的 .ps1 重跑 → 已是最新" '[ "$RC" -eq 0 ] && anywhere 已是最新'

echo "▶ 17. 沒有版本紀錄的專案"
P="$T/first"; install "$V2" "$P"
put "$P/scripts/update-template.sh" "scripts/update-template.sh v1"
put "$P/.claude/hooks/tests/run-tests.sh" "tests v1"
put "$P/.claude/tests/t.md" "t v1"; put "$P/.claude/tests/mine.md" mine
mkdir -p "$P/.claude/skills/空的"
yes_run "$P" 0
check "更新並建立紀錄" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/planner.md" "planner v5" && grep -q "^commit $V5$" "$P/.claude/template.lock"'
check "清檔後留下的空資料夾一起清，非空的、範圍外的留著" '[ ! -e "$P/.claude/hooks/tests" ] && is "$P/.claude/tests/mine.md" mine && [ -d "$P/scripts" ] && [ ! -e "$P/scripts/update-template.sh" ] && [ -d "$P/.claude/skills/空的" ]'
check "還原說明提到刪掉這次才建立的紀錄" 'printf "%s\n" "$OUT" | grep 還原 -A3 | grep -q template.lock'
P="$T/same-nolock"; install "$V5" "$P"
run "$P" 0
check "檔都是新版但沒有紀錄 → 要先問才寫紀錄" '[ "$RC" -ne 0 ] && [ ! -e "$P/.claude/template.lock" ] && anywhere 版本紀錄'
yes_run "$P" 0
check "確認後只寫紀錄，不建備份" '[ "$RC" -eq 0 ] && [ -f "$P/.claude/template.lock" ] && [ ! -e "$P/.claude-backups" ]'

echo "▶ 18. --take"
P="$T/take"; install "$V1" "$P"; lock "$V1" "$P"
echo edit >>"$P/.claude/agents/planner.md"
echo edit >>"$P/.claude/agents/mine.md"
rm "$P/.claude/agents/gone.md"
cp "$P/.claude/template.lock" "$T/lock-before"
before="$(snap "$P")"
run "$P" 1 --take .claude/agents/planner.md
check "--take 配 --dry-run → 只預覽指定的檔" '[ "$RC" -eq 0 ] && in_sec 會更新 .claude/agents/planner.md && ! anywhere both.md && [ "$(snap "$P")" = "$before" ]'
yes_run "$P" 0 --take ./.claude/agents/planner.md --take "$P/.claude/agents/gone.md"
B="$(backups "$P")"
check "改用模板版、刪掉的拿回來，相對與絕對路徑都可以" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/planner.md" "planner v5" && is "$P/.claude/agents/gone.md" "gone v5"'
check "先備份，其他檔不動" 'is "$B/old/.claude/agents/planner.md" "planner v1
edit" && is "$P/.claude/agents/both.md" "both v1" && [ -f "$P/.claude/rules/old.md" ] && [ ! -e "$P/.claude/commands/new.md" ]'
check "紀錄只改這兩行，commit 維持原本的" '[ "$(diff "$T/lock-before" "$P/.claude/template.lock" | grep "^>" | cut -c45- | LC_ALL=C sort | tr "\n" " ")" = ".claude/agents/gone.md .claude/agents/planner.md " ]'
run "$P" 1
check "之後照常更新：其他舊檔會更新、取回的檔不再列" '[ "$RC" -eq 0 ] && in_sec 會更新 .claude/agents/both.md && in_sec 你改過 .claude/agents/mine.md && ! anywhere planner.md && ! anywhere gone.md && ! anywhere ⚠'
run "$P" 0 --take .claude/agents/planner.md
check "已經是模板版 → 不用問、不變" '[ "$RC" -eq 0 ] && [ "$(backups "$P")" = "$B" ]'
put "$P/src/app.js" app; put "$P/.claude/agents/my.md" my
before="$(snap "$P")"
for no in src/app.js .claude/agents/my.md .claude/rules/old.md .claude/agents/../agents/both.md CLAUDE.md \
    .claude/hooks/tests/run-tests.sh /etc/passwd .gitignore .claude/agents ""; do
    yes_run "$P" 0 --take .claude/agents/both.md --take "$no"
    check "--take 拒絕「${no}」，整批都不做" '[ "$RC" -ne 0 ] && anywhere 沒有任何變更 && [ "$(snap "$P")" = "$before" ]'
done
P="$T/take-nolock"; install "$V1" "$P"; echo edit >>"$P/.claude/agents/both.md"
yes_run "$P" 0 --take .claude/agents/both.md
check "沒有版本紀錄時 --take → 換檔，但不建立只有幾行的紀錄" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/both.md" "both v5" && [ ! -e "$P/.claude/template.lock" ]'

echo "▶ 19. 可能裝回舊版"
P="$T/down"; install "$V5" "$P"; lock "$V5" "$P"
before="$(snap "$P")"
COMMIT="$V3" yes_run "$P" 0
check "--yes 不能略過，讀到 EOF → 停下、不變" '[ "$RC" -ne 0 ] && anywhere "--yes 不能略過" && [ "$(snap "$P")" = "$before" ]'
COMMIT="$V3" YES=1 ANSWER=$'\n' run "$P" 0
check "預設不繼續" '[ "$RC" -ne 0 ] && anywhere 已停止 && [ "$(snap "$P")" = "$before" ]'
sed "s/^commit .*/commit $H/" "$P/.claude/template.lock" >"$T/x" && cat "$T/x" >"$P/.claude/template.lock"
COMMIT="$V6" yes_run "$P" 0
check "查不到專案裝的版本（可能更新）→ 一樣要問" '[ "$RC" -ne 0 ] && anywhere "--yes 不能略過" && is "$P/.claude/agents/both.md" "both v5"'
lock "$V5" "$P"
COMMIT="$V3" YES=1 ANSWER=$'y\n' run "$P" 0
check "明確回答 y → 裝回舊版" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/both.md" "both v1"'

echo "▶ 20. 預覽之後專案又被改過"
P="$T/race"; install "$V1" "$P"; lock "$V1" "$P"
cp "$P/.claude/template.lock" "$T/lock-before"
meddle() {
    echo late >>"$P/.claude/agents/both.md"
    echo late >>"$P/.claude/rules/old.md"
    put "$P/.claude/commands/new.md" "剛好自己加的"
    rm "$P/.claude/skills/a/SKILL.md"
}
run_while meddle "$P"
check "改過的不覆寫、不刪，新加的不蓋掉，剛刪的不補回" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/both.md" "both v1
late" && is "$P/.claude/rules/old.md" "old v1
late" && is "$P/.claude/commands/new.md" 剛好自己加的 && [ ! -e "$P/.claude/skills/a/SKILL.md" ]'
check "列出這些檔，其他檔照常更新" 'in_sec "⚠️  預覽之後" .claude/agents/both.md && in_sec "⚠️  預覽之後" .claude/rules/old.md && in_sec "⚠️  預覽之後" .claude/commands/new.md && is "$P/.claude/agents/planner.md" "planner v5"'
check "這些檔的紀錄維持原本的" '[ "$RC" -eq 0 ] && [ "$(grep -E "both.md|rules/old.md|skills/a/SKILL" "$P/.claude/template.lock")" = "$(grep -E "both.md|rules/old.md|skills/a/SKILL" "$T/lock-before")" ] && ! grep -q commands/new.md "$P/.claude/template.lock"'
run "$P" 1
check "下次照實列出" 'in_sec 兩邊都改 .claude/agents/both.md && in_sec 模板已移除 .claude/rules/old.md && in_sec 你刪掉的 .claude/skills/a/SKILL.md'
P="$T/race-lock"; install "$V1" "$P"; lock "$V1" "$P"
relock() { lock "$V3" "$P"; }
run_while relock "$P"
check "版本紀錄在這段期間變了 → 停下、不變" '[ "$RC" -ne 0 ] && anywhere "版本紀錄" && is "$P/.claude/agents/both.md" "both v1" && [ ! -e "$P/.claude-backups" ]'

P="$T/race-backup"; install "$V1" "$P"; lock "$V1" "$P"
mkdir -p "$T/fake"
printf '#!/usr/bin/env bash\n"%s" "$@"; rc=$?\ncase "$*" in *stage*) echo late >>"%s"; echo late >>"%s" ;; esac\nexit $rc\n' \
    "$(command -v tar)" "$P/.claude/agents/both.md" "$P/.claude/rules/old.md" >"$T/fake/tar"
chmod +x "$T/fake/tar"
PATH="$T/fake:$PATH" yes_run "$P" 0
check "準備備份的期間又被改 → 一樣不覆寫、不刪，備份裡也不留舊的蓋掉它" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/both.md" "both v1
late" && is "$P/.claude/rules/old.md" "old v1
late" && [ ! -e "$(backups "$P")/old/.claude/agents/both.md" ] && is "$P/.claude/skills/a/SKILL.md" "a v5"'

echo "▶ 21. 符號連結"
if [ -L "$T/probe" ]; then
    P="$T/sym"; install "$V1" "$P"; lock "$V1" "$P"
    mv "$P/.claude/skills" "$T/外面 skills"; ln -s "$T/外面 skills" "$P/.claude/skills"
    outside="$(snap "$T/外面 skills")"
    yes_run "$P" 0
    check ".claude/skills 是連結 → 專案外沒有任何檔被改，其他檔照常更新" '[ "$RC" -eq 0 ] && [ "$(snap "$T/外面 skills")" = "$outside" ] && [ -L "$P/.claude/skills" ] && is "$P/.claude/agents/both.md" "both v5"'
    yes_run "$P" 0 --take .claude/skills/a/SKILL.md
    check "--take 指到連結底下 → 拒絕" '[ "$RC" -ne 0 ] && anywhere 符號連結 && [ "$(snap "$T/外面 skills")" = "$outside" ]'

    P="$T/sym-late"; install "$V1" "$P"; lock "$V1" "$P"
    swap() { mv "$P/.claude/agents" "$T/外面 agents"; ln -s "$T/外面 agents" "$P/.claude/agents"; snap "$T/外面 agents" >"$T/outside"; }
    run_while swap "$P"
    check "預覽後上層變成連結 → 不寫到專案外" '[ "$RC" -eq 0 ] && [ "$(snap "$T/外面 agents")" = "$(cat "$T/outside")" ] && is "$P/.claude/skills/a/SKILL.md" "a v5"'

    P="$T/sym-claude"; mkdir "$P"; install "$V1" "$T/外面 claude"
    ln -s "$T/外面 claude/.claude" "$P/.claude"
    outside="$(snap "$T/外面 claude")"
    yes_run "$P" 0
    check ".claude 是連結 → 不寫紀錄並說明" '[ "$RC" -eq 0 ] && [ "$(snap "$T/外面 claude")" = "$outside" ] && [ -f "$P/.gitignore" ] && anywhere "不會寫版本紀錄"'

    P="$T/sym-lock"; install "$V1" "$P"; lock "$V1" "$P"
    mv "$P/.claude/template.lock" "$T/外面 lock"; ln -s "$T/外面 lock" "$P/.claude/template.lock"
    cp "$T/外面 lock" "$T/lock-before"
    yes_run "$P" 0
    check "template.lock 是連結 → 不寫紀錄並說明，檔案照常更新" '[ "$RC" -eq 0 ] && cmp -s "$T/lock-before" "$T/外面 lock" && [ -L "$P/.claude/template.lock" ] && anywhere "不會寫版本紀錄" && is "$P/.claude/agents/both.md" "both v5"'

    P="$T/sym-backup"; install "$V1" "$P"; lock "$V1" "$P"
    mkdir "$T/外面 backup"; ln -s "$T/外面 backup" "$P/.claude-backups"
    before="$(files "$P")"
    yes_run "$P" 0
    check ".claude-backups 是連結 → 停下，什麼都不改" '[ "$RC" -ne 0 ] && anywhere .claude-backups && [ -z "$(ls -A "$T/外面 backup")" ] && [ "$(files "$P")" = "$before" ]'
else
    for i in 1 2 3 4 5 6; do skip "這個平台建不出符號連結"; done
fi

echo "▶ 22. 備份與寫入失敗"
fake() {  # $1=指令名稱，$2=內容；REAL 是真的那支
    mkdir -p "$T/fake"; rm -f "$T/fake/"*
    printf '#!/usr/bin/env bash\nREAL="%s"\n%s\n' "$(command -v "$1")" "$2" >"$T/fake/$1"; chmod +x "$T/fake/$1"
}
faked() { rm -f "$T/count.n"; PATH="$T/fake:$PATH" yes_run "$@"; }
P="$T/bk-file"; install "$V1" "$P"; lock "$V1" "$P"; echo x >"$P/.claude-backups"
before="$(snap "$P")"
yes_run "$P" 0
check ".claude-backups 是檔案 → 停下，什麼都不改" '[ "$RC" -ne 0 ] && anywhere .claude-backups && [ "$(snap "$P")" = "$before" ]'
rm "$P/.claude-backups"
before="$(files "$P")"
fake tar 'echo "tar: No space left on device" >&2; exit 2'
faked "$P" 0
check "備份時磁碟滿 → 非 0，什麼都不改，也不留半套備份" '[ "$RC" -ne 0 ] && anywhere "No space" && anywhere 沒有任何變更 && [ "$(files "$P")" = "$before" ] && [ ! -e "$P/.claude-backups" ]'
fake date 'echo 2026-01-01-000000'
faked "$P" 0
lock "$V1" "$P"; put "$P/.claude/agents/both.md" "both v1"
faked "$P" 0
check "同一秒跑兩次 → 兩份備份都在" '[ "$RC" -eq 0 ] && [ "$(backups "$P" | wc -l)" -eq 2 ] && is "$P/.claude-backups/2026-01-01-000000/old/.claude/skills/a/SKILL.md" "a v1" && is "$P/.claude-backups/2026-01-01-000000-2/old/.claude/agents/both.md" "both v1"'
P="$T/readonly"; install "$V1" "$P"; lock "$V1" "$P"
before="$(files "$P")"
chmod 555 "$P/.claude/skills/a"
if [ ! -w "$P/.claude/skills/a" ]; then
    yes_run "$P" 0
    check "有資料夾不能寫 → 先停下，什麼都不改" '[ "$RC" -ne 0 ] && anywhere "不能寫入" && anywhere .claude/skills/a && [ "$(files "$P")" = "$before" ] && [ ! -e "$P/.claude-backups" ]'
else
    skip "這個環境的權限擋不住寫入"
fi
chmod 755 "$P/.claude/skills/a"

echo "▶ 23. 寫到一半中斷"
NTH='n="$(cat "'"$T"'/count.n" 2>/dev/null || echo 0)"; n=$((n + 1)); echo "$n" >"'"$T"'/count.n"'
build() { install "$V1" "$1"; lock "$V1" "$1"; echo edit >>"$1/.claude/agents/planner.md"; }
P="$T/once"; build "$P"; yes_run "$P" 0; files "$P" >"$T/files-once"
P="$T/broken"; build "$P"
fake mv "$NTH"'; [ "$n" -lt 2 ] || { echo "mv: No space left on device" >&2; exit 1; }; exec "$REAL" "$@"'
faked "$P" 0
check "第二批寫入失敗 → 非 0、說做到哪裡與怎麼還原、不寫新紀錄" '[ "$RC" -ne 0 ] && anywhere "已寫入 4／6" && anywhere "/old/." && grep -q "^commit $V1$" "$P/.claude/template.lock" && is "$P/.claude/agents/both.md" "both v5" && is "$P/.claude/skills/a/SKILL.md" "a v1"'
run "$P" 1
check "重跑 → 沒有檔被誤列為你改過" '! has_sec 你改過 && has_sec "兩邊都改，保留你的（1 個）"'
COMMIT="$V6" run "$P" 1
check "模板又更新後才重跑 → 寫過的檔照樣更新，不當成改過" 'in_sec 會更新 .claude/agents/both.md && ! in_sec 兩邊都改 .claude/agents/both.md'
yes_run "$P" 0
check "重跑的結果與一次跑完相同" '[ "$RC" -eq 0 ] && files "$P" >"$T/files-again" && cmp -s "$T/files-once" "$T/files-again" && [ ! -e "$P/.claude-backups/.unfinished" ]'
for at in 1 2 3 4; do
    P="$T/kill$at"; build "$P"
    fake mv "$NTH"'; [ "$n" -ne '"$at"' ] || { kill -9 "$PPID"; exit 1; }; exec "$REAL" "$@"'
    faked "$P" 0; first=$RC
    yes_run "$P" 0
    check "在第 $at 次搬檔時被強制結束，重跑 → 結果相同" '[ "$first" -ne 0 ] && [ "$RC" -eq 0 ] && files "$P" >"$T/files-again" && cmp -s "$T/files-once" "$T/files-again"'
done
P="$T/term"; build "$P"
fake mv "$NTH"'; "$REAL" "$@"; [ "$n" -ne 1 ] || kill -TERM "$PPID"'
faked "$P" 0
check "收到中止訊號 → 說明做到哪裡，不寫新紀錄" '[ "$RC" -ne 0 ] && anywhere "已寫入 4／6" && grep -q "^commit $V1$" "$P/.claude/template.lock"'

echo "▶ 24. 寫入期間使用者又存檔"
late_mv() {  # $1=第幾次搬檔起失敗；第一次搬檔時，後面才輪到的兩個檔被存檔
    fake mv "$NTH"'; [ "$n" -lt '"$1"' ] || { echo "mv: No space left on device" >&2; exit 1; }
[ "$n" -ne 1 ] || { echo late >>"'"$P"'/.claude/skills/a/SKILL.md"; echo late >>"'"$P"'/.claude/rules/old.md"; }; exec "$REAL" "$@"'
}
restore_commands() { printf '%s\n' "$OUT" | sed -n 's/^.*\(cp -R .*\)$/\1/p'; }
P="$T/late"; build "$P"; late_mv 99
faked "$P" 0
check "還沒輪到的檔被存檔 → 不覆寫、不刪，並列出" '[ "$RC" -eq 0 ] && is "$P/.claude/skills/a/SKILL.md" "a v1
late" && is "$P/.claude/rules/old.md" "old v1
late" && in_sec "⚠️  預覽之後" .claude/skills/a/SKILL.md && in_sec "⚠️  預覽之後" .claude/rules/old.md && is "$P/.claude/agents/both.md" "both v5"'
P="$T/late-old"; build "$P"
printf 'mine\n' >"$T/舊時間"; touch -t 200001010000 "$T/舊時間"
fake mv "$NTH"'; [ "$n" -ne 1 ] || { cp -p "'"$T"'/舊時間" "'"$P"'/.claude/skills/a/SKILL.md"; cp -p "'"$T"'/舊時間" "'"$P"'/.claude/rules/old.md"; }; exec "$REAL" "$@"'
faked "$P" 0
check "寫入期間換成修改時間較舊的檔（cp -p）→ 保留並列出" '[ "$RC" -eq 0 ] && is "$P/.claude/skills/a/SKILL.md" mine && is "$P/.claude/rules/old.md" mine && in_sec "⚠️  預覽之後" .claude/skills/a/SKILL.md && in_sec "⚠️  預覽之後" .claude/rules/old.md'
P="$T/late-fail"; build "$P"; late_mv 3
faked "$P" 0
eval "$(restore_commands)"
check "略過之後才寫入失敗 → 照說明還原不會蓋掉剛存的內容" '[ "$RC" -ne 0 ] && anywhere 沒有做完 && is "$P/.claude/skills/a/SKILL.md" "a v1
late" && is "$P/.claude/rules/old.md" "old v1
late" && is "$P/.claude/agents/both.md" "both v1"'
P="$T/future"; build "$P"; touch -t 203801010000 "$P/.claude/agents/both.md"
yes_run "$P" 0
check "修改時間在未來、內容沒變的檔 → 照樣更新" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/both.md" "both v5"'

echo "▶ 25. 中斷記號與還原說明"
P="$T/marker"; install "$V5" "$P"; lock "$V5" "$P"; put "$P/.claude-backups/.unfinished" "$V5"
run "$P" 1
check "--dry-run 不清中斷記號" '[ "$RC" -eq 0 ] && [ -f "$P/.claude-backups/.unfinished" ]'
run "$P" 0
check "已是最新 → 清掉中斷記號" '[ "$RC" -eq 0 ] && anywhere 已是最新 && [ ! -e "$P/.claude-backups/.unfinished" ]'
P="$T/two-backups"; build "$P"; files "$P" >"$T/files-before"
fake mv "$NTH"'; [ "$n" -lt 2 ] || exit 1; exec "$REAL" "$@"'
fake_date() { printf '#!/usr/bin/env bash\necho %s\n' "$1" >"$T/fake/date"; chmod +x "$T/fake/date"; }
fake_date 2026-01-01-000001
faked "$P" 0
printf '%s\n' "$V5 ../../外面" "$V5 2026-01-01-000009" "$V5 \$(boom)" >>"$P/.claude-backups/.unfinished"
rm "$T/fake/mv"; fake_date 2026-01-01-000002
faked "$P" 0
check "中斷後重跑 → 兩份備份都列出，先新後舊；記號裡不合規格或不存在的不列" '[ "$RC" -eq 0 ] && [ "$(restore_commands | grep -o "2026-01-01-[0-9]*" | tr "\n" " ")" = "2026-01-01-000002 2026-01-01-000001 " ] && ! anywhere 外面 && ! anywhere boom'
eval "$(restore_commands)"
rm -f "$P/.claude/commands/new.md" "$P/.claude/agents/merged.md"
check "依序執行 → 回到第一次更新前的內容" 'files "$P" >"$T/files-after" && cmp -s "$T/files-before" "$T/files-after"'
P="$T/lock-only"; install "$V1" "$P"; lock "$V1" "$P"
fake mv "$NTH"'; [ "$n" -lt 4 ] || exit 1; exec "$REAL" "$@"'
faked "$P" 0; first=$RC
yes_run "$P" 0
check "只差版本紀錄沒寫完，重跑 → 仍印出上一份備份的還原方法" '[ "$first" -ne 0 ] && [ "$RC" -eq 0 ] && anywhere 只需要更新版本紀錄 && ! anywhere "No such file" && restore_commands | grep -qF "$(backups "$P")/old/."'
P="$T/lock-full"; build "$P"
fake cat 'case "$*" in *lock-next*) head -c 60 "$1"; echo "cat: No space left on device" >&2; exit 1 ;; esac; exec "$REAL" "$@"'
faked "$P" 0
check "版本紀錄寫到一半失敗 → 非 0，舊紀錄還在" '[ "$RC" -ne 0 ] && anywhere 沒有做完 && lock "$V1" "$T/once" && cmp -s "$P/.claude/template.lock" "$T/once/.claude/template.lock"'
P="$T/錢 \$HOME \`x\` it's"; build "$P"; files "$P" >"$T/files-before"
yes_run "$P" 0
check "結尾的 --take 指令用單引號包路徑" "printf '%s\n' \"\$OUT\" | grep -F \"gd '\" | grep -qF \"it'\\\\''s'\""
eval "$(restore_commands)"
rm -f "$P/.claude/commands/new.md" "$P/.claude/agents/merged.md"
check "路徑含 \$、反引號、單引號 → 還原指令照貼可用" '[ "$RC" -eq 0 ] && files "$P" >"$T/files-after" && cmp -s "$T/files-before" "$T/files-after"'
rm "$P/.claude/agents/both.md"
run "$P" 1
check "你刪掉的 → 提示可以用 --take 拿回來" 'has_sec 你刪掉的 && printf "%s\n" "$OUT" | grep -A3 "^你刪掉的" | grep -q -- "--take"'

echo "▶ 26. 寫入時開程式的次數"
P="$T/count2"; install "$V5" "$P"; lock "$V5" "$P"
: >"$T/mv.log"
fake mv 'echo x >>"'"$T"'/mv.log"; exec "$REAL" "$@"'
TEMPLATE="$TB" COMMIT="$VB" faked "$P" 0
check "同一個資料夾的 25 個檔一次搬完" '[ "$RC" -eq 0 ] && [ -f "$P/.claude/rules/r24.md" ] && [ "$(wc -l <"$T/mv.log")" -eq 2 ]'

echo "▶ 27. 從 gd.sh 回答確認"
P="$T/e2e2"; install "$V1" "$P"; lock "$V1" "$P"
OUT="$(cd "$T" && printf 'y\n' | TMPDIR="$T/tmp" GD_REF="$VE" GD_TEMPLATE="$TPL" "$BASH" "$REPO/scripts/gd.sh" "$P" 2>&1)"; RC=$?
check "回答 y → 更新完成" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/both.md" "both v5" && grep -q "^commit $VE$" "$P/.claude/template.lock"'

# git archive 的檔案時間是 commit 時間；session-start.sh 靠畫面原檔比產物新來決定要不要重產地圖
OLD_DATE="$(GIT_COMMITTER_DATE='2020-01-01T00:00:00Z' git -C "$TPL" commit-tree "$VE^{tree}" -p "$VE" -m old-date)"
P="$T/mtime"; install "$V1" "$P"; lock "$V1" "$P"
touch -t 202101010000 "$T/made-2021"
OUT="$(cd "$T" && TMPDIR="$T/tmp" GD_REF="$OLD_DATE" GD_TEMPLATE="$TPL" "$BASH" "$REPO/scripts/gd.sh" "$P" --yes 2>&1 </dev/null)"; RC=$?
check "寫入的檔用安裝當下的時間，不是 commit 的時間" '[ "$RC" -eq 0 ] && is "$P/.claude/agents/both.md" "both v5" && [ "$P/.claude/agents/both.md" -nt "$T/made-2021" ]'

echo
echo "通過 ${PASS}／失敗 ${FAIL}／略過 $SKIP"
[ "$FAIL" -eq 0 ]
