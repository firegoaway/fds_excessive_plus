@echo off
rem R31a: сборка с фиксами (симметричный EXTERNAL BCAST, закрытие юнитов до MPI_FINALize)
rem и авто-версией: version_pp.inc генерируется из актуального git-тега и даты сборки.
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
rem R31a: MSVC link.exe должен резолвиться раньше GNU link.exe из git (usr/bin),
rem иначе ifx-линковка падает с LNK1104 'ifconsol.lib' под bash-наследованным PATH.
set "PATH=C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64;%PATH%"
rem и библиотеки Fortran-рантайма (ifconsol.lib) явно в LIB — setvars в 2023.2.1 их не добавляет
set "LIB=D:\Intel\oneAPI\compiler\2023.2.1\windows\compiler\lib\intel64_win;%LIB%"
cd /d "%~dp0"
for /f "tokens=1 delims=-" %%i in ('git describe --tags --abbrev^=0') do set FDSVER=%%i
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd"') do set BDATE=%%i
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format HH:mm"') do set BTIME=%%i
call "%~dp0make_version_inc.bat"
echo Version: EXCESSIVE+ %FDSVER%   Build: %BDATE% %BTIME%
echo === R31j compile cons/main/dump ===
set CFLAGS=-c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"
ifx %CFLAGS% ..\..\Source\fds5ng\cons.f90 > compile_r31j.log 2>&1
if errorlevel 1 (echo FAILED cons & type compile_r31j.log & exit /b 1)
ifx %CFLAGS% ..\..\Source\fds5ng\main.f90 >> compile_r31j.log 2>&1
if errorlevel 1 (echo FAILED main & type compile_r31j.log & exit /b 1)
ifx %CFLAGS% ..\..\Source\fds5ng\dump.f90 >> compile_r31j.log 2>&1
if errorlevel 1 (echo FAILED dump & type compile_r31j.log & exit /b 1)
del /Q fds5_impi_intel_win.exe 2>nul
call "%~dp0LINK_MONOLITHIC_NO_IPO.bat"
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & type link_r31j.log 2>nul & exit /b 1)
copy /Y fds5_impi_intel_win.exe ..\..\Source\test\fdse.exe >nul
echo BUILD_OK
certutil -hashfile ..\..\Source\test\fdse.exe MD5 | findstr /v ":"
