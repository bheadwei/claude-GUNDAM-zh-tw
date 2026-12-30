#!/usr/bin/env bash
# gd-engine.sh — 逐檔判斷專案裡的模板檔要更新、保留還是清掉，印出預覽，確認後寫入
#
# 由 gd.sh 從解開的模板內容裡執行，不直接執行。
# 環境變數：GD_TEMPLATE GD_COMMIT GD_SRC GD_DEST GD_TMP GD_DRY_RUN GD_YES GD_SHALLOW
# 語法限 bash 3.2 與 POSIX awk。Windows 開程式很慢，所以不可以逐檔開程式。

set -euo pipefail

die()  { echo "❌ $*" >&2; exit 1; }
warn() { echo "⚠️  $*" >&2; }
# 給使用者照貼的指令用
quote() { printf "'%s'" "$(printf '%s' "$1" | LC_ALL=C sed "s/'/'\\\\''/g")"; }

LOCK=.claude/template.lock
BACKUPS=.claude-backups
# 寫入中斷時會留著，裡面是當時要裝的版本與備份位置
UNFINISHED="$BACKUPS/.unfinished"
TAB="$(printf '\t')"

TAKE=0
: >"$GD_TMP/take-args"
while [ $# -gt 0 ]; do
    [ "$1" = --take ] && [ $# -ge 2 ] || die "不認得的參數：$1"
    case "$2" in ''|*[[:cntrl:]]*) die "--take 的檔案路徑不對：「$2」。專案沒有任何變更" ;; esac
    TAKE=1
    printf '%s\n' "$2" >>"$GD_TMP/take-args"
    shift 2
done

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

# 不用 git -C，理由同 gd.sh 的 git_in
tpl_git() { (cd "$GD_TEMPLATE" && git -c core.quotePath=false -c log.showRoot=true -c log.showSignature=false \
        -c log.diffMerges=separate "$@"); }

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

# 上次寫到一半中斷時，已經寫好的檔跟舊紀錄對不起來，要靠當時的版本認出來。
# 每行「commit 編號、那次的備份資料夾名稱」，不可信
read_unfinished() {
    local file="$GD_DEST/$UNFINISHED" commit run dir
    : >"$GD_TMP/unfinished"; : >"$GD_TMP/unfinished-runs"
    [ -f "$file" ] && [ -r "$file" ] || return 0
    if [ "$TAKE" = 0 ] && [ ! -L "$GD_DEST/$BACKUPS" ]; then
        while read -r commit run; do
            case "$run" in ''|*[!0-9-]*) continue ;; esac
            dir="$GD_DEST/$BACKUPS/$run"
            if [ ! -L "$dir" ] && [ ! -L "$dir/old" ] && [ -d "$dir/old" ]; then printf '%s\n' "$run"; fi
        done <"$file" | LC_ALL=C awk '{ run[NR] = $0 } END { for (i = NR; i; i--) print run[i] }' >"$GD_TMP/unfinished-runs"
    fi
    LC_ALL=C cut -d ' ' -f1 "$file" | LC_ALL=C sort -u | while IFS= read -r commit; do
        case "$commit" in ''|*[!0-9a-f]*) continue ;; esac
        [ ${#commit} -eq 40 ] || continue
        tpl_git ls-tree -r --full-tree "$commit" 2>/dev/null || true
    # shellcheck disable=SC2016
    done | scope_awk '{ split($1, a, " "); if (scope($2) != "") print $2 "\t" a[3] }' src=tree - >"$GD_TMP/unfinished"
}

DOWNGRADE=0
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
        DOWNGRADE=1
        warn "無法確認專案裝的版本（${OLD_COMMIT:-紀錄裡沒有}）是不是比這次的舊"
    elif [ "$rc" = 1 ]; then
        DOWNGRADE=1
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

# 用自己的空 repo 算：專案可能不是 git repo、可能是 sha256，它的 .gitattributes 也可能指定會執行程式的 filter。
# Git Bash 不轉換標準輸入裡的 /d/… 路徑，所以要先進到專案、只傳相對路徑
project_git() {
    git --git-dir "$GD_TMP/hash.git" --work-tree . -c core.bare=false -c core.longpaths=true -c core.safecrlf=false "$@"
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

    GIT_DEFAULT_HASH=sha1 git init --quiet --bare --template= "$git_dir"
    mkdir -p "$git_dir/info"
    echo '* text=auto !eol !crlf -filter -ident -working-tree-encoding' >"$git_dir/info/attributes"
    (
        cd "$GD_DEST" || exit 1
        project_git hash-object --no-filters --stdin-paths <"$GD_TMP/readable" >"$GD_TMP/hash-raw" \
            && project_git -c core.autocrlf=input hash-object --stdin-paths <"$GD_TMP/readable" >"$GD_TMP/hash-lf"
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
        src == "unfinished" { unfinished[$1, $2]; next }
        src == "unreadable" { unreadable[$0]; next }
        src == "hashes"     { raw[$1] = $2; lf[$1] = $3; next }
        src == "scan"       { if ($1 == "f") all[$2]; if (!($2 in type) || $1 == "u") type[$2] = $1; next }

        function same_as(p, h) { return raw[p] == h || lf[p] == h }
        function unmodified(p) {
            return same_as(p, lock[p]) || ((p, raw[p]) in unfinished) || ((p, lf[p]) in unfinished)
        }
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
                        if (unmodified(p))               put("update", p, new[p])
                        else if (lock[p] == new[p])      put("mine", p, new[p])
                        else                             put("conflict", p, new[p])
                    }
                    else if (((p, raw[p]) in past) || ((p, lf[p]) in past)) put("update", p, new[p])
                    else                                 put("conflict", p, new[p])
                }
                else if (!exists || class == "seed") continue
                else if (p in lock)                      put(unmodified(p) ? "delete" : "kept", p, "-")
                # 有紀錄時不靠歷史判斷：使用者可能是從備份放回來的
                else if (has_lock || !(p in in_history)) put("own", p, "-")
                else put(((p, raw[p]) in past) || ((p, lf[p]) in past) ? "delete" : "kept", p, "-")
            }
        }
    ' has_lock="$HAS_LOCK" src=new "$GD_TMP/new" src=lock "$GD_TMP/lock" src=history "$GD_TMP/history" \
        src=unfinished "$GD_TMP/unfinished" src=unreadable "$GD_TMP/unreadable" src=hashes "$GD_TMP/hashes" src=scan "$GD_TMP/scan" \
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

