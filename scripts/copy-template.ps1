# copy-template.ps1 — 將 claude_v2026 模板複製到新專案資料夾
# 自動排除個人設定、執行時資料、歷史紀錄等專案專屬內容
#
# 用法:
#   powershell -ExecutionPolicy Bypass -File scripts\copy-template.ps1 -Destination D:\projects\my-app
#   或
#   .\scripts\copy-template.ps1 D:\projects\my-app

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Destination
)

$ErrorActionPreference = 'Stop'

# ============================================================================
# 路徑設定
# ============================================================================

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = Resolve-Path (Join-Path $scriptRoot '..')

# 禁止複製到自己
if ((Test-Path $Destination) -and ((Resolve-Path $Destination).Path -eq $source.Path)) {
    Write-Host "❌ 錯誤：目標資料夾不能是模板本身" -ForegroundColor Red
    exit 1
}

# ============================================================================
# 目標驗證
# ============================================================================

if ((Test-Path $Destination) -and (Get-ChildItem -Path $Destination -Force | Select-Object -First 1)) {
    Write-Host "⚠️  目標資料夾已存在且非空: $Destination" -ForegroundColor Yellow
    $answer = Read-Host "是否繼續覆蓋？[y/N]"
    if ($answer -notmatch '^[Yy]$') {
        Write-Host "已取消"
        exit 0
    }
}

New-Item -ItemType Directory -Path $Destination -Force | Out-Null

# ============================================================================
# 排除清單（Robocopy 用）
# ============================================================================

$excludeDirs = @(
    '.git',
    'node_modules',
    '.venv',
    'venv',
    '__pycache__',
    '.vscode',
    '.idea',
    'tmp',
    'workshop',
    '.github',
    '.playwright-mcp',
    # .claude 子目錄
    'taskmaster-data',
    'qa-history',
    'sessions',
    'logs',
    'worktrees',
    'context',
    'coordination'
)

$excludeFiles = @(
    'CLAUDE.md',
    'settings.local.json',
    '.env',
    '.env.local',
    '.mcp.json',
    '.DS_Store',
    'Thumbs.db',
    '*.pyc',
    '*.tmp',
    '*.bak')

# ============================================================================
# 執行複製（使用 Robocopy，Windows 原生且最快）
# ============================================================================

Write-Host ""
Write-Host "📦 複製模板..." -ForegroundColor Cyan
Write-Host "   來源: $source"
Write-Host "   目標: $Destination"
Write-Host ""

