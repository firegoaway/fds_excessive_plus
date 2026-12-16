@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 > setvars_r31.log 2>&1
echo LIB=%LIB% > env_r31.log
echo LIBPATH=%LIBPATH% >> env_r31.log
echo PATH_HEAD=%PATH:~0,400% >> env_r31.log
where ifx >> env_r31.log 2>&1
where link >> env_r31.log 2>&1
dir /b "D:\Intel\oneAPI\compiler\latest\lib\ifconsol.lib" >> env_r31.log 2>&1
dir /b "D:\Intel\oneAPI\compiler\latest\bin\ifx.exe" >> env_r31.log 2>&1
