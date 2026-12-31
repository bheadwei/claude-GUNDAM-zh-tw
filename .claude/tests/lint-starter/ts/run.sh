#!/bin/bash
# TypeScript 檢查包的測試：bash .claude/tests/lint-starter/ts/run.sh
# 需要能從 npm registry 下載套件；只在暫存資料夾安裝一次，各樣本專案往上找到同一份 node_modules
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
TPL="$ROOT/.claude/templates/lint/typescript"
FIX="$ROOT/.claude/tests/lint-starter/ts/fixtures"
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
printf '[user]\n\tname = test\n\temail = test@example.invalid\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
unset LINT_BASE
PASS=0 FAIL=0
ZERO=0000000000000000000000000000000000000000
MISSING=1111111111111111111111111111111111111111

ok() { PASS=$((PASS + 1)); }
no() { FAIL=$((FAIL + 1)); printf '失敗：%s\n' "$1"; [ -z "$2" ] || printf '%s\n' "$2" | tail -n 8 | sed 's/^/    /'; }

# expect <名稱> <期望 exit> <輸出要含的字串，可空> <指令…>
expect() {
    local name=$1 want=$2 text=$3 out rc
    shift 3
    out=$("$@" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ] && [[ "$out" == *"$text"* ]]; then ok; else no "$name（exit $rc，期望 $want）" "$out"; fi
}

same() { if cmp -s "$2" "$3"; then ok; else no "$1" "$(diff "$2" "$3")"; fi; }

echo '{"name":"sandbox","private":true,"type":"module"}' > "$TMP/package.json"
(cd "$TMP" && npm install --no-audit --no-fund --loglevel=error -D \
    eslint@10.17.0 @eslint/js@10.0.1 typescript-eslint@8.79.0 typescript@6.0.3 yaml@2.9.1) >/dev/null ||
    { echo "失敗：安裝套件"; exit 1; }
export PATH="$TMP/node_modules/.bin:$PATH"

TSCONFIG='{"compilerOptions":{"strict":true,"module":"nodenext","target":"es2022","noEmit":true,"skipLibCheck":true,"jsx":"preserve","types":[]},"include":["**/*.ts","**/*.tsx"]}'

# new_project <資料夾>：照安裝步驟複製範本
new_project() {
    mkdir -p "$1"
    cp "$TPL/eslint.config.mjs" "$1/"
    cp -r "$TPL/lint-starter" "$1/"
    echo '{"name":"sample","private":true,"type":"module","scripts":{"lint":"eslint . && node lint-starter/check.mjs"}}' > "$1/package.json"
    echo "$TSCONFIG" > "$1/tsconfig.json"
    echo 'export const version = 1;' > "$1/index.ts"
}

# check <專案資料夾> [參數…]
check() { local dir=$1; shift; (cd "$dir" && node lint-starter/check.mjs "$@"); }
lint() { (cd "$1" && npm run --silent lint); }
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "${2:-c}"; }

# rules_by_file <專案資料夾> <eslint 參數…>：每個有訊息的檔印「檔名 規則,規則」
rules_by_file() {
    local dir=$1
    shift
    (cd "$dir" && eslint --format json "$@" . > report.json
     node -e 'for (const f of require("./report.json")) if (f.messages.length) console.log(require("path").relative(".", f.filePath).replaceAll("\\","/"), f.messages.map((m) => m.ruleId ?? m.message).sort().join(","))')
}

# file_has <名稱> <rules_by_file 的輸出> <檔> <期望規則，空＝沒有任何訊息>
file_has() {
    local got
    got=$(printf '%s\n' "$2" | awk -v f="$3" '$1 == f { sub(/^[^ ]* /, ""); print }')
    if [ "$got" = "$4" ]; then ok; else no "$1（$3 期望「$4」實得「$got」）"; fi
}

