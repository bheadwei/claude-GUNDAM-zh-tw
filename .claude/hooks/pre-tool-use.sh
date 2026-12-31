#!/bin/bash
# Pre Tool Use Hook — 任務模式閘門
#
# 這是模板裡「唯一能真正攔截」的位置。它負責把 task-mode.md 的「入口自動分級」
# 從散文變成機器強制：
#
#   1. 寫入程式碼檔前，若 .current-task-mode 不存在 → 先從進行中任務的 plan（`mode:`）還原；
#      還原不了才 deny，要求主模型先判級再重試
#   2. TTL 過期自動清除 —— 解掉「/verify 沒清 → 判級永久不觸發」的互鎖
#   3. 坑閘門 —— 要寫的檔案在 context/learned/ 有紀錄時擋一次，把教訓貼給模型
#   4. 裸 cd 偵測（Bash）—— 取代已移除的 rules/bash-cwd.md，改由機器強制
#   5. Bash／PowerShell 的四道 lib 閘門：merge-gate（上一個合併未驗證前不得再合併）、
#      branch-switch-gate（站在 topic 分支上不得直接開新分支）、
#      merge-noff-gate（合併本地 topic 分支必須帶 --no-ff）、
#      git-backup-gate（destructive 操作前 HEAD 必須有 backup/* tag 指著）
#   6. 整套測試閘門（Bash／PowerShell，只在 worktree）—— 沒帶路徑的 pytest／vitest／jest、
#      不帶參數的 hooks/tests/run-tests.sh 擋一次，指向 testing-standards「執行測試」（lib/full-suite-gate.sh）
#   7. 刪除範圍（Bash／PowerShell）—— 只刪 hook 狀態檔 → allow，其他 rm → ask（lib/rm-state-gate.sh；
#      取代 settings.json 的 `ask: Bash(rm:*)`，理由見該檔檔頭）；find -delete 與 Remove-Item
#      刪專案外 → ask，遞迴刪根目錄／家目錄 → deny（lib/delete-scope.sh）
#   8. 開 PR／MR 前沒有有效的 /verify 紀錄（Bash／PowerShell）—— critical 擋、standard 提醒（lib/pr-gate.sh）
#   9. 輕量 log
#
# 逃生門（任一成立即完全不攔）：
#   - .suggest-mode 內容為 off
#   - 環境變數 TASKMODE_GATE=off
#   - jq 不可用（無法解析輸入，寧可放行也不誤擋）
#
# 可調參數：
#   TASKMODE_TTL_HOURS   模式檔多久算過期（預設 8，即一個工作 session）
#   PITFALL_GATE=off     只關坑閘門，保留任務模式閘門
#   MERGE_GATE=off       只關合併閘門
#   MERGE_NOFF_GATE=off  只關 --no-ff 閘門
#   GIT_BACKUP_GATE=off  只關 backup tag 閘門
#   BRANCH_SWITCH_GATE=off  只關分支切換閘門
#   FULL_SUITE_GATE=off  只關整套測試閘門
#   PR_GATE=off          只關開 PR／MR 的檢查
#   RM_STATE_GATE        刪除要不要問：strict（預設）／project（專案內不問）／off，見 guides/WORKFLOW.md

set -u

INPUT=$(cat)

# worktree 感知：任務模式等短命旗標跟著 worktree，坑紀錄與 log 留在主 checkout
HOOK_HOME="${BASH_SOURCE[0]%/*}"; [ "$HOOK_HOME" = "${BASH_SOURCE[0]}" ] && HOOK_HOME=.   # 不開 dirname 行程（理由見 git 閘門段）
source "$HOOK_HOME/lib/resolve-roots.sh" 2>/dev/null || true
if declare -F resolve_roots >/dev/null 2>&1; then
    resolve_roots "$INPUT"
