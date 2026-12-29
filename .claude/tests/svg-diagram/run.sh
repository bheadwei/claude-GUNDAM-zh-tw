#!/bin/bash
# svg_diagram.py 與 svg-diagram.sh 的測試：bash .claude/tests/svg-diagram/run.sh
# 每個案例是獨立的程序，分批平行跑（Windows 開程序慢，循序要一分鐘以上）
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SKILL="$ROOT/.claude/skills/doc-diagrams"
FIX="$ROOT/.claude/tests/svg-diagram/fixtures"
WRAP="$SKILL/scripts/svg-diagram.sh"
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
JOBS=6 N=0
# 找直譯器只在前兩個案例驗；其餘案例先找好一次，省掉每次重找
PY=$(for c in python3 python; do "$c" -c 'import sys;print(sys.executable)' 2>/dev/null && break; done)
PY=${PY%$'\r'}
NAMES=() WANTS=() FIELDS=()

# run_case <名稱> <期望輸出（多行用 ; 隔開）> <每行比對前幾欄，0＝整行> <期望 exit code> <指令…>
run_case() {
    local id=$N
    NAMES[id]=$1 WANTS[id]="$2 (exit $4)" FIELDS[id]=$3
    shift 4
    { "$@" > "$TMP/$id.out" 2>&1; echo $? > "$TMP/$id.rc"; } &
    N=$((N + 1))
    [ $((N % JOBS)) -ne 0 ] || wait
}

# lint_is <樣本> <期望的「代碼 id」> [比對前幾欄]
lint_is() {
    local rc=1
    [ "$2" = "OK 0" ] && rc=0
    run_case "$1" "$2" "${3:-2}" "$rc" env ${PY:+"SVG_DIAGRAM_PYTHON=$PY"} bash "$WRAP" lint "$FIX/$1.svg"
}

# 一個 stamp 過的小專案，漂移案例各自複製一份再改
MD=docs/architecture.md
SVG=docs/diagrams/architecture-containers.svg
make_project() {
    mkdir -p "$TMP/base/docs/diagrams"
    cp "$FIX/ok-text-fits.svg" "$TMP/base/$SVG"
    printf '%s\n' '# 架構' '' '## 容器圖' '' '![容器圖](diagrams/architecture-containers.svg)' '' '<details>' '' \
        '```mermaid' 'graph TD' '    a -->|請款| b' '```' '' '</details>' '' '## 其他' > "$TMP/base/docs/architecture.md"
    (cd "$TMP/base" && in_project stamp docs/architecture.md "$SVG")
}

in_project() { env ${PY:+"SVG_DIAGRAM_PYTHON=$PY"} bash "$WRAP" "$@"; }

# in_copy <改動指令（在專案根目錄執行）> <svg-diagram.sh 的參數…>
in_copy() {
    local dir change=$1
    shift
    dir=$(mktemp -d "$TMP/p-XXXXXX") && cp -r "$TMP/base/docs" "$dir" && cd "$dir" || return 99
    eval "$change" && in_project "$@"
}

# stamp 兩次後印：SVG 裡的 hash 註解行數、它是否緊接在 <svg> 開標籤的下一行、lint 結果
stamp_twice() {
    in_copy : stamp docs/architecture.md "$SVG" || return
    grep -cE '^ *<!-- mermaid-sha256: [0-9a-f]{16} -->$' "$SVG"
    sed -n 2p "$SVG" | grep -c 'mermaid-sha256'
    in_project lint "$SVG"
}

link_syntax() {
    local out rc
    out=$(in_copy "cp $FIX/link-syntax.md docs/architecture.md" drift); rc=$?
    printf '%s\n' "$out" | sed 's/ ← .*//'
    return "$rc"
}

stamp_after_change() {
    in_copy "sed -i 's/請款/退款/' $MD" stamp "$MD" "$SVG" && in_project drift
}

# 根元素前的註解含 <svg>、CRLF 換行：蓋章後仍是合法 XML，而且沒有混進 LF
stamp_odd_svg() {
    in_copy "sed -i -e /mermaid-sha256/d -e '1i <!-- 手寫 <svg> 版 -->' $SVG; sed -i 's/\$/\r/' $SVG" stamp "$MD" "$SVG" || return
    in_project lint "$SVG"
    [ "$(tr -cd '\r' < "$SVG" | wc -c)" -eq "$(wc -l < "$SVG")" ] && echo "換行一致"
}

