@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
set I_MPI_ROOT=D:\Intel\oneAPI\mpi\latest
cd /d "%~dp0"
"..\evacplus\fdse_new.exe" s14a.fds > run.log 2>&1
