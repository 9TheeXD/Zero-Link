; makensis -DVERSION=0.0.1 -DBUNDLE=<Release dir> -DOUT=<setup.exe> installer.nsi
; The app updates itself with `setup.exe /UPDATE`: only the progress is seen. Versions up to 0.1.0
; add /S and show nothing.
Unicode true
!include nsDialogs.nsh
!include LogicLib.nsh
!include WinMessages.nsh
!include x64.nsh
!include FileFunc.nsh

; Never shown. Keeping it makes a new version land on top of the first ones, wherever they are.
!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Zero-Link"
; The app looks for this exact name to tell whether phones can reach it.
!define RULE "Zero Link ($INSTDIR\zero_link.exe)"
!define CAMERA "$COMMONFILES64\Zero Link"
!define CAMERA_KEY "SOFTWARE\Classes\CLSID\{6f1c5f0a-3c1b-4b0e-9d53-7a9f1e0c4d21}"
; There while the owner lets paired devices in over the internet, and only the app puts it there.
!define OUTSIDE_RULE "Zero Link outside ($INSTDIR\zero_link.exe)"
!define FONTS "..\..\apps\zero_link\assets\fonts"

!define PAPER F2F6F3
!define INK 11201B
!define SOFT_INK 495C54

Name "Zero Link"
Caption "Zero Link"
UninstallCaption "Zero Link"
BrandingText " "
OutFile "${OUT}"
; Empty: .onInit finds it. InstallDirRegKey looks only where 32-bit programs keep their settings.
InstallDir ""
RequestExecutionLevel admin
ManifestDPIAware true
SetCompressor /SOLID lzma
XPStyle on
Icon art\setup.ico
UninstallIcon art\uninstall.ico
ShowInstDetails nevershow
ShowUninstDetails nevershow
AutoCloseWindow true
; What NSIS calls Cancel after a failure. The first pages set their own.
MiscButtonText "" "" "$(CLOSE)"
; A file that cannot be written ends setup. Skipped, it would leave a mix of two versions.
AllowSkipFiles off
VIProductVersion "${VERSION}.0"
VIAddVersionKey ProductName "Zero Link"
VIAddVersionKey FileDescription "Zero Link Setup"
VIAddVersionKey FileVersion "${VERSION}"
VIAddVersionKey ProductVersion "${VERSION}"
VIAddVersionKey LegalCopyright "9TheeXD"

Page custom Start StartLeave
Page instfiles "" Progress Ended
Page custom Finish FinishLeave
UninstPage custom un.Start un.StartLeave
UninstPage instfiles "" un.Progress un.Ended
UninstPage custom un.Finish

LoadLanguageFile "${NSISDIR}\Contrib\Language files\English.nlf"
LoadLanguageFile "${NSISDIR}\Contrib\Language files\Thai.nlf"

!macro Say ID ENGLISH THAI
  LangString ${ID} ${LANG_ENGLISH} "${ENGLISH}"
  LangString ${ID} ${LANG_THAI} "${THAI}"
