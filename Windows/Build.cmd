@echo off
setlocal
rem Build.cmd <Qt MSVC x64 directory> <extracted LinkDesk source> <new build directory>
if "%~3"=="" goto usage
if not exist "%~f1\bin\qmake.exe" goto usage
if not exist "%~f2\moonlight-qt.pro" goto usage
if not exist "%~f2\libs\windows\lib\x64\SDL2.dll" (
  echo Extract windows-x64.zip from moonlight-qt-deps v19 into libs\windows first.
  exit /b 2
)
set "PATH=%~f1\bin;%PATH%"
set "LINKDESK_SOURCE=%~f2"
for /f "usebackq tokens=*" %%v in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "LINKDESK_VS=%%v"
if not defined LINKDESK_VS exit /b 2
call "%LINKDESK_VS%\VC\Auxiliary\Build\vcvars64.bat" || exit /b 1
if not exist "%~f3" mkdir "%~f3" || exit /b 1
pushd "%~f3" || exit /b 1
qmake "%LINKDESK_SOURCE%\moonlight-qt.pro" "CONFIG+=release" || exit /b 1
set "CL=/MP6"
nmake /NOLOGO release
set "LINKDESK_RESULT=%ERRORLEVEL%"
popd
exit /b %LINKDESK_RESULT%
:usage
echo Usage: Build.cmd ^<Qt 6.11.3 MSVC x64 directory^> ^<extracted source directory^> ^<build directory^>
exit /b 2
