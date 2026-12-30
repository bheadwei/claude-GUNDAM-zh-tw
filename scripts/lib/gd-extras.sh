# shellcheck shell=bash
# gd-extras.sh — 根目錄的補充：.gitignore 補行、.vscode/settings.json、docs/ 舊檔名改名
#
# 由 gd-engine.sh 載入，共用它的變數與 safe_dir、untouched 等函式。
# 預覽時就把改完的內容放在 $EXTRAS/new/，原本的內容放在 $EXTRAS/old/；寫入前比對，不一樣就不動。

. "${BASH_SOURCE[0]%/*}/vscode-live-server.sh"

EXTRAS="$GD_TMP/extras"
SETTINGS=.vscode/settings.json
DOC_RENAMES="docs/12_frontend_architecture.md docs/frontend-architecture.md
docs/17_frontend_information_architecture.md docs/frontend-information-architecture.md"

# 模板 .gitignore 裡只跟模板 repo 自己有關的行
# shellcheck disable=SC2016
AWK_TEMPLATE_ONLY='function template_only(line) { return line ~ /^(\.claude\/tests\/|pic\/$|workshop\/$)/ }'

# 一段的規則全被拿掉時，連同它的說明一起拿掉
project_ignore() {
    LC_ALL=C awk "$AWK_TEMPLATE_ONLY"'
        BEGIN { RS = "" }
        {
            n = split($0, line, "\n"); text = ""; dropped = rules = 0
            for (i = 1; i <= n; i++) {
                if (template_only(line[i])) { dropped++; continue }
                if (line[i] !~ /^#/) rules++
                text = text line[i] "\n"
            }
            if (dropped && !rules) next
            printf "%s%s", (printed++ ? "\n" : ""), text
        }
    ' "$GD_SRC/.gitignore"
}

note() { printf '%s\n' "$1" >>"$EXTRAS/notes"; }

# 每行：add／update／rename、路徑、改名後的路徑
plan_row() { printf '%s\t%s\t%s\n' "$1" "$2" "${3:--}" >>"$EXTRAS/todo"; }

editable() {
    local dir
    parent_of "$1"; dir="$PARENT"
    if safe_dir "$dir" && [ ! -L "$1" ]; then
        while [ ! -e "$dir" ]; do parent_of "$dir"; dir="$PARENT"; done
        if [ -w "$dir" ] && [ -x "$dir" ]; then
            [ -e "$1" ] || return 0
            if [ -f "$1" ] && [ -r "$1" ] && [ -w "$1" ]; then return 0; fi
        fi
    fi
    return 1
}

can_edit() {
    editable "$1" || { note "$1 是符號連結或不能讀寫，沒有處理"; return 1; }
}

keep_original() {
    parent_of "$1"
    mkdir -p "$EXTRAS/old/$PARENT" "$EXTRAS/new/$PARENT"
    cat "$1" >"$EXTRAS/old/$1"
}

has_cr() { [ -n "$(LC_ALL=C tr -cd '\r' <"$1" | head -c 1)" ]; }

# 每個要忽略的樣式各配一個會被它忽略的路徑，問 git 專案現在的 .gitignore 怎麼處理這個路徑。
# 輸出「missing 樣式」（沒有任何規則管到）或「kept 樣式」（專案用 ! 留進版控）
judge_ignore() {
    local repo="$EXTRAS/repo" dir rc=0
    git init --quiet --template= "$repo"
    cat .gitignore >"$repo/.gitignore"
    # shellcheck disable=SC2016
    LC_ALL=C awk "$AWK_TEMPLATE_ONLY"'
        BEGIN { print ".mcp.json\t.mcp.json" }
        { sub(/[ \t\r]+$/, "") }
        (/^\.claude\// || $0 == ".claude-backups/") && !template_only($0) && !seen[$0]++ {
            sample = $0; gsub(/\*/, "x", sample)
            if (sub(/\/$/, "", sample)) print $0 "\t" sample "/x"
            print $0 "\t" sample
        }
    ' "$GD_SRC/.gitignore" >"$EXTRAS/samples"
    # 樣式以 / 結尾時只對資料夾成立，所以資料夾要真的存在
    LC_ALL=C sed -n 's|/x$||p' "$EXTRAS/samples" | LC_ALL=C cut -f2 | while IFS= read -r dir; do
        mkdir -p "$repo/$dir"
    done
    # 只看專案自己的規則，不看這台電腦的全域設定
    LC_ALL=C cut -f2 "$EXTRAS/samples" \
        | git -C "$repo" -c core.excludesFile=.none check-ignore --no-index -v -n --stdin >"$EXTRAS/matches" || rc=$?
    [ "$rc" -le 1 ] || die "判斷 .gitignore 失敗"
    paste "$EXTRAS/samples" "$EXTRAS/matches" >"$EXTRAS/judged"
    # shellcheck disable=SC2016
    LC_ALL=C awk -F'\t' '
        src == "project" { sub(/[ \t\r]+$/, ""); if (sub(/^!\/?/, "")) negated[$0]; next }
        !($1 in state) { order[++n] = $1; state[$1] = "missing" }
        $3 !~ /^::/ {
            rule = $3; sub(/^[^:]*:[0-9]+:/, "", rule)
            if (rule !~ /^!/) state[$1] = "ignored"
            else if (state[$1] != "ignored") state[$1] = "kept"
        }
        END {
            for (i = 1; i <= n; i++) {
                p = order[i]; prefix = p; covers_many = sub(/\*.*/, "", prefix) || p ~ /\/$/
                if (state[p] == "missing") for (k in negated)
                    if (covers_many ? index(k, prefix) == 1 : (k == p || k == p "/")) state[p] = "kept"
                if (state[p] != "ignored") print state[p] "\t" p
            }
        }
    ' src=project .gitignore src=judged "$EXTRAS/judged"
}

plan_gitignore() {
    local f=.gitignore new="$EXTRAS/new/.gitignore" nl=$'\n' kept line
    # 不存在時由 engine 新增；不是一般檔案時 engine 已列在「不動」
    [ -f "$GD_SRC/$f" ] && [ -f "$f" ] && [ ! -L "$f" ] || return 0
    can_edit "$f" || return 0
    if [ "$(LC_ALL=C tr -cd '\000' <"$f" | wc -c)" -gt 0 ]; then
        note "$f 是 UTF-16 編碼，git 讀不懂，沒有補上模板的規則。請另存成 UTF-8 再跑一次"
        return 0
    fi
    judge_ignore >"$EXTRAS/ignore-state"
    if grep -qxF "missing$TAB.mcp.json" "$EXTRAS/ignore-state"; then
        note "$f 沒有忽略 .mcp.json，裡面如果有金鑰會進版控。要忽略請自己加上這一行"
    fi
    kept="$(LC_ALL=C awk -F'\t' '$1 == "kept" && $2 != ".mcp.json" { printf "%s%s", (n++ ? "、" : ""), $2 }' "$EXTRAS/ignore-state")"
    [ -z "$kept" ] || note "你的 $f 用 ! 把這些留進版控，沒有補上忽略：$kept"
    LC_ALL=C awk -F'\t' '$1 == "missing" && $2 != ".mcp.json" { print $2 }' "$EXTRAS/ignore-state" >"$EXTRAS/ignore-lines"
    [ -s "$EXTRAS/ignore-lines" ] || return 0
    keep_original "$f"
    if has_cr "$f"; then nl=$'\r\n'; fi
    {
        cat "$f"
        if [ -s "$f" ]; then
            [ -z "$(tail -c 1 "$f")" ] || printf %s "$nl"
            printf %s "$nl"
        fi
        printf '%s%s' "# Claude 模板執行時產生的檔與個人設定（gd 補上）" "$nl"
        while IFS= read -r line; do printf '%s%s' "$line" "$nl"; done <"$EXTRAS/ignore-lines"
    } >"$new"
    plan_row update "$f"
}

# ensure_live_server_ignore 會直接改檔，所以讓它改暫存的那份，再看結果
plan_vscode() {
    local kind=add root="$EXTRAS/live" said
    can_edit "$SETTINGS" || return 0
    mkdir -p "$root/.vscode"
    if [ -e "$SETTINGS" ]; then
        kind=update
        # 有註解的檔手動加好之後，ensure_live_server_ignore 還是會要求手動加
        ! grep -qF "$LIVE_SERVER_GLOB" "$SETTINGS" || return 0
        keep_original "$SETTINGS"
        # 換行先統一成 LF：macOS 的 sed 不認得它補 CR 用的 \r
        LC_ALL=C tr -d '\r' <"$SETTINGS" >"$root/$SETTINGS"
        cat "$root/$SETTINGS" >"$EXTRAS/settings-before"
    fi
    said="$(ensure_live_server_ignore "$root")"
    if [ ! -e "$root/$SETTINGS" ] || { [ $kind = update ] && cmp -s "$root/$SETTINGS" "$EXTRAS/settings-before"; }; then
        note "${said#*⚠ }"
        return 0
    fi
    mkdir -p "$EXTRAS/new/.vscode"
    if [ $kind = update ] && has_cr "$SETTINGS"; then
        LC_ALL=C tr -d '\r' <"$root/$SETTINGS" | LC_ALL=C awk '{ printf "%s\r\n", $0 }'
    else
        LC_ALL=C tr -d '\r' <"$root/$SETTINGS"
    fi >"$EXTRAS/new/$SETTINGS"
    plan_row $kind "$SETTINGS"
}

# 只換完整的檔名：112_x.md、x.md.bak 這類不算。前面有路徑時，要真的指到 docs/ 的那個檔才換
replace_doc_names() {
    local ends_with_newline=1 up
    [ -z "$(tail -c 1 "$1")" ] || ends_with_newline=0
    # 從這個檔回到 docs/ 要幾層 ../
    up="$(printf '%s\n' "$1" | LC_ALL=C sed 's|^docs/||; s|[^/]*$||; s|[^/]*/|../|g')"
    # BINMODE=3：Git Bash 的 gawk 預設讀檔就吃掉 CRLF 的 CR
    # shellcheck disable=SC2016
    LC_ALL=C awk -v BINMODE=3 -v last="$ends_with_newline" -v up="$up" '
        function points_to_docs(before,   path) {
            match(before, /[]0-9A-Za-z_.~%\/\\:?&=#@+-]*$/)
            path = substr(before, RSTART)
            if (path !~ /[\/\\]/) return path !~ /[0-9A-Za-z_.-]$/
            if (path ~ /:\/\//) return 0
            sub(/^.*[]:=]/, "", path)
            while (sub(/^\.\//, "", path)) continue
            return path == up || path == "docs/" || path == "/docs/" || path == "../" up "docs/"
        }
        function replace(text, from, to,   out, at, after) {
            out = ""
            while (at = index(text, from)) {
                after = substr(text, at + length(from), 2)
                out = out substr(text, 1, at - 1)
                out = out ((after !~ /^([0-9A-Za-z_-]|\.[0-9A-Za-z])/ && points_to_docs(out)) ? to : from)
                text = substr(text, at + length(from))
            }
            return out text
        }
        src == "renames" { n++; from[n] = $1; to[n] = $2; sub(/.*\//, "", from[n]); sub(/.*\//, "", to[n]); next }
        {
            for (i = 1; i <= n; i++) $0 = replace($0, from[i], to[i])
            printf "%s%s", (FNR > 1 ? "\n" : ""), $0
        }
        END { if (last) printf "\n" }
    ' src=renames "$EXTRAS/renames" src=doc "$1"
}

# 只要有一份檔的連結改不了，就整組不做，免得檔名改了、連結沒改
plan_docs() {
    local old new p names=()
    : >"$EXTRAS/renames"; : >"$EXTRAS/doc-updates"
    while read -r old new; do
        if [ ! -e "$old" ] && [ ! -L "$old" ]; then continue; fi
        can_edit "$old" || continue
        if [ -e "$new" ] || [ -L "$new" ]; then
            note "$old 與 $new 都在，沒有改名。請自己合併後刪掉舊檔"
            continue
        fi
        printf '%s %s\n' "$old" "$new" >>"$EXTRAS/renames"
        names+=(-e "${old##*/}")
    done <<<"$DOC_RENAMES"
    [ ${#names[@]} -gt 0 ] || return 0
    # grep 沒找到時會讓 find 以非 0 結束
    find docs \( -name $'*\n*' -o -name $'*\r*' -o -name $'*\t*' \) -prune \
        -o -type f -name '*.md' -exec grep -lF "${names[@]}" {} + >"$EXTRAS/linked" 2>"$EXTRAS/link-errors" || true
    if [ -s "$EXTRAS/link-errors" ]; then
        note "docs/ 舊檔名沒有改名，因為有檔讀不到，不知道裡面有沒有舊連結：$(head -n 1 "$EXTRAS/link-errors")"
        return 0
    fi
    LC_ALL=C sort "$EXTRAS/linked" >"$EXTRAS/linked-sorted"
    while IFS= read -r p; do
        replace_doc_names "$p" >"$EXTRAS/doc-new"
        ! cmp -s "$p" "$EXTRAS/doc-new" || continue
        # tar -T 會把反斜線當成跳脫字元，備份時找不到檔
        if [ "$p" != "${p#*\\}" ] || ! editable "$p"; then
            note "docs/ 舊檔名沒有改名，因為 $p 有舊連結但沒辦法改（不能寫入，或檔名有反斜線）"
            return 0
        fi
        keep_original "$p"
        cat "$EXTRAS/doc-new" >"$EXTRAS/new/$p"
        printf '%s\n' "$p" >>"$EXTRAS/doc-updates"
    done <"$EXTRAS/linked-sorted"
    while IFS= read -r p; do plan_row update "$p"; done <"$EXTRAS/doc-updates"
    while read -r old new; do
        keep_original "$old"
        plan_row rename "$old" "$new"
    done <"$EXTRAS/renames"
}

plan_extras() {
    mkdir -p "$EXTRAS/old" "$EXTRAS/new" "$EXTRAS/nothing"
    : >"$EXTRAS/todo"; : >"$EXTRAS/notes"; : >"$EXTRAS/skipped"; : >"$EXTRAS/done"
    [ "$TAKE" = 0 ] || return 0
    if [ -d "$GD_DEST" ]; then cd "$GD_DEST"; else cd "$EXTRAS/nothing"; fi
    plan_gitignore
    plan_vscode
    plan_docs
}

print_extras() {
    local kind p new count line
    if [ -s "$EXTRAS/todo" ]; then
        echo "專案根目錄的補充（$(grep -c '' "$EXTRAS/todo") 項）"
        while IFS="$TAB" read -r kind p new; do
            case "$kind $p" in
                rename*) echo "  $p → ${new}（改名）" ;;
                *" .gitignore")
                    count="$(grep -c '' "$EXTRAS/ignore-lines")"
                    if [ "$count" -gt 20 ] && [ "$GD_DRY_RUN" = 0 ]; then
                        echo "  ${p}：在檔尾補 $count 行，原有內容不動（--dry-run 會全部列出）"
                    else
                        echo "  ${p}：在檔尾補 $count 行，原有內容不動"
                        LC_ALL=C sed 's/^/    /' "$EXTRAS/ignore-lines"
                    fi ;;
                "add $SETTINGS") echo "  ${p}：新增，讓 Live Server 忽略專案地圖資料夾" ;;
                *" $SETTINGS") echo "  ${p}：加上 Live Server 忽略專案地圖資料夾的設定" ;;
                *) echo "  ${p}：連結換成新檔名" ;;
            esac
        done <"$EXTRAS/todo"
    fi
    while IFS= read -r line; do warn "$line"; done <"$EXTRAS/notes"
}

# 以下都在專案根目錄執行，只用相對路徑

still_same() {  # $1=種類，$2=路徑，$3=改名後的路徑
    untouched "$1" "$2" || return 1
    [ "$1" = add ] || cmp -s "$2" "$EXTRAS/old/$2" || return 1
    [ "$1" != rename ] || { [ ! -e "$3" ] && [ ! -L "$3" ]; }
}

# 預覽之後變動過的移出 todo。docs/ 只要有一個檔變動就整組不做，免得檔名改了、連結沒改
recheck_extras() {
    local kind p new docs_same=1
    while IFS="$TAB" read -r kind p new; do
        case "$p" in docs/*) still_same "$kind" "$p" "$new" || docs_same=0 ;; esac
    done <"$EXTRAS/todo"
    while IFS="$TAB" read -r kind p new; do
        case "$p" in
            docs/*) [ $docs_same = 1 ] ;;
            *) still_same "$kind" "$p" "$new" ;;
        esac && printf '%s\t%s\t%s\n' "$kind" "$p" "$new" || printf '%s\n' "$p" >>"$EXTRAS/skipped"
    done <"$EXTRAS/todo" >"$EXTRAS/todo-same"
    cat "$EXTRAS/todo-same" >"$EXTRAS/todo"
}

# 要備份的檔加進 to-back-up，要寫的內容放進 stage/
prepare_extras() {
    local kind p
    if grep -qxF .gitignore "$GD_TMP/to-write"; then project_ignore >"$RUN/stage/.gitignore"; fi
    recheck_extras
    LC_ALL=C awk -F'\t' '$1 != "add" { print $2 }' "$EXTRAS/todo" | LC_ALL=C sort -u >>"$GD_TMP/to-back-up"
    LC_ALL=C awk -F'\t' '$1 == "update" { print $2 }' "$EXTRAS/todo" >"$EXTRAS/to-update"
    # 先複製原檔再換內容，權限才會跟原本一樣
    copy_files "$EXTRAS/to-update" . "$RUN/stage"
    while IFS="$TAB" read -r kind p _; do
        [ "$kind" != rename ] || continue
        parent_of "$p"
        mkdir -p "$RUN/stage/$PARENT"
        cat "$EXTRAS/new/$p" >"$RUN/stage/$p"
        printf '%s\n' "$p" >>"$GD_TMP/to-write"
    done <"$EXTRAS/todo"
}

# 有進 git 就用 git mv，暫存區才會是改名；失敗（例如 index.lock）就用一般改名
rename_doc() {
    if [ -n "$(git ls-files -- "$1" 2>/dev/null)" ]; then git mv "$1" "$2" >/dev/null 2>&1 || true; fi
    if [ -e "$1" ] && [ ! -e "$2" ]; then mv "$1" "$2" || true; fi
    [ ! -e "$1" ] && [ -e "$2" ]
}

# 連結先換、最後才改名：中斷後重跑時舊檔名還在，才會接著做完
write_extras() {
    local kind p new docs_done=1
    recheck_extras
    while IFS="$TAB" read -r kind p new; do
        if [ "$kind" = rename ]; then
            if [ $docs_done = 1 ] && rename_doc "$p" "$new"; then mark_done rename "$new"
            else warn "$p 沒有改名成功，請再跑一次"; fi
        elif still_same "$kind" "$p" "$new"; then
            parent_of "$p"
            mkdir -p "$PARENT"
            mv -f "$RUN/stage/$p" "$p"
            mark_done "$kind" "$p"
        else
            printf '%s\n' "$p" >>"$EXTRAS/skipped"
            case "$p" in docs/*) docs_done=0 ;; esac
        fi
    done <"$EXTRAS/todo"
}

mark_done() { printf '%s\t%s\n' "$1" "$2" >>"$EXTRAS/done"; }

# 這次改名的，加上之前中斷的那幾次已經改名的
print_renamed() {
    local run old new p
    {
        LC_ALL=C awk -F'\t' '$1 == "rename" { print $2 }' "$EXTRAS/done"
        while IFS= read -r run; do
            while read -r old new; do
                if [ -e "$BACKUPS/$run/old/$old" ] && [ ! -e "$old" ] && [ -e "$new" ]; then printf '%s\n' "$new"; fi
            done <<<"$DOC_RENAMES"
        done <"$GD_TMP/unfinished-runs"
    } | LC_ALL=C sort -u | while IFS= read -r p; do
        echo "      改過名的檔還原後新舊檔名都會在，請自己刪掉 $GD_DEST/$p"
    done
}
