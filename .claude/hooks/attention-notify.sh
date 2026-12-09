#!/bin/bash
# attention-notify.sh — Notification／Stop（同步）＋ PermissionRequest／UserPromptSubmit（async）
#
# Claude 等人時回一行 {"terminalSequence":"ESC]777;notify;<標題>;<本文>BEL"}，由 Claude Code 寫進
# 自己的 terminal，本機 VS Code 擴充套件再轉成系統通知（hook 跑在 VM 上碰不到本機視窗）。
# 設定步驟見 guides/WORKFLOW.md「需要你時的通知」。本文三句固定字串是擴充套件分類的契約，改字要同步擴充套件。
#
#   Notification permission_prompt → 標記是 ≤ 60 秒前的 q →「有問題要你回答」，否則 →「需要你確認」
#   Notification elicitation_dialog（MCP 要你輸入）→「有問題要你回答」（不看標記）
#   Stop（回合 ≥ ATTENTION_NOTIFY_MIN_SEC 秒，預設 30）→ 「做完了」
#   PermissionRequest → 只寫標記，永遠不輸出（它的輸出會被當成允許／拒絕決策）
#   UserPromptSubmit → 只寫回合起點、刪標記，永遠不輸出（它的 stdout 會被當成 context 注入）
#
# 權限確認與 AskUserQuestion 都會觸發 permission_prompt（約 6 秒後），payload 分不出來；但兩者之前都先有
# 一次帶 tool_name 的 PermissionRequest，所以它把 "<epoch> <q|p>" 覆寫進
# $MAIN_CLAUDE/taskmaster-data/.attention-perm-<session_id>，代表「最近一次等待是哪一種」。不用
# PreToolUse AskUserQuestion：真正的權限確認不會覆寫它，6 秒內答掉的問題會留下錯的 q。
# Notification 不刪標記（rm 是外部行程），Stop／UserPromptSubmit 才刪。
#
# Stop 的 payload 沒有回合時長，所以 UserPromptSubmit 把 epoch 秒寫進
# $MAIN_CLAUDE/taskmaster-data/.attention-turn-<session_id>，Stop 讀完就刪。兩個檔放 MAIN_CLAUDE 是因為
# cwd 會在回合中途跟著 cd／EnterWorktree 移動，CLAUDE_PROJECT_DIR 整個 session 不變。
#
# Notification、Stop 必須同步接線：async 時 Claude Code 不送 terminalSequence（2026-12-08 實測）。
# 不呼叫 jq、Notification 路徑零外部行程：同步 hook 會拖慢權限畫面出現，Windows 每開一個行程約 170ms。
#
# 逃生門：ATTENTION_NOTIFY=off

[ "${ATTENTION_NOTIFY:-on}" = "off" ] && exit 0

IFS= read -r -d '' INPUT
[[ $INPUT =~ \"hook_event_name\"[[:space:]]*:[[:space:]]*\"([^\"\\]*)\" ]] || exit 0
AN_EVENT=${BASH_REMATCH[1]}

case "$AN_EVENT" in
    Notification)
        [[ $INPUT =~ \"notification_type\"[[:space:]]*:[[:space:]]*\"([^\"\\]*)\" ]] || exit 0
        AN_TYPE=${BASH_REMATCH[1]}
        case "$AN_TYPE" in
            permission_prompt|elicitation_dialog) ;;
            *) exit 0 ;;
        esac ;;
    PermissionRequest|Stop|UserPromptSubmit) ;;
    *) exit 0 ;;
esac

