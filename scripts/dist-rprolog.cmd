@echo off
setlocal EnableDelayedExpansion
set "D=%~dp0"
set "SUPPORT_ARGS="
if exist "%D%..\lib\rprolog\rprolog.support.layer\" set "SUPPORT_ARGS=--support "%D%..\lib\rprolog\rprolog.support.layer""
set "STDLIB_ARGS="
if exist "%D%..\lib\rprolog\rprolog.stdlib.layer\" set "STDLIB_ARGS=--stdlib "%D%..\lib\rprolog\rprolog.stdlib.layer""
set "SNAPSHOT_ARGS="
if exist "%D%..\lib\rprolog\rprolog.layer\" set "SNAPSHOT_ARGS=--snapshot "%D%..\lib\rprolog\rprolog.layer""
set "RUNEVM_ARGS=--heap-size 67108864 "%D%..\lib\rprolog\rprolog.rbc" --share "%D%..\lib\rprolog" --runtime "%D%..\lib\rune\runtime""
if defined SUPPORT_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !SUPPORT_ARGS!"
if defined STDLIB_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !STDLIB_ARGS!"
if defined SNAPSHOT_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !SNAPSHOT_ARGS!"
"%D%runevm.exe" !RUNEVM_ARGS! %*
exit /b %ERRORLEVEL%
