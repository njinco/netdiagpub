@echo off
setlocal EnableExtensions EnableDelayedExpansion

:: ---- Args
set "NO_NET=0"
set "NO_PAUSE=0"
set "NO_PS=0"
for %%A in (%*) do (
  if /I "%%~A"=="--no-network" set "NO_NET=1"
  if /I "%%~A"=="--no-pause" set "NO_PAUSE=1"
  if /I "%%~A"=="--no-powershell" set "NO_PS=1"
  if /I "%%~A"=="--no-ps" set "NO_PS=1"
)

set "HAS_WMIC=0"
where wmic >nul 2>&1 && set "HAS_WMIC=1"
set "HAS_PS=0"
set "PS_EXE="
if "%NO_PS%"=="0" (
  for %%P in (powershell.exe pwsh.exe) do (
    if "!HAS_PS!"=="0" (
      where %%P >nul 2>&1 && (
        %%P -NoProfile -NonInteractive -Command "exit 0" >nul 2>&1
        if not errorlevel 1 (
          set "HAS_PS=1"
          set "PS_EXE=%%P"
        )
      )
    )
  )
)

:: ── Timestamp (safe for folder/file names)
set "TS="
if "%HAS_WMIC%"=="1" (
  for /f "tokens=2 delims==" %%i in ('wmic os get LocalDateTime /value 2^>nul ^| find "="') do set "LDT=%%i"
  if defined LDT set "TS=%LDT:~0,8%_%LDT:~8,6%"
)
if not defined TS (
  set "TS=%DATE%_%TIME%"
  set "TS=%TS:/=-%"
  set "TS=%TS::=-%"
  set "TS=%TS: =0%"
)

:: ── Output folder on Desktop
set "OUTDIR=%USERPROFILE%\Desktop\NetDiag_%COMPUTERNAME%_%TS%"
mkdir "%OUTDIR%" >nul 2>&1
if not exist "%OUTDIR%" (
  set "OUTDIR=%TEMP%\NetDiag_%COMPUTERNAME%_%TS%"
  mkdir "%OUTDIR%" >nul 2>&1
)
if not exist "%OUTDIR%" (
  echo Failed to create output directory.
  endlocal
  exit /b 1
)

:: ── Admin check
set "ISADMIN=No"
whoami /groups 2>nul | find "S-1-5-32-544" >nul && set "ISADMIN=Yes"
if "%ISADMIN%"=="No" (
  net session >nul 2>&1 && set "ISADMIN=Yes"
)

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
  echo Hostname:
  hostname
  echo DNS suffix(es):
  if "%HAS_WMIC%"=="1" (
    wmic nicconfig where IPEnabled=TRUE get DNSDomain /value
  ) else (
    for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /c:"DNS Suffix Search List" /c:"Primary Dns Suffix"') do @echo    %%a
  )
  echo.
  echo === OS Info ===
  ver
  systeminfo ^| findstr /B /C:"OS Name" /C:"OS Version" /C:"System Type" /C:"Original Install Date" /C:"System Boot Time" /C:"Time Zone"
  echo.
  echo === Uptime (approx) ===
  if "%HAS_WMIC%"=="1" (
    wmic os get LastBootUpTime /value
  ) else (
    for /f "tokens=1,* delims=:" %%a in ('net statistics workstation ^| find "Statistics since"') do @echo %%a:%%b
  )
) > "%BASIC%" 2>&1
echo - basic_info.txt >> "%REPORT%"

:: ── IP configuration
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
if "%NO_NET%"=="1" (
  echo Skipped due to --no-network. > "%OUTDIR%\name_resolution_tests.txt"
) else (
  (
    echo === nslookup ===
    nslookup localhost
    nslookup google.com
    nslookup microsoft.com
    echo.
    echo === ping ===
    ping -n 4 8.8.8.8
    ping -n 4 google.com
  ) > "%OUTDIR%\name_resolution_tests.txt" 2>&1
)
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

:: ── Network adapters (WMIC/PowerShell/built-in)
set "ADAPTERS=%OUTDIR%\adapters.txt"
(
  if "%HAS_WMIC%"=="1" (
    wmic nic get Name,NetEnabled,MACAddress,Speed /format:table
    echo.
    wmic nicconfig where IPEnabled^=TRUE get Description,IPAddress,IPSubnet,DefaultIPGateway,DNSDomain,DNSServerSearchOrder /format:list
  ) else if "%HAS_PS%"=="1" (
    "!PS_EXE!" -NoProfile -NonInteractive -Command "Get-WmiObject Win32_NetworkAdapter ^| Select-Object Name,NetEnabled,MACAddress,Speed ^| Format-Table -Auto"
    echo.
    "!PS_EXE!" -NoProfile -NonInteractive -Command "Get-WmiObject Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=TRUE' ^| Select-Object Description,IPAddress,IPSubnet,DefaultIPGateway,DNSDomain,DNSServerSearchOrder ^| Format-List"
  ) else (
    echo WMIC and PowerShell not available or disabled; adapter details limited.
    ipconfig /all
  )
) > "%ADAPTERS%" 2>&1
echo - adapters.txt >> "%REPORT%"

