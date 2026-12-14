@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
icx /nologo /O2 /DEVPF_DEBUG /std:c++17 /EHsc /MT /W3 /I"E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\fds5ng" /Fe:test.exe "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\fds5ng\evac_pathfinder.cpp" test_main.cpp > build.log 2>&1
if errorlevel 1 (type build.log & exit /b 1)
test.exe
