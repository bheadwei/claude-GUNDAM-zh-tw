#!/bin/bash
# Python 檢查包的測試：bash .claude/tests/lint-starter/py/run.sh
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
TPL="$ROOT/.claude/templates/lint/python"
FIX="$ROOT/.claude/tests/lint-starter/py/fixtures"
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
command -v cygpath >/dev/null && TMP=$(cygpath -m "$TMP")

printf '[user]\n\tname = t\n\temail = t@example.invalid\n[init]\n\tdefaultBranch = main\n[core]\n\tautocrlf = false\n' > "$TMP/gitconfig"
export GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
export UV_PYTHON=3.10 UV_PROJECT_ENVIRONMENT="$TMP/venv"
unset LINT_BASE VIRTUAL_ENV

PASS=0 FAIL=0 FAILED=()
ok() { PASS=$((PASS + 1)); }
ng() {
    FAIL=$((FAIL + 1)); FAILED+=("$1")
    printf '✗ %s\n' "$1"
    printf '%s\n' "${OUT:-}" | sed -n '1,8s/^/    /p'
}
# is <名稱> <期望 exit code> <輸出要含的字串…>（比對最近一次 run 的結果）
is() {
    local name=$1 rc=$2 s
    shift 2
    [ "$RC" = "$rc" ] || { ng "$name（exit $RC，期望 $rc）"; return; }
    for s in "$@"; do
        [[ $OUT == *"$s"* ]] || { ng "$name（缺「$s」）"; return; }
    done
    ok
}
run() { OUT=$("$@" 2>&1); RC=$?; }
check() { local dir=$1; shift; run "$PY" "$dir/lint-starter/check.py" "$@"; }

# 語言根目錄：pyproject、基本款設定、檢查程式
make_project() {
    mkdir -p "$1"
    printf '%s\n' '[project]' 'name = "sample"' 'version = "0"' 'requires-python = ">=3.10"' \
        '[dependency-groups]' 'dev = ["ruff==0.17.8"]' > "$1/pyproject.toml"
    cp "$TPL/ruff.toml" "$1/"
    cp -r "$TPL/lint-starter" "$1/"
}
commit() { git -C "$1" add -A && git -C "$1" commit -qm "${2:-c}"; }

make_project "$TMP/base"
(cd "$TMP/base" && uv sync -q) || { echo "uv sync 失敗"; exit 1; }
PY="$TMP/venv/bin/python" RUFF="$TMP/venv/bin/ruff"
[ -x "$PY" ] || PY="$TMP/venv/Scripts/python.exe" RUFF="$TMP/venv/Scripts/ruff.exe"
run "$PY" -c 'import sys; print("py%d.%d" % sys.version_info[:2])'
is "檢查程式用 Python 3.10 跑" 0 py3.10

