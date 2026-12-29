# ==============================================================================
# SIagent - Apostate Windows Agent Universal Installer + 2-Tier Watchdog
# ==============================================================================
# Works BOTH via:
#   1) Cloned repo:
#      powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1
#   2) One-line remote bootstrap (no git required):
#      irm https://raw.githubusercontent.com/amcisvn/SIagent/main/scripts/deploy.ps1 | iex
#
# Flags (when run with -File):
#   -Update        Force re-download latest apostate-windows-agent-x64.zip
#   -Verify        Verify running Apostate Windows Agent endpoints
#   -Stop          Stop watchdog + apostate.exe (+ managed browser child)
#   -Foreground    Run in foreground instead of detached background watchdog
#   -NoWatchdog    Run apostate.exe once without supervisor loop
#   -InstallTask   Register a per-user Windows Scheduled Task (SIagent-Apostate)
# ==============================================================================
[CmdletBinding()]
param(
    [switch]$Update,
    [switch]$Verify,
    [switch]$Stop,
    [switch]$Foreground,
    [switch]$NoWatchdog,
    [switch]$InstallTask
)

$ErrorActionPreference = 'Stop'

$DefaultHfBase  = 'https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate'
$DefaultLabBase = 'https://lab.mc.is/assets'
$DefaultMcBase  = 'https://mc.is/assets'
$MirrorPref     = if ($env:APOSTATE_MIRROR) { $env:APOSTATE_MIRROR.ToLowerInvariant() } else { 'auto' }
$BundleName     = 'apostate-windows-agent-x64.zip'
$BundleUrl      = if ($env:APOSTATE_BUNDLE_URL) { $env:APOSTATE_BUNDLE_URL } else { '' }
$InstallDir     = if ($env:APOSTATE_INSTALL_DIR) { $env:APOSTATE_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA 'SIagent\apostate-windows-agent-x64' }
$ProfileDir    = if ($env:APOSTATE_PROFILE_DIR) { $env:APOSTATE_PROFILE_DIR } else { Join-Path $env:LOCALAPPDATA 'SIagent\profile' }
$HttpPort      = if ($env:PORT) { [int]$env:PORT } else { 18980 }
$VncPort       = if ($env:APOSTATE_VNC_PORT) { [int]$env:APOSTATE_VNC_PORT } else { 15901 }
$NoVncPort     = if ($env:APOSTATE_NOVNC_PORT) { [int]$env:APOSTATE_NOVNC_PORT } else { 16080 }
$SocksPort     = if ($env:MOTION_CORE_SOCKS5_PORT) { [int]$env:MOTION_CORE_SOCKS5_PORT } else { 11085 }
$TsMode        = if ($env:APOSTATE_TS_MODE) { $env:APOSTATE_TS_MODE } else { 'auto' }
$WaitReadySec  = if ($env:APOSTATE_WAIT_READY_SEC) { [int]$env:APOSTATE_WAIT_READY_SEC } else { 30 }
$ForceUpdate   = $Update.IsPresent -or ($env:APOSTATE_FORCE_UPDATE -eq '1')
$RunForeground = $Foreground.IsPresent -or ($env:APOSTATE_FOREGROUND -eq '1')
$UseWatchdog   = (-not $NoWatchdog.IsPresent) -and ($env:APOSTATE_WATCHDOG -ne '0')

$StateDir      = Join-Path $env:LOCALAPPDATA 'SIagent'
$LogFile       = if ($env:APOSTATE_LOG_FILE) { $env:APOSTATE_LOG_FILE } else { Join-Path $StateDir 'apostate-windows.log' }
$WdPidFile     = Join-Path $StateDir 'apostate-watchdog.pid'
$WdScriptPath  = Join-Path $StateDir 'apostate-watchdog-runner.ps1'

New-Item -ItemType Directory -Force -Path $StateDir, $ProfileDir | Out-Null

function Get-HttpJson {
    param([string]$Url, [int]$TimeoutSec = 4)
    try {
        $resp = Invoke-WebRequest -UseBasicParsing -Uri $Url -TimeoutSec $TimeoutSec
        if ($resp.StatusCode -eq 200) { return $resp.Content }
    } catch {}
    return $null
}

function Detect-LivePort {
    $candidates = @($HttpPort, 18980, 18990, 8080) | Select-Object -Unique
    foreach ($p in $candidates) {
        $raw = Get-HttpJson "http://127.0.0.1:$p/api/health" 3
        if ($raw -and ($raw -match '"apostate-(linux|windows)-agent"' -or $raw -match '"browser_healthy"')) {
            return $p
        }
    }
    return $null
}