report() {
    local id rc got line words fail=0
    wait
    for ((id = 0; id < N; id++)); do
        got=""
        while IFS= read -r line; do
            if [ "${FIELDS[id]}" -gt 0 ]; then
                read -ra words <<< "$line"
                line="${words[*]:0:${FIELDS[id]}}"
            fi
            got+="${got:+;}$line"
        done < "$TMP/$id.out"
        read -r rc < "$TMP/$id.rc"
        got="$got (exit $rc)"
        [ "$got" = "${WANTS[id]}" ] && continue
        fail=$((fail + 1))
        printf '✗ %s\n  期望：%s\n  實際：%s\n' "${NAMES[id]}" "${WANTS[id]}" "$got"
    done
    printf '通過 %d，失敗 %d\n' "$((N - fail))" "$fail"
    [ "$fail" -eq 0 ]
}

run_case "example.svg 合格" "OK 0 個問題" 0 0 bash "$WRAP" lint "$SKILL/example.svg"
run_case "找不到 Python" "找不到 Python 3.7 以上，改用 rules.md 的人工檢查清單" 0 3 \
    env SVG_DIAGRAM_PYTHON=/nonexistent bash "$WRAP" lint "$SKILL/example.svg"
run_case "檔案不存在" "讀不到" 1 2 bash "$WRAP" lint "$FIX/nope.svg"
run_case "沒給檔案" "用法：svg-diagram.sh" 1 2 bash "$WRAP" lint
run_case "多個檔只要一個有問題就 exit 1" "E-GRID a" 2 1 bash "$WRAP" lint "$SKILL/example.svg" "$FIX/bad-grid.svg"

lint_is ok-text-fits "OK 0"
lint_is ok-edge-touches-frame "OK 0"
lint_is bad-script "E-FORBIDDEN" 1
lint_is bad-style "E-FORBIDDEN" 1
lint_is bad-foreign-object "E-FORBIDDEN" 1
lint_is bad-no-viewbox "E-VIEWBOX" 1
lint_is bad-outside "E-OUTSIDE c"
lint_is bad-text-overflow "E-TEXT-OVERFLOW a"
lint_is bad-node-overlap "E-NODE-OVERLAP b c" 3
lint_is bad-edge-cross "E-EDGE-CROSS e-a-b c" 3
lint_is bad-diagonal "E-DIAGONAL e-a-b"
lint_is bad-relative-path "E-PATH-SYNTAX e-a-b"
lint_is bad-curve "E-PATH-SYNTAX e-a-b"
lint_is bad-no-marker "E-NO-MARKER e-a-b"
lint_is bad-label-overlap "E-LABEL-OVERLAP l-1 l-2" 3
lint_is bad-label-on-node "E-LABEL-OVERLAP l-1 a" 3
lint_is bad-font-size "E-FONT-SIZE 第3行"
lint_is bad-grid "E-GRID a"
lint_is bad-transform "E-TRANSFORM a"
lint_is bad-group-straddle "E-GROUP-STRADDLE a g-1" 3
lint_is bad-two-rects "E-STRUCTURE a"
lint_is bad-no-structure "E-STRUCTURE" 1
lint_is bad-xml "E-XML" 1
lint_is ok-text-lines "OK 0"
lint_is bad-edge-through-target "E-EDGE-CROSS e-a-b b" 3
lint_is bad-edge-through-source "E-EDGE-CROSS e-a-b a" 3
lint_is bad-edge-dangling "E-EDGE-END e-a-b"
lint_is bad-edge-no-moveto "E-PATH-SYNTAX e-a-b"
lint_is bad-edge-outside "E-OUTSIDE e-a-b"
lint_is bad-group-outside "E-OUTSIDE g-1"
lint_is bad-group-grid "E-GRID g-1"
lint_is bad-label-text-overflow "E-TEXT-OVERFLOW l-a-b"
lint_is bad-text-percent "E-STRUCTURE a"
lint_is bad-font-too-small "E-FONT-SIZE 第6行"
lint_is bad-font-style-attr "E-FONT-SIZE 第6行"
lint_is bad-transform-label "E-TRANSFORM l-a-b"
lint_is bad-transform-outer "E-TRANSFORM e-a-b"
lint_is bad-no-xmlns "E-XML" 1
lint_is bad-encoding "E-XML" 1
lint_is ok-edge-to-group "OK 0"

