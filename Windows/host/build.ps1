[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$out = Join-Path $PSScriptRoot 'dist'
[void](New-Item -Path $out -ItemType Directory -Force)
$sources = @(Get-ChildItem (Join-Path $PSScriptRoot 'src') -Filter '*.cs' | ForEach-Object FullName)
$flags = @('/nologo', '/codepage:65001', '/platform:x64', '/optimize+', '/warnaserror+',
    '/r:System.Web.Extensions.dll', '/r:System.ServiceProcess.dll', '/r:System.Windows.Forms.dll',
    '/r:System.Drawing.dll', '/r:Microsoft.CSharp.dll')
$binary = Join-Path $out 'LinkDeskHost.exe'
& $compiler @flags "/out:$binary" @sources
if ($LASTEXITCODE -ne 0) { throw "C# compiler failed ($LASTEXITCODE)" }
Write-Output $binary
