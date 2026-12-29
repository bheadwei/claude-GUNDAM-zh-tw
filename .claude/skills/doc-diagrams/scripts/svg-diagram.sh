#!/bin/bash
# svg-diagram.sh — 找一個 Python 3.7 以上來跑 svg_diagram.py（只用標準庫，不裝套件）
#
#   bash .claude/skills/doc-diagrams/scripts/svg-diagram.sh lint <svg>…
#   bash .claude/skills/doc-diagrams/scripts/svg-diagram.sh stamp <md> <svg>
#   bash .claude/skills/doc-diagrams/scripts/svg-diagram.sh drift [<md 或目錄>…]
#
# exit code 同 svg_diagram.py（0 沒問題、1 有問題、2 用法錯誤），另加 3＝找不到 Python。
# 環境變數 SVG_DIAGRAM_PYTHON：指定直譯器，指定了就只試它。

SELF="${BASH_SOURCE[0]}"; [[ $SELF == */* ]] || SELF="./$SELF"
SCRIPT_DIR="${SELF%/*}"

py_ok() { [[ $("$@" -c 'import sys;print(sys.version_info>=(3,7))' 2>/dev/null) == True* ]]; }

run() { "$@" "$SCRIPT_DIR/svg_diagram.py" "${ARGS[@]}"; exit $?; }

ARGS=("$@")
if [ -n "${SVG_DIAGRAM_PYTHON:-}" ]; then
    py_ok "$SVG_DIAGRAM_PYTHON" && run "$SVG_DIAGRAM_PYTHON"
else
    for c in python3 python3.13 python3.12 python3.11 python3.10 python3.9 python3.8 python3.7 python py; do
        command -v "$c" >/dev/null 2>&1 || continue
        if [ "$c" = py ]; then set -- py -3; else set -- "$c"; fi
        py_ok "$@" && run "$@"
    done
    if command -v uv >/dev/null 2>&1; then
        py_ok uv run --no-project python && run uv run --no-project python
    fi
fi

echo "找不到 Python 3.7 以上，改用 rules.md 的人工檢查清單"
exit 3
