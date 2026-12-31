#!/bin/bash

# TaskMaster Session Start Hook
# 當 Claude Code 會話開始時自動執行
# 跨平台支援：Windows (Git Bash)、Windows WSL、macOS、Linux

# ============================================================================
# 平台檢測和兼容性設置
# ============================================================================

# 檢測操作系統平台
detect_platform() {
    local uname_output="$(uname -s)"

    # 優先檢查環境變量（更準確）
    # WSL_DISTRO_NAME 只存在於 WSL 環境
    if [ -n "$WSL_DISTRO_NAME" ]; then
        echo "wsl"
        return
    fi

    # 檢查是否在 Windows Git Bash
    # MSYSTEM 環境變量存在於 Git Bash
    if [ -n "$MSYSTEM" ]; then
        echo "windows"
        return
    fi

    # 使用 uname 判斷
    case "$uname_output" in
        MINGW*|MSYS*|CYGWIN*)
            echo "windows"
            ;;
        Linux)
            # 二次確認是否為 WSL
            if grep -qi microsoft /proc/version 2>/dev/null; then
                echo "wsl"
            else
                echo "linux"
            fi
            ;;
        Darwin)
            echo "macos"
            ;;
        *)
            echo "unknown"
            ;;
    esac
}

PLATFORM=$(detect_platform)

# Windows 兼容性：不使用 set -e，改為手動錯誤處理
# set -e 會導致在 Windows 環境下任何非零退出碼都中斷執行

# 跨平台路徑處理
# CLAUDE_PROJECT_DIR 優先（與其他 hook 一致，也讓 tests/ 能在沙箱內隔離執行）；
# 缺席時退回腳本位置推導。
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"

# SessionStart 也可能在 worktree 裡啟動（claude --worktree）。
# log 與時間紀錄集中主 checkout；短命旗標則跟著當前 checkout。
SS_INPUT=$(cat 2>/dev/null || echo '{}')
source "$SCRIPT_DIR/lib/resolve-roots.sh" 2>/dev/null || true
if declare -F resolve_roots >/dev/null 2>&1; then
    resolve_roots "$SS_INPUT"
    PROJECT_ROOT="$MAIN_ROOT"
else
    PROJECT_ROOT="${CLAUDE_PROJECT_DIR:-$(cd "$SCRIPT_DIR/../.." 2>/dev/null && pwd)}"
    MAIN_CLAUDE="$PROJECT_ROOT/.claude"; WORK_CLAUDE="$MAIN_CLAUDE"; WORK_ROOT="$PROJECT_ROOT"; IN_WORKTREE=0
fi
CLAUDE_DIR="$PROJECT_ROOT/.claude"

# 路徑驗證（所有平台）
if [ -z "$PROJECT_ROOT" ] || [ -z "$CLAUDE_DIR" ]; then
    echo "❌ 無法確定專案路徑 (Platform: $PLATFORM)" >&2
    exit 0  # 改為 exit 0，避免中斷 Claude Code
fi

# 確保 logs 目錄存在
mkdir -p "$CLAUDE_DIR/logs" 2>/dev/null

# 日誌函數（跨平台兼容、只寫檔案不污染 stdout）
log() {
    local timestamp="[$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo '????-??-?? ??:??:??')]"
    echo "$timestamp $1" >> "$CLAUDE_DIR/logs/hooks.log" 2>/dev/null || true
}

log "🪝 TaskMaster Session Start Hook 觸發 (Platform: $PLATFORM)"

# ============================================================================
# 輸出通道分流
#
# 本 hook 的 stdout 必須是單一 JSON（hookSpecificOutput.additionalContext），
# 混入裝飾性 banner 會讓 Claude Code 解析失敗。因此：
#   - 給人看的 ANSI banner → /dev/tty（直寫終端，繞過 stdout）
#   - 給模型看的指示       → 累積進 CONTEXT_NOTES，最後由 finish() 一次輸出
# 無 tty 時（CI、非互動）banner 直接丟棄，指示仍然送達。
# ============================================================================
# -c/-w 測試會誤判：Git Bash 下 /dev/tty 存在且看似可寫，但 stdin 被重導時
# 實際開啟會噴 "No such device or address"。唯一可靠的判斷是真的試寫一次。
BANNER_SINK="/dev/null"
if { printf '' > /dev/tty; } 2>/dev/null; then BANNER_SINK="/dev/tty"; fi

