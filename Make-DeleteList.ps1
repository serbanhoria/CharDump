# Reads CharDump's saved data and writes "WoW delete list.txt" to your Desktop.
# Run with -Watch to keep it running: the text file is rewritten every time the game saves
# (on /reload, logout or exit).
param([switch]$Watch)

$ErrorActionPreference = 'Stop'

function Find-SavedFile {
    $candidates = @()
    # 1) Relative to this script: _forever_\Interface\AddOns\CharDump\Make-DeleteList.ps1
    $forever = Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
    $candidates += Get-ChildItem -Path (Join-Path $forever 'WTF\Account\*\SavedVariables\CharDump.lua') -ErrorAction SilentlyContinue
    # 2) Default install location
    $candidates += Get-ChildItem -Path 'C:\Program Files (x86)\World of Warcraft\_forever_\WTF\Account\*\SavedVariables\CharDump.lua' -ErrorAction SilentlyContinue
    $candidates | Sort-Object LastWriteTime -Descending | Select-Object -First 1
}

function Write-List($file) {
    $text = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
    $start = $text.IndexOf('CharDumpDeleteList = {')
    if ($start -lt 0) { Write-Host 'No delete list saved yet. Log in with the new CharDump, then /reload.'; return }
    $block = $text.Substring($start + 10)
    $next = [regex]::Match($block, '\n[A-Za-z_][A-Za-z0-9_]* = ')
    if ($next.Success) { $block = $block.Substring(0, $next.Index) }
    $block = 'CharDumpDe' + $block

    $out = @()
    $pos = 0
    while (($ls = $block.IndexOf('["lines"] = {', $pos)) -ge 0) {
        $chunk = @()
        foreach ($line in ($block.Substring($ls) -split "`r?`n" | Select-Object -Skip 1)) {
            if ($line -match '^\s*\},?\s*$') { break }
            if ($line -match '^\s*"((?:[^"\\]|\\.)*)"') {
                $chunk += ($Matches[1] -replace '\\"', '"' -replace '\\\\', '\')
            }
        }
        if ($out.Count -gt 0) { $out += ''; $out += ('=' * 60); $out += '' }
        $out += $chunk
        $pos = $ls + 10
    }
    if ($out.Count -eq 0) { Write-Host 'Delete list is empty. Log in, wait a few seconds, then /reload.'; return }

    $desktop = [Environment]::GetFolderPath('Desktop')
    $target = Join-Path $desktop 'WoW delete list.txt'
    $out | Set-Content -LiteralPath $target -Encoding UTF8
    Write-Host ("Wrote {0} lines to {1}" -f $out.Count, $target)
    return $target
}

$file = Find-SavedFile
if (-not $file) {
    Write-Host 'Could not find CharDump.lua in WTF\Account\...\SavedVariables. Run /chardump and /reload in game first.'
    if (-not $Watch) { Read-Host 'Press Enter to close' | Out-Null }
    exit 1
}

$target = Write-List $file
if (-not $Watch) {
    if ($target) { Start-Process notepad.exe $target }
    exit 0
}

Write-Host 'Watching for game saves (/reload, logout). Leave this window open; close it to stop.'
$last = $file.LastWriteTime
while ($true) {
    Start-Sleep -Seconds 3
    $file.Refresh()
    if ($file.LastWriteTime -ne $last) {
        $last = $file.LastWriteTime
        Start-Sleep -Milliseconds 500
        Write-List $file | Out-Null
    }
}
