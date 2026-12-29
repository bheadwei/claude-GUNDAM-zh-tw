#!/usr/bin/env bash
# copy-template.sh — 將 claude_v2026 模板複製到新專案資料夾
# 自動排除個人設定、執行時資料、歷史紀錄等專案專屬內容
#
# 用法:
#   bash scripts/copy-template.sh /path/to/new-project
#   bash scripts/copy-template.sh ~/projects/my-app
#
# 支援: Linux、macOS、Windows Git Bash、WSL

set -euo pipefail

# ============================================================================
# 參數處理
# ============================================================================

if [ $# -lt 1 ]; then
    echo "用法: bash $0 <目標資料夾>"
    echo "範例: bash $0 /d/projects/my-new-app"
    exit 1
fi

DEST="$1"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# 禁止複製到自己
if [ "$(cd "$DEST" 2>/dev/null && pwd)" = "$SRC" ]; then
    echo "❌ 錯誤：目標資料夾不能是模板本身"
    exit 1
fi

# ============================================================================
# 目標驗證
# ============================================================================

if [ -e "$DEST" ] && [ "$(ls -A "$DEST" 2>/dev/null)" ]; then
    echo "⚠️  目標資料夾已存在且非空: $DEST"
    read -r -p "是否繼續覆蓋？[y/N] " answer
    if [[ ! "$answer" =~ ^[Yy]$ ]]; then
        echo "已取消"
        exit 0
    fi
fi

mkdir -p "$DEST"

# ============================================================================
# 排除清單
# ============================================================================

# 專案專屬資料（每個新專案都應該重建）
EXCLUDES=(
    # 使用者個人設定（含 template 開發過程累積的 permission）
    ".claude/settings.local.json"

    # 執行時產生的資料
    ".claude/taskmaster-data/"
    ".claude/qa-history/"
    ".claude/sessions/"
    ".claude/logs/"
    ".claude/worktrees/"
    ".claude/context/"
    ".claude/coordination/"

    # Git 與依賴
    ".git/"
    "node_modules/"
    ".venv/"
    "venv/"
    "__pycache__/"
    "*.pyc"

    # 環境與秘密
    ".env"
    ".env.local"
    ".mcp.json"

    # 編輯器與 OS
    ".vscode/"
    ".idea/"
    ".DS_Store"
    "Thumbs.db"

    # 暫存
    "tmp/"
    "*.tmp"
    "*.bak"

    # 模板本身的開發須知（新專案的 CLAUDE.md 由 /task-init 產生）
    "CLAUDE.md"

    # 模板開發工作目錄（不該帶到新專案）
    "workshop/"
    # 模板 repo 本機的截圖暫存（已 gitignore）；錨定根目錄，專案自己的 pic/ 不能被誤排。
    # copy-template.ps1 一樣用完整路徑 /XD
    "/pic/"
    # VS Code 擴充套件（Claude Attention）每台電腦裝一次，不隨專案走；錨定根目錄，專案自己的 tools/ 不受影響
    "/tools/"
    # Playwright MCP 沒給檔名時的截圖輸出目錄
    ".playwright-mcp/"

    # 模板自身的 CI（專案的 CI 是專案自己的事；想沿用手動複製即可）
    ".github/"

    # 根目錄 scripts/：模板自己的 copy／update／sync-ui-sources 維護腳本，新專案用不到，
    # 而且專案會有自己的 scripts/，混在一起只能手動刪。開頭的 / 錨定在根目錄——
    # 不錨定會連 .claude/scripts/（context-gc、check-counts）一起排掉。
    # session-start.sh 靠「scripts/sync-ui-sources.sh 在不在」判斷是不是模板 repo，
    # 這條排除讓新專案一定判成「不是」。copy-template.ps1 的 $excludeDirs 要一致
    "/scripts/"

    # 模板自己的測試（hook 測試、skill 壓力測試題）：只服務模板開發，專案的 workflow 用不到。
    # 錨定完整路徑：專案自己的 tests/ 與 .claude/ 其他位置的同名目錄不能被誤排。
    # copy-template.ps1 的 $excludeTestDirs、update-template.{sh,ps1} 要一致
    "/.claude/hooks/tests/"
    "/.claude/tests/"
)

# ============================================================================
# 執行複製
# ============================================================================

echo "📦 複製模板..."
echo "   來源: $SRC"
echo "   目標: $DEST"
echo ""

if command -v rsync >/dev/null 2>&1; then
    # 優先使用 rsync
    RSYNC_ARGS=(-a --info=progress2)
    for pattern in "${EXCLUDES[@]}"; do
        RSYNC_ARGS+=(--exclude="$pattern")
    done
    rsync "${RSYNC_ARGS[@]}" "$SRC/" "$DEST/"
else
    # Fallback: 在暫存區套完排除清單才複製進目標。不可以對目標依清單刪除：
    # 分不出哪些是剛複製的、哪些是目標原有的（.env、.git/、CLAUDE.md 都在清單裡）
    echo "⚠️  rsync 未安裝，使用 cp 備援方案（較慢）"
    STAGE=$(mktemp -d)
    trap 'rm -rf "${STAGE:?}"' EXIT
    cp -r "$SRC/." "$STAGE/"

    for pattern in "${EXCLUDES[@]}"; do
        p="${pattern%/}"                    # 去掉結尾斜線：find -path 比對的路徑不帶結尾 /
        if [[ "$p" == /* ]]; then
            # 開頭 / = 只錨定根目錄（與 rsync 語意一致）
            rm -rf "${STAGE:?}$p"
        elif [[ "$p" == */* ]]; then
            # 含路徑的樣式：先進 STAGE 再比對相對路徑，-path 才不會把暫存路徑裡的 [ ] * 當萬用字元
            (cd "$STAGE" && find . -path "./$p" -prune -exec rm -rf {} +)
        else
            # 純檔名 / 目錄名：任意層級比對
            find "$STAGE" -name "$p" -prune -exec rm -rf {} +
        fi
    done
    cp -r "$STAGE/." "$DEST/"
fi

# ============================================================================
# 後置處理
# ============================================================================

# 建立空的必要目錄（避免後續 hook 報錯）
mkdir -p "$DEST/.claude/logs"
mkdir -p "$DEST/.claude/taskmaster-data"

# ----------------------------------------------------------------------------
# context/ 與 coordination/ 的骨架
#
# 這兩個目錄整體被排除（裡面是本 repo 的執行產物），但它們的 README 與
# _*_TEMPLATE.md 是**模板資產**：多個 agent 的「結束後（必須）」直接指向
# context/_REPORT_TEMPLATE.md 與 coordination/handoffs/_HANDOFF_TEMPLATE.md，
# 而坑閘門（pre-tool-use.sh）需要 context/learned/ 存在才會生效。
# 只複製骨架，不帶任何實際報告或交接紀錄。
# ----------------------------------------------------------------------------
echo "🦴 建立 context/ 與 coordination/ 骨架..."
for d in decisions deployment devteam docs e2e learned planning quality security testing; do
    mkdir -p "$DEST/.claude/context/$d/_archive"
    [ -f "$DEST/.claude/context/$d/.gitkeep" ] || : > "$DEST/.claude/context/$d/.gitkeep"
done
mkdir -p "$DEST/.claude/coordination/handoffs" "$DEST/.claude/coordination/conflicts"
: > "$DEST/.claude/coordination/conflicts/.gitkeep"

# README 與範本逐檔複製（find 只挑骨架檔名，實際報告一律不帶）
while IFS= read -r f; do
    rel="${f#"$SRC"/}"
    mkdir -p "$DEST/$(dirname "$rel")"
    cp -f "$f" "$DEST/$rel" 2>/dev/null || true
done < <(find "$SRC/.claude/context" "$SRC/.claude/coordination" \
             -type f \( -name 'README.md' -o -name '_*.md' \) 2>/dev/null)

# 建立最小化的 settings.local.json
cat > "$DEST/.claude/settings.local.json" <<'EOF'
{
  "permissions": {
    "allow": []
  },
  "enableAllProjectMcpServers": true
}
EOF

# 專案地圖資料每幾秒更新，Live Server 會整頁重載：讓它忽略地圖資料夾。
# .vscode/ 在排除清單（模板自己的編輯器設定不帶過去），這份是 helper 產的；目標可能已有自己的 settings.json
# shellcheck source=lib/vscode-live-server.sh
. "$SRC/scripts/lib/vscode-live-server.sh"
echo "🖥  設定 Live Server 忽略專案地圖資料夾..."
ensure_live_server_ignore "$DEST"

# ============================================================================
# 完成訊息
# ============================================================================

echo ""
echo "✅ 模板複製完成"
echo ""
echo "下一步:"
echo "  cd \"$DEST\""
echo ""
echo "  # 1. 複製 MCP 設定範本"
echo "  cp .mcp.json.windows.example .mcp.json  # Windows"
echo "  # 或"
echo "  cp .mcp.json.linux.example .mcp.json    # Linux / macOS"
echo ""
echo "  # 2. 填入 API keys 後啟動"
echo "  claude"
echo ""
echo "  # 3. 初始化專案"
echo "  /task-init"
echo ""