else
    MAIN_ROOT="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd 2>/dev/null)}"
    MAIN_CLAUDE="$MAIN_ROOT/.claude"; WORK_ROOT="$MAIN_ROOT"; WORK_CLAUDE="$MAIN_CLAUDE"; IN_WORKTREE=0
fi

PROJECT_ROOT="$WORK_ROOT"          # 閘門要判斷的檔案在當前 checkout 裡
CLAUDE_DIR="$MAIN_CLAUDE"          # log 集中主 checkout
DATA_DIR="$WORK_CLAUDE/taskmaster-data"   # 任務模式：每個 worktree 獨立
MODE_FILE="$DATA_DIR/.current-task-mode"
LEARNED_ROOT="$MAIN_CLAUDE"        # 坑紀錄：跨 worktree 共享
TTL_HOURS="${TASKMODE_TTL_HOURS:-8}"

[ -d "$CLAUDE_DIR/logs" ] || mkdir -p "$CLAUDE_DIR/logs" 2>/dev/null || true

log() {
    printf -v _ts '%(%Y-%m-%d %H:%M:%S)T' -1
    local wt=""; [ "$IN_WORKTREE" = 1 ] && wt="[wt]"
    echo "[$_ts] pre-tool$wt: $*" >> "$CLAUDE_DIR/logs/hooks.log" 2>/dev/null || true
}

# jq 不可用 → 只 log 不攔（避免因環境缺依賴而擋住所有寫入）
if ! command -v jq >/dev/null 2>&1; then
    log "jq missing — gate skipped"
    exit 0
fi

# 一次 jq 取四個欄位。用 `@sh` 而不是 `@tsv`：指令常是多行（heredoc），@tsv 會把換行
# 轉義成 `\n`，還得再還原一次；@sh 產生的是可直接 eval 的單引號字串，內容原樣保留。
# Git Bash 的 jq 會把輸出（含字串內的換行）寫成 CRLF，所以 eval 前先把 \r 全拿掉——
# 以前三次 `$(jq -r …)` 拿到的指令本來就帶著這些 \r，拿掉不會改變任何閘門的判斷。
# 為什麼要省這兩次 jq：這台機器開一個行程 ~170ms，而本 hook 的 timeout 是硬上限，
# **超時等於放行**（見 settings.json 的 timeout 與本檔「Bash：git 閘門」段）。
TOOL_NAME="unknown"; FILE_PATH=""; COMMAND=""; CWD=""
_fields=$(printf '%s' "$INPUT" | jq -r '@sh "TOOL_NAME=\(.tool_name // "unknown") FILE_PATH=\(.tool_input.file_path // "") COMMAND=\(.tool_input.command // "") CWD=\(.cwd // "")"' 2>/dev/null) || _fields=""
_fields="${_fields//$'\r'/}"
[ -n "$_fields" ] && eval "$_fields"
unset _fields

log "$TOOL_NAME ${FILE_PATH:-${COMMAND:0:60}}"

# 刪除範圍（lib/rm-state-gate.sh、lib/delete-scope.sh）。逃生門出口也要先跑它：它取代的是 settings.json 的
# ask 規則，那條規則不受 TASKMODE_GATE／.suggest-mode 影響——為了關建議注入跑
# `/suggest-mode off`，不該順便關掉刪程式碼前的確認。它自己的開關是 RM_STATE_GATE。
rm_gate() {
    case "$TOOL_NAME" in Bash|PowerShell) ;; *) return 0 ;; esac
    [ -n "$COMMAND" ] || return 0
    declare -F cmd_strip_heredoc >/dev/null 2>&1 || source "$HOOK_HOME/lib/cmd-segments.sh" 2>/dev/null || true
    source "$HOOK_HOME/lib/rm-state-gate.sh" 2>/dev/null || true
    source "$HOOK_HOME/lib/delete-scope.sh" 2>/dev/null || true
    if declare -F delete_gates >/dev/null 2>&1; then
        delete_gates "$TOOL_NAME" "$COMMAND" "$CWD" "$WORK_ROOT" "$MAIN_ROOT"
    elif [ "$TOOL_NAME" = Bash ] && declare -F rm_state_gate >/dev/null 2>&1; then
        rm_state_gate "$COMMAND" "$CWD" "$WORK_ROOT" "$MAIN_ROOT"
    fi
}