# 基本 lint
B="$TMP/basic"
new_project "$B"
cp "$FIX"/basic/* "$B/"
mkdir -p "$B/.claude" && cp "$FIX/basic/any.ts" "$B/.claude/bad.ts"
echo 'export const x: any = 1;' > "$B/lint-starter/extra.ts"
mkdir -p "$B/generated" && cp "$FIX/basic/any.ts" "$B/generated/bad.ts" && echo 'generated/' > "$B/.gitignore"
OUT=$(rules_by_file "$B")
file_has "沒有 await 的 Promise" "$OUT" floating.ts @typescript-eslint/no-floating-promises
file_has "any" "$OUT" any.ts @typescript-eslint/no-explicit-any
file_has "console.log" "$OUT" console-log.ts no-console
file_has "空的 catch" "$OUT" empty-catch.ts no-empty
file_has "console.error 與 warn 通過" "$OUT" good.ts ""
file_has "cjs 設定檔不報錯" "$OUT" tool.config.cjs ""
file_has "mjs 設定檔不報型別錯誤" "$OUT" vite.config.mjs ""
file_has "範本設定檔本身不報錯" "$OUT" eslint.config.mjs ""
file_has ".claude 不掃" "$OUT" .claude/bad.ts ""
file_has "lint-starter 不掃" "$OUT" lint-starter/extra.ts ""
file_has ".gitignore 的資料夾不掃" "$OUT" generated/bad.ts ""

# 註解規則
C="$TMP/comments"
new_project "$C"
cp "$FIX"/comments/* "$C/"
mkdir -p "$C/.claude" && cp "$FIX/comments/bad-sum.ts" "$C/.claude/"
OUT=$(rules_by_file "$C" --config lint-starter/comments.config.mjs --no-inline-config --quiet)
R=lint-starter/no-comment
for f in bad-sum.ts bad-jsx.tsx bad-divider.ts bad-arrange.test.ts bad-jsdoc-private.ts bad-disable-next.ts \
    bad-disable-all.ts bad-why-three.ts bad-turn-off.ts bad-ts-ignore.ts bad-ts-nocheck.ts bad-ts-expect.ts \
    bad-trailing-why.ts bad-why-long.ts bad-why-empty.ts bad-copyright-not-header.ts bad-why-121.ts \
    "$FIX"/comments/bad-hidden-*; do
    f=${f##*/}
    file_has "壞樣本" "$OUT" "$f" "$R"
done
for f in "$FIX"/comments/ok-*; do file_has "放行樣本" "$OUT" "${f##*/}" ""; done
file_has "註解檢查不掃 .claude" "$OUT" .claude/bad-sum.ts ""
expect "失敗訊息教改名或抽函式" 1 "改名或抽函式" check "$C"

# 登記舊註解
P="$TMP/register"
new_project "$P"
mkdir -p "$P/src"
printf '// 甲\nexport const a = 1;\n// 乙\nexport const b = 2;\n' > "$P/src/one.ts"
printf '// 丙\nexport const c = 3;\n' > "$P/src/two.ts"
cp "$P/src/one.ts" "$TMP/one.orig"
git init -q "$P" && commit_all "$P"
expect "沒登記時舊註解失敗" 1 "不准新增註解" check "$P"
expect "--register" 0 "3" check "$P" --register
expect "登記後通過" 0 "" check "$P"
same "登記不改原始碼" "$TMP/one.orig" "$P/src/one.ts"
expect "登記檔路徑用 /" 0 "" grep -q '"src/one.ts"' "$P/lint-starter/comments.json"
expect "基底沒有登記檔視為第一次安裝" 0 "登記了 3" check "$P"
commit_all "$P" register
git -C "$P" switch -qc feature

echo '// 丁' >> "$P/src/one.ts"
expect "超過登記數" 1 "不准新增註解" check "$P"
expect "重跑 --register 仍失敗" 1 "從 3 增加到 4" check "$P" --register
git -C "$P" checkout -q -- .

printf 'export const c = 3;\n' > "$P/src/two.ts"
expect "少於登記數要收回" 1 "--prune" check "$P"
expect "--prune 收回" 0 "" check "$P" --prune
printf '// 丙\nexport const c = 3;\n' > "$P/src/two.ts"
expect "收回後不能加回來" 1 "不准新增註解" check "$P"
git -C "$P" checkout -q -- .

rm "$P/src/two.ts"
expect "登記的檔被刪掉" 1 "--prune" check "$P"
expect "--prune 移除已刪的檔" 0 "" check "$P" --prune
git -C "$P" checkout -q -- .

