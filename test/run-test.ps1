$ErrorActionPreference = 'Stop'
$exe = "c:\Users\Administrator\Desktop\aionui\output\AionUi-2.1.37-bundle-win-x64.exe"
$testDir = "C:\test\AionUi-Bundle-Final"

# Cleanup
if (Test-Path $testDir) { Remove-Item -Recurse -Force $testDir -ErrorAction Stop }

Write-Host "=== INSTALL ==="
$proc = Start-Process -FilePath $exe -ArgumentList "/S /D=$testDir" -Wait -NoNewWindow -PassThru
Write-Host "Exit: $($proc.ExitCode)"

$ok = 0
$fail = 0

function Check($label, [ScriptBlock]$test) {
    $global:scriptCounter++
    if (& $test) {
        Write-Host "  PASS: $label" -ForegroundColor Green
        $script:ok++
    } else {
        Write-Host "  FAIL: $label" -ForegroundColor Red
        $script:fail++
    }
}

$script:ok = 0
$script:fail = 0

Write-Host "`n=== VERIFY ==="
Check "AionUi.exe" { Test-Path "$testDir\AionUi.exe" }
Check "officecli.exe" { Test-Path "$env:LOCALAPPDATA\OfficeCli\officecli.exe" }
Check "Desktop shortcut" { Test-Path "$env:USERPROFILE\Desktop\AionUi.lnk" }
Check "Start Menu shortcut" { Test-Path "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\AionUi\AionUi.lnk" }
Check "Uninstall-bundle.exe" { Test-Path "$testDir\Uninstall-bundle.exe" }

Write-Host "`n=== UNINSTALL ==="
$uninst = "$testDir\Uninstall-bundle.exe"
# Uninstall — just /S, no _?= (avoids self-deletion crash)
$proc2 = Start-Process -FilePath $uninst -ArgumentList "/S" -Wait -NoNewWindow -PassThru
Write-Host "Exit: $($proc2.ExitCode)"
Start-Sleep -Seconds 3

Write-Host "`n=== VERIFY CLEANUP ==="
Check "AionUi removed" { -not (Test-Path "$testDir\AionUi.exe") }
Check "officecli removed" { -not (Test-Path "$env:LOCALAPPDATA\OfficeCli\officecli.exe") }
Check "Desktop shortcut removed" { -not (Test-Path "$env:USERPROFILE\Desktop\AionUi.lnk") }

Write-Host "`n=== $ok PASS / $fail FAIL ===" -ForegroundColor $(if ($fail -eq 0) { 'Green' } else { 'Red' })

# Cleanup
if (Test-Path $testDir) { Remove-Item -Recurse -Force $testDir -ErrorAction SilentlyContinue }
