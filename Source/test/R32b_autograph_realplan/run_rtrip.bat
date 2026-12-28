@echo off
cd /d "%~dp0"
"..\fdse.exe" agR_rtrip.fds > run_rtrip.log 2>&1