# 去掉路徑結尾的反斜線，避免 "C:\path\" 的結尾 \ 跳脫掉引號
$sourcePath = $source.Path.TrimEnd('\')
$destPath = (Resolve-Path $Destination).Path.TrimEnd('\')

# 直接呼叫 robocopy（不手動加引號），由 PowerShell 處理參數引號最穩健
$robocopyArgs = @(
    $sourcePath,
    $destPath,
    '/E',           # 複製所有子目錄（含空目錄）
    '/R:1',         # 失敗重試 1 次
    '/W:1',         # 等待 1 秒
    '/NP',          # 不顯示百分比
    '/NDL',         # 不列出目錄
    '/NJH',         # 不顯示 job header
    '/NJS'          # 不顯示 job summary
)

foreach ($dir in $excludeDirs) {
    $robocopyArgs += '/XD'
    $robocopyArgs += $dir
}

# 根目錄 scripts\：模板自己的 copy／update／sync-ui-sources 維護腳本，新專案用不到，
# 而且專案會有自己的 scripts\。用完整路徑錨定在根目錄——/XD 只給名稱 'scripts'
# 會連 .claude\scripts\（context-gc、check-counts）一起排掉。
# session-start.sh 靠「scripts/sync-ui-sources.sh 在不在」判斷是不是模板 repo。
# copy-template.sh 的 EXCLUDES（"/scripts/"）要一致
$robocopyArgs += '/XD'
$robocopyArgs += (Join-Path $sourcePath 'scripts')

# 根目錄 pic\：模板 repo 本機的截圖暫存（已 gitignore）。同樣錨定根目錄，專案自己的 pic\ 不能被誤排。
# copy-template.sh 的 EXCLUDES（"/pic/"）要一致
$robocopyArgs += '/XD'
$robocopyArgs += (Join-Path $sourcePath 'pic')

# 根目錄 tools\：VS Code 擴充套件（Claude Attention）每台電腦裝一次，不隨專案走。錨定根目錄，專案自己的 tools\ 不受影響。
# copy-template.sh 的 EXCLUDES（"/tools/"）要一致
$robocopyArgs += '/XD'
$robocopyArgs += (Join-Path $sourcePath 'tools')

# 模板自己的測試（hook 測試、skill 壓力測試題）：只服務模板開發，專案用不到。
# 同樣用完整路徑錨定，'tests' 這個名字在專案其他位置也常見。
# copy-template.sh 的 EXCLUDES、update-template.{sh,ps1} 要一致
foreach ($t in @('.claude\hooks\tests', '.claude\tests')) {
    $robocopyArgs += '/XD'
    $robocopyArgs += (Join-Path $sourcePath $t)
}

foreach ($file in $excludeFiles) {
    $robocopyArgs += '/XF'
    $robocopyArgs += $file
}

# Robocopy 的 exit code：0-7 都算成功
& robocopy @robocopyArgs
$exitCode = $LASTEXITCODE
if ($exitCode -ge 8) {
    Write-Host "❌ Robocopy 失敗 (exit code: $exitCode)" -ForegroundColor Red
    exit 1
}

# ============================================================================
# 後置處理
# ============================================================================

# 建立空的必要目錄
New-Item -ItemType Directory -Path (Join-Path $Destination '.claude\logs') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $Destination '.claude\taskmaster-data') -Force | Out-Null

# ----------------------------------------------------------------------------
# context/ 與 coordination/ 骨架（與 copy-template.sh 同步，兩份必須一致）
#
# 這兩個目錄整體被 /XD 排除，但其 README 與 _*_TEMPLATE.md 是模板資產：
# agent 的「結束後（必須）」指向 context\_REPORT_TEMPLATE.md 與
# coordination\handoffs\_HANDOFF_TEMPLATE.md，且坑閘門需要 context\learned\ 存在。
# ----------------------------------------------------------------------------
Write-Host "🦴 建立 context/ 與 coordination/ 骨架..." -ForegroundColor Cyan

$contextAreas = @('decisions','deployment','devteam','docs','e2e','learned','planning','quality','security','testing')
foreach ($area in $contextAreas) {
    $areaPath = Join-Path $Destination ".claude\context\$area"
    New-Item -ItemType Directory -Path (Join-Path $areaPath '_archive') -Force | Out-Null
    $keep = Join-Path $areaPath '.gitkeep'
    if (-not (Test-Path $keep)) { New-Item -ItemType File -Path $keep | Out-Null }
}

New-Item -ItemType Directory -Path (Join-Path $Destination '.claude\coordination\handoffs') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $Destination '.claude\coordination\conflicts') -Force | Out-Null
$conflictKeep = Join-Path $Destination '.claude\coordination\conflicts\.gitkeep'
if (-not (Test-Path $conflictKeep)) { New-Item -ItemType File -Path $conflictKeep | Out-Null }

$srcRoot = $source.Path.TrimEnd('\')
foreach ($sub in @('.claude\context', '.claude\coordination')) {
    $srcSub = Join-Path $srcRoot $sub
    if (-not (Test-Path $srcSub)) { continue }
    Get-ChildItem -Path $srcSub -Recurse -File |
        Where-Object { $_.Name -eq 'README.md' -or $_.Name -like '_*.md' } |
        ForEach-Object {
            $rel = $_.FullName.Substring($srcRoot.Length).TrimStart('\')
            $target = Join-Path $Destination $rel
            New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
            Copy-Item -Path $_.FullName -Destination $target -Force
        }
}

# 建立最小化的 settings.local.json
$minimalSettings = @'
{
  "permissions": {
    "allow": []
  },
  "enableAllProjectMcpServers": true
}
'@
$minimalSettings | Set-Content -Path (Join-Path $Destination '.claude\settings.local.json') -Encoding UTF8

# 專案地圖資料每幾秒更新，Live Server 會整頁重載：讓它忽略地圖資料夾（與 copy-template.sh 一致）。
# .vscode\ 在排除清單，這份是 helper 產的；目標可能已有自己的 settings.json
. (Join-Path $srcRoot 'scripts\lib\vscode-live-server.ps1')
Write-Host "🖥  設定 Live Server 忽略專案地圖資料夾..." -ForegroundColor Cyan
Ensure-LiveServerIgnore -Root $destPath

# ============================================================================
# 完成訊息
# ============================================================================

Write-Host ""
Write-Host "✅ 模板複製完成" -ForegroundColor Green
Write-Host ""
Write-Host "下一步:"
Write-Host "  cd `"$Destination`""
Write-Host ""
Write-Host "  # 1. 複製 MCP 設定範本"
Write-Host "  cp .mcp.json.windows.example .mcp.json"
Write-Host ""
Write-Host "  # 2. 填入 API keys 後啟動"
Write-Host "  claude"
Write-Host ""
Write-Host "  # 3. 初始化專案"
Write-Host "  /task-init"
Write-Host ""
