$ErrorActionPreference = "Stop"
$Repo = "git@github.com:vedhas-k/resolve-scripting-toolkit.git"
$Base = Join-Path $env:ProgramData "Resolve Scripting Toolkit"
$SSH = Join-Path $Base "ssh"
$Runtime = Join-Path $Base "runtime"
$RepoDir = Join-Path $Base "repo"
$Key = Join-Path $SSH "id_ed25519"
$KnownHosts = Join-Path $SSH "known_hosts_443"
$ScriptRoot = Join-Path $env:ProgramData "Blackmagic Design\DaVinci Resolve\Fusion\Scripts"
$LutRoot = Join-Path $env:ProgramData "Blackmagic Design\DaVinci Resolve\Support\LUT"

$me = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($me)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

Write-Host "=== Resolve Scripting Toolkit | Windows ==="
New-Item -ItemType Directory -Force -Path $SSH,$Runtime,(Join-Path $Base "state") | Out-Null

function Find-CommandPath($Name) {
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

$Git = Find-CommandPath "git.exe"
if (-not $Git) {
    if (-not (Find-CommandPath "winget.exe")) { throw "Git is missing and winget is unavailable." }
    winget install --id Git.Git --exact --silent --accept-package-agreements --accept-source-agreements
    $Git = "C:\Program Files\Git\cmd\git.exe"
}
if (-not (Test-Path $Git)) { throw "Git could not be located." }

function Find-Python312 {
    $candidates = @(
        "C:\Program Files\Python312\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe"
    )
    foreach ($p in $candidates) { if (Test-Path $p) { return $p } }
    $py = Find-CommandPath "py.exe"
    if ($py) {
        try {
            $p = (& $py -3.12 -c "import sys; print(sys.executable)" 2>$null).Trim()
            if ($p -and (Test-Path $p)) { return $p }
        } catch {}
    }
    $python = Find-CommandPath "python.exe"
    if ($python) {
        try {
            $v = (& $python --version 2>&1)
            if ($v -match "Python 3\.12\.") { return $python }
        } catch {}
    }
    return $null
}

$Python = Find-Python312
if (-not $Python) {
    if (-not (Find-CommandPath "winget.exe")) { throw "Python 3.12 is missing and winget is unavailable." }
    winget install --id Python.Python.3.12 --exact --silent --accept-package-agreements --accept-source-agreements
    Start-Sleep -Seconds 3
    $Python = Find-Python312
}
if (-not $Python) { throw "Python 3.12 could not be located after installation." }

$sshKeygen = Join-Path $env:WINDIR "System32\OpenSSH\ssh-keygen.exe"
$sshScan = Join-Path $env:WINDIR "System32\OpenSSH\ssh-keyscan.exe"
if (-not (Test-Path $sshKeygen)) { throw "Windows OpenSSH ssh-keygen is required." }
if (-not (Test-Path $sshScan)) { throw "Windows OpenSSH ssh-keyscan is required." }
if (-not (Test-Path $Key)) {
    & $sshKeygen -t ed25519 -N "" -C "resolve-toolkit-$env:COMPUTERNAME" -f $Key
}
if (-not (Test-Path "$Key.pub")) { throw "SSH public key was not created." }
if (-not (Test-Path $KnownHosts)) {
    $knownHostsTemp = [System.IO.Path]::GetTempFileName()
    & $sshScan -p 443 -t ed25519 ssh.github.com | Out-File -Encoding ascii $knownHostsTemp
    $fingerprint = (& $sshKeygen -lf $knownHostsTemp 2>$null) -join [Environment]::NewLine
    if ($fingerprint -notmatch "SHA256:\+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU") {
        Remove-Item -Force $knownHostsTemp
        throw "GitHub SSH host fingerprint could not be verified."
    }
    Move-Item -Force $knownHostsTemp $KnownHosts
}

$env:GIT_SSH_COMMAND = 'ssh -F NUL -o HostName=ssh.github.com -p 443 -i "' + $Key + '" -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="' + $KnownHosts + '"'

Write-Host ""
Write-Host "=== ADD THIS READ-ONLY DEPLOY KEY TO GITHUB ==="
Get-Content "$Key.pub"
Write-Host "==============================================="
Write-Host "Repository: https://github.com/vedhas-k/resolve-scripting-toolkit/settings/keys"
Read-Host "Press ENTER after adding the key"

& $Git ls-remote $Repo HEAD 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { throw "GitHub SSH authentication failed. Verify the read-only deploy key." }

$here = Split-Path -Parent $PSCommandPath
Copy-Item (Join-Path $here "..\Common\resolve_toolkit_sync.py") $Runtime -Force
Copy-Item (Join-Path $here "..\Common\resolve_toolkit_watcher.py") $Runtime -Force

if (-not (Test-Path (Join-Path $RepoDir ".git"))) {
    & $Git clone --branch main --single-branch $Repo $RepoDir
} else {
    & $Git -C $RepoDir fetch origin main
    & $Git -C $RepoDir reset --hard origin/main
    & $Git -C $RepoDir clean -fd
}

& $Python (Join-Path $Runtime "resolve_toolkit_sync.py")

$TaskName = "Resolve Scripting Toolkit Sync"
$Watcher = Join-Path $Runtime "resolve_toolkit_watcher.py"
$Action = New-ScheduledTaskAction -Execute $Python -Argument "`"$Watcher`""
$Trigger = New-ScheduledTaskTrigger -AtStartup
$Principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero)
Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Principal $Principal -Settings $Settings -Force | Out-Null
Start-ScheduledTask -TaskName $TaskName

Write-Host ""
Write-Host "=== INSTALL COMPLETE ==="
Write-Host "Scripts: $ScriptRoot"
Write-Host "LUTs:    $LutRoot"
Write-Host "Sync:    startup + every Resolve close"
Write-Host "Logs:    $(Join-Path $Base 'state')"
Write-Host "Restart Resolve once so new scripts are enumerated."
