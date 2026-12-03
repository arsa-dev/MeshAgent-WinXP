# Builds MeshAgent (Windows service, x86) for Windows XP SP3.
# Used by the GitHub Actions workflow and for local builds (see README.md, "Building").
#
#   powershell -ExecutionPolicy Bypass -File build\build.ps1 [-OutDir dist] [-WorkDir _work] [-MeshAgentCommit <sha>]
#
# Requirements: Visual Studio 2022 (or Build Tools) with "MSVC v143 x86/x64" and a Windows 10/11 SDK, and git.
# Windows PowerShell 5.1 compatible.
param(
    [string]$OutDir = (Join-Path $PSScriptRoot '..\dist'),
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\_work'),
    [string]$MeshAgentCommit = '',
    [switch]$SkipImportCheck
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Up = Get-Content (Join-Path $Repo 'upstream.json') -Raw | ConvertFrom-Json
if (-not $MeshAgentCommit) { $MeshAgentCommit = $Up.meshagent.commit }
foreach ($d in $OutDir, $WorkDir) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null } }
$OutDir = (Resolve-Path $OutDir).Path
$WorkDir = (Resolve-Path $WorkDir).Path
$Src = Join-Path $WorkDir 'MeshAgent'

function Log([string]$m) { Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) }
function Invoke-Native([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe failed with exit code $LASTEXITCODE" }
}

# --- Visual Studio ------------------------------------------------------------------------------
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path $vswhere)) { throw 'vswhere.exe not found: install Visual Studio 2022 or its Build Tools' }
$vs = (& $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -latest -property installationPath | Select-Object -First 1)
if (-not $vs) { throw 'No Visual Studio with the MSVC x86/x64 tools was found' }
$vs = $vs.Trim()
$msbuild = Join-Path $vs 'MSBuild\Current\Bin\MSBuild.exe'
$vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars32.bat'
Log "Visual Studio: $vs"

# --- 1. Upstream source at the pinned commit -------------------------------------------------------
Log "MeshAgent $MeshAgentCommit"
if (Test-Path $Src) { Remove-Item $Src -Recurse -Force }
Invoke-Native git @('init', '-q', $Src)
Invoke-Native git @('-C', $Src, 'remote', 'add', 'origin', $Up.meshagent.repository)
Invoke-Native git @('-C', $Src, 'fetch', '-q', '--depth', '1', 'origin', $MeshAgentCommit)
Invoke-Native git @('-C', $Src, '-c', 'advice.detachedHead=false', 'checkout', '-q', 'FETCH_HEAD')
$commit = (& git -C $Src rev-parse HEAD).Trim()

# --- 2. Patches -----------------------------------------------------------------------------------
foreach ($p in (Get-ChildItem (Join-Path $Repo 'patches') -Filter '*.patch' | Sort-Object Name)) {
    Log "Patch $($p.Name)"
    Invoke-Native git @('-C', $Src, 'apply', '--whitespace=nowarn', $p.FullName)
}

# --- 3. What the upstream pre-build step does: commit header and MeshService.rc ----------------------
# Same date format as the upstream pre-build (e.g. "2026-Nov-4 14:27:01+0100")
$when = [DateTimeOffset]::Parse((& git -C $Src log -1 --format=%aI).Trim(), [Globalization.CultureInfo]::InvariantCulture)
$tz = $when.ToString('zzz', [Globalization.CultureInfo]::InvariantCulture).Replace(':', '')
$date = $when.ToString('yyyy-MMM-d HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + $tz
$commitH = Join-Path $Src 'microscript\ILibDuktape_Commit.h'
Set-Content -Path $commitH -Encoding ASCII -Value @(
    '// This file is auto-generated, any edits may be overwritten',
    "#define SOURCE_COMMIT_DATE `"$date`"",
    "#define SOURCE_COMMIT_HASH `"$commit`""
)
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Src 'meshservice\prebuild.ps1') $commitH (Join-Path $Src 'meshservice\MeshService.rc.in') (Join-Path $Src 'meshservice\MeshService.rc')
if (-not (Test-Path (Join-Path $Src 'meshservice\MeshService.rc'))) { throw 'prebuild.ps1 did not generate MeshService.rc' }