normalize_take() {
    local p="$1" dir
    if command -v cygpath >/dev/null 2>&1; then
        case "$p" in *\\*|[A-Za-z]:/*) p="$(cygpath -u "$p")" ;; esac
    fi
    case "$p" in
        "$GD_DEST"/*) p="${p#"$GD_DEST"/}" ;;
        /*)
            if dir="$(cd "${p%/*}/" 2>/dev/null && pwd -P)"; then
                case "$dir/" in "$GD_DEST"/*) dir="${dir#"$GD_DEST"}/${p##*/}"; p="${dir#/}" ;; esac
            fi ;;
    esac
    while :; do case "$p" in ./*) p="${p#./}" ;; *) break ;; esac; done
    printf '%s\n' "$p"
}

# 把 plan.tsv 換成只有指定的檔；有一個不行就整批不做
select_take() {
    local p
    while IFS= read -r p; do normalize_take "$p"; done <"$GD_TMP/take-args" >"$GD_TMP/take"
    mv "$GD_TMP/plan.tsv" "$GD_TMP/plan-all"
    # shellcheck disable=SC2016
    scope_awk '
        BEGIN { OFS = "\t" }
        src == "plan" { cat[$2] = $1; hash[$2] = $3; mode[$2] = $4; note[$2] = $6; next }
        function refuse(why) { print "   " $0 "：" why >refused }
        seen[$0]++ { next }
        {
            s = scope($0); c = cat[$0]
            if (s != "managed" && s != "seed") refuse("不歸模板管")
            else if (c == "" || hash[$0] == "-") refuse("這版模板沒有這個檔")
            else if (c == "blocked") refuse("不能動，" note[$0])
            else if (s == "seed" && c == "same") refuse("只在沒有時建立，專案已經有了")
            else print (c == "same" ? c : (c == "add" || c == "deleted") ? "add" : "update"), $0, hash[$0], mode[$0], hash[$0], "-"
        }
    ' refused="$GD_TMP/refused" src=plan "$GD_TMP/plan-all" src=take "$GD_TMP/take" \
        | LC_ALL=C sort -t "$TAB" -k2,2 >"$GD_TMP/plan.tsv"
    [ ! -s "$GD_TMP/refused" ] || die "--take 不能用在這些檔，專案沒有任何變更：
$(cat "$GD_TMP/refused")"
}

version_label() { tpl_git log -1 --date=short --format='%h（%cd）' "$1" 2>/dev/null || printf '%s' "${1:0:7}"; }

count_extras() { awk 'END { print NR }' "$EXTRAS/todo"; }

print_preview() {
    local from
    if [ -n "$OLD_COMMIT" ]; then from="$(version_label "$OLD_COMMIT")"
    elif [ "$HAS_LOCK" = 1 ]; then from="不明"
    else from="沒有紀錄"; fi
    echo "專案：$GD_DEST"
    echo "模板版本：$from → $(version_label "$GD_COMMIT")"
    # shellcheck disable=SC2016
    TAKE_COMMAND="gd $(quote "$GD_DEST") --take <檔案>" LC_ALL=C awk -F'\t' -v full="$GD_DRY_RUN" -v extras="$(count_extras)" '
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
            if (total["deleted"]) print "  不是你刪的（例如被 .gitignore 排除，換電腦後不見）→ 拿回來：" ENVIRON["TAKE_COMMAND"]
            section("kept", "模板已移除但你改過，保留")
            if (n_held) {
                print "不動，請自己確認（" total["blocked"] " 個）"
                for (i = 1; i <= n_held; i++) print "  " held_order[i] (held[held_order[i]] > 1 ? "，影響 " held[held_order[i]] " 個檔" : "")
            }
            if (total["own"]) print "你自己的檔：" total["own"] " 個，不動"
            if (!(total["conflict"] + total["delete"] + total["update"] + total["add"] + extras)) print "沒有要變更的檔"
        }
    ' "$GD_TMP/plan.tsv"
}

# 版本紀錄的新內容。沒處理到的檔（skipped，或沒列在 --take）維持原本那一行
build_lock() {
    {
        echo "gd-lock 1"
        if [ "$TAKE" = 0 ]; then echo "commit $GD_COMMIT"
        # --take 只換幾個檔，其他檔還是原本的版本
        elif [ -n "$OLD_COMMIT" ]; then echo "commit $OLD_COMMIT"; fi
        # shellcheck disable=SC2016
        LC_ALL=C awk -F'\t' '
            src == "lock"    { lock[$1] = $2; if (take) next_lock[$1] = $2; next }
            src == "skipped" { skipped[$0]; next }
            { next_lock[$2] = ($2 in skipped) ? (($2 in lock) ? lock[$2] : "-") : $5 }
            END {
                for (p in next_lock) {
                    h = next_lock[p]
                    # 編號有衝突的行換成全 0：格式合法，又不會跟任何內容相同
                    if (h == "?") h = "0000000000000000000000000000000000000000"
                    if (h != "-") print p "\t" h
                }
            }
        ' take="$TAKE" src=lock "$GD_TMP/lock" src=skipped "$GD_TMP/skipped" src=plan "$GD_TMP/plan.tsv" \
            | LC_ALL=C sort -t "$TAB" -k1,1 | LC_ALL=C awk -F'\t' '{ print $2 "  " $1 }'
    } >"$GD_TMP/lock-next"
}

# 留著的話，之後刻意改回那一版的檔會被當成沒改過
clear_unfinished() {
    if [ "$TAKE" = 0 ] && [ ! -L "$GD_DEST/$BACKUPS" ]; then rm -f "$GD_DEST/$UNFINISHED"; fi
}

lock_writable() {
    [ ! -L "$GD_DEST/.claude" ] && [ ! -L "$GD_DEST/$LOCK" ] || return 1
    [ ! -e "$GD_DEST/.claude" ] || [ -d "$GD_DEST/.claude" ]
}

# WRITE_LOCK：這次要不要寫紀錄；LOCK_OUTDATED：就算沒有檔要變更也得寫
plan_lock() {
    WRITE_LOCK=1; LOCK_OUTDATED=0
    if ! lock_writable; then
        WRITE_LOCK=0
        warn ".claude 或 $LOCK 是符號連結或不是資料夾，不會寫版本紀錄"
    # 只有幾行的紀錄會讓其他檔看起來像裝過這一版；沒有紀錄時，下次查歷史就認得出來
    elif [ "$TAKE$HAS_LOCK" = 10 ]; then
        WRITE_LOCK=0
    elif [ "$HAS_LOCK" = 0 ] || [ "$TAKE$OLD_COMMIT" = 0 ]; then
        LOCK_OUTDATED=1
    else
        LC_ALL=C grep -v '^commit ' "$GD_TMP/lock-next" >"$GD_TMP/rows-next"
        LC_ALL=C grep -v '^commit ' "$GD_TMP/lock-raw" >"$GD_TMP/rows-old" || true
        cmp -s "$GD_TMP/rows-old" "$GD_TMP/rows-next" || LOCK_OUTDATED=1
    fi
}

count_plan() {
    LC_ALL=C awk -F'\t' -v cats=" $1 " 'index(cats, " " $1 " ") { n++ } END { print n + 0 }' "$GD_TMP/plan.tsv"
}

confirm() {
    local answer="" question="要繼續嗎？[y/N] "
    if [ "$DOWNGRADE" = 1 ]; then question="仍要用這個版本嗎？[y/N] "
    elif [ "$GD_YES" = 1 ]; then return 0; fi
    printf '%s' "$question" >&2
    if ! read -r answer && [ -z "$answer" ]; then
        echo >&2
        [ "$GD_YES" = 0 ] || die "可能裝回舊的版本，--yes 不能略過這一題。專案沒有任何變更"
        die "沒辦法詢問，所以只印了預覽，專案沒有任何變更（不要詢問請加 --yes）"
    fi
    case "${answer%$'\r'}" in y|Y) ;; *) die "已停止，專案沒有任何變更" ;; esac
}

# 以下都在專案根目錄執行，只用相對路徑

in_batches() {  # $1=清單，其餘是指令；每 100 個路徑執行一次
    local list="$1" p batch=(); shift
    while IFS= read -r p; do
        batch+=("$p")
        [ ${#batch[@]} -lt 100 ] || { "$@" "${batch[@]}"; batch=(); }
    done <"$list"
    [ ${#batch[@]} -eq 0 ] || "$@" "${batch[@]}"
}

# 每一層都不是符號連結，存在的都是資料夾
safe_dir() {
    local rest="$1" up=""
    while :; do
        up="${up:+$up/}${rest%%/*}"
        [ ! -L "$up" ] || return 1
        [ -e "$up" ] || return 0
        [ -d "$up" ] || return 1
        [ "$up" != "$1" ] || return 0
        rest="${rest#*/}"
    done
}

