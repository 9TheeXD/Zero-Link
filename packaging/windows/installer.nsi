; makensis -DVERSION=0.0.1 -DBUNDLE=<Release dir> -DOUT=<setup.exe> installer.nsi
Unicode true
!include MUI2.nsh
!include x64.nsh

!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Zero-Link"
!define RULE "Zero-Link"

Name "Zero-Link"
OutFile "${OUT}"
InstallDir "$PROGRAMFILES64\Zero-Link"
InstallDirRegKey HKLM "${KEY}" "InstallLocation"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
VIProductVersion "${VERSION}.0"
VIAddVersionKey ProductName "Zero-Link"
VIAddVersionKey FileDescription "Zero-Link Setup"
VIAddVersionKey FileVersion "${VERSION}"
VIAddVersionKey LegalCopyright "9TheeXD"

!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_FUNCTION LaunchAsUser
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Thai"

; Going through Explorer drops the installer's admin rights.
Function LaunchAsUser
  Exec '"$WINDIR\explorer.exe" "$INSTDIR\zero_link.exe"'
FunctionEnd

; A running .exe cannot be opened for writing.
!macro WaitForExit
  retry:
  IfFileExists "$INSTDIR\zero_link.exe" 0 closed
  ClearErrors
  FileOpen $0 "$INSTDIR\zero_link.exe" a
  IfErrors 0 free
  MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "Close Zero-Link, then try again." /SD IDCANCEL IDRETRY retry
  Abort
  free:
  FileClose $0
  closed:
!macroend

Section
  ${DisableX64FSRedirection}
  SetRegView 64
  !insertmacro WaitForExit
  ; Clears files an older version shipped and this one does not. User data lives in %APPDATA%.
  RMDir /r "$INSTDIR\data"
  Delete "$INSTDIR\*.dll"
  SetOutPath "$INSTDIR"
  File /r "${BUNDLE}\*"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  CreateShortcut "$SMPROGRAMS\Zero-Link.lnk" "$INSTDIR\zero_link.exe"

  nsExec::Exec 'netsh advfirewall firewall delete rule name="${RULE}"'
  nsExec::Exec 'netsh advfirewall firewall add rule name="${RULE}" dir=in action=allow protocol=UDP profile=private program="$INSTDIR\zero_link.exe"'

  WriteRegStr HKLM "${KEY}" "DisplayName" "Zero-Link"
  WriteRegStr HKLM "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${KEY}" "Publisher" "9TheeXD"
  WriteRegStr HKLM "${KEY}" "DisplayIcon" "$INSTDIR\zero_link.exe"
  WriteRegStr HKLM "${KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegDWORD HKLM "${KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${KEY}" "NoRepair" 1
SectionEnd

Section Uninstall
  ${DisableX64FSRedirection}
  SetRegView 64
  !insertmacro WaitForExit
  nsExec::Exec 'netsh advfirewall firewall delete rule name="${RULE}"'
  Delete "$SMPROGRAMS\Zero-Link.lnk"
  RMDir /r "$INSTDIR\data"
  Delete "$INSTDIR\*.dll"
  Delete "$INSTDIR\zero_link.exe"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKLM "${KEY}"
SectionEnd
