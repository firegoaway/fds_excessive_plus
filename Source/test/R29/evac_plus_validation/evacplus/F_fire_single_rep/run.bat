@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\evac_plus_validation\evacplus\F_fire_single_rep"
..\fdse_new.exe 54483d3d_detectors_evplus.fds > run.log 2>&1