# ---------- 逃生門 ----------
[ "${TASKMODE_GATE:-on}" = "off" ] && { rm_gate; exit 0; }

SUGGEST_MODE="medium"
# 讀主 checkout：/suggest-mode 是專案級設定，不該每個 worktree 各設一次
for smf in "$MAIN_CLAUDE/taskmaster-data/.suggest-mode" "$DATA_DIR/.suggest-mode"; do
    if [ -f "$smf" ]; then
        SUGGEST_MODE=$(tr -d '[:space:]' < "$smf" 2>/dev/null || echo "medium")
        [ -z "$SUGGEST_MODE" ] && SUGGEST_MODE="medium"
        break
    fi
done
[ "$SUGGEST_MODE" = "off" ] && { rm_gate; exit 0; }

# 輸出 deny 決策（reason 會回饋給主模型，讓它自我修正後重試）
deny() {
    jq -n --arg r "$1" '{
        hookSpecificOutput: {
            hookEventName: "PreToolUse",
            permissionDecision: "deny",
            permissionDecisionReason: $r
        }
    }'
    exit 0
}

# ============================================================================
# Bash／PowerShell：裸 cd 偵測（只管 Bash）＋ 四道 git 閘門（兩者都管）
#
# PowerShell 工具（Windows 沒有 Git Bash 時的 shell，tool_name 是 `PowerShell`、
# 指令同樣在 tool_input.command）以前完全不經過這裡——git 閘門只認 Bash，
# 換個工具打同一條 `git reset --hard` 就繞過了。裸 cd 檢查維持只管 Bash：
# 它擋的是 Bash tool 跨呼叫保留 CWD 這個特性，PowerShell 的 Set-Location 語法也不同。
# settings.json 的 PreToolUse matcher 要同步含 PowerShell，否則這段改了也不會被呼叫。
# ============================================================================
case "$TOOL_NAME" in Bash|PowerShell) IS_SHELL=1 ;; *) IS_SHELL=0 ;; esac
if [ "$IS_SHELL" -eq 1 ] && [ -n "$COMMAND" ]; then
    # 只擋「以 cd 開頭且整條指令沒有用 subshell/&& 收尾」的情況。
    # 允許：(cd x && y)、cd x && y、cd "$VAR" && y
    # 用內建 `[[ =~ ]]` 而不是開 grep：理由見下方 git 閘門段（每個行程 ~170ms）。
    # 任何一行以 cd 開頭都算（與以前逐行的 grep 同義）
    _cd_re=$'(^|\n)[[:space:]]*cd[[:space:]]'
    if [ "$TOOL_NAME" = "Bash" ] \
       && [[ $COMMAND =~ $_cd_re ]] \
       && ! [[ $COMMAND == *'&&'* || $COMMAND == *';'* ]]; then
        log "bare cd blocked: ${COMMAND:0:80}"
        deny "偵測到裸 cd —— Bash tool 的 CWD 會跨呼叫持續存在，這會污染後續所有相對路徑指令。

請改用以下任一方式：
  • 絕對路徑：ls \"\$CLAUDE_PROJECT_DIR/.claude/hooks/\"
  • subshell 隔離：(cd subdir && npm test)
  • 鏈式：cd subdir && npm test

