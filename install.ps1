# Token Harbor key manager — installer for Windows PowerShell.
#
# Idempotent: safe to run twice. Everything lands under $env:USERPROFILE —
# nothing system-wide, no elevation. Requires Node.js 22+.

$ErrorActionPreference = 'Stop'

$Repo    = '7sn-17/tokenharbor-key'
$RootDir = Join-Path $env:USERPROFILE '.tokenharbor'
$BinDir  = Join-Path $RootDir 'bin'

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

    Invoke-WebRequest -Uri "https://raw.githubusercontent.com/$Repo/main/th-key"    -OutFile (Join-Path $BinDir  'th-key')
    Invoke-WebRequest -Uri "https://raw.githubusercontent.com/$Repo/main/TH-KEY.md" -OutFile (Join-Path $RootDir 'TH-KEY.md')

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