CONTEXT_NOTES=""
note() { CONTEXT_NOTES="${CONTEXT_NOTES}$1
"; }

banner() { echo -e "$1" > "$BANNER_SINK" 2>/dev/null || true; }

# 把 using-taskmaster skill 全文包成強制指示注入。
# 這是「主模型會不會主動委派 agent」的唯一機器保證——rules/ 是軟規則，
# 對撞 Claude Code 內建的「非必要不開 Agent」預設會輸；SessionStart 注入不會。
emit_context() {
    local skill_file="$WORK_CLAUDE/skills/using-taskmaster/SKILL.md"
    [ -f "$skill_file" ] || skill_file="$CLAUDE_DIR/skills/using-taskmaster/SKILL.md"
    local payload="" skill_body=""

    [ -f "$skill_file" ] && skill_body=$(cat "$skill_file" 2>/dev/null)

    if [ -n "$skill_body" ]; then
        payload="<EXTREMELY_IMPORTANT>
TaskMaster 專案。以下是 \`using-taskmaster\` skill 全文（其餘 skill 按需載入）：

${skill_body}
</EXTREMELY_IMPORTANT>"
    fi

    [ -n "$CONTEXT_NOTES" ] && payload="${payload}

${CONTEXT_NOTES}"

    [ -z "$payload" ] && return 0

    if command -v jq >/dev/null 2>&1; then
        jq -n --arg c "$payload" '{
            hookSpecificOutput: {
                hookEventName: "SessionStart",
                additionalContext: $c
            }
        }'
    else
        # jq 缺席時的純 bash 轉義（每個 ${s//old/new} 是一次 C 層掃描，夠快）
        local s="$payload"
        s="${s//\\/\\\\}"; s="${s//\"/\\\"}"
        s="${s//$'\n'/\\n}"; s="${s//$'\r'/\\r}"; s="${s//$'\t'/\\t}"
        printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' "$s"
    fi
}

finish() { emit_context; exit 0; }

# 依賴健檢：多個 hook（agent-monitor、handoff 注入、意圖路由、專案地圖）依賴 jq，最低要 1.7.1
JQ_INSTALL_HINT="安裝：Windows \`winget install jqlang.jq\`、macOS \`brew install jq\`、Ubuntu 24.04+ \`apt install jq\`；Debian 12／Ubuntu 22.04 以前 apt 只有 1.6，要從 https://github.com/jqlang/jq/releases 下載執行檔放進 PATH。"
if ! command -v jq >/dev/null 2>&1; then
    log "⚠️ jq 未安裝：agent 監控與 handoff 自動注入將靜默停用"
    note "⚠️ jq 未安裝（最低要求 1.7.1）— agent 監控與 handoff 自動注入會停用。$JQ_INSTALL_HINT"
else
    _jq_ver=$(jq --version 2>/dev/null)
    # 解析不出版本就不警告：寧可漏報也不誤報
    if [[ "$_jq_ver" =~ ([0-9]+)\.([0-9]+)(\.([0-9]+))? ]]; then
        _jq_n=$(( BASH_REMATCH[1] * 1000000 + BASH_REMATCH[2] * 1000 + ${BASH_REMATCH[4]:-0} ))
        if [ "$_jq_n" -lt 1007001 ]; then
            log "⚠️ jq 版本過舊：$_jq_ver（最低要求 1.7.1）"
            note "⚠️ jq 版本 $_jq_ver 太舊（最低要求 1.7.1）— hook 與專案地圖可能出錯或靜默失效。$JQ_INSTALL_HINT"
        fi
    fi
fi

# 最低要 bash 4：多支 hook 用了關聯陣列與 mapfile。本檔自己必須維持 bash 3.2 可跑，否則這段警告永遠印不出來
# BASH_VERSINFO 唯讀，測試只能靠 TM_TEST_BASH_VERSION 假裝版本
_bash_ver="${TM_TEST_BASH_VERSION:-$BASH_VERSION}"
_bash_major="${BASH_VERSINFO[0]}"
[ -n "${TM_TEST_BASH_VERSION:-}" ] && _bash_major="${TM_TEST_BASH_VERSION%%.*}"
if [ "$_bash_major" -lt 4 ] 2>/dev/null; then
    log "⚠️ bash 版本過舊：$_bash_ver（最低要求 bash 4）"
    note "⚠️ bash 版本 $_bash_ver 太舊（最低要求 bash 4）— 部分 hook 會語法錯誤或靜默失效。macOS 內建的是 3.2：\`brew install bash\` 安裝後，確認 \`command -v bash\` 解析到新版（Apple Silicon 是 \`/opt/homebrew/bin/bash\`、Intel 是 \`/usr/local/bin/bash\`），不是 \`/bin/bash\`。"
fi

# ============================================================================
# 這是不是模板 repo 本身
#
# 用在兩處：擴充維護提醒②③只在模板 repo 出現、init 提示不在模板 repo 出現。
# 判斷依據：`scripts/sync-ui-sources.sh` 在不在。gd 不裝根目錄 scripts/，
# 所以新專案一定沒有。
# 不用 CLAUDE.md、`.git` 的 remote、目錄名這類特徵：前者新專案也會有（/task-init 產生），
# 後兩者使用者可以任意改。**改 `scripts/lib/gd-engine.sh` 的受管範圍時，這裡會跟著失準。**
# 放在 CURATION_REMINDERS 逃生門外面：關掉維護提醒不該讓模板 repo 冒出 init 提示。
# ============================================================================
_IS_TEMPLATE_REPO=0
[ -f "$PROJECT_ROOT/scripts/sync-ui-sources.sh" ] && _IS_TEMPLATE_REPO=1

# 模板新版提醒：要早於下面「尚未初始化」那個 finish
if [ "$_IS_TEMPLATE_REPO" -eq 0 ] && source "$SCRIPT_DIR/lib/template-update.sh" 2>/dev/null; then
    template_update_notice "$PROJECT_ROOT"
fi

# ============================================================================
# 待收割的擴充維護工作
#
# 這兩件事都靠使用者「記得下指令」就會無限延後——而它們的時機機器判斷得出來，
# 所以由 SessionStart 提出。兩者都是提醒，不阻擋任何操作。
# 逃生門：CURATION_REMINDERS=off
# ============================================================================
if [ "${CURATION_REMINDERS:-on}" != "off" ]; then
    _DATA="$CLAUDE_DIR/taskmaster-data"

    # ① 踩過的坑還沒寫進 learned/
    #    候選由 post-bash.sh 在「連續失敗後成功」時累積——那就是踩到坑的訊號。
    _CAND="$_DATA/.learned-candidates"
    if [ -s "$_CAND" ]; then
        _N=$(grep -c . "$_CAND" 2>/dev/null || echo 0)
        note "🧠 有 ${_N} 筆「踩過的坑」候選還沒寫進 \`.claude/context/learned/\`（清單在 \`taskmaster-data/.learned-candidates\`）。這些是連續失敗後才解掉的問題——同一個坑不該踩第二次。**收尾時處理**（手上的任務做完、或 `/verify` 之前；不要為此打斷使用者剛交代的事）：讀清單、逐筆判斷值不值得留，值得的用 \`/learn\` 寫進 \`learned/\`，不值得的直接從清單刪。處理完清空該檔。"
    fi

    # ②③ 只在模板 repo 出現（判斷見上方 _IS_TEMPLATE_REPO）
    #
    # 維護 `.claude/ui/` 是模板維護者的事。用模板開出來的專案拿到的是一份快照，
    # 在那裡提醒「素材庫該更新了」只會叫使用者去改一份跟模板分岔、之後收不到更新的東西
    # ——而且 gd 不帶 taskmaster-data/，`.ui-catalog-refreshed` 必定不存在，
    # 等於每個新專案的每個 session 都會被提醒一次。

    # ② 設計走向太久沒跟上
    #    90 天：設計走向與瀏覽器支援度大約這個週期會有實質變化。
    if [ "$_IS_TEMPLATE_REPO" -eq 1 ] && [ -d "$CLAUDE_DIR/ui" ]; then
        _UIREF="$_DATA/.ui-catalog-refreshed"
        _UISTALE=0
        if [ ! -f "$_UIREF" ]; then
            _UISTALE=1; _UIAGE="從未"
        elif [ -n "$(find "$_UIREF" -mtime +90 2>/dev/null)" ]; then
            _UISTALE=1; _UIAGE="超過 90 天"
        fi
        if [ "$_UISTALE" -eq 1 ]; then
            note "🎨 UI 素材庫（\`.claude/ui/\`）的設計走向${_UIAGE}更新。**使用者若要做前端工作**，可委派 \`skill-curator\`（\`subagent_type: \"skill-curator\"\`）查一輪當前設計走向並更新——跨風格通用的規則進 \`.claude/skills/ui-style-compliance/anti-ai.md\`（動畫進同目錄的 \`motion.md\`；入口表在 \`SKILL.md\` 2.6），個別品牌改版才動那份 DESIGN.md。不做前端就忽略這條，別主動打斷使用者。"
        fi
    fi

    # ③ 上游風格庫太久沒同步
    #    看 `_sources.json` 每個「有上游」（repo 不是 null）的來源：last_synced 是 null 或超過 90 天就提醒。
    #    self-extracted 這類沒有上游的來源不算——它永遠是 null，算進去就會天天叫。
    _SRCJSON="$CLAUDE_DIR/ui/_sources.json"
    if [ "$_IS_TEMPLATE_REPO" -eq 1 ] && [ -f "$_SRCJSON" ] && command -v jq >/dev/null 2>&1; then
        _STALE_SRC=$(jq -r '
            now as $now
            | [ .sources[]? | select(.repo != null)
                | . as $s
                | (if .last_synced == null then "從未同步"
                   else (try ((($now - ((.last_synced + "T00:00:00Z") | fromdateiso8601)) / 86400) | floor)
                         catch null) as $d
                        | if $d == null then "last_synced 不是 YYYY-MM-DD"
                          elif $d > 90 then "\($d) 天前"
                          else empty end
                   end) as $age
                | "\($s.id)（\($age)）" ]
            | join("、")' "$_SRCJSON" 2>/dev/null || echo "")
        if [ -n "$_STALE_SRC" ]; then
            note "🔄 上游風格庫太久沒同步：${_STALE_SRC}。要更新時先跑 \`bash scripts/sync-ui-sources.sh\` 預覽（只列差異、不動檔案），確認後才 \`--apply\`。不做風格庫維護就忽略這條，別主動打斷使用者。"
        fi
    fi
fi

# ============================================================================
# Log 輪替：僅在 session 啟動時執行一次（避免 per-call 成本），
# 將各 log 截尾保留最後 N 行，防止無限長大拖慢 /agent-log 等查詢。
# ============================================================================
rotate_log() {
    local file="$1" max="$2" lines tmp
    [ -f "$file" ] || return 0
    lines=$(wc -l < "$file" 2>/dev/null | tr -d ' ')
    [ -z "$lines" ] && return 0
    if [ "$lines" -gt "$max" ] 2>/dev/null; then
        tmp="${file}.tmp.$$"
        if tail -n "$max" "$file" > "$tmp" 2>/dev/null; then
            mv -f "$tmp" "$file" 2>/dev/null || rm -f "$tmp" 2>/dev/null
            log "🧹 已輪替 $(basename "$file")（$lines → $max 行）"
        else
            rm -f "$tmp" 2>/dev/null
        fi
    fi
}
rotate_log "$CLAUDE_DIR/logs/agent-activity.log"   8000   # 多行/筆，約 ~570 筆
rotate_log "$CLAUDE_DIR/logs/agent-activity.jsonl" 5000   # 單行/筆
rotate_log "$CLAUDE_DIR/logs/hooks.log"            2000
rotate_log "$CLAUDE_DIR/logs/live-events.jsonl"    3000   # 單行/筆，現況分頁的事件（agent-events.sh）
rotate_log "$CLAUDE_DIR/logs/context-reports.log"  1000

# ============================================================================
# 時間追蹤：歸檔上一次 Session 的時間
# ============================================================================
TIMELOG_DIR="$CLAUDE_DIR/taskmaster-data"
SNAPSHOT_FILE="$TIMELOG_DIR/.session-snapshot"
TIMELOG_FILE="$TIMELOG_DIR/timelog.jsonl"

if [ -f "$SNAPSHOT_FILE" ]; then
    # 讀取上次 session 的快照
    snapshot=$(cat "$SNAPSHOT_FILE" 2>/dev/null)
    if [ -n "$snapshot" ] && command -v jq >/dev/null 2>&1; then
        snap_duration=$(echo "$snapshot" | jq -r '.duration_ms // 0' 2>/dev/null)
        if [ "$snap_duration" -gt 0 ] 2>/dev/null; then
            # 追加到 timelog.jsonl（不覆蓋，追加）
            echo "$snapshot" >> "$TIMELOG_FILE" 2>/dev/null
            log "⏱️ 上次 Session 時間已歸檔 (${snap_duration}ms)"
        fi
    fi
    # 清除快照
    rm -f "$SNAPSHOT_FILE" 2>/dev/null
fi

# 記錄本次 session 開始時間
mkdir -p "$TIMELOG_DIR" 2>/dev/null
date '+%H:%M' > "$TIMELOG_DIR/.session-start" 2>/dev/null

# 坑閘門的「本 session 已提示過」清單：每個 session 重新開始，
# 否則第二個 session 就不會再提醒同一個檔案的坑。
rm -f "$TIMELOG_DIR/.pitfall-seen" 2>/dev/null
rm -f "$WORK_CLAUDE/taskmaster-data/.pitfall-seen" 2>/dev/null

# ============================================================================
# 跨 session 接續：上次有沒有做到一半的任務
#
# `.current-task` 只有 /task-next、/plan 寫、/verify 清，所以它存在＝任務還沒驗收。
# 新 session 不提的話，模型會從使用者的第一句話重新開始，而不是接著做——
# 已判過的級、寫好的 plan、做到哪一階段全部要重新來。判斷得出時機的事，由這裡提出。
# 契約（與 pre-tool-use.sh 的 plan 還原同一份）：值是 WBS id 或 ad-hoc plan 檔名主幹；
# plan 是 plans/<值>.md 或 plans/<值>-*.md 的第一個；mode 先看模式檔、沒有再看 plan 的 `mode:`。
# 都在當前 checkout（WORK_CLAUDE）：worktree 裡接續的是 worktree 自己那件事。
# ============================================================================
_CT_DATA="$WORK_CLAUDE/taskmaster-data"
_CT=""
[ -f "$_CT_DATA/.current-task" ] && _CT=$(tr -d '[:space:]' < "$_CT_DATA/.current-task" 2>/dev/null)
if [ -n "$_CT" ]; then
    _CT_MODE=""
    [ -f "$_CT_DATA/.current-task-mode" ] && _CT_MODE=$(tr -d '[:space:]' < "$_CT_DATA/.current-task-mode" 2>/dev/null)
    if [ -z "$_CT_MODE" ]; then
        _CT_PLAN=""
        if [ -f "$_CT_DATA/plans/$_CT.md" ]; then
            _CT_PLAN="$_CT_DATA/plans/$_CT.md"
        else
            for _p in "$_CT_DATA/plans/$_CT"-*.md; do [ -f "$_p" ] && { _CT_PLAN="$_p"; break; }; done
        fi
        [ -n "$_CT_PLAN" ] && _CT_MODE=$(awk '
            NR==1 && $0 !~ /^---/ { exit }
            /^---[[:space:]]*$/ { fm++; if (fm==2) exit; next }
            fm==1 && /^mode:/ { sub(/^mode:[[:space:]]*/, ""); gsub(/["\047\r[:space:]]/, ""); print; exit }
        ' "$_CT_PLAN" 2>/dev/null)
    fi
    [ -n "$_CT_MODE" ] || _CT_MODE="未判級"
    _CT_SESS=$(ls -t "$CLAUDE_DIR/sessions/"*.md 2>/dev/null | head -1)
    _CT_NOTE="▶️ 進行中任務 \`$_CT\`（mode $_CT_MODE），用 \`/tdd\` 接續——不要從頭重做，也不要重新判級。"
    [ -n "$_CT_SESS" ] && _CT_NOTE="$_CT_NOTE 上次的存檔：\`${_CT_SESS#"$PROJECT_ROOT"/}\`（先讀它再動手）。"
    note "$_CT_NOTE"
fi

# ============================================================================
# 專案初始化狀態：只看 taskmaster-data/project.json
#
# 曾經用根目錄的 CLAUDE_TEMPLATE.md 當哨兵，但 /task-init 完成時會刪掉它，
# 導致「已初始化且有 WBS」那段永遠走不到；模板 repo 本身也被誤判成「未初始化的專案」。
# project.json 由 /task-init 寫入，存在＝已初始化，不需要第二個訊號。
# ============================================================================
_TM_DATA="$CLAUDE_DIR/taskmaster-data"
if [ ! -f "$_TM_DATA/project.json" ]; then
    if [ "$_IS_TEMPLATE_REPO" -eq 1 ]; then
        log "ℹ️ 模板 repo 本身，不顯示 init 提示"
        finish
    fi

    log "🚀 尚未初始化（無 project.json），提示 /task-init"

    # 顯示提示訊息（Jobs 式極簡設計）
    banner ""
    banner "\033[1;37m╭─────────────────────────────────────────────────────────────╮\033[0m"
    banner "\033[1;37m│\033[0m                                                             \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m     \033[1;97m🚀 TaskMaster Ready\033[0m                                  \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m                                                             \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m     \033[0;90mTemplate detected. Start with:\033[0m                      \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m     \033[1;36m/task-init [project-name]\033[0m                           \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m                                                             \033[1;37m│\033[0m"
    banner "\033[1;37m├─────────────────────────────────────────────────────────────┤\033[0m"
    banner "\033[1;37m│\033[0m \033[1;97mWorkflow\033[0m                                                   \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m                                                             \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m   \033[1;32m①\033[0m  \033[0;37mCollect requirements\033[0m           \033[0;90m→ Human review\033[0m    \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m   \033[1;33m②\033[0m  \033[0;37mGenerate project docs\033[0m          \033[0;90m→ Quality gate\033[0m    \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m   \033[1;36m③\033[0m  \033[0;37mStart development\033[0m              \033[0;90m→ After approval\033[0m  \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m                                                             \033[1;37m│\033[0m"
    banner "\033[1;37m╰─────────────────────────────────────────────────────────────╯\033[0m"
    banner ""

    note "📄 這是尚未初始化的 TaskMaster 專案。使用者若還沒說要做什麼，請引導他跑 \`/task-init\`。"

    finish
fi

log "ℹ️ TaskMaster 已初始化"

# ============================================================================
# 專案圖解：還沒產過（舊專案剛用 gd 更新完、剛 clone），或畫面原檔比現有的新
# （gd 帶來新版畫面）→ 在背景產生一次，使用者不用先寫 wbs／plan 才看得到圖。
# 排版函式庫另外看「輸出缺檔」：畫面原檔的修改時間不一定比輸出新。
# 常態只有幾個檔案測試（bash 內建，不開行程）。背景寫法與 post-write 的圖解觸發段相同
# （理由見那裡）；不輸出任何東西。逃生門：OVERVIEW=off；OVERVIEW_SYNC=1 改前景（測試用）
# ============================================================================
_OV_SH="$CLAUDE_DIR/scripts/overview.sh"
_OV_OUT="$_TM_DATA/overview"
if [ "${OVERVIEW:-on}" != "off" ] && [ -f "$_OV_SH" ] \
   && { [ ! -f "$_OV_OUT/data.js" ] || [ "$CLAUDE_DIR/templates/overview/index.html" -nt "$_OV_OUT/index.html" ] \
        || { [ -f "$CLAUDE_DIR/templates/overview/elk.bundled.js" ] && [ ! -f "$_OV_OUT/elk.bundled.js" ]; }; }; then
    if [ "${OVERVIEW_SYNC:-}" = "1" ]; then
        bash "$_OV_SH" "$PROJECT_ROOT" </dev/null >/dev/null 2>&1
    else
        ( nohup bash "$_OV_SH" "$PROJECT_ROOT" </dev/null >/dev/null 2>&1 & )
    fi
    log "🗺️ 專案圖解尚未產生或畫面有新版，已在背景產生"
fi

# 有 WBS 就提示接續
if [ -f "$_TM_DATA/wbs.md" ]; then
    log "📋 偵測到現有 WBS 任務清單"

    banner ""
    banner "\033[1;37m╭─────────────────────────────────────────────────────────────╮\033[0m"
    banner "\033[1;37m│\033[0m                                                             \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m     \033[1;97m📋 WBS 任務清單已載入\033[0m                              \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m                                                             \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m     \033[0;90mResume with:\033[0m                                        \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m     \033[1;36m/task-status\033[0m  查看進度                              \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m     \033[1;36m/task-next\033[0m    取得下一個任務                        \033[1;37m│\033[0m"
    banner "\033[1;37m│\033[0m                                                             \033[1;37m│\033[0m"
    banner "\033[1;37m╰─────────────────────────────────────────────────────────────╯\033[0m"
    banner ""

    note "📋 本專案已有 WBS。使用者若要繼續開發，用 \`/task-next\` 取任務，不要憑印象猜下一步。"
fi

finish
