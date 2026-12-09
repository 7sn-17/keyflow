# KeyFlow key manager — installer for Windows PowerShell.
#
# Idempotent: safe to run twice. Everything lands under $env:USERPROFILE —
# nothing system-wide, no elevation. Requires Node.js 22+.
#
# Native PowerShell only (System.Net.Http + Write-Host). One cumulative progress
# bar across every file, exactly like install.sh.

$ErrorActionPreference = 'Stop'

$Repo    = '7sn-17/keyflow'
$RootDir = Join-Path $env:USERPROFILE '.keyflow'
$BinDir  = Join-Path $RootDir 'bin'
$TmpDir  = Join-Path $RootDir 'tmp'

# ── progress bar ────────────────────────────────────────────────────────────
$UseColor = -not $env:NO_COLOR
$Ascii    = ($env:KF_ASCII -eq '1')
$BarChar  = if ($Ascii) { '=' } else { [string][char]0x2501 }   # ━
$Sep      = if ($Ascii) { '-' } else { [string][char]0x00B7 }   # ·
$Spins    = if ($Ascii) { @('|') } else { @([char]0x280B, [char]0x2819, [char]0x2839, [char]0x2838, [char]0x283C, [char]0x2834, [char]0x2826, [char]0x2827, [char]0x2807, [char]0x280F) }
$Esc      = [char]27

$script:BarTotal  = 0
$script:BarDone   = 0
$script:BarSpeed  = 0
$script:BarLastT  = 0
$script:BarLastB  = 0
$script:BarSpin   = 0
$script:BarFrameT = 0
$script:Sw        = $null

function Format-Size([double]$bytes) {
    $kb = [math]::Round($bytes / 1024)
    if ($kb -lt 1024) { return ('{0} KB' -f [int]$kb) }
    return ('{0:F1} MB' -f ($bytes / 1048576))
}

# Content-Length for one URL (0 when unknown).
function Get-RemoteSize([string]$Url) {
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = 'HEAD'
        $req.Timeout = 15000
        $resp = $req.GetResponse()
        $len = $resp.ContentLength
        $resp.Close()
        if ($len -gt 0) { return [long]$len }
    } catch { }
    return [long]0
}