function Stop-ApostateAll {
    if (Test-Path $WdPidFile) {
        $oldWd = (Get-Content $WdPidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
        if ($oldWd -match '^\d+$' -and ([int]$oldWd -ne $PID)) {
            Stop-Process -Id ([int]$oldWd) -Force -ErrorAction SilentlyContinue
        }
        Remove-Item $WdPidFile -Force -ErrorAction SilentlyContinue
    }
    # Only terminate apostate.exe / apostate-agent-windows-x64.exe (never touch production :8790/:8796/:8797)
    Get-Process -Name 'apostate', 'apostate-agent-windows-x64' -ErrorAction SilentlyContinue | ForEach-Object {
        Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
    }
    # Close any browser child launched from our own InstallDir
    $normInst = $InstallDir.ToLowerInvariant()
    Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue | Where-Object {
        $_.ExecutablePath -and $_.ExecutablePath.ToLowerInvariant().StartsWith($normInst)
    } | ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Write-Output "[siagent-win] Stopped watchdog, apostate.exe, and managed browser."
}

function Invoke-VerifyLive {
    $script:LastVerifyOk = $false
    $p = Detect-LivePort
    if (-not $p) {
        Write-Output "[siagent-verify] FAIL: Apostate HTTP API not responding on :$HttpPort (check $LogFile)"
        if (Test-Path $LogFile) { Get-Content $LogFile -Tail 20 }
        return
    }
    $h  = Get-HttpJson "http://127.0.0.1:$p/api/health" 4
    $ah = Get-HttpJson "http://127.0.0.1:$p/aaio/v1/health" 4

    $frameSz = 0
    $frameMagic = ''
    $tmpJpg = Join-Path $env:TEMP "siagent_verify_$PID.jpg"
    try {
        Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$p/frame.jpg" -OutFile $tmpJpg -TimeoutSec 6
        if (Test-Path $tmpJpg) {
            $bytes = [System.IO.File]::ReadAllBytes($tmpJpg)
            $frameSz = $bytes.Length
            if ($bytes.Length -ge 3) {
                $frameMagic = ('{0:x2}{1:x2}{2:x2}' -f $bytes[0], $bytes[1], $bytes[2])
            }
        }
    } catch {} finally {
        Remove-Item $tmpJpg -Force -ErrorAction SilentlyContinue
    }

    $inp = 'skipped'
    try {
        $r = Invoke-WebRequest -UseBasicParsing -Method Post -Uri "http://127.0.0.1:$p/input" `
            -ContentType 'application/json' -Body '{"action":"mouse_move","x":200,"y":200}' -TimeoutSec 5
        $inp = $r.Content
    } catch {}

    $wdPid = if (Test-Path $WdPidFile) { (Get-Content $WdPidFile -ErrorAction SilentlyContinue | Select-Object -First 1) } else { 'none' }
    $cap0178 = if ($ah -and $ah -match '0178-.*compositor-screenshot-vnc-cursor') { 'PASS' } else { 'FAIL' }

    Write-Output "[siagent-verify] PORT=$p WD_PID=$wdPid"
    Write-Output "[siagent-verify] HEALTH=$h"
    Write-Output "[siagent-verify] CAP_0178=$cap0178"
    Write-Output "[siagent-verify] FRAME_JPG=${frameSz}B magic=$frameMagic"
    Write-Output "[siagent-verify] INPUT=$inp"

    if ($h -and ($h -match '"browser_healthy":true') -and ($frameMagic -eq 'ffd8ff')) {
        Write-Output "[siagent-verify] STATUS=READY"
        Write-Output "[siagent-verify] DESKTOP=http://127.0.0.1:$p/desktop"
        $script:LastVerifyOk = $true
        return
    }
    Write-Output "[siagent-verify] STATUS=STARTING_OR_DEGRADED"
    $script:LastVerifyOk = $false
}

function Detect-ZeroGpuDefault {
    if ($env:AAIO_ZERO_GPU_MODE) { return $env:AAIO_ZERO_GPU_MODE }
    try {
        $gpus = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name
        foreach ($g in $gpus) {
            if ($g -and $g -notmatch 'Basic Display|Virtual|Parsec|IDD|Remote|Hyper-V') {
                if ($g -match 'NVIDIA|GeForce|RTX|GTX|Tesla|Quadro|AMD|Radeon|Intel') {
                    return '0'
                }
            }
        }
    } catch {}
    return '1'
}

function Download-FileFast {
    param([string]$Url, [string]$OutFile)
    Remove-Item -Force $OutFile -ErrorAction SilentlyContinue
    if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        & curl.exe -fSL --retry 2 --connect-timeout 8 --max-time 240 $Url -o $OutFile
        if ($LASTEXITCODE -eq 0 -and (Test-Path $OutFile) -and ((Get-Item $OutFile).Length -gt 10000000)) {
            return $true
        }
    }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $OutFile -TimeoutSec 240
        if ((Test-Path $OutFile) -and ((Get-Item $OutFile).Length -gt 10000000)) { return $true }
    } catch {}
    Remove-Item -Force $OutFile -ErrorAction SilentlyContinue
    return $false
}

function Download-BundleWithFallback {
    param([string]$OutFile)
    $urls = @()
    if ($BundleUrl) {
        $urls += $BundleUrl
        $urls += "$DefaultLabBase/$BundleName"
        $urls += "$DefaultMcBase/$BundleName"
    } elseif ($MirrorPref -eq 'lab' -or $MirrorPref -eq 'mc') {
        $urls += "$DefaultLabBase/$BundleName"
        $urls += "$DefaultMcBase/$BundleName"
        $urls += "$DefaultHfBase/$BundleName"
    } else {
        $urls += "$DefaultHfBase/$BundleName"
        $urls += "$DefaultLabBase/$BundleName"
        $urls += "$DefaultMcBase/$BundleName"
    }
    foreach ($u in $urls) {
        Write-Output "[siagent-win] Downloading $u ..."
        if (Download-FileFast -Url $u -OutFile $OutFile) {
            Write-Output "[siagent-win] Downloaded $((Get-Item $OutFile).Length) bytes from $u"
            return $true
        }
        Write-Output "[siagent-win] Mirror failed or blocked: $u - trying next mirror..."
    }
    throw "[siagent-win] ERROR: all download mirrors failed (HF, lab.mc.is, mc.is)."
}

if ($Stop.IsPresent) {
    Stop-ApostateAll
    exit 0
}

if ($Verify.IsPresent) {
    Invoke-VerifyLive
    if ($script:LastVerifyOk) { exit 0 } else { exit 1 }
}

# --- 1. Download & Extract Windows Bundle ---
$AgentExe = Join-Path $InstallDir 'apostate.exe'
if ($ForceUpdate -and (Test-Path $InstallDir)) {
    Stop-ApostateAll
    Start-Sleep -Milliseconds 600
    Remove-Item -Recurse -Force $InstallDir -ErrorAction SilentlyContinue
}

if (-not (Test-Path $AgentExe)) {
    $parentDir = Split-Path $InstallDir -Parent
    New-Item -ItemType Directory -Force -Path $parentDir | Out-Null
    $tmpZip = Join-Path $parentDir ".apostate-windows-agent-x64.$PID.zip"
    $stageDir = Join-Path $parentDir ".apostate-win-stage.$PID"
    Remove-Item -Recurse -Force $tmpZip, $stageDir -ErrorAction SilentlyContinue

    Download-BundleWithFallback -OutFile $tmpZip

    Write-Output "[siagent-win] Extracting bundle to $InstallDir ..."
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($tmpZip, $stageDir)
    Remove-Item -Force $tmpZip -ErrorAction SilentlyContinue

    $nested = Join-Path $stageDir 'apostate-windows-agent-x64'
    if (Test-Path $InstallDir) { Remove-Item -Recurse -Force $InstallDir }
    if (Test-Path $nested) {
        Move-Item -Path $nested -Destination $InstallDir
    } else {
        Move-Item -Path $stageDir -Destination $InstallDir
    }
    Remove-Item -Recurse -Force $stageDir -ErrorAction SilentlyContinue
}

if (-not (Test-Path $AgentExe)) {
    throw "[siagent-win] ERROR: $AgentExe not found after extract."
}

$BrowserExe = if ($env:APOSTATE_BROWSER_BIN -and (Test-Path $env:APOSTATE_BROWSER_BIN)) {
    $env:APOSTATE_BROWSER_BIN
} elseif (Test-Path (Join-Path $InstallDir 'chrome.exe')) {
    Join-Path $InstallDir 'chrome.exe'
} else {
    ''
}
$ZeroGpu = Detect-ZeroGpuDefault

# --- 2. Stop previous SIagent instance cleanly (never touches production ports :8790/:8796/:8797) ---
Stop-ApostateAll
Start-Sleep -Milliseconds 400

# --- 3. Write 2-tier Watchdog Runner ---
$envBlock = @"
`$env:PORT = '$HttpPort'
`$env:APOSTATE_VNC_PORT = '$VncPort'
`$env:APOSTATE_NOVNC_PORT = '$NoVncPort'
`$env:MOTION_CORE_SOCKS5_PORT = '$SocksPort'
`$env:APOSTATE_TS_MODE = '$TsMode'
`$env:AAIO_ZERO_GPU_MODE = '$ZeroGpu'
`$env:APOSTATE_PROFILE_DIR = '$ProfileDir'
"@
if ($BrowserExe) { $envBlock += "`n`$env:APOSTATE_BROWSER_BIN = '$BrowserExe'" }
if ($env:MOTION_AGENT_ID) { $envBlock += "`n`$env:MOTION_AGENT_ID = '$($env:MOTION_AGENT_ID)'" }
if ($env:MOTION_MCP_URL) { $envBlock += "`n`$env:MOTION_MCP_URL = '$($env:MOTION_MCP_URL)'" }
if ($env:MOTION_API_KEY) { $envBlock += "`n`$env:MOTION_API_KEY = '$($env:MOTION_API_KEY)'" }
if ($env:APOSTATE_TS_AUTHKEY) { $envBlock += "`n`$env:APOSTATE_TS_AUTHKEY = '$($env:APOSTATE_TS_AUTHKEY)'" }

$wdContent = @"
`$ErrorActionPreference = 'Continue'
$envBlock
Set-Content -Path '$WdPidFile' -Value `$PID -Encoding ASCII
`$backoff = 2
while (`$true) {
    `$ts = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    Add-Content -Path '$LogFile' -Value "[`$ts] [siagent-watchdog] starting $AgentExe (PORT=$HttpPort ZERO_GPU=$ZeroGpu) ..."
    `$t0 = Get-Date
    `$p = Start-Process -FilePath '$AgentExe' -WorkingDirectory '$InstallDir' -NoNewWindow -PassThru -RedirectStandardOutput '$LogFile.out' -RedirectStandardError '$LogFile.err'
    `$p.WaitForExit()
    `$rc = `$p.ExitCode
    `$ran = [int]((Get-Date) - `$t0).TotalSeconds
    if (`$ran -ge 30) { `$backoff = 2 }
    `$ts2 = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    Add-Content -Path '$LogFile' -Value "[`$ts2] [siagent-watchdog] exited rc=`$rc uptime=`${ran}s; restarting in `${backoff}s ..."
    Start-Sleep -Seconds `$backoff
    if (`$backoff -lt 15) { `$backoff = `$backoff + 2 }
}
"@
Set-Content -Path $WdScriptPath -Value $wdContent -Encoding UTF8

# --- 4. Optional Scheduled Task registration for boot/logon persistence ---
if ($InstallTask.IsPresent) {
    $taskName = 'SIagent-Apostate-Watchdog'
    $tr = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$WdScriptPath`""
    & schtasks.exe /Create /TN $taskName /TR $tr /SC ONLOGON /F | Out-Null
    Write-Output "[siagent-win] Registered Scheduled Task: $taskName (ONLOGON)"
}

Write-Output "[siagent-win] Launching $AgentExe (PORT=$HttpPort VNC=$VncPort noVNC=$NoVncPort SOCKS5=$SocksPort ZERO_GPU=$ZeroGpu TS_MODE=$TsMode)"

if (-not $UseWatchdog) {
    Invoke-Expression $envBlock
    & $AgentExe
    exit $LASTEXITCODE
}

if ($RunForeground) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $WdScriptPath
    exit $LASTEXITCODE
}

Start-Process -FilePath 'powershell.exe' `
    -ArgumentList @('-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', $WdScriptPath) `
    -WorkingDirectory $InstallDir `
    -WindowStyle Hidden

Write-Output "[siagent-win] Detached self-healing watchdog started (log: $LogFile)"

# --- 5. Post-launch readiness verification ---
if ($WaitReadySec -gt 0) {
    for ($i = 0; $i -lt $WaitReadySec; $i++) {
        $lp = Detect-LivePort
        if ($lp) {
            $h = Get-HttpJson "http://127.0.0.1:$lp/api/health" 3
            if ($h -and ($h -match '"browser_healthy":true')) { break }
        }
        Start-Sleep -Seconds 1
    }
    Invoke-VerifyLive
}
