@echo off
rem builds the touchdesigner operator. usage: build_top.bat [output name, default ForesightTOP]
rem touchdesigner keeps a loaded dll locked: set the CPlusPlus TOP's Unload Plugin on, build, then off again
call "C:\BuildTools\VS2022\VC\Auxiliary\Build\vcvars64.bat" >nul
cd /d "%~dp0"
if not exist build mkdir build
set NAME=%1
if "%NAME%"=="" set NAME=ForesightTOP
cl /nologo /LD /O2 /MD /EHsc /std:c++17 /W3 /Itd_api ForesightTOP.cpp /Fo:build\ /Fe:build\%NAME%.dll
