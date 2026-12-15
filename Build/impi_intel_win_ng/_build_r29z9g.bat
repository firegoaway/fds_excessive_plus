@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
set LIST=%*
if "%LIST%"=="" set LIST=evac_plus read dump main
set FFLAGS=/c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%"
for %%F in (%LIST%) do (
  echo === R29z9-G compile %%F.f90 ===
  ifx %FFLAGS% /object:"%CD%\%%F.obj" ..\..\Source\fds5ng\%%F.f90 > compile_r29z9g_%%F.log 2>&1
  if errorlevel 1 (echo FAILED: %%F.f90 & type compile_r29z9g_%%F.log & exit /b 1)
)
echo === R29z9-G link ===
call LINK_MONOLITHIC_NO_IPO.bat
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
