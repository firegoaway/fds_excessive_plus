@echo off
rem Генерирует Source\fds5ng\version_pp.inc из актуального git-тега и даты сборки.
rem Вызывается сборочными скриптами ПЕРЕД компиляцией cons.f90 (cons.f90 делает INCLUDE).
rem Версия в .out/.smv всегда равна последнему тегу репозитория (правило владельца 17.12.2026).
cd /d "%~dp0"
for /f "tokens=1 delims=-" %%i in ('git describe --tags --abbrev^=0') do set FDSVER=%%i
if not defined FDSVER set FDSVER=unknown
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd"') do set BDATE=%%i
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format HH:mm"') do set BTIME=%%i
> "..\..\Source\fds5ng\version_pp.inc" echo CHARACTER(20) :: VERSION_STRING='EXCESSIVE+ %FDSVER%'
>>"..\..\Source\fds5ng\version_pp.inc" echo CHARACTER(20) :: COMPILE_DATE='%BDATE% %BTIME%'
echo Version: EXCESSIVE+ %FDSVER%   Build: %BDATE% %BTIME%
