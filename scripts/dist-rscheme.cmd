@echo off
if exist "%~dp0..\lib\rscheme\rscheme.layer\" if exist "%~dp0..\lib\rscheme\rscheme.support.layer\" if exist "%~dp0..\lib\rscheme\rscheme.eval.layer\" goto with_all
if exist "%~dp0..\lib\rscheme\rscheme.layer\" if exist "%~dp0..\lib\rscheme\rscheme.support.layer\" goto with_snap_sup
if exist "%~dp0..\lib\rscheme\rscheme.support.layer\" if exist "%~dp0..\lib\rscheme\rscheme.eval.layer\" goto with_sup_eval
if exist "%~dp0..\lib\rscheme\rscheme.support.layer\" goto with_sup
if exist "%~dp0..\lib\rscheme\rscheme.layer\" goto with_snap
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rscheme\rscheme.rbc" --share "%~dp0..\lib\rscheme" --runtime "%~dp0..\lib\rune\runtime" %*
exit /b %ERRORLEVEL%
:with_snap
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rscheme\rscheme.rbc" --share "%~dp0..\lib\rscheme" --runtime "%~dp0..\lib\rune\runtime" --snapshot "%~dp0..\lib\rscheme\rscheme.layer" %*
exit /b %ERRORLEVEL%
:with_sup
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rscheme\rscheme.rbc" --share "%~dp0..\lib\rscheme" --runtime "%~dp0..\lib\rune\runtime" --support "%~dp0..\lib\rscheme\rscheme.support.layer" %*
exit /b %ERRORLEVEL%
:with_sup_eval
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rscheme\rscheme.rbc" --share "%~dp0..\lib\rscheme" --runtime "%~dp0..\lib\rune\runtime" --support "%~dp0..\lib\rscheme\rscheme.support.layer" --eval-support "%~dp0..\lib\rscheme\rscheme.eval.layer" %*
exit /b %ERRORLEVEL%
:with_snap_sup
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rscheme\rscheme.rbc" --share "%~dp0..\lib\rscheme" --runtime "%~dp0..\lib\rune\runtime" --support "%~dp0..\lib\rscheme\rscheme.support.layer" --snapshot "%~dp0..\lib\rscheme\rscheme.layer" %*
exit /b %ERRORLEVEL%
:with_all
"%~dp0runevm.exe" --heap-size 67108864 "%~dp0..\lib\rscheme\rscheme.rbc" --share "%~dp0..\lib\rscheme" --runtime "%~dp0..\lib\rune\runtime" --support "%~dp0..\lib\rscheme\rscheme.support.layer" --eval-support "%~dp0..\lib\rscheme\rscheme.eval.layer" --snapshot "%~dp0..\lib\rscheme\rscheme.layer" %*
