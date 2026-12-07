[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $ClientExe,
    [Parameter(Mandatory)][string] $SourceRoot,
    [Parameter(Mandatory)][string] $QtBin,
    [Parameter(Mandatory)][string] $MakeNsis,
    [Parameter(Mandatory)][string] $SunshineMsi,
    [string] $AntiHookingDll,
    [string] $HostToolsExe,
    [string] $VcRuntimeDir,
    [string] $OutputDirectory = (Join-Path $PSScriptRoot 'release'),
    [string] $StageDirectory = (Join-Path ([IO.Path]::GetTempPath()) ('LinkDesk-' + [guid]::NewGuid().ToString('N'))),
    [string] $Version = '0.1.0'
)
$ErrorActionPreference = 'Stop'
if ($Version -notmatch '^\d+\.\d+\.\d+(\.\d+)?$') { throw "Invalid package version: $Version" }
$ClientExe = (Resolve-Path -LiteralPath $ClientExe).Path
$SourceRoot = (Resolve-Path -LiteralPath $SourceRoot).Path
$QtBin = (Resolve-Path -LiteralPath $QtBin).Path
$MakeNsis = (Resolve-Path -LiteralPath $MakeNsis).Path
$SunshineMsi = (Resolve-Path -LiteralPath $SunshineMsi).Path
if ((Get-FileHash -LiteralPath $SunshineMsi -Algorithm SHA256).Hash -ne '1D7FED8BEECD5889DC7FF14CF9F42D6D38F37C3066C13C6C2A5F4E91847E0CCF') {
    throw 'Sunshine MSI differs from the pinned AMD64 release v2026.914.233613.'
}
if (!$AntiHookingDll) { $AntiHookingDll = Join-Path (Split-Path $ClientExe) '..\..\AntiHooking\release\AntiHooking.dll' }
$AntiHookingDll = (Resolve-Path -LiteralPath $AntiHookingDll).Path
if (!$VcRuntimeDir) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    $runtime = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
        Where-Object { $_.Parent.Parent.Name -match '^\d+\.' } |
        Sort-Object { [version]$_.Parent.Parent.Name } -Descending | Select-Object -First 1
    if (!$runtime) { throw 'Supply -VcRuntimeDir for the redistributable Microsoft.VC*.CRT x64 directory.' }
    $VcRuntimeDir = $runtime.FullName
}
$null = Get-Item -LiteralPath (Join-Path $VcRuntimeDir 'msvcp140.dll')
$null = New-Item -ItemType Directory -Force -Path $OutputDirectory
$OutputDirectory = (Resolve-Path -LiteralPath $OutputDirectory).Path
if (Test-Path -LiteralPath $StageDirectory) { throw 'Choose a new, empty staging path.' }
$stage = (New-Item -ItemType Directory -Path $StageDirectory).FullName
$payload = (New-Item -ItemType Directory -Path (Join-Path $stage 'client')).FullName
$launcher = Join-Path $payload 'LinkDesk.exe'
Copy-Item -LiteralPath $ClientExe -Destination $launcher
Copy-Item -LiteralPath $AntiHookingDll -Destination $payload
Copy-Item -Path "$SourceRoot\libs\windows\lib\x64\*.dll" -Destination $payload
Copy-Item -LiteralPath "$SourceRoot\app\SDL_GameControllerDB\gamecontrollerdb.txt" -Destination $payload
Copy-Item -Path "$VcRuntimeDir\*.dll" -Destination $payload

$arguments = @('--dir', $payload, '--release', '--qmldir', "$SourceRoot\app\gui",
    '--no-compiler-runtime', '--no-opengl-sw', '--no-sql', '--no-system-d3d-compiler',
    '--no-system-dxc-compiler', '--no-ffmpeg', '--skip-plugin-types', 'qmltooling,generic')
