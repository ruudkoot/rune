@echo off
setlocal EnableDelayedExpansion
set "D=%~dp0"
set "SUPPORT_ARGS="
if exist "%D%..\lib\rlisp\rlisp.support.layer\" set "SUPPORT_ARGS=--support "%D%..\lib\rlisp\rlisp.support.layer""
set "EVAL_SUPPORT_ARGS="
if exist "%D%..\lib\rlisp\rlisp.eval.layer\" set "EVAL_SUPPORT_ARGS=--eval-support "%D%..\lib\rlisp\rlisp.eval.layer""
set "STDLIB_ARGS="
if exist "%D%..\lib\rlisp\rlisp.stdlib.layer\" set "STDLIB_ARGS=--stdlib "%D%..\lib\rlisp\rlisp.stdlib.layer""
set "SNAPSHOT_ARGS="
if exist "%D%..\lib\rlisp\rlisp.layer\" set "SNAPSHOT_ARGS=--snapshot "%D%..\lib\rlisp\rlisp.layer""
set "RUNEVM_ARGS=--lib "%D%..\lib\rune" -- %D%..\lib\rlisp\rlisp.rbc --share "%D%..\lib\rlisp""
if defined SUPPORT_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !SUPPORT_ARGS!"
if defined EVAL_SUPPORT_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !EVAL_SUPPORT_ARGS!"
if defined STDLIB_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !STDLIB_ARGS!"
if defined SNAPSHOT_ARGS set "RUNEVM_ARGS=!RUNEVM_ARGS! !SNAPSHOT_ARGS!"
"%D%runevm.exe" !RUNEVM_ARGS! %*
exit /b %ERRORLEVEL%
