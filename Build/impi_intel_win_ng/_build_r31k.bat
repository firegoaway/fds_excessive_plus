@echo off
rem R31a: правка Юрия (порт FDS6 MERGE/equalization) — перекомпиляция cons/divg/read + линк.
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
rem MSVC link.exe раньше GNU link.exe из git usr/bin; ifconsol.lib явно в LIB.
set "PATH=C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64;%PATH%"
set "LIB=D:\Intel\oneAPI\compiler\2023.2.1\windows\compiler\lib\intel64_win;%LIB%"
cd /d "%~dp0"
call "%~dp0make_version_inc.bat"
echo === R31k compile cons/divg/read ===
set CFLAGS=-c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"
ifx %CFLAGS% ..\..\Source\fds5ng\cons.f90 > compile_r31k.log 2>&1
if errorlevel 1 (echo FAILED cons & type compile_r31k.log & exit /b 1)
ifx %CFLAGS% ..\..\Source\fds5ng\read.f90 >> compile_r31k.log 2>&1
if errorlevel 1 (echo FAILED read & type compile_r31k.log & exit /b 1)
ifx %CFLAGS% ..\..\Source\fds5ng\divg.f90 >> compile_r31k.log 2>&1
if errorlevel 1 (echo FAILED divg & type compile_r31k.log & exit /b 1)
del /Q fds5_impi_intel_win.exe 2>nul
call "%~dp0LINK_MONOLITHIC_NO_IPO.bat"
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
copy /Y fds5_impi_intel_win.exe ..\..\Source\test\fdse.exe >nul
echo BUILD_OK
certutil -hashfile ..\..\Source\test\fdse.exe MD5 | findstr /v ":"
