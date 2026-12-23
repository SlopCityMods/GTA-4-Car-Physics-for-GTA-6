@echo off
rem Builds Gta4CarPhysics.asi in the folder above this one. Copy it to the plugins folder to use it.
call "C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
cd /d "%~dp0"
cl /nologo /std:c++17 /O2 /MT /W3 /EHsc /LD gta4carphysics.cpp /Fo"%TEMP%\g4.obj" /Fe"..\Gta4CarPhysics.asi" /link /NOIMPLIB /NOEXP