若確實要長駐該目錄（使用者明確要求），設 TASKMODE_GATE=off 後重試。"
    fi

    # ---- 四道 git 閘門 ----
    #
    # 效能是這段的正確性問題，不是優化：Windows 上每開一個行程 ~170ms，四道閘門
    # 各自把指令切段一次（每次 6 個行程）再各問幾次 git，`git checkout -b` 實測
    # 12～15 秒，超過當時 10 秒的 timeout——**hook 超時，Claude Code 就放行那個工具呼叫**，
    # 閘門等於不存在。所以：
    #   ① 指令裡連 `git` 三個字都沒有 → 四道全跳過（絕大多數 Bash 呼叫）
    #   ② 切段只做一次，放在 CMD_SEGS 給四道 lib 共用（見 cmd-segments.sh 檔頭）
    #   ③ settings.json 的 timeout 調到 30 秒當安全邊際。**不要**改成「超時即擋」：
    #      機器一慢就擋下所有 Bash，比漏擋一次 git 更糟
    case "$COMMAND" in *git*) _git_gates=1 ;; *) _git_gates=0 ;; esac
    if [ "$_git_gates" -eq 1 ]; then
        source "$HOOK_HOME/lib/cmd-segments.sh" 2>/dev/null || true
        if declare -F cmd_segments >/dev/null 2>&1; then
            CMD_SEGS=$(cmd_segments "$COMMAND")
            # 沒有任何真的會執行的 git 段（例：`grep -rn "git merge" .`）→ 四道都不會命中
            [ -n "$CMD_SEGS" ] || _git_gates=0
        fi
    fi
    if [ "$_git_gates" -eq 1 ]; then
        # 合併閘門：上一次合併未經 /verify 前，不得再合併下一個。
        # 拆成 lib 是照 CLAUDE.md 的提醒——本檔已是最複雜的一支。
        source "$HOOK_HOME/lib/merge-gate.sh" 2>/dev/null || true
        if declare -F merge_gate >/dev/null 2>&1; then
            merge_gate "$COMMAND" "$DATA_DIR"
        fi

        # 分支切換閘門：站在 topic 分支上不得直接 `git checkout -b`／`git switch -c`。
        # 排在 merge-gate **之後**——「上一個合併還沒驗證」是整批工作卡在半空中，那件事
        # 該先講完。
        # 排在另外兩道 git 閘門**之前**：它們管的是 merge／reset／push／rebase，跟
        # checkout／switch 不會是同一段指令，所以純看命中的話順序無所謂。真正會撞在
        # 一起的是 `git checkout -b x && git reset --hard HEAD~1` 這種串接——那時該先
        # 講「這條分支根本不該在這裡開」，先收到「去打 backup tag」等於在指導一個
        # 不該發生的操作怎麼做得更安全。
        source "$HOOK_HOME/lib/branch-switch-gate.sh" 2>/dev/null || true
        if declare -F branch_switch_gate >/dev/null 2>&1; then
            branch_switch_gate "$COMMAND" "$WORK_ROOT" "$MAIN_CLAUDE" "$DATA_DIR"
        fi

        # --no-ff 閘門：合併本地 topic 分支必須留下 merge commit。
        # 排在 merge-gate **之後**——「上一個合併還沒驗證」是**狀態**問題，那一批
        # 工作正卡在半空中，該先講；`--no-ff` 只是這一條指令的形狀，補上旗標重打
        # 同一條就過，晚一步講不會損失任何東西。
        # 排在 git-backup-gate **之前**——`git merge` 不是 backup 閘門管的四種
        # destructive 指令，兩者實際上不會撞在同一條指令上，但把「同類的合併語意」
        # 放在一起讀比較清楚。
        source "$HOOK_HOME/lib/merge-noff-gate.sh" 2>/dev/null || true
        if declare -F merge_noff_gate >/dev/null 2>&1; then
            merge_noff_gate "$COMMAND" "$WORK_ROOT"
        fi

        # backup tag 閘門：destructive 操作前 HEAD 必須有 backup/* tag 指著。
        # 排在 merge-gate **之後**——待驗證的合併還沒處理完的話，該先講那件事；
        # 而 `git rebase` 兩道閘門都攔，先收到「上一個合併沒驗」比先收到
        # 「去打 tag」更接近使用者當下該做的事。
        source "$HOOK_HOME/lib/git-backup-gate.sh" 2>/dev/null || true
        if declare -F git_backup_gate >/dev/null 2>&1; then
            git_backup_gate "$COMMAND" "$WORK_ROOT"
        fi
    fi

    # 整套測試閘門：worktree 裡沒帶路徑的 pytest／vitest／jest 擋一次。
    # 主 checkout 不 source（零成本）；理由與判準見 lib/full-suite-gate.sh 檔頭。
    # 排在 git 閘門之後：`git rebase … && pytest` 這種串接該先講 git 那件事。
    if [ "${IN_WORKTREE:-0}" = 1 ]; then
        source "$HOOK_HOME/lib/full-suite-gate.sh" 2>/dev/null || true
        if declare -F full_suite_gate >/dev/null 2>&1; then
            full_suite_gate "$COMMAND" "$IN_WORKTREE" "$DATA_DIR"
        fi
    fi

    # 開 PR／MR 的檢查：先用內建比對篩，跟 PR、push 無關的指令不載入
    _pr_gate=0
    case "$COMMAND" in
        *git*push*) _pr_gate=1 ;;
        *gh*pr*|*glab*mr*) case "$COMMAND" in *create*|*new*) _pr_gate=1 ;; esac ;;
    esac
    if [ "$_pr_gate" = 1 ] && [ "${PR_GATE:-on}" != off ]; then
        source "$HOOK_HOME/lib/pr-gate.sh" 2>/dev/null || true
        if declare -F pr_gate >/dev/null 2>&1; then pr_gate "$TOOL_NAME" "$COMMAND" "$CWD" "$WORK_ROOT" "$MAIN_ROOT"
        else log "pr gate: lib/pr-gate.sh 載入失敗，放行"; fi
    fi

    # rm 權限排在 git 閘門、整套測試閘門與 PR 檢查之後：同一條指令裡的這些問題該先被 deny 講清楚，
    # 輪不到這裡回 allow／ask
    rm_gate

    # 一次只能輸出一個 JSON：rm_gate 有決定時已經 exit，走到這裡才印提醒
    if declare -F pr_gate_notice >/dev/null 2>&1; then pr_gate_notice; fi
