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

report
