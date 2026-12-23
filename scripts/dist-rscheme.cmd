@echo off
setlocal EnableDelayedExpansion
set "D=%~dp0"
set "SUPPORT_ARGS="
if exist "%D%..\lib\rscheme\rscheme.support.layer\" set "SUPPORT_ARGS=--support "%D%..\lib\rscheme\rscheme.support.layer""
set "EVAL_SUPPORT_ARGS="
if exist "%D%..\lib\rscheme\rscheme.eval.layer\" set "EVAL_SUPPORT_ARGS=--eval-support "%D%..\lib\rscheme\rscheme.eval.layer""
set "STDLIB_ARGS="
if exist "%D%..\lib\rscheme\rscheme.stdlib.layer\" set "STDLIB_ARGS=--stdlib "%D%..\lib\rscheme\rscheme.stdlib.layer""
set "SNAPSHOT_ARGS="
if exist "%D%..\lib\rscheme\rscheme.layer\" set "SNAPSHOT_ARGS=--snapshot "%D%..\lib\rscheme\rscheme.layer""
set "RUNEVM_ARGS=--heap-size 67108864 "%D%..\lib\rscheme\rscheme.rbc" --share "%D%..\lib\rscheme" --runtime "%D%..\lib\rune\runtime""
if defined SUPPORT_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !SUPPORT_ARGS!"
if defined EVAL_SUPPORT_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !EVAL_SUPPORT_ARGS!"
if defined STDLIB_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !STDLIB_ARGS!"
if defined SNAPSHOT_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !SNAPSHOT_ARGS!"
"%D%runevm.exe" !RUNEVM_ARGS! %*
exit /b %ERRORLEVEL%
