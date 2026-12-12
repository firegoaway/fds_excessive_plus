@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\evac_plus_validation\evacplus\reg_fire_new"
..\fdse_new.exe 54483d3d_detectors.fds > run.log 2>&1
