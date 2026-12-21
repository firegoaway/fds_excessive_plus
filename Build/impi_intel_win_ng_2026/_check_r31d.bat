@echo off
rem R31d: quick syntax check of the changed modules only (type.f90 -> read.f90) in the R31c object dir.
call "D:\Intel\oneAPI\compiler\2026.2\env\vars.bat" intel64 >nul 2>&1
call "D:\Intel\oneAPI\mpi\2021.17\env\vars.bat" intel64 >nul 2>&1
call "D:\Intel\oneAPI\mkl\2026.2\env\vars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
set CFLAGS=-c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\2021.17\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\2021.17\env\..\include" /wrap-margin- -fpp -DWITH_MKL /I"D:\Intel\oneAPI\mkl\2026.2\include" /module:"%CD%"
ifx %CFLAGS% /object:"%CD%\type.obj" ..\..\Source\fds5ng\type.f90 > compile_r31d_check.log 2>&1
if errorlevel 1 (echo FAILED type & exit /b 1)
echo type OK
ifx %CFLAGS% /object:"%CD%\read.obj" ..\..\Source\fds5ng\read.f90 >> compile_r31d_check.log 2>&1
if errorlevel 1 (echo FAILED read & exit /b 1)
echo read OK
findstr /i /c:"error" /c:"warning #1" /c:"remark" compile_r31d_check.log
echo CHECK_DONE