!macroend
!insertmacro Say CANCEL "Cancel" "ยกเลิก"
!insertmacro Say CLOSE "Close" "ปิด"
!insertmacro Say DONE "Done" "เสร็จสิ้น"
!insertmacro Say START_TITLE "Install Zero Link" "ติดตั้ง Zero Link"
!insertmacro Say START_TEXT "See and control your devices from each other, over your own network.$\n$\nVersion ${VERSION}" "ดูและควบคุมอุปกรณ์ของคุณข้ามเครื่องกัน ผ่านเครือข่ายของคุณเอง$\n$\nเวอร์ชัน ${VERSION}"
!insertmacro Say START_FOLDER "Folder" "โฟลเดอร์"
!insertmacro Say START_CHANGE "Change..." "เปลี่ยน..."
!insertmacro Say START_FIREWALL "Setup lets Zero Link through Windows Firewall, only for devices on your network." "ตัวติดตั้งจะเปิด Windows Firewall ให้ Zero Link เฉพาะเครื่องในเครือข่ายเดียวกัน"
!insertmacro Say START_INSTALL "Install" "ติดตั้ง"
!insertmacro Say START_BAD_FOLDER "Zero Link cannot be installed in this folder. Choose another one." "ติดตั้ง Zero Link ในโฟลเดอร์นี้ไม่ได้ เลือกโฟลเดอร์อื่น"
!insertmacro Say UPDATE_TITLE "Update Zero Link" "อัปเดต Zero Link"
!insertmacro Say UPDATE_TEXT "Version ${VERSION} replaces the one on this PC. Your devices and settings stay." "เวอร์ชัน ${VERSION} จะแทนที่ตัวเดิมในเครื่องนี้ อุปกรณ์และการตั้งค่ายังอยู่ครบ"
!insertmacro Say UPDATE_UPDATE "Update" "อัปเดต"
!insertmacro Say RUNNING "Zero Link is still open, maybe next to the clock. It will be closed now, and its links end." "Zero Link ยังเปิดอยู่ อาจซ่อนอยู่ข้างนาฬิกา โปรแกรมจะถูกปิดตอนนี้ และการเชื่อมต่อจะหยุด"
!insertmacro Say STUCK "Zero Link does not close. Close it, then try again." "ปิด Zero Link ไม่ได้ ปิดเองก่อน แล้วลองอีกครั้ง"
!insertmacro Say BUSY_TITLE "Installing..." "กำลังติดตั้ง..."
!insertmacro Say BUSY_TEXT "This takes a few seconds." "ใช้เวลาไม่กี่วินาที"
!insertmacro Say BUSY_UPDATE_TITLE "Updating..." "กำลังอัปเดต..."
!insertmacro Say BUSY_UPDATE_TEXT "Zero Link opens again by itself." "เสร็จแล้ว Zero Link จะเปิดขึ้นมาเอง"
!insertmacro Say FAILED_TITLE "Not installed" "ติดตั้งไม่สำเร็จ"
!insertmacro Say FAILED_TEXT "Restart this PC, then run setup again." "รีสตาร์ทเครื่องนี้ แล้วเปิดตัวติดตั้งอีกครั้ง"
!insertmacro Say FINISH_TITLE "Zero Link is ready" "Zero Link พร้อมใช้แล้ว"
!insertmacro Say FINISH_TEXT "Open it on your other device too, then scan the code to link them." "เปิดบนอุปกรณ์อีกเครื่องด้วย แล้วสแกนโค้ดเพื่อเชื่อมกัน"
!insertmacro Say UPDATED_TEXT "This is version ${VERSION} now." "ตอนนี้เป็นเวอร์ชัน ${VERSION} แล้ว"
!insertmacro Say FINISH_OPEN "Open Zero Link now" "เปิด Zero Link เลย"
!insertmacro Say REMOVE_TITLE "Remove Zero Link?" "ถอนการติดตั้ง Zero Link?"
!insertmacro Say REMOVE_TEXT "This PC can no longer be reached from your other devices. Your paired devices and settings stay, in case you come back." "อุปกรณ์อื่นจะเข้าถึงเครื่องนี้ไม่ได้อีก อุปกรณ์ที่จับคู่และการตั้งค่ายังเก็บไว้ เผื่อคุณกลับมาใช้"
!insertmacro Say REMOVE_REMOVE "Remove" "ถอนการติดตั้ง"
!insertmacro Say REMOVING_TITLE "Removing..." "กำลังถอนการติดตั้ง..."
!insertmacro Say REMOVE_FAILED_TITLE "Not removed" "ถอนการติดตั้งไม่สำเร็จ"
!insertmacro Say REMOVE_FAILED_TEXT "Restart this PC, then try again." "รีสตาร์ทเครื่องนี้ แล้วลองอีกครั้ง"
!insertmacro Say REMOVED_TITLE "Zero Link is removed" "ถอนการติดตั้งแล้ว"
!insertmacro Say REMOVED_TEXT "Your paired devices and settings are still in this folder. Delete it if you do not need them:$\n$\n%APPDATA%\9TheeXD\Zero Link" "อุปกรณ์ที่จับคู่และการตั้งค่ายังอยู่ในโฟลเดอร์นี้ ลบได้ถ้าไม่ใช้แล้ว$\n$\n%APPDATA%\9TheeXD\Zero Link"

