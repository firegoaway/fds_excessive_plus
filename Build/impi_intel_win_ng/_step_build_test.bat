@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
echo === Compiling init.f90 ===
ifx -c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="" -DBUILDDATE_PP="" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/init.f90
if errorlevel 1 (
    echo COMPILE FAILED, trying with /Qipo...
    ifx -c -D_WIN32 /Qipo /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- -fpp -DGITHASH_PP="-" -DGITDATE_PP="" -DBUILDDATE_PP="" -DWITH_MKL /I"D:\Intel\oneAPI\mkl\latest\include" ../../Source/fds5ng/init.f90
    if errorlevel 1 (
        echo COMPILE FAILED WITH QIPO TOO
        exit /b 1
    )
)
echo === Linking ===
call LINK_MONOLITHIC_NO_IPO.bat
if not exist fds5_impi_intel_win.exe (
    echo LINK FAILED
    exit /b 1
)
echo === Copying to test dir ===
copy /y fds5_impi_intel_win.exe "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\54483d3d_detectors\run_fdse_fixed\fdse.exe"
echo === Running test ===
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\54483d3d_detectors\run_fdse_fixed"
del 54483d3d.out 2>nul
.\fdse.exe 54483d3d_finish.fds
echo === Checking result ===
findstr /C:"Numerical Instability" 54483d3d.out >nul
if errorlevel 1 (
    echo *** TEST PASSED: No Numerical Instability ***
) else (
    echo !!! TEST FAILED: Numerical Instability still present !!!
)
type 54483d3d.out | findstr /C:"Max divergence" > div.txt
type div.txt | more +10