mv "$P/src/two.ts" "$P/src/renamed.ts"
check "$P" --prune >/dev/null 2>&1
expect "改名後重新登記總數沒變" 0 "" check "$P" --register
git -C "$P" checkout -q -- . && rm "$P/src/renamed.ts"

rm "$P/lint-starter/comments.json"
expect "刪掉登記檔" 1 "登記檔被刪掉" check "$P"
git -C "$P" checkout -q -- .

# LINT_BASE
echo '// 丁' >> "$P/src/one.ts"
check "$P" --register >/dev/null 2>&1
commit_all "$P" sneak
expect "本機比分岔點" 1 "從 3 增加到 4" check "$P"
expect "LINT_BASE 指向基底" 1 "從 3 增加到 4" env LINT_BASE=main bash -c "cd '$P' && node lint-starter/check.mjs"
expect "LINT_BASE 取不到" 2 "取不到" env LINT_BASE=$MISSING bash -c "cd '$P' && node lint-starter/check.mjs"
expect "LINT_BASE 全是 0" 0 "略過偷登記比對" env LINT_BASE=$ZERO bash -c "cd '$P' && node lint-starter/check.mjs"
echo '// 戊' >> "$P/src/one.ts"
expect "全是 0 時註解數量照查" 1 "不准新增註解" env LINT_BASE=$ZERO bash -c "cd '$P' && node lint-starter/check.mjs"

N="$TMP/nogit"
new_project "$N"
expect "不是 git repo" 0 "略過偷登記比對" check "$N"
git init -q "$N"
expect "還沒有 commit" 0 "略過偷登記比對" check "$N"
expect "不認得的參數" 2 "" check "$N" --nope
echo '{' > "$N/lint-starter/comments.json"
expect "登記檔壞掉是跑不起來" 2 "" check "$N"

# 比分岔點：分支開出後基底收回一個名額
K="$TMP/forked"
new_project "$K"
printf '// 甲\nexport const a = 1;\n' > "$K/a.ts"
git init -q "$K"
check "$K" --register >/dev/null 2>&1
commit_all "$K" base
git -C "$K" switch -qc feature
echo 'export const b = 2;' > "$K/b.ts"
commit_all "$K" work
git -C "$K" switch -q main
echo 'export const a = 1;' > "$K/a.ts"
check "$K" --prune >/dev/null 2>&1
commit_all "$K" pruned
git -C "$K" switch -q feature
expect "基底收回名額，沒新增的分支通過" 0 "" env LINT_BASE=main bash -c "cd '$K' && node lint-starter/check.mjs"
printf '// 甲\n// 乙\nexport const a = 1;\n' > "$K/a.ts"
check "$K" --register >/dev/null 2>&1
expect "分支偷加登記仍失敗" 1 "從 1 增加到 2" env LINT_BASE=main bash -c "cd '$K' && node lint-starter/check.mjs"
git -C "$K" checkout -q -- .
git -C "$K" switch -q --orphan lonely && git -C "$K" checkout -q feature -- . && commit_all "$K" orphan
expect "LINT_BASE 沒有分岔點" 2 "分岔點" env LINT_BASE=main bash -c "cd '$K' && node lint-starter/check.mjs"
expect "本機沒有分岔點" 2 "分岔點" check "$K"
git -C "$K" branch -qD main feature
git -C "$K" branch -qm work
expect "本機找不到預設分支" 2 "找不到預設分支" check "$K"

# 沒有舊註解也要產生登記檔
Z="$TMP/zero"
new_project "$Z"
git init -q "$Z"
expect "零違規 --register" 0 "已登記 0 個" check "$Z" --register
expect "零違規也寫出登記檔" 0 "0" node -p 'Object.keys(require(process.argv[1])).length' "$Z/lint-starter/comments.json"
commit_all "$Z" register
expect "空登記檔照常執行" 0 "" check "$Z"
echo '// 甲' >> "$Z/index.ts"
expect "空登記檔下新增註解失敗" 1 "不准新增註解" check "$Z"
expect "空基底下偷登記失敗" 1 "從 0 增加到 1" check "$Z" --register