fi

# 非 Write/Edit → 到此為止
case "$TOOL_NAME" in
    Write|Edit|MultiEdit) ;;
    *) exit 0 ;;
esac

[ -z "$FILE_PATH" ] && exit 0

# ============================================================================
# TTL 過期清除（先於閘門判斷，這是解互鎖的關鍵）
# ============================================================================
if [ -f "$MODE_FILE" ]; then
    now=$(date +%s)
    mtime=$(stat -c %Y "$MODE_FILE" 2>/dev/null || stat -f %m "$MODE_FILE" 2>/dev/null || echo "$now")
    age_h=$(( (now - mtime) / 3600 ))
    if [ "$age_h" -ge "$TTL_HOURS" ]; then
        rm -f "$MODE_FILE" 2>/dev/null
        log "mode expired (${age_h}h >= ${TTL_HOURS}h) — cleared"
    fi
fi

# ============================================================================
# 任務模式閘門：只攔「程式碼檔」
# ============================================================================

# 正規化成正斜線，方便比對。用 bash 內建替換：以前的 `tr '\' '/'` 是一個沒跳脫的
# 反斜線（GNU tr 會警告「不可攜」），而且每次多開一個行程。
NORM="${FILE_PATH//'\'//}"     # 樣式寫成 '\'：雙引號裡的 \\ 不會被當成反斜線

# 轉成「相對當前 checkout root」再比對排除規則。
#
# 為什麼不能用絕對路徑做子字串比對：worktree 住在 `.claude/worktrees/<name>/`，
# 所以 worktree 裡**每個**檔案的絕對路徑都含有 `/.claude/`。用 `*/.claude/*`
# 比對會把整個 worktree 的檔案都當成「模板自身設定」放行，任務模式閘門與
# 坑閘門在 worktree 裡就全部失效。（此 bug 由 tests 的 worktree 案例抓出。）
WORK_NORM="${WORK_ROOT//'\'//}"
REL_PATH="${NORM#"$WORK_NORM"/}"

