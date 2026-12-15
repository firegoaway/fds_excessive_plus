@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
echo === CRT check (DEFAULTLIB of existing objects) ===
dumpbin /DIRECTIVES isob.obj | findstr DEFAULTLIB
dumpbin /DIRECTIVES main.obj | findstr DEFAULTLIB
dumpbin /DIRECTIVES evac_pathfinder.obj 2>nul | findstr DEFAULTLIB
echo === R29z9-A compile evac_pathfinder.cpp ===
icx /nologo /O2 /D_WIN32 /std:c++17 /EHsc /MT /c ..\..\Source\fds5ng\evac_pathfinder.cpp /Fo:evac_pathfinder.obj > compile_r29z9a_cpp.log 2>&1
if errorlevel 1 (echo FAILED: evac_pathfinder.cpp & type compile_r29z9a_cpp.log & exit /b 1)
dumpbin /DIRECTIVES evac_pathfinder.obj | findstr DEFAULTLIB
echo === R29z9-A compile evac_plus.f90 ===
set FFLAGS=/c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%"
ifx %FFLAGS% /object:"%CD%\evac_plus.obj" ..\..\Source\fds5ng\evac_plus.f90 > compile_r29z9a_evac_plus.log 2>&1
if errorlevel 1 (echo FAILED: evac_plus.f90 & type compile_r29z9a_evac_plus.log & exit /b 1)
echo === R29z9-A link ===
call LINK_MONOLITHIC_NO_IPO.bat
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
