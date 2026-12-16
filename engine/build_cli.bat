@echo off
rem builds the command-line test program for the engine core
call "C:\BuildTools\VS2022\VC\Auxiliary\Build\vcvars64.bat" >nul
cd /d "%~dp0"
if not exist build mkdir build
cl /nologo /O2 /MD /EHsc /std:c++17 /W3 fs_cli.cpp /Fo:build\ /Fe:build\fs_cli.exe
