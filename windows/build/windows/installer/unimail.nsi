; UniMail for Windows v3.5.0 Official NSIS Setup Wizard (bundles UniMail.exe + unimail-mcp.exe)
Unicode True
!include "MUI2.nsh"

Name "UniMail 3.5.0"
OutFile "../../../dist/UniMail-3.5.0-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\UniMail"
InstallDirRegKey HKCU "Software\UniMail" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma

!define MUI_ABORTWARNING
!define MUI_ICON "../icon.ico"
!define MUI_UNICON "../icon.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\UniMail.exe"
!define MUI_FINISHPAGE_RUN_TEXT "立即启动 UniMail"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "SimpChinese"

Section "UniMail 主程序与 MCP 工具" SecCore
  SetOutPath "$INSTDIR"
  File "../../../dist/windows-amd64/UniMail.exe"
  File "../../../dist/windows-amd64/unimail-mcp.exe"

  WriteRegStr HKCU "Software\UniMail" "InstallDir" "$INSTDIR"
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  CreateDirectory "$SMPROGRAMS\UniMail"
  CreateShortcut "$SMPROGRAMS\UniMail\UniMail.lnk" "$INSTDIR\UniMail.exe" "" "$INSTDIR\UniMail.exe" 0
  CreateShortcut "$SMPROGRAMS\UniMail\卸载 UniMail.lnk" "$INSTDIR\Uninstall.exe"
  CreateShortcut "$DESKTOP\UniMail.lnk" "$INSTDIR\UniMail.exe" "" "$INSTDIR\UniMail.exe" 0

  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "DisplayName" "UniMail"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "DisplayVersion" "3.5.0"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "Publisher" "UniMail"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "DisplayIcon" "$INSTDIR\UniMail.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "UninstallString" '"$INSTDIR\Uninstall.exe"'
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\UniMail.lnk"
  RMDir /r "$SMPROGRAMS\UniMail"
  Delete "$INSTDIR\UniMail.exe"
  Delete "$INSTDIR\unimail-mcp.exe"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail"
  DeleteRegKey HKCU "Software\UniMail"
SectionEnd
