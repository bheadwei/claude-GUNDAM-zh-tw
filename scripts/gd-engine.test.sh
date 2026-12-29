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
run() {  # $1=目標，$2=dry-run，其餘是參數；環境變數 COMMIT、SHALLOW 可覆寫
    local dest="$1" dry="$2"; shift 2
    N=$((N + 1)); GT="$T/tmp/$N"; mkdir -p "$GT"
    OUT="$(cd "$T" && GD_TEMPLATE="${TEMPLATE:-$TPL}" GD_COMMIT="${COMMIT:-$V5}" GD_SRC="$T/src" GD_DEST="$dest" GD_TMP="$GT" \
        GD_DRY_RUN="$dry" GD_YES=0 GD_SHALLOW="${SHALLOW:-0}" "$BASH" "$ENGINE" "$@" 2>&1 </dev/null)"; RC=$?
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
check "不是 --dry-run → 印完預覽、說明還不能寫入、非 0、專案不變" '[ "$RC" -ne 0 ] && in_sec 會更新 .claude/skills/a/SKILL.md && anywhere 還不能寫入 && [ "$(snap "$P")" = "$before" ]'
run "$P" 1 --take .claude/agents/both.md
check "--take 還沒支援 → 非 0" '[ "$RC" -ne 0 ]'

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
cp "$ENGINE" "$TPL/scripts/lib/gd-engine.sh"
VE="$(commit engine)"
P="$T/e2e"; install "$V1" "$P"; lock "$V1" "$P"
before="$(snap "$P")"
OUT="$(cd "$T" && TMPDIR="$T/tmp" GD_REF="$VE" GD_TEMPLATE="$TPL" "$BASH" "$REPO/scripts/gd.sh" "$P" --dry-run 2>&1 </dev/null)"; RC=$?
check "gd <專案> --dry-run → 印出預覽、exit 0、專案不變" '[ "$RC" -eq 0 ] && in_sec 會更新 .claude/agents/both.md && ! anywhere scripts/lib && [ "$(snap "$P")" = "$before" ]'

echo
echo "通過 $PASS／失敗 $FAIL／略過 $SKIP"
[ "$FAIL" -eq 0 ]