# ── 基本款 ──
ruff_on() { OUT=$(cd "$1" && "$RUFF" check --no-cache --output-format concise "${@:2}" 2>&1); RC=$?; }
P="$TMP/ruff"; make_project "$P"
for f in "$FIX"/ruff/*.py; do
    name=$(basename "$f" .py)
    rm -f "$P"/*.py
    cp "$f" "$P/sample.py"
    ruff_on "$P"
    case $name in
        bad-*) is "ruff $name" 1 " ${name#bad-} " ;;
        *) is "ruff $name" 0 ;;
    esac
done

rm -f "$P"/*.py
for f in scripts/a.py bin/b.py app/cli/c.py app/cli.py app/__main__.py; do
    mkdir -p "$P/$(dirname "$f")"; cp "$FIX/ruff/bad-T201.py" "$P/$f"
done
ruff_on "$P"; is "CLI 與 scripts 可以 print" 0
cp "$FIX/ruff/bad-T201.py" "$P/app/service.py"
ruff_on "$P"; is "其他檔不可以 print" 1 "app/service.py"
rm -r "$P/app" "$P/scripts" "$P/bin"

mkdir -p "$P/.claude/hooks"
cp "$FIX/ruff/bad-T201.py" "$P/.claude/hooks/x.py"
cp "$FIX/comments/bad-restate.py" "$P/.claude/hooks/y.py"
cp "$FIX/ruff/bad-T201.py" "$P/lint-starter/extra.py"
cp "$FIX/comments/bad-restate.py" "$P/lint-starter/extra2.py"
ruff_on "$P"; is "ruff 不掃 .claude 與 lint-starter" 0
check "$P"; is "註解檢查不掃 .claude 與 lint-starter（沒有 git）" 0
git -C "$P" init -q && commit "$P"
check "$P"; is "註解檢查不掃 .claude 與 lint-starter（git）" 0
cp "$FIX/comments/bad-restate.py" "$P/app.py"
check "$P"; is "對照：同樣的檔放在外面會被掃（含未追蹤）" 1 "app.py:2"

run "$RUFF" check --no-cache --isolated --select E,F,B "$TPL/lint-starter/check.py"
is "檢查程式本身沒有 lint 錯誤" 0
[ "$(head -n1 "$TPL/lint-starter/check.py" | grep -c '^# ruff: noqa')" = 1 ] && ok || ng "檢查程式首行關掉 lint"

# ── 註解 ──
C="$TMP/comments"; make_project "$C"
for f in "$FIX"/comments/*.py; do
    name=$(basename "$f" .py)
    rm -f "$C"/*.py
    cp "$f" "$C/sample.py"
    check "$C"
    case $name in
        bad-*) is "註解 $name" 1 "改名或抽函式" "sample.py:" ;;
        *) is "註解 $name" 0 ;;
    esac
done

rm -f "$C"/*.py
cp "$FIX/comments/bad-loose-string.py" "$C/sample.py"
check "$C"
for line in 3 5 8 12 13 14 19 25; do
    is "函式本體內的單獨字串：第 $line 行" 1 "sample.py:$line:"
done
is "只算這 8 行" 1 "8 個違規"

rm -f "$C"/*.py
cp "$FIX"/comments/ok-directives.py "$FIX"/comments/ok-file-noqa.py "$FIX"/comments/ok-file-ignore.py "$FIX"/comments/ok-directives-dual.py "$C/"
ruff_on "$C"; is "放行的關閉寫法 ruff 也認得" 0

rm -f "$C"/*.py
printf '# 加總\r\nx = 1\r\n' > "$C/中文 檔.py"
git -C "$C" init -q && commit "$C"
check "$C"; is "CRLF 與中文檔名" 1 "中文 檔.py:1"
printf 'def f(:\n' > "$C/broken.py"
check "$C"; is "解析不了的檔 → exit 2" 2 "broken.py"
rm "$C/broken.py"

# ── 登記 ──
R="$TMP/reg"; make_project "$R"
git -C "$R" init -q
three() { printf '# 一\n# 二\n# 三\nx = 1\n'; }
three > "$R/old.py"
commit "$R"
cp "$R/old.py" "$TMP/old.orig"
check "$R"; is "沒登記的舊註解會失敗" 1 "old.py"
check "$R" --register; is "登記 3 個（基底沒有登記檔）" 0 "第一次安裝" "3"
cmp -s "$R/old.py" "$TMP/old.orig" && ok || ng "登記不改原始碼"
run cat "$R/lint-starter/comments.json"; is "登記檔內容" 0 '"old.py": 3'
check "$R"; is "登記後通過" 0
commit "$R" registered

{ three; echo '# 四'; } > "$R/old.py"
check "$R"; is "加第 4 個 → 失敗" 1 "old.py" "改名或抽函式"
check "$R" --register; is "重跑 --register 仍失敗" 1 "從 3 增加到 4"
check "$R"; is "之後的檢查也失敗" 1 "從 3 增加到 4"
git -C "$R" checkout -q -- . 

sed -i '/# 三/d' "$R/old.py"
check "$R"; is "清掉沒收回 → 失敗並印 --prune" 1 "--prune"
check "$R" --prune; is "--prune 後通過" 0
run cat "$R/lint-starter/comments.json"; is "--prune 收回名額" 0 '"old.py": 2'
three > "$R/old.py"
check "$R"; is "收回後不能加回來" 1 "old.py"
check "$R" --prune; is "--prune 不會調高" 1 "old.py"
git -C "$R" checkout -q -- .

git -C "$R" mv old.py new.py
check "$R"; is "改名後舊登記要收回" 1 "--prune"
check "$R" --register; is "改名後重新登記通過（總數沒變）" 0
git -C "$R" reset -q --hard

rm "$R/old.py"
check "$R"; is "登記的檔刪掉 → 失敗" 1 "--prune"
git -C "$R" checkout -q -- .
rm "$R/lint-starter/comments.json"
rm "$R/old.py"
check "$R"; is "刪掉登記檔 → 失敗" 1 "comments.json"
git -C "$R" checkout -q -- .
printf 'x' > "$R/lint-starter/comments.json"
check "$R"; is "登記檔壞掉 → exit 2" 2 "comments.json"
git -C "$R" checkout -q -- .

# ── 基底分支 ──
git -C "$R" checkout -qb feat
{ three; echo '# 四'; } > "$R/old.py"
sed -i 's/3/4/' "$R/lint-starter/comments.json"
commit "$R" cheat
check "$R"; is "沒有 remote：跟本機預設分支比" 1 "從 3 增加到 4"
git -C "$R" remote add origin https://example.invalid/x.git
check "$R"; is "remote 還沒推送過：跟本機預設分支比" 1 "從 3 增加到 4"
git -C "$R" remote remove origin
LINT_BASE=main check "$R"; is "LINT_BASE 取得到：偷登記失敗" 1 "從 3 增加到 4"
LINT_BASE=0000000000000000000000000000000000000000 check "$R"
is "LINT_BASE 全是 0：略過比對" 0 "略過偷登記比對"
LINT_BASE=deadbeefdeadbeefdeadbeefdeadbeefdeadbeef check "$R"
is "LINT_BASE 取不到：失敗並說明" 2 "deadbeef" "LINT_BASE"

git -C "$R" checkout -q main
git -C "$R" checkout -qb topic
echo 'y = 2' > "$R/new.py"
commit "$R" topic
git -C "$R" checkout -q main
sed -i '/# 三/d' "$R/old.py"
check "$R" --prune >/dev/null
commit "$R" pruned
git -C "$R" checkout -q topic
LINT_BASE=main check "$R"; is "基底收回名額後，沒新增註解的分支通過" 0
check "$R"; is "本機（沒設 LINT_BASE）同樣通過" 0
{ three; echo '# 四'; } > "$R/old.py"
sed -i 's/3/4/' "$R/lint-starter/comments.json"
commit "$R" cheat
LINT_BASE=main check "$R"; is "基底收回名額後，偷加登記仍失敗" 1 "從 3 增加到 4"
git -C "$R" checkout -q --orphan lonely
commit "$R" lonely
LINT_BASE=main check "$R"; is "找不到分岔點 → exit 2" 2 "分岔點"

N="$TMP/nogit"; make_project "$N"
three > "$N/old.py"
check "$N" --register; is "不是 git repo：略過比對" 0 "略過偷登記比對"
git -C "$N" init -q
check "$N"; is "還沒有 commit：略過比對" 0 "略過偷登記比對"

S="$TMP/mono"; make_project "$S/backend"
git -C "$S" init -q
three > "$S/backend/old.py"
check "$S/backend" --register >/dev/null
commit "$S"
git -C "$S" checkout -qb feat
{ three; echo '# 四'; } > "$S/backend/old.py"
check "$S/backend" --register; is "語言根目錄在子資料夾" 1 "從 3 增加到 4"

# ── CI 範本 ──
run uv run -q --no-project --with pyyaml==6.0.2 python - "$TPL" "$TMP" <<'PYEOF'
import sys
from pathlib import Path

import yaml

tpl, tmp = map(Path, sys.argv[1:])
gh = yaml.safe_load((tpl / "ci.github.yml").read_text(encoding="utf-8"))
steps = gh["jobs"]["lint"]["steps"]
assert gh["permissions"] == {"contents": "read"}
assert steps[0]["uses"] == "actions/checkout@v7" and steps[0]["with"]["fetch-depth"] == 0
assert steps[1]["uses"] == "astral-sh/setup-uv@36300bab3f61b84e19f32b6bd26b7897f3c7e951"
lint = [s for s in steps if "ruff check" in s.get("run", "") or "check.py" in s.get("run", "")]
base = lint[-1]["env"]["LINT_BASE"]
assert base == "${{ github.event_name == 'pull_request' && format('origin/{0}', github.base_ref) || github.event.before }}"
(tmp / "github.sh").write_text("set -e\n" + "".join(s["run"] + "\n" for s in lint), newline="\n")

gl = yaml.safe_load((tpl / "ci.gitlab.yml").read_text(encoding="utf-8"))
rules = [r["if"] for r in gl["workflow"]["rules"]]
assert any("merge_request_event" in r for r in rules) and any("CI_DEFAULT_BRANCH" in r for r in rules)
job = gl["python-lint"]
assert job["variables"]["GIT_DEPTH"] == "0"
(tmp / "gitlab.sh").write_text("set -e\n" + "".join(s + "\n" for s in job["script"]), newline="\n")
print("parsed")
PYEOF
is "兩份 CI 範本可解析且欄位正確" 0 parsed

G="$TMP/origin"; make_project "$G"
git -C "$G" init -q
printf '# 一\nx = 1\n' > "$G/old.py"
check "$G" --register >/dev/null
(cd "$G" && uv lock -q)
commit "$G"

for ci in github gitlab; do
    W="$TMP/ci-$ci"; git clone -q "$G" "$W"
    ci_run() { OUT=$(cd "$W" && env -u CI_MERGE_REQUEST_TARGET_BRANCH_NAME CI_COMMIT_BEFORE_SHA="$(git -C "$W" rev-parse HEAD)" bash "$TMP/$ci.sh" 2>&1); RC=$?; }
    ci_run; is "$ci 指令：好樣本通過" 0
    cp "$FIX/ruff/bad-T201.py" "$W/app.py"
    ci_run; is "$ci 指令：lint 壞樣本失敗" 1 T201
    cp "$FIX/comments/bad-restate.py" "$W/app.py"
    ci_run; is "$ci 指令：註解壞樣本失敗" 1 "改名或抽函式"
done

git -C "$G" checkout -qb feat
printf '# 一\n# 二\nx = 1\n' > "$G/old.py"
check "$G" --register >/dev/null
commit "$G" cheat
git -C "$G" checkout -q main
W="$TMP/single"
git clone -q --single-branch --branch feat "file://$G" "$W"
run git -C "$W" rev-parse --verify origin/main
is "clone 只有來源分支" 128
gitlab() { OUT=$(cd "$W" && env "$@" bash "$TMP/gitlab.sh" 2>&1); RC=$?; }
gitlab CI_MERGE_REQUEST_TARGET_BRANCH_NAME=main CI_COMMIT_BEFORE_SHA=0000000000000000000000000000000000000000
is "GitLab MR：抓目標分支後擋偷登記" 1 "從 1 增加到 2"
gitlab CI_MERGE_REQUEST_TARGET_BRANCH_NAME= CI_COMMIT_BEFORE_SHA=deadbeefdeadbeefdeadbeefdeadbeefdeadbeef
is "GitLab：基底不存在 → 失敗並說明" 2 "deadbeef"
gitlab CI_MERGE_REQUEST_TARGET_BRANCH_NAME= CI_COMMIT_BEFORE_SHA=0000000000000000000000000000000000000000
is "GitLab：全是 0 → 略過比對" 0 "略過偷登記比對"
printf '# 三\n' >> "$W/old.py"
gitlab CI_MERGE_REQUEST_TARGET_BRANCH_NAME= CI_COMMIT_BEFORE_SHA=0000000000000000000000000000000000000000
is "GitLab：全是 0，多餘註解仍失敗" 1 "略過偷登記比對" "改名或抽函式"

printf '通過 %d／失敗 %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
