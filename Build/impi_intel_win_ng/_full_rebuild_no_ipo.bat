@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
set I_MPI_ROOT=D:\Intel\oneAPI\mpi\latest
set MKLLIBDIR=D:\Intel\oneAPI\mkl\latest\lib
echo Compiling step 1
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/prec.f90
if errorlevel 1 (
    echo FAILED at step 1
    exit /b 1
)
echo Compiling step 2
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/cons.f90
if errorlevel 1 (
    echo FAILED at step 2
    exit /b 1
)
echo Compiling step 3
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/type.f90
if errorlevel 1 (
    echo FAILED at step 3
    exit /b 1
)
echo Compiling step 4
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/mesh.f90
if errorlevel 1 (
    echo FAILED at step 4
    exit /b 1
)
echo Compiling step 5
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/devc.f90
if errorlevel 1 (
    echo FAILED at step 5
    exit /b 1
)
echo Compiling step 6
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/func.f90
if errorlevel 1 (
    echo FAILED at step 6
    exit /b 1
)
echo Compiling step 7
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/pois.f90
if errorlevel 1 (
    echo FAILED at step 7
    exit /b 1
)
echo Compiling step 8
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/turb.f90
if errorlevel 1 (
    echo FAILED at step 8
    exit /b 1
)
echo Compiling step 9
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/irad.f90
if errorlevel 1 (
    echo FAILED at step 9
    exit /b 1
)
echo Compiling step 10
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/radi.f90
if errorlevel 1 (
    echo FAILED at step 10
    exit /b 1
)
echo Compiling step 11
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/scrc.f90
if errorlevel 1 (
    echo FAILED at step 11
    exit /b 1
)
echo Compiling step 12
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/smvv.f90
if errorlevel 1 (
    echo FAILED at step 12
    exit /b 1
)
echo Compiling step 13
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/mpip.f90
if errorlevel 1 (
    echo FAILED at step 13
    exit /b 1
)
echo Compiling step 14
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/cut_face.f90
if errorlevel 1 (
    echo FAILED at step 14
    exit /b 1
)
echo Compiling step 15
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/part.f90
if errorlevel 1 (
    echo FAILED at step 15
    exit /b 1
)
echo Compiling step 16
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/vege.f90
if errorlevel 1 (
    echo FAILED at step 16
    exit /b 1
)
echo Compiling step 17
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/ctrl.f90
if errorlevel 1 (
    echo FAILED at step 17
    exit /b 1
)
echo Compiling step 18
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/ieva.f90
if errorlevel 1 (
    echo FAILED at step 18
    exit /b 1
)
echo Compiling step 20
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/evac_plus.f90
if errorlevel 1 (
    echo FAILED at step 20
    exit /b 1
)
echo Compiling step 21
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/hvac.f90
if errorlevel 1 (
    echo FAILED at step 21
    exit /b 1
)
echo Compiling step 22
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/mass.f90
if errorlevel 1 (
    echo FAILED at step 22
    exit /b 1
)
echo Compiling step 23
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/wall.f90
if errorlevel 1 (
    echo FAILED at step 23
    exit /b 1
)
echo Compiling step 24
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/fire.f90
if errorlevel 1 (
    echo FAILED at step 24
    exit /b 1
)
echo Compiling step 25
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/velo.f90
if errorlevel 1 (
    echo FAILED at step 25
    exit /b 1
)
echo Compiling step 26
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/pres.f90
if errorlevel 1 (
    echo FAILED at step 26
    exit /b 1
)
echo Compiling step 27
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/init.f90
if errorlevel 1 (
    echo FAILED at step 27
    exit /b 1
)
echo Compiling step 28
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/dump.f90
if errorlevel 1 (
    echo FAILED at step 28
    exit /b 1
)
echo Compiling step 29
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/read.f90
if errorlevel 1 (
    echo FAILED at step 29
    exit /b 1
)
echo Compiling step 30
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/divg.f90
if errorlevel 1 (
    echo FAILED at step 30
    exit /b 1
)
echo Compiling step 31
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\env\..\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="""" -DBUILDDATE_PP=""Сб-11.07.2026-07:20-"" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include"  ../../Source/fds5ng/main.f90
if errorlevel 1 (
    echo FAILED at step 31
    exit /b 1
)
echo === Linking ===
call LINK_MONOLITHIC_NO_IPO.bat
if not exist fds5_impi_intel_win.exe (
    echo LINK FAILED
    exit /b 1
)