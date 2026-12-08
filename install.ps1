# Token Harbor key manager — installer for Windows PowerShell.
#
# Idempotent: safe to run twice. Everything lands under $env:USERPROFILE —
# nothing system-wide, no elevation. Requires Node.js 22+.
#
# Native PowerShell only (System.Net.Http + Write-Host). No external tools.

$ErrorActionPreference = 'Stop'

$Repo    = '7sn-17/tokenharbor-key'
$RootDir = Join-Path $env:USERPROFILE '.tokenharbor'
$BinDir  = Join-Path $RootDir 'bin'

# ── progress bar ────────────────────────────────────────────────────────────
$UseColor = -not $env:NO_COLOR
$Ascii    = ($env:TH_ASCII -eq '1')
$BarChar  = if ($Ascii) { '=' } else { [char]0x2501 }   # ━
$Sep      = if ($Ascii) { '-' } else { [char]0x00B7 }   # ·
$Spins    = if ($Ascii) { @('|') } else { @([char]0x280B, [char]0x2819, [char]0x2839, [char]0x2838, [char]0x283C, [char]0x2834, [char]0x2826, [char]0x2827, [char]0x2807, [char]0x280F) }

function Format-Size([double]$bytes) {
    $kb = [math]::Round($bytes / 1024)
    if ($kb -lt 1024) { return ('{0} KB' -f [int]$kb) }
    return ('{0:F1} MB' -f ($bytes / 1048576))
}

function Show-Bar([int]$Pct, [long]$Bytes, [long]$Total, [double]$Speed, [string]$Spin) {
    $cols = 80
    try { $w = $Host.UI.RawUI.WindowSize.Width; if ($w -and $w -gt 0) { $cols = $w } } catch {}
    $sz  = Format-Size $Bytes
    $tot = if ($Total -gt 0) { Format-Size $Total } else { '?' }
    $sp  = (Format-Size $Speed) + '/s'
    $prefix = "$Spin  $Pct%  "
    $suffix = " $sz / $tot $Sep $sp"
    $barw = $cols - $prefix.Length - $suffix.Length - 1
    if ($barw -lt 4)  { $barw = 4 }
    if ($barw -gt 60) { $barw = 60 }
    $filled = [int][math]::Floor($Pct * $barw / 100)
    if ($filled -lt 0)     { $filled = 0 }
    if ($filled -gt $barw) { $filled = $barw }
    $f = $BarChar * $filled
    $e = $BarChar * ($barw - $filled)

    Write-Host -NoNewline "`r"
    if ($UseColor) {
        Write-Host -NoNewline -ForegroundColor Cyan     $prefix
        Write-Host -NoNewline -ForegroundColor Green    $f
        Write-Host -NoNewline -ForegroundColor DarkGray $e
        Write-Host -NoNewline ' '
        Write-Host -NoNewline -ForegroundColor Yellow   "$sz / $tot"
        Write-Host -NoNewline -ForegroundColor DarkGray " $Sep "
        Write-Host -NoNewline -ForegroundColor Magenta  $sp
    } else {
        Write-Host -NoNewline ($prefix + $f + $e + ' ' + $sz + ' / ' + $tot + " $Sep " + $sp)
    }
}

function Get-FileWithBar([string]$Url, [string]$OutFile) {
    Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue
    $http = [System.Net.Http.HttpClient]::new()
    $resp = $http.GetAsync($Url, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
    $resp.EnsureSuccessStatusCode() | Out-Null

    $total = 0
    if ($resp.Content.Headers.ContentLength) { $total = [long]$resp.Content.Headers.ContentLength }

    $in  = $resp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
    $out = [System.IO.File]::Create($OutFile)
    $buf = New-Object byte[] 16384
    $bytes = [long]0; $lastBytes = [long]0; $speed = [double]0
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $lastFrame = -1000
    $spin = 0

    try {
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            $out.Write($buf, 0, $n)
            $bytes += $n
            $ms = $sw.ElapsedMilliseconds
            if ($ms -ge 1000 -and ($ms % 1000) -lt 200) {
                $speed = ($bytes - $lastBytes) * 1000.0 / [math]::Max(1, $ms - ($lastFrame))
            }
            if ($ms -ge 150 -and ($ms - $lastFrame) -ge 100) {
                $pct = if ($total -gt 0) { [int][math]::Floor($bytes * 100 / $total) } else { 0 }
                if ($pct -gt 100) { $pct = 100 }
                Show-Bar $pct $bytes $total $speed $Spins[$spin % $Spins.Count]
                $spin++
                $lastFrame = $ms
            }
        }
    } finally {
        $out.Close(); $in.Close(); $resp.Dispose(); $http.Dispose()
    }

    $finalTotal = if ($total -gt 0) { $total } else { $bytes }
    Show-Bar 100 $bytes $finalTotal $speed $Spins[0]
    Write-Host ''
    Write-Host ('  ' + [char]0x2713 + ' Download complete')
}

function Install-ThKey {
    $node = Get-Command node.exe -ErrorAction SilentlyContinue
    if (-not $node) {
        Write-Host 'Node.js 22+ is required. Download from https://nodejs.org (LTS), then re-run this installer.'
        return
    }

    $ver = (& node --version) 2>$null
    $major = 0
    if ($ver -match 'v(\d+)') { $major = [int]$Matches[1] }
    if ($major -lt 22) {
        Write-Host "Node.js 22+ required, found $ver"
        return
    }

    New-Item -ItemType Directory -Force -Path $BinDir  | Out-Null
    New-Item -ItemType Directory -Force -Path $RootDir | Out-Null

    Get-FileWithBar "https://raw.githubusercontent.com/$Repo/main/th-key"    (Join-Path $BinDir  'th-key')
    Get-FileWithBar "https://raw.githubusercontent.com/$Repo/main/TH-KEY.md" (Join-Path $RootDir 'TH-KEY.md')

    # Two wrappers, same content: `th-key` and the short `t`
    $wrapper = "@echo off`r`nnode ""%~dp0th-key"" %*`r`n"
    Set-Content -Path (Join-Path $BinDir 'th-key.cmd') -Value $wrapper -Encoding ASCII
    Set-Content -Path (Join-Path $BinDir 't.cmd')      -Value $wrapper -Encoding ASCII

    # Add BinDir to the *User* PATH, once.
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $userPath) { $userPath = '' }
    $parts = $userPath -split ';' | Where-Object { $_ -ne '' }
    if ($parts -notcontains $BinDir) {
        $newPath = if ($userPath.TrimEnd(';') -eq '') { $BinDir } else { $userPath.TrimEnd(';') + ';' + $BinDir }
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    }

    Write-Host '✓ installed · open a new PowerShell window and run: t'
}

Install-ThKey