# One seamless line: the same glyph for the whole bar, split only by colour.
function Show-Bar([int]$Pct, [long]$Done, [long]$Total, [double]$Speed) {
    $spin = $Spins[$script:BarSpin % $Spins.Count]
    $script:BarSpin++
    $cols = 80
    try { $w = $Host.UI.RawUI.WindowSize.Width; if ($w -and $w -gt 0) { $cols = $w } } catch { }
    $sz  = Format-Size $Done
    $tot = if ($Total -gt 0) { Format-Size $Total } else { '?' }
    $sp  = (Format-Size $Speed) + '/s'
    $prefix = "$spin  $Pct%  "
    $suffix = " $sz / $tot $Sep $sp"
    $barw = $cols - $prefix.Length - $suffix.Length - 1
    if ($barw -lt 4)  { $barw = 4 }
    if ($barw -gt 60) { $barw = 60 }
    $filled = [int][math]::Floor($Pct * $barw / 100)
    if ($filled -lt 0) { $filled = 0 }
    if ($filled -gt $barw) { $filled = $barw }
    $f = $BarChar * $filled
    $e = $BarChar * ($barw - $filled)

    Write-Host -NoNewline ("`r$Esc[K")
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

# Download $Url to $OutFile, advancing the shared cumulative bar.
function Get-OneFile([string]$Url, [string]$OutFile) {
    Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue
    $http = [System.Net.Http.HttpClient]::new()
    $resp = $http.GetAsync($Url, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
    $resp.EnsureSuccessStatusCode() | Out-Null
    $in  = $resp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
    $out = [System.IO.File]::Create($OutFile)
    $buf = New-Object byte[] 16384
    try {
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            $out.Write($buf, 0, $n)
            $script:BarDone += $n
            $ms = $script:Sw.ElapsedMilliseconds
            if (($ms - $script:BarLastT) -ge 1000) {
                $script:BarSpeed = $script:BarDone - $script:BarLastB
                $script:BarLastB = $script:BarDone
                $script:BarLastT = $ms
            }
            if ($ms -ge 150 -and ($ms - $script:BarFrameT) -ge 100) {
                $pct = if ($script:BarTotal -gt 0) { [int][math]::Floor($script:BarDone * 100 / $script:BarTotal) } else { 0 }
                if ($pct -gt 100) { $pct = 100 }
                Show-Bar $pct $script:BarDone $script:BarTotal $script:BarSpeed
                $script:BarFrameT = $ms
            }
        }
    } finally {
        $out.Close(); $in.Close(); $resp.Dispose(); $http.Dispose()
    }
}

function Install-KeyFlow {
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

    New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
    New-Item -ItemType Directory -Force -Path $RootDir | Out-Null
    New-Item -ItemType Directory -Force -Path $TmpDir  | Out-Null

    $keyUrl = "https://raw.githubusercontent.com/$Repo/main/keyflow"
    $docUrl = "https://raw.githubusercontent.com/$Repo/main/KEYFLOW.md"
    $keyTmp = Join-Path $TmpDir 'keyflow.part'
    $docTmp = Join-Path $TmpDir 'KEYFLOW.md.part'

    # one cumulative bar for both files
    $script:BarTotal  = (Get-RemoteSize $keyUrl) + (Get-RemoteSize $docUrl)
    $script:BarDone   = 0
    $script:BarSpeed  = 0
    $script:BarLastT  = 0
    $script:BarLastB  = 0
    $script:BarSpin   = 0
    $script:BarFrameT = 0
    $script:Sw        = [System.Diagnostics.Stopwatch]::StartNew()

    try {
        Get-OneFile $keyUrl $keyTmp
        Get-OneFile $docUrl $docTmp
    } catch {
        Remove-Item $keyTmp, $docTmp -Force -ErrorAction SilentlyContinue
        Write-Host ''
        Write-Host 'download failed — nothing changed'
        return
    }

    if ($script:BarTotal -le 0) { $script:BarTotal = $script:BarDone }
    Show-Bar 100 $script:BarTotal $script:BarTotal $script:BarSpeed
    Write-Host ''

    Move-Item -Force $keyTmp (Join-Path $BinDir 'keyflow')
    Move-Item -Force $docTmp (Join-Path $RootDir 'KEYFLOW.md')

    # Two wrappers, same content: the short `kf` and the tool's full name
    # `keyflow`. Drop any leftovers from the old `t` / `th-key` install.
    $wrapper = "@echo off`r`nnode ""%~dp0keyflow"" %*`r`n"
    Set-Content -Path (Join-Path $BinDir 'keyflow.cmd') -Value $wrapper -Encoding ASCII
    Set-Content -Path (Join-Path $BinDir 'kf.cmd')      -Value $wrapper -Encoding ASCII
    Remove-Item (Join-Path $BinDir 'th-key.cmd') -Force -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $BinDir 't.cmd')      -Force -ErrorAction SilentlyContinue

    # Add BinDir to the *User* PATH, once.
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $userPath) { $userPath = '' }
    $parts = $userPath -split ';' | Where-Object { $_ -ne '' }
    if ($parts -notcontains $BinDir) {
        $newPath = if ($userPath.TrimEnd(';') -eq '') { $BinDir } else { $userPath.TrimEnd(';') + ';' + $BinDir }
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    }

    Write-Host ''
    Write-Host ('  ' + [char]0x2713 + ' Installed successfully!') -ForegroundColor Green
    Write-Host ''
    Write-Host '  To use it, open a new PowerShell window and run:'
    Write-Host '    kf'
}

Install-KeyFlow