parent_of() { case "$1" in */*) PARENT="${1%/*}" ;; *) PARENT=. ;; esac; }

# 種類跟預覽時一樣：要新增的還不存在，要更新、刪除的還是一般檔案
untouched() {
    parent_of "$2"
    safe_dir "$PARENT" || return 1
    if [ "$1" = add ]; then [ ! -e "$2" ] && [ ! -L "$2" ]
    else [ -f "$2" ] && [ ! -L "$2" ] && [ -r "$2" ]; fi
}

# 停在確認那一步時專案可能又改了：跟預覽時不同的移出 todo，記到 skipped
recheck() {
    local cat p want
    while IFS="$TAB" read -r cat p want; do
        if untouched "$cat" "$p"; then printf '%s\t%s\t%s\n' "$cat" "$p" "$want"
        else printf '%s\n' "$p" >&3; fi
    done <"$GD_TMP/todo" >"$GD_TMP/todo-same" 3>>"$GD_TMP/skipped"
    LC_ALL=C awk -F'\t' '$1 != "add" { print $2 }' "$GD_TMP/todo-same" >"$GD_TMP/now-paths"
    : >"$GD_TMP/now-hashes"
    [ ! -s "$GD_TMP/now-paths" ] \
        || project_git hash-object --no-filters --stdin-paths <"$GD_TMP/now-paths" >"$GD_TMP/now-hashes"
    paste "$GD_TMP/now-paths" "$GD_TMP/now-hashes" >"$GD_TMP/now"
    # shellcheck disable=SC2016
    LC_ALL=C awk -F'\t' '
        src == "now" { now[$1] = $2; next }
        $1 == "add" || now[$2] == $3 { print; next }
        { print $2 >>skipped }
    ' skipped="$GD_TMP/skipped" src=now "$GD_TMP/now" src=todo "$GD_TMP/todo-same" >"$GD_TMP/todo"
}

check_writable() {
    local cat p rest
    while IFS="$TAB" read -r cat p rest; do
        parent_of "$p"
        while [ ! -e "$PARENT" ]; do parent_of "$PARENT"; done
        [ -w "$PARENT" ] && [ -x "$PARENT" ] || die "不能寫入這個資料夾：$GD_DEST/$PARENT"
    done <"$GD_TMP/todo"
    [ "$WRITE_LOCK" = 0 ] || [ ! -e .claude ] || [ -w .claude ] || die "不能寫入這個資料夾：$GD_DEST/.claude"
}

make_run_dir() {
    local stamp dir n=1
    [ ! -L "$BACKUPS" ] || die "$BACKUPS 是符號連結，備份會寫到專案外"
    if [ ! -e "$BACKUPS" ]; then mkdir "$BACKUPS"; MADE_BACKUPS=1; fi
    [ -d "$BACKUPS" ] || die "$BACKUPS 不是資料夾，不能放備份"
    [ ! -L "$UNFINISHED" ] || die "$UNFINISHED 是符號連結"
    if [ ! -e "$BACKUPS/.gitignore" ] && [ ! -L "$BACKUPS/.gitignore" ]; then echo '*' >"$BACKUPS/.gitignore"; fi
    stamp="$(date +%Y-%m-%d-%H%M%S)"
    dir="$BACKUPS/$stamp"
    until mkdir "$dir" 2>/dev/null; do
        [ -e "$dir" ] || [ -L "$dir" ] || die "建立備份資料夾失敗：$GD_DEST/$dir"
        n=$((n + 1)); dir="$BACKUPS/$stamp-$n"
    done
    RUN="$dir"
}

copy_files() {  # $1=清單，$2=來源，$3=目的
    [ -s "$1" ] || return 0
    mkdir -p "$3"
    # macOS 的 tar 預設會另外產生 ._ 開頭的檔
    COPYFILE_DISABLE=1 tar -C "$2" -cf - -T "$1" | tar -xpf - -C "$3"
}

# 先把新版放在同一個磁碟的 stage/，磁碟滿會在這裡就停下；之後只剩改名
prepare_files() {
    local cat p rest
    make_run_dir
    LC_ALL=C awk -F'\t' '$1 != "delete" { print $2 }' "$GD_TMP/todo" >"$GD_TMP/to-write"
    LC_ALL=C awk -F'\t' '$1 == "conflict" { print $2 }' "$GD_TMP/plan.tsv" >"$GD_TMP/conflicts"
    LC_ALL=C awk -F'\t' '$1 != "add" { print $2 }' "$GD_TMP/todo" >"$GD_TMP/to-back-up"
    [ "$WRITE_LOCK$HAS_LOCK" != 11 ] || echo "$LOCK" >>"$GD_TMP/to-back-up"
    copy_files "$GD_TMP/to-write" "$GD_SRC" "$RUN/stage"
    copy_files "$GD_TMP/conflicts" "$GD_SRC" "$RUN/new"
    prepare_extras
    copy_files "$GD_TMP/to-back-up" . "$RUN/old"
    while IFS="$TAB" read -r cat p rest; do
        if [ "$cat" = update ] && [ -x "$p" ] && [ ! -x "$RUN/stage/$p" ]; then printf '%s\n' "$RUN/stage/$p"; fi
    done <"$GD_TMP/todo" >"$GD_TMP/to-chmod"
    in_batches "$GD_TMP/to-chmod" chmod +x
}

# 累積一批再一起搬或刪，不逐檔開程式。NEW 是要新增的，OLD 與 WANT 是要更新或刪除的檔與它預覽時的內容編號
NEW=(); OLD=(); WANT=()
queue() {  # $1=種類，$2=路徑，$3=預覽時的內容編號
    if ! untouched "$1" "$2"; then printf '%s\n' "$2" >>"$GD_TMP/skipped"
    elif [ "$1" = add ]; then NEW+=("$2")
    else OLD+=("$2"); WANT+=("$3"); fi
}

batch_full() { [ $((${#NEW[@]} + ${#OLD[@]})) -ge 100 ]; }

# 動手前一刻再比一次內容，剛存檔的不動。算不出編號的也當成不同
apply_batch() {  # $1=搬進哪個資料夾，空的表示刪除
    local p now i=0 files=()
    for p in ${NEW[@]+"${NEW[@]}"}; do files+=("$RUN/stage/$p"); done
    if [ ${#OLD[@]} -gt 0 ]; then
        while [ $i -lt ${#OLD[@]} ]; do
            p="${OLD[$i]}"; now=""
            IFS= read -r now <&3 || true
            if [ "$now" != "${WANT[$i]}" ]; then printf '%s\n' "$p" >>"$GD_TMP/skipped"
            elif [ -n "$1" ]; then files+=("$RUN/stage/$p")
            else files+=("$p"); fi
            i=$((i + 1))
        done 3< <(printf '%s\n' "${OLD[@]}" | project_git hash-object --no-filters --stdin-paths)
    fi
    NEW=(); OLD=(); WANT=()
    if [ ${#files[@]} -eq 0 ]; then return 0; fi
    if [ -n "$1" ]; then mv -f "${files[@]}" "$1/"; else rm -f -- "${files[@]}"; fi
}

# 改名不會留下寫一半的檔
write_files() {
    local dir last="" cat p want
    LC_ALL=C awk -F'\t' '$1 != "delete" { d = $2; if (!sub(/\/[^\/]*$/, "", d)) d = "."; print d "\t" $1 "\t" $2 "\t" $3 }' "$GD_TMP/todo" \
        | LC_ALL=C sort >"$GD_TMP/by-dir"
    LC_ALL=C cut -f1 "$GD_TMP/by-dir" | LC_ALL=C uniq | while IFS= read -r dir; do
        if [ ! -e "$dir" ] && safe_dir "$dir"; then printf '%s\n' "$dir"; fi
    done >"$GD_TMP/new-dirs"
    in_batches "$GD_TMP/new-dirs" mkdir -p
    while IFS="$TAB" read -r dir cat p want; do
        if [ "$dir" != "$last" ] || batch_full; then apply_batch "$last"; last="$dir"; fi
        queue "$cat" "$p" "$want"
    done <"$GD_TMP/by-dir"
    apply_batch "$last"
}

remove_empty_dirs() {
    local p dirs=()
    for p in "$@"; do if safe_dir "$p"; then dirs+=("$p"); fi; done
    # rmdir 只刪得掉空的
    [ ${#dirs[@]} -eq 0 ] || rmdir "${dirs[@]}" 2>/dev/null || true
}

delete_files() {
    local cat p want
    LC_ALL=C awk -F'\t' '$1 == "delete" { print $2 }' "$GD_TMP/todo" >"$GD_TMP/to-delete"
    while IFS="$TAB" read -r cat p want; do
        [ "$cat" = delete ] || continue
        if batch_full; then apply_batch ""; fi
        queue "$cat" "$p" "$want"
    done <"$GD_TMP/todo"
    apply_batch ""
    # shellcheck disable=SC2016
    scope_awk '
        {
            for (d = $0; sub(/\/[^\/]*$/, "", d); )
                for (i = 1; i <= n_rules; i++)
                    if (r_kind[i] != "file" && index(d "/", r_path[i] "/") == 1 && !seen[d]++) print d
        }
    ' src=delete "$GD_TMP/to-delete" | LC_ALL=C sort -r >"$GD_TMP/maybe-empty"
    in_batches "$GD_TMP/maybe-empty" remove_empty_dirs
}

write_lock() {
    build_lock
    [ "$WRITE_LOCK" = 1 ] && lock_writable || return 0
    if [ "$HAS_LOCK" = 1 ] && cmp -s "$GD_TMP/lock-raw" "$GD_TMP/lock-next"; then return 0; fi
    mkdir -p .claude
    rm -f "$LOCK.tmp"
    # noclobber：不會跟著符號連結寫出去
    # bash 3.2 不會因為 ( ) 失敗就停下
    (set -C; cat "$GD_TMP/lock-next" >"$LOCK.tmp") || die "寫入版本紀錄失敗：$GD_DEST/$LOCK"
    mv -f "$LOCK.tmp" "$LOCK"
}

# 沒動到的檔留在備份裡，照說明還原時會蓋掉使用者剛改的內容
drop_skipped_backups() {
    [ -n "$RUN" ] || return 0
    LC_ALL=C cat "$GD_TMP/skipped" "$EXTRAS/skipped" \
        | LC_ALL=C awk -v dir="$RUN/old/" '{ print dir $0 }' >"$GD_TMP/not-backed-up"
    in_batches "$GD_TMP/not-backed-up" rm -f --
}

print_restore() {
    local run dest
    dest="$(quote "$GD_DEST/")"
    if [ -n "$RUN" ] && [ -d "$RUN/old" ]; then echo "還原：cp -R $(quote "$GD_DEST/$RUN/old/.") $dest"
    elif [ -s "$GD_TMP/unfinished-runs" ]; then echo "還原：這次沒有改到原有的檔"
    else echo "還原：原有的檔都沒有改到，不需要還原"; return; fi
    if [ -s "$GD_TMP/unfinished-runs" ]; then
        echo "      上次寫到一半中斷過。要回到更早的內容，再依序執行："
        while IFS= read -r run; do
            echo "      cp -R $(quote "$GD_DEST/$BACKUPS/$run/old/.") $dest"
        done <"$GD_TMP/unfinished-runs"
    fi
    [ "$HAS_LOCK" = 1 ] || [ ! -e "$LOCK" ] || echo "      再刪掉這次才建立的 $GD_DEST/$LOCK"
    if cat "$GD_TMP/todo" "$EXTRAS/done" | grep "^add$TAB" >/dev/null; then echo "      這次新增的檔不會因此移除"; fi
    print_renamed
}

print_partial() {
    local written=0 deleted=0 to_write=0 to_delete=0 cat p
    if [ -n "$RUN" ]; then
        while IFS= read -r p; do
            to_write=$((to_write + 1)); [ -e "$RUN/stage/$p" ] || written=$((written + 1))
        done <"$GD_TMP/to-write"
        while IFS="$TAB" read -r cat p _; do
            [ "$cat" = delete ] || continue
            to_delete=$((to_delete + 1)); [ -e "$p" ] || deleted=$((deleted + 1))
        done <"$GD_TMP/todo"
    fi
    echo "❌ 沒有做完：已寫入 ${written}／$to_write 個檔、已刪除 ${deleted}／$to_delete 個檔，版本紀錄還沒更新"
    echo "   排除問題後再跑一次同樣的指令，會接著做完"
    [ -z "$RUN" ] || print_restore
}

PHASE=preview; RUN=""; MADE_BACKUPS=0; MADE_DEST=0
finish() {
    local rc=$?
    set +e
    if [ "$rc" != 0 ] && [ "$PHASE" = prepare ]; then echo "❌ 還沒開始寫入，專案沒有任何變更" >&2; fi
    if [ "$rc" != 0 ] && [ "$PHASE" = write ]; then drop_skipped_backups; print_partial >&2; fi
    if [ -n "$RUN" ]; then
        if [ "$PHASE" = prepare ]; then rm -rf "$RUN"; else rm -rf "$RUN/stage"; rmdir "$RUN" 2>/dev/null; fi
    fi
    if [ "$MADE_BACKUPS" = 1 ] && [ "$(ls -A "$BACKUPS")" = .gitignore ]; then
        rm -f "$BACKUPS/.gitignore"; rmdir "$BACKUPS"
    fi
    if [ "$rc" != 0 ] && [ "$PHASE$MADE_DEST" = prepare1 ]; then cd / && rmdir "$GD_DEST" 2>/dev/null; fi
    exit "$rc"
}

apply_plan() {
    PHASE=prepare
    if [ ! -d "$GD_DEST" ]; then mkdir -p "$GD_DEST"; MADE_DEST=1; fi
    cd "$GD_DEST"
    if [ "$HAS_LOCK" = 1 ]; then
        LC_ALL=C tr -d '\r' <"$LOCK" | cmp -s - "$GD_TMP/lock-raw"
    else
        [ ! -e "$LOCK" ]
    fi || die "版本紀錄在預覽之後變了，請再跑一次"
    if [ "$CHANGES" -gt 0 ]; then
        # shellcheck disable=SC2016
        LC_ALL=C awk -F'\t' '
            src == "hashes" { raw[$1] = $2; next }
            $1 == "add" || $1 == "update" || $1 == "delete" { print $1 "\t" $2 "\t" ($1 == "add" ? "-" : raw[$2]) }
        ' src=hashes "$GD_TMP/hashes" src=plan "$GD_TMP/plan.tsv" >"$GD_TMP/todo"
        recheck
        check_writable
        prepare_files
        recheck
        if [ "$TAKE" = 0 ]; then echo "$GD_COMMIT ${RUN##*/}" >>"$UNFINISHED"; fi
        PHASE=write
        write_files
        delete_files
        write_extras
        cat "$EXTRAS/skipped" >>"$GD_TMP/skipped"
    fi
    PHASE=write
    write_lock
    clear_unfinished
    drop_skipped_backups
    PHASE=done
}