if [ "$REL_PATH" != "$NORM" ]; then
    # 成功相對化 → 樣式錨定在開頭，不會被路徑中段的同名目錄誤命中
    case "$REL_PATH" in
        .claude/*) exit 0 ;;
        node_modules/*|.venv/*|venv/*|dist/*|build/*|.next/*|target/*) exit 0 ;;
        docs/*|.git/*) exit 0 ;;
    esac
    # monorepo 的巢狀依賴／產物
    case "$REL_PATH" in
        */node_modules/*|*/.venv/*|*/venv/*|*/dist/*|*/build/*|*/.next/*|*/target/*) exit 0 ;;
        */.git/*) exit 0 ;;
    esac
else
    # 檔案不在當前 checkout 內（或無法相對化）→ 退回絕對路徑比對，維持舊行為，
    # 但 worktree 內的檔案不套用 .claude 放行
    case "$NORM" in
        */.claude/worktrees/*) ;;
        */.claude/*|.claude/*) exit 0 ;;
    esac
    case "$NORM" in
        */node_modules/*|*/.venv/*|*/venv/*|*/dist/*|*/build/*|*/.next/*|*/target/*) exit 0 ;;
        */docs/*|*/.git/*) exit 0 ;;
    esac
fi

# 只有這些副檔名視為程式碼
case "$NORM" in
    *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs|*.vue|*.svelte) ;;
    *.py|*.go|*.rs|*.rb|*.php|*.java|*.kt|*.scala|*.swift|*.cs|*.ex|*.exs) ;;
    *.c|*.cc|*.cpp|*.h|*.hpp|*.sql|*.sh|*.ps1) ;;
    *) exit 0 ;;
esac

# ============================================================================
# 坑閘門：這個檔案以前踩過坑嗎
#
# 為什麼要攔而不是提示：寫這段的時候 PreToolUse 還不支援 additionalContext，
# 「提醒」在這個事件裡無法非阻斷式送達。現在官方已支援（hookSpecificOutput.additionalContext，
# 本檔「從 plan 還原任務模式」那段就是用它），但坑閘門**刻意維持 deny-once**：
# 非阻斷的提醒會跟這次編輯一起送出，模型讀到時改動已經寫下去了；擋一次才保證
# 「先讀完坑、再決定怎麼改」。同一個檔案一個 session 只會擋一次。
#
# 逃生門：PITFALL_GATE=off（或 .suggest-mode off，已於上方處理）
# ============================================================================
LEARNED_DIR="$LEARNED_ROOT/context/learned"   # 共享
SEEN_FILE="$DATA_DIR/.pitfall-seen"          # 每個 worktree 各自提醒一次

# 取 frontmatter 的純量欄位
fm_field() {
    awk -v key="$2" '
        NR==1 && $0 !~ /^---/ { exit }
        /^---[[:space:]]*$/ { fm++; if (fm==2) exit; next }
        fm==1 && index($0, key ":") == 1 {
            sub("^" key ":[[:space:]]*", "", $0)
            gsub(/^["'"'"']|["'"'"']$/, "", $0)
            print; exit
        }
    ' "$1" 2>/dev/null
}

# 取 frontmatter 的 files: 樣式（同時支援 inline ["a","b"] 與區塊 - "a" 兩種寫法）
fm_files() {
    awk '
        NR==1 && $0 !~ /^---/ { exit }
        /^---[[:space:]]*$/ { fm++; if (fm==2) exit; next }
        fm==1 {
            if (index($0, "files:") == 1) {
                rest = $0; sub(/^files:[[:space:]]*/, "", rest)
                if (rest != "") { print rest } else { inlist = 1 }
                next
            }
            if (inlist && $0 ~ /^[[:space:]]*-[[:space:]]*/) {
                sub(/^[[:space:]]*-[[:space:]]*/, "", $0); print; next
            }
            if (inlist && $0 ~ /^[^[:space:]-]/) { inlist = 0 }
        }
    ' "$1" 2>/dev/null | tr -d '[]",' | tr "'" ' '
}

