@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
echo === R31c compile read.f90 ===
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/read.f90 > compile_r31c.log 2>&1
if errorlevel 1 (echo FAILED read & type compile_r31c.log & exit /b 1)
echo === R31c compile dump.f90 ===
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/dump.f90 >> compile_r31c.log 2>&1
if errorlevel 1 (echo FAILED dump & type compile_r31c.log & exit /b 1)
echo === R31c link ===
del /Q fds5_impi_intel_win.exe 2>nul
call "%~dp0LINK_MONOLITHIC_NO_IPO.bat"
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