# 行內指令關不掉註解檢查（經過 check.mjs）
H="$TMP/inline"
new_project "$H"
printf '/* eslint-disable lint-starter/no-comment -- 理由 */\n// 加總\nexport const total = 3;\n' > "$H/x.ts"
expect "檔頭 eslint-disable 仍失敗" 1 "x.ts:2:" check "$H"

# 語法錯誤不動登記檔
X="$TMP/syntax"
new_project "$X"
printf '// 甲\n// 乙\nexport const a = 1;\n' > "$X/a.ts"
printf '// 丙\nexport const b = 1;\n' > "$X/b.ts"
git init -q "$X"
check "$X" --register >/dev/null 2>&1
commit_all "$X"
cp "$X/lint-starter/comments.json" "$TMP/syntax.json"
echo 'export const = ;' > "$X/a.ts"
for mode in "" --prune --register; do
    expect "語法錯誤 ${mode:-平常}" 2 "a.ts" check "$X" $mode
    same "語法錯誤 ${mode:-平常} 不改登記檔" "$TMP/syntax.json" "$X/lint-starter/comments.json"
done
OUT=$(check "$X" 2>&1)
if [[ "$OUT" != *收回* ]]; then ok; else no "語法錯誤不提示收回名額" "$OUT"; fi

# 登記數要是 0 以上的整數
git -C "$X" checkout -q -- .
for count in -2 1.5 '"3"' null; do
    printf '{"a.ts":{"lint-starter/no-comment":{"count":%s}}}' "$count" > "$X/lint-starter/comments.json"
    expect "目前登記數 $count" 2 "0 以上的整數" check "$X"
done
echo '[]' > "$X/lint-starter/comments.json"
expect "登記檔不是物件" 2 "0 以上的整數" check "$X"
printf '{"x":{"lint-starter/no-comment":{"count":-2}}}' > "$X/lint-starter/comments.json"
commit_all "$X" negative
cp "$TMP/syntax.json" "$X/lint-starter/comments.json"
expect "基底登記數是負的" 2 "0 以上的整數" check "$X"

# git 跑不起來不能當成不是 repo
mkdir -p "$TMP/badgit" "$TMP/nogitbin"
printf '#!/bin/sh\necho "fatal: detected dubious ownership" >&2\nexit 128\n' > "$TMP/badgit/git"
printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v node)" > "$TMP/nogitbin/node"
chmod +x "$TMP/badgit/git" "$TMP/nogitbin/node"
git -C "$X" reset -q --hard HEAD~1
expect "git 執行失敗" 2 "git" env PATH="$TMP/badgit:$PATH" bash -c "cd '$X' && node lint-starter/check.mjs"
expect "找不到 git" 2 "git" env PATH="$TMP/nogitbin" "$BASH" -c "cd '$X' && node lint-starter/check.mjs"
rm -rf "$X/.git"
expect "沒有 .git 又沒有 git 才略過" 0 "略過偷登記比對" env PATH="$TMP/nogitbin" "$BASH" -c "cd '$X' && node lint-starter/check.mjs"

# 登記過的檔移進不檢查的路徑
I="$TMP/ignored"
new_project "$I"
printf '// 甲\nexport const a = 1;\n' > "$I/a.ts"
printf '// 乙\nexport const b = 1;\n' > "$I/b.ts"
echo 'generated/' > "$I/.gitignore"
git init -q "$I"
check "$I" --register >/dev/null 2>&1
commit_all "$I"
mkdir "$I/dist" "$I/generated"
mv "$I/a.ts" "$I/dist/" && mv "$I/b.ts" "$I/generated/"
expect "移進忽略路徑要收回" 1 "--prune" check "$I"
expect "移進忽略路徑 --prune" 0 "" check "$I" --prune
expect "--prune 後登記清空" 0 "0" node -p 'Object.keys(require(process.argv[1])).length' "$I/lint-starter/comments.json"

# 加了 remote 但還沒推送過：用本機的預設分支
U="$TMP/unpushed"
new_project "$U"
printf '// 甲\nexport const a = 1;\n' > "$U/a.ts"
git -c init.defaultBranch=main init -q "$U"
git -C "$U" remote add origin https://example.invalid/x.git
check "$U" --register >/dev/null 2>&1
commit_all "$U"
expect "remote 還沒推送過" 0 "" check "$U"
git -C "$U" checkout -q -b topic
echo '// 乙' >> "$U/a.ts"
check "$U" --register >/dev/null 2>&1
expect "remote 還沒推送過，偷登記仍失敗" 1 "從 1 增加到 2" check "$U"