Var Update ; 1 when the app updates itself
Var Agreed ; 1 when the user let setup close the app
Var WasOpen ; 1 when setup had to wait for the app or end it
Var Dpi
Var Title
Var Text
Var BigFont
Var Font
Var Field ; of the page on screen. 0 after Start: this replaces a version

; The service of Windows that shows the camera can hold it, but lets it be renamed.
!macro RemoveCamera
  ${If} ${FileExists} "${CAMERA}\zero_link_camera.dll"
    GetTempFileName $0 "${CAMERA}"
    Delete $0
    Rename "${CAMERA}\zero_link_camera.dll" $0
    Delete /REBOOTOK $0
  ${EndIf}
!macroend

; ---- Look: a panel with the mark, and a title and a text that every page shares

!macro Px OUT VALUE
  IntOp ${OUT} ${VALUE} * $Dpi
  IntOp ${OUT} ${OUT} / 96
!macroend

; All sizes are for a screen at 100 %.
!macro Place WINDOW X Y W H
  !insertmacro Px $R0 ${X}
  !insertmacro Px $R1 ${Y}
  !insertmacro Px $R2 ${W}
  !insertmacro Px $R3 ${H}
  System::Call 'user32::SetWindowPos(p${WINDOW}, p0, iR0, iR1, iR2, iR3, i0x14)'
!macroend

!macro Label OUT STYLE X Y W H
  System::Call 'user32::CreateWindowEx(i0, t"STATIC", t"", i${STYLE}|0x50000000, i0, i0, i0, i0, p$HWNDPARENT, p0, p0, p0)p.s'
  Pop ${OUT}
  !insertmacro Place ${OUT} ${X} ${Y} ${W} ${H}
!macroend

!macro Tell TITLE TEXT
  SendMessage $Title ${WM_SETTEXT} 0 "STR:${TITLE}"
  SendMessage $Text ${WM_SETTEXT} 0 "STR:${TEXT}"
!macroend

; The dialog of a page, below the title and the text.
!macro OpenPage
  nsDialogs::Create 1018
  Pop $0
  SetCtlColors $0 ${INK} ${PAPER}
!macroend

!macro Button ID TEXT
  GetDlgItem $0 $HWNDPARENT ${ID}
  SendMessage $0 ${WM_SETTEXT} 0 "STR:${TEXT}"
!macroend

!macro HideAll WINDOW
  System::Call 'user32::GetWindow(p${WINDOW}, i5)p.r0'
  ${While} $0 P<> 0
    ShowWindow $0 ${SW_HIDE}
    System::Call 'user32::GetWindow(pr0, i2)p.r0'
  ${EndWhile}
!macroend

!macro Dress WINDOW
  SendMessage ${WINDOW} ${WM_SETFONT} $Font 0
  SetCtlColors ${WINDOW} ${INK} ${PAPER}
!macroend