# --- 4. YY-Thunks, verified by hash -----------------------------------------------------------------
$yyZip = Join-Path $WorkDir "YY-Thunks-Objs-$($Up.yythunks.version).zip"
if (-not (Test-Path $yyZip)) {
    Log "Downloading YY-Thunks $($Up.yythunks.version)"
    Invoke-WebRequest -UseBasicParsing -OutFile $yyZip -Uri "https://github.com/Chuyu-Team/YY-Thunks/releases/download/$($Up.yythunks.version)/$($Up.yythunks.asset)"
}
$h = (Get-FileHash $yyZip -Algorithm SHA256).Hash.ToLower()
if ($h -ne $Up.yythunks.sha256) { Remove-Item $yyZip; throw "Unexpected YY-Thunks hash: $h" }
$yyDir = Join-Path $WorkDir "YY-Thunks-$($Up.yythunks.version)"
if (-not (Test-Path $yyDir)) { Expand-Archive -Path $yyZip -DestinationPath $yyDir -Force }
$yyObj = Join-Path $yyDir 'objs\x86\YY_Thunks_for_WinXP.obj'
if (-not (Test-Path $yyObj)) { throw "Missing $yyObj" }

# --- 5. MeshService Release|Win32 with build\xp.props --------------------------------------------------
Log 'Building MeshService (Release|Win32, Windows XP)'
Invoke-Native $msbuild @((Join-Path $Src 'meshservice\MeshService-2022.vcxproj'), '/nologo', '/m', '/v:minimal',
    '/p:Configuration=Release', '/p:Platform=Win32', '/p:PlatformToolset=v143', "/p:SolutionDir=$Src\",
    "/p:ForceImportAfterCppTargets=$Repo\build\xp.props", "/p:YYThunksObj=$yyObj")
$rel = Join-Path $Src 'Release'
Copy-Item (Join-Path $rel 'MeshService.exe') (Join-Path $OutDir 'meshagent-xp32.exe') -Force
Copy-Item (Join-Path $rel 'MeshService.pdb') (Join-Path $OutDir 'meshagent-xp32.pdb') -Force
Copy-Item (Join-Path $rel 'MeshService.map') (Join-Path $OutDir 'meshagent-xp32.map') -Force

# --- 6. xpcheck and the import table ----------------------------------------------------------------
$bat = Join-Path $WorkDir 'xpcheck-build.cmd'
Set-Content -Path $bat -Encoding ASCII -Value @(
    "@call `"$vcvars`" >nul",
    "cd /d `"$OutDir`"",
    "cl /nologo /O1 /MT /W3 `"$Repo\src\xpcheck.c`" /Fe:xpcheck.exe /Fo:`"$WorkDir\xpcheck.obj`" /link /SUBSYSTEM:CONSOLE,5.01 `"$yyObj`" || exit /b 1",
    "dumpbin /nologo /imports meshagent-xp32.exe > `"$WorkDir\imports.txt`" || exit /b 1",
    "dumpbin /nologo /headers meshagent-xp32.exe | findstr /i /c:`"subsystem version`""
)
Invoke-Native cmd.exe @('/c', $bat)

if (-not $SkipImportCheck) {
    # Every import must exist in the XP SP3 system DLLs (tools\xp-sp3-exports.txt). GDI+ lives in
    # WinSxS on XP, so its exports are not in that list: Gdip* are accepted.
    $xp = New-Object 'System.Collections.Generic.HashSet[string]'
    Get-Content (Join-Path $Repo 'tools\xp-sp3-exports.txt') | ForEach-Object { [void]$xp.Add($_.Trim()) }
    $imports = Get-Content (Join-Path $WorkDir 'imports.txt') | ForEach-Object { if ($_ -match '^\s+[0-9A-F]+\s+([A-Za-z_][A-Za-z0-9_]*)\s*$') { $Matches[1] } } | Sort-Object -Unique
    $missing = @($imports | Where-Object { -not $xp.Contains($_) -and $_ -notlike 'Gdip*' })
    Log ("Imports by name: {0}; missing on XP SP3: {1}" -f $imports.Count, $missing.Count)
    if ($missing.Count -gt 0) { throw ("Imports that do not exist on Windows XP SP3: " + ($missing -join ', ')) }
}

# --- 7. Install script and checksums ---------------------------------------------------------------------
Copy-Item (Join-Path $Repo 'installer\install-xp.bat') $OutDir -Force
$sums = Get-ChildItem $OutDir -File | Where-Object { $_.Name -ne 'SHA256SUMS.txt' } | Sort-Object Name |
    ForEach-Object { '{0}  {1}' -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower(), $_.Name }
Set-Content -Path (Join-Path $OutDir 'SHA256SUMS.txt') -Value $sums -Encoding ASCII
$sums | ForEach-Object { Log $_ }
Set-Content -Path (Join-Path $OutDir 'BUILDINFO.txt') -Encoding ASCII -Value @(
    "MeshAgent upstream commit: $commit ($date)",
    "YY-Thunks: $($Up.yythunks.version)",
    "Built: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss')) UTC"
)
Log 'BUILD OK'
