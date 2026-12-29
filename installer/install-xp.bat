@echo off
rem ======================================================================
rem  Installs (or updates) the MeshCentral agent built for Windows XP
rem  https://github.com/arsa-dev/MeshAgent-WinXP
rem
rem  Usage (as Administrator, with these files in the same folder):
rem     install-xp.bat               install or update
rem     install-xp.bat /debug        same, and write a log to MeshAgent.log
rem     install-xp.bat /uninstall    remove the service and its folder
rem
rem  Needs: meshagent-xp32.exe, xpcheck.exe and the .msh file of the device
rem  group (meshagent-xp32.msh, or any other .msh in the folder).
rem ======================================================================
setlocal
cd /d "%~dp0"
set "DEST=%ProgramFiles%\Mesh Agent"
set "SVC=Mesh Agent"
rem XP's sc.exe does not return reliable exit codes (and its messages are localized): the checks
rem are done on the registry with reg.exe, which does.
set "SVCKEY=HKLM\SYSTEM\CurrentControlSet\Services\Mesh Agent"

echo.
echo === MeshCentral agent for Windows XP ===
echo.

rem --- Administrator? (fsutil only works with administrator rights)
fsutil dirty query %SystemDrive% >nul 2>&1
if errorlevel 1 (
  echo ERROR: run this script as Administrator.
  goto :end
)

if /i "%~1"=="/uninstall" goto :uninstall

rem --- Required files
if not exist "meshagent-xp32.exe" ( echo ERROR: meshagent-xp32.exe is missing from this folder. & goto :end )
if not exist "xpcheck.exe" ( echo ERROR: xpcheck.exe is missing from this folder. & goto :end )
set "MSH="
if exist "meshagent-xp32.msh" set "MSH=meshagent-xp32.msh"
if not defined MSH for %%F in (*.msh) do if not defined MSH set "MSH=%%F"
if not defined MSH ( echo ERROR: the .msh file of the device group is missing. & goto :end )
echo Device group file: %MSH%

rem --- 1. Can this Windows load the agent?
echo.
echo [1/4] Checking compatibility...
xpcheck.exe meshagent-xp32.exe
if errorlevel 1 (
  echo.
  echo ERROR: this Windows cannot load the agent. Nothing was installed.
  echo Please report the output above.
  goto :end
)

rem --- 2. If the service exists, stop it (update)
echo.
echo [2/4] Preparing %DEST% ...
reg query "%SVCKEY%" /v ImagePath >nul 2>&1
if errorlevel 1 goto :no_service
echo The service already exists: stopping it to update.
sc stop "%SVC%" >nul 2>&1
rem The agent can hang while stopping (e.g. its desktop process crashed and Windows is still showing the
rem error message). It must be gone before going on: otherwise the new one never starts.
set /a WAITS=0
:stop_wait
ping -n 3 127.0.0.1 >nul
sc query "%SVC%" | find "STOPPED" >nul
if not errorlevel 1 goto :stopped
set /a WAITS+=1
if %WAITS% LSS 10 goto :stop_wait
echo The agent did not stop by itself: ending its process.
:stopped
taskkill /f /im MeshAgent.exe >nul 2>&1
ping -n 3 127.0.0.1 >nul
tasklist /fi "imagename eq MeshAgent.exe" 2>nul | find /i "MeshAgent.exe" >nul
if not errorlevel 1 ( echo ERROR: the old agent is still running. Restart the computer and try again. & goto :end )
:no_service
if not exist "%DEST%" mkdir "%DEST%"
copy /y "meshagent-xp32.exe" "%DEST%\MeshAgent.exe" >nul
if errorlevel 1 ( echo ERROR: could not copy MeshAgent.exe ^(still in use?^). & goto :end )
copy /y "%MSH%" "%DEST%\MeshAgent.msh" >nul
if errorlevel 1 ( echo ERROR: could not copy MeshAgent.msh. & goto :end )
if /i "%~1"=="/debug" (
  >>"%DEST%\MeshAgent.msh" echo controlChannelDebug=1
  echo Debug mode: log in "%DEST%\MeshAgent.log"
)

rem --- 3. Service (LocalSystem, automatic start, restarted if it fails)
echo.
echo [3/4] Registering the service...
rem If XP still has it "marked for deletion" (right after an uninstall), wait until it is gone.
set /a WAITS=0
:svc_wait
reg query "%SVCKEY%" /v DeleteFlag >nul 2>&1
if errorlevel 1 goto :svc_register
set /a WAITS+=1
if %WAITS% GTR 15 goto :svc_stuck
ping -n 3 127.0.0.1 >nul
goto :svc_wait
:svc_stuck
echo ERROR: the previous service is still being deleted. Restart the computer and try again.
goto :end
:svc_register
reg query "%SVCKEY%" /v ImagePath >nul 2>&1
if errorlevel 1 goto :svc_create
sc config "%SVC%" binPath= "\"%DEST%\MeshAgent.exe\"" start= auto DisplayName= "Mesh Agent" >nul 2>&1
goto :svc_verify
:svc_create
sc create "%SVC%" binPath= "\"%DEST%\MeshAgent.exe\"" start= auto DisplayName= "Mesh Agent" >nul 2>&1
:svc_verify
reg query "%SVCKEY%" /v ImagePath >nul 2>&1
if errorlevel 1 goto :svc_error
reg query "%SVCKEY%" /v ImagePath | find /i "MeshAgent.exe" >nul
if errorlevel 1 goto :svc_error
goto :svc_ready
:svc_error
echo ERROR: could not register the service:
sc qc "%SVC%"
goto :end
:svc_ready
sc description "%SVC%" "MeshCentral agent (Windows XP build)" >nul
sc failure "%SVC%" reset= 86400 actions= restart/60000/restart/60000/restart/60000 >nul

rem --- 4. Start and check
echo.
echo [4/4] Starting...
sc start "%SVC%" >nul 2>&1
ping -n 11 127.0.0.1 >nul
sc query "%SVC%" | find "RUNNING" >nul
if not errorlevel 1 goto :running
tasklist /fi "imagename eq MeshAgent.exe" 2>nul | find /i "MeshAgent.exe" >nul
if not errorlevel 1 goto :running
echo ERROR: the service is not running:
sc query "%SVC%"
goto :end
:running
echo.
echo OK: agent installed and running. It should appear in MeshCentral within 1-2 minutes.
echo If it does not: run again with /debug and check "%DEST%\MeshAgent.log".
goto :end

:uninstall
echo Uninstalling...
sc stop "%SVC%" >nul 2>&1
ping -n 6 127.0.0.1 >nul
sc delete "%SVC%" >nul 2>&1
rem XP takes a few seconds to really delete it: wait until it is gone
set /a WAITS=0
:un_wait
reg query "%SVCKEY%" >nul 2>&1
if errorlevel 1 goto :un_gone
set /a WAITS+=1
if %WAITS% GTR 15 goto :un_gone
ping -n 3 127.0.0.1 >nul
goto :un_wait
:un_gone
if exist "%DEST%" rmdir /s /q "%DEST%"
if exist "%DEST%" ( echo WARNING: could not completely remove "%DEST%". ) else ( echo OK: agent uninstalled. )

:end
echo.
pause
endlocal