pitfall_gate() {
    local target="$1"
    [ "${PITFALL_GATE:-on}" = "off" ] && return 0
    [ -d "$LEARNED_DIR" ] || return 0

    # 專案根相對路徑：learned 的 files: 用相對路徑寫，但工具給的是絕對路徑
    local root_norm rel
    root_norm=$(printf '%s' "$PROJECT_ROOT" | tr '\\' '/')
    rel="${target#"$root_norm"/}"

    local hits="" f base pat title guard symptom cause sev matched
    for f in "$LEARNED_DIR"/*.md; do
        [ -f "$f" ] || continue
        base=$(basename "$f")
        case "$base" in _*|README.md) continue ;; esac

        matched=0
        # `$(fm_files)` 靠 word splitting 拆成一個個樣式，而 `src/**/*.ts` 這種樣式在
        # 沒關 glob 時會先被展開成**當前目錄**底下的實際檔名，比對的就不是樣式了。
        # 寫法照 lib/branch-switch-gate.sh：只在原本沒關時才開關，不動呼叫端的設定。
        local restore_f=0
        case "$-" in *f*) ;; *) restore_f=1; set -f ;; esac
        for pat in $(fm_files "$f"); do
            [ -n "$pat" ] || continue
            case "$rel" in $pat) matched=1 ;; esac
            case "$target" in $pat|*/$pat) matched=1 ;; esac
            [ "$matched" -eq 1 ] && break
        done
        [ "$restore_f" -eq 1 ] && set +f
        [ "$matched" -eq 1 ] || continue

        # 同一 session 同一 (檔案, 坑) 只擋一次
        grep -qxF "$rel|$base" "$SEEN_FILE" 2>/dev/null && continue

        title=$(fm_field "$f" title);      [ -z "$title" ] && title="$base"
        guard=$(fm_field "$f" guard)
        symptom=$(fm_field "$f" symptom)
        cause=$(fm_field "$f" root-cause)
        sev=$(fm_field "$f" severity);     [ -z "$sev" ] && sev="medium"

        hits="${hits}
▸ [$sev] $title
   症狀：${symptom:-（未記錄）}
   根因：${cause:-（未記錄）}
   避法：${guard:-（未記錄）}
   全文：.claude/context/learned/$base
"
        mkdir -p "$DATA_DIR" 2>/dev/null
        printf '%s|%s\n' "$rel" "$base" >> "$SEEN_FILE" 2>/dev/null || true
    done

    [ -z "$hits" ] && return 0

    log "pitfall gate: $rel"
    deny "${RESTORE_NOTE:+$RESTORE_NOTE

}⚠️ 這個檔案以前踩過坑，先讀完再改：
${hits}
這些紀錄來自 \`.claude/context/learned/\`（本專案累積的教訓）。

請確認你的修改沒有重蹈覆轍，然後**重試同一次編輯**即可通過（同一檔案一個 session 只擋一次）。
若判斷該紀錄已過期或不再適用，改掉或刪掉那份 learned 檔，不要繞過閘門。
（完全關閉：環境變數 PITFALL_GATE=off）"
}

# ============================================================================
# 模式檔不在（或剛被 TTL 清掉）→ 先試著從進行中任務的 plan 還原
#
# 為什麼：模式檔是短命旗標，兩種情況會在任務**還沒做完**時消失——
#   - TTL 過期（預設 8h，隔夜接著做就會碰到）
#   - worktree 裡（模式檔跟著 worktree，新開的 worktree 沒有）
# 以前一律 deny、要求重新判級。而任務當初的判級**已經寫在 plan 的 frontmatter**
# （`mode:`），重新判一次是在給模型一個「這次判輕一點」的機會——變相降級，
# 而 task-mode.md 明文不允許降級。
#
# 契約（與文件線共用，勿自行改格式）：
#   `.current-task` 單行：WBS 任務 id（`13.2`）或 ad-hoc plan 檔名主幹（`adhoc-…`）
#   plan：`plans/<值>.md`，或 `plans/<值>-*.md` 的第一個（不含 archive/）
#   plan frontmatter：`mode: quick|standard|critical`
# 兩者都在**當前 checkout** 的 taskmaster-data（DATA_DIR）：`.current-task` 跟著 worktree，
# plans/ 是 git 追蹤的檔案，worktree 自然有一份。
# 讀不到、或值不是三者之一 → 照舊 deny，不猜。
# ============================================================================
RESTORE_NOTE=""
restore_mode_from_plan() {
    local task plan m
    [ -f "$DATA_DIR/.current-task" ] || return 1
    task=$(tr -d '[:space:]' < "$DATA_DIR/.current-task" 2>/dev/null) || return 1
    [ -n "$task" ] || return 1
    case "$task" in */*|*..*) return 1 ;; esac
    plan="$DATA_DIR/plans/$task.md"
    if [ ! -f "$plan" ]; then
        plan=""
        local cand
        for cand in "$DATA_DIR/plans/$task"-*.md; do
            [ -f "$cand" ] && { plan="$cand"; break; }
        done
    fi
    [ -n "$plan" ] || return 1
    m=$(fm_field "$plan" mode | tr -d '[:space:]')
    case "$m" in quick|standard|critical) ;; *) return 1 ;; esac
    mkdir -p "$DATA_DIR" 2>/dev/null || true
    printf '%s\n' "$m" > "$MODE_FILE" 2>/dev/null || return 1
    RESTORE_NOTE="已從 plan 還原任務模式 mode=$m（.current-task=$task → ${plan##*/}）。模式檔遺失通常是 TTL 過期或在新的 worktree 裡；任務的判級以 plan 為準，不重新判級。"
    log "mode restored from plan: $m ($task)"
    return 0
}

if ! { [ -f "$MODE_FILE" ] && [ -s "$MODE_FILE" ]; }; then
    restore_mode_from_plan || true
fi

# 模式已存在 → 任務模式閘門放行，但仍要過坑閘門
if [ -f "$MODE_FILE" ] && [ -s "$MODE_FILE" ]; then
    pitfall_gate "$NORM"
    # 剛從 plan 還原 → 用 additionalContext 告訴模型（不設 permissionDecision：
    # 那會連帶跳過使用者的權限提示，這裡只是要講一句話）。stderr 同步留一行給人看。
    if [ -n "$RESTORE_NOTE" ]; then
        echo "$RESTORE_NOTE" >&2
        jq -n --arg c "$RESTORE_NOTE" '{hookSpecificOutput: {hookEventName: "PreToolUse", additionalContext: $c}}' 2>/dev/null || true
    fi
    exit 0
fi

log "gate triggered: no task mode for $NORM"
deny "尚未判定任務模式，不能開始寫程式碼（rules/task-mode.md 的入口自動分級）。

請依啟發式判定並用一句話宣告理由，然後寫入模式檔再重試本次編輯：

  quick     ≤ 2 個檔，且沒動對外介面（API／路由／CLI）或資料結構（schema／migration）
  standard  超過 2 個檔 / 動到對外介面 / 新功能 / 重構
  critical  認證或授權邏輯本身 / 金流 / 安全 / migration / 核心商業邏輯

寫入方式（路徑已展開成**這個 checkout** 的模式檔；在 worktree 裡就是 worktree 那份）：
  echo standard > \"$MODE_FILE\"

判不準時往上一級靠。使用者可當場一句話否決你的判定。
（不想被攔：/suggest-mode off，或設環境變數 TASKMODE_GATE=off）"
