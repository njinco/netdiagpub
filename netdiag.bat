@echo off
setlocal EnableExtensions EnableDelayedExpansion

:: ── Timestamp (safe for folder/file names)
for /f %%i in ('powershell -NoP -C "(Get-Date).ToString(\"yyyyMMdd_HHmmss\")"') do set TS=%%i

:: ── Output folder on Desktop
set "OUTDIR=%USERPROFILE%\Desktop\NetDiag_%COMPUTERNAME%_%TS%"
mkdir "%OUTDIR%" >nul 2>&1

:: ── Admin check
net session >nul 2>&1
if %errorlevel%==0 (set "ISADMIN=Yes") else (set "ISADMIN=No")

:: ── Master report
set "REPORT=%OUTDIR%\_MASTER_REPORT.txt"
echo =============================================== > "%REPORT%"
echo Network Diagnostics Report                     >> "%REPORT%"
echo Generated: %DATE% %TIME%                       >> "%REPORT%"
echo Computer: %COMPUTERNAME%                       >> "%REPORT%"
echo User: %USERDOMAIN%\%USERNAME%                  >> "%REPORT%"
echo Admin: %ISADMIN%                               >> "%REPORT%"
echo =============================================== >> "%REPORT%"
echo.                                                >> "%REPORT%"

:: ── Basic system info
set "BASIC=%OUTDIR%\basic_info.txt"
(
  echo === Basic Info ===
  echo Date/Time: %DATE% %TIME%
  echo Computer: %COMPUTERNAME%
  echo User: %USERDOMAIN%\%USERNAME%
  echo Admin: %ISADMIN%
  echo Architecture: %PROCESSOR_ARCHITECTURE%
  hostname
  for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /c:"DNS Suffix Search List" /c:"Primary Dns Suffix"') do @echo    %%a
  echo.
  ver
  systeminfo | findstr /B /C:"OS Name" /C:"OS Version" /C:"System Type" /C:"Original Install Date" /C:"System Boot Time" /C:"Time Zone"
  echo.
  for /f "tokens=1,* delims=:" %%a in ('net statistics workstation ^| find "Statistics since"') do @echo %%a:%%b
) > "%BASIC%" 2>&1
echo - basic_info.txt >> "%REPORT%"

:: ── IP config
ipconfig /all > "%OUTDIR%\ipconfig_all.txt"
echo - ipconfig_all.txt >> "%REPORT%"

:: ── Routes
route print > "%OUTDIR%\routes.txt"
echo - routes.txt >> "%REPORT%"

:: ── ARP cache
arp -a > "%OUTDIR%\arp_cache.txt"
echo - arp_cache.txt >> "%REPORT%"

:: ── DNS cache
ipconfig /displaydns > "%OUTDIR%\dns_cache.txt" 2>nul
echo - dns_cache.txt >> "%REPORT%"

:: ── Name resolution tests
(
  nslookup localhost
  nslookup google.com
  nslookup microsoft.com
  ping -n 4 8.8.8.8
  ping -n 4 google.com
) > "%OUTDIR%\name_resolution_tests.txt" 2>&1
echo - name_resolution_tests.txt >> "%REPORT%"

:: ── Active connections
netstat -ano > "%OUTDIR%\netstat_ano.txt"
echo - netstat_ano.txt >> "%REPORT%"

:: ── Processes
tasklist /v > "%OUTDIR%\processes.txt"
echo - processes.txt >> "%REPORT%"

:: ── Services
sc query type= service state= all > "%OUTDIR%\services.txt" 2>&1
echo - services.txt >> "%REPORT%"

:: ── Drivers
driverquery /v > "%OUTDIR%\drivers.txt" 2>&1
echo - drivers.txt >> "%REPORT%"

:: ── Firewall profiles
netsh advfirewall show allprofiles > "%OUTDIR%\firewall_profiles.txt" 2>&1
echo - firewall_profiles.txt >> "%REPORT%"

:: ── Network adapters
(
  powershell -NoP -C "Get-NetAdapter | Sort-Object Status,Name | Format-Table -Auto"
  powershell -NoP -C "Get-NetIPConfiguration | Format-List"
) > "%OUTDIR%\adapters.txt" 2>&1
echo - adapters.txt >> "%REPORT%"

:: ── Wi-Fi details
(
  netsh wlan show interfaces
  netsh wlan show profiles
  netsh wlan show networks mode=bssid
) > "%OUTDIR%\wifi_info.txt" 2>&1
echo - wifi_info.txt >> "%REPORT%"

:: ── Hotfixes
powershell -NoP -C "Get-HotFix | Sort-Object InstalledOn | Format-Table -Auto" > "%OUTDIR%\hotfixes.txt" 2>nul
if %errorlevel% neq 0 wmic qfe list full >> "%OUTDIR%\hotfixes.txt" 2>&1
echo - hotfixes.txt >> "%REPORT%"

:: ── Shares
net share > "%OUTDIR%\shares.txt" 2>&1
echo - shares.txt >> "%REPORT%"
net session > "%OUTDIR%\sessions.txt" 2>&1
echo - sessions.txt (admin only) >> "%REPORT%"

:: ── Public IP
powershell -NoP -C "try { (Invoke-RestMethod -Uri 'https://api.ipify.org') } catch { 'Unavailable' }" > "%OUTDIR%\public_ip.txt" 2>&1
echo - public_ip.txt >> "%REPORT%"

:: ── Default gateway ping
(
  for /f "tokens=2 delims=:" %%g in ('ipconfig ^| findstr /R /C:"Default Gateway.*[0-9]"') do (
    for /f "tokens=1" %%h in ("%%g") do (
      ping -n 4 %%h
    )
  )
) > "%OUTDIR%\default_gateway_ping.txt" 2>&1
echo - default_gateway_ping.txt >> "%REPORT%"

:: ── Domain info
(
  whoami /upn
  whoami /groups
  nltest /dsgetdc:%USERDOMAIN% 2>nul
) > "%OUTDIR%\domain_info.txt" 2>&1
echo - domain_info.txt >> "%REPORT%"

:: ── Summary
echo. >> "%REPORT%"
echo Files saved to: %OUTDIR% >> "%REPORT%"

:: ── Auto ZIP (Windows 10+ has tar.exe)
set "ZIPFILE=%OUTDIR%.zip"
echo Creating ZIP archive...
tar -a -c -f "%ZIPFILE%" -C "%OUTDIR%" . >nul 2>&1

if exist "%ZIPFILE%" (
    echo ZIP archive created: "%ZIPFILE%" >> "%REPORT%"
    echo ZIP archive created: "%ZIPFILE%"
) else (
    echo ZIP creation failed. >> "%REPORT%"
    echo ZIP creation failed.
)

echo Done.
pause
endlocal