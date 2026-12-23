@echo off
if exist "%~dp0..\lib\rprolog\rprolog.layer\" if exist "%~dp0..\lib\rprolog\rprolog.support.layer\" goto with_both
if exist "%~dp0..\lib\rprolog\rprolog.support.layer\" goto with_support
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rprolog\rprolog.rbc" --share "%~dp0..\lib\rprolog" --runtime "%~dp0..\lib\rune\runtime" %*
exit /b %ERRORLEVEL%
:with_support
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rprolog\rprolog.rbc" --share "%~dp0..\lib\rprolog" --runtime "%~dp0..\lib\rune\runtime" --support "%~dp0..\lib\rprolog\rprolog.support.layer" %*
exit /b %ERRORLEVEL%
:with_both
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rprolog\rprolog.rbc" --share "%~dp0..\lib\rprolog" --runtime "%~dp0..\lib\rune\runtime" --support "%~dp0..\lib\rprolog\rprolog.support.layer" --snapshot "%~dp0..\lib\rprolog\rprolog.layer" %*
