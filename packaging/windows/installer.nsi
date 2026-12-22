; makensis -DVERSION=0.0.1 -DBUNDLE=<Release dir> -DOUT=<setup.exe> installer.nsi
Unicode true
!include MUI2.nsh
!include x64.nsh
!include FileFunc.nsh

; Never shown. Keeping it makes a new version land on top of the first ones, wherever they are.
!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Zero-Link"
; The app looks for this exact name to tell whether phones can reach it.
!define RULE "Zero Link ($INSTDIR\zero_link.exe)"

Name "Zero Link"
OutFile "${OUT}"
InstallDir "$PROGRAMFILES64\Zero Link"
InstallDirRegKey HKLM "${KEY}" "InstallLocation"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
VIProductVersion "${VERSION}.0"
VIAddVersionKey ProductName "Zero Link"
VIAddVersionKey FileDescription "Zero Link Setup"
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
  StrCpy $1 0
  retry:
  IfFileExists "$INSTDIR\zero_link.exe" 0 closed
  ClearErrors
  FileOpen $0 "$INSTDIR\zero_link.exe" a
  IfErrors 0 free
  ; An app that is updating itself needs a moment to close.
  IntOp $1 $1 + 1
  Sleep 500
  IntCmp $1 20 0 retry
  MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "Close Zero Link, then try again." /SD IDCANCEL IDRETRY retry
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
  Delete "$SMPROGRAMS\Zero-Link.lnk" ; its name in the first builds
  CreateShortcut "$SMPROGRAMS\Zero Link.lnk" "$INSTDIR\zero_link.exe"

  ; Also removes the block rules Windows adds when someone cancels its firewall prompt.
  nsExec::Exec 'netsh advfirewall firewall delete rule name=all dir=in program="$INSTDIR\zero_link.exe"'
  nsExec::Exec 'netsh advfirewall firewall add rule name="${RULE}" dir=in action=allow protocol=UDP profile=any remoteip=localsubnet program="$INSTDIR\zero_link.exe"'

  WriteRegStr HKLM "${KEY}" "DisplayName" "Zero Link"
  WriteRegStr HKLM "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${KEY}" "Publisher" "9TheeXD"
  WriteRegStr HKLM "${KEY}" "DisplayIcon" "$INSTDIR\zero_link.exe"
  WriteRegStr HKLM "${KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegDWORD HKLM "${KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${KEY}" "NoRepair" 1

  ; The app updates itself with: setup.exe /S /UPDATE
  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/UPDATE" $1
  IfErrors +2
  Call LaunchAsUser
SectionEnd

Section Uninstall
  ${DisableX64FSRedirection}
  SetRegView 64
  !insertmacro WaitForExit
  nsExec::Exec 'netsh advfirewall firewall delete rule name=all dir=in program="$INSTDIR\zero_link.exe"'
  Delete "$SMPROGRAMS\Zero Link.lnk"
  RMDir /r "$INSTDIR\data"
  Delete "$INSTDIR\*.dll"
  Delete "$INSTDIR\zero_link.exe"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKLM "${KEY}"
SectionEnd
