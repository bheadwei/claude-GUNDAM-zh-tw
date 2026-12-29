#!/usr/bin/env bash
# gd-engine.sh — 逐檔判斷專案裡的模板檔要更新、保留還是清掉，並印出預覽
#
# 由 gd.sh 從解開的模板內容裡執行，不直接執行。
# 環境變數：GD_TEMPLATE GD_COMMIT GD_SRC GD_DEST GD_TMP GD_DRY_RUN GD_YES GD_SHALLOW
# 語法限 bash 3.2 與 POSIX awk。Windows 開程式很慢，所以不可以逐檔開程式。

set -euo pipefail

die()  { echo "❌ $*" >&2; exit 1; }
warn() { echo "⚠️  $*" >&2; }

LOCK=.claude/template.lock
TAB="$(printf '\t')"

[ $# -eq 0 ] || die "這個版本還不支援：$1"

# 每行「類別 種類 路徑」，第一個符合的生效。managed＝受管、seed＝只在沒有時建立、clean＝只清不裝。
# dir＝整個資料夾、file＝單一檔、skeleton＝資料夾裡的 README.md、_*.md、.gitkeep
scope_rules() {
    local p
    for p in .claude/hooks/tests .claude/tests; do echo "clean dir $p"; done
    for p in agents commands rules skills hooks guides output-styles plugins templates ui scripts; do
        echo "managed dir .claude/$p"
    done
    for p in statusline.sh statusline-debug.sh settings.json README.md logs/.gitignore; do
        echo "managed file .claude/$p"
    done
    for p in context coordination; do echo "managed skeleton .claude/$p"; done
    echo "managed file .gitattributes"
    for p in .gitignore .worktreeinclude; do echo "seed file $p"; done
    for p in scripts/copy-template.sh scripts/copy-template.ps1 \
        scripts/update-template.sh scripts/update-template.ps1 scripts/check-counts.sh \
        scripts/sync-ui-sources.sh scripts/sync-ui-sources.test.sh \
        scripts/lib/vscode-live-server.sh scripts/lib/vscode-live-server.ps1 \
        CLAUDE_TEMPLATE.md .mcp.json.linux.example .mcp.json.windows.example; do
        echo "clean file $p"
    done
}

# 各 awk 程式共用。用 src=名稱 分辨正在讀哪個檔，第一個檔固定是範圍
# shellcheck disable=SC2016
AWK_SCOPE='
src == "rules" { n_rules++; split($0, r, " "); r_class[n_rules] = r[1]; r_kind[n_rules] = r[2]; r_path[n_rules] = r[3]; next }
function find_scope(p,   i, base) {
    if (p ~ /[\001-\037\177\\]/ || p ~ /(^|\/)(\.\.?)?(\/|$)/) return ""
    for (i = 1; i <= n_rules; i++) {
        if (r_kind[i] == "file") { if (p == r_path[i]) return r_class[i]; continue }
        if (index(p, r_path[i] "/") != 1) continue
        if (r_kind[i] == "dir") return r_class[i]
        base = p; sub(/.*\//, "", base)
        if (base == "README.md" || base == ".gitkeep" || base ~ /^_.*\.md$/) return r_class[i]
    }
    return ""
}
function scope(p) { if (!(p in scope_of)) scope_of[p] = find_scope(p); return scope_of[p] }
'
# 位元組比對：BSD awk 在 UTF-8 locale 遇到不合法的位元組會中止
scope_awk() {
    local prog="$1"; shift
    LC_ALL=C awk -F'\t' "$AWK_SCOPE$prog" src=rules "$GD_TMP/rules" "$@"
}

tpl_git() { git -C "$GD_TEMPLATE" -c core.quotePath=false -c log.showRoot=true -c log.showSignature=false \
        -c log.diffMerges=separate "$@"; }

# 路徑、內容編號、權限
read_template() {
    tpl_git ls-tree -r --full-tree "$GD_COMMIT" >"$GD_TMP/tree"
    # shellcheck disable=SC2016
    scope_awk '{ split($1, a, " "); s = scope($2); if (s == "managed" || s == "seed") print $2 "\t" a[3] "\t" a[1] }' \
        src=tree "$GD_TMP/tree" >"$GD_TMP/new"
}

# 路徑、內容編號。-m：合併時才產生的內容也要算
read_history() {
    # 不給路徑條件：git 會因此略過部分合併的分支
    # shellcheck disable=SC2016
    tpl_git log --format= --raw --no-abbrev --no-renames --no-color -m "$GD_COMMIT" \
        | scope_awk '{ split($1, a, " "); if (a[2] ~ /^100/ && scope($2) != "" && !seen[$2, a[4]]++) print $2 "\t" a[4] }' \
            src=log - >"$GD_TMP/history"
}

# 格式：第一行「gd-lock 1」、第二行「commit <編號>」，其餘「<內容編號>  <路徑>」。
# 內容來自專案，不可信。同一路徑有兩種編號（合併時兩邊都留）→ 記成 ?，跟任何內容都不相同
HAS_LOCK=0; OLD_COMMIT=""
read_lock() {
    local file="$GD_DEST/$LOCK" first
    : >"$GD_TMP/lock"; : >"$GD_TMP/lock-bad"
    [ -e "$file" ] || [ -L "$file" ] || return 0
    [ -f "$file" ] && [ -r "$file" ] || die "讀不到版本紀錄：$file"
    HAS_LOCK=1
    LC_ALL=C tr -d '\r' <"$file" >"$GD_TMP/lock-raw"
    IFS= read -r first <"$GD_TMP/lock-raw" || true
    [ "$first" = "gd-lock 1" ] || die "不認得版本紀錄的格式：$file
   可能是更新版的 gd 寫的，請先不加 --offline 再試一次。
   如果是檔案壞了，刪掉它再執行，gd 會改查模板的歷史"
    # shellcheck disable=SC2016
    scope_awk '
        function is_hash(h) { return length(h) == 40 && h !~ /[^0-9a-f]/ }
        FNR == 1 { next }
        FNR == 2 && /^commit / && is_hash(substr($0, 8)) { print substr($0, 8) >commit_file; next }
        {
            h = substr($0, 1, 40); p = substr($0, 43); s = scope(p)
            if (!is_hash(h) || substr($0, 41, 2) != "  " || (s != "managed" && s != "seed")) {
                gsub(/[\001-\037\177]/, "?"); print >bad_file; next
            }
            if (!(p in hash)) hash[p] = h
            else if (hash[p] != h) hash[p] = "?"
        }
        END { for (p in hash) print p "\t" hash[p] }
    ' src=lock commit_file="$GD_TMP/old-commit" bad_file="$GD_TMP/lock-bad" "$GD_TMP/lock-raw" >"$GD_TMP/lock"
    [ ! -f "$GD_TMP/old-commit" ] || IFS= read -r OLD_COMMIT <"$GD_TMP/old-commit"
}

warn_lock() {
    local count rc=0
    if [ -s "$GD_TMP/lock-bad" ]; then
        count="$(awk 'END { print NR }' "$GD_TMP/lock-bad")"
        warn "版本紀錄有 $count 行不合規格或不在範圍內，已忽略："
        LC_ALL=C sed -n '1,5s/^/   /p' "$GD_TMP/lock-bad" >&2
    fi
    [ "$HAS_LOCK" = 1 ] || return 0
    [ -n "$OLD_COMMIT" ] && tpl_git merge-base --is-ancestor "$OLD_COMMIT" "$GD_COMMIT" 2>/dev/null || rc=$?
    if [ -z "$OLD_COMMIT" ] || [ "$rc" -gt 1 ] || { [ "$rc" = 1 ] && [ "$GD_SHALLOW" = 1 ]; }; then
        warn "無法確認專案裝的版本（${OLD_COMMIT:-紀錄裡沒有}）是不是比這次的舊"
    elif [ "$rc" = 1 ]; then
        warn "可能裝回舊的版本：專案裝的 ${OLD_COMMIT:0:7} 不在這次版本 ${GD_COMMIT:0:7} 的歷史裡"
    fi
}

# 輸出「種類 路徑」：f 檔案、d 資料夾、l 符號連結、o 其他、u 不能讀的資料夾。
# 只看範圍內的位置，所以不會碰到 .mcp.json、.env、worktrees/ 等
scan_project() (
    d="$GD_DEST"
    while [ ! -e "$d" ] && [ ! -L "$d" ] && [ -n "$d" ]; do d="${d%/*}"; done
    # 不能進入時，裡面的專案看起來會像不存在
    [ -x "${d:-/}" ] || die "不能進入這個資料夾：$d"
    [ -d "$GD_DEST" ] || return 0
    cd "$GD_DEST"
    roots=()
    while read -r _ _ root; do
        rest="$root"; p=""
        while :; do
            p="${p:+$p/}${rest%%/*}"
            if [ "$p" = "$root" ]; then
                if [ -e "$p" ] || [ -L "$p" ]; then roots+=("$p"); fi
                break
            fi
            rest="${rest#*/}"
            if [ -L "$p" ]; then printf 'l\t%s\n' "$p"; break; fi
            [ -e "$p" ] || break
            if [ ! -d "$p" ]; then printf 'o\t%s\n' "$p"; break; fi
            if [ ! -x "$p" ]; then printf 'u\t%s\n' "$p"; break; fi
        done
    done <"$GD_TMP/rules"
    [ ${#roots[@]} -gt 0 ] || return 0

    # 檔名含換行、CR 或 tab 會弄亂清單；模板不會有這種檔，略過即可
    rc=0
    find "${roots[@]}" \( -name $'*\n*' -o -name $'*\r*' -o -name $'*\t*' \) -prune \
        -o -type f -exec printf 'f\t%s\n' {} + \
        -o -type d -exec printf 'd\t%s\n' {} + \
        -o -type l -exec printf 'l\t%s\n' {} + \
        -o -exec printf 'o\t%s\n' {} + >"$GD_TMP/found" 2>"$GD_TMP/find-err" || rc=$?
    cat "$GD_TMP/found"
    denied=0
    while IFS="$TAB" read -r kind p; do
        if [ "$kind" = d ] && { [ ! -r "$p" ] || [ ! -x "$p" ]; }; then
            printf 'u\t%s\n' "$p"; denied=1
        fi
    done <"$GD_TMP/found"
    if [ "$rc" != 0 ]; then
        warn "讀取專案時有錯誤："
        cat "$GD_TMP/find-err" >&2
        [ "$denied" = 1 ] || die "讀取專案失敗：$GD_DEST"
    fi
)

need_history() {
    # shellcheck disable=SC2016
    scope_awk '
        src == "new"  { new[$1]; next }
        src == "lock" { lock[$1]; next }
        $1 == "f" && !($2 in lock) && (!has_lock || ($2 in new)) && scope($2) != "" && scope($2) != "seed" { found = 1 }
        END { exit !found }
    ' has_lock="$HAS_LOCK" src=new "$GD_TMP/new" src=lock "$GD_TMP/lock" src=scan "$GD_TMP/scan"
}

# 輸出「路徑、原樣的編號、CRLF 換成 LF 後的編號」；不能讀的檔另外列在 unreadable
hash_project() {
    local p git_dir="$GD_TMP/hash.git"
    # shellcheck disable=SC2016
    scope_awk '
        src == "scan" { if ($1 == "f" && ($2 in known) && scope($2) != "" && scope($2) != "seed" && !seen[$2]++) print $2; next }
        { known[$1] }
    ' src=known "$GD_TMP/new" "$GD_TMP/lock" "$GD_TMP/history" src=scan "$GD_TMP/scan" >"$GD_TMP/candidates"
    : >"$GD_TMP/readable"; : >"$GD_TMP/unreadable"; : >"$GD_TMP/hashes"
    [ -s "$GD_TMP/candidates" ] || return 0
    while IFS= read -r p; do
        if [ -r "$GD_DEST/$p" ]; then printf '%s\n' "$p"; else printf '%s\n' "$p" >&3; fi
    done <"$GD_TMP/candidates" >"$GD_TMP/readable" 3>"$GD_TMP/unreadable"
    [ -s "$GD_TMP/readable" ] || return 0

    # 用自己的空 repo 算：專案可能不是 git repo、可能是 sha256，它的 .gitattributes 也可能指定會執行程式的 filter
    GIT_DEFAULT_HASH=sha1 git init --quiet --bare --template= "$git_dir"
    mkdir -p "$git_dir/info"
    echo '* text=auto !eol !crlf -filter -ident -working-tree-encoding' >"$git_dir/info/attributes"
    (
        # Git Bash 不轉換標準輸入裡的 /d/… 路徑，所以只傳相對路徑
        cd "$GD_DEST" || exit 1
        set -- --git-dir "$git_dir" --work-tree . -c core.bare=false -c core.longpaths=true -c core.safecrlf=false
        git "$@" hash-object --no-filters --stdin-paths <"$GD_TMP/readable" >"$GD_TMP/hash-raw" \
            && git "$@" -c core.autocrlf=input hash-object --stdin-paths <"$GD_TMP/readable" >"$GD_TMP/hash-lf"
    ) || die "計算專案檔案的內容編號失敗"
    paste "$GD_TMP/readable" "$GD_TMP/hash-raw" "$GD_TMP/hash-lf" >"$GD_TMP/hashes"
}

# plan.tsv 每行 6 欄，依路徑排序，沒有值的欄是 -：
#   分類、路徑、新版的內容編號、新版的權限、寫完後要記進版本紀錄的編號、說明（blocked 是擋住它的路徑與原因）
# 分類：same 不用動、add 新增、update 更新、delete 備份後刪除、conflict 兩邊都改、mine 你改過、
#       deleted 你刪掉的、kept 模板已移除但你改過、blocked 不動、own 使用者自己的檔
classify() {
    # shellcheck disable=SC2016
    scope_awk '
        src == "new"        { all[$1]; new[$1] = $2; mode[$1] = $3; next }
        src == "lock"       { all[$1]; lock[$1] = $2; next }
        src == "history"    { in_history[$1]; past[$1, $2]; next }
        src == "unreadable" { unreadable[$0]; next }
        src == "hashes"     { raw[$1] = $2; lf[$1] = $3; next }
        src == "scan"       { if ($1 == "f") all[$2]; if (!($2 in type) || $1 == "u") type[$2] = $1; next }

        function same_as(p, h) { return raw[p] == h || lf[p] == h }
        function why(t) {
            if (t == "l") return "符號連結"
            if (t == "u") return "不能讀"
            if (t == "d") return "是資料夾"
            return "不是資料夾"
        }
        function blocker(p,   i, n, parts, up) {
            n = split(p, parts, "/"); up = ""
            for (i = 1; i < n; i++) {
                up = up (i > 1 ? "/" : "") parts[i]
                if ((up in type) && type[up] != "d") return up "（" why(type[up]) "）"
            }
            if (p in unreadable) return p "（不能讀）"
            if ((p in type) && type[p] != "f") return p "（" (type[p] == "o" ? "不是一般檔案" : why(type[p])) "）"
            if ((p in new) && mode[p] !~ /^100/) return p "（模板這版不是一般檔案）"
            return ""
        }
        function put(cat, p, next_lock, note) {
            print cat "\t" p "\t" (p in new ? new[p] : "-") "\t" (p in new ? mode[p] : "-") "\t" next_lock "\t" (note == "" ? "-" : note)
        }
        END {
            for (p in all) {
                class = scope(p)
                if (class == "") continue
                exists = (p in type)
                if ((p in new) || (p in lock) || (p in in_history)) {
                    b = blocker(p)
                    if (b != "") { put("blocked", p, (p in lock) ? lock[p] : "-", b); continue }
                }
                if (p in new) {
                    if (!exists)                         put((p in lock) ? "deleted" : "add", p, new[p])
                    else if (class == "seed" || same_as(p, new[p])) put("same", p, new[p])
                    else if (p in lock) {
                        if (same_as(p, lock[p]))         put("update", p, new[p])
                        else if (lock[p] == new[p])      put("mine", p, new[p])
                        else                             put("conflict", p, new[p])
                    }
                    else if (((p, raw[p]) in past) || ((p, lf[p]) in past)) put("update", p, new[p])
                    else                                 put("conflict", p, new[p])
                }
                else if (!exists || class == "seed") continue
                else if (p in lock)                      put(same_as(p, lock[p]) ? "delete" : "kept", p, "-")
                # 有紀錄時不靠歷史判斷：使用者可能是從備份放回來的
                else if (has_lock || !(p in in_history)) put("own", p, "-")
                else put(((p, raw[p]) in past) || ((p, lf[p]) in past) ? "delete" : "kept", p, "-")
            }
        }
    ' has_lock="$HAS_LOCK" src=new "$GD_TMP/new" src=lock "$GD_TMP/lock" src=history "$GD_TMP/history" \
        src=unreadable "$GD_TMP/unreadable" src=hashes "$GD_TMP/hashes" src=scan "$GD_TMP/scan" \
        | LC_ALL=C sort -t "$TAB" -k2,2 >"$GD_TMP/plan-exact"

    # 檔名只差大小寫（或 Unicode 組合方式）時，清單上看不到但檔案系統認為存在
    local cat p rest
    while IFS="$TAB" read -r cat p rest; do
        if [ "$cat" = add ] && { [ -e "$GD_DEST/$p" ] || [ -L "$GD_DEST/$p" ]; }; then
            rest="${rest%%"$TAB"*}$TAB-$TAB-$TAB${p}（已有只差大小寫的檔）"
            cat=blocked
        fi
        printf '%s\t%s\t%s\n' "$cat" "$p" "$rest"
    done <"$GD_TMP/plan-exact" >"$GD_TMP/plan.tsv"
}

version_label() { tpl_git log -1 --date=short --format='%h（%cd）' "$1" 2>/dev/null || printf '%s' "${1:0:7}"; }

print_preview() {
    local from
    if [ -n "$OLD_COMMIT" ]; then from="$(version_label "$OLD_COMMIT")"
    elif [ "$HAS_LOCK" = 1 ]; then from="不明"
    else from="沒有紀錄"; fi
    echo "專案：$GD_DEST"
    echo "模板版本：$from → $(version_label "$GD_COMMIT")"
    # shellcheck disable=SC2016
    LC_ALL=C awk -F'\t' -v full="$GD_DRY_RUN" '
        function section(cat, title, foldable,   i, n, dir, dirs, count, order) {
            if (!total[cat]) return
            print title "（" total[cat] " 個）"
            if (!foldable || full == 1 || total[cat] <= 20) {
                for (i = 1; i <= total[cat]; i++) print "  " item[cat, i]
                return
            }
            for (i = 1; i <= total[cat]; i++) {
                dir = item[cat, i]
                if (dir !~ /\//) dir = "專案根目錄"
                else if (match(dir, /^[^\/]*\/[^\/]*\//)) dir = substr(dir, 1, RLENGTH)
                else sub(/[^\/]*$/, "", dir)
                if (!(dir in count)) order[++dirs] = dir
                count[dir]++
            }
            for (i = 1; i <= dirs; i++) print "  " order[i] "（" count[order[i]] " 個）"
        }
        $1 == "blocked" { if (!($6 in held)) held_order[++n_held] = $6; held[$6]++ }
        { item[$1, ++total[$1]] = $2 }
        END {
            section("conflict", "兩邊都改，保留你的")
            section("delete", "會刪除")
            section("update", "會更新", 1)
            section("add", "會新增", 1)
            section("mine", "你改過，保留")
            section("deleted", "你刪掉的，不補回")
            section("kept", "模板已移除但你改過，保留")
            if (n_held) {
                print "不動，請自己確認（" total["blocked"] " 個）"
                for (i = 1; i <= n_held; i++) print "  " held_order[i] (held[held_order[i]] > 1 ? "，影響 " held[held_order[i]] " 個檔" : "")
            }
            if (total["own"]) print "你自己的檔：" total["own"] " 個，不動"
            if (!(total["conflict"] + total["delete"] + total["update"] + total["add"])) print "沒有要變更的檔"
        }
    ' "$GD_TMP/plan.tsv"
}

scope_rules >"$GD_TMP/rules"
read_template
read_lock
scan_project >"$GD_TMP/scan"
: >"$GD_TMP/history"
if need_history; then read_history; fi
hash_project
classify
print_preview
warn_lock

if [ "$GD_DRY_RUN" = 1 ]; then
    echo "只有預覽，沒有寫入任何檔"
    exit 0
fi
die "這個版本還不能寫入，專案沒有任何變更（只看預覽請加 --dry-run）"
