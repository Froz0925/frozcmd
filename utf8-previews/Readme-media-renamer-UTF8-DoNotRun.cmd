@echo off
set "DO=media renamer"
title Froz %DO%
set "VRS=Froz %DO% v06.12.2026"
echo(%VRS%
echo(
set "CMDN=%~n0"

set "EX=%~dp0bin\exiv2.exe"
if not exist "%EX%" set "ERR_MSG=Не найден "%EX%". Положите exiv2.exe и exiv2.dll в папку bin." & goto env_err
if exist "%SystemRoot%\System32\vcruntime140_1.dll" goto vcok
set "VCR=%~dp0bin\VC_redist.x64.exe"
if not exist "%VCR%" set "ERR_MSG="%VCR%" не найден. Ссылка для скачивания - в %CMDN%.txt." & goto env_err
echo(Компоненты Visual C++ не найдены.
echo(Начата установка "%VCR%"...
echo(Потребуется подтверждение администратором в окне повышения прав!& echo(
rem Запуск установки в тихом режиме с ожиданием завершения
start /wait "" "%VCR%" /q /norestart
rem Повторная проверка после установки - нужна для перехода к ошибке
if exist "%SystemRoot%\System32\vcruntime140_1.dll" goto vcok
set "ERR_MSG=Установка "%VCR%" завершилась с ошибкой или требует перезагрузки."
:env_err
echo(& echo(%ERR_MSG%
echo(& pause & exit /b

:vcok
if not "%~1"=="" goto go
rem Справка при запуске без параметров
echo(Пакетное переименование по маске: ГГГГ-ММ-ДД_ЧЧММСС_имя.ext
echo(
echo(Перетащите ПАПКУ или ФАЙЛЫ на скрипт (подпапки игнорируются).
echo(Нельзя перетаскивать файлы из окна "Поиск" или из "Библиотеки"
echo(- все файлы должны быть в одной папке!
echo(ВНИМАНИЕ: из-за лимита cmd (8191 символ) влезает ~100-200 файлов,
echo(остальные отбросятся. Для больших объёмов перетаскивайте папку.
echo(
echo(Приоритет даты: EXIF (JPG) ^> XMP (JPG, с копированием в EXIF) ^>
echo( дата+время в имени ^> дата в имени + время DLM ^> DLM.
echo(Запись EXIF: если в JPG нет DTO (ни в EXIF, ни в XMP), скрипт покажет дату
echo( (из имени/DLM) и предложит: применить ко всем, применить, ввести вручную или выйти.
echo(
echo(Особенности: убирает IMG/VID/DSC (с _ или -); при конфликтах добавляет
echo(_1, _2...; пропускает файлы, если итоговое имя совпадает с текущим.
echo(Подробнее: см. %CMDN%.txt
echo(
echo(
pause
exit /b

:go
rem === КОММЕНТАРИИ К ЛОГИКЕ РАБОТЫ ===
rem Приоритет дат - EXIF.DTO > Xmp.xmp.CreateDate (копируется в EXIF.DTO)
rem > имя (дата_время) > имя (дата) + DLM > DLM
rem DTOALL - флаг после [a] - автоматически пишет EXIF в JPG без DTO (если нет ни в EXIF, ни в XMP)
rem Конфликты - добавляет _1, _2...

rem Определение режима работы - 'папка' (MODE_FOLDER=1) или 'файлы' (MODE_FOLDER не задан).
rem Разделяем присваивания без &, чтобы символ ^ в пути %~1 не экранировал кавычки парсера.
rem От символа '=' в пути/имени первого аргумента (%~1) в cmd защиты нет - на нём скрипт штатно упадёт. Пусть.
set "ATTR=%~a1"
if /i not "%ATTR:~0,1%"=="d" goto mode_files_init
set "MODE_FOLDER=1"
set "FLD=%~f1"
goto do_pushd

:mode_files_init
set "MODE_FOLDER="
set "FLD=%~dp1"

:do_pushd
rem Инициализация рабочей папки (общая для обоих режимов; pushd поддерживает сетевые пути \\server\share)
pushd "%FLD%"
if not errorlevel 1 goto init_temp
echo(Ошибка: не удалось открыть папку "%FLD%".
pause & exit /b

:init_temp
rem Глобальные счётчики - CNT=переименовано, CNTEXIF=EXIF записано, CNTSKIP=пропущено
rem DTOALL - флаг диалога с юзером "записать DTO во все последующие файлы без DTO"
rem ABORT - флаг экстренного выхода по [q] для безопасного завершения циклов и очистки temp
rem DLMV и TDTO создадим лениво при первой реальной необходимости
rem (экономия I/O на архивах без JPG или с готовыми датами)
set "CNT=0" & set "CNTEXIF=0" & set "CNTSKIP=0" & set "DTOALL=" & set "ABORT="
set "DLMV=" & set "TDTO=%temp%\%CMDN%-DTO-%random%.txt"

rem Режим "Папка"
if not defined MODE_FOLDER echo(Обработка списка файлов...& echo(& goto next_file
rem Если в строке могут быть спецсимволы - не добавлять к ней вторую команду через & ...
echo(Обработка папки "%FLD%"...
echo(

rem SKIP_OPT сбрасываем для защиты от одноимённой переменной из внешнего окружения на 1-й итерации
set "SKIP=0" & set "SKIP_OPT="
set "FLIST=%temp%\%CMDN%-filelist-%random%.txt"
dir /b /a-d-h-s >"%FLIST%" 2>nul





:next_file
rem Единая точка получения следующего файла (архитектурный компромисс, НЕ менять на внешний цикл):
rem - Внешний for ... do call / call :loop <"%FLIST%" нельзя: в длинном скрипте вложенные call + goto сбивают
rem   буфер чтения cmd.exe и вызывают случайные ошибки "Не найдена метка пакетного файла".
rem - Внешний VBS/findstr или перезапись %FLIST% на каждой итерации дают дорогие CreateProcess / I/O диска.
rem - Текущий for /f skip=%SKIP% крутится в кэше ОЗУ без дочерних процессов (~1.5-2 с на 2000 файлов) и 100% стабилен.
if defined MODE_FOLDER goto read_flist

rem В режиме "Файлы" проверяем окончание аргументов до чтения атрибутов
if "%~1"=="" goto done
rem %~nx1 безопаснее for /f: раскрывается за один проход без подстановки %VAR% и %%
set "FN=%~nx1"
set "ATTR=%~a1"

rem Записываем причину пропуска в переменную - это убирает дублирование одинаковых if
if /i "%ATTR:~0,1%"=="d" set "SKIP_MSG=папка, пропущен." & goto skip_item
if not "%ATTR:~3,2%"=="--" set "SKIP_MSG=файл с атрибутом [Скрытый/Системный] - пропущен." & goto skip_item

rem Сохраняем путь текущего файла в переменную до сравнения, чтобы спецсимволы (&, ^) в %~dp1 не ломали if
set "CUR_FLD=%~dp1"
if /i not "%CUR_FLD%"=="%FLD%" set "SKIP_MSG=из другой папки - пропущен." & goto skip_item
goto file_init

:read_flist
rem eol= отключает комментарий по умолчанию (;), delims= сохраняет пробелы в именах файлов.
rem Наилучший компромисс в cmd: читает спецсимволы (!, ^, &, пробелы) без искажений и позволяет
rem выйти через goto на первой же строке, не заворачивая весь основной цикл обработки в скобки for.
for /f "usebackq %SKIP_OPT%delims= eol=" %%A in ("%FLIST%") do set "FN=%%A" & goto flist_advance
goto done

:flist_advance
set /a SKIP+=1
set "SKIP_OPT=skip=%SKIP% "





:file_init
rem Единый разбор базового имени и расширения для обоих режимов
rem (for /f безопасен для спецсимволов в имени;
rem кавычки вокруг %%~nI экранируют &, пробелы и скобки в конструкции set & set).
for /f "delims=" %%I in ("%FN%") do set "BASE=%%~nI" & set "EXT=%%~xI"

rem Сбрасываем флаги файла до ветвления по расширению, чтобы не-JPG файлы
rem (которые минуют :chk_exif) не унаследовали значения от предыдущего файла.
set "IS_JPG=" & set "DTO=" & set "NEED_EXIF=" & set "EXIF_WRITTEN="
set "NAME_Y=" & set "NAME_HH="

if /i "%EXT%"==".jpg" set "IS_JPG=1" & goto chk_exif
if /i "%EXT%"==".jpeg" set "IS_JPG=1" & goto chk_exif

rem Пропускаем служебные файлы
set "SKIP_MSG=файл с расширением %EXT% - пропущен."
if /i "%EXT%"==".db" goto skip_item
if /i "%EXT%"==".ini" goto skip_item
if /i "%EXT%"==".txt" goto skip_item
rem Пропускаем файлы без расширения и служебные dotfiles (где имя до точки пустое, например .nomedia)
if not defined EXT set "SKIP_MSG=файл без расширения - пропущен." & goto skip_item
if not defined BASE set "SKIP_MSG=файл с расширением, но без имени (например .nomedia) - пропущен." & goto skip_item
goto choose_date




:chk_exif
rem === Блок обработки EXIF и XMP ===
rem Читаем оба тега за один запуск exiv2.exe: set /p заберёт первую строку (EXIF, если есть, иначе XMP).
rem Игнорируем: экзотический случай битого EXIF (напр. 0000:00:00) при одновременном наличии валидного XMP.
set "DT_STR="
"%EX%" -q -g Exif.Photo.DateTimeOriginal -g Xmp.xmp.CreateDate -Pv "%FN%" >"%TDTO%"
set /p "DT_STR=" <"%TDTO%"
rem Быстрый отсев пустого/короткого вывода (< 19 символов) без вызова :chk_dt
if "%DT_STR:~18,1%"=="" goto choose_date
rem Самый частый путь (EXIF с ':' на 5-й позиции) идёт линейно; редкий XMP ('-') переключает режим проверки
set "DT_MODE=FULL"
if "%DT_STR:~4,1%"=="-" set "DT_MODE=XMP"

call :chk_dt %DT_MODE%
if not defined RANGE_VALID goto choose_date
set "DTO=1"
if "%DT_MODE%"=="XMP" set "NEED_EXIF=1" & echo(Найден XMP DTO - записываем его в EXIF DTO.





:choose_date
rem Целевые Y, M, D, HH, MM, SS из EXIF (если валиден) уже установлены выше через :chk_dt.

rem Единый блок нормализации BASE и извлечения даты/времени из имени файла.
rem Сюда попадают как файлы с валидным EXIF (DTO задан), так и остальные (DTO пуст).

rem === СПЕЦСИМВОЛЫ В ИМЕНАХ ФАЙЛОВ (NTFS / CMD) ===
rem - Запрещены Windows/NTFS (\ / : * ? " < > |) -> в именах файлов невозможны.
rem - Разрешены в NTFS (включая пробелы в любом месте, напр. "имя .jpg") и безопасны в скрипте:
rem   * скобки (), !, %, &, ^, =, +, -, # @ $ ~ , ; и пробелы работают без искажений
rem     (в коде нет блоков if(...) с подстановками и DelayedExpansion,
rem      а FN в VBS передаётся через Environment);
rem   * любые не-цифры (включая '=', '&', '%', '+', '-', пробелы) на месте даты/времени
rem     отсекаются линейной посимвольной проверкой "0".."9" до вызова set /a:
rem     такой фрагмент уходит в хвост имени, а дата/время берутся из EXIF или DLM.

rem Быстрый выход для коротких имён (< 4 символов префикс невозможен, < 8 символов невозможна дата)
if "%BASE:~7,1%"=="" goto name_parse_done

rem Для имён, начинающихся с 1 или 2 (уже переименованные фото и файлы с датой в начале),
rem сразу переходим к разбору даты (длина >= 8 уже проверена выше).
if "%BASE:~0,1%"=="1" goto chk_date_sep
if "%BASE:~0,1%"=="2" goto chk_date_sep

rem Удаляем 3-буквенный префикс (IMG/VID/DSC с _ или -) из начала имени.
rem Игнорируем: редкие/длинные префиксы (PIC_, photo_, video_ и т.п.).
rem Проверяем разделитель раньше текста префикса: это сразу отсекает имена без разделителя.
if "%BASE:~3,1%"=="_" goto chk_pfx3
if "%BASE:~3,1%"=="-" goto chk_pfx3
goto name_parse_done

:chk_pfx3
rem Для IMG/VID допускаем оба разделителя (_ с камер и - из WhatsApp), для DSC только _
if /i "%BASE:~0,3%"=="IMG" set "BASE=%BASE:~4%" & goto chk_date_after_pfx
if /i "%BASE:~0,3%"=="VID" set "BASE=%BASE:~4%" & goto chk_date_after_pfx
if /i "%BASE:~0,4%"=="DSC_" set "BASE=%BASE:~4%" & goto chk_date_after_pfx
goto name_parse_done


:chk_date_after_pfx
rem После отрезания префикса (напр. IMG_0110_noDTO -> 0110_noDTO) проверяем длину >= 8 и 1-ю цифру года
if "%BASE:~7,1%"=="" goto name_parse_done
if "%BASE:~0,1%"=="1" goto chk_date_sep
if "%BASE:~0,1%"=="2" goto chk_date_sep
goto name_parse_done

:chk_date_sep
rem Направляющая проверка разделителя: сырые файлы с камер/мессенджеров (YYYYMMDD...)
rem идут дальше линейно без лишних goto и set.
rem Игнорируем: даты с разделителями "_" (2023_05_12),
rem точками (2023.05.12) или смешанными разделителями.
if "%BASE:~4,1%"=="-" goto check_date_dash

rem Проверяем слитную дату YYYYMMDD в начале имени (длина >= 8 символов) и приводим к YYYY-MM-DD.
set "DT_STR=%BASE:~0,4%-%BASE:~4,2%-%BASE:~6,2%"
call :chk_dt DATE
if not defined RANGE_VALID goto name_parse_done
set "NAME_Y=1" & set "BASE=%DT_STR%%BASE:~8%"
goto date_name_ok

:check_date_dash
if not "%BASE:~7,1%"=="-" goto name_parse_done
set "DT_STR=%BASE:~0,4%-%BASE:~5,2%-%BASE:~8,2%"
call :chk_dt DATE
if not defined RANGE_VALID goto name_parse_done
set "NAME_Y=1" & set "BASE=%DT_STR%%BASE:~10%"

:date_name_ok
rem Дата валидна (индексы 0..9). Проверяем хвост длиной >= 7 символов ("_ЧЧММСС").
rem Игнорируем: пробел или дефис после даты ("2022-01-01 120000", "2022-01-01-фото"),
rem двойные разделители ("2022-01-01 - фото") и время с разделителями ("ЧЧ-ММ-СС" / "ЧЧ_ММ_СС").
if "%BASE:~16,1%"=="" goto name_parse_done
if not "%BASE:~10,1%"=="_" goto name_parse_done

rem Посимвольный отсев 6 цифр времени до call :chk_dt
rem (отсекает _WA0001, _P1040166, _Фото и т.п.)
if "%BASE:~11,1%" LSS "0" goto name_parse_done
if "%BASE:~11,1%" GTR "2" goto name_parse_done
if "%BASE:~12,1%" LSS "0" goto name_parse_done
if "%BASE:~12,1%" GTR "9" goto name_parse_done
if "%BASE:~13,1%" LSS "0" goto name_parse_done
if "%BASE:~13,1%" GTR "5" goto name_parse_done
if "%BASE:~14,1%" LSS "0" goto name_parse_done
if "%BASE:~14,1%" GTR "9" goto name_parse_done
if "%BASE:~15,1%" LSS "0" goto name_parse_done
if "%BASE:~15,1%" GTR "5" goto name_parse_done
if "%BASE:~16,1%" LSS "0" goto name_parse_done
if "%BASE:~16,1%" GTR "9" goto name_parse_done

rem Все 6 цифр уже проверены на диапазоны 0..2, 0..9, 0..5, 0..9, 0..5, 0..9;
rem для часов 00..19 вторая цифра гарантированно валидна, отсекаем только 24..29.
if not "%BASE:~11,1%"=="2" goto time_parse_ok
if "%BASE:~12,1%" GTR "3" goto name_parse_done

:time_parse_ok
if not defined DTO set "HH=%BASE:~11,2%" & set "MM=%BASE:~13,2%" & set "SS=%BASE:~15,2%"
set "NAME_HH=1"

:name_parse_done
rem Если для JPG был найден валидный EXIF.DateTimeOriginal - целевые Y..SS уже готовы, идём в финал
if defined DTO goto build_name

rem === Единый расчёт предлагаемой даты (имя(дата+время) > имя(дата)+DLM > DLM) ===
rem VBS (cscript) запускаем только если:
rem 1) в имени нет времени (DLM нужен для расчёта целевой даты);
rem 2) это JPG в интерактивном режиме без DTOALL (DLM нужен для справки в меню [a/w/m/q]).
if not defined NAME_HH goto need_dlm_yes
if not defined IS_JPG goto skip_dlm
if defined DTOALL goto skip_dlm

:need_dlm_yes
if defined DLMV goto run_dlm

rem Создаём один раз VBS-код для запроса DLM в отдельные переменные, способом не зависящим от локали
rem Формат выдачи VBS - ГГГГ ММ ДД ЧЧ ММ СС
rem Читаем глобальную переменную FN напрямую чтобы не передавать FN со спецсимволами в строку for
rem Читаем FN через коллекцию Environment("PROCESS"), чтобы символы %% в имени файла не раскрывались как переменные
set "DLMV=%temp%\%CMDN%-dlm-%random%%random%.vbs"
>"%DLMV%"  echo(With CreateObject("Scripting.FileSystemObject")
>>"%DLMV%" echo(fn=CreateObject("WScript.Shell").Environment("PROCESS")("FN")
>>"%DLMV%" echo(Set f=.GetFile(fn):dt=f.DateLastModified
>>"%DLMV%" echo(Y=Year(dt):M=Right("0"^&Month(dt),2):D=Right("0"^&Day(dt),2)
>>"%DLMV%" echo(H=Right("0"^&Hour(dt),2):N=Right("0"^&Minute(dt),2):S=Right("0"^&Second(dt),2)
>>"%DLMV%" echo(WScript.Echo Y^&" "^&M^&" "^&D^&" "^&H^&" "^&N^&" "^&S:End With

:run_dlm
rem Сбрасываем Y_DLM до VBS: если FSO.GetFile упадет (путь > 260 символов), старая дата не утечёт в следующий файл
set "Y_DLM="
rem Получение DateLastModified через VBS независимо от системной локали (FN читается из окружения)
rem FN читается из окружения, напрямую в VBS, исключая искажение спецсимволов (%, &, пробелы).
for /f "tokens=1-6" %%a in ('cscript //nologo "%DLMV%"') do (
    set "Y_DLM=%%a" & set "M_DLM=%%b" & set "D_DLM=%%c"
    set "HH_DLM=%%d" & set "MM_DLM=%%e" & set "SS_DLM=%%f"
)
:skip_dlm

rem Если дата или время не найдены в имени, подставляем значения из DLM.
rem NAME_HH=1 возможен только при NAME_Y=1,
rem поэтому при наличии времени обе подстановки пропускаются разом.
if defined NAME_HH goto dlm_applied
if not defined NAME_Y set "Y=%Y_DLM%" & set "M=%M_DLM%" & set "D=%D_DLM%"
set "HH=%HH_DLM%" & set "MM=%MM_DLM%" & set "SS=%SS_DLM%"
:dlm_applied

rem --- Развилка после расчёта даты ---
rem 1) Не-JPG сразу идут на переименование без показа меню и без записи EXIF
if not defined IS_JPG goto build_name
rem 2) JPG без DTO при активном флаге DTOALL [a] - молча пишем вычисленную дату в EXIF
if defined DTOALL set "NEED_EXIF=1" & goto build_name

rem 3) JPG без DTO (ни в EXIF, ни в XMP) в интерактивном режиме - показываем меню пользователю
echo(
echo(--- [!] Нет DateTimeOriginal (EXIF/XMP) в "%FN%" ---
:ask_date_ready
rem Точка сбора для показа меню (сюда же возвращает [q] из ручного ввода).
set "YMDHMS_NAME=%Y%-%M%-%D% %HH%:%MM%:%SS%"
echo(Предлагаемая дата-время для записи в EXIF и в имя файла: %YMDHMS_NAME%
echo(Дата изменения файла (DLM): %Y_DLM%-%M_DLM%-%D_DLM% %HH_DLM%:%MM_DLM%:%SS_DLM%
echo(
echo([a] - записать предложенное в EXIF для всех JPG без DTO
echo([w] - записать предложенное в EXIF
echo([m] - ввести DTO вручную
echo([q] - выйти из программы

:ask_choice
set "ANS="
set /p "ANS=Выбор [a/w/m/q]: "
if not defined ANS goto ask_choice
set ANS | findstr /r /i /x "ANS=[awmq]" >nul
if errorlevel 1 goto ask_choice
if /i "%ANS%"=="w" set "NEED_EXIF=1" & goto build_name
if /i "%ANS%"=="a" set "DTOALL=1" & set "NEED_EXIF=1" & goto build_name
if /i "%ANS%"=="m" goto manual_input_start
set "ABORT=1" & goto done

:manual_input_start
rem Ручной ввод пользователя: ГГГГММДД ЧЧММСС через пробел ([q] возвращает в меню выбора действий)
set "MANUAL="
echo(
echo(Введите дату ГГГГММДД ЧЧММСС или [q] для возврата в меню
set /p "MANUAL=Дата: "
if not defined MANUAL goto manual_input_start

rem Фильтруем ввод через set + findstr до подстановки %MANUAL% в if,
rem чтобы спецсимволы (& | < > ^ ( ) ") не обрушили парсер cmd.exe.
rem Делаем две отдельные переменные для косметики чтобы строка findstr не была слишком длинной в коде
set "RE_DT=MANUAL=[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]"
set "RE_TM=[0-9][0-9][0-9][0-9][0-9][0-9]"
set MANUAL | findstr /r /x /c:"MANUAL=[qQ]" /c:"%RE_DT% %RE_TM%" >nul
if not errorlevel 1 goto manual_fmt_ok
echo(
echo(Неверный формат или недопустимые символы. Пример: 20231231 235959
goto manual_input_start
:manual_fmt_ok
if /i "%MANUAL%"=="q" echo(& goto ask_date_ready
rem Приводим "ГГГГММДД ЧЧММСС" к формату YYYY-MM-DD HH:MM:SS и проверяем календарную сетку через :chk_dt.
rem При ошибке Y/M/D/HH/MM/SS не меняются (важно при возврате по [q] обратно в меню).
set "DT_STR=%MANUAL:~0,4%-%MANUAL:~4,2%-%MANUAL:~6,2% %MANUAL:~9,2%:%MANUAL:~11,2%:%MANUAL:~13,2%"
call :chk_dt MANUAL
if defined RANGE_VALID goto manual_range_ok
echo(
echo(Недопустимые значения даты или времени. Пример: 20231231 235959
echo(
goto manual_input_start
:manual_range_ok
set "NEED_EXIF=1"






:build_name
rem Единый финал переименования. На входе гарантированно валидные Y, M, D, HH, MM, SS.
rem Если установлен NEED_EXIF=1, перед переименованием пропишет DateTimeOriginal в файл.

rem --- Запись EXIF при необходимости (выполняется линейно
rem для защиты буфера парсера cmd от вложенных call) ---
rem По стандарту EXIF в дате должны быть двоеточия, а не дефисы
if not defined NEED_EXIF goto skip_exif_write
set "EXIF_DT=%Y%:%M%:%D% %HH%:%MM%:%SS%"
echo(Записываем DateTimeOriginal=%EXIF_DT% в "%FN%"
echo(
"%EX%" -M"set Exif.Photo.DateTimeOriginal %EXIF_DT%" "%FN%"
if not errorlevel 1 set /a CNTEXIF+=1 & set "EXIF_WRITTEN=1" & goto skip_exif_write
echo(ОШИБКА: не удалось записать EXIF в "%FN%" (возможно, файл только для чтения). Переименование отменено.
echo(
set /a CNTSKIP+=1
goto end_file
:skip_exif_write

rem --- Формирование YMDHMS ---
rem К этому моменту Y, M, D, HH, MM, SS гарантированно валидны:
rem  - из EXIF (через :chk_dt)
rem  - из имени (через линейную проверку в :choose_date / :check_date_seps / :date_name_ok)
rem  - из DLM (через cscript + %DLMV% в :name_parse_done)
set "YMDHMS=%Y%-%M%-%D%_%HH%%MM%%SS%"

rem Убираем старую дату (10 символов) и при наличии - разделитель "_" + 6 символов времени.
rem Если времени не было, ведущий "_" после даты уберётся ниже единым блоком очистки B1.
if not defined NAME_Y goto dedup_done
set "BASE=%BASE:~10%"
if defined NAME_HH set "BASE=%BASE:~7%"
:dedup_done
rem Если BASE не пуст - убираем один ведущий разделитель (пробел, - или _) и склеиваем с YMDHMS
rem (двойные разделители вида "2022-01-01 - фото" не поддерживаются).
set "NAMEBASE=%YMDHMS%"
if not defined BASE goto namebase_ready
if "%BASE:~0,1%"=="_" set "BASE=%BASE:~1%" & goto join_namebase
if "%BASE:~0,1%"=="-" set "BASE=%BASE:~1%" & goto join_namebase
if "%BASE:~0,1%"==" " set "BASE=%BASE:~1%"
:join_namebase
if defined BASE set "NAMEBASE=%YMDHMS%_%BASE%"
:namebase_ready

rem Если имя не изменилось - пропускаем
set "FINALNAME=%NAMEBASE%%EXT%"
if /i "%FINALNAME%"=="%FN%" goto file_skip
if not exist "%FINALNAME%" goto do_rename

rem Если имя занято - ищем _1, _2 и т.д. до свободного
set "I=0"
:conflict_loop
set /a I+=1
set "FINALNAME=%NAMEBASE%_%I%%EXT%"
if exist "%FINALNAME%" goto conflict_loop

:do_rename
ren "%FN%" "%FINALNAME%"
if not errorlevel 1 goto rename_ok
set "REN_ERR=ОШИБКА переименования"
if defined EXIF_WRITTEN set "REN_ERR=EXIF записан, но ОШИБКА переименования"
echo(%REN_ERR% "%FN%" в "%FINALNAME%" (файл занят или путь длиннее 260 символов)
set /a CNTSKIP+=1
goto end_file
:rename_ok
echo("%FN%" -^> "%FINALNAME%"
set /a CNT+=1
goto end_file





:file_skip
rem Единая точка перехода к следующему файлу при пропуске переименования.
rem Если EXIF уже обновлён (из XMP или вручную), файл не считается пропущенным в статистике.
if defined EXIF_WRITTEN goto file_exif_only_ok
echo("%FN%" - пропущен, переименование не требуется.
set /a CNTSKIP+=1
goto end_file

:file_exif_only_ok
echo("%FN%" - EXIF обновлён, переименование не требуется.
goto end_file

:skip_item
echo("%FN%" - %SKIP_MSG%
set /a CNTSKIP+=1
goto end_file

:end_file
if not defined MODE_FOLDER shift
goto next_file





:done
rem === ОКОНЧАНИЕ РАБОТЫ И ОЧИСТКА ===
popd
if defined DLMV del /f /q "%DLMV%"
if defined TDTO del /f /q "%TDTO%"
if defined MODE_FOLDER del /f /q "%FLIST%"
rem Всегда формируем итоговую строку статистики (даже при CNT=0, если были пропуски или только запись EXIF)
set "TXT_ALL=Переименовано файлов: %CNT%"
set "TXT_HDR=--- Готово ---"
set "TXT_END=закончил работу."
if defined ABORT set "TXT_HDR=--- Прервано пользователем. ---" & set "TXT_END=%CMDN% прерван пользователем."
echo(
echo(%TXT_HDR%
echo(%TXT_ALL%
set "HF=%temp%\%CMDN%-hlp-%random%.txt"
set "VB=%temp%\%CMDN%-hlp-%random%.vbs"
>"%HF%" echo(%VRS%
>>"%HF%" echo(%TXT_END%
>>"%HF%" echo(
>>"%HF%" echo(%TXT_ALL%
if %CNTSKIP% EQU 0 goto skip_txtcntskip
set "TXT_SKIP=Пропущено файлов/папок: %CNTSKIP%"
echo(%TXT_SKIP%
>>"%HF%" echo(%TXT_SKIP%
:skip_txtcntskip
if %CNTEXIF% EQU 0 goto skip_txtcntdto
set "TXT_DTO=Добавлено EXIF-дат в файлы: %CNTEXIF%"
echo(%TXT_DTO%
>>"%HF%" echo(%TXT_DTO%
:skip_txtcntdto
rem Используем ADODB.Stream вместо FSO, т.к. echo пишет в OEM-кодировке (cp866), а FSO читает как ANSI (cp1251)
>"%VB%" echo(With CreateObject("ADODB.Stream"):.Type=2:.Charset="cp866"
>>"%VB%" echo(.Open:.LoadFromFile"%HF%":MsgBox .ReadText,,"%CMDN%":.Close:End With
cscript //nologo "%VB%"
del /f /q "%VB%" "%HF%"
pause
exit /b




rem ============================================================================
rem === ПОДПРОГРАММЫ ===
rem ============================================================================

:chk_dt
rem --- Универсальная проверка даты или даты+времени ---
rem Параметр %~1 (в порядке частоты вызовов):
rem   FULL   - проверка EXIF даты+времени в DT_STR (19 символов: "YYYY:MM:DD HH:MM:SS")
rem   XMP    - проверка XMP ISO 8601 в DT_STR (от 19 символов: "YYYY-MM-DDTHH:MM:SS[+TZ]")
rem   DATE   - проверка только даты в DT_STR (10 символов: "YYYY-MM-DD")
rem   MANUAL - проверка даты+времени в DT_STR (19 символов: "YYYY-MM-DD HH:MM:SS")
rem Вход: DT_STR.
rem Выход: RANGE_VALID=1 и отформатированные Y, M, D и/или HH, MM, SS.
rem Сбрасываем RANGE_VALID на входе из-за множества ранних exit /b.
set "RANGE_VALID="

rem Самый частый путь (FULL для всех JPG с EXIF) идёт линейно сверху без лишних goto
if /i not "%~1"=="FULL" goto chk_dt_not_full

rem Быстрый отсев битых/нулевых EXIF ("0000:00:00 00:00:00", пустых или со смещением часового пояса)
if "%DT_STR:~18,1%"=="" exit /b
if not "%DT_STR:~19,1%"=="" exit /b
if not "%DT_STR:~4,1%"==":" exit /b
if not "%DT_STR:~7,1%"==":" exit /b
if not "%DT_STR:~10,1%"==" " exit /b
if not "%DT_STR:~13,1%"==":" exit /b
if not "%DT_STR:~16,1%"==":" exit /b
set "Y_STR=%DT_STR:~0,4%" & set "M_STR=%DT_STR:~5,2%" & set "D_STR=%DT_STR:~8,2%"
set "HH_STR=%DT_STR:~11,2%" & set "MM_STR=%DT_STR:~14,2%" & set "SS_STR=%DT_STR:~17,2%"
goto chk_dt_verify_14

:chk_dt_not_full
rem Ветки DATE, XMP и MANUAL: разделитель даты всегда "-"
if "%DT_STR:~9,1%"=="" exit /b
if not "%DT_STR:~4,1%"=="-" exit /b
if not "%DT_STR:~7,1%"=="-" exit /b
set "Y_STR=%DT_STR:~0,4%" & set "M_STR=%DT_STR:~5,2%" & set "D_STR=%DT_STR:~8,2%"

if /i "%~1"=="XMP" goto chk_dt_xmp_hdr
if /i not "%~1"=="DATE" goto chk_dt_manual_hdr
if not "%DT_STR:~10,1%"=="" exit /b
goto chk_dt_digits_date

:chk_dt_xmp_hdr
rem Ветка XMP (ISO 8601: "YYYY-MM-DDTHH:MM:SS+TZ", например "2026-12-03T09:40:32+04:00")
if "%DT_STR:~18,1%"=="" exit /b
if /i not "%DT_STR:~10,1%"=="T" exit /b
if not "%DT_STR:~13,1%"==":" exit /b
if not "%DT_STR:~16,1%"==":" exit /b
set "HH_STR=%DT_STR:~11,2%" & set "MM_STR=%DT_STR:~14,2%" & set "SS_STR=%DT_STR:~17,2%"
goto chk_dt_verify_14

:chk_dt_manual_hdr
rem Ветка MANUAL: длина 19 и разделители гарантированы findstr и форматированием до вызова :chk_dt
set "HH_STR=%DT_STR:~11,2%" & set "MM_STR=%DT_STR:~14,2%" & set "SS_STR=%DT_STR:~17,2%"

:chk_dt_verify_14
rem Быстрый отсев нулевых/мусорных годов до посимвольных проверок и set /a (год 1900..2100 начинается только с 1 или 2)
if "%Y_STR:~0,1%"=="1" goto chk_dt_digits_date
if "%Y_STR:~0,1%"=="2" goto chk_dt_digits_date
exit /b

:chk_dt_digits_date
rem Единая проверка оставшихся 7 цифр даты (первая цифра 1 или 2 уже проверена)
if "%Y_STR:~1,1%" LSS "0" exit /b
if "%Y_STR:~1,1%" GTR "9" exit /b
if "%Y_STR:~2,1%" LSS "0" exit /b
if "%Y_STR:~2,1%" GTR "9" exit /b
if "%Y_STR:~3,1%" LSS "0" exit /b
if "%Y_STR:~3,1%" GTR "9" exit /b
if "%M_STR:~0,1%" LSS "0" exit /b
if "%M_STR:~0,1%" GTR "9" exit /b
if "%M_STR:~1,1%" LSS "0" exit /b
if "%M_STR:~1,1%" GTR "9" exit /b
if "%D_STR:~0,1%" LSS "0" exit /b
if "%D_STR:~0,1%" GTR "9" exit /b
if "%D_STR:~1,1%" LSS "0" exit /b
if "%D_STR:~1,1%" GTR "9" exit /b

rem "100%X% %% 100" защищает от восьмеричной трактовки ведущих нулей ("08", "09" -> 0 в cmd)
set /a "Y_CHK=10000%Y_STR% %% 10000"
set /a "M_CHK=100%M_STR% %% 100"
set /a "D_CHK=100%D_STR% %% 100"

if %Y_CHK% LSS 1900 exit /b
if %Y_CHK% GTR 2100 exit /b
if %M_CHK% LSS 1 exit /b
if %M_CHK% GTR 12 exit /b
if %D_CHK% LSS 1 exit /b
if %D_CHK% GTR 31 exit /b

if /i "%~1"=="DATE" goto chk_dt_ok_date

rem Проверка 6 цифр времени для режимов FULL, XMP и MANUAL
if "%HH_STR:~0,1%" LSS "0" exit /b
if "%HH_STR:~0,1%" GTR "9" exit /b
if "%HH_STR:~1,1%" LSS "0" exit /b
if "%HH_STR:~1,1%" GTR "9" exit /b
if "%MM_STR:~0,1%" LSS "0" exit /b
if "%MM_STR:~0,1%" GTR "9" exit /b
if "%MM_STR:~1,1%" LSS "0" exit /b
if "%MM_STR:~1,1%" GTR "9" exit /b
if "%SS_STR:~0,1%" LSS "0" exit /b
if "%SS_STR:~0,1%" GTR "9" exit /b
if "%SS_STR:~1,1%" LSS "0" exit /b
if "%SS_STR:~1,1%" GTR "9" exit /b

set /a "HH_CHK=100%HH_STR% %% 100"
set /a "MM_CHK=100%MM_STR% %% 100"
set /a "SS_CHK=100%SS_STR% %% 100"

if %HH_CHK% GTR 23 exit /b
if %MM_CHK% GTR 59 exit /b
if %SS_CHK% GTR 59 exit /b

rem Игнорируем: проверку точного числа дней в конкретном месяце
rem и високосного февраля (ограничиваемся 1..31 выше).
set "HH=%HH_STR%" & set "MM=%MM_STR%" & set "SS=%SS_STR%"

:chk_dt_ok_date
set "Y=%Y_STR%" & set "M=%M_STR%" & set "D=%D_STR%"
set "RANGE_VALID=1"
exit /b