!macro Functions UN
Function ${UN}onGUIInit
  System::Call 'user32::GetDC(p0)p.r0'
  System::Call 'gdi32::GetDeviceCaps(pr0, i88)i.r1'
  System::Call 'user32::ReleaseDC(p0, pr0)'
  StrCpy $Dpi $1

  InitPluginsDir
  File "/oname=$PLUGINSDIR\regular.ttf" "${FONTS}\IBMPlexSansThai-Regular.ttf"
  File "/oname=$PLUGINSDIR\semibold.ttf" "${FONTS}\IBMPlexSansThai-SemiBold.ttf"
  ; For this program only. Nothing is installed.
  System::Call 'gdi32::AddFontResourceEx(t"$PLUGINSDIR\regular.ttf", i0x10, p0)'
  System::Call 'gdi32::AddFontResourceEx(t"$PLUGINSDIR\semibold.ttf", i0x10, p0)'
  CreateFont $BigFont "IBM Plex Sans Thai SemiBold" 20 600
  CreateFont $Font "IBM Plex Sans Thai" 10 400

  ${If} $Dpi <= 96
    File "/oname=$PLUGINSDIR\panel.bmp" art\panel-100.bmp
  ${ElseIf} $Dpi <= 120
    File "/oname=$PLUGINSDIR\panel.bmp" art\panel-125.bmp
  ${ElseIf} $Dpi <= 144
    File "/oname=$PLUGINSDIR\panel.bmp" art\panel-150.bmp
  ${ElseIf} $Dpi <= 168
    File "/oname=$PLUGINSDIR\panel.bmp" art\panel-175.bmp
  ${Else}
    File "/oname=$PLUGINSDIR\panel.bmp" art\panel-200.bmp
  ${EndIf}

  ; What the window has around its content.
  System::Call '*(i, i, i, i)p.r0'
  System::Call 'user32::GetWindowRect(p$HWNDPARENT, pr0)'
  System::Call '*$0(i.r1, i.r2, i.r3, i.r4)'
  System::Call 'user32::GetClientRect(p$HWNDPARENT, pr0)'
  System::Call '*$0(i, i, i.r5, i.r6)'
  System::Free $0
  !insertmacro Px $R0 720
  !insertmacro Px $R1 440
  IntOp $R0 $R0 + $3
  IntOp $R0 $R0 - $1
  IntOp $R0 $R0 - $5
  IntOp $R1 $R1 + $4
  IntOp $R1 $R1 - $2
  IntOp $R1 $R1 - $6
  System::Call 'user32::GetSystemMetrics(i0)i.r1'
  System::Call 'user32::GetSystemMetrics(i1)i.r2'
  IntOp $1 $1 - $R0
  IntOp $1 $1 / 2
  IntOp $2 $2 - $R1
  IntOp $2 $2 / 2
  System::Call 'user32::SetWindowPos(p$HWNDPARENT, p0, ir1, ir2, iR0, iR1, i0x14)'
  ; A title bar in the colour of the panel. Windows 10 only knows dark ones.
  System::Call 'dwmapi::DwmSetWindowAttribute(p$HWNDPARENT, i20, *i1, i4)'
  System::Call 'dwmapi::DwmSetWindowAttribute(p$HWNDPARENT, i35, *i0x1b2010, i4)'
  System::Call 'dwmapi::DwmSetWindowAttribute(p$HWNDPARENT, i36, *i0xf1f4ee, i4)'
  SetCtlColors $HWNDPARENT ${INK} ${PAPER}

  !insertmacro HideAll $HWNDPARENT ; the branding and the line
  GetDlgItem $0 $HWNDPARENT 1
  ShowWindow $0 ${SW_SHOW}
  GetDlgItem $0 $HWNDPARENT 2
  ShowWindow $0 ${SW_SHOW}

  !insertmacro Label $0 0xE 0 0 240 440
  !insertmacro Px $R0 240
  !insertmacro Px $R1 440
  System::Call 'user32::LoadImage(p0, t"$PLUGINSDIR\panel.bmp", i0, iR0, iR1, i0x10)p.r1'
  SendMessage $0 0x172 0 $1 ; STM_SETIMAGE

  !insertmacro Label $Title 0x80 280 40 408 44
  !insertmacro Dress $Title
  SendMessage $Title ${WM_SETFONT} $BigFont 0
  !insertmacro Label $Text 0x80 282 92 400 112
  !insertmacro Dress $Text
  SetCtlColors $Text ${SOFT_INK} ${PAPER}

  GetDlgItem $0 $HWNDPARENT 3 ; back
  !insertmacro Place $0 0 0 0 0
  GetDlgItem $0 $HWNDPARENT 1018
  !insertmacro Place $0 282 212 406 140
  GetDlgItem $0 $HWNDPARENT 2
  !insertmacro Place $0 424 376 126 36
  !insertmacro Dress $0
  GetDlgItem $0 $HWNDPARENT 1
  !insertmacro Place $0 562 376 126 36
  !insertmacro Dress $0
FunctionEnd