print_result() {
    # shellcheck disable=SC2016
    LC_ALL=C awk -F'\t' -v new="$GD_DEST/$RUN/new/" -v mine="$GD_DEST/" '
        $1 == "conflict" && ($2 == ".claude/settings.json" || $2 ~ /^\.claude\/hooks\//) {
            if (!n++) print "⚠️  新的 hook 可能沒有生效：這些檔兩邊都改過，保留了你的版本，請自己比對"
            print "  你的：" mine $2; print "  新版：" new $2
        }
    ' "$GD_TMP/plan.tsv"
    # shellcheck disable=SC2016
    LC_ALL=C awk -F'\t' '
        src == "skipped" { skipped[$0]; next }
        !($2 in skipped) { n[$1]++ }
        END { print "✅ 完成：新增 " n["add"] + 0 "、更新 " n["update"] + 0 "、刪除 " n["delete"] + 0 (n["rename"] ? "、改名 " n["rename"] : "") " 個檔" }
    ' src=skipped "$GD_TMP/skipped" src=plan "$GD_TMP/plan.tsv" src=extras "$EXTRAS/done"
    if [ -s "$GD_TMP/skipped" ]; then
        echo "⚠️  預覽之後又變動過，這次沒有動："
        LC_ALL=C sort -u "$GD_TMP/skipped" | LC_ALL=C sed 's/^/  /'
    fi
    [ -n "$RUN" ] || [ -s "$GD_TMP/unfinished-runs" ] || return 0
    if [ -n "$RUN" ] && [ -d "$RUN/new" ]; then
        echo "兩邊都改的 $(count_plan conflict) 個檔保留你的，新版在 $GD_DEST/$RUN/new/"
        echo "  要改用模板版：gd $(quote "$GD_DEST") --take <檔案>"
    fi
    print_restore
    echo "接下來：重開 Claude Code session 才會用到新版，再到專案執行 /task-status"
}

# 從自己旁邊載入，兩支才會是同一個版本
. "${BASH_SOURCE[0]%/*}/gd-extras.sh"

scope_rules >"$GD_TMP/rules"
read_template
read_lock
read_unfinished
scan_project >"$GD_TMP/scan"
: >"$GD_TMP/history"
if need_history; then read_history; fi
hash_project
classify
if [ "$TAKE" = 1 ]; then select_take; fi
plan_extras
print_preview
print_extras
warn_lock
: >"$GD_TMP/skipped"; : >"$GD_TMP/todo"
build_lock
plan_lock
CHANGES=$(($(count_plan "add update delete conflict") + $(count_extras)))
if [ "$CHANGES$LOCK_OUTDATED" = 01 ]; then echo "只需要更新版本紀錄 $LOCK"; fi

if [ "$GD_DRY_RUN" = 1 ]; then
    echo "只有預覽，沒有寫入任何檔"
    exit 0
fi
if [ "$CHANGES$LOCK_OUTDATED" = 00 ]; then
    clear_unfinished
    echo "✅ 已是最新"
    exit 0
fi
confirm
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
apply_plan
print_result
