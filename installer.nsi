;--------------------------------
; Defines
;--------------------------------
!define AIONUI_VERSION "2.1.37"
!define OFFICECLI_VERSION "1.0.139"
!define PRODUCT_NAME "AionUi"

;--------------------------------
; Includes
;--------------------------------
!include "MUI2.nsh"
!include "LogicLib.nsh"

;--------------------------------
; General
;--------------------------------
Name "${PRODUCT_NAME}"
OutFile "output\${PRODUCT_NAME}-${AIONUI_VERSION}-bundle-win-x64.exe"
RequestExecutionLevel user
!define MUI_ABORTWARNING

;--------------------------------
; Welcome
;--------------------------------
!define MUI_WELCOMEPAGE_TITLE "Welcome to ${PRODUCT_NAME} Bundle Setup"
!define MUI_WELCOMEPAGE_TEXT "This setup will install:$\n$\n  - ${PRODUCT_NAME} ${AIONUI_VERSION}$\n  - OfficeCLI ${OFFICECLI_VERSION}$\n$\nClose ${PRODUCT_NAME} before continuing."
!insertmacro MUI_PAGE_WELCOME

;--------------------------------
; License (file at repo root — tracked in git)
!insertmacro MUI_PAGE_LICENSE "license-simpchinese.txt"

;--------------------------------
; Directory
;--------------------------------
!define MUI_DIRECTORYPAGE_TEXT_TOP "Choose ${PRODUCT_NAME} install location."
!insertmacro MUI_PAGE_DIRECTORY

;--------------------------------
; InstFiles
;--------------------------------
!insertmacro MUI_PAGE_INSTFILES

;--------------------------------
; Finish
;--------------------------------
!define MUI_FINISHPAGE_TITLE "${PRODUCT_NAME} Setup Complete"
!define MUI_FINISHPAGE_TEXT "${PRODUCT_NAME} ${AIONUI_VERSION} + OfficeCLI ${OFFICECLI_VERSION} installed."
!insertmacro MUI_PAGE_FINISH

;--------------------------------
; Language
;--------------------------------
!insertmacro MUI_LANGUAGE "SimpChinese"

;--------------------------------
; Install Section
;--------------------------------
Section "Install"
  SetShellVarContext current

  ; Check if already installed
  ${If} ${FileExists} "$INSTDIR\${PRODUCT_NAME}.exe"
    MessageBox MB_ICONSTOP "${PRODUCT_NAME} is already installed at $INSTDIR.$\n$\nClose it first then retry."
    Abort
  ${EndIf}

  ; Extract OfficeCLI to LOCALAPPDATA
  CreateDirectory "$LOCALAPPDATA\OfficeCli"
  SetOutPath "$LOCALAPPDATA\OfficeCli"
  File "/oname=officecli.exe" "assets\officecli-win-x64.exe"

  ; Extract AionUI installer to temp
  SetOutPath "$PLUGINSDIR"
  File "assets\AionUi-${AIONUI_VERSION}-win-x64.exe"

  ; Silent install AionUI (sync wait)
  ExecWait '"$PLUGINSDIR\AionUi-${AIONUI_VERSION}-win-x64.exe" /S /D=$INSTDIR' $0
  ${If} $0 != 0
    MessageBox MB_ICONSTOP "AionUI install failed (exit code: $0).$\n$\nCheck and retry."
    Abort
  ${EndIf}

  ; Desktop shortcut (no overwrite)
  ${IfNot} ${FileExists} "$DESKTOP\${PRODUCT_NAME}.lnk"
    CreateShortCut "$DESKTOP\${PRODUCT_NAME}.lnk" "$INSTDIR\${PRODUCT_NAME}.exe"
  ${EndIf}

  ; Start Menu shortcuts (no overwrite)
  CreateDirectory "$SMPROGRAMS\${PRODUCT_NAME}"
  ${IfNot} ${FileExists} "$SMPROGRAMS\${PRODUCT_NAME}\${PRODUCT_NAME}.lnk"
    CreateShortCut "$SMPROGRAMS\${PRODUCT_NAME}\${PRODUCT_NAME}.lnk" "$INSTDIR\${PRODUCT_NAME}.exe"
  ${EndIf}

  ; Start Menu uninstall shortcut -> bundle uninstaller
  ${IfNot} ${FileExists} "$SMPROGRAMS\${PRODUCT_NAME}\Uninstall.lnk"
    CreateShortCut "$SMPROGRAMS\${PRODUCT_NAME}\Uninstall.lnk" "$INSTDIR\Uninstall-bundle.exe"
  ${EndIf}

  ; Write bundle uninstaller
  WriteUninstaller "$INSTDIR\Uninstall-bundle.exe"
SectionEnd

;--------------------------------
; Uninstall Section
;--------------------------------
Section "Uninstall"
  SetShellVarContext current

  ; Remove OfficeCLI first (safe, standalone file)
  Delete "$LOCALAPPDATA\OfficeCli\officecli.exe"
  RMDir "$LOCALAPPDATA\OfficeCli"

  ; Remove shortcuts
  Delete "$DESKTOP\${PRODUCT_NAME}.lnk"
  RMDir /r "$SMPROGRAMS\${PRODUCT_NAME}"

  ; Delegate AionUI cleanup to its own uninstaller.
  ; NO _?= — that would make it run in-place, which conflicts with our
  ; Uninstall-bundle.exe residing in $INSTDIR. Without _?=, NSIS copies
  ; the uninstaller to %TEMP% and runs it from there asynchronously,
  ; which deletes everything after we exit.
  ${If} ${FileExists} "$INSTDIR\Uninstall ${PRODUCT_NAME}.exe"
    ExecWait '"$INSTDIR\Uninstall ${PRODUCT_NAME}.exe" /S' $0
  ${EndIf}

  SetAutoClose true
SectionEnd
