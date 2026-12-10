@echo off
set "CMDN=%~n0"
rem ----------------------------------------------------
rem Папка для скачивания:
set "OUTD=%USERPROFILE%\Downloads\Froz-%CMDN%"
rem ----------------------------------------------------

set "DO=Video Downloader"
set "VRS=Froz %DO% v20.09.2026"
set "SERV=YouTube, VK Video, RuTube, Boosty, Dzen, OK"
title %DO%
echo(%VRS%
echo(
echo(Скачивание видео и аудиофайлов из
echo(%SERV%
echo(в %OUTD%\
echo(
echo(Форматы контейнеров при выборе дорожек:
echo(AVC1+AAC = MP4+M4A, AVC1+OPUS = MKV+OPUS, AV01+AAC = MP4+M4A, AV01+OPUS = WEBM+OPUS
echo(
set "VDL=%~dp0bin\yt-dlp.exe"
if not exist "%VDL%" echo(ОШИБКА: Не найден %VDL%, выходим.& echo(& pause & exit /b
set "FFM=%~dp0bin\FFMpeg.exe"
if not exist "%FFM%" echo(ОШИБКА: Не найден %FFM%, выходим.& echo(& pause & exit /b
set "ERRL=Неверная ссылка, вводим заново."
set "ERRC=Некорректный код, вводим заново."

:inp
set "LNKF="
set /p "LNKF=Вставьте https-ссылку, Enter - выход: "
if "%LNKF%"=="" echo(Выходим.& exit /b

rem Обрезаем по &
for /f "delims=&" %%n in ("%LNKF%") do set "LNK=%%n"

rem Начинается ли с https://
set "LNKC=%LNK:~0,8%"
if /i not "%LNKC%"=="https://" echo(%ERRL%& goto inp

:get
rem Проверяем обновления
"%VDL%" -U

:waitloop
set "VDLN=%~dp0bin\yt-dlp.exe.new"
rem Ждём исчезновения файла .new - это сигнал, что yt-dlp обновился
if exist "%VDLN%" (
  ping 127.0.0.1 -n 1>nul
  goto waitloop
)

"%VDL%" -F "%LNK%"|more

rem Сброс флагов субтитров
set "SUBS="
set "VKSUBS="

rem Инверсия строки: если удаление подстроки вроде "youtu" меняет ссылку, значит она там была - переходим в нужный блок
if not "%LNK%"=="%LNK:youtu=%" goto yu-in
if not "%LNK%"=="%LNK:vkvideo=%" goto vk-in
if not "%LNK%"=="%LNK:vk.com=%" goto vk-in
if not "%LNK%"=="%LNK:rutu=%" goto ru-in
if not "%LNK%"=="%LNK:boosty=%" goto bo-in
if not "%LNK%"=="%LNK:dzen=%" goto dz-in
if not "%LNK%"=="%LNK:ok.ru=%" goto ok-in
echo(Видеохостинг не определён, выходим.& pause & exit /b




:yu-in
set "VID="
set /p "VID=YouTube: введите код видео, r - повтор списка, Enter - выход: "
if "%VID%"=="" echo(Выходим.& exit /b
if "%VID%"=="r" "%VDL%" -F "%LNK%"|more & goto yu-in

rem [0-9][0-9]* вместо [0-9]* - для защиты от 'не цифр', иначе будет вылет на LSS-GEQ
echo(%VID%| findstr /r "^[0-9][0-9]*$" >nul
if errorlevel 1 echo(%ERRC%& echo(& goto yu-in
if %VID% GTR 999 echo(%ERRC%& echo(& goto yu-in

set "AUD="
set /p "AUD=YouTube: введите код аудио (например, 140, 251, или 251-1, Enter - выход): "
if "%AUD%"=="" echo(Выходим.& exit /b

set "FMT=%VID%+%AUD%"
set "SUBS=1"
goto dl




:vk-in
set "VID="
echo(VK Video: введите код XXX из urlXXX, или 1-8 из dash_sep-X если нужен отдельный аудиофайл, r - повтор списка, Enter - выход.

:vi
set /p "VID=Ввод: "
if "%VID%"=="" echo(Выходим.& exit /b
if "%VID%"=="r" "%VDL%" -F "%LNK%"|more & goto vk-in

rem [0-9][0-9] вместо [0-9] - для защиты от 'не цифр', иначе будет вылет на LSS-GEQ
echo(%VID%| findstr /r "^[0-9][0-9]*$" >nul
if errorlevel 1 echo(%ERRC%& goto vi
set "SUBS=1" & set "VKSUBS=1"

rem Порог LSS 9 хрупкий: нумерация dash_sep сквозная и плавает
rem в зависимости от наличия 4K/8K. Если VK изменит порядок - править тут.
if %VID% LSS 9 goto vk-aud

if %VID% GEQ 100 set "FMT=url%VID%" & goto dl
echo(%ERRC% & goto vi

:vk-aud
set "AUD="
set /p "AUD=Введите код аудиодорожки X из dash_sep-X audio only, q - выход: "
if "%AUD%"=="" echo(Выходим.& exit /b
if "%AUD%"=="q" echo(Выходим.& exit /b

rem [0-9][0-9]* вместо [0-9]* - для защиты от 'не цифр', иначе будет вылет на LSS-GEQ
echo(%AUD%| findstr /r "^[0-9][0-9]*$" >nul
if errorlevel 1 echo(%ERRC%& goto vk-aud

if %AUD% LSS 20 set "FMT=dash_sep-%VID%+dash_sep-%AUD%" & goto dl
echo(%ERRC% & goto vk-aud




:ru-in
set "VID="
echo(RuTube: введите код видео XXX из default-XXX-0, r - повтор списка дорожек, Enter - выход.
set /p "VID=Ввод: "
if "%VID%"=="" echo(Выходим.& exit /b
if "%VID%"=="r" "%VDL%" -F "%LNK%"|more & goto ru-in

rem [0-9][0-9]* вместо [0-9]* - для защиты от 'не цифр', иначе будет вылет на LSS-GEQ
echo(%VID%|findstr /r "^[0-9][0-9]*$" >nul
if errorlevel 1 echo(%ERRC%& echo(& goto ru-in
if %VID% GEQ 100 set "FMT=default-%VID%-0" & goto dl
echo(%ERRC% & echo( & goto ru-in




:bo-in
set "VID="
echo(Boosty: введите код видео из нижнего списка "tiny-ultra_hd", r - повтор списка дорожек, Enter - выход.
set /p "VID=Ввод: "
if "%VID%"=="" echo(Выходим.& exit /b
if "%VID%"=="r" "%VDL%" -F "%LNK%"|more & goto bo-in
set "FMT=%VID%" & goto dl




:dz-in
set "VID="
echo(Dzen: введите код видео XXX из XXX-0. Dash-коды не имеют смысла т.к. аудио только одно, 
echo(r - повтор списка дорожек, Enter - выход.
:di
set /p "VID=Ввод: "
if "%VID%"=="" echo(Выходим.& exit /b
if "%VID%"=="r" "%VDL%" -F "%LNK%"|more & goto dz-in

rem [0-9][0-9]* вместо [0-9]* - для защиты от 'не цифр', иначе будет вылет на LSS-GEQ
echo(%VID%| findstr /r "^[0-9][0-9]*$" >nul
if errorlevel 1 echo(%ERRC%& goto di
if %VID% GEQ 100 set "FMT=%VID%-0" & goto dl
echo(%ERRC% & goto di




:ok-in
set "VID="
set /p "VID=OK.ru: введите код видео, r - повтор списка, Enter - выход: "
if "%VID%"=="" echo(Выходим.& exit /b
if "%VID%"=="r" "%VDL%" -F "%LNK%"|more & goto ok-in
set "FMT=%VID%" & goto dl




:dl
echo(Скачиваем...
if not exist "%OUTD%" md "%OUTD%">nul
rem -k обязателен: иначе yt-dlp при -x и раздельных дорожках удалит видеофайл как временный
set "KEYS=--console-title -w -x -k --windows-filenames"
rem Субтитры только для YT и VK (на других не встречались)
if defined SUBS set "KEYS=%KEYS% --write-subs --sub-langs ru --convert-subtitles srt"
rem VK отдает сабы с расширением 'ru.Ru AUTO'. Флаг ниже игнорирует ошибку unusual extension.
if defined VKSUBS set "KEYS=%KEYS% --compat-options allow-unsafe-ext"
"%VDL%" -f %FMT% %KEYS% -o "%OUTD%\%%(upload_date>%%Y-%%m-%%d)s_%%(title)s_%%(id)s.%%(ext)s" "%LNK%"
rem Чистим временные DASH-фрагменты вручную (из-за связки -x и -k)
del /f /q "%OUTD%\*.f*.*" 2>nul
start "" "%OUTD%"
chcp 866 >nul
set "EV=%temp%\%CMDN%-%random%%random%.vbs"
set "EMSG=Готово - см. %OUTD%"
chcp 1251 >nul
>"%EV%" echo(MsgBox "%EMSG%",,"%CMDN%"
chcp 866 >nul
cscript //nologo "%EV%"
del "%EV%"