; Only the bar moves, in the colour of the mark.
Function ${UN}ShowBar
  GetDlgItem $0 $HWNDPARENT 1
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 2
  ShowWindow $0 ${SW_HIDE}
  FindWindow $1 "#32770" "" $HWNDPARENT
  !insertmacro Place $1 282 156 406 140
  SetCtlColors $1 ${INK} ${PAPER}
  !insertmacro HideAll $1
  GetDlgItem $0 $1 1004
  ShowWindow $0 ${SW_SHOW}
  System::Call 'uxtheme::SetWindowTheme(pr0, w" ", w" ")'
  System::Call 'user32::SetWindowLong(pr0, i-20, i0)'
  System::Call 'user32::SetWindowLong(pr0, i-16, i0x50000001)' ; without a frame, and smooth
  SendMessage $0 0x409 0 0xb2d65f ; PBM_SETBARCOLOR
  SendMessage $0 0x2001 0 0xd3dbcc ; PBM_SETBKCOLOR
  !insertmacro Place $0 0 0 406 8
FunctionEnd

; The page stays open after a failure.
Function ${UN}ShowFailure
  FindWindow $0 "#32770" "" $HWNDPARENT
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 2
  !insertmacro Place $0 562 376 126 36
  ShowWindow $0 ${SW_SHOW}
  EnableWindow $0 1
FunctionEnd

; ---- The app has to be closed: Windows does not let a running .exe be replaced

; $0 is 1 while something holds it.
Function ${UN}IsOpen
  StrCpy $0 0
  ${If} ${FileExists} "$INSTDIR\zero_link.exe"
    ClearErrors
    FileOpen $1 "$INSTDIR\zero_link.exe" a
    ${If} ${Errors}
      StrCpy $0 1
    ${Else}
      FileClose $1
    ${EndIf}
  ${EndIf}
FunctionEnd

; Ends every process of this very .exe. A portable copy elsewhere goes on.
Function ${UN}EndApp
  System::Call 'kernel32::CreateToolhelp32Snapshot(i2, i0)p.r1'
  System::Call '*(i556, i, i, p, i, i, i, i, i, &w260)p.r2'
  System::Call 'kernel32::Process32FirstW(pr1, pr2)i.r3'
  ${While} $3 <> 0
    System::Call '*$2(i, i, i.r4)'
    System::Call 'kernel32::OpenProcess(i0x101001, i0, ir4)p.r5' ; ask its path, end it, wait for it
    ${If} $5 P<> 0
      System::Call 'kernel32::QueryFullProcessImageNameW(pr5, i0, w.r6, *i${NSIS_MAX_STRLEN})'
      ${If} $6 == "$INSTDIR\zero_link.exe"
        System::Call 'kernel32::TerminateProcess(pr5, i1)'
        System::Call 'kernel32::WaitForSingleObject(pr5, i5000)'
      ${EndIf}
      System::Call 'kernel32::CloseHandle(pr5)'
    ${EndIf}
    System::Call 'kernel32::Process32NextW(pr1, pr2)i.r3'
  ${EndWhile}
  System::Free $2
  System::Call 'kernel32::CloseHandle(pr1)'
FunctionEnd

; An app that is updating itself gets 5 seconds to end by itself.
Function ${UN}CloseApp
  StrCpy $7 0
  ${Do}
    Call ${UN}IsOpen
    ${If} $0 = 0
      Return
    ${EndIf}
    StrCpy $WasOpen 1
    ${If} $7 >= 10
    ${OrIf} $Agreed = 1
      Call ${UN}EndApp
    ${EndIf}
    ${If} $7 >= 20
      MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "$(STUCK)" /SD IDCANCEL IDRETRY +2
      Abort
      StrCpy $7 0
    ${EndIf}
    IntOp $7 $7 + 1
    Sleep 500
  ${Loop}
FunctionEnd

; Leaves the page only when the user agrees to close the app.
Function ${UN}AskToClose
  Call ${UN}IsOpen
  ${If} $0 = 1
    MessageBox MB_OKCANCEL|MB_ICONINFORMATION "$(RUNNING)" IDOK +2
    Abort
    StrCpy $Agreed 1
  ${EndIf}