# 檔案留在原地、後來才被忽略
J="$TMP/ignored-later"
new_project "$J"
printf '// 甲\nexport const a = 1;\n' > "$J/a.ts"
git init -q "$J"
check "$J" --register >/dev/null 2>&1
echo 'a.ts' > "$J/.gitignore"
expect "原地被忽略要收回" 1 "--prune" check "$J"
expect "原地被忽略 --prune" 0 "" check "$J" --prune

# ESLint 當掉時要看得到它的錯誤訊息
E="$TMP/eslint-crash"
mkdir -p "$E/node_modules/eslint/bin"
cp -r "$J/lint-starter" "$E/"
echo '{"name":"eslint","version":"0.0.0"}' > "$E/node_modules/eslint/package.json"
echo 'console.error("eslint blew up"); process.exit(1);' > "$E/node_modules/eslint/bin/eslint.js"
expect "ESLint 當掉" 2 "eslint blew up" check "$E"

# 語言根目錄在子資料夾
M="$TMP/mono"
git init -q "$M"
new_project "$M/frontend"
printf '// 甲\nexport const a = 1;\n' > "$M/frontend/a.ts"
check "$M/frontend" --register >/dev/null 2>&1
commit_all "$M" register
printf '// 甲\n// 乙\nexport const a = 1;\n' > "$M/frontend/a.ts"
check "$M/frontend" --register >/dev/null 2>&1
expect "子資料夾也比得到基底" 1 "從 1 增加到 2" check "$M/frontend"

# 已有 ESLint 設定的專案
E="$TMP/existing"
mkdir -p "$E"
echo '{"name":"old","private":true,"type":"module"}' > "$E/package.json"
printf "import js from '@eslint/js';\n\nexport default [js.configs.recommended];\n" > "$E/eslint.config.mjs"
printf '// 舊註解\nexport const a = missing;\n' > "$E/app.js"
cp "$E/eslint.config.mjs" "$TMP/config.orig"
(cd "$E" && eslint . > "$TMP/before.txt" 2>&1; echo "rc=$?" >> "$TMP/before.txt")
cp -r "$TPL/lint-starter" "$E/"
check "$E" --register >/dev/null 2>&1
expect "已有設定的專案可以裝" 0 "" check "$E"
(cd "$E" && eslint . > "$TMP/after.txt" 2>&1; echo "rc=$?" >> "$TMP/after.txt")
same "原設定沒變" "$TMP/config.orig" "$E/eslint.config.mjs"
same "原本的 eslint . 結果沒變" "$TMP/before.txt" "$TMP/after.txt"

# 已在用 ESLint 9 的既有專案（沒有 includeIgnoreFile，登記功能要 9.24 以上）
V="$TMP/v9"
mkdir -p "$V/generated"
echo '{"name":"nine","private":true,"type":"module"}' > "$V/package.json"
(cd "$V" && npm install --no-audit --no-fund --loglevel=error -D eslint@9.39.5 typescript-eslint@8.79.0 typescript@6.0.3) >/dev/null ||
    no "安裝 ESLint 9" ""
cp -r "$TPL/lint-starter" "$V/"
git init -q "$V"
printf 'node_modules/\ngenerated/\n' > "$V/.gitignore"
printf '// 舊\nexport const a = 1;\n' > "$V/a.js"
printf '// 產出的\nexport const b = 1;\n' > "$V/generated/b.js"
expect "ESLint 9：--register 不含 .gitignore 的檔" 0 "已登記 1 個" check "$V" --register
expect "ESLint 9：登記後通過" 0 "" check "$V"
echo '// 新' >> "$V/a.js"
expect "ESLint 9：新增註解失敗" 1 "不准新增註解" check "$V"

