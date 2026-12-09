# Raises the VS Code window whose title matches a hint. All dynamic input comes from environment variables:
#   CLAUDE_ATTN_HINTS     newline-separated title hints (first hint that matches exactly one window wins)
#   CLAUDE_ATTN_CODE_PID  pid of the VS Code main process (all VS Code windows belong to it)
# Prints one JSON line last: {"ok":bool,"method":"plain|alt|none","matches":N}
# Keep this file ASCII-only: Windows PowerShell 5.1 reads BOM-less scripts as ANSI.

$ErrorActionPreference = 'Stop'

function Say([string]$text) { [Console]::Out.WriteLine($text) }

function Emit([bool]$ok, [string]$method, [int]$n, [string]$err = '') {
    $o = @{ ok = $ok; method = $method; matches = $n }
    if ($err -ne '') { $o.error = $err }
    Say ($o | ConvertTo-Json -Compress)
}

try {
    $hints = @("$env:CLAUDE_ATTN_HINTS" -split "`n" | ForEach-Object { $_.TrimEnd("`r") } | Where-Object { $_ -ne '' })
    $codePid = 0
    [void][int]::TryParse("$env:CLAUDE_ATTN_CODE_PID", [ref]$codePid)

    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class AttnU32 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    public static IntPtr[] VisibleTopLevel() {
        List<IntPtr> list = new List<IntPtr>();
        EnumWindows(delegate (IntPtr h, IntPtr l) { if (IsWindowVisible(h)) list.Add(h); return true; }, IntPtr.Zero);
        return list.ToArray();
    }
    public static string Title(IntPtr h) {
        int n = GetWindowTextLength(h);
        if (n <= 0) return "";
        StringBuilder sb = new StringBuilder(n + 1);
        GetWindowText(h, sb, sb.Capacity);
        return sb.ToString();
    }
    public static uint Pid(IntPtr h) { uint p; GetWindowThreadProcessId(h, out p); return p; }
}
"@

    # Filter by pid from EnumWindows; looking up process names through cmdlets costs about 2 seconds here
    $wins = @()
    foreach ($h in [AttnU32]::VisibleTopLevel()) {
        if ([AttnU32]::Pid($h) -ne $codePid) { continue }
        $title = [AttnU32]::Title($h)
        if ($title -eq '') { continue }
        $wins += [pscustomobject]@{ Hwnd = $h; Segments = @($title -split ' - ') }
    }

    $target = $null
    $count = 0
    foreach ($hint in $hints) {
        $m = @()
        foreach ($w in $wins) {
            foreach ($seg in $w.Segments) {
                if ([string]::Equals($seg, $hint, [StringComparison]::Ordinal)) { $m += $w; break }
            }
        }
        $count = $m.Count
        if ($count -eq 1) { $target = $m[0]; break }
    }

    if ($null -eq $target) {
        Emit $false 'none' $count
        exit 0
    }

    $h = $target.Hwnd
    if ([AttnU32]::IsIconic($h)) { [void][AttnU32]::ShowWindow($h, 9) }

    [void][AttnU32]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 150
    if ([AttnU32]::GetForegroundWindow() -eq $h) {
        Emit $true 'plain' 1
        exit 0
    }

    # Windows refuses SetForegroundWindow from a background process; a synthetic Alt press lifts that.
    # It goes to whatever is in the foreground, so it is only sent after the plain attempt failed.
    [AttnU32]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero)
    [AttnU32]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
    [void][AttnU32]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 150
    Emit ([AttnU32]::GetForegroundWindow() -eq $h) 'alt' 1
    exit 0
} catch {
    $msg = $_.Exception.GetType().Name + ': ' + $_.Exception.Message
    $msg = [regex]::Replace($msg, '[^\x20-\x7E]', '?')
    if ($msg.Length -gt 200) { $msg = $msg.Substring(0, 200) }
    Emit $false 'error' 0 $msg
    exit 0
}
