#!/bin/bash
# attention-notify.sh — Notification／Stop／UserPromptSubmit
#
# Claude 等人時回一行 {"terminalSequence":"ESC]777;notify;<標題>;<本文>BEL"}，由 Claude Code 寫進
# 自己的 terminal，本機 VS Code 擴充套件再轉成系統通知（hook 跑在 VM 上碰不到本機視窗）。
# 設定步驟見 guides/WORKFLOW.md「需要你時的通知」。
#
#   Notification permission_prompt／elicitation_dialog → 「需要你回應」
#   （AskUserQuestion 約 6 秒沒回答也會觸發 permission_prompt，所以不接 PreToolUse）
#   Stop（回合 ≥ ATTENTION_NOTIFY_MIN_SEC 秒，預設 30）→ 「做完了」
#   UserPromptSubmit → 只寫回合起點，永遠不輸出（它的 stdout 會被當成 context 注入）
#
# Stop 的 payload 沒有回合時長，所以 UserPromptSubmit 把 epoch 秒寫進
# $MAIN_CLAUDE/taskmaster-data/.attention-turn-<session_id>，Stop 讀完就刪。放 MAIN_CLAUDE 是因為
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
        case "${BASH_REMATCH[1]}" in
            permission_prompt|elicitation_dialog) AN_BODY="需要你回應" ;;
            *) exit 0 ;;
        esac ;;
    Stop|UserPromptSubmit) ;;
    *) exit 0 ;;
esac

AN_DIR=${BASH_SOURCE[0]%/*}
[ "$AN_DIR" = "${BASH_SOURCE[0]}" ] && AN_DIR=.
source "$AN_DIR/lib/resolve-roots.sh" 2>/dev/null || exit 0
resolve_roots ""

if [ "$AN_EVENT" != Notification ]; then
    AN_SID=""
    [[ $INPUT =~ \"session_id\"[[:space:]]*:[[:space:]]*\"([^\"\\]*)\" ]] && AN_SID=${BASH_REMATCH[1]//[^A-Za-z0-9_-]/}
    AN_TURN="$MAIN_CLAUDE/taskmaster-data/.attention-turn-${AN_SID:-nosid}"
    printf -v AN_NOW '%(%s)T' -1 2>/dev/null
    [[ $AN_NOW =~ ^[0-9]+$ ]] || AN_NOW=$(date +%s 2>/dev/null)
    [[ $AN_NOW =~ ^[0-9]+$ ]] || exit 0

    if [ "$AN_EVENT" = UserPromptSubmit ]; then
        [ -d "$MAIN_CLAUDE/taskmaster-data" ] || mkdir -p "$MAIN_CLAUDE/taskmaster-data" 2>/dev/null
        printf '%s\n' "$AN_NOW" > "$AN_TURN" 2>/dev/null
        exit 0
    fi

    [ -f "$AN_TURN" ] || exit 0
    AN_START=""
    read -r AN_START < "$AN_TURN"
    rm -f "$AN_TURN" 2>/dev/null
    AN_MIN=${ATTENTION_NOTIFY_MIN_SEC:-30}
    [[ $AN_MIN =~ ^[0-9]+$ ]] || AN_MIN=30
    [[ $AN_START =~ ^[0-9]+$ ]] || exit 0
    (( 10#$AN_START <= AN_NOW && AN_NOW - 10#$AN_START >= 10#$AN_MIN )) || exit 0
    AN_BODY="做完了"
fi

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
