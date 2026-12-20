@echo off
rem R31b (release): CELL_CENTERED SLCF placement (FDS6 port) in read.f90 - recompile cons (version_pp.inc) + read, link.
rem Toolchain pinned to ifx 2023.2.1 (compiler\2023.2.1) to match the R31a objects and the R31a link:
rem top-level setvars.bat now resolves compiler\latest -> 2025.3 (verified 21.12.2026: compile log "Version 2025.3.0"),
rem mixing objects from two ifx versions in one link is not allowed.
call "D:\Intel\oneAPI\compiler\2023.2.1\env\vars.bat" intel64 >nul 2>&1
call "D:\Intel\oneAPI\mpi\2021.17\env\vars.bat" intel64 >nul 2>&1
call "D:\Intel\oneAPI\mkl\latest\env\vars.bat" intel64 >nul 2>&1
rem MSVC link.exe earlier than GNU link.exe from git usr/bin; ifconsol.lib explicitly in LIB.
set "PATH=C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64;%PATH%"
set "LIB=D:\Intel\oneAPI\compiler\2023.2.1\windows\compiler\lib\intel64_win;%LIB%"
cd /d "%~dp0"
call "%~dp0make_version_inc.bat"
where ifx
echo === R31b compile cons/read ===
set CFLAGS=-c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"
ifx /logo %CFLAGS% ..\..\Source\fds5ng\cons.f90 > compile_r31b_rel.log 2>&1
if errorlevel 1 (echo FAILED cons & type compile_r31b_rel.log & exit /b 1)
ifx /logo %CFLAGS% ..\..\Source\fds5ng\read.f90 >> compile_r31b_rel.log 2>&1
if errorlevel 1 (echo FAILED read & type compile_r31b_rel.log & exit /b 1)
del /Q fds5_impi_intel_win.exe 2>nul
call "%~dp0_link_r31b.bat"
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
certutil -hashfile fds5_impi_intel_win.exe MD5 | findstr /v ":"
