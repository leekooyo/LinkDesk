Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"

Name "LinkDesk"
OutFile "${INSTALLER}"
InstallDir "$LOCALAPPDATA\Programs\LinkDesk"
RequestExecutionLevel user
SetCompressor zlib
ShowInstDetails show
ShowUninstDetails show

!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkDesk"
!define SUNSHINE_PRODUCT "{F4B3C08C-F867-4367-9465-6DAB091E5FB6}"
!define SUNSHINE_UPGRADE "{512A3D1B-BE16-401B-A0D1-59BBA3942FB8}"
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"
!insertmacro MUI_LANGUAGE "English"

Section "LinkDesk 客户端" Client
  SectionIn RO
  SetOutPath "$INSTDIR"
  File /r "${PAYLOAD}\*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\LinkDesk.lnk" "$INSTDIR\LinkDesk.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "LinkDesk"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\LinkDesk.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
SectionEnd

Section /o "Sunshine 被控服务（已有服务将继续使用）" Host
  Call DetectHost
  Pop $0
  ${If} $0 == 1
    DetailPrint "已找到本机 Sunshine，保留现有安装及配对。"
  ${Else}
    InitPluginsDir
    SetOutPath "$PLUGINSDIR"
    File /oname=SunshineHost.msi "${HOST_MSI}"
    ClearErrors
    ExecWait '"$SYSDIR\msiexec.exe" /i "$PLUGINSDIR\SunshineHost.msi" /norestart' $0
    IfErrors host_failed
    ${If} $0 == 0
    ${OrIf} $0 == 3010
    ${OrIf} $0 == 1641
      ${If} $0 != 0
        SetRebootFlag true
      ${EndIf}
      WriteRegStr HKCU "${UNINSTALL_KEY}" "InstalledHostProduct" "${SUNSHINE_PRODUCT}"
    ${Else}
      host_failed:
      MessageBox MB_OK|MB_ICONEXCLAMATION "Sunshine 未完成安装（$0）。LinkDesk 客户端已安装。可重新运行安装器以安装被控服务。" /SD IDOK
      SetErrorLevel 1
    ${EndIf}
  ${EndIf}
SectionEnd

!ifdef HOST_TOOLS_EXE
Section /o "轻连被控端 · 设备授权与状态查询" HostTools
  SetOutPath "$INSTDIR\Host"
  File /oname=LinkDeskHost.exe "${HOST_TOOLS_EXE}"
  CreateShortcut "$SMPROGRAMS\轻连被控端.lnk" "$INSTDIR\Host\LinkDeskHost.exe"
SectionEnd
!endif

Function DetectHost
  ; The service is authoritative even when it has been stopped.
  ReadRegStr $0 HKLM "SYSTEM\CurrentControlSet\Services\SunshineService" "ImagePath"
  ${If} $0 != ""
    Goto found
  ${EndIf}
  System::Call 'msi::MsiEnumRelatedProductsW(w "${SUNSHINE_UPGRADE}", i 0, i 0, w .r1) i.r0'
  ${If} $0 == 0
    Goto found
  ${EndIf}
  IfFileExists "$PROGRAMFILES64\Sunshine\sunshine.exe" found
  nsExec::ExecToStack '"$SYSDIR\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "if (Get-Process -Name sunshine -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"'
  Pop $0
  Pop $1
  ${If} $0 == 0
    Goto found
  ${EndIf}
  Push 0
  Return
  found:
  Push 1
FunctionEnd

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "此安装包适用于 64 位 Windows。" /SD IDOK
    Abort
  ${EndIf}
  SetRegView 64
  !ifdef HOST_TOOLS_EXE
  IfFileExists "$INSTDIR\Host\LinkDeskHost.exe" 0 +2
    SectionSetFlags ${HostTools} ${SF_SELECTED}
  !endif
  Call DetectHost
  Pop $0
  ${If} $0 == 1
    SectionSetText ${Host} "Sunshine 已安装（复用现有宿主）"
    SectionSetFlags ${Host} ${SF_RO}
  ${EndIf}
FunctionEnd

Section "Uninstall"
  SetRegView 64
  ReadRegStr $0 HKCU "${UNINSTALL_KEY}" "InstalledHostProduct"
  ${If} $0 == "${SUNSHINE_PRODUCT}"
    System::Call 'msi::MsiQueryProductStateW(w "${SUNSHINE_PRODUCT}") i.r0'
    ${If} $0 == 5
      MessageBox MB_YESNO|MB_DEFBUTTON2|MB_ICONQUESTION "同时卸载由 LinkDesk 安装的 Sunshine？选择“否”保留被控服务。" /SD IDNO IDNO keep_host
      ClearErrors
      ExecWait '"$SYSDIR\msiexec.exe" /x ${SUNSHINE_PRODUCT} /norestart' $0
      IfErrors uninstall_host_failed
      ${If} $0 != 0
      ${AndIf} $0 != 1605
      ${AndIf} $0 != 3010
      ${AndIf} $0 != 1641
        uninstall_host_failed:
        MessageBox MB_OK|MB_ICONEXCLAMATION "Sunshine 卸载未完成，客户端仍然保留。" /SD IDOK
        SetErrorLevel 1
        Abort
      ${EndIf}
    ${EndIf}
  ${EndIf}
  keep_host:
  !include "${DELETE_MANIFEST}"
  !ifdef HOST_TOOLS_EXE
  Delete "$SMPROGRAMS\轻连被控端.lnk"
  Delete "$INSTDIR\Host\LinkDeskHost.exe"
  RMDir "$INSTDIR\Host"
  !endif
  Delete "$SMPROGRAMS\LinkDesk.lnk"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${Client} "连接并控制已配对的远程主机。"
  !insertmacro MUI_DESCRIPTION_TEXT ${Host} "需要其他设备控制此电脑时，可安装 Sunshine。已有安装将继续使用。"
  !ifdef HOST_TOOLS_EXE
  !insertmacro MUI_DESCRIPTION_TEXT ${HostTools} "查看显示器和服务状态，也可授权指定的已配对设备查询。远端查询默认关闭。"
  !endif
!insertmacro MUI_FUNCTION_DESCRIPTION_END