:: ── Wi-Fi details
(
  netsh wlan show interfaces
  netsh wlan show profiles
  if "%NO_NET%"=="1" (
    echo.
    echo Skipped netsh wlan show networks due to --no-network.
  ) else (
    netsh wlan show networks mode=bssid
  )
) > "%OUTDIR%\wifi_info.txt" 2>&1
echo - wifi_info.txt >> "%REPORT%"

:: ── Hotfixes
if "%HAS_WMIC%"=="1" (
  wmic qfe list full > "%OUTDIR%\hotfixes.txt" 2>&1
) else if "%HAS_PS%"=="1" (
  "!PS_EXE!" -NoProfile -NonInteractive -Command "Get-HotFix ^| Sort-Object InstalledOn ^| Format-Table -Auto" > "%OUTDIR%\hotfixes.txt" 2>&1
) else (
  echo WMIC and PowerShell not available or disabled; hotfix list not collected. > "%OUTDIR%\hotfixes.txt"
)
echo - hotfixes.txt >> "%REPORT%"

:: ── Shares / sessions
net share > "%OUTDIR%\shares.txt" 2>&1
echo - shares.txt >> "%REPORT%"
net session > "%OUTDIR%\sessions.txt" 2>&1
echo - sessions.txt (admin only) >> "%REPORT%"

:: ── Public IP (best effort)
if "%NO_NET%"=="1" (
  echo Skipped due to --no-network. > "%OUTDIR%\public_ip.txt"
) else (
  set "PUBLIC_IP="
  for /f "tokens=2 delims=: " %%a in ('nslookup myip.opendns.com resolver1.opendns.com 2^>nul ^| findstr /R /C:"^Address:"') do set "PUBLIC_IP=%%a"
  if defined PUBLIC_IP (
    echo !PUBLIC_IP! > "%OUTDIR%\public_ip.txt"
  ) else (
    echo Unavailable > "%OUTDIR%\public_ip.txt"
  )
)
echo - public_ip.txt >> "%REPORT%"

:: ── Default gateway reachability
if "%NO_NET%"=="1" (
  echo Skipped due to --no-network. > "%OUTDIR%\default_gateway_ping.txt"
) else (
  (
    echo === Default Gateway Ping (IPv4) ===
    for /f "tokens=1,2,3" %%a in ('route print -4 ^| findstr /R "^[ ]*0\.0\.0\.0[ ]*0\.0\.0\.0"') do (
      set "GW4=%%c"
      if not "!GW4!"=="0.0.0.0" (
        echo Pinging !GW4! ...
        ping -n 4 !GW4!
        echo.
      )
    )
    echo === Default Gateway Ping (IPv6) ===
    for /f "tokens=1,2,3,4" %%a in ('route print -6 ^| findstr /R "^[ ]*[0-9][0-9]*[ ]*[0-9][0-9]*[ ]*::/0"') do (
      set "GW6=%%d"
      if /I not "!GW6!"=="On-link" (
        echo Pinging !GW6! ...
        ping -n 4 -6 !GW6!
        echo.
      ) else (
        echo Default IPv6 route is On-link.
      )
    )
  ) > "%OUTDIR%\default_gateway_ping.txt" 2>&1
)
echo - default_gateway_ping.txt >> "%REPORT%"

:: ── Domain / AD info (if domain joined)
(
  whoami /upn
  whoami /groups
  if "%NO_NET%"=="1" (
    echo Skipped nltest due to --no-network.
  ) else (
    nltest /dsgetdc:%USERDOMAIN% 2>nul
  )
) > "%OUTDIR%\domain_info.txt" 2>&1
echo - domain_info.txt >> "%REPORT%"

:: ── Summary
echo. >> "%REPORT%"
echo Files saved to: %OUTDIR% >> "%REPORT%"

:: ── Auto ZIP (prefer tar; PowerShell fallback; otherwise leave folder)
set "ZIPFILE=%OUTDIR%.zip"
echo Creating ZIP archive...
set "HAS_TAR=0"
where tar >nul 2>&1
if %errorlevel%==0 set "HAS_TAR=1"
if "%HAS_TAR%"=="1" (
  tar -a -c -f "%ZIPFILE%" -C "%OUTDIR%" . >nul 2>&1
)
if not exist "%ZIPFILE%" if "%HAS_PS%"=="1" (
  "!PS_EXE!" -NoProfile -NonInteractive -Command "Compress-Archive -Path '%OUTDIR%\*' -DestinationPath '%ZIPFILE%' -Force" >nul 2>&1
)

if exist "%ZIPFILE%" (
    echo ZIP archive created: "%ZIPFILE%" >> "%REPORT%"
    echo ZIP archive created: "%ZIPFILE%"
    echo Removing working folder...
    rmdir /s /q "%OUTDIR%"
    if not exist "%OUTDIR%" (
        echo Working folder removed; left with ZIP: "%ZIPFILE%"
    ) else (
        echo Warning: could not remove working folder (check permissions).
    )
) else (
    if "%HAS_TAR%"=="0" (
        echo tar not available; ZIP skipped. Working folder left intact at:
        echo   %OUTDIR%
        echo ZIP skipped (tar not available). >> "%REPORT%"
    ) else (
        echo ZIP creation failed. Working folder left intact at:
        echo   %OUTDIR%
        echo ZIP creation failed. >> "%REPORT%"
    )
)

echo Done.
if "%NO_PAUSE%"=="0" pause
endlocal
