; UniMail for Windows v4.0.0 Official NSIS Setup Wizard (bundles UniMail.exe + unimail-mcp.exe)
Unicode True
!include "MUI2.nsh"
!include "LogicLib.nsh"

Name "UniMail 4.0.0"
OutFile "../../../dist/UniMail-4.0.0-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\UniMail"
InstallDirRegKey HKCU "Software\UniMail" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma

!define MUI_ABORTWARNING
!define MUI_ICON "../icon.ico"
!define MUI_UNICON "../icon.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\UniMail.exe"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "SimpChinese"
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Japanese"

Function .onInit
  ; Auto-select installer language from Windows OS UI language
  System::Call 'kernel32::GetUserDefaultUILanguage() i .r0'
  IntOp $1 $0 & 0x3FF
  ${If} $1 == 0x04
    StrCpy $LANGUAGE ${LANG_SIMPCHINESE}
  ${ElseIf} $1 == 0x11
    StrCpy $LANGUAGE ${LANG_JAPANESE}
  ${Else}
    StrCpy $LANGUAGE ${LANG_ENGLISH}
  ${EndIf}
FunctionEnd

Function .onInstSuccess
  ; When invoked silently (/S) by UniMail's in-app self-updater, relaunch automatically after swapping binaries
  IfSilent 0 +2
    Exec '"$INSTDIR\UniMail.exe"'
FunctionEnd

Section "UniMail & MCP Server" SecCore
  ; Gracefully close any background/tray UniMail.exe before overwriting binaries
  nsExec::ExecToLog 'taskkill /F /IM UniMail.exe'
  Sleep 600

  SetOutPath "$INSTDIR"
  File "../../../dist/windows-amd64/UniMail.exe"
  File "../../../dist/windows-amd64/unimail-mcp.exe"

  WriteRegStr HKCU "Software\UniMail" "InstallDir" "$INSTDIR"
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  CreateDirectory "$SMPROGRAMS\UniMail"
  CreateShortcut "$SMPROGRAMS\UniMail\UniMail.lnk" "$INSTDIR\UniMail.exe" "" "$INSTDIR\UniMail.exe" 0
  CreateShortcut "$SMPROGRAMS\UniMail\Uninstall UniMail.lnk" "$INSTDIR\Uninstall.exe"
  CreateShortcut "$DESKTOP\UniMail.lnk" "$INSTDIR\UniMail.exe" "" "$INSTDIR\UniMail.exe" 0

  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "DisplayName" "UniMail"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "DisplayVersion" "4.0.0"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "Publisher" "UniMail"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "DisplayIcon" "$INSTDIR\UniMail.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail" "UninstallString" '"$INSTDIR\Uninstall.exe"'
SectionEnd

Section "Uninstall"
  nsExec::ExecToLog 'taskkill /F /IM UniMail.exe'
  Sleep 350
  Delete "$DESKTOP\UniMail.lnk"
  RMDir /r "$SMPROGRAMS\UniMail"
  Delete "$INSTDIR\UniMail.exe"
  Delete "$INSTDIR\unimail-mcp.exe"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "UniMail"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\UniMail"
  DeleteRegKey HKCU "Software\UniMail"
SectionEnd
