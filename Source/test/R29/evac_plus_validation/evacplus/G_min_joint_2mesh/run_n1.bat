@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
set I_MPI_ROOT=D:\Intel\oneAPI\mpi\latest
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\evac_plus_validation\evacplus\G_min_joint_2mesh"
mpiexec -n 1 -localonly ..\fdse.exe mpi2.fds > run_n1.log 2>&1
