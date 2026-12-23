@echo off
setlocal
set "L=%~dp0..\lib\rlisp"
set "ARGS=--share "%L%" --runtime "%~dp0..\lib\rune\runtime""
if exist "%L%\rlisp.support.layer\" set "ARGS=%ARGS% --support "%L%\rlisp.support.layer""
if exist "%L%\rlisp.eval.layer\" set "ARGS=%ARGS% --eval-support "%L%\rlisp.eval.layer""
if exist "%L%\rlisp.stdlib.layer\" set "ARGS=%ARGS% --stdlib "%L%\rlisp.stdlib.layer""
if exist "%L%\rlisp.layer\" set "ARGS=%ARGS% --snapshot "%L%\rlisp.layer""
"%~dp0runevm.exe" --heap-size 67108864 "%L%\rlisp.rbc" %ARGS% %*
