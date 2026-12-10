@echo off
:: FMTS: список поддерживаемых расширений. Обязательны точки, и пробелы по краям и между.
:: EOUT: выходное расширение - без точки.
set "FMTS= .aac .ac3 .alac .ape .dts .dtshd .eac3 .flac .m4a .m4b .mka .mp2 .mp3 .ogg .opus .thd .truehd .wma .wv "
set "EOUT=wav"
set "KEYS=-map_metadata -1 -fflags +bitexact -ac 2 -c:a pcm_s16le"
set "VRS=Froz: Конвертация в стерео WAV. v30.09.2026"

title %VRS%
echo(%VRS%
echo(
set "CMDN=%~n0"
set "EX=%~dp0bin\ffmpeg.exe"
if not exist "%EX%" echo("%EX%" не найден, выходим.& echo(& pause & exit /b
if "%~1"=="" (
    echo(Источник: %FMTS%
    echo(Результат: .%EOUT%
    echo(
    echo(Перетащите на скрипт файлы или папку.& pause & exit /b
)
set "FOUND="

rem Определяем режим работы - файлы или папка
set "ATR=%~a1"
if /I "%ATR:~0,1%"=="d" goto folder

rem Одиночные файлы - полные пути без pushd: быстрее, нет лимита стека cmd (28), безопасно для UNC.
echo(Обработка файлов...
echo(
:files
if "%~1"=="" goto e
rem Папки пропускаем
set "ATTR=%~a1"
if /i "%ATTR:~0,1%"=="d" goto next
set "FNF=%~f1"
set "FN=%~n1"
set "EXT=%~x1"
set "OUTF=%~dp1%~n1.%EOUT%"
call :go
:next
shift
goto files

:folder
echo(Обработка папки "%~n1"
echo(
rem Используем pushd+popd, а не cd /d на случай обработки файлов в сетевых папках \\server\share\file.ext
rem Цикл for * находит только файлы. Папки игнорируются
pushd "%~f1"
for %%F in (*) do (
    set "FNF=%%~nxF"
    set "FN=%%~nF"
    set "EXT=%%~xF"
    set "OUTF=%%~nF.%EOUT%"
    call :go
)
popd
echo(
echo(Папка "%~n1" обработана.
goto e

:go
if "%EXT%"=="" exit /b
if not exist "%FNF%" exit /b
echo(%FMTS%| findstr /i /c:" %EXT% " >nul
if errorlevel 1 exit /b
if /i "%EXT%"==".%EOUT%" exit /b
if exist "%OUTF%" echo("%FN%%EXT%" пропущен - уже обработан& echo(& exit /b
echo(Обработка: "%FN%%EXT%" -^> "%FN%.%EOUT%"
"%EX%" -hide_banner -i "%FNF%" %KEYS% "%OUTF%"
echo(
set "FOUND=1"
exit /b

:e
if not defined FOUND echo(Нет файлов поддерживаемых форматов.
set "EV=%temp%\%CMDN%-end-%random%.vbs"
set "EMSG=Готово."
chcp 1251 >nul
>"%EV%" echo(MsgBox "%EMSG%",,"%CMDN%"
chcp 866 >nul
cscript //nologo "%EV%"
del "%EV%"
pause