FunctionEnd
!macroend
!insertmacro Functions .
!insertmacro Functions un.

; ---- Setup

; Going through Explorer drops the installer's admin rights.
Function LaunchAsUser
  Exec '"$WINDIR\explorer.exe" "$INSTDIR\zero_link.exe"'
FunctionEnd

Function .onInit
  SetRegView 64
  StrCpy $Agreed 0
  StrCpy $Update 0
  StrCpy $WasOpen 0
  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/UPDATE" $1
  ${IfNot} ${Errors}
    StrCpy $Update 1
  ${EndIf}
  ${If} $INSTDIR == "" ; no /D=
    ReadRegStr $INSTDIR HKLM "${KEY}" "InstallLocation"
  ${EndIf}
  ${If} $INSTDIR == ""
    StrCpy $INSTDIR "$PROGRAMFILES64\Zero Link"
  ${EndIf}
FunctionEnd

Function Start
  ${If} $Update = 1
    Abort
  ${EndIf}
  !insertmacro OpenPage
  !insertmacro Button 2 "$(CANCEL)"
  ${If} ${FileExists} "$INSTDIR\zero_link.exe"
    !insertmacro Tell "$(UPDATE_TITLE)" "$(UPDATE_TEXT)"
    !insertmacro Button 1 "$(UPDATE_UPDATE)"
    StrCpy $Field 0
  ${Else}
    !insertmacro Tell "$(START_TITLE)" "$(START_TEXT)"
    !insertmacro Button 1 "$(START_INSTALL)"
    ${NSD_CreateLabel} 0 0 0 0 "$(START_FOLDER)"
    Pop $1
    !insertmacro Place $1 0 0 406 22
    !insertmacro Dress $1
    ${NSD_CreateText} 0 0 0 0 "$INSTDIR"
    Pop $Field
    !insertmacro Place $Field 0 26 290 30
    SendMessage $Field ${WM_SETFONT} $Font 0
    ${NSD_CreateBrowseButton} 0 0 0 0 "$(START_CHANGE)"
    Pop $1
    !insertmacro Place $1 300 25 106 32
    !insertmacro Dress $1
    ${NSD_OnClick} $1 ChooseFolder
    ${NSD_CreateLabel} 0 0 0 0 "$(START_FIREWALL)"
    Pop $1
    !insertmacro Place $1 0 72 406 48
    !insertmacro Dress $1
    SetCtlColors $1 ${SOFT_INK} ${PAPER}
  ${EndIf}
  GetDlgItem $0 $HWNDPARENT 1
  ${NSD_SetFocus} $0
  nsDialogs::Show
FunctionEnd

Function ChooseFolder
  Pop $0
  ${NSD_GetText} $Field $0
  nsDialogs::SelectFolderDialog "$(START_FOLDER)" "$0"
  Pop $0
  ${If} $0 != error
    ; A folder of its own: an update clears what an older version left in it.
    ${GetFileName} "$0" $1
    ${If} $1 != "Zero Link"
      StrCpy $1 $0 1 -1
      ${If} $1 == "\"
        StrCpy $0 $0 -1
      ${EndIf}
      StrCpy $0 "$0\Zero Link"
    ${EndIf}
    ${NSD_SetText} $Field $0
  ${EndIf}
FunctionEnd

Function StartLeave
  ${If} $Field <> 0
    ${NSD_GetText} $Field $0
    ${GetRoot} "$0" $1
    ${If} $1 == ""
    ${OrIfNot} ${FileExists} "$1\*.*"
    ${OrIf} "$1\" == "$0\"
    ${OrIf} "$1\" == "$0"
      MessageBox MB_OK|MB_ICONEXCLAMATION "$(START_BAD_FOLDER)"
      Abort
    ${EndIf}
    StrCpy $INSTDIR $0
  ${EndIf}
  Call .AskToClose
FunctionEnd

