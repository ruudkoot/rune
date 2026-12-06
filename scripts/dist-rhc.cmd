@echo off
if exist "%~dp0..\lib\rhc\rhc.layer\" goto with_snapshot
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rhc\rhc.rbc" --share "%~dp0..\lib\rhc" %*
exit /b %ERRORLEVEL%
:with_snapshot
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rhc\rhc.rbc" --share "%~dp0..\lib\rhc" --snapshot "%~dp0..\lib\rhc\rhc.layer" %*