make_project
run_case "stamp 兩次只有一行、緊接 <svg>、仍合格" "已蓋章 $SVG;1;1;OK 0 個問題" 0 0 stamp_twice
run_case "mermaid 沒改" "圖解版本一致：1 張" 0 0 in_copy : drift
run_case "指定單一 md" "圖解版本一致：1 張" 0 0 in_copy : drift "$MD"
run_case "改一條邊的標籤" "DRIFT $SVG ← $MD 第 9 行的 mermaid 已改，重畫後再 stamp" 0 1 \
    in_copy "sed -i 's/請款/退款/' $MD" drift
run_case "只加 init 與改縮排不算" "圖解版本一致：1 張" 0 0 \
    in_copy "sed -i -e 's/^graph TD/%%{init: {\"layout\": \"elk\"}}%%\ngraph TD/' -e 's/^    a/  a/' $MD" drift
run_case "只改成 CRLF 不算" "圖解版本一致：1 張" 0 0 in_copy "sed -i 's/\$/\r/' $MD" drift
run_case "沒有 hash" "UNSTAMPED $SVG" 2 1 in_copy "sed -i /mermaid-sha256/d $SVG" drift
run_case "SVG 不存在" "MISSING $SVG" 2 1 in_copy "rm $SVG" drift
run_case "連結後到下一個標題前沒有 mermaid" "" 0 0 \
    in_copy "sed -i 's/^<details>/## 另一節/' $MD" drift
run_case "沒有 docs/" "" 0 0 in_copy "rm -r docs" drift
run_case "指定的 md 不存在" "讀不到" 1 2 in_copy : drift docs/nope.md
run_case "兩張圖片配同一塊 mermaid" "UNSTAMPED docs/diagrams/b.svg" 2 1 \
    in_copy "cp $FIX/ok-text-fits.svg docs/diagrams/b.svg; sed -i 's/^<details>/![b](diagrams\/b.svg)\n\n<details>/' $MD" drift
run_case "程式碼區塊裡的連結與標題不算" "圖解版本一致：1 張" 0 0 \
    in_copy "sed -i 's/^<details>/\`\`\`md\n# x\n![n](n.svg)\n\`\`\`\n<details>/' $MD" drift
run_case "stamp 找不到連結" "找不到圖片連結：$MD 裡沒有指到 $SVG 的圖片" 0 2 \
    in_copy "sed -i '/!\[/d' $MD" stamp "$MD" "$SVG"
run_case "stamp 找不到 mermaid" "找不到 mermaid：$MD 的圖片連結之後、下一個標題之前沒有 mermaid 區塊" 0 2 \
    in_copy "sed -i 's/^<details>/## 另一節/' $MD" stamp "$MD" "$SVG"
run_case "重畫後再 stamp 會更新 hash" "已蓋章 $SVG;圖解版本一致：1 張" 0 0 stamp_after_change
run_case "stamp 不弄壞特殊的 SVG" "已蓋章 $SVG;OK 0 個問題;換行一致" 0 0 stamp_odd_svg
run_case "同一張圖前面先出現過一次也能 stamp" "已蓋章 $SVG" 0 0 \
    in_copy "sed -i '2i ![總覽](diagrams/architecture-containers.svg)' $MD" stamp "$MD" "$SVG"
run_case "多行 init 不算" "圖解版本一致：1 張" 0 0 \
    in_copy "sed -i 's/^graph TD/%%{init: {\n \"layout\": \"elk\"\n}}%%\ngraph TD/' $MD" drift
run_case "有 Big5 的 md 時其他照比" "圖解版本一致：1 張" 0 0 \
    in_copy "printf '\\244\\244\\244\\345\\n' > docs/big5.md" drift
run_case "圖片連結的各種寫法" \
    "MISSING docs/diagrams/架構(v2).svg;MISSING docs/diagrams/a b.svg;MISSING docs/diagrams/v2.svg;MISSING docs/diagrams/q.svg;MISSING docs/diagrams/root.svg" \
    0 1 link_syntax

report