Function Progress
  ${If} $Update = 1
    !insertmacro Tell "$(BUSY_UPDATE_TITLE)" "$(BUSY_UPDATE_TEXT)"
  ${Else}
    !insertmacro Tell "$(BUSY_TITLE)" "$(BUSY_TEXT)"
  ${EndIf}
  Call .ShowBar
FunctionEnd

Section
  ${DisableX64FSRedirection}
  SetRegView 64
  Call .CloseApp
  ; The services for protected screens and for extra displays, where the owner turned those on. They take
  ; a moment to let go.
  ${If} ${FileExists} "$INSTDIR\zero_link_guard.exe"
    nsExec::Exec '"$SYSDIR\net.exe" stop ZeroLinkGuard'
    nsExec::Exec '"$SYSDIR\net.exe" stop ZeroLinkDisplays'
    StrCpy $7 0
    ${Do}
      ClearErrors
      FileOpen $1 "$INSTDIR\zero_link_guard.exe" a
      ${IfNot} ${Errors}
        FileClose $1
        ${ExitDo}
      ${EndIf}
      IntOp $7 $7 + 1
      Sleep 250
    ${LoopUntil} $7 > 40
  ${EndIf}
  ; Clears files an older version shipped and this one does not. User data lives in %APPDATA%.
  ${If} ${FileExists} "$INSTDIR\zero_link.exe"
    RMDir /r "$INSTDIR\data"
    Delete "$INSTDIR\*.dll"
  ${EndIf}
  SetOutPath "$INSTDIR"
  File /r /x zero_link_camera.dll /x vdd_settings.xml "${BUNDLE}\*"
  ; An update must not take away displays that the owner added.
  SetOutPath "$INSTDIR\extra-display"
  SetOverwrite off
  File "${BUNDLE}\extra-display\vdd_settings.xml"
  SetOverwrite on
  !insertmacro RemoveCamera
  ; A service of Windows loads it, so never from a folder that anybody may write to, as $INSTDIR can be.
  SetOutPath "${CAMERA}"
  File "${BUNDLE}\zero_link_camera.dll"
  SetOutPath "$INSTDIR"
  WriteRegStr HKLM "${CAMERA_KEY}" "" "Zero Link"
  WriteRegStr HKLM "${CAMERA_KEY}\InprocServer32" "" "${CAMERA}\zero_link_camera.dll"
  WriteRegStr HKLM "${CAMERA_KEY}\InprocServer32" "ThreadingModel" "Both"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  nsExec::Exec '"$SYSDIR\net.exe" start ZeroLinkGuard' ; fails where it is not turned on
  ExecWait '"$INSTDIR\zero_link_guard.exe" update' ; the one for extra displays, where there are some
  Delete "$SMPROGRAMS\Zero-Link.lnk" ; its name in the first builds
  CreateShortcut "$SMPROGRAMS\Zero Link.lnk" "$INSTDIR\zero_link.exe"

  nsExec::Exec 'netsh advfirewall firewall show rule name="${OUTSIDE_RULE}"'
  Pop $2
  ; Also removes the block rules Windows adds when someone cancels its firewall prompt.
  nsExec::Exec 'netsh advfirewall firewall delete rule name=all dir=in program="$INSTDIR\zero_link.exe"'
  nsExec::Exec 'netsh advfirewall firewall add rule name="${RULE}" dir=in action=allow protocol=UDP profile=any remoteip=localsubnet program="$INSTDIR\zero_link.exe"'
  ${If} $2 == 0
    nsExec::Exec 'netsh advfirewall firewall add rule name="${OUTSIDE_RULE}" dir=in action=allow protocol=UDP profile=any remoteip=any program="$INSTDIR\zero_link.exe"'
  ${EndIf}

  WriteRegStr HKLM "${KEY}" "DisplayName" "Zero Link"
  WriteRegStr HKLM "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${KEY}" "Publisher" "9TheeXD"
  WriteRegStr HKLM "${KEY}" "DisplayIcon" "$INSTDIR\zero_link.exe"
  WriteRegStr HKLM "${KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegDWORD HKLM "${KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${KEY}" "NoRepair" 1

  ${If} $Update = 1
    Call LaunchAsUser
  ${ElseIf} ${Silent} ; winget and the like: as it was before
  ${AndIf} $WasOpen = 1
    Call LaunchAsUser
  ${EndIf}
SectionEnd

Function Ended
  ${If} ${Abort}
    !insertmacro Tell "$(FAILED_TITLE)" "$(FAILED_TEXT)"
    Call .ShowFailure
  ${EndIf}
FunctionEnd

Function Finish
  ${If} $Update = 1
    Abort
  ${EndIf}
  ${If} $Field = 0
    !insertmacro Tell "$(FINISH_TITLE)" "$(UPDATED_TEXT)"
  ${Else}
    !insertmacro Tell "$(FINISH_TITLE)" "$(FINISH_TEXT)"
  ${EndIf}
  !insertmacro OpenPage
  !insertmacro Place $0 282 156 406 140
  ${NSD_CreateCheckBox} 0 0 0 0 "$(FINISH_OPEN)"
  Pop $Field
  !insertmacro Place $Field 0 0 406 28
  !insertmacro Dress $Field
  ${NSD_Check} $Field
  !insertmacro Button 1 "$(DONE)"
  ShowWindow $0 ${SW_SHOW}
  ${NSD_SetFocus} $0
  nsDialogs::Show
FunctionEnd

Function FinishLeave
  ${NSD_GetState} $Field $0
  ${If} $0 = ${BST_CHECKED}
    Call LaunchAsUser
  ${EndIf}
FunctionEnd

; ---- Uninstall

Function un.onInit
  StrCpy $Agreed 0
FunctionEnd

Function un.Start
  !insertmacro Tell "$(REMOVE_TITLE)" "$(REMOVE_TEXT)"
  !insertmacro OpenPage
  !insertmacro Button 2 "$(CANCEL)"
  !insertmacro Button 1 "$(REMOVE_REMOVE)"
  nsDialogs::Show
FunctionEnd

Function un.StartLeave
  Call un.AskToClose
FunctionEnd

Function un.Progress
  !insertmacro Tell "$(REMOVING_TITLE)" "$(BUSY_TEXT)"
  Call un.ShowBar
FunctionEnd

Section Uninstall
  SetAutoClose true ; AutoCloseWindow is only for setup
  ${DisableX64FSRedirection}
  SetRegView 64
  Call un.CloseApp
  ; Only what this copy of the app installed. One that was there before stays.
  ExecWait '"$INSTDIR\zero_link.exe" --extra-display remove'
  ExecWait '"$INSTDIR\zero_link_guard.exe" remove'
  nsExec::Exec 'netsh advfirewall firewall delete rule name=all dir=in program="$INSTDIR\zero_link.exe"'
  Delete "$SMPROGRAMS\Zero Link.lnk"
  DeleteRegKey HKLM "${CAMERA_KEY}"
  !insertmacro RemoveCamera
  RMDir /REBOOTOK "${CAMERA}"
  RMDir /r "$INSTDIR\data"
  RMDir /r "$INSTDIR\extra-display"
  Delete "$INSTDIR\*.dll"
  Delete "$INSTDIR\zero_link.exe"
  Delete "$INSTDIR\zero_link_guard.exe"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKLM "${KEY}"
  ; The app told Windows its name and icon for the notifications of phones, see toast.rs.
  DeleteRegKey HKCU "Software\Classes\AppUserModelId\TheeXD.ZeroLink"
SectionEnd

Function un.Ended
  ${If} ${Abort}
    !insertmacro Tell "$(REMOVE_FAILED_TITLE)" "$(REMOVE_FAILED_TEXT)"
    Call un.ShowFailure
  ${EndIf}
FunctionEnd

Function un.Finish
  !insertmacro Tell "$(REMOVED_TITLE)" "$(REMOVED_TEXT)"
  !insertmacro OpenPage
  !insertmacro Button 1 "$(DONE)"
  ShowWindow $0 ${SW_SHOW}
  ${NSD_SetFocus} $0
  nsDialogs::Show
FunctionEnd