$originalPath = $env:PATH
try {
    $env:PATH = "$QtBin;$originalPath"
    & "$QtBin\windeployqt.exe" @arguments $launcher
    if ($LASTEXITCODE) { throw "windeployqt exited with $LASTEXITCODE" }
} finally { $env:PATH = $originalPath }
foreach ($required in 'Qt6Quick.dll','Qt6Qml.dll','platforms\qwindows.dll','qml\QtQuick\Controls\qmldir','SDL2.dll','AntiHooking.dll') {
    $null = Get-Item -LiteralPath (Join-Path $payload $required)
}

$licenses = (New-Item -ItemType Directory -Path (Join-Path $payload 'licenses')).FullName
Copy-Item -Path "$PSScriptRoot\installer\licenses\*" -Destination $licenses
$sbom = (New-Item -ItemType Directory -Path (Join-Path $licenses 'Qt-SBOM')).FullName
Copy-Item -Path "$QtBin\..\sbom\*.cdx.json" -Destination $sbom
foreach ($entry in @{
    'Moonlight-Qt.txt'='LICENSE'; 'Moonlight-Common-C.txt'='moonlight-common-c\moonlight-common-c\LICENSE.txt';
    'SDL-GameControllerDB.txt'='app\SDL_GameControllerDB\LICENSE'; 'qmdnsengine.txt'='qmdnsengine\qmdnsengine\LICENSE.txt';
    'h264bitstream.txt'='h264bitstream\LICENSE'; 'enet.txt'='moonlight-common-c\moonlight-common-c\enet\LICENSE';
    'nanors.txt'='moonlight-common-c\moonlight-common-c\nanors\LICENSE'
}.GetEnumerator()) {
    Copy-Item -LiteralPath (Join-Path $SourceRoot $entry.Value) -Destination (Join-Path $licenses $entry.Key)
}

# Remove only package-owned files on uninstall. User files in this directory survive.
$manifest = Join-Path $stage 'uninstall-files.nsh'
$manifestLines = @(
    foreach ($file in Get-ChildItem -LiteralPath $payload -Recurse -File) {
        'Delete "$INSTDIR\' + $file.FullName.Substring($payload.Length + 1).Replace('$','$$') + '"'
    }
    foreach ($dir in Get-ChildItem -LiteralPath $payload -Recurse -Directory | Sort-Object { $_.FullName.Length } -Descending) {
        'RMDir "$INSTDIR\' + $dir.FullName.Substring($payload.Length + 1).Replace('$','$$') + '"'
    }
)
[IO.File]::WriteAllLines($manifest, [string[]]$manifestLines, [Text.UTF8Encoding]::new($true))
$name = "LinkDesk-$Version-Windows-x64"
$installer = Join-Path $stage "$name-Setup.exe"
$hostToolsArguments = @()
if ($HostToolsExe) {
    $hostToolsPath = (Resolve-Path -LiteralPath $HostToolsExe).Path
    $hostToolsArguments += "/DHOST_TOOLS_EXE=$hostToolsPath"
}
& $MakeNsis /V2 /INPUTCHARSET UTF8 @hostToolsArguments "/DAPP_VERSION=$Version" "/DINSTALLER=$installer" "/DPAYLOAD=$payload" "/DHOST_MSI=$SunshineMsi" "/DDELETE_MANIFEST=$manifest" (Join-Path $PSScriptRoot 'installer\LinkDesk.nsi')
if ($LASTEXITCODE) { throw "NSIS exited with $LASTEXITCODE" }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = Join-Path $stage "$name.zip"
[IO.Compression.ZipFile]::CreateFromDirectory($payload, $zip)
foreach ($artifact in $installer, $zip) {
    Copy-Item -LiteralPath $artifact -Destination $OutputDirectory -Force
    Get-FileHash -LiteralPath (Join-Path $OutputDirectory (Split-Path -Leaf $artifact)) -Algorithm SHA256
}
Write-Host "Deployed client: $launcher"