# CI 範本
# ci_script <yaml>：印出範本裡跑 lint 的那段 shell
ci_script() {
    (cd "$TMP" && node -e '
const doc = require("yaml").parse(require("fs").readFileSync(process.argv[1], "utf8"));
const steps = doc.jobs
  ? Object.values(doc.jobs).flatMap((job) => job.steps.map((step) => step.run ?? ""))
  : Object.values(doc).flatMap((job) => job?.script ?? []);
console.log(steps.filter((s) => s.includes("run lint") || s.includes("LINT_BASE")).join("\n"));
' "$1")
}
# github_lint_base：印出 GitHub 範本的 LINT_BASE 整個字串
github_lint_base() {
    (cd "$TMP" && node -e '
const doc = require("yaml").parse(require("fs").readFileSync(process.argv[1], "utf8"));
const steps = Object.values(doc.jobs).flatMap((job) => job.steps);
console.log(steps.find((step) => step.env?.LINT_BASE).env.LINT_BASE);
' "$TPL/ci.github.yml")
}
WANT="\${{ github.event_name == 'pull_request' && format('origin/{0}', github.base_ref) || github.event.before || '$ZERO' }}"
GOT=$(github_lint_base)
if [ "$GOT" = "$WANT" ]; then ok; else no "GitHub 的 LINT_BASE 運算式" "$GOT"; fi
# 抓取深度要夠算分岔點
expect "GitHub 抓完整歷史" 0 "" grep -q 'fetch-depth: 0' "$TPL/ci.github.yml"
expect "GitLab 抓完整歷史" 0 "" grep -q 'GIT_DEPTH: "0"' "$TPL/ci.gitlab.yml"

expect "GitHub 範本是可解析的 YAML" 0 "npm run lint" ci_script "$TPL/ci.github.yml"
expect "GitLab 範本是可解析的 YAML" 0 "npm run lint" ci_script "$TPL/ci.gitlab.yml"
ci_script "$TPL/ci.github.yml" > "$TMP/github.sh"
ci_script "$TPL/ci.gitlab.yml" > "$TMP/gitlab.sh"

G="$TMP/ci"
new_project "$G"
expect "CI 指令：好樣本通過（GitHub）" 0 "" env LINT_BASE=$ZERO bash -c "cd '$G' && bash -e '$TMP/github.sh'"
expect "CI 指令：好樣本通過（GitLab）" 0 "" env CI_COMMIT_BEFORE_SHA=$ZERO bash -c "cd '$G' && bash -e '$TMP/gitlab.sh'"
cp "$FIX/basic/floating.ts" "$G/"
expect "CI 指令：壞樣本失敗（GitHub）" 1 "no-floating-promises" env LINT_BASE=$ZERO bash -c "cd '$G' && bash -e '$TMP/github.sh'"
rm "$G/floating.ts" && cp "$FIX/comments/bad-sum.ts" "$G/"
expect "CI 指令：壞樣本失敗（GitLab）" 1 "不准新增註解" env CI_COMMIT_BEFORE_SHA=$ZERO bash -c "cd '$G' && bash -e '$TMP/gitlab.sh'"

# 只抓來源分支的 clone，照 GitLab 範本抓目標分支
S="$TMP/source"
new_project "$S"
printf '// 甲\nexport const a = 1;\n' > "$S/a.ts"
git init -q "$S"
check "$S" --register >/dev/null 2>&1
commit_all "$S" base
git -C "$S" switch -qc feature
printf '// 甲\n// 乙\nexport const a = 1;\n' > "$S/a.ts"
check "$S" --register >/dev/null 2>&1
commit_all "$S" sneak
git clone -q --single-branch --branch feature "file://$S" "$TMP/clone"
expect "MR 偷登記" 1 "從 1 增加到 2" env CI_MERGE_REQUEST_TARGET_BRANCH_NAME=main bash -c "cd '$TMP/clone' && bash -e '$TMP/gitlab.sh'"
expect "推送：基底不存在" 2 "取不到" env CI_COMMIT_BEFORE_SHA=$MISSING bash -c "cd '$TMP/clone' && bash -e '$TMP/gitlab.sh'"
expect "推送：全是 0" 0 "略過偷登記比對" env CI_COMMIT_BEFORE_SHA=$ZERO bash -c "cd '$TMP/clone' && bash -e '$TMP/gitlab.sh'"

printf '通過 %d／失敗 %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