AN_DIR=${BASH_SOURCE[0]%/*}
[ "$AN_DIR" = "${BASH_SOURCE[0]}" ] && AN_DIR=.
source "$AN_DIR/lib/resolve-roots.sh" 2>/dev/null || exit 0
resolve_roots ""

AN_SID=""
[[ $INPUT =~ \"session_id\"[[:space:]]*:[[:space:]]*\"([^\"\\]*)\" ]] && AN_SID=${BASH_REMATCH[1]//[^A-Za-z0-9_-]/}
AN_TM="$MAIN_CLAUDE/taskmaster-data"
AN_TURN="$AN_TM/.attention-turn-${AN_SID:-nosid}"
AN_PERM="$AN_TM/.attention-perm-${AN_SID:-nosid}"

an_now() {
    printf -v AN_NOW '%(%s)T' -1 2>/dev/null
    [[ $AN_NOW =~ ^[0-9]+$ ]] || AN_NOW=$(date +%s 2>/dev/null)
    [[ $AN_NOW =~ ^[0-9]+$ ]] || AN_NOW=""
}

case "$AN_EVENT" in
    PermissionRequest)
        an_now
        [ -n "$AN_NOW" ] || exit 0
        AN_KIND=p
        [[ $INPUT =~ \"tool_name\"[[:space:]]*:[[:space:]]*\"([^\"\\]*)\" ]] && [ "${BASH_REMATCH[1]}" = AskUserQuestion ] && AN_KIND=q
        [ -d "$AN_TM" ] || mkdir -p "$AN_TM" 2>/dev/null
        printf '%s %s\n' "$AN_NOW" "$AN_KIND" > "$AN_PERM" 2>/dev/null
        exit 0 ;;
    UserPromptSubmit)
        [ -f "$AN_PERM" ] && rm -f "$AN_PERM" 2>/dev/null
        an_now
        [ -n "$AN_NOW" ] || exit 0
        [ -d "$AN_TM" ] || mkdir -p "$AN_TM" 2>/dev/null
        printf '%s\n' "$AN_NOW" > "$AN_TURN" 2>/dev/null
        exit 0 ;;
    Stop)
        AN_START=""
        [ -f "$AN_TURN" ] && read -r AN_START 2>/dev/null < "$AN_TURN"
        { [ -f "$AN_TURN" ] || [ -f "$AN_PERM" ]; } && rm -f "$AN_TURN" "$AN_PERM" 2>/dev/null
        [[ $AN_START =~ ^[0-9]+$ ]] || exit 0
        an_now
        [ -n "$AN_NOW" ] || exit 0
        AN_MIN=${ATTENTION_NOTIFY_MIN_SEC:-30}
        [[ $AN_MIN =~ ^[0-9]+$ ]] || AN_MIN=30
        (( 10#$AN_START <= AN_NOW && AN_NOW - 10#$AN_START >= 10#$AN_MIN )) || exit 0
        AN_BODY="做完了" ;;
    Notification)
        AN_BODY="需要你確認"
        if [ "$AN_TYPE" = elicitation_dialog ]; then
            AN_BODY="有問題要你回答"
        elif [ -f "$AN_PERM" ]; then
            AN_MARK=""
            read -r AN_MARK 2>/dev/null < "$AN_PERM"
            AN_QRE='^([0-9]{1,12}) q$'
            if [[ $AN_MARK =~ $AN_QRE ]]; then
                AN_AT=$(( 10#${BASH_REMATCH[1]} ))
                an_now
                [ -n "$AN_NOW" ] && (( AN_AT <= AN_NOW && AN_NOW - AN_AT <= 60 )) && AN_BODY="有問題要你回答"
            fi
        fi ;;
esac

# 反斜線只在 Windows 路徑裡是分隔符；Linux 的資料夾名可以含 \
AN_NAME=$MAIN_ROOT
case "$AN_NAME" in [A-Za-z]:*|'\\'*) AN_NAME=${AN_NAME//'\'//} ;; esac
AN_NAME=${AN_NAME%/}
AN_NAME=${AN_NAME##*/}
# ; 會切斷 OSC 777 的欄位，" 與 \ 會弄壞 JSON 字串。不截長度：C locale 下按位元組截會切壞 UTF-8
AN_NAME=${AN_NAME//[[:cntrl:]\;\"\\]/}
AN_TITLE="Claude Code"
[ -n "$AN_NAME" ] && AN_TITLE="Claude Code · $AN_NAME"

printf '%s\n' "{\"terminalSequence\":\"\\u001b]777;notify;$AN_TITLE;$AN_BODY\\u0007\"}"
exit 0
