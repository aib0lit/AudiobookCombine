#NoTrayIcon
#Region ;**** Directives created by AutoIt3Wrapper_GUI ****
#AutoIt3Wrapper_Icon=assets\microphone.ico
#AutoIt3Wrapper_UseX64=y
#AutoIt3Wrapper_Res_Description=Аудиокнижный комбайн (Fish Audio Drama 3)
#AutoIt3Wrapper_Res_Fileversion=12.0.0.0
#AutoIt3Wrapper_Res_ProductName=AudiobookCombine
#AutoIt3Wrapper_Res_ProductVersion=12.0
#AutoIt3Wrapper_Res_LegalCopyright=AudiobookCombine
#AutoIt3Wrapper_Res_Language=1049
#EndRegion ;**** Directives created by AutoIt3Wrapper_GUI ****

#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include <StaticConstants.au3>
#include <EditConstants.au3>
#include <ComboConstants.au3>
#include <ButtonConstants.au3>
#include <ListViewConstants.au3>
#include <GuiListView.au3>
#include <File.au3>
#include <Array.au3>
#include <AutoItConstants.au3>
#include <GDIPlus.au3>
#include <WinAPI.au3>

Opt("GUIOnEventMode", 0)
OnAutoItExitRegister("_OnExitCleanup")

; === Пути проекта ===
Global Const $g_sBaseDir           = @ScriptDir
Global Const $g_sAssetsDir         = $g_sBaseDir & "\assets"
Global Const $g_sBinDir            = $g_sBaseDir & "\Bin"
Global Const $g_sLlamaExe          = $g_sBinDir & "\llama.cpp\llama-server.exe"
Global Const $g_sWhisperExe        = $g_sBinDir & "\whisper\whisper-cli.exe"
Global Const $g_sWhisperModel      = $g_sBinDir & "\whisper\ggml\ggml-base-q8_0.bin"
Global Const $g_iWhisperThreads    = 8
Global Const $g_sModelsDir         = $g_sBaseDir & "\models"
Global Const $g_sVoicesDir         = $g_sBaseDir & "\voices"
Global Const $g_sPromptsDir        = $g_sBaseDir & "\prompts"
Global Const $g_sCharMapPromptFile = $g_sPromptsDir & "\character-map.txt"
Global Const $g_sOutputDir         = $g_sBaseDir & "\output"
Global Const $g_sIniFile           = $g_sBaseDir & "\settings.ini"
Global Const $g_sHelpFile          = $g_sAssetsDir & "\help\help.html"

Global Const $g_sPngGreen          = $g_sAssetsDir & "\green.png"
Global Const $g_sPngRed            = $g_sAssetsDir & "\red.png"
Global Const $g_sPngOff            = $g_sAssetsDir & "\off.png"
Global Const $g_sPngStrelka        = $g_sAssetsDir & "\strelka.png"
Global Const $g_sIcoApp            = $g_sAssetsDir & "\microphone.ico"
Global Const $g_sImgBg             = $g_sAssetsDir & "\bg.jpg"
Global Const $g_sLogFile           = $g_sBaseDir & "\combine.log"
Global Const $g_sLlamaLogFile      = $g_sBaseDir & "\llama_server.log"

Global Const $g_iLlamaPort         = 8081
Global Const $g_sLlamaUrl          = "http://127.0.0.1:" & $g_iLlamaPort
Global Const $g_iLlamaLogMaxBytes  = 2097152 ; 2 МБ
Global Const $g_iVramUsedLimitMB   = 2048    ; жесткий стоп при занятой VRAM > 2048 MiB

; === Глобальные переменные ===
Global $g_iDetectedVramMB = 0
Global $g_iAutoCpuLayers  = 24
Global $g_sGpuName        = "Не определена"
Global $g_hBgBitmap960    = 0
Global $g_bStopRequested  = False
Global $g_iRunningPid     = 0
Global $g_iLlamaPid       = 0
Global $g_sActiveProjDir  = ""

_EnsureDirs()
_GDIPlus_Startup()
_InitBgCanvas()

; === Создание окна 960x540 ===
Global $hGUI = GUICreate("Аудиокнижный комбайн v12 - Drama 3", 960, 540, -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU, $WS_MINIMIZEBOX))
If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
GUISetFont(9, 400, 0, "Segoe UI")

; Фон
If FileExists($g_sImgBg) Then
	GUICtrlCreatePic($g_sImgBg, 0, 0, 960, 540)
	GUICtrlSetState(-1, $GUI_DISABLE)
EndIf

; =========================================================
; 1. ВЕРХНИЙ ЯРУС - Статус, лампочки, справка и VU-метр
; =========================================================
GUICtrlCreateLabel("АУДИОКНИЖНЫЙ КОМБАЙН v12  |  FISH DRAMA 3", 72, 24, 580, 24)
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 12, 700, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

; Кнопка справки ?
Global $idBtnHelp = GUICtrlCreateButton("?", 862, 34, 26, 26)
GUICtrlSetFont(-1, 10, 700, 0, "Segoe UI")
GUICtrlSetTip(-1, "Открыть справку")

; Стрелочный VU-метр справа (120x90)
Global $idPicStrelka = GUICtrlCreatePic("", 734, 34, 120, 90)
_SetPngOnPic($idPicStrelka, $g_sPngStrelka, 734, 34, 120, 90)

; Лампочка 1: CUDA / Drama 3 (24x24)
Global $idLampCuda = GUICtrlCreatePic("", 72, 56, 24, 24)
_SetPngOnPic($idLampCuda, $g_sPngOff, 72, 56, 24, 24)

Global $idLblCuda = GUICtrlCreateLabel("CUDA / Drama 3: проверка...", 102, 60, 620, 18)
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 9, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

; Лампочка 2: llama.cpp (24x24)
Global $idLampLlama = GUICtrlCreatePic("", 72, 88, 24, 24)
_SetPngOnPic($idLampLlama, $g_sPngOff, 72, 88, 24, 24)

Global $idLblLlama = GUICtrlCreateLabel("llama.cpp:", 102, 92, 80, 18)
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 9, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

Global $idLblLlamaSt = GUICtrlCreateLabel("проверка...", 184, 92, 340, 18)
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetColor(-1, 0x4A3C2C)

Global $idBtnCheck = GUICtrlCreateButton("Проверить", 530, 88, 86, 24)
GUICtrlSetTip($idBtnCheck, "Повторно проверить CUDA, свободную VRAM, llama-server и whisper-cli")

Global $idBtnProjects = GUICtrlCreateButton("Проекты...", 622, 88, 94, 24)
GUICtrlSetBkColor($idBtnProjects, 0xD4B886)
GUICtrlSetColor($idBtnProjects, 0x2B2118)
GUICtrlSetFont($idBtnProjects, 9, 600, 0, "Segoe UI")
GUICtrlSetTip($idBtnProjects, "Открыть список начатых проектов для продолжения")

; =========================================================
; 2. СРЕДНИЙ ЯРУС - Левая колонка (x=72..508, ширина 436)
; =========================================================
Local $iLeftX = 72
Local $iY     = 132

; Книга
_MakeLabel("Книга (.fb2 / .fb2.zip / .txt):", $iLeftX, $iY, 240, 18)
Global $idInBook  = GUICtrlCreateInput("", $iLeftX, $iY + 18, 356, 22)
Global $idBtnBook = GUICtrlCreateButton("Обзор...", $iLeftX + 362, $iY + 17, 74, 24)
GUICtrlSetTip($idInBook, "Путь к исходному файлу книги (.fb2, .fb2.zip, .txt) или имя загруженного проекта")
GUICtrlSetTip($idBtnBook, "Выбрать новую книгу для нарезки и озвучки")

; Модель Drama 3
$iY += 48
_MakeLabel("Модель Drama 3 (.gguf):", $iLeftX, $iY, 260, 18)
Global $idInModel  = GUICtrlCreateInput("", $iLeftX, $iY + 18, 356, 22)
Global $idBtnModel = GUICtrlCreateButton("Обзор...", $iLeftX + 362, $iY + 17, 74, 24)
GUICtrlSetTip($idInModel, "Путь к GGUF-модели Fish Audio Drama 3")
GUICtrlSetTip($idBtnModel, "Выбрать файл модели Drama 3 (.gguf)")

; Голоса (3 компактных списка в ряд: Автор | Мужской | Женский)
$iY += 48
_MakeLabel("Автор (основной):", $iLeftX, $iY, 140, 18)
Global $idCmbVoiceAuthor = GUICtrlCreateCombo("", $iLeftX, $iY + 18, 140, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))

_MakeLabel("Мужской:", $iLeftX + 148, $iY, 140, 18)
Global $idCmbVoiceMale   = GUICtrlCreateCombo("", $iLeftX + 148, $iY + 18, 140, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))

_MakeLabel("Женский:", $iLeftX + 296, $iY, 140, 18)
Global $idCmbVoiceFemale = GUICtrlCreateCombo("", $iLeftX + 296, $iY + 18, 140, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))

; Промпт + кнопки добавления голоса и открытия папки вывода
$iY += 48
_MakeLabel("Промпт тегирования (prompts\):", $iLeftX, $iY, 210, 18)
Global $idCmbPrompt  = GUICtrlCreateCombo("", $iLeftX, $iY + 18, 206, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
Global $idBtnAddMp3  = GUICtrlCreateButton("+ Добавить MP3", $iLeftX + 212, $iY + 17, 118, 24)
Global $idBtnOpenOut = GUICtrlCreateButton("Папка вывода", $iLeftX + 336, $iY + 17, 100, 24)
GUICtrlSetTip($idCmbPrompt, "Системный промпт для LLM-тегирования из папки prompts\")
GUICtrlSetTip($idBtnAddMp3, "Конвертировать MP3/WAV в референс голоса (44100 Hz, mono) и добавить в voices\")
GUICtrlSetTip($idBtnOpenOut, "Открыть папку проектов: " & $g_sOutputDir)

; Полоса QC и ручной сборки MP3 (y=324, на одном уровне с ТЕГИРОВАТЬ / ОЗВУЧИТЬ / СТОП)
Global $idBtnQcRun    = GUICtrlCreateButton("ПРОВЕРКА QC", $iLeftX, 324, 142, 36)
Global $idBtnQcReport = GUICtrlCreateButton("Отчет QC...", $iLeftX + 148, 324, 136, 36)
Global $idBtnMp3      = GUICtrlCreateButton("Собрать MP3", $iLeftX + 290, 324, 146, 36)

GUICtrlSetBkColor($idBtnQcRun, 0xD4B886)
GUICtrlSetColor($idBtnQcRun, 0x2B2118)
GUICtrlSetFont($idBtnQcRun, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnQcRun, "Проверить готовые WAV текущего проекта через локальный Whisper (CPU, без нагрузки на GPU)")

GUICtrlSetBkColor($idBtnQcReport, 0xD4B886)
GUICtrlSetColor($idBtnQcReport, 0x2B2118)
GUICtrlSetFont($idBtnQcReport, 9, 600, 0, "Segoe UI")
GUICtrlSetTip($idBtnQcReport, "Открыть окно разбора результатов QC (прослушивание и удаление бракованных WAV)")

GUICtrlSetBkColor($idBtnMp3, 0xD4B886)
GUICtrlSetColor($idBtnMp3, 0x2B2118)
GUICtrlSetFont($idBtnMp3, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnMp3, "Проверить наличие 100% WAV-блоков и собрать главы в MP3")

; =========================================================
; 2. СРЕДНИЙ ЯРУС - Правая колонка (x=532..888, ширина 356)
; =========================================================
Local $iRightX = 532
$iY = 132

; Профиль VRAM
_MakeLabel("Профиль VRAM (разгрузка MoE-слоев в RAM):", $iRightX, $iY, 356, 18)
Global $idCmbVram = GUICtrlCreateCombo("", $iRightX, $iY + 18, 356, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
GUICtrlSetData($idCmbVram, "Авто|8 ГБ (40 слоев в RAM)|12 ГБ (32 слоя в RAM)|16 ГБ (24 слоя в RAM)|24+ ГБ (4 слоя в RAM)", "Авто")
GUICtrlSetTip($idCmbVram, "Количество MoE-слоев Drama 3, выгружаемых в оперативную память (--moe-cpu-expert-layers)")

; Сэмплирование
$iY += 48
_MakeLabel("Temp:", $iRightX, $iY + 3, 40, 18)
Global $idInTemp = GUICtrlCreateInput("1.0", $iRightX + 42, $iY, 55, 22)
GUICtrlSetTip($idInTemp, "Temperature для Drama 3 (1.0 - живые эмоции и выразительность, ниже - ровнее)")

_MakeLabel("Top-P:", $iRightX + 114, $iY + 3, 42, 18)
Global $idInTopP = GUICtrlCreateInput("0.9", $iRightX + 158, $iY, 55, 22)
GUICtrlSetTip($idInTopP, "Top-P (nucleus sampling) для Drama 3 (рекомендуется 0.9)")

_MakeLabel("Top-K:", $iRightX + 230, $iY + 3, 42, 18)
Global $idInTopK = GUICtrlCreateInput("4097", $iRightX + 274, $iY, 55, 22)
GUICtrlSetTip($idInTopK, "Top-K для Drama 3 (рекомендуется 4097)")

; Чекбоксы этапов (без белых фонов - сам чекбокс 16x16 + прозрачная подпись)
$iY += 34
Global $idChkSplit    = GUICtrlCreateCheckbox("", $iRightX, $iY + 1, 16, 16)
GUICtrlSetState(-1, $GUI_CHECKED)
Global $idLblChkSplit = _MakeLabel("Нарезать книгу (куски до:", $iRightX + 20, $iY + 1, 158, 18)
Global $idInChunkSize = GUICtrlCreateInput("700", $iRightX + 180, $iY - 1, 52, 21)
Global $idLblChunkSym = _MakeLabel("симв.)", $iRightX + 238, $iY + 1, 48, 18)
GUICtrlSetTip($idChkSplit, "Нарезать исходный файл книги на текстовые куски в папку chunks\")
GUICtrlSetTip($idInChunkSize, "Максимальный размер одного текстового куска в символах")

; Выбор GGUF-модели для llama-server
$iY += 26
_MakeLabel("LLM (.gguf):", $iRightX, $iY + 3, 84, 18)
Global $idInLlmModel  = GUICtrlCreateInput("", $iRightX + 86, $iY, 194, 22)
Global $idBtnLlmModel = GUICtrlCreateButton("Обзор...", $iRightX + 284, $iY - 1, 72, 24)
GUICtrlSetTip($idInLlmModel, "GGUF-модель для llama-server (карта персонажей и расстановка тегов)")
GUICtrlSetTip($idBtnLlmModel, "Выбрать GGUF-модель для тегирования")

$iY += 26
Global $idChkSkip    = GUICtrlCreateCheckbox("", $iRightX, $iY + 1, 16, 16)
GUICtrlSetState(-1, $GUI_CHECKED)
Global $idLblChkSkip = _MakeLabel("Пропускать готовые WAV / теги", $iRightX + 20, $iY + 1, 258, 18)
GUICtrlSetTip($idChkSkip, "Не перегенерировать уже существующие файлы в tagged\ и wav\ (удобно для докачки)")

Global $idBtnCharMap = GUICtrlCreateButton("Карта", $iRightX + 284, $iY + 7, 72, 36)
GUICtrlSetBkColor($idBtnCharMap, 0xD4B886)
GUICtrlSetColor($idBtnCharMap, 0x2B2118)
GUICtrlSetFont($idBtnCharMap, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnCharMap, "Создать или пересоздать карту персонажей без запуска тегирования")

$iY += 26
Global $idChkAutoQc    = GUICtrlCreateCheckbox("", $iRightX, $iY + 1, 16, 16)
GUICtrlSetState(-1, $GUI_UNCHECKED)
Global $idLblChkAutoQc = _MakeLabel("Авто-QC после озвучки (CPU)", $iRightX + 20, $iY + 1, 258, 18)
GUICtrlSetTip($idChkAutoQc, "Автоматически запускать проверку качества WAV через Whisper (CPU) сразу после завершения озвучки")

; Кнопки ТЕГИРОВАТЬ / ОЗВУЧИТЬ / СТОП
$iY += 32
Global $idBtnTag   = GUICtrlCreateButton("ТЕГИРОВАТЬ", $iRightX,       $iY, 126, 36)
Global $idBtnStart = GUICtrlCreateButton("ОЗВУЧИТЬ",   $iRightX + 132, $iY, 126, 36)
Global $idBtnStop  = GUICtrlCreateButton("СТОП",       $iRightX + 264, $iY,  92, 36)
GUICtrlSetBkColor($idBtnTag,   0xD4B886)
GUICtrlSetColor($idBtnTag,     0x2B2118)
GUICtrlSetFont($idBtnTag,      9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnTag, "Запустить llama-server для расстановки тегов эмоций и голосов (со скользящим контекстом)")

GUICtrlSetBkColor($idBtnStart, 0xD4B886)
GUICtrlSetColor($idBtnStart,   0x2B2118)
GUICtrlSetFont($idBtnStart,    9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnStart, "Запустить озвучку Drama 3 (в 1, 2 или 3 голоса). Сборка MP3 выполняется отдельно кнопкой «Собрать MP3»")

GUICtrlSetBkColor($idBtnStop,  0xD08A70)
GUICtrlSetColor($idBtnStop,    0x2B2118)
GUICtrlSetFont($idBtnStop,     9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnStop, "Остановить текущую операцию с сохранением готовых файлов")
GUICtrlSetState($idBtnStop,    $GUI_DISABLE)

; =========================================================
; 3. НИЖНИЙ ЯРУС - Прогресс и лог (x=72..888, ширина 816)
; =========================================================
Global $idLblStatus = GUICtrlCreateLabel("Готов к работе", 72, 376, 456, 18)
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 9, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

Global $idLblTimer = GUICtrlCreateLabel("", 532, 376, 356, 18, $SS_RIGHT)
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 8.5, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x4A3C2C)

Global $idProgress = GUICtrlCreateProgress(72, 396, 816, 14)

Global $idEditLog = GUICtrlCreateEdit("", 72, 416, 816, 96, BitOR($ES_READONLY, $WS_VSCROLL, $ES_AUTOVSCROLL, $ES_MULTILINE))
GUICtrlSetFont(-1, 9, 400, 0, "Consolas")
GUICtrlSetBkColor(-1, 0x1E1B18)
GUICtrlSetColor(-1, 0xE8D8B0)
GUICtrlSendMsg($idEditLog, 0x00C5, 0, 0) ; EM_SETLIMITTEXT = 0 (снимаем стандартный лимит 30 КБ)

; === Инициализация данных и запуск проверок ===
_ScanFolders()
_LoadSettings()
_UpdateVoiceTooltips()
GUISetState(@SW_SHOW, $hGUI)

_Log("Комбайн v12 запущен. Рабочая папка: " & $g_sBaseDir)
_CheckEnvironment()

; === Главный цикл ===
While 1
	Switch GUIGetMsg()
		Case $GUI_EVENT_CLOSE
			_PreventSleep(False)
			_LlamaStop()
			_SaveSettings()
			If $g_hBgBitmap960 Then _GDIPlus_BitmapDispose($g_hBgBitmap960)
			_GDIPlus_Shutdown()
			Exit

		Case $idLblChkSplit
			If $g_sActiveProjDir = "" Then _ToggleCheckbox($idChkSplit)
		Case $idLblChkSkip
			_ToggleCheckbox($idChkSkip)
		Case $idLblChkAutoQc
			_ToggleCheckbox($idChkAutoQc)

		Case $idCmbVoiceAuthor, $idCmbVoiceMale, $idCmbVoiceFemale
			_UpdateVoiceTooltips()

		Case $idBtnHelp
			If FileExists($g_sHelpFile) Then
				ShellExecute($g_sHelpFile)
			Else
				_Log("Файл справки не найден: " & $g_sHelpFile)
				MsgBox(48, "Справка", "Файл справки не найден:" & @CRLF & $g_sHelpFile)
			EndIf

		Case $idBtnBook
			Local $sFile = FileOpenDialog("Выберите книгу", $g_sBaseDir, "Книги (*.fb2;*.fb2.zip;*.zip;*.txt)|Все файлы (*.*)", 1)
			If Not @error Then
				$g_sActiveProjDir = ""
				GUICtrlSetData($idInBook, $sFile)
				_SetSplitControlsLocked(False, True)
				_Log("Выбрана книга: " & $sFile)
			EndIf

		Case $idBtnModel
			Local $sInitDir = FileExists($g_sModelsDir) ? $g_sModelsDir : $g_sBaseDir
			Local $sModFile = FileOpenDialog("Выберите модель Drama 3 (.gguf)", $sInitDir, "GGUF модели (*.gguf)|Все файлы (*.*)", 1)
			If Not @error Then
				GUICtrlSetData($idInModel, $sModFile)
				_Log("Выбрана модель Drama 3: " & $sModFile)
				_SaveSettings()
			EndIf

		Case $idBtnLlmModel
			Local $sLlmFile = FileOpenDialog("Выберите GGUF-модель для тегирования", $g_sBaseDir, "GGUF модели (*.gguf)|Все файлы (*.*)", 1)
			If Not @error Then
				GUICtrlSetData($idInLlmModel, $sLlmFile)
				_Log("Выбрана LLM-модель: " & $sLlmFile)
				_SaveSettings()
			EndIf

		Case $idBtnOpenOut
			If Not FileExists($g_sOutputDir) Then DirCreate($g_sOutputDir)
			ShellExecute($g_sOutputDir)

		Case $idBtnCheck
			_CheckEnvironment()

		Case $idBtnProjects
			_OpenProjectsDialog()

		Case $idBtnAddMp3
			_AddVoiceFromMp3()

		Case $idBtnCharMap
			_SaveSettings()
			_RunCharMapOnlyPipeline()

		Case $idBtnTag
			_SaveSettings()
			_RunTaggingPipeline()

		Case $idBtnStart
			_SaveSettings()
			_RunFullPipeline()

		Case $idBtnQcRun
			_SaveSettings()
			_RunQcOnlyPipeline()

		Case $idBtnQcReport
			_OpenQcReportDialog()

		Case $idBtnMp3
			_SaveSettings()
			_RunMp3AssemblyOnly()

		Case $idBtnStop
			$g_bStopRequested = True
			_PreventSleep(False)
			_LlamaStop()
			If $g_iRunningPid > 0 Then
				RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
				If ProcessExists($g_iRunningPid) Then ProcessClose($g_iRunningPid)
			EndIf
			_Log("Запрошена остановка процесса...")
	EndSwitch
WEnd

; =========================================================
; ГРАФИКА (GDI+ PNG поверх подложки bg.jpg)
; =========================================================

Func _InitBgCanvas()
	If Not FileExists($g_sImgBg) Then Return
	Local $hSrc = _GDIPlus_ImageLoadFromFile($g_sImgBg)
	If @error Or $hSrc = 0 Then Return

	$g_hBgBitmap960 = _GDIPlus_BitmapCreateFromScan0(960, 540)
	Local $hGfx = _GDIPlus_ImageGetGraphicsContext($g_hBgBitmap960)
	_GDIPlus_GraphicsSetInterpolationMode($hGfx, 7) ; HighQualityBicubic
	_GDIPlus_GraphicsDrawImageRect($hGfx, $hSrc, 0, 0, 960, 540)

	_GDIPlus_GraphicsDispose($hGfx)
	_GDIPlus_ImageDispose($hSrc)
EndFunc

Func _SetPngOnPic($idPic, $sPngPath, $iX, $iY, $iW, $iH)
	If Not FileExists($sPngPath) Then Return

	Local $hPng = _GDIPlus_ImageLoadFromFile($sPngPath)
	If @error Or $hPng = 0 Then Return

	Local $hBmp = _GDIPlus_BitmapCreateFromScan0($iW, $iH)
	Local $hGfx = _GDIPlus_ImageGetGraphicsContext($hBmp)
	_GDIPlus_GraphicsSetInterpolationMode($hGfx, 7) ; HighQualityBicubic
	_GDIPlus_GraphicsSetSmoothingMode($hGfx, 4) ; AntiAlias

	; Подкладываем точный фрагмент фона bg.jpg под прозрачный PNG
	If $g_hBgBitmap960 Then
		_GDIPlus_GraphicsDrawImageRectRect($hGfx, $g_hBgBitmap960, $iX, $iY, $iW, $iH, 0, 0, $iW, $iH)
	EndIf
	_GDIPlus_GraphicsDrawImageRect($hGfx, $hPng, 0, 0, $iW, $iH)

	Local $hHBitmap = _GDIPlus_BitmapCreateHBITMAPFromBitmap($hBmp)
	Local $hOld = _SendMessage(GUICtrlGetHandle($idPic), 0x0172, 0, $hHBitmap) ; STM_SETIMAGE, IMAGE_BITMAP
	If $hOld Then _WinAPI_DeleteObject($hOld)

	_GDIPlus_GraphicsDispose($hGfx)
	_GDIPlus_BitmapDispose($hBmp)
	_GDIPlus_ImageDispose($hPng)
EndFunc

; =========================================================
; ОКНО ПРОСМОТРА И ВЫБОРА ПРОЕКТОВ
; =========================================================

Func _CountFiles($sDir, $sMask)
	If Not FileExists($sDir) Then Return 0
	Local $aList = _FileListToArray($sDir, $sMask, $FLTA_FILES)
	If @error Or Not IsArray($aList) Then Return 0
	Return $aList[0]
EndFunc

Func _FillProjectsList($idLV, $sOutBase, ByRef $aProjPaths)
	_GUICtrlListView_DeleteAllItems($idLV)
	Dim $aProjPaths[0]

	If Not FileExists($sOutBase) Then Return
	Local $aDirs = _FileListToArray($sOutBase, "*", $FLTA_FOLDERS)
	If @error Or Not IsArray($aDirs) Then Return

	For $i = 1 To $aDirs[0]
		Local $sDir = $sOutBase & "\" & $aDirs[$i]
		Local $sIni = $sDir & "\project.ini"
		If Not FileExists($sIni) Then ContinueLoop

		Local $sTitle  = IniRead($sIni, "Project", "OriginalTitle", $aDirs[$i])
		Local $iTotal  = Number(IniRead($sIni, "Project", "TotalChunks", "0"))
		Local $iChunks = _CountFiles($sDir & "\chunks", "*.txt")
		If $iTotal = 0 Then $iTotal = $iChunks

		Local $iTagged = _CountFiles($sDir & "\tagged", "*.txt")
		Local $iWav    = _CountFiles($sDir & "\wav", "*.wav")
		Local $iMp3    = _CountFiles($sDir & "\mp3", "*.mp3")

		Local $sVoice  = IniRead($sIni, "Engine", "Voice", "-")
		Local $sVMale  = IniRead($sIni, "Engine", "VoiceMale", "Нет")
		Local $sVFem   = IniRead($sIni, "Engine", "VoiceFemale", "Нет")
		Local $iExtra  = 0
		If $sVMale <> "" And $sVMale <> "Нет" And $sVMale <> $sVoice Then $iExtra += 1
		If $sVFem  <> "" And $sVFem  <> "Нет" And $sVFem  <> $sVoice Then $iExtra += 1
		If $iExtra > 0 Then $sVoice &= " (+" & $iExtra & ")"

		Local $sRow = $sTitle & "|" & $iTagged & "/" & $iTotal & "|" & $iWav & "/" & $iTotal & "|" & $iMp3 & "|" & $sVoice & "|" & $aDirs[$i]
		GUICtrlCreateListViewItem($sRow, $idLV)
		_ArrayAdd($aProjPaths, $sDir)
	Next
EndFunc

Func _OpenProjectsDialog()
	Local $sOutBase = $g_sOutputDir

	GUISetState(@SW_DISABLE, $hGUI)
	Local $hDlg = GUICreate("Проекты аудиокниг", 740, 380, -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU), -1, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
	GUISetFont(9, 400, 0, "Segoe UI")

	GUICtrlCreateLabel("Папка проектов: " & $sOutBase, 12, 10, 716, 18)

	Local $idLV = GUICtrlCreateListView("Название книги|Теги|Озвучка (WAV)|MP3|Диктор|Папка", 12, 32, 716, 296, _
			BitOR($LVS_REPORT, $LVS_SINGLESEL, $LVS_SHOWSELALWAYS))
	_GUICtrlListView_SetExtendedListViewStyle($idLV, BitOR($LVS_EX_FULLROWSELECT, $LVS_EX_GRIDLINES))
	_GUICtrlListView_SetColumnWidth($idLV, 0, 240)
	_GUICtrlListView_SetColumnWidth($idLV, 1, 75)
	_GUICtrlListView_SetColumnWidth($idLV, 2, 100)
	_GUICtrlListView_SetColumnWidth($idLV, 3, 45)
	_GUICtrlListView_SetColumnWidth($idLV, 4, 105)
	_GUICtrlListView_SetColumnWidth($idLV, 5, 130)

	Local $idBtnLoad    = GUICtrlCreateButton("Загрузить проект", 12, 338, 150, 30)
	Local $idBtnFolder  = GUICtrlCreateButton("Открыть папку", 170, 338, 120, 30)
	Local $idBtnRefresh = GUICtrlCreateButton("Обновить", 298, 338, 96, 30)
	Local $idBtnClose   = GUICtrlCreateButton("Закрыть", 632, 338, 96, 30)
	GUICtrlSetFont($idBtnLoad, 9, 700, 0, "Segoe UI")

	Local $aProjPaths[0]
	_FillProjectsList($idLV, $sOutBase, $aProjPaths)

	GUISetState(@SW_SHOW, $hDlg)

	While 1
		Switch GUIGetMsg()
			Case $GUI_EVENT_CLOSE, $idBtnClose
				ExitLoop

			Case $idBtnRefresh
				_FillProjectsList($idLV, $sOutBase, $aProjPaths)

			Case $idBtnFolder
				Local $iSel = _GUICtrlListView_GetNextItem($idLV)
				If $iSel >= 0 And $iSel < UBound($aProjPaths) Then
					ShellExecute($aProjPaths[$iSel])
				EndIf

			Case $idBtnLoad
				Local $iSel = _GUICtrlListView_GetNextItem($idLV)
				If $iSel < 0 Or $iSel >= UBound($aProjPaths) Then
					MsgBox(48, "Проекты", "Выберите проект из списка.", 0, $hDlg)
					ContinueLoop
				EndIf

				Local $sSelDir = $aProjPaths[$iSel]
				Local $sIni    = $sSelDir & "\project.ini"
				Local $sTitle  = IniRead($sIni, "Project", "OriginalTitle", "")

				$g_sActiveProjDir = $sSelDir
				Local $sDispTitle = ($sTitle <> "") ? $sTitle : StringRegExpReplace($sSelDir, "^.*\\", "")
				GUICtrlSetData($idInBook, "[Проект загружен] " & $sDispTitle)
				_SetSplitControlsLocked(True)
				GUICtrlSetState($idChkSkip, $GUI_CHECKED)

				; Восстанавливаем голоса, модель и сэмплирование из project.ini
				Local $sPModel  = IniRead($sIni, "Engine", "Model", "")
				Local $sPVoice  = IniRead($sIni, "Engine", "Voice", "")
				Local $sPVMale  = IniRead($sIni, "Engine", "VoiceMale", "Нет")
				Local $sPVFem   = IniRead($sIni, "Engine", "VoiceFemale", "Нет")
				Local $sPPrompt = IniRead($sIni, "Engine", "Prompt", "")
				Local $sPVram   = IniRead($sIni, "Engine", "VramProfile", "")
				Local $sPTemp   = IniRead($sIni, "Sampling", "Temp", "")
				Local $sPTopP   = IniRead($sIni, "Sampling", "TopP", "")
				Local $sPTopK   = IniRead($sIni, "Sampling", "TopK", "")

				If $sPModel <> "" Then
					If Not FileExists($sPModel) And FileExists($g_sModelsDir & "\" & $sPModel) Then $sPModel = $g_sModelsDir & "\" & $sPModel
					GUICtrlSetData($idInModel, $sPModel)
				EndIf
				If $sPVoice  <> "" Then GUICtrlSetData($idCmbVoiceAuthor, $sPVoice)
				GUICtrlSetData($idCmbVoiceMale,   ($sPVMale <> "") ? $sPVMale : "Нет")
				GUICtrlSetData($idCmbVoiceFemale, ($sPVFem  <> "") ? $sPVFem  : "Нет")
				If $sPPrompt <> "" Then GUICtrlSetData($idCmbPrompt, $sPPrompt)
				If $sPVram   <> "" Then GUICtrlSetData($idCmbVram,   $sPVram)
				If $sPTemp   <> "" Then GUICtrlSetData($idInTemp,    $sPTemp)
				If $sPTopP   <> "" Then GUICtrlSetData($idInTopP,    $sPTopP)
				If $sPTopK   <> "" Then GUICtrlSetData($idInTopK,    $sPTopK)
				_UpdateVoiceTooltips()

				Local $iTotal = Number(IniRead($sIni, "Project", "TotalChunks", "0"))
				Local $iWav   = _CountFiles($sSelDir & "\wav", "*.wav")
				Local $iTag   = _CountFiles($sSelDir & "\tagged", "*.txt")

				_SaveSettings()
				_Log("Загружен проект: " & $sTitle & " (" & $sSelDir & ")")
				_Log("Статус проекта - теги: " & $iTag & "/" & $iTotal & ", WAV: " & $iWav & "/" & $iTotal & ". Нарезка отключена, пропуск готовых включен.")
				GUICtrlSetData($idLblStatus, "Проект загружен: " & $sTitle & " (готово WAV: " & $iWav & " из " & $iTotal & ")")
				ExitLoop
		EndSwitch
	WEnd

	GUIDelete($hDlg)
	GUISetState(@SW_ENABLE, $hGUI)
	WinActivate($hGUI)
EndFunc

; =========================================================
; ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ И КОНТРОЛЬ VRAM
; =========================================================

Func _OnExitCleanup()
	SoundPlay("")
	_PreventSleep(False)
EndFunc

Func _MakeLabel($sText, $iX, $iY, $iW, $iH)
	Local $id = GUICtrlCreateLabel($sText, $iX, $iY, $iW, $iH)
	GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor(-1, 0x2B2118)
	Return $id
EndFunc

Func _SetActionButtonsState($bRunning)
	Local $iMainState = $bRunning ? $GUI_DISABLE : $GUI_ENABLE
	Local $iStopState = $bRunning ? $GUI_ENABLE : $GUI_DISABLE
	GUICtrlSetState($idBtnCharMap,  $iMainState)
	GUICtrlSetState($idBtnTag,      $iMainState)
	GUICtrlSetState($idBtnStart,    $iMainState)
	GUICtrlSetState($idBtnQcRun,    $iMainState)
	GUICtrlSetState($idBtnQcReport, $iMainState)
	GUICtrlSetState($idBtnMp3,      $iMainState)
	GUICtrlSetState($idBtnProjects, $iMainState)
	GUICtrlSetState($idBtnStop,     $iStopState)
EndFunc

Func _ResolveCurrentProjectDir()
	If $g_sActiveProjDir <> "" And FileExists($g_sActiveProjDir) Then
		Return $g_sActiveProjDir
	EndIf

	Local $sBookPath = StringStripWS(GUICtrlRead($idInBook), 3)
	If $sBookPath = "" Or StringLeft($sBookPath, 17) = "[Проект загружен]" Then Return ""

	Local $sFileName = StringRegExpReplace($sBookPath, "^.*\\", "")
	Local $sBaseName = StringRegExpReplace($sFileName, "(?i)\.fb2\.zip$|\.(fb2|zip|txt)$", "")
	Local $sSafeProj = _TranslitSafe($sBaseName, 45)
	If $sSafeProj = "" Then Return ""

	Local $sCandidate = $g_sOutputDir & "\" & $sSafeProj
	If FileExists($sCandidate) Then Return $sCandidate
	Return ""
EndFunc

Func _UpdateVoiceTooltips()
	Local $sA = GUICtrlRead($idCmbVoiceAuthor)
	Local $sM = GUICtrlRead($idCmbVoiceMale)
	Local $sF = GUICtrlRead($idCmbVoiceFemale)

	GUICtrlSetTip($idCmbVoiceAuthor, "Основной голос (Автор, реплики рассказчика «я» и теги без male/female voice)." & @CRLF & "Выбран: " & $sA)

	If $sM = "Нет" Or $sM = "" Then
		GUICtrlSetTip($idCmbVoiceMale, "Второй мужской голос (реплики с тегом male voice)." & @CRLF & "Сейчас: Нет (озвучивается голосом Автора)")
	Else
		GUICtrlSetTip($idCmbVoiceMale, "Второй мужской голос (переключается по тегу male voice)." & @CRLF & "Выбран: " & $sM)
	EndIf

	If $sF = "Нет" Or $sF = "" Then
		GUICtrlSetTip($idCmbVoiceFemale, "Женские реплики (тег female voice)." & @CRLF & "Сейчас: Нет (озвучивается голосом Автора)")
	Else
		GUICtrlSetTip($idCmbVoiceFemale, "Женские реплики (только при точном теге female voice)." & @CRLF & "Выбран: " & $sF)
	EndIf
EndFunc

Func _SetSplitControlsLocked($bLocked, $bChecked = False)
	If $bLocked Then
		GUICtrlSetState($idChkSplit,    $GUI_UNCHECKED)
		GUICtrlSetState($idChkSplit,    $GUI_DISABLE)
		GUICtrlSetState($idLblChkSplit, $GUI_DISABLE)
		GUICtrlSetState($idInChunkSize, $GUI_DISABLE)
		GUICtrlSetState($idLblChunkSym, $GUI_DISABLE)
	Else
		GUICtrlSetState($idChkSplit,    $GUI_ENABLE)
		GUICtrlSetState($idLblChkSplit, $GUI_ENABLE)
		GUICtrlSetState($idInChunkSize, $GUI_ENABLE)
		GUICtrlSetState($idLblChunkSym, $GUI_ENABLE)
		GUICtrlSetState($idChkSplit,    $bChecked ? $GUI_CHECKED : $GUI_UNCHECKED)
	EndIf
EndFunc

Func _ToggleCheckbox($idChk)
	If BitAND(GUICtrlGetState($idChk), $GUI_DISABLE) = $GUI_DISABLE Then Return
	If BitAND(GUICtrlRead($idChk), $GUI_CHECKED) = $GUI_CHECKED Then
		GUICtrlSetState($idChk, $GUI_UNCHECKED)
	Else
		GUICtrlSetState($idChk, $GUI_CHECKED)
	EndIf
EndFunc

Func _EnsureDirs()
	Local $aDirs = [$g_sBinDir, $g_sModelsDir, $g_sVoicesDir, $g_sPromptsDir, $g_sOutputDir]
	For $sDir In $aDirs
		If Not FileExists($sDir) Then DirCreate($sDir)
	Next
	_EnsureCharMapPrompt(False)
EndFunc

Func _EnsureCharMapPrompt($bLog = False)
	Local $bNeedUpdate = True
	Local $bWasExisting = False
	If FileExists($g_sCharMapPromptFile) And FileGetSize($g_sCharMapPromptFile) > 50 Then
		$bWasExisting = True
		Local $sExisting = _ReadTextAutoEncoding($g_sCharMapPromptFile)
		If StringInStr($sExisting, "UPD ") > 0 And StringInStr($sExisting, "ADD:") > 0 And StringInStr($sExisting, "ПРАВИЛО ДЛЯ РАССКАЗЧИКА") > 0 Then
			$bNeedUpdate = False
		EndIf
	EndIf
	If Not $bNeedUpdate Then Return True

	Local $sDef = _
			"Ты - аналитик текста для подготовки аудиокниги. Твоя задача - вести и постепенно уточнять карту значимых персонажей книги." & @CRLF & @CRLF & _
			"На вход ты получишь:" & @CRLF & _
			"1. Пронумерованный список УЖЕ ИЗВЕСТНЫХ персонажей (`1. Имя | теги`, `2. ...`)." & @CRLF & _
			"2. Новый фрагмент текста книги." & @CRLF & @CRLF & _
			"Правила работы:" & @CRLF & _
			"- НЕ переписывай весь список целиком! Выводи ТОЛЬКО изменения, которые дал этот фрагмент." & @CRLF & _
			"- Если появился НОВЫЙ именованный персонаж (с прямой речью или активным участием в сцене), которого еще нет в списке, выведи строку:" & @CRLF & _
			"  ADD: Имя (прозвища, если есть) | english voice tags" & @CRLF & _
			"- Если в фрагменте появились НОВЫЕ ВАЖНЫЕ СВЕДЕНИЯ об УЖЕ ИЗВЕСТНОМ персонаже под номером N (выяснилось настоящее имя, фамилия, прозвище, характерное обращение вроде «Шина-тян» или «Кояма-сан», уточнился пол, возраст или постоянная манера речи), обнови именно эту строку:" & @CRLF & _
			"  UPD N: Полное имя (до 3-4 вариантов и прозвищ в скобках) | уточненные english voice tags" & @CRLF & _
			"- ПРАВИЛО ДЛЯ РАССКАЗЧИКА («Я») И ПОЛА ГОЛОСА:" & @CRLF & _
			"  - Если повествование идет от первого лица, обязательно добавь рассказчика в карту с пометкой `(я)` в скобках (например: `Син (я, Син-тян) | young, calm, ironic voice`). В описании его голоса СТРОГО НЕ ПИШИ слова `male` или `female` - только возраст, тембр и манеру речи." & @CRLF & _
			"  - Для всех остальных мужских персонажей обязательно указывай `male voice` в конце тегов (например: `low, raspy, older male voice`)." & @CRLF & _
			"  - Для женских персонажей обязательно указывай `female voice` в конце тегов (например: `young, light, calm female voice`)." & @CRLF & _
			"- ОГРАНИЧЕНИЕ НА СКОБКИ: указывай в скобках слева от `|` не больше 3-4 вариантов (только реальные прозвища, уменьшительные имена и обращения к ЭТОМУ конкретному персонажу). СТРОГО ЗАПРЕЩЕНО вписывать в скобки имена других персонажей или родственников." & @CRLF & _
			"- НЕ добавляй безымянных и эпизодических лиц, роли и описания по внешности (охранник, девушка, парень, мужчина, женщина, старик, прохожий, официант, продавец, водитель, незнакомец, дамочка, одноглазый мужчина, синеволосая женщина, зеленовласая девчонка, голос, толпа), а также шуточные отсылки, имена героев из фильмов/игр/сказок (вроде «Довакин», «Буратино», «Джедай») и просто упомянутые фамилии без участия в сцене." & @CRLF & _
			"- Описание голоса после знака `|` пиши СТРОГО НА АНГЛИЙСКОМ ЯЗЫКЕ: минимум 3 акустические характеристики через запятую (возраст + тембр/манера + пол). НИКОГДА не пиши голое `male voice` или `female voice`." & @CRLF & _
			"- СТРОГО ЗАПРЕЩЕНО писать визуальные теги и описание внешности (рост, одежда, цвет волос/глаз, шрамы, телосложение) - только звук и манера голоса." & @CRLF & _
			"- СТРОГО ЗАПРЕЩЕНО писать любые примечания, пояснения и рассуждения в скобках после тегов голоса (вроде `(Note: ...)`, `(However, ...)`, `Let's ...`)." & @CRLF & _
			"- Описывай только постоянную физическую базу голоса и манеру речи, НЕ привязывайся к сиюминутной эмоции сцены." & @CRLF & _
			"- Если в фрагменте нет ни новых значимых персонажей, ни важных уточнений по старым, верни ровно одно слово: НЕТ" & @CRLF & @CRLF & _
			"Формат вывода:" & @CRLF & _
			"Верни ТОЛЬКО команды ADD: и UPD N: (по одной на строку) либо слово НЕТ. Никаких вступлений, пояснений, заголовков и Markdown-разметки." & @CRLF & @CRLF & _
			"Пример правильного вывода:" & @CRLF & _
			"ADD: Син (я, Син-тян) | young, calm, ironic voice" & @CRLF & _
			"ADD: Дед Макар (старик, дед) | low, raspy, older male voice" & @CRLF & _
			"UPD 4: Кояма Шина (Кояма-сан, Шина, Шина-тян) | young, light, calm female voice"

	Local $bOk = _WriteUtf8NoBom($g_sCharMapPromptFile, $sDef)
	If $bLog Then
		If $bOk Then
			If $bWasExisting Then
				_Log("Обновлен системный промпт карты персонажей (v11, без тильды, правило (я)): " & $g_sCharMapPromptFile)
			Else
				_Log("Создан системный промпт карты персонажей: " & $g_sCharMapPromptFile)
			EndIf
		Else
			_Log("ОШИБКА: не удалось записать " & $g_sCharMapPromptFile)
		EndIf
	EndIf
	Return $bOk
EndFunc

Func _Log($sMsg)
	Local $sTime = StringFormat("[%02d:%02d:%02d] ", @HOUR, @MIN, @SEC)
	Local $sLine = $sTime & $sMsg

	; Дописываем в combine.log (UTF-8 без BOM)
	Local $hLog = FileOpen($g_sLogFile, 1 + 256)
	If $hLog <> -1 Then
		FileWriteLine($hLog, $sLine)
		FileClose($hLog)
	EndIf

	; Выводим в окно (держим последние ~22 КБ, чтобы интерфейс не тормозил и не упирался в лимит)
	Local $sOld = GUICtrlRead($idEditLog)
	Local $sNew = ($sOld <> "") ? ($sOld & @CRLF & $sLine) : $sLine
	If StringLen($sNew) > 22000 Then
		$sNew = StringRight($sNew, 18000)
		Local $iCut = StringInStr($sNew, @LF)
		If $iCut > 0 Then $sNew = StringMid($sNew, $iCut + 1)
	EndIf
	GUICtrlSetData($idEditLog, $sNew)
	Local $iLen = StringLen($sNew)
	GUICtrlSendMsg($idEditLog, 0x00B1, $iLen, $iLen)
	GUICtrlSendMsg($idEditLog, 0x00B7, 0, 0)
EndFunc

Func _GetNvidiaVram(ByRef $iTotalMB, ByRef $iUsedMB, ByRef $iFreeMB)
	$iTotalMB = 0
	$iUsedMB  = 0
	$iFreeMB  = 0

	Local $sCmdArgs = " --query-gpu=memory.total,memory.used,memory.free --format=csv,noheader,nounits"
	Local $iPid = Run("nvidia-smi" & $sCmdArgs, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
	If $iPid = 0 Then
		Local $sAltExe = @ProgramFilesDir & "\NVIDIA Corporation\NVSMI\nvidia-smi.exe"
		If FileExists($sAltExe) Then
			$iPid = Run('"' & $sAltExe & '"' & $sCmdArgs, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
		EndIf
	EndIf
	If $iPid = 0 Then Return False

	Local $sOut = ""
	Local $hTimer = TimerInit()
	While ProcessExists($iPid)
		$sOut &= StdoutRead($iPid)
		If TimerDiff($hTimer) > 8000 Then
			ProcessClose($iPid)
			Return False
		EndIf
		Sleep(20)
	WEnd
	$sOut &= StdoutRead($iPid)
	$sOut = StringReplace($sOut, @CR, "")

	Local $aM = StringRegExp($sOut, "(?m)^\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*$", 1)
	If @error Or Not IsArray($aM) Then Return False

	$iTotalMB = Number($aM[0])
	$iUsedMB  = Number($aM[1])
	$iFreeMB  = Number($aM[2])
	If $iTotalMB <= 0 Then Return False
	Return True
EndFunc

Func _CheckVramBeforeLaunch($sEngineName)
	Local $iTotal = 0, $iUsed = 0, $iFree = 0
	If Not _GetNvidiaVram($iTotal, $iUsed, $iFree) Then
		_Log("ВНИМАНИЕ: не удалось проверить видеопамять через nvidia-smi перед запуском " & $sEngineName & " - продолжаем без проверки.")
		Return True
	EndIf

	_Log("VRAM (nvidia-smi) перед запуском " & $sEngineName & ": занято " & $iUsed & " MiB, свободно " & $iFree & " MiB из " & $iTotal & " MiB.")
	If $iUsed > $g_iVramUsedLimitMB Then
		Local $sMsg = "Перед запуском " & $sEngineName & " занято " & $iUsed & " MiB видеопамяти (лимит: " & $g_iVramUsedLimitMB & " MiB)." & @CRLF & _
				"Свободно: " & $iFree & " MiB из " & $iTotal & " MiB." & @CRLF & @CRLF & _
				"Закройте программы, использующие видеокарту, и повторите запуск."
		_Log("ОШИБКА: запуск " & $sEngineName & " остановлен - занято " & $iUsed & " MiB VRAM (лимит " & $g_iVramUsedLimitMB & " MiB, свободно " & $iFree & " MiB).")
		MsgBox(48, "Видеопамять занята", $sMsg, 0, $hGUI)
		Return False
	EndIf

	Return True
EndFunc

Func _ScanFolders()
	; 1. Голоса (.wav в voices\)
	Local $aVoices = _FileListToArray($g_sVoicesDir, "*.wav", $FLTA_FILES)
	Local $sVoiceList = ""
	Local $sDefVoice = ""
	If Not @error Then
		For $i = 1 To $aVoices[0]
			Local $sBase = StringRegExpReplace($aVoices[$i], "\.[^.]+$", "")
			Local $sTag = FileExists($g_sVoicesDir & "\" & $sBase & ".txt") ? "" : " (нет .txt)"
			$sVoiceList &= $sBase & $sTag & "|"
		Next
		$sVoiceList = StringTrimRight($sVoiceList, 1)
		$sDefVoice = StringSplit($sVoiceList, "|")[1]
	Else
		$sVoiceList = "(нет .wav в voices\)"
		$sDefVoice = $sVoiceList
	EndIf

	; Автор - без пункта "Нет"
	GUICtrlSetData($idCmbVoiceAuthor, "|" & $sVoiceList, $sDefVoice)
	; Мужской и Женский - с пунктом "Нет" по умолчанию
	Local $sOptList = ($sVoiceList <> "(нет .wav в voices\)") ? ("Нет|" & $sVoiceList) : "Нет"
	GUICtrlSetData($idCmbVoiceMale,   "|" & $sOptList, "Нет")
	GUICtrlSetData($idCmbVoiceFemale, "|" & $sOptList, "Нет")

	; 2. Промпты (.txt в prompts\, исключая служебный character-map.txt)
	Local $aPrompts = _FileListToArray($g_sPromptsDir, "*.txt", $FLTA_FILES)
	Local $sPromptList = ""
	Local $sDefPrompt = ""
	If Not @error Then
		For $i = 1 To $aPrompts[0]
			If StringLower($aPrompts[$i]) = "character-map.txt" Then ContinueLoop
			$sPromptList &= $aPrompts[$i] & "|"
			If $sDefPrompt = "" Then $sDefPrompt = $aPrompts[$i]
		Next
	EndIf
	If $sPromptList <> "" Then
		$sPromptList = StringTrimRight($sPromptList, 1)
	Else
		$sPromptList = "(нет .txt в prompts\)"
		$sDefPrompt = $sPromptList
	EndIf
	GUICtrlSetData($idCmbPrompt, "|" & $sPromptList, $sDefPrompt)
EndFunc

Func _CheckEnvironment()
	Local $sCli    = $g_sBinDir & "\audiocpp_cli.exe"
	Local $sFfmpeg = $g_sBinDir & "\ffmpeg.exe"
	Local $s7za    = $g_sBinDir & "\7za.exe"

	If Not FileExists($sFfmpeg) Then _Log("ВНИМАНИЕ: не найден Bin\ffmpeg.exe")
	If Not FileExists($s7za)    Then _Log("ВНИМАНИЕ: не найден Bin\7za.exe (нужен для .fb2.zip)")

	If Not FileExists($sCli) Then
		_SetPngOnPic($idLampCuda, $g_sPngRed, 72, 56, 24, 24)
		GUICtrlSetData($idLblCuda, "CUDA / Drama 3: не найден Bin\audiocpp_cli.exe")
		_Log("ОШИБКА: не найден Bin\audiocpp_cli.exe")
	Else
		Local $iPid = Run('"' & $sCli & '" --list-devices', $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
		Local $sOut = ""
		While ProcessExists($iPid)
			$sOut &= StdoutRead($iPid)
			Sleep(20)
		WEnd
		$sOut &= StdoutRead($iPid)

		Local $aVram = StringRegExp($sOut, "(?i)Total VRAM:\s*(\d+)\s*MiB", 1)
		Local $aGpu  = StringRegExp($sOut, "(?i)Device 0:\s*([^,\r\n]+)", 1)

		If IsArray($aVram) Then
			$g_iDetectedVramMB = Number($aVram[0])
			If IsArray($aGpu) Then $g_sGpuName = StringStripWS($aGpu[0], 3)
			Local $fGb = Round($g_iDetectedVramMB / 1024, 1)

			If $fGb >= 22 Then
				$g_iAutoCpuLayers = 4
			ElseIf $fGb >= 15 Then
				$g_iAutoCpuLayers = 24
			ElseIf $fGb >= 11 Then
				$g_iAutoCpuLayers = 32
			Else
				$g_iAutoCpuLayers = 40
			EndIf

			Local $iNvTotal = 0, $iNvUsed = 0, $iNvFree = 0
			Local $bHasNv = _GetNvidiaVram($iNvTotal, $iNvUsed, $iNvFree)

			_SetPngOnPic($idLampCuda, $g_sPngGreen, 72, 56, 24, 24)
			If $bHasNv Then
				GUICtrlSetData($idLblCuda, "CUDA: " & $g_sGpuName & " (" & $fGb & " ГБ VRAM -> авто " & $g_iAutoCpuLayers & " слоев в RAM)")
				_Log("CUDA готов: " & $g_sGpuName & " (" & $g_iDetectedVramMB & " MiB). Авто-профиль: --moe-cpu-expert-layers " & $g_iAutoCpuLayers)
				_Log("VRAM (nvidia-smi): занято " & $iNvUsed & " MiB, свободно " & $iNvFree & " MiB из " & $iNvTotal & " MiB.")
				If $iNvUsed > $g_iVramUsedLimitMB Then
					_Log("ВНИМАНИЕ: занято больше " & $g_iVramUsedLimitMB & " MiB VRAM - перед запуском LLM или Drama 3 освободите видеопамять.")
				EndIf
			Else
				GUICtrlSetData($idLblCuda, "CUDA: " & $g_sGpuName & " (" & $fGb & " ГБ VRAM -> авто " & $g_iAutoCpuLayers & " слоев в RAM)")
				_Log("CUDA готов: " & $g_sGpuName & " (" & $g_iDetectedVramMB & " MiB). Авто-профиль: --moe-cpu-expert-layers " & $g_iAutoCpuLayers)
				_Log("ВНИМАНИЕ: не удалось проверить занятость видеопамяти через nvidia-smi.")
			EndIf
		Else
			_SetPngOnPic($idLampCuda, $g_sPngRed, 72, 56, 24, 24)
			GUICtrlSetData($idLblCuda, "CUDA / Drama 3: видеокарта CUDA не обнаружена")
			_Log("ОШИБКА: CUDA-устройство не найдено в выводе audiocpp_cli --list-devices")
		EndIf
	EndIf

	_CheckLlamaServer()
	_CheckWhisperQc()
EndFunc

Func _CheckLlamaServer()
	If FileExists($g_sLlamaExe) Then
		_SetPngOnPic($idLampLlama, $g_sPngGreen, 72, 88, 24, 24)
		GUICtrlSetData($idLblLlamaSt, "готов (Bin\llama.cpp\llama-server.exe)")
		_Log("llama-server готов: " & $g_sLlamaExe)
	Else
		_SetPngOnPic($idLampLlama, $g_sPngRed, 72, 88, 24, 24)
		GUICtrlSetData($idLblLlamaSt, "не найден Bin\llama.cpp\llama-server.exe")
		_Log("ОШИБКА: не найден " & $g_sLlamaExe)
	EndIf
EndFunc

Func _CheckWhisperQc()
	If FileExists($g_sWhisperExe) And FileExists($g_sWhisperModel) Then
		_Log("QC-модуль (Whisper CPU) готов: whisper-cli.exe + ggml-base-q8_0.bin")
	Else
		If Not FileExists($g_sWhisperExe) Then _Log("ВНИМАНИЕ (QC): не найден " & $g_sWhisperExe)
		If Not FileExists($g_sWhisperModel) Then _Log("ВНИМАНИЕ (QC): не найдена модель " & $g_sWhisperModel)
	EndIf
EndFunc

Func _DummyComErr()
	SetError(1)
EndFunc

Func _GetEffectiveCpuLayers()
	Local $sSel = GUICtrlRead($idCmbVram)
	If StringLeft($sSel, 4) = "Авто" Then Return $g_iAutoCpuLayers
	If StringLeft($sSel, 2) = "8 "   Then Return 40
	If StringLeft($sSel, 2) = "12"   Then Return 32
	If StringLeft($sSel, 2) = "16"   Then Return 24
	If StringLeft($sSel, 2) = "24"   Then Return 4
	Return 24
EndFunc

Func _LoadSettings()
	If Not FileExists($g_sIniFile) Then Return

	Local $sActiveProj = IniRead($g_sIniFile, "Paths", "ActiveProjDir", "")
	If $sActiveProj <> "" And FileExists($sActiveProj & "\project.ini") And FileExists($sActiveProj & "\chunks") Then
		$g_sActiveProjDir = $sActiveProj
		Local $sPTitle = IniRead($sActiveProj & "\project.ini", "Project", "OriginalTitle", "")
		If $sPTitle = "" Then $sPTitle = StringRegExpReplace($sActiveProj, "^.*\\", "")
		GUICtrlSetData($idInBook, "[Проект загружен] " & $sPTitle)
	Else
		$g_sActiveProjDir = ""
		Local $sBook = IniRead($g_sIniFile, "Paths", "Book", "")
		If $sBook <> "" And StringLeft($sBook, 17) <> "[Проект загружен]" Then GUICtrlSetData($idInBook, $sBook)
	EndIf

	Local $sModel = IniRead($g_sIniFile, "Engine", "Model", "")
	If $sModel <> "" Then
		If Not FileExists($sModel) And FileExists($g_sModelsDir & "\" & $sModel) Then $sModel = $g_sModelsDir & "\" & $sModel
		GUICtrlSetData($idInModel, $sModel)
	EndIf

	Local $sVoice = IniRead($g_sIniFile, "Engine", "Voice", "")
	If $sVoice <> "" Then GUICtrlSetData($idCmbVoiceAuthor, $sVoice)

	Local $sVMale = IniRead($g_sIniFile, "Engine", "VoiceMale", "Нет")
	GUICtrlSetData($idCmbVoiceMale, ($sVMale <> "") ? $sVMale : "Нет")

	Local $sVFem = IniRead($g_sIniFile, "Engine", "VoiceFemale", "Нет")
	GUICtrlSetData($idCmbVoiceFemale, ($sVFem <> "") ? $sVFem : "Нет")

	Local $sPrompt = IniRead($g_sIniFile, "Engine", "Prompt", "")
	If $sPrompt <> "" Then GUICtrlSetData($idCmbPrompt, $sPrompt)

	Local $sVram = IniRead($g_sIniFile, "Engine", "VramProfile", "Авто")
	GUICtrlSetData($idCmbVram, $sVram)

	Local $sLlmModel = IniRead($g_sIniFile, "Engine", "LlmModel", "")
	If $sLlmModel <> "" Then GUICtrlSetData($idInLlmModel, $sLlmModel)

	GUICtrlSetData($idInTemp,      IniRead($g_sIniFile, "Sampling", "Temp", "1.0"))
	GUICtrlSetData($idInTopP,      IniRead($g_sIniFile, "Sampling", "TopP", "0.9"))
	GUICtrlSetData($idInTopK,      IniRead($g_sIniFile, "Sampling", "TopK", "4097"))
	GUICtrlSetData($idInChunkSize, IniRead($g_sIniFile, "Stages", "ChunkSize", "700"))

	If $g_sActiveProjDir <> "" Then
		_SetSplitControlsLocked(True)
	Else
		_SetSplitControlsLocked(False, IniRead($g_sIniFile, "Stages", "Split", "1") = "1")
	EndIf
	GUICtrlSetState($idChkSkip,   IniRead($g_sIniFile, "Stages", "Skip",   "1") = "1" ? $GUI_CHECKED : $GUI_UNCHECKED)
	GUICtrlSetState($idChkAutoQc, IniRead($g_sIniFile, "Stages", "AutoQc", "0") = "1" ? $GUI_CHECKED : $GUI_UNCHECKED)
EndFunc

Func _SaveSettings()
	Local $sBookField = StringStripWS(GUICtrlRead($idInBook), 3)
	If StringLeft($sBookField, 17) <> "[Проект загружен]" Then
		IniWrite($g_sIniFile, "Paths", "Book", $sBookField)
	EndIf
	IniWrite($g_sIniFile, "Paths", "ActiveProjDir", $g_sActiveProjDir)

	IniWrite($g_sIniFile, "Engine", "Model",       GUICtrlRead($idInModel))
	IniWrite($g_sIniFile, "Engine", "Voice",       GUICtrlRead($idCmbVoiceAuthor))
	IniWrite($g_sIniFile, "Engine", "VoiceMale",   GUICtrlRead($idCmbVoiceMale))
	IniWrite($g_sIniFile, "Engine", "VoiceFemale", GUICtrlRead($idCmbVoiceFemale))
	IniWrite($g_sIniFile, "Engine", "Prompt",      GUICtrlRead($idCmbPrompt))
	IniWrite($g_sIniFile, "Engine", "VramProfile", GUICtrlRead($idCmbVram))
	IniWrite($g_sIniFile, "Engine", "LlmModel",    GUICtrlRead($idInLlmModel))

	IniWrite($g_sIniFile, "Sampling", "Temp", GUICtrlRead($idInTemp))
	IniWrite($g_sIniFile, "Sampling", "TopP", GUICtrlRead($idInTopP))
	IniWrite($g_sIniFile, "Sampling", "TopK", GUICtrlRead($idInTopK))

	IniWrite($g_sIniFile, "Stages", "ChunkSize", GUICtrlRead($idInChunkSize))
	IniWrite($g_sIniFile, "Stages", "Split",  BitAND(GUICtrlRead($idChkSplit),  $GUI_CHECKED) ? "1" : "0")
	IniWrite($g_sIniFile, "Stages", "Skip",   BitAND(GUICtrlRead($idChkSkip),   $GUI_CHECKED) ? "1" : "0")
	IniWrite($g_sIniFile, "Stages", "AutoQc", BitAND(GUICtrlRead($idChkAutoQc), $GUI_CHECKED) ? "1" : "0")
EndFunc

Func _SaveProjectEngineSettings($sProjDir)
	Local $sProjIni = $sProjDir & "\project.ini"
	IniWrite($sProjIni, "Engine", "Model",       GUICtrlRead($idInModel))
	IniWrite($sProjIni, "Engine", "Voice",       GUICtrlRead($idCmbVoiceAuthor))
	IniWrite($sProjIni, "Engine", "VoiceMale",   GUICtrlRead($idCmbVoiceMale))
	IniWrite($sProjIni, "Engine", "VoiceFemale", GUICtrlRead($idCmbVoiceFemale))
	IniWrite($sProjIni, "Engine", "Prompt",      GUICtrlRead($idCmbPrompt))
	IniWrite($sProjIni, "Engine", "VramProfile", GUICtrlRead($idCmbVram))
	IniWrite($sProjIni, "Sampling", "Temp",      GUICtrlRead($idInTemp))
	IniWrite($sProjIni, "Sampling", "TopP",      GUICtrlRead($idInTopP))
	IniWrite($sProjIni, "Sampling", "TopK",      GUICtrlRead($idInTopK))
EndFunc

; =========================================================
; КОНВЕРТАЦИЯ ГОЛОСА (MP3 -> WAV)
; =========================================================
Func _AddVoiceFromMp3()
	Local $sFfmpeg = $g_sBinDir & "\ffmpeg.exe"
	If Not FileExists($sFfmpeg) Then
		_Log("ОШИБКА: не найден Bin\ffmpeg.exe")
		MsgBox(16, "Ошибка", "Не найден Bin\ffmpeg.exe для конвертации.")
		Return
	EndIf

	Local $sMp3 = FileOpenDialog("Выберите образец голоса (MP3)", $g_sBaseDir, "Аудио (*.mp3;*.wav;*.m4a;*.ogg)|Все файлы (*.*)", 1)
	If @error Or $sMp3 = "" Then Return

	Local $sRawName = StringRegExpReplace(StringRegExpReplace($sMp3, "^.*\\", ""), "\.[^.]+$", "")
	Local $sSafeName = _TranslitSafe($sRawName)
	If $sSafeName = "" Then $sSafeName = "voice_" & @HOUR & @MIN & @SEC

	Local $sInputName = InputBox("Имя голоса", "Латиницей (для папки voices\):", $sSafeName)
	If @error Or StringStripWS($sInputName, 3) = "" Then Return
	$sSafeName = _TranslitSafe($sInputName)

	Local $sOutWav = $g_sVoicesDir & "\" & $sSafeName & ".wav"
	Local $sOutTxt = $g_sVoicesDir & "\" & $sSafeName & ".txt"

	_Log("Конвертация голоса в WAV (44100 Hz, mono, 16-bit): " & $sSafeName & ".wav ...")
	Local $sCmd = '"' & $sFfmpeg & '" -y -i "' & $sMp3 & '" -ar 44100 -ac 1 -c:a pcm_s16le "' & $sOutWav & '"'
	Local $iRet = RunWait($sCmd, $g_sBinDir, @SW_HIDE)

	If $iRet = 0 And FileExists($sOutWav) Then
		If Not FileExists($sOutTxt) Then
			Local $sVoiceHint = _
				"ВАЖНО: Текст в этом файле должен ТОЧНО соответствовать тому, что звучит в аудиозаписи." & @CRLF & _
				"Все цифры, даты и сокращения пишите буквами (словами)." & @CRLF & _
				"Ниже - приблизительный текст: сотрите эту памятку и лишнее, затем отредактируйте расшифровку." & @CRLF & _
				"------------------------------------------------------------" & @CRLF
			Local $sDraftText = ""
			If FileExists($g_sWhisperExe) And FileExists($g_sWhisperModel) Then
				_Log("Whisper: распознавание чернового текста для образца " & $sSafeName & ".wav ...")
				GUICtrlSetData($idLblStatus, "Whisper: черновая расшифровка образца голоса " & $sSafeName & "...")
				GUICtrlSetData($idLblTimer, "")
				$g_bStopRequested = False
				$sDraftText = _QcRunWhisper($sOutWav, @TempDir & "\voice_draft_" & $sSafeName)
				GUICtrlSetData($idLblStatus, "Готов к работе")
				If $sDraftText <> "" Then
					_Log("Черновик текста от Whisper записан в " & $sSafeName & ".txt")
				Else
					_Log("ВНИМАНИЕ: Whisper не вернул текст для образца " & $sSafeName & ".wav - впишите текст вручную.")
				EndIf
			Else
				_Log("Whisper недоступен - создана заготовка " & $sSafeName & ".txt без черновой расшифровки.")
			EndIf
			Local $sOutBody = $sVoiceHint & (($sDraftText <> "") ? $sDraftText : "(впишите сюда текст из аудиозаписи)")
			_WriteUtf8NoBom($sOutTxt, $sOutBody)
		EndIf
		_Log("Голос успешно добавлен: " & $sSafeName & ".wav")
		Local $sPrevM = GUICtrlRead($idCmbVoiceMale)
		Local $sPrevF = GUICtrlRead($idCmbVoiceFemale)
		_ScanFolders()
		GUICtrlSetData($idCmbVoiceAuthor, $sSafeName)
		If $sPrevM <> "" Then GUICtrlSetData($idCmbVoiceMale,   $sPrevM)
		If $sPrevF <> "" Then GUICtrlSetData($idCmbVoiceFemale, $sPrevF)
		_UpdateVoiceTooltips()
		ShellExecute($sOutTxt) ; Сразу открываем .txt, чтобы вписать расшифровку
	Else
		_Log("ОШИБКА: ffmpeg не смог сконвертировать файл (код " & $iRet & ")")
	EndIf
EndFunc

; =========================================================
; ТРАНСЛИТЕРАЦИЯ И ОЧИСТКА ИМЁН (ASCII для CLI)
; =========================================================
Func _TranslitSafe($sText, $iMaxLen = 45)
	Local $aRu = ["а","б","в","г","д","е","ё","ж","з","и","й","к","л","м","н","о","п","р","с","т","у","ф","х","ц","ч","ш","щ","ъ","ы","ь","э","ю","я", _
			"А","Б","В","Г","Д","Е","Ё","Ж","З","И","Й","К","Л","М","Н","О","П","Р","С","Т","У","Ф","Х","Ц","Ч","Ш","Щ","Ъ","Ы","Ь","Э","Ю","Я"]
	Local $aEn = ["a","b","v","g","d","e","yo","zh","z","i","y","k","l","m","n","o","p","r","s","t","u","f","kh","ts","ch","sh","shch","","y","","e","yu","ya", _
			"A","B","V","G","D","E","Yo","Zh","Z","I","Y","K","L","M","N","O","P","R","S","T","U","F","Kh","Ts","Ch","Sh","Shch","","Y","","E","Yu","Ya"]

	For $i = 0 To UBound($aRu) - 1
		$sText = StringReplace($sText, $aRu[$i], $aEn[$i], 0, 1)
	Next

	; Заменяем всё, кроме латиницы, цифр и дефиса, на подчеркивание
	$sText = StringRegExpReplace($sText, "[^A-Za-z0-9\-]+", "_")
	$sText = StringRegExpReplace($sText, "^_+|_+$", "")
	If StringLen($sText) > $iMaxLen Then $sText = StringLeft($sText, $iMaxLen)
	Return $sText
EndFunc

; =========================================================
; РАСПАКОВКА .FB2.ZIP ЧЕРЕЗ 7za.exe
; =========================================================
Func _ExtractFb2FromZip($sZipPath, $sTargetDir)
	Local $s7za = $g_sBinDir & "\7za.exe"
	If Not FileExists($s7za) Then
		_Log("ОШИБКА: не найден Bin\7za.exe для распаковки " & $sZipPath)
		Return ""
	EndIf

	If FileExists($sTargetDir) Then DirRemove($sTargetDir, 1)
	DirCreate($sTargetDir)

	Local $sCmd = '"' & $s7za & '" e -y "' & $sZipPath & '" -o"' & $sTargetDir & '" *.fb2'
	Local $iRet = RunWait($sCmd, $g_sBinDir, @SW_HIDE)
	If $iRet <> 0 Then
		_Log("ОШИБКА: 7za.exe завершился с кодом " & $iRet)
		Return ""
	EndIf

	Local $aFb2 = _FileListToArray($sTargetDir, "*.fb2", $FLTA_FILES)
	If @error Or $aFb2[0] = 0 Then
		_Log("ОШИБКА: внутри архива не найден .fb2 файл.")
		Return ""
	EndIf

	Return $sTargetDir & "\" & $aFb2[1]
EndFunc

; =========================================================
; ПОДГОТОВКА ПРОЕКТА И НАРЕЗКА КНИГИ (.FB2 / .FB2.ZIP / .TXT)
; =========================================================

Func _PrepareAndSplitBook()
	Local $bDoSplit = (BitAND(GUICtrlRead($idChkSplit), $GUI_CHECKED) = $GUI_CHECKED)

	; Если работаем с загруженным проектом без перенарезки (исходный .fb2.zip не требуется)
	If Not $bDoSplit And $g_sActiveProjDir <> "" And FileExists($g_sActiveProjDir & "\project.ini") Then
		DirCreate($g_sActiveProjDir & "\chunks")
		DirCreate($g_sActiveProjDir & "\tagged")
		DirCreate($g_sActiveProjDir & "\wav")
		DirCreate($g_sActiveProjDir & "\mp3")
		_Log("Продолжение проекта без исходного файла (нарезка пропущена): " & $g_sActiveProjDir)
		Return $g_sActiveProjDir
	EndIf

	Local $sBookPath = StringStripWS(GUICtrlRead($idInBook), 3)
	If StringLeft($sBookPath, 17) = "[Проект загружен]" Then
		If $bDoSplit Then
			_Log("ОШИБКА: для перенарезки книги выберите исходный файл (.fb2 / .fb2.zip / .txt) через «Обзор...» или снимите галочку «Нарезать книгу».")
			Return ""
		EndIf
		If $g_sActiveProjDir <> "" And FileExists($g_sActiveProjDir) Then
			Return $g_sActiveProjDir
		EndIf
		_Log("ОШИБКА: папка загруженного проекта не найдена.")
		Return ""
	EndIf

	If $sBookPath = "" Or Not FileExists($sBookPath) Then
		_Log("ОШИБКА: не выбран файл книги или файл не существует.")
		Return ""
	EndIf

	Local $sOutBase = $g_sOutputDir

	Local $iMaxChunk = Number(GUICtrlRead($idInChunkSize))
	If $iMaxChunk < 200 Then $iMaxChunk = 700

	Local $sFileName = StringRegExpReplace($sBookPath, "^.*\\", "")
	Local $sBaseName = StringRegExpReplace($sFileName, "(?i)\.fb2\.zip$|\.(fb2|zip|txt)$", "")
	Local $sSafeProj = _TranslitSafe($sBaseName, 45)
	If $sSafeProj = "" Then $sSafeProj = "book_" & @YEAR & @MON & @MDAY

	Local $sProjDir   = $sOutBase & "\" & $sSafeProj
	Local $sChunksDir = $sProjDir & "\chunks"
	Local $sTaggedDir = $sProjDir & "\tagged"
	Local $sWavDir    = $sProjDir & "\wav"
	Local $sMp3Dir    = $sProjDir & "\mp3"
	Local $sTempDir   = $sProjDir & "\temp_fb2"
	Local $sProjIni   = $sProjDir & "\project.ini"

	DirCreate($sChunksDir)
	DirCreate($sTaggedDir)
	DirCreate($sWavDir)
	DirCreate($sMp3Dir)

	If Not $bDoSplit Then
		If FileExists($sProjIni) Then
			$g_sActiveProjDir = $sProjDir
			_SetSplitControlsLocked(True)
			_SaveSettings()
		EndIf
		_Log("Нарезка пропущена (галочка снята). Папка проекта: " & $sProjDir)
		Return $sProjDir
	EndIf

	Local $iExistingChunks = _CountFiles($sChunksDir, "*.txt")
	If $iExistingChunks > 0 Then
		Local $iSplitAns = MsgBox(35, "Нарезка книги", _
				"В папке проекта уже есть нарезка (" & $iExistingChunks & " кусков)." & @CRLF & @CRLF & _
				"Да - перенарезать книгу заново (текущие файлы в chunks\ будут заменены)" & @CRLF & _
				"Нет - оставить текущую нарезку и продолжить работу с ней" & @CRLF & _
				"Отмена - прервать операцию", 0, $hGUI)
		If $iSplitAns = 2 Then ; Cancel
			_Log("Операция отменена пользователем (нарезка уже существует).")
			Return SetError(2, 0, "")
		ElseIf $iSplitAns = 7 Then ; No -> keep existing chunks
			If FileExists($sProjIni) Then
				$g_sActiveProjDir = $sProjDir
				_SetSplitControlsLocked(True)
				_SaveSettings()
			EndIf
			_Log("Использована существующая нарезка (" & $iExistingChunks & " кусков): " & $sProjDir)
			Return $sProjDir
		EndIf
		_Log("Подтверждена перенарезка книги (старые файлы в chunks\ будут заменены)...")
	EndIf

	$g_sActiveProjDir = ""
	Local $sSourceFile = $sBookPath
	Local $bIsFb2 = False

	If StringRegExp($sBookPath, "(?i)\.zip$") Then
		_Log("Распаковка архива через 7za.exe...")
		$sSourceFile = _ExtractFb2FromZip($sBookPath, $sTempDir)
		If $sSourceFile = "" Then Return ""
		$bIsFb2 = True
	ElseIf StringRegExp($sBookPath, "(?i)\.fb2$") Then
		$bIsFb2 = True
	EndIf

	Local $sRawText = _ReadTextAutoEncoding($sSourceFile)
	If $sRawText = "" Then
		_Log("ОШИБКА: не удалось прочитать текст из " & $sSourceFile)
		Return ""
	EndIf

	FileDelete($sChunksDir & "\*.txt")

	Local $sOrigTitle = $sBaseName
	Local $iTotalChunks = 0
	Local $iTotalChapters = 0

	If $bIsFb2 Then
		; 1. Собираем авторов, название и аннотацию из <title-info>
		Local $sAuthorsJoined = ""
		Local $aAuthorNorms[0]
		Local $sAnnotNorm = ""
		Local $aTitleInfo = StringRegExp($sRawText, "(?is)<title-info[^>]*>(.*?)</title-info>", 1)
		If IsArray($aTitleInfo) Then
			Local $sTI = $aTitleInfo[0]
			Local $aTitle = StringRegExp($sTI, "(?is)<book-title[^>]*>(.*?)</book-title>", 1)
			If IsArray($aTitle) Then $sOrigTitle = _StripTagsInline($aTitle[0], False)

			Local $aAnnot = StringRegExp($sTI, "(?is)<annotation[^>]*>(.*?)</annotation>", 1)
			If IsArray($aAnnot) Then $sAnnotNorm = _NormCmp(_StripTagsInline($aAnnot[0], False))

			Local $aAuthors = StringRegExp($sTI, "(?is)<author[^>]*>(.*?)</author>", 3)
			If IsArray($aAuthors) Then
				For $a = 0 To UBound($aAuthors) - 1
					Local $sFn = "", $sLn = "", $sNick = ""
					Local $mFn = StringRegExp($aAuthors[$a], "(?is)<first-name[^>]*>(.*?)</first-name>", 1)
					If IsArray($mFn) Then $sFn = _StripTagsInline($mFn[0], False)
					Local $mLn = StringRegExp($aAuthors[$a], "(?is)<last-name[^>]*>(.*?)</last-name>", 1)
					If IsArray($mLn) Then $sLn = _StripTagsInline($mLn[0], False)
					Local $mNk = StringRegExp($aAuthors[$a], "(?is)<nickname[^>]*>(.*?)</nickname>", 1)
					If IsArray($mNk) Then $sNick = _StripTagsInline($mNk[0], False)

					Local $sOne = StringStripWS($sFn & " " & $sLn, 3)
					If $sOne = "" Then $sOne = $sNick
					If $sOne <> "" Then
						If $sAuthorsJoined <> "" Then $sAuthorsJoined &= ", "
						$sAuthorsJoined &= $sOne
						_ArrayAdd($aAuthorNorms, _NormCmp($sOne))
						If $sFn <> "" And $sLn <> "" Then _ArrayAdd($aAuthorNorms, _NormCmp($sLn & " " & $sFn))
					EndIf
				Next
				If $sAuthorsJoined <> "" Then _ArrayAdd($aAuthorNorms, _NormCmp($sAuthorsJoined))
			EndIf
		EndIf

		; 2. Берём первый <body> (игнорируя <body name="notes"> в конце)
		Local $aBody = StringRegExp($sRawText, "(?is)<body(?:\s[^>]*)?>(.*?)</body>", 1)
		Local $sBody = IsArray($aBody) ? $aBody[0] : $sRawText

		; 3. Проверяем <epigraph> в <body> до первой <section> (посвящения к книге)
		Local $sBodyEpigraph = ""
		Local $iFirstSec = StringInStr($sBody, "<section")
		If $iFirstSec > 1 Then
			Local $sPreBody = StringLeft($sBody, $iFirstSec - 1)
			Local $aPreEpi = StringRegExp($sPreBody, "(?is)<epigraph[^>]*>(.*?)</epigraph>", 3)
			If IsArray($aPreEpi) Then
				For $e = 0 To UBound($aPreEpi) - 1
					Local $sFmtEpi = _FormatEpigraph($aPreEpi[$e])
					If $sFmtEpi <> "" Then
						If $sBodyEpigraph <> "" Then $sBodyEpigraph &= @CRLF
						$sBodyEpigraph &= $sFmtEpi
					EndIf
				Next
			EndIf
		EndIf

		; 4. Собираем гарантированное вступление книги
		Local $sBookIntro = ""
		If $sAuthorsJoined <> "" Then $sBookIntro &= _EnsureDot($sAuthorsJoined) & @CRLF & "[pause]" & @CRLF
		If $sOrigTitle <> ""     Then $sBookIntro &= _EnsureDot($sOrigTitle) & @CRLF & "[long pause]"
		If $sBodyEpigraph <> ""  Then $sBookIntro &= @CRLF & $sBodyEpigraph

		; 5. Извлекаем листовые секции с поддержкой вложенных <section> (Часть -> Глава)
		Local $aSections[0]
		_ExtractFb2Sections($sBody, $aSections, "", True)
		If UBound($aSections) = 0 Then
			_ArrayAdd($aSections, $sBody)
		EndIf

		For $i = 0 To UBound($aSections) - 1
			Local $sSecText = _CleanXmlText($aSections[$i])
			If StringLen($sSecText) < 20 Then ContinueLoop

			; Пропуск служебных секций с копирайтом (ЛитРес и т.п.)
			If StringLen($sSecText) < 350 And StringRegExp($sSecText, "(?i)(правообладател|использование материала|все права защищены|без разрешения автора|litres\.ru|литрес)") Then
				ContinueLoop
			EndIf

			$iTotalChapters += 1
			If $iTotalChapters = 1 Then
				$sSecText = _StripHeaderDuplicates($sSecText, $aAuthorNorms, $sOrigTitle, $sAnnotNorm)
				If $sBookIntro <> "" Then $sSecText = $sBookIntro & @CRLF & $sSecText
			EndIf

			Local $aChunks = _SplitTextBySentences($sSecText, $iMaxChunk)
			For $j = 0 To UBound($aChunks) - 1
				$iTotalChunks += 1
				Local $sChunkFile = $sChunksDir & "\" & StringFormat("%02d_%03d.txt", $iTotalChapters, $j + 1)
				_WriteUtf8NoBom($sChunkFile, $aChunks[$j])
			Next
		Next
	Else
		$iTotalChapters = 1
		Local $sCleanTxt = StringReplace($sRawText, ChrW(0x00A0), " ")
		$sCleanTxt = StringReplace($sCleanTxt, ChrW(0x2014), "-")
		$sCleanTxt = StringReplace($sCleanTxt, ChrW(0x2013), "-")
		$sCleanTxt = _ApplyPlainTextHeuristics($sCleanTxt)
		Local $aChunks = _SplitTextBySentences($sCleanTxt, $iMaxChunk)
		For $j = 0 To UBound($aChunks) - 1
			$iTotalChunks += 1
			Local $sChunkFile = $sChunksDir & "\" & StringFormat("01_%03d.txt", $j + 1)
			_WriteUtf8NoBom($sChunkFile, $aChunks[$j])
		Next
	EndIf

	IniWrite($sProjIni, "Project", "OriginalTitle", $sOrigTitle)
	IniWrite($sProjIni, "Project", "SafeName", $sSafeProj)
	IniWrite($sProjIni, "Project", "SourceFile", $sBookPath)
	IniWrite($sProjIni, "Project", "Chapters", $iTotalChapters)
	IniWrite($sProjIni, "Project", "TotalChunks", $iTotalChunks)
	IniWrite($sProjIni, "Project", "MaxChunkSize", $iMaxChunk)

	$g_sActiveProjDir = $sProjDir
	_SetSplitControlsLocked(True)
	_SaveSettings()

	_Log("Проект готов: " & $sOrigTitle & " (" & $sSafeProj & ")")
	_Log("Глав: " & $iTotalChapters & " | Кусков: " & $iTotalChunks & " -> " & $sChunksDir)
	Return $sProjDir
EndFunc

; Рекурсивный разбор вложенных <section> с переносом заголовка родительской части в первую главу
Func _ExtractFb2Sections($sXml, ByRef $aOut, $sPrefix, $bIsRoot = False)
	Local $aChildren[0]
	Local $iPos = 1
	Local $iDepth = 0
	Local $iOpenEnd = 0
	Local $iFirstChildStart = 0

	While 1
		Local $aM = StringRegExp($sXml, "(?i)(<(/?)section(?:\s[^>]*)?>)", 1, $iPos)
		Local $iErr = @error
		Local $iNextPos = @extended
		If $iErr Or Not IsArray($aM) Or $iNextPos <= $iPos Then ExitLoop

		Local $iTagStart = $iNextPos - StringLen($aM[0])

		If $aM[1] = "" Then
			If $iDepth = 0 Then
				$iOpenEnd = $iNextPos
				If $iFirstChildStart = 0 Then $iFirstChildStart = $iTagStart
			EndIf
			$iDepth += 1
		Else
			If $iDepth > 0 Then
				$iDepth -= 1
				If $iDepth = 0 Then
					_ArrayAdd($aChildren, StringMid($sXml, $iOpenEnd, $iTagStart - $iOpenEnd))
				EndIf
			EndIf
		EndIf

		$iPos = $iNextPos
	WEnd

	; Листовая секция (внутри нет других <section>)
	If UBound($aChildren) = 0 Then
		If StringLen(_StripTagsInline($sXml, False)) > 0 Then
			_ArrayAdd($aOut, $sPrefix & $sXml)
		EndIf
		Return
	EndIf

	; Контейнерная секция (переносим заголовок только для вложенных <section>, но не для <body>)
	Local $sCarry = $sPrefix
	If Not $bIsRoot Then
		Local $sHead = ($iFirstChildStart > 1) ? StringLeft($sXml, $iFirstChildStart - 1) : ""
		If StringRegExp($sHead, "(?i)<(title|epigraph|subtitle)\b") Then
			$sCarry &= $sHead
		EndIf
	EndIf

	For $i = 0 To UBound($aChildren) - 1
		Local $iCountBefore = UBound($aOut)
		_ExtractFb2Sections($aChildren[$i], $aOut, $sCarry, False)
		If UBound($aOut) > $iCountBefore Then $sCarry = ""
	Next
EndFunc

Func _CleanXmlText($sXml)
	Local $aMatch, $sInner, $sRep

	; 0. Нормализация неразрывных пробелов, тире и сырых переносов XML (pretty-print)
	$sXml = StringReplace($sXml, ChrW(0x00A0), " ")
	$sXml = StringReplace($sXml, "&nbsp;", " ")
	$sXml = StringReplace($sXml, ChrW(0x2014), "-")
	$sXml = StringReplace($sXml, ChrW(0x2013), "-")
	$sXml = StringReplace($sXml, "&mdash;", "-")
	$sXml = StringReplace($sXml, "&ndash;", "-")
	$sXml = StringRegExpReplace($sXml, "[\r\n\t]+", " ")

	; 1. Вырезаем ссылки на сноски (<a ... type="note">...</a> и цифровые/звездочные сноски)
	$sXml = StringRegExpReplace($sXml, '(?is)<a\b[^>]*type\s*=\s*["'']note["''][^>]*>.*?</a>', "")
	$sXml = StringRegExpReplace($sXml, "(?is)<a\b[^>]*>\s*(\[?\d+\]?|\*+)\s*</a>", "")

	; 2. Убираем пустые инлайн-теги (например <emphasis> </emphasis>)
	$sXml = StringRegExpReplace($sXml, "(?is)<(emphasis|strong|underline|style|code|sub|sup|strikethrough)(?:\s[^>]*)?>\s*</\1>", "")

	; 3. Пустые абзацы <p></p> и <empty-line/> -> [long pause]
	$sXml = StringRegExpReplace($sXml, "(?is)<p(?:\s[^>]*)?>\s*</p>", @CRLF & "[long pause]" & @CRLF)
	$sXml = StringRegExpReplace($sXml, "(?i)<empty-line\s*/?>", @CRLF & "[long pause]" & @CRLF)

	; 4. <title> -> маркер [[SEC_TITLE]] (для отлова дублей ниже) + точка + [long pause]
	While 1
		$aMatch = StringRegExp($sXml, "(?is)(<title[^>]*>(.*?)</title>)", 1)
		If Not IsArray($aMatch) Then ExitLoop
		$sInner = _StripTagsInline($aMatch[1], True)
		$sRep = ($sInner <> "") ? (@CRLF & "[[SEC_TITLE]]" & $sInner & @CRLF & "[long pause]" & @CRLF) : ""
		$sXml = StringReplace($sXml, $aMatch[0], $sRep, 1)
	WEnd

	; 5. <subtitle> -> точка + [pause]
	While 1
		$aMatch = StringRegExp($sXml, "(?is)(<subtitle[^>]*>(.*?)</subtitle>)", 1)
		If Not IsArray($aMatch) Then ExitLoop
		$sInner = _StripTagsInline($aMatch[1], True)
		$sRep = ($sInner <> "") ? (@CRLF & $sInner & @CRLF & "[pause]" & @CRLF) : ""
		$sXml = StringReplace($sXml, $aMatch[0], $sRep, 1)
	WEnd

	; 6. <epigraph> -> [thoughtful], <text-author> с [pause], в конце [long pause]
	While 1
		$aMatch = StringRegExp($sXml, "(?is)(<epigraph[^>]*>(.*?)</epigraph>)", 1)
		If Not IsArray($aMatch) Then ExitLoop
		$sRep = _FormatEpigraph($aMatch[1])
		If $sRep <> "" Then $sRep = @CRLF & $sRep & @CRLF
		$sXml = StringReplace($sXml, $aMatch[0], $sRep, 1)
	WEnd

	; 7. Открывающие и закрывающие <p>/<v>/<cite> дают перенос строки (защита от голого текста Самиздата)
	$sXml = StringRegExpReplace($sXml, "(?i)</?(p|v|cite)(?:\s[^>]*)?>", @CRLF)
	$sXml = StringRegExpReplace($sXml, "<[^>]+>", "")

	; 8. Сущности XML
	$sXml = StringReplace($sXml, "&quot;", '"')
	$sXml = StringReplace($sXml, "&laquo;", '"')
	$sXml = StringReplace($sXml, "&raquo;", '"')
	$sXml = StringReplace($sXml, "&amp;", "&")
	$sXml = StringReplace($sXml, "&lt;", "<")
	$sXml = StringReplace($sXml, "&gt;", ">")

	; 9. Чистка пробелов и эвристики для плоского текста
	$sXml = StringRegExpReplace($sXml, "[ \t]+", " ")
	$sXml = StringRegExpReplace($sXml, "(?m)^[ \t]+|[ \t]+$", "")
	$sXml = StringRegExpReplace($sXml, "(\r?\n){2,}", @CRLF)

	Return _ApplyPlainTextHeuristics($sXml)
EndFunc

Func _FormatEpigraph($sEpi)
	$sEpi = StringReplace($sEpi, ChrW(0x00A0), " ")
	$sEpi = StringReplace($sEpi, ChrW(0x2014), "-")
	$sEpi = StringReplace($sEpi, ChrW(0x2013), "-")
	$sEpi = StringRegExpReplace($sEpi, "[\r\n\t]+", " ")
	$sEpi = StringRegExpReplace($sEpi, "(?is)<text-author[^>]*>(.*?)</text-author>", @CRLF & "[pause] $1" & @CRLF)
	$sEpi = StringRegExpReplace($sEpi, "(?i)</?(p|v)(?:\s[^>]*)?>", @CRLF)
	$sEpi = StringRegExpReplace($sEpi, "<[^>]+>", "")
	$sEpi = StringRegExpReplace($sEpi, "[ \t]+", " ")
	$sEpi = StringRegExpReplace($sEpi, "(?m)^[ \t]+|[ \t]+$", "")
	$sEpi = StringRegExpReplace($sEpi, "(\r?\n){2,}", @CRLF)
	$sEpi = StringStripWS($sEpi, 3)
	If $sEpi = "" Then Return ""
	Return "[thoughtful] " & $sEpi & @CRLF & "[long pause]"
EndFunc

Func _StripTagsInline($sText, $bEnsureDot = False)
	$sText = StringReplace($sText, ChrW(0x00A0), " ")
	$sText = StringReplace($sText, "&nbsp;", " ")
	$sText = StringReplace($sText, ChrW(0x2014), "-")
	$sText = StringReplace($sText, ChrW(0x2013), "-")
	$sText = StringRegExpReplace($sText, "(?i)</(p|v)>", ". ")
	$sText = StringRegExpReplace($sText, "<[^>]+>", "")
	$sText = StringReplace($sText, "&quot;", '"')
	$sText = StringReplace($sText, "&laquo;", '"')
	$sText = StringReplace($sText, "&raquo;", '"')
	$sText = StringReplace($sText, "&amp;", "&")
	$sText = StringRegExpReplace($sText, "\s+", " ")
	$sText = StringRegExpReplace($sText, "([.!?…])\.", "$1")
	$sText = StringStripWS($sText, 3)
	If $bEnsureDot Then $sText = _EnsureDot($sText)
	Return $sText
EndFunc

Func _EnsureDot($sText)
	$sText = StringStripWS($sText, 3)
	If $sText <> "" And Not StringRegExp($sText, "[.!?…]$") Then $sText &= "."
	Return $sText
EndFunc

Func _NormCmp($sText)
	$sText = StringLower(StringStripWS($sText, 3))
	$sText = StringRegExpReplace($sText, "[^a-zа-яё0-9]+", " ")
	Return StringStripWS($sText, 3)
EndFunc

Func _StripHeaderDuplicates($sText, $aAuthorNorms, $sTitle, $sAnnotNorm = "")
	Local $sNormT = _NormCmp($sTitle)
	Local $aLines = StringSplit(StringReplace($sText, @CR, ""), @LF, 2)
	Local $iStart = 0
	Local $iChecked = 0

	For $i = 0 To UBound($aLines) - 1
		Local $sLine = StringStripWS($aLines[$i], 3)
		If $sLine = "" Or $sLine = "[long pause]" Or $sLine = "[pause]" Then
			If $iChecked > 0 Then $iStart = $i + 1
			ContinueLoop
		EndIf

		$iChecked += 1
		If $iChecked > 15 Then ExitLoop

		Local $bSkip = False
		Local $sNorm = _NormCmp($sLine)

		; 1. Дубль названия книги
		If $sNormT <> "" And $sNorm = $sNormT Then $bSkip = True

		; 2. Дубль имени автора (в любом порядке или соавторы целиком)
		If Not $bSkip And IsArray($aAuthorNorms) Then
			For $a = 0 To UBound($aAuthorNorms) - 1
				If $aAuthorNorms[$a] <> "" And $sNorm = $aAuthorNorms[$a] Then
					$bSkip = True
					ExitLoop
				EndIf
			Next
		EndIf

		; 3. Служебная шапка Самиздата (Origin, Создан, Глава: Жанр)
		If Not $bSkip And StringRegExp($sLine, "(?i)^(origin\s*:|создан\s*:|изменен\s*:|раздел\s*:|глава\s*:\s*[а-яёa-z]|https?://)") Then
			$bSkip = True
		EndIf

		; 4. Аннотация из <title-info> (целиком или отдельными абзацами)
		If Not $bSkip And $sAnnotNorm <> "" And StringLen($sNorm) >= 15 Then
			If $sNorm = $sAnnotNorm Or StringInStr($sAnnotNorm, $sNorm) > 0 Then
				$bSkip = True
			EndIf
		EndIf

		If $bSkip Then
			$iStart = $i + 1
		Else
			ExitLoop
		EndIf
	Next

	Local $sOut = ""
	For $i = $iStart To UBound($aLines) - 1
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $aLines[$i]
	Next
	Return StringStripWS($sOut, 3)
EndFunc

Func _ApplyPlainTextHeuristics($sText)
	Local $aLines = StringSplit(StringReplace($sText, @CR, ""), @LF, 2)
	Local $iCount = UBound($aLines)
	Local $sOut = ""
	Local $sLastTitleNorm = ""
	Local $iTitleWindow = 0

	For $i = 0 To $iCount - 1
		Local $sLine = StringStripWS($aLines[$i], 3)
		If $sLine = "" Then ContinueLoop

		; Обработка маркера заголовка секции [[SEC_TITLE]]
		If StringLeft($sLine, 13) = "[[SEC_TITLE]]" Then
			$sLine = StringTrimLeft($sLine, 13)
			$sLastTitleNorm = _NormCmp($sLine)
			$iTitleWindow = 2
			If $sOut <> "" Then $sOut &= @CRLF
			$sOut &= $sLine
			ContinueLoop
		EndIf

		; Проверка дубля заголовка главы в следующих 1-2 строках (например, Elib2Ebook)
		If $iTitleWindow > 0 And $sLastTitleNorm <> "" And $sLine <> "[long pause]" And $sLine <> "[pause]" Then
			Local $sCurNorm = _NormCmp($sLine)
			If $sCurNorm = $sLastTitleNorm Then
				$iTitleWindow = 0
				ContinueLoop
			EndIf
			; Проверка, не разбит ли дубль заголовка на две соседние строки
			If $i + 1 < $iCount Then
				Local $sNextLine = StringStripWS($aLines[$i + 1], 3)
				If $sNextLine <> "" And $sNextLine <> "[long pause]" And $sNextLine <> "[pause]" Then
					If _NormCmp($sLine & " " & $sNextLine) = $sLastTitleNorm Then
						$i += 1
						$iTitleWindow = 0
						ContinueLoop
					EndIf
				EndIf
			EndIf
			$iTitleWindow = 0
		EndIf

		; 1. Отбивки сцен (* * *, ***, ---, ___, ~ ~ ~, ===) -> [long pause]
		If StringRegExp($sLine, "^([\*\~=#·•]\s*){2,}$|^([\-_]\s*){3,}$") Then
			$sLine = "[long pause]"
		; 2. Заголовки глав в обычных <p> (до 60 симв., не диалог, не "Глава: Жанр")
		ElseIf StringLen($sLine) <= 60 And StringLeft($sLine, 1) <> "-" And Not StringRegExp($sLine, "(?i)^глава\s*:\s*[а-яёa-z]") Then
			If StringRegExp($sLine, "(?i)^(глава|часть|книга|пролог|эпилог|интерлюдия|вступление|послесловие|предисловие)(?:[\s.:-]|$)") Or _
					StringRegExp($sLine, "^([IVXLCDM]+|\d+)\.?$") Then
				$sLine = _EnsureDot($sLine) & @CRLF & "[long pause]"
			EndIf
		EndIf

		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $sLine
	Next

	; Схлопываем подряд идущие [long pause] и убираем висящие паузы в начале/конце секции
	$sOut = StringRegExpReplace($sOut, "(?i)(\[long pause\]\r?\n){2,}", "[long pause]" & @CRLF)
	$sOut = StringRegExpReplace($sOut, "(?i)^(\[(long )?pause\]\r?\n)+", "")
	$sOut = StringRegExpReplace($sOut, "(?i)(\r?\n\[(long )?pause\])+$", "")
	Return StringStripWS($sOut, 3)
EndFunc

Func _SplitTextBySentences($sText, $iMaxLen)
	Local $sNorm = StringReplace($sText, @CRLF, @LF)
	$sNorm = StringReplace($sNorm, @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)

	Local $aOut[0]
	Local $sCur = ""

	For $i = 0 To UBound($aLines) - 1
		Local $sLine = StringStripWS($aLines[$i], 3)
		If $sLine = "" Then ContinueLoop

		If StringLen($sLine) <= $iMaxLen Then
			If $sCur = "" Then
				$sCur = $sLine
			ElseIf StringLen($sCur) + 2 + StringLen($sLine) <= $iMaxLen Then
				$sCur &= @CRLF & $sLine
			Else
				_ArrayAdd($aOut, $sCur)
				$sCur = $sLine
			EndIf
		Else
			Local $aSents = StringRegExp($sLine, "(?s)[^.!?]+[.!?]+|[^.!?]+$", 3)
			If Not IsArray($aSents) Then
				Dim $aSents[1] = [$sLine]
			EndIf

			For $j = 0 To UBound($aSents) - 1
				Local $sSent = StringStripWS($aSents[$j], 3)
				If $sSent = "" Then ContinueLoop

				Local $sSep = ($j = 0) ? @CRLF : " "
				If $sCur = "" Then
					$sCur = $sSent
				ElseIf StringLen($sCur) + StringLen($sSep) + StringLen($sSent) <= $iMaxLen Then
					$sCur &= $sSep & $sSent
				Else
					_ArrayAdd($aOut, $sCur)
					$sCur = $sSent
				EndIf
			Next
		EndIf
	Next

	If $sCur <> "" Then _ArrayAdd($aOut, $sCur)
	Return $aOut
EndFunc

Func _ReadTextAutoEncoding($sFilePath)
	Local $hFile = FileOpen($sFilePath, 256)
	If $hFile = -1 Then Return ""
	Local $sText = FileRead($hFile)
	FileClose($hFile)

	; Убираем возможный UTF-8 BOM
	If StringLeft($sText, 1) = ChrW(0xFEFF) Then $sText = StringTrimLeft($sText, 1)

	If StringRegExp(StringLeft($sText, 250), "(?i)encoding=['""]windows-1251['""]") Then
		$hFile = FileOpen($sFilePath, 0)
		If $hFile <> -1 Then
			$sText = FileRead($hFile)
			FileClose($hFile)
		EndIf
	EndIf

	Return $sText
EndFunc

Func _WriteUtf8NoBom($sFilePath, $sText)
	Local $hFile = FileOpen($sFilePath, 2 + 256) ; перезапись, UTF-8 без BOM
	If $hFile = -1 Then Return False
	FileWrite($hFile, $sText)
	FileClose($hFile)
	Return True
EndFunc

Func _WriteUtf8Bom($sFilePath, $sText)
	Local $hFile = FileOpen($sFilePath, 2 + 128) ; перезапись, UTF-8 с BOM (для Excel/CSV)
	If $hFile = -1 Then Return False
	FileWrite($hFile, $sText)
	FileClose($hFile)
	Return True
EndFunc

; Извлекает последние $iCount непустых строк (для КОНТЕКСТ ДО) или первые $iCount (для КОНТЕКСТ ПОСЛЕ)
Func _GetEdgeLines($sText, $iCount, $bFromEnd = True)
	Local $sNorm = StringReplace($sText, @CRLF, @LF)
	$sNorm = StringReplace($sNorm, @CR, @LF)
	Local $aRaw = StringSplit($sNorm, @LF, 2)
	Local $aNonEmpty[0]
	For $i = 0 To UBound($aRaw) - 1
		Local $sL = StringStripWS($aRaw[$i], 3)
		If $sL <> "" Then _ArrayAdd($aNonEmpty, $sL, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
	Next
	Local $iTotal = UBound($aNonEmpty)
	If $iTotal = 0 Then Return ""

	Local $iStart = 0
	Local $iEnd = $iTotal - 1
	If $bFromEnd Then
		$iStart = ($iTotal > $iCount) ? ($iTotal - $iCount) : 0
	Else
		$iEnd = ($iTotal > $iCount) ? ($iCount - 1) : ($iTotal - 1)
	EndIf

	Local $sOut = ""
	For $i = $iStart To $iEnd
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $aNonEmpty[$i]
	Next
	Return $sOut
EndFunc

; =========================================================
; LLAMA.CPP: ЗАПУСК LLAMA-SERVER И ТЕГИРОВАНИЕ
; =========================================================

Func _LlamaStart($sModelPath)
	_LlamaStop(True)

	If Not _CheckVramBeforeLaunch("llama-server") Then Return False

	If FileExists($g_sLlamaLogFile) And FileGetSize($g_sLlamaLogFile) > $g_iLlamaLogMaxBytes Then
		FileDelete($g_sLlamaLogFile)
		_Log("Лог llama_server.log превысил 2 МБ и был очищен.")
	EndIf

	; Рабочая папка Bin\, чтобы подхватывались общие cublas64_13.dll / cublasLt64_13.dll / cudart64_13.dll
	Local $sCmd = '"' & $g_sLlamaExe & '" -m "' & $sModelPath & '" -fit on -fitt 1536 -c 8192 -np 1 --port ' & $g_iLlamaPort & ' --reasoning-budget 0'
	_Log("Запуск llama-server: " & $sCmd)
	GUICtrlSetData($idLblStatus, "Загрузка LLM-модели в llama-server...")

	Local $hLlamaLog = FileOpen($g_sLlamaLogFile, 1 + 256)
	If $hLlamaLog <> -1 Then
		FileWriteLine($hLlamaLog, "=== [" & @YEAR & "-" & @MON & "-" & @MDAY & " " & @HOUR & ":" & @MIN & ":" & @SEC & "] " & $sCmd & " ===")
		FileClose($hLlamaLog)
	EndIf

	Local $sRunCmd = @ComSpec & ' /c "' & $sCmd & ' >> "' & $g_sLlamaLogFile & '" 2>&1"'
	$g_iLlamaPid = Run($sRunCmd, $g_sBinDir, @SW_HIDE)
	If $g_iLlamaPid = 0 Then
		_Log("ОШИБКА: не удалось запустить llama-server.exe")
		Return False
	EndIf

	Local $hTimer = TimerInit()
	While TimerDiff($hTimer) < 90000
		Switch GUIGetMsg()
			Case $idBtnStop
				$g_bStopRequested = True
				_LlamaStop()
				Return False
			Case $GUI_EVENT_CLOSE
				$g_bStopRequested = True
				_LlamaStop()
				_SaveSettings()
				Exit
		EndSwitch

		If Not ProcessExists($g_iLlamaPid) Then
			_Log("ОШИБКА: процесс llama-server.exe завершился во время загрузки модели. Подробности: " & $g_sLlamaLogFile)
			$g_iLlamaPid = 0
			Return False
		EndIf

		If _LlamaCheckHealth() Then
			_Log("llama-server готов к работе (порт " & $g_iLlamaPort & ", лог: llama_server.log).")
			Return True
		EndIf

		Sleep(300)
	WEnd

	_Log("ОШИБКА: таймаут ожидания запуска llama-server.exe. Подробности: " & $g_sLlamaLogFile)
	_LlamaStop()
	Return False
EndFunc

Func _LlamaStop($bWaitRelease = False)
	Local $bWasRunning = False
	If $g_iLlamaPid > 0 Then
		If ProcessExists($g_iLlamaPid) Then
			$bWasRunning = True
			RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iLlamaPid, "", @SW_HIDE)
			If ProcessExists($g_iLlamaPid) Then ProcessClose($g_iLlamaPid)
			_Log("llama-server остановлен, VRAM освобождена.")
		EndIf
		$g_iLlamaPid = 0
	EndIf
	If $bWasRunning And $bWaitRelease Then
		Sleep(800)
	EndIf
	Return $bWasRunning
EndFunc

Func _LlamaCheckHealth()
	Local $oHttp = ObjCreate("WinHttp.WinHttpRequest.5.1")
	If Not IsObj($oHttp) Then Return False
	Local $oErr = ObjEvent("AutoIt.Error", "_DummyComErr")
	$oHttp.SetTimeouts(800, 800, 800, 800)
	$oHttp.Open("GET", $g_sLlamaUrl & "/health", False)
	$oHttp.Send()
	If @error = 0 And $oHttp.Status = 200 And StringInStr($oHttp.ResponseText, "ok") Then
		#forceref $oErr
		Return True
	EndIf
	Return False
EndFunc

Func _RunCharMapOnlyPipeline()
	$g_bStopRequested = False
	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Подготовка проекта для карты персонажей...")

	If Not FileExists($g_sLlamaExe) Then
		_FinishPipeline("ОШИБКА: не найден " & $g_sLlamaExe)
		Return
	EndIf

	Local $sModelPath = StringStripWS(GUICtrlRead($idInLlmModel), 3)
	If $sModelPath = "" Or Not FileExists($sModelPath) Then
		_FinishPipeline("ОШИБКА: не выбрана или не найдена LLM-модель (.gguf).")
		Return
	EndIf

	Local $sProjDir = _PrepareAndSplitBook()
	If @error = 2 Then
		_FinishPipeline("Операция отменена.")
		Return
	ElseIf $sProjDir = "" Then
		_FinishPipeline("Ошибка подготовки проекта.")
		Return
	EndIf

	Local $sChunksDir = $sProjDir & "\chunks"
	Local $aChunks = _FileListToArray($sChunksDir, "*.txt", $FLTA_FILES)
	If @error Or $aChunks[0] = 0 Then
		_FinishPipeline("ОШИБКА: нет кусков в " & $sChunksDir)
		Return
	EndIf
	_ArraySort($aChunks, 0, 1)

	Local $sCharMapFile = $sProjDir & "\characters.txt"
	Local $sTempMapDir  = $sProjDir & "\temp_charmap"

	If FileExists($sCharMapFile) And FileGetSize($sCharMapFile) > 20 Then
		Local $iAns = MsgBox(35, "Карта персонажей", _
				"Карта персонажей (characters.txt) уже существует." & @CRLF & @CRLF & _
				"Да - пересоздать с нуля (старая карта будет удалена)" & @CRLF & _
				"Нет - просто открыть текущий файл для просмотра" & @CRLF & _
				"Отмена - ничего не делать", 0, $hGUI)
		If $iAns = 2 Then ; Cancel
			_FinishPipeline("Операция отменена.")
			Return
		ElseIf $iAns = 7 Then ; No -> open existing
			ShellExecute($sCharMapFile)
			_FinishPipeline("Открыта существующая карта персонажей: " & $sCharMapFile)
			Return
		ElseIf $iAns = 6 Then ; Yes -> recreate from scratch
			FileDelete($sCharMapFile)
			If FileExists($sTempMapDir) Then DirRemove($sTempMapDir, 1)
			_Log("Старая карта персонажей удалена. Запуск пересоздания...")
		EndIf
	EndIf

	_BuildCharMapWorkflow($sProjDir, $aChunks, $sModelPath, False)
EndFunc

Func _BuildCharMapWorkflow($sProjDir, $aChunks, $sModelPath, $bFromTagBtn = False)
	Local $sChunksDir   = $sProjDir & "\chunks"
	Local $sCharMapFile = $sProjDir & "\characters.txt"
	Local $sTempMapDir  = $sProjDir & "\temp_charmap"

	_EnsureCharMapPrompt(True)
	Local $sCharSysPrompt = StringStripWS(_ReadTextAutoEncoding($g_sCharMapPromptFile), 3)
	If $sCharSysPrompt = "" Then
		_FinishPipeline("ОШИБКА: не удалось прочитать character-map.txt.")
		Return False
	EndIf

	; Автоопределение повествования от 1-го лица по ремаркам «я»
	Local $iFpHits = 0
	Local $bIsFirstPerson = _DetectFirstPersonBook($sChunksDir, $aChunks, $iFpHits)
	If $bIsFirstPerson Then
		_Log("Автоопределение повествования: от 1-го лица (найдено ремарок «я»: " & $iFpHits & ").")
		$sCharSysPrompt &= @CRLF & @CRLF & "ВАЖНО ДЛЯ ЭТОЙ КНИГИ: повествование идет от ПЕРВОГО ЛИЦА. Обязательно добавь рассказчика с пометкой (я) в скобках и НЕ пиши в его тегах слова male или female."
	Else
		_Log("Автоопределение повествования: от 3-го лица (ремарок «я»: " & $iFpHits & ").")
		$sCharSysPrompt &= @CRLF & @CRLF & "ВАЖНО ДЛЯ ЭТОЙ КНИГИ: повествование идет от ТРЕТЬЕГО ЛИЦА (без рассказчика «я»). Всем мужским персонажам ставь male voice, всем женским - female voice."
	EndIf

	If Not _LlamaStart($sModelPath) Then
		_FinishPipeline("Ошибка запуска llama-server.")
		Return False
	EndIf

	_PreventSleep(True)
	_Log("Запрет сна системы включен (экран может гаснуть).")

	Local $iTotal = $aChunks[0]
	Local $iBatchSize = 8
	Local $iTotalBatches = Ceiling($iTotal / $iBatchSize)
	Local $sTempMapFile   = $sTempMapDir & "\characters.tmp"
	Local $sTempStateFile = $sTempMapDir & "\state.txt"
	DirCreate($sTempMapDir)

	Local $sCurMap = ""
	Local $iLastDoneBatch = 0
	If FileExists($sTempMapFile) Then
		$sCurMap = StringStripWS(_ReadTextAutoEncoding($sTempMapFile), 3)
	EndIf
	If FileExists($sTempStateFile) Then
		$iLastDoneBatch = Int(Number(StringStripWS(_ReadTextAutoEncoding($sTempStateFile), 3)))
	EndIf

	If $iLastDoneBatch > 0 Then
		_Log("Карта персонажей: продолжение с блока " & ($iLastDoneBatch + 1) & " из " & $iTotalBatches & " (черновик из temp_charmap\)...")
	Else
		_Log("Карта персонажей: старт (блоков: " & $iTotalBatches & " по " & $iBatchSize & " кусков, режим ADD / UPD)...")
	EndIf
	GUICtrlSetData($idProgress, Round(($iLastDoneBatch / $iTotalBatches) * 100))
	Local $hMapTimer = TimerInit()
	Local $iMapTotalRun = $iTotalBatches - $iLastDoneBatch
	Local $iMapDoneRun = 0
	_UpdateProgressTimer($hMapTimer, 0, $iMapTotalRun)

	For $iStart = 1 To $iTotal Step $iBatchSize
		If $g_bStopRequested Then ExitLoop

		Local $iEnd = $iStart + $iBatchSize - 1
		If $iEnd > $iTotal Then $iEnd = $iTotal
		Local $iBatchNum = Int(($iStart - 1) / $iBatchSize) + 1

		If $iBatchNum <= $iLastDoneBatch Then ContinueLoop

		Local $sBatchText = ""
		For $k = $iStart To $iEnd
			If $sBatchText <> "" Then $sBatchText &= @CRLF
			$sBatchText &= _ReadTextAutoEncoding($sChunksDir & "\" & $aChunks[$k])
		Next

		Local $sKnownList = _FormatNumberedCharMap($sCurMap)
		Local $sUserMsg = "ТЕКУЩАЯ КАРТА ПЕРСОНАЖЕЙ (не переписывай весь список, используй только ADD: или UPD N:):" & @CRLF & $sKnownList & @CRLF & @CRLF & "НОВЫЙ ФРАГМЕНТ ТЕКСТА:" & @CRLF & $sBatchText
		GUICtrlSetData($idLblStatus, "Карта персонажей: блок " & $iBatchNum & " / " & $iTotalBatches & " (" & $aChunks[$iStart] & " - " & $aChunks[$iEnd] & ")")
		_Log("Карта персонажей: блок " & $iBatchNum & "/" & $iTotalBatches & " (" & $aChunks[$iStart] & " - " & $aChunks[$iEnd] & ")...")

		Local $sRespMap = _LlamaChatRequest($sCharSysPrompt, $sUserMsg, 0.2, 1024)
		If $g_bStopRequested Then ExitLoop

		If $sRespMap <> "" Then
			Local $iAdded = 0, $iUpdated = 0
			$sCurMap = _ApplyCharMapPatches($sCurMap, $sRespMap, $iAdded, $iUpdated)
			If $iAdded > 0 Or $iUpdated > 0 Then
				_WriteUtf8NoBom($sTempMapFile, $sCurMap)
				_Log("  + добавлено: " & $iAdded & ", обновлено: " & $iUpdated)
			EndIf
			_WriteUtf8NoBom($sTempStateFile, String($iBatchNum))
		Else
			_Log("ВНИМАНИЕ: пустой ответ llama-server на блоке карты " & $iBatchNum & ".")
		EndIf

		$iMapDoneRun += 1
		GUICtrlSetData($idProgress, Round(($iBatchNum / $iTotalBatches) * 100))
		_UpdateProgressTimer($hMapTimer, $iMapDoneRun, $iMapTotalRun)
	Next

	If $g_bStopRequested Then
		_LlamaStop()
		_FinishPipeline("Создание карты персонажей остановлено (прогресс сохранен в temp_charmap\).")
		Return False
	EndIf

	Local $sCharMap = ""
	If $sCurMap <> "" Then
		GUICtrlSetData($idLblStatus, "Карта персонажей: очистка, фильтрация по частоте и сортировка...")
		$sCharMap = _FilterCharMapByFrequency($sCurMap, $sChunksDir, 2, $bIsFirstPerson)
		If $sCharMap <> "" Then $sCharMap = _SortCharMapLines($sCharMap)
	EndIf

	_LlamaStop()

	If $sCharMap <> "" Then
		_WriteUtf8NoBom($sCharMapFile, $sCharMap)
		DirRemove($sTempMapDir, 1)
		GUICtrlSetData($idProgress, 100)
		If $bFromTagBtn Then
			_FinishPipeline("Карта персонажей готова. Проверьте characters.txt и снова нажмите «ТЕГИРОВАТЬ».")
		Else
			_FinishPipeline("Карта персонажей готова: " & $sCharMapFile)
		EndIf
		ShellExecute($sCharMapFile)
		Return True
	Else
		DirRemove($sTempMapDir, 1)
		_FinishPipeline("ВНИМАНИЕ: карта персонажей получилась пустой.")
		Return False
	EndIf
EndFunc

Func _RunTaggingPipeline()
	$g_bStopRequested = False
	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Подготовка текста к тегированию...")

	If Not FileExists($g_sLlamaExe) Then
		_FinishPipeline("ОШИБКА: не найден " & $g_sLlamaExe)
		Return
	EndIf

	Local $sModelPath = StringStripWS(GUICtrlRead($idInLlmModel), 3)
	If $sModelPath = "" Or Not FileExists($sModelPath) Then
		_FinishPipeline("ОШИБКА: не выбрана или не найдена LLM-модель (.gguf).")
		Return
	EndIf

	Local $sProjDir = _PrepareAndSplitBook()
	If @error = 2 Then
		_FinishPipeline("Операция отменена.")
		Return
	ElseIf $sProjDir = "" Then
		_FinishPipeline("Ошибка подготовки проекта.")
		Return
	EndIf

	Local $sChunksDir = $sProjDir & "\chunks"
	Local $sTaggedDir = $sProjDir & "\tagged"
	Local $aChunks = _FileListToArray($sChunksDir, "*.txt", $FLTA_FILES)
	If @error Or $aChunks[0] = 0 Then
		_FinishPipeline("ОШИБКА: нет кусков в " & $sChunksDir)
		Return
	EndIf
	_ArraySort($aChunks, 0, 1)

	; === Проверка карты персонажей ДО запуска llama-server ===
	Local $sCharMapFile = $sProjDir & "\characters.txt"
	Local $sTempMapDir  = $sProjDir & "\temp_charmap"
	Local $sCharMap     = ""

	If FileExists($sCharMapFile) And FileGetSize($sCharMapFile) > 20 Then
		$sCharMap = StringStripWS(_ReadTextAutoEncoding($sCharMapFile), 3)
		_Log("Используется готовая карта персонажей: " & $sCharMapFile)
	Else
		Local $sDraftState = $sTempMapDir & "\state.txt"
		Local $iDraftBatch = 0
		If FileExists($sDraftState) Then
			$iDraftBatch = Int(Number(StringStripWS(_ReadTextAutoEncoding($sDraftState), 3)))
		EndIf

		Local $iAns = 0
		If $iDraftBatch > 0 Then
			$iAns = MsgBox(35, "Карта персонажей", _
					"Карта персонажей (characters.txt) еще не завершена, но найден черновик (готово блоков: " & $iDraftBatch & ")." & @CRLF & @CRLF & _
					"Продолжить создание карты перед тегированием?" & @CRLF & @CRLF & _
					"Да - продолжить создание карты, остановить и открыть для проверки" & @CRLF & _
					"Нет - пропустить карту и начать тегирование без нее" & @CRLF & _
					"Отмена - ничего не запускать", 0, $hGUI)
		Else
			$iAns = MsgBox(35, "Карта персонажей", _
					"Карта персонажей (characters.txt) еще не создана." & @CRLF & @CRLF & _
					"Хотите сначала создать список персонажей? Обычно это занимает несколько минут." & @CRLF & @CRLF & _
					"Да - создать карту, остановиться и открыть файл для проверки" & @CRLF & _
					"Нет - начать тегирование без карты персонажей" & @CRLF & _
					"Отмена - ничего не запускать", 0, $hGUI)
		EndIf

		If $iAns = 2 Then ; Cancel
			_FinishPipeline("Тегирование отменено.")
			Return
		ElseIf $iAns = 6 Then ; Yes -> create map, stop, free VRAM, open characters.txt
			_BuildCharMapWorkflow($sProjDir, $aChunks, $sModelPath, True)
			Return
		Else
			_Log("Создание карты персонажей пропущено. Запуск тегирования без карты.")
		EndIf
	EndIf

	Local $sSysPrompt = "Ты редактор текста для аудиокниги. Расставь необходимые теги эмоций и пауз, не меняя смысл и не удаляя слова. Верни только готовый текст."
	Local $sPromptFile = $g_sPromptsDir & "\" & GUICtrlRead($idCmbPrompt)
	If FileExists($sPromptFile) Then
		Local $sP = StringStripWS(_ReadTextAutoEncoding($sPromptFile), 3)
		If $sP <> "" Then $sSysPrompt = $sP
	EndIf

	If $sCharMap <> "" Then
		$sSysPrompt &= @CRLF & @CRLF & "КАРТА ПЕРСОНАЖЕЙ КНИГИ (используй эти базовые голоса для реплик соответствующих героев):" & @CRLF & $sCharMap
	EndIf

	If Not _LlamaStart($sModelPath) Then
		_FinishPipeline("Ошибка запуска llama-server.")
		Return
	EndIf

	_PreventSleep(True)
	_Log("Запрет сна системы включен (экран может гаснуть).")

	; === Тегирование кусков со скользящим контекстом (3 строки ДО / ТЕКУЩИЙ / 3 строки ПОСЛЕ) ===
	Local $iTotal = $aChunks[0]
	GUICtrlSetData($idProgress, 0)
	Local $bSkipDone = (BitAND(GUICtrlRead($idChkSkip), $GUI_CHECKED) = $GUI_CHECKED)
	Local $iDone = 0

	; Подсчет оставшихся кусков для корректного ETA
	Local $iToTagRun = 0
	For $c = 1 To $iTotal
		Local $sChkOut = $sTaggedDir & "\" & $aChunks[$c]
		If Not ($bSkipDone And FileExists($sChkOut) And FileGetSize($sChkOut) > 50) Then $iToTagRun += 1
	Next
	Local $hTagTimer = TimerInit()
	Local $iTaggedRun = 0
	_UpdateProgressTimer($hTagTimer, 0, $iToTagRun)

	For $i = 1 To $iTotal
		If $g_bStopRequested Then ExitLoop

		Local $sOutFile = $sTaggedDir & "\" & $aChunks[$i]
		If $bSkipDone And FileExists($sOutFile) And FileGetSize($sOutFile) > 50 Then
			$iDone += 1
			GUICtrlSetData($idProgress, Round(($i / $iTotal) * 100))
			ContinueLoop
		EndIf

		Local $sChunkText = StringStripWS(_ReadTextAutoEncoding($sChunksDir & "\" & $aChunks[$i]), 3)
		Local $sPrevCtx = ""
		Local $sNextCtx = ""
		If $i > 1 Then
			$sPrevCtx = _GetEdgeLines(_ReadTextAutoEncoding($sChunksDir & "\" & $aChunks[$i - 1]), 3, True)
		EndIf
		If $i < $iTotal Then
			$sNextCtx = _GetEdgeLines(_ReadTextAutoEncoding($sChunksDir & "\" & $aChunks[$i + 1]), 3, False)
		EndIf

		Local $sUserPayload = ""
		If $sPrevCtx <> "" Then
			$sUserPayload &= "КОНТЕКСТ ДО (только для понимания сцены, НЕ включай в ответ):" & @CRLF & $sPrevCtx & @CRLF & @CRLF
		EndIf
		$sUserPayload &= "ТЕКУЩИЙ ТЕКСТ (разметь и верни ТОЛЬКО его):" & @CRLF & $sChunkText
		If $sNextCtx <> "" Then
			$sUserPayload &= @CRLF & @CRLF & "КОНТЕКСТ ПОСЛЕ (только для понимания сцены, НЕ включай в ответ):" & @CRLF & $sNextCtx
		EndIf

		GUICtrlSetData($idLblStatus, "Тегирование " & $i & " / " & $iTotal & ": " & $aChunks[$i])
		_UpdateProgressTimer($hTagTimer, $iTaggedRun, $iToTagRun)
		_Log("Тегирование: " & $aChunks[$i] & " (" & StringLen($sChunkText) & " симв.)...")

		Local $sTagged = _LlamaChatRequest($sSysPrompt, $sUserPayload)
		If $g_bStopRequested Then ExitLoop

		; Страховка от захвата соседних блоков: если ответ слишком длинный, переспрашиваем без контекста
		If $sTagged <> "" Then
			Local $sTaggedNoTags = StringRegExpReplace($sTagged, "~?\[[^\]]*\]|<[^>]*>", "")
			If StringLen($sTaggedNoTags) > (StringLen($sChunkText) * 1.55 + 180) Then
				_Log("ВНИМАНИЕ: ответ на " & $aChunks[$i] & " слишком длинный (возможно, захвачен соседний контекст) - повтор без соседей...")
				$sTagged = _LlamaChatRequest($sSysPrompt, $sChunkText)
				If $g_bStopRequested Then ExitLoop
			EndIf
		EndIf

		If $sTagged <> "" Then
			; Убираем возможные случайные заголовки блоков из ответа
			$sTagged = StringRegExpReplace($sTagged, "(?im)^\s*(КОНТЕКСТ ДО|ТЕКУЩИЙ ТЕКСТ|КОНТЕКСТ ПОСЛЕ)[^\r\n]*\r?\n?", "")

			; Автопочинка и строгая валидация тегов (баланс скобок, отсутствие кириллицы внутри [...])
			Local $iFixedBrackets = 0
			$sTagged = _RepairLlmTags($sTagged, $iFixedBrackets)
			If $iFixedBrackets > 0 Then
				_Log("АВТОПОЧИНКА (теги) " & $aChunks[$i] & ": закрыта пропущенная скобка ] перед текстом (исправлено: " & $iFixedBrackets & ").")
			EndIf

			Local $sTagErr = ""
			Local $bTagsOk = _ValidateLlmTags($sTagged, $sTagErr)

			; Сверка слов с оригиналом (отлов мутаций вроде «Некоятое»)
			Local $sMissingWords = ""
			Local $iMissingCnt = _CheckLlmWordFidelity($sChunkText, $sTagged, $sMissingWords)

			; Если битые теги или искажены слова - делаем 1 повторный запрос и выбираем лучший вариант
			If Not $bTagsOk Or $iMissingCnt > 0 Then
				Local $sRetryReason = (Not $bTagsOk) ? ("битые теги: " & $sTagErr) : ("искажены/пропущены слова (" & $iMissingCnt & "): " & $sMissingWords)
				_Log("ВНИМАНИЕ (" & $aChunks[$i] & "): " & $sRetryReason & " - повторный запрос к LLM...")
				Local $sRetry = _LlamaChatRequest($sSysPrompt, $sUserPayload)
				If $g_bStopRequested Then ExitLoop
				If $sRetry <> "" Then
					$sRetry = StringRegExpReplace($sRetry, "(?im)^\s*(КОНТЕКСТ ДО|ТЕКУЩИЙ ТЕКСТ|КОНТЕКСТ ПОСЛЕ)[^\r\n]*\r?\n?", "")
					Local $iFixedR = 0
					$sRetry = _RepairLlmTags($sRetry, $iFixedR)
					Local $sTagErrR = ""
					Local $bTagsOkR = _ValidateLlmTags($sRetry, $sTagErrR)
					Local $sMissingR = ""
					Local $iMissingR = _CheckLlmWordFidelity($sChunkText, $sRetry, $sMissingR)

					; Берем повтор, если он валиднее по тегам или имеет меньше искаженных слов
					If ($bTagsOkR And Not $bTagsOk) Or ($bTagsOkR = $bTagsOk And $iMissingR < $iMissingCnt) Then
						$sTagged = $sRetry
						$bTagsOk = $bTagsOkR
						$sTagErr = $sTagErrR
						$iMissingCnt = $iMissingR
						$sMissingWords = $sMissingR
						_Log("ПОВТОР УСПЕШЕН (" & $aChunks[$i] & "): теги " & ($bTagsOk ? "OK" : $sTagErr) & ", расхождений слов: " & $iMissingCnt)
					EndIf
				EndIf
			EndIf

			; Если даже после повтора остались битые скобки - срезаем аварийные незакрытые хвосты, чтобы Drama 3 не читала тег вслух
			If Not $bTagsOk Then
				_Log("ПРЕДУПРЕЖДЕНИЕ (теги) " & $aChunks[$i] & ": после повтора осталась ошибка (" & $sTagErr & ") - аварийная чистка битых скобок.")
				$sTagged = _StripBrokenTagsFallback($sTagged)
			EndIf
			If $iMissingCnt > 0 Then
				_Log("ПРЕДУПРЕЖДЕНИЕ (сверка слов) " & $aChunks[$i] & ": изменены/пропущены слова (" & $iMissingCnt & "): " & $sMissingWords)
			EndIf

			; Защита от случайного перескока голоса внутри одной реплики (на упоминании чужого имени)
			$sTagged = _SanitizeVoiceSwitchesInLine($sTagged)
			$sTagged = StringStripWS($sTagged, 3)
			_WriteUtf8NoBom($sOutFile, $sTagged)
			$iDone += 1
		Else
			_Log("ОШИБКА: пустой ответ llama-server на куске " & $aChunks[$i])
		EndIf

		$iTaggedRun += 1
		GUICtrlSetData($idProgress, Round(($i / $iTotal) * 100))
		_UpdateProgressTimer($hTagTimer, $iTaggedRun, $iToTagRun)
	Next

	_LlamaStop()

	If $g_bStopRequested Then
		_FinishPipeline("Тегирование остановлено. Готово: " & $iDone & " из " & $iTotal)
	Else
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("Тегирование завершено: " & $iDone & " из " & $iTotal & " -> " & $sTaggedDir)
	EndIf
EndFunc

Func _FormatNumberedCharMap($sCurMap)
	$sCurMap = StringStripWS($sCurMap, 3)
	If $sCurMap = "" Then Return "(пока пусто)"

	Local $sNorm = StringReplace($sCurMap, @CRLF, @LF)
	$sNorm = StringReplace($sNorm, @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)
	Local $sOut = ""
	Local $iIdx = 0

	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Then ContinueLoop
		$iIdx += 1
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $iIdx & ". " & $sL
	Next
	Return ($sOut <> "") ? $sOut : "(пока пусто)"
EndFunc

Func _DetectFirstPersonBook($sChunksDir, $aChunks, ByRef $iHitsOut)
	$iHitsOut = 0
	Local $iTotal = $aChunks[0]
	If $iTotal <= 0 Then Return False

	Local $iScanLimit = ($iTotal > 30) ? 30 : $iTotal
	Local $sSample = ""
	For $i = 1 To $iScanLimit
		$sSample &= @LF & _ReadTextAutoEncoding($sChunksDir & "\" & $aChunks[$i])
	Next

	; Ремарки прямой речи от 1-го лица («сказал я», «ответила я», «я понял»)
	Local $aM1 = StringRegExp($sSample, "(?i)(?:сказал|ответил|спросил|подумал|вздохнул|усмехнулся|пробормотал|буркнул|кивнул|хмыкнул|крикнул|шепнул|добавил|уточнил|заметил|переспросил|выдохнул|улыбнулся|сказала|ответила|спросила|подумала|вздохнула|усмехнулась|пробормотала|кивнула|хмыкнула|крикнула|шепнула|добавила|улыбнулась)\s+я\b", 3)
	If IsArray($aM1) Then $iHitsOut += UBound($aM1)

	Local $aM2 = StringRegExp($sSample, "(?i)(?:^|[\s\.\!\?,\-—«\x22])я\s+(?:понял|увидел|посмотрел|пошёл|пошел|встал|сел|вышел|вошёл|вошел|решил|знал|думал|чувствовал|ощутил|поняла|увидела|посмотрела|пошла|встала|села|вышла|вошла|решила|знала|думала|чувствовала)\b", 3)
	If IsArray($aM2) Then $iHitsOut += UBound($aM2)

	Local $iThreshold = ($iTotal <= 5) ? 3 : 5
	Return ($iHitsOut >= $iThreshold)
EndFunc

Func _ExtractCharCoreName($sEntry)
	Local $iBar = StringInStr($sEntry, "|")
	Local $sLeft = ($iBar > 1) ? StringLeft($sEntry, $iBar - 1) : $sEntry
	$sLeft = StringRegExpReplace($sLeft, "\([^\)]*\)", "")
	$sLeft = StringRegExpReplace($sLeft, "\s+", " ")
	Return StringLower(StringStripWS($sLeft, 3))
EndFunc

Func _IsNarratorCharLeft($sLeft)
	Return StringRegExp($sLeft, "(?i)\((?:[^\)]*,\s*)?я(?:\s*,[^\)]*)?\)")
EndFunc

Func _ValidateCharMapEntry($sEntry)
	$sEntry = StringStripWS($sEntry, 3)
	If $sEntry = "" Then Return ""
	$sEntry = StringRegExpReplace($sEntry, "^(?:[\-\*•]\s+|\d+[\.\)]\s+)", "")
	$sEntry = StringStripWS($sEntry, 3)
	If StringRegExp($sEntry, "(?i)^(нет|none|пусто|\(пусто\)|\(пока пусто\))\.?$") Then Return ""

	Local $iBar = StringInStr($sEntry, "|")
	If $iBar < 2 Then Return ""

	Local $sLeft  = StringStripWS(StringLeft($sEntry, $iBar - 1), 3)
	Local $sRight = StringStripWS(StringMid($sEntry, $iBar + 1), 3)
	If $sLeft = "" Or StringLen($sRight) < 5 Then Return ""

	; Отсеиваем явно безымянных персонажей (когда слева только нарицательная роль без имени)
	Local $sLeftCore = StringLower(StringStripWS(StringRegExpReplace($sLeft, "\([^\)]*\)", ""), 3))
	If StringRegExp($sLeftCore, "^(?:(?:молодой|молодая|старый|старая|пожилой|пожилая|незнакомый|незнакомая|высокий|высокая|неизвестный|неизвестная|какой-то|какая-то|первый|второй|третий|главный|дежурный)\s+)*(?:охранник|охранница|девушка|парень|мужчина|женщина|старик|старуха|мальчик|девочка|ребенок|ребёнок|прохожий|прохожая|официант|официантка|продавец|продавщица|водитель|таксист|незнакомец|незнакомка|солдат|боец|полицейский|полицейская|врач|доктор|медсестра|бармен|хозяин|хозяйка|сосед|соседка|курьер|секретарь|секретарша|голос|толпа|автор|рассказчик|диктор|ученик|ученица|студент|студентка|учитель|учительница|стражник|слуга|служанка|посетитель|клиент|пассажир)(?:\s*#?\d+)?$") Then
		Return ""
	EndIf

	; Убираем возможную устаревшую тильду ~ в начале тегов
	$sRight = StringRegExpReplace($sRight, "^~+\s*", "")

	; Режем хвостовые рассуждения, примечания в скобках и стрелки после тегов голоса
	$sRight = StringRegExpReplace($sRight, "(?i)\s*(?:-->|->|\*Wait\b|Note:|//).*$", "")
	$sRight = StringRegExpReplace($sRight, "\s*\([^\)]*\)", "")
	$sRight = StringReplace($sRight, "`", "")
	$sRight = StringReplace($sRight, "*", "")
	$sRight = StringRegExpReplace($sRight, "[\s,\.;:\-]+$", "")
	$sRight = StringStripWS($sRight, 3)

	; Если после | осталась кириллица - это не валидные английские теги голоса
	If StringRegExp($sRight, "[А-Яа-яЁё]") Then Return ""

	$sRight = _StripVisualVoiceTags($sRight)
	If StringLen($sRight) < 5 Then Return ""

	; Если персонаж помечен как рассказчик (я), гарантированно убираем male/female из его тегов
	If _IsNarratorCharLeft($sLeft) Then
		$sRight = StringRegExpReplace($sRight, "(?i)\b(?:fe)?male\s+voice\b", "voice")
		$sRight = StringRegExpReplace($sRight, "(?i)\b(?:fe)?male\b,?\s*", "")
		$sRight = StringRegExpReplace($sRight, "\s{2,}", " ")
		$sRight = StringStripWS($sRight, 3)
	EndIf

	Return $sLeft & " | " & $sRight
EndFunc

Func _ApplyCharMapPatches($sCurMap, $sResp, ByRef $iAdded, ByRef $iUpdated)
	$iAdded = 0
	$iUpdated = 0

	; Разворачиваем текущую карту в массив
	Local $aMap[0]
	If StringStripWS($sCurMap, 3) <> "" Then
		Local $sNormMap = StringReplace($sCurMap, @CRLF, @LF)
		$sNormMap = StringReplace($sNormMap, @CR, @LF)
		Local $aTmp = StringSplit($sNormMap, @LF, 2)
		For $i = 0 To UBound($aTmp) - 1
			Local $sL = StringStripWS($aTmp[$i], 3)
			If $sL <> "" Then _ArrayAdd($aMap, $sL, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
		Next
	EndIf

	; Разбираем команды ответа модели (ADD: / UPD N:)
	Local $sNormResp = StringReplace($sResp, @CRLF, @LF)
	$sNormResp = StringReplace($sNormResp, @CR, @LF)
	Local $aRespLines = StringSplit($sNormResp, @LF, 2)

	For $i = 0 To UBound($aRespLines) - 1
		Local $sLine = StringStripWS($aRespLines[$i], 3)
		If $sLine = "" Then ContinueLoop
		$sLine = StringRegExpReplace($sLine, "^(?:[\-\*•]\s+)", "")
		$sLine = StringStripWS($sLine, 3)
		If StringRegExp($sLine, "(?i)^(нет|none|пусто|\(пусто\))\.?$") Then ContinueLoop

		; 1. Команда UPD N: ... (или UPDATE N: ...)
		Local $aUpd = StringRegExp($sLine, "(?i)^UPD(?:ATE)?\s*#?(\d+)\s*[:\-]\s*(.+)$", 1)
		If IsArray($aUpd) Then
			Local $iTargetIdx = Int(Number($aUpd[0])) - 1
			Local $sValidUpd = _ValidateCharMapEntry($aUpd[1])
			If $sValidUpd <> "" And $iTargetIdx >= 0 And $iTargetIdx < UBound($aMap) Then
				If StringLower($aMap[$iTargetIdx]) <> StringLower($sValidUpd) Then
					$aMap[$iTargetIdx] = $sValidUpd
					$iUpdated += 1
				EndIf
			EndIf
			ContinueLoop
		EndIf

		; 2. Команда ADD: ... (или строка без префикса, если модель забыла ADD:)
		Local $sPayload = $sLine
		Local $aAdd = StringRegExp($sLine, "(?i)^ADD\s*[:\-]\s*(.+)$", 1)
		If IsArray($aAdd) Then $sPayload = $aAdd[0]

		Local $sValidAdd = _ValidateCharMapEntry($sPayload)
		If $sValidAdd <> "" Then
			Local $bDup = False
			Local $sLowAdd = StringLower($sValidAdd)
			Local $sCoreAdd = _ExtractCharCoreName($sValidAdd)
			For $m = 0 To UBound($aMap) - 1
				If StringLower($aMap[$m]) = $sLowAdd Then
					$bDup = True
					ExitLoop
				EndIf
				; Дедупликация по базовому имени: если такой персонаж уже есть, берем более полный вариант
				If $sCoreAdd <> "" And _ExtractCharCoreName($aMap[$m]) = $sCoreAdd Then
					Local $bOldHasParens = (StringInStr(StringLeft($aMap[$m], StringInStr($aMap[$m], "|")), "(") > 0)
					Local $bNewHasParens = (StringInStr(StringLeft($sValidAdd, StringInStr($sValidAdd, "|")), "(") > 0)
					If ($bNewHasParens And Not $bOldHasParens) Or (StringLen($sValidAdd) > StringLen($aMap[$m]) And ($bNewHasParens Or Not $bOldHasParens)) Then
						$aMap[$m] = $sValidAdd
						$iUpdated += 1
					EndIf
					$bDup = True
					ExitLoop
				EndIf
			Next
			If Not $bDup Then
				_ArrayAdd($aMap, $sValidAdd, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
				$iAdded += 1
			EndIf
		EndIf
	Next

	Local $sOut = ""
	For $i = 0 To UBound($aMap) - 1
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $aMap[$i]
	Next
	Return $sOut
EndFunc

Func _StripVisualVoiceTags($sTags)
	Local $aParts = StringSplit($sTags, ",", 2)
	Local $sClean = ""
	For $i = 0 To UBound($aParts) - 1
		Local $sTag = StringStripWS($aParts[$i], 3)
		If $sTag = "" Then ContinueLoop
		If StringRegExp($sTag, "(?i)\b(tall|short|slim|skinny|thin|fat|chubby|muscular|athletic|blonde|blond|brunette|redhead|ginger|bald|bearded|mustache|moustache|scarred|tattooed|pretty|handsome|beautiful|ugly|attractive|pale|tanned|freckled|glasses|wearing|dressed|uniform|jacket|coat|suit|dress|hair|eyes|eyed|face|skin|height|build|appearance|looks)\b") Then
			ContinueLoop
		EndIf
		If $sClean <> "" Then $sClean &= ", "
		$sClean &= $sTag
	Next
	Return StringStripWS($sClean, 3)
EndFunc

Func _SortCharMapLines($sRawMap)
	Local $sNorm = StringReplace($sRawMap, @CRLF, @LF)
	$sNorm = StringReplace($sNorm, @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)
	Local $aClean[0]

	; Сначала валидируем и дедуплицируем по базовому имени (оставляя более информативную строку)
	For $i = 0 To UBound($aLines) - 1
		Local $sL = _ValidateCharMapEntry($aLines[$i])
		If $sL = "" Then ContinueLoop
		Local $sCore = _ExtractCharCoreName($sL)
		Local $iFound = -1
		If $sCore <> "" Then
			For $j = 0 To UBound($aClean) - 1
				If _ExtractCharCoreName($aClean[$j]) = $sCore Then
					$iFound = $j
					ExitLoop
				EndIf
			Next
		EndIf
		If $iFound >= 0 Then
			Local $bOldHasP = (StringInStr(StringLeft($aClean[$iFound], StringInStr($aClean[$iFound], "|")), "(") > 0)
			Local $bNewHasP = (StringInStr(StringLeft($sL, StringInStr($sL, "|")), "(") > 0)
			If ($bNewHasP And Not $bOldHasP) Or (StringLen($sL) > StringLen($aClean[$iFound]) And ($bNewHasP Or Not $bOldHasP)) Then
				$aClean[$iFound] = $sL
			EndIf
		Else
			_ArrayAdd($aClean, $sL, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
		EndIf
	Next

	If UBound($aClean) = 0 Then Return ""
	If UBound($aClean) = 1 Then Return $aClean[0]
	_ArraySort($aClean)

	Local $sOut = ""
	Local $sPrev = ""
	For $i = 0 To UBound($aClean) - 1
		If StringLower($aClean[$i]) = $sPrev Then ContinueLoop
		$sPrev = StringLower($aClean[$i])
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $aClean[$i]
	Next
	Return $sOut
EndFunc

Func _FilterCharMapByFrequency($sCharMap, $sChunksDir, $iMinCount = 2, $bIsFirstPerson = False)
	Local $aChunkFiles = _FileListToArray($sChunksDir, "*.txt", $FLTA_FILES)
	If @error Or $aChunkFiles[0] = 0 Then Return $sCharMap

	Local $sFullBook = ""
	For $i = 1 To $aChunkFiles[0]
		$sFullBook &= @LF & _ReadTextAutoEncoding($sChunksDir & "\" & $aChunkFiles[$i])
	Next
	$sFullBook = StringLower($sFullBook)

	Local $sNorm = StringReplace($sCharMap, @CRLF, @LF)
	$sNorm = StringReplace($sNorm, @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)

	Local $aKeptLines[0]
	Local $aKeptHits[0]
	Local $iKept = 0
	Local $iRemoved = 0

	For $i = 0 To UBound($aLines) - 1
		Local $sLine = _ValidateCharMapEntry($aLines[$i])
		If $sLine = "" Then ContinueLoop

		Local $iBar = StringInStr($sLine, "|")
		If $iBar < 2 Then ContinueLoop

		Local $sLeft = StringStripWS(StringLeft($sLine, $iBar - 1), 3)
		Local $bIsNarrator = _IsNarratorCharLeft($sLeft)
		Local $sPat = _BuildNameFreqPattern($sLeft)
		Local $iHits = 0
		If $sPat <> "" Then
			Local $aMatches = StringRegExp($sFullBook, $sPat, 3)
			If IsArray($aMatches) Then $iHits = UBound($aMatches)
		EndIf

		; Рассказчик (я) никогда не удаляется фильтром по частоте
		If $bIsNarrator Or $iHits >= $iMinCount Then
			_ArrayAdd($aKeptLines, $sLine, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			_ArrayAdd($aKeptHits, $iHits)
			$iKept += 1
		Else
			$iRemoved += 1
		EndIf
	Next

	; Для книг от 3-го лица: переводим самого частого мужского персонажа на голос Автора (снимаем male)
	If Not $bIsFirstPerson And UBound($aKeptLines) > 0 Then
		Local $iTopMaleIdx = -1
		Local $iTopMaleHits = -1
		For $i = 0 To UBound($aKeptLines) - 1
			Local $iBar2 = StringInStr($aKeptLines[$i], "|")
			If $iBar2 < 2 Then ContinueLoop
			Local $sR = StringStripWS(StringMid($aKeptLines[$i], $iBar2 + 1), 3)
			If StringRegExp($sR, "(?i)\bmale\s+voice\b") Then
				If $aKeptHits[$i] > $iTopMaleHits Then
					$iTopMaleHits = $aKeptHits[$i]
					$iTopMaleIdx = $i
				EndIf
			EndIf
		Next
		If $iTopMaleIdx >= 0 Then
			Local $iBarTop = StringInStr($aKeptLines[$iTopMaleIdx], "|")
			Local $sTopLeft  = StringStripWS(StringLeft($aKeptLines[$iTopMaleIdx], $iBarTop - 1), 3)
			Local $sTopRight = StringStripWS(StringMid($aKeptLines[$iTopMaleIdx], $iBarTop + 1), 3)
			$sTopRight = StringRegExpReplace($sTopRight, "(?i)\bmale\s+voice\b", "voice")
			$aKeptLines[$iTopMaleIdx] = $sTopLeft & " | " & $sTopRight
			_Log("Книга от 3-го лица: главный мужской персонаж «" & $sTopLeft & "» (" & $iTopMaleHits & " упом.) переведен на голос Автора (снят male).")
		EndIf
	EndIf

	Local $sOut = ""
	For $i = 0 To UBound($aKeptLines) - 1
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $aKeptLines[$i]
	Next

	_Log("Фильтр по частоте (минимум " & $iMinCount & " упоминаний): оставлено " & $iKept & ", удалено эпизодических: " & $iRemoved & ".")
	Return $sOut
EndFunc

Func _BuildNameFreqPattern($sLeft)
	; Собираем основное имя и все варианты из скобок
	Local $aVariants[0]
	Local $sMain = StringStripWS(StringRegExpReplace($sLeft, "\([^\)]*\)", ""), 3)
	If $sMain <> "" Then _ArrayAdd($aVariants, $sMain)

	Local $aParens = StringRegExp($sLeft, "\(([^\)]+)\)", 3)
	If IsArray($aParens) Then
		For $p = 0 To UBound($aParens) - 1
			Local $aSub = StringSplit($aParens[$p], ",;/", 2)
			For $s = 0 To UBound($aSub) - 1
				Local $sV = StringStripWS($aSub[$s], 3)
				If $sV <> "" Then _ArrayAdd($aVariants, $sV)
			Next
		Next
	EndIf

	Local $sStopTitles = "|дед|дедушка|баба|бабушка|дядя|тетя|тётя|отец|мать|брат|сестра|господин|госпожа|мистер|миссис|мисс|доктор|профессор|капитан|майор|полковник|сержант|лейтенант|генерал|князь|княгиня|граф|графиня|король|королева|принц|принцесса|старик|старуха|парень|девушка|учитель|мастер|шеф|босс|"
	Local $aRawTokens[0]

	For $v = 0 To UBound($aVariants) - 1
		Local $sVar = StringLower(StringStripWS($aVariants[$v], 3))
		$sVar = StringRegExpReplace($sVar, "[^a-zа-яё0-9\-\s]+", " ")
		$sVar = StringStripWS(StringRegExpReplace($sVar, "\s+", " "), 3)
		If $sVar = "" Then ContinueLoop

		; Сначала добавляем полную фразу (чтобы "Имя Фамилия" считались как 1 упоминание, а не 2)
		If StringInStr($sVar, " ") > 0 Then
			_AddUniqueToken($aRawTokens, $sVar)
			Local $aWords = StringSplit($sVar, " ", 2)
			For $w = 0 To UBound($aWords) - 1
				Local $sW = StringStripWS($aWords[$w], 3)
				If StringLen($sW) < 2 Then ContinueLoop
				If StringInStr($sStopTitles, "|" & $sW & "|") > 0 Then ContinueLoop
				_AddUniqueToken($aRawTokens, $sW)
			Next
		Else
			If StringLen($sVar) >= 2 And StringInStr($sStopTitles, "|" & $sVar & "|") = 0 Then
				_AddUniqueToken($aRawTokens, $sVar)
			EndIf
		EndIf
	Next

	If UBound($aRawTokens) = 0 Then Return ""

	; Сортируем токены по убыванию длины (сначала полные фразы и длинные формы)
	For $i = 0 To UBound($aRawTokens) - 2
		For $j = $i + 1 To UBound($aRawTokens) - 1
			If StringLen($aRawTokens[$j]) > StringLen($aRawTokens[$i]) Then
				Local $sTmp = $aRawTokens[$i]
				$aRawTokens[$i] = $aRawTokens[$j]
				$aRawTokens[$j] = $sTmp
			EndIf
		Next
	Next

	Local $sAlt = ""
	For $i = 0 To UBound($aRawTokens) - 1
		Local $sPart = _TokenToFlexRegex($aRawTokens[$i])
		If $sPart = "" Then ContinueLoop
		If $sAlt <> "" Then $sAlt &= "|"
		$sAlt &= $sPart
	Next

	If $sAlt = "" Then Return ""
	Return "(?<![а-яёa-z0-9])(?:" & $sAlt & ")(?![а-яёa-z0-9])"
EndFunc

Func _AddUniqueToken(ByRef $aArr, $sVal)
	For $i = 0 To UBound($aArr) - 1
		If $aArr[$i] = $sVal Then Return
	Next
	_ArrayAdd($aArr, $sVal)
EndFunc

Func _TokenToFlexRegex($sToken)
	If StringInStr($sToken, " ") > 0 Then
		Local $aW = StringSplit($sToken, " ", 2)
		Local $sPhrase = ""
		For $i = 0 To UBound($aW) - 1
			Local $sOne = _WordToStemRegex($aW[$i])
			If $sOne = "" Then ContinueLoop
			If $sPhrase <> "" Then $sPhrase &= "\s+"
			$sPhrase &= $sOne
		Next
		Return $sPhrase
	EndIf
	Return _WordToStemRegex($sToken)
EndFunc

Func _WordToStemRegex($sWord)
	Local $iLen = StringLen($sWord)
	If $iLen < 2 Then Return ""

	; Если слово на латинице или очень короткое (2 буквы) - ищем точно
	If $iLen <= 2 Or Not StringRegExp($sWord, "[а-яё]") Then
		Return "\Q" & $sWord & "\E"
	EndIf

	Local $sLast = StringRight($sWord, 1)
	Local $bEndsSoft = (StringInStr("аяйьоеуюыи", $sLast) > 0)

	If $iLen = 3 Then
		If $bEndsSoft Then
			Return "\Q" & StringTrimRight($sWord, 1) & "\E[а-яё]{1,2}"
		Else
			Return "\Q" & $sWord & "\E[а-яё]{0,2}"
		EndIf
	EndIf

	If $bEndsSoft Then
		Return "\Q" & StringTrimRight($sWord, 1) & "\E[а-яё]{1,3}"
	Else
		Return "\Q" & $sWord & "\E[а-яё]{0,3}"
	EndIf
EndFunc

Func _LlamaChatRequest($sSysPrompt, $sUserText, $fTemp = 0.4, $iMaxTokens = 1200)
	Local $sJson = '{"temperature":' & $fTemp & ',"max_tokens":' & $iMaxTokens & ',"messages":[' & _
			'{"role":"system","content":"' & _JsonEscape($sSysPrompt) & '"},' & _
			'{"role":"user","content":"' & _JsonEscape($sUserText) & '"}' & _
			']}'

	Local $oHttp = ObjCreate("WinHttp.WinHttpRequest.5.1")
	If Not IsObj($oHttp) Then
		_Log("ОШИБКА: не удалось создать WinHttpRequest.")
		Return ""
	EndIf

	Local $oErr = ObjEvent("AutoIt.Error", "_DummyComErr")
	$oHttp.SetTimeouts(10000, 10000, 30000, 180000)
	$oHttp.Open("POST", $g_sLlamaUrl & "/v1/chat/completions", True) ; Асинхронно, чтобы окно не зависало
	$oHttp.SetRequestHeader("Content-Type", "application/json; charset=utf-8")
	$oHttp.Send(StringToBinary($sJson, 4))

	Local $hTimer = TimerInit()
	While Not $oHttp.WaitForResponse(0.1)
		Switch GUIGetMsg()
			Case $idBtnStop
				$g_bStopRequested = True
				$oHttp.Abort()
				Return ""
			Case $GUI_EVENT_CLOSE
				$g_bStopRequested = True
				$oHttp.Abort()
				_LlamaStop()
				_SaveSettings()
				Exit
		EndSwitch

		If TimerDiff($hTimer) > 180000 Then
			$oHttp.Abort()
			_Log("ОШИБКА: таймаут ответа llama-server (180 сек).")
			Return ""
		EndIf
	WEnd

	If @error Or $oHttp.Status <> 200 Then
		_Log("HTTP ошибка llama-server: статус " & $oHttp.Status)
		Return ""
	EndIf

	Local $sResp = BinaryToString($oHttp.ResponseBody, 4)
	Local $aMatch = StringRegExp($sResp, '(?s)"content"\s*:\s*"((?:\\.|[^"\\])*)"', 1)
	If @error Or Not IsArray($aMatch) Then Return ""
	#forceref $oErr
	Return _JsonUnescape($aMatch[0])
EndFunc

Func _JsonEscape($s)
	$s = StringRegExpReplace($s, "[\x00-\x08\x0B\x0C\x0E-\x1F]", "")
	$s = StringReplace($s, "\", "\\")
	$s = StringReplace($s, '"', '\"')
	$s = StringReplace($s, @CRLF, "\n")
	$s = StringReplace($s, @CR, "\n")
	$s = StringReplace($s, @LF, "\n")
	$s = StringReplace($s, @TAB, "\t")
	Return $s
EndFunc

Func _JsonUnescape($s)
	$s = StringReplace($s, "\n", @CRLF)
	$s = StringReplace($s, "\r", "")
	$s = StringReplace($s, "\t", @TAB)
	$s = StringReplace($s, '\"', '"')
	$s = StringReplace($s, "\\", "\")

	Local $aUni = StringRegExp($s, "\\u([0-9a-fA-F]{4})", 3)
	If Not @error Then
		For $i = 0 To UBound($aUni) - 1
			$s = StringReplace($s, "\u" & $aUni[$i], ChrW(Dec($aUni[$i])))
		Next
	EndIf

	Return StringStripWS($s, 3)
EndFunc

; =========================================================
; ОЗВУЧКА DRAMA 3 (БЕЗ АВТОСБОРКИ MP3) + ОПЦИОНАЛЬНЫЙ АВТО-QC
; =========================================================

Func _RunFullPipeline()
	$g_bStopRequested = False
	_LlamaStop(True) ; На всякий случай освобождаем VRAM перед Drama 3

	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Подготовка проекта...")

	Local $sProjDir = _PrepareAndSplitBook()
	If @error = 2 Then
		_FinishPipeline("Операция отменена.")
		Return
	ElseIf $sProjDir = "" Then
		_FinishPipeline("Ошибка подготовки проекта.")
		Return
	EndIf

	_SaveProjectEngineSettings($sProjDir)

	Local $sChunksDir = $sProjDir & "\chunks"
	Local $sTaggedDir = $sProjDir & "\tagged"
	Local $sWavDir    = $sProjDir & "\wav"

	; Автоматически берём tagged\, если там уже есть файлы
	Local $sTextSrcDir = $sChunksDir
	Local $aTagChk = _FileListToArray($sTaggedDir, "*.txt", $FLTA_FILES)
	If Not @error And $aTagChk[0] > 0 Then
		$sTextSrcDir = $sTaggedDir
		_Log("Используются размеченные куски из: " & $sTaggedDir)
	EndIf

	; === Этап 1: Озвучка кусков через audiocpp_cli.exe (--request-sequence) ===
	Local $bSkipDone = (BitAND(GUICtrlRead($idChkSkip), $GUI_CHECKED) = $GUI_CHECKED)
	Local $bOk = _GenerateWavBatch($sTextSrcDir, $sWavDir, $bSkipDone)

	If $g_bStopRequested Then
		_FinishPipeline("Остановлено пользователем. Готовые WAV сохранены.")
		Return
	EndIf

	If Not $bOk Then
		_FinishPipeline("Озвучка завершилась с ошибкой.")
		Return
	EndIf

	; === Этап 2 (опционально): Авто-QC на CPU ===
	Local $bAutoQc = (BitAND(GUICtrlRead($idChkAutoQc), $GUI_CHECKED) = $GUI_CHECKED)
	If $bAutoQc Then
		_Log("Озвучка завершена. Запуск автоматической проверки QC (Whisper CPU)...")
		_RunQcCore($sProjDir)
		If $g_bStopRequested Then
			_FinishPipeline("Авто-QC остановлен пользователем.")
			Return
		EndIf
	EndIf

	GUICtrlSetData($idProgress, 100)
	_FinishPipeline("Озвучка завершена! Для сборки глав нажмите «Собрать MP3».")
EndFunc

Func _FinishPipeline($sStatusText)
	_PreventSleep(False)
	$g_iRunningPid = 0
	GUICtrlSetData($idLblStatus, $sStatusText)
	_SetActionButtonsState(False)
	_Log($sStatusText)
EndFunc

Func _LoadVoiceRefData($sComboVal, ByRef $sWavOut, ByRef $sRefTextOut)
	$sWavOut = ""
	$sRefTextOut = ""
	Local $sClean = StringRegExpReplace(StringStripWS($sComboVal, 3), "\s+\(нет \.txt\)$", "")
	If $sClean = "" Or $sClean = "Нет" Or StringLeft($sClean, 1) = "(" Then Return False

	Local $sWav = $g_sVoicesDir & "\" & $sClean & ".wav"
	Local $sTxt = $g_sVoicesDir & "\" & $sClean & ".txt"
	If Not FileExists($sWav) Or Not FileExists($sTxt) Then
		_Log("ОШИБКА: для голоса " & $sClean & " нужен и .wav, и .txt в папке voices\")
		Return False
	EndIf

	Local $sRef = StringStripWS(_ReadTextAutoEncoding($sTxt), 3)
	$sRef = StringRegExpReplace($sRef, "\r?\n", " ")
	$sWavOut = $sWav
	$sRefTextOut = $sRef
	Return True
EndFunc

; Защита от перескока голоса внутри одной реплики (когда LLM вставляет чужой тег перед упомянутым именем).
; В пределах одной строки прямой речи говорящий не может смениться без возврата к словам автора (тегу без male/female voice).
Func _SanitizeVoiceSwitchesInLine($sText)
	Local $sNorm = StringReplace($sText, @CRLF, @LF)
	$sNorm = StringReplace($sNorm, @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)
	Local $sOut = ""

	For $i = 0 To UBound($aLines) - 1
		Local $sLine = $aLines[$i]
		If StringInStr($sLine, "[") > 0 Then
			Local $iPos = 1
			Local $iLen = StringLen($sLine)
			Local $bInDialogueVoice = False
			Local $sCleanLine = ""

			While $iPos <= $iLen
				Local $aTag = StringRegExp($sLine, "(~?\[[^\]]+\])", 1, $iPos)
				Local $iErr = @error
				Local $iTagEnd = @extended
				If $iErr Or Not IsArray($aTag) Or $iTagEnd <= $iPos Then
					$sCleanLine &= StringMid($sLine, $iPos)
					ExitLoop
				EndIf

				Local $sTagFull  = $aTag[0]
				Local $iTagStart = $iTagEnd - StringLen($sTagFull)
				If $iTagStart > $iPos Then
					$sCleanLine &= StringMid($sLine, $iPos, $iTagStart - $iPos)
				EndIf

				Local $sTagClean = (StringLeft($sTagFull, 1) = "~") ? StringTrimLeft($sTagFull, 1) : $sTagFull
				Local $sTagInner = StringStripWS(StringMid($sTagClean, 2, StringLen($sTagClean) - 2), 3)
				Local $bKeepTag  = StringRegExp($sTagInner, "(?i)^((long\s+)?pause|sighs?|soft\s+laugh|laughs?|laughing|chuckles?|giggles?|gasps?|coughs?|clears\s+throat|inhales?|exhales?|shaky\s+breath|breath|sobs?|snorts?|groans?|yawns?)$")

				If $bKeepTag Then
					$sCleanLine &= $sTagClean
				ElseIf StringRegExp($sTagInner, "(?i)\b(?:fe)?male\s+voice\b") Then
					If $bInDialogueVoice Then
						; Уже активен голосовой тег на этой строке без возврата к автору - вырезаем лишний перескок
					Else
						$bInDialogueVoice = True
						$sCleanLine &= $sTagClean
					EndIf
				Else
					$bInDialogueVoice = False
					$sCleanLine &= $sTagClean
				EndIf

				$iPos = $iTagEnd
			WEnd

			$sLine = StringRegExpReplace($sCleanLine, "[ \t]{2,}", " ")
			$sLine = StringRegExpReplace($sLine, " ([\.,!\?;:])", "$1")
		EndIf

		If $i > 0 Then $sOut &= @CRLF
		$sOut &= $sLine
	Next

	Return $sOut
EndFunc

; Разбивает текст отрезка на блоки [голос, текст] (v11 - без ~):
; - женский голос: по тегу female voice
; - второй мужской голос: по тегу male voice (с границами слова)
; - автор: все остальное (включая реплики рассказчика «я» без male/female voice)
Func _CleanVoiceSegmentText($sSeg)
	$sSeg = StringReplace($sSeg, @CRLF, @LF)
	$sSeg = StringReplace($sSeg, @CR, @LF)
	$sSeg = StringStripWS($sSeg, 3)
	If $sSeg = "" Then Return ""

	; Убираем висячие дефисы/тире диалога и переносы в самом конце подкуска (например "\n-" или " -")
	$sSeg = StringRegExpReplace($sSeg, "(?:[\r\n\s]*[-–—]+)+\s*$", "")
	; Убираем одиночный ведущий дефис/тире перед тегом (например "- [young...] ...")
	$sSeg = StringRegExpReplace($sSeg, "^\s*[-–—]+\s*(?=\[)", "")
	; Убираем пустую строку с одиночным дефисом в самом начале
	$sSeg = StringRegExpReplace($sSeg, "^\s*[-–—]+\s*\n+", "")
	$sSeg = StringStripWS($sSeg, 3)
	Return $sSeg
EndFunc

Func _HasSpokenChars($sSeg)
	Local $sNoTags = StringRegExpReplace($sSeg, "~?\[[^\]]*\]", "")
	Return (StringRegExp($sNoTags, "[A-Za-zА-Яа-яЁё0-9]") = 1)
EndFunc

Func _SplitChunkByVoices($sText, $bUseMale, $bUseFemale)
	Local $aRes[0][2] ; [i][0] = "author"|"male"|"female", [i][1] = текст
	$sText = StringStripWS($sText, 3)
	If $sText = "" Then Return $aRes

	; Страховка от перескоков голоса внутри одной строки (работает и для ранее тегированных файлов)
	$sText = _SanitizeVoiceSwitchesInLine($sText)

	; Если дополнительные голоса не выбраны - весь отрезок идет одним запросом Автора (с очисткой ~ и висячих дефисов)
	If Not $bUseMale And Not $bUseFemale Then
		Local $sSingle = _CleanVoiceSegmentText(StringRegExpReplace($sText, "~(\[[^\]]+\])", "$1"))
		If _HasSpokenChars($sSingle) Then
			ReDim $aRes[1][2]
			$aRes[0][0] = "author"
			$aRes[0][1] = $sSingle
		EndIf
		Return $aRes
	EndIf

	Local $iPos = 1
	Local $iLen = StringLen($sText)
	Local $sCurVoice = "author"
	Local $sCurBuf   = ""

	While $iPos <= $iLen
		Local $aTag = StringRegExp($sText, "(~?\[[^\]]+\])", 1, $iPos)
		Local $iErr = @error
		Local $iTagEnd = @extended
		If $iErr Or Not IsArray($aTag) Or $iTagEnd <= $iPos Then
			$sCurBuf &= StringMid($sText, $iPos)
			ExitLoop
		EndIf

		Local $sTagFull  = $aTag[0]
		Local $iTagStart = $iTagEnd - StringLen($sTagFull)

		; Текст перед найденным тегом относится к текущему голосу
		If $iTagStart > $iPos Then
			$sCurBuf &= StringMid($sText, $iPos, $iTagStart - $iPos)
		EndIf

		Local $bHasTilde = (StringLeft($sTagFull, 1) = "~")
		Local $sTagClean = $bHasTilde ? StringTrimLeft($sTagFull, 1) : $sTagFull
		Local $sTagInner = StringStripWS(StringMid($sTagClean, 2, StringLen($sTagClean) - 2), 3)

		; Паузы и короткие невербальные теги (вздохи, смешки) голос не переключают
		Local $sNextVoice = $sCurVoice
		Local $bKeepVoiceTag = StringRegExp($sTagInner, "(?i)^((long\s+)?pause|sighs?|soft\s+laugh|laughs?|laughing|chuckles?|giggles?|gasps?|coughs?|clears\s+throat|inhales?|exhales?|shaky\s+breath|breath|sobs?|snorts?|groans?|yawns?)$")

		If Not $bKeepVoiceTag Then
			If $bUseFemale And StringRegExp($sTagInner, "(?i)\bfemale\s+voice\b") Then
				$sNextVoice = "female"
			ElseIf $bUseMale And StringRegExp($sTagInner, "(?i)\bmale\s+voice\b") Then
				$sNextVoice = "male"
			Else
				$sNextVoice = "author"
			EndIf
		EndIf

		; Переключаем голос, только если в буфере после чистки есть реальные буквы/цифры (а не одиночный дефис "-")
		If $sNextVoice <> $sCurVoice Then
			Local $sCleanBuf = _CleanVoiceSegmentText($sCurBuf)
			If _HasSpokenChars($sCleanBuf) Then
				Local $iIdx = UBound($aRes)
				ReDim $aRes[$iIdx + 1][2]
				$aRes[$iIdx][0] = $sCurVoice
				$aRes[$iIdx][1] = $sCleanBuf
				$sCurBuf = $sTagClean
			Else
				; В буфере были только знаки препинания/дефис/пробелы - отбрасываем мусор, чтобы не плодить пустой запрос
				$sCurBuf = $sTagClean
			EndIf
			$sCurVoice = $sNextVoice
		Else
			$sCurBuf &= $sTagClean
		EndIf

		$iPos = $iTagEnd
	WEnd

	Local $sFinal = _CleanVoiceSegmentText($sCurBuf)
	If $sFinal <> "" Then
		If _HasSpokenChars($sFinal) Then
			Local $iIdx = UBound($aRes)
			ReDim $aRes[$iIdx + 1][2]
			$aRes[$iIdx][0] = $sCurVoice
			$aRes[$iIdx][1] = $sFinal
		ElseIf UBound($aRes) > 0 And StringInStr($sFinal, "[") > 0 Then
			; Если в хвосте остался только невербальный тег вроде [pause], приклеиваем к предыдущему блоку
			$aRes[UBound($aRes) - 1][1] &= " " & $sFinal
		EndIf
	EndIf

	Return $aRes
EndFunc

; Собирает уже готовые отрезки из временной папки _seq_tmp в wav\ (1 часть -> перенос, >1 части -> ffmpeg concat)
Func _FlushCompletedSeqChunks($sSeqOutDir, $sWavDir, ByRef $aPlan, $sFfmpeg, $bFinalPass = False)
	Local $iCount = UBound($aPlan)
	Local $iNewlyDone = 0

	For $i = 0 To $iCount - 1
		If $aPlan[$i][2] = 1 Then ContinueLoop ; уже собран

		Local $sBase  = $aPlan[$i][0]
		Local $iParts = Number($aPlan[$i][1])
		Local $sDst   = $sWavDir & "\" & $sBase & ".wav"

		; Пока audiocpp_cli работает (или был убит по СТОП), забираем кусок только если уже появился первый файл следующего отрезка
		If Not $bFinalPass Then
			If $i + 1 >= $iCount Then ContinueLoop
			Local $sNextFirst = ($aPlan[$i + 1][1] = 1) ? ($sSeqOutDir & "\" & $aPlan[$i + 1][0] & ".wav") : ($sSeqOutDir & "\" & $aPlan[$i + 1][0] & "_p01.wav")
			If Not FileExists($sNextFirst) Then ContinueLoop
		EndIf

		If $iParts = 1 Then
			Local $sSrc = $sSeqOutDir & "\" & $sBase & ".wav"
			If FileExists($sSrc) And FileGetSize($sSrc) > 1000 Then
				If FileMove($sSrc, $sDst, 1) Then
					$aPlan[$i][2] = 1
					$iNewlyDone += 1
				EndIf
			EndIf
		Else
			Local $bAllReady = True
			Local $sConcatList = ""
			For $p = 1 To $iParts
				Local $sPartWav = $sSeqOutDir & "\" & $sBase & StringFormat("_p%02d.wav", $p)
				If Not FileExists($sPartWav) Or FileGetSize($sPartWav) <= 1000 Then
					$bAllReady = False
					ExitLoop
				EndIf
				$sConcatList &= "file '" & StringReplace($sPartWav, "\", "/") & "'" & @CRLF
			Next

			If $bAllReady Then
				Local $sListFile = $sSeqOutDir & "\_concat_" & $sBase & ".txt"
				_WriteUtf8NoBom($sListFile, $sConcatList)
				Local $sCmd = '"' & $sFfmpeg & '" -y -f concat -safe 0 -i "' & $sListFile & '" -c copy "' & $sDst & '"'
				Local $iRet = RunWait($sCmd, $g_sBinDir, @SW_HIDE)
				FileDelete($sListFile)

				If $iRet = 0 And FileExists($sDst) And FileGetSize($sDst) > 1000 Then
					For $p = 1 To $iParts
						FileDelete($sSeqOutDir & "\" & $sBase & StringFormat("_p%02d.wav", $p))
					Next
					$aPlan[$i][2] = 1
					$iNewlyDone += 1
				Else
					_Log("ОШИБКА ffmpeg при склейке отрезка " & $sBase & ".wav (код " & $iRet & ")")
				EndIf
			EndIf
		EndIf
	Next

	Return $iNewlyDone
EndFunc

Func _GenerateWavBatch($sTextDir, $sWavDir, $bSkipDone)
	Local $sCli    = $g_sBinDir & "\audiocpp_cli.exe"
	Local $sFfmpeg = $g_sBinDir & "\ffmpeg.exe"
	If Not FileExists($sCli) Then
		_Log("ОШИБКА: не найден Bin\audiocpp_cli.exe")
		Return False
	EndIf

	Local $sModelPath = StringStripWS(GUICtrlRead($idInModel), 3)
	If $sModelPath = "" Or Not FileExists($sModelPath) Then
		_Log("ОШИБКА: не выбрана или не найдена модель .gguf")
		Return False
	EndIf

	; Загружаем референс Автора (обязателен)
	Local $sAuthorWav = "", $sAuthorRef = ""
	If Not _LoadVoiceRefData(GUICtrlRead($idCmbVoiceAuthor), $sAuthorWav, $sAuthorRef) Then
		Return False
	EndIf

	; Загружаем опциональные голоса (Мужской и Женский)
	Local $sMaleWav = "", $sMaleRef = "", $bUseMale = False
	Local $sMaleSel = StringStripWS(GUICtrlRead($idCmbVoiceMale), 3)
	If $sMaleSel <> "" And $sMaleSel <> "Нет" Then
		If Not _LoadVoiceRefData($sMaleSel, $sMaleWav, $sMaleRef) Then Return False
		If StringLower($sMaleWav) <> StringLower($sAuthorWav) Then $bUseMale = True
	EndIf

	Local $sFemaleWav = "", $sFemaleRef = "", $bUseFemale = False
	Local $sFemaleSel = StringStripWS(GUICtrlRead($idCmbVoiceFemale), 3)
	If $sFemaleSel <> "" And $sFemaleSel <> "Нет" Then
		If Not _LoadVoiceRefData($sFemaleSel, $sFemaleWav, $sFemaleRef) Then Return False
		If StringLower($sFemaleWav) <> StringLower($sAuthorWav) Then $bUseFemale = True
	EndIf

	If ($bUseMale Or $bUseFemale) And Not FileExists($sFfmpeg) Then
		_Log("ОШИБКА: для склейки многоголосой озвучки требуется Bin\ffmpeg.exe")
		Return False
	EndIf

	Local $aTxt = _FileListToArray($sTextDir, "*.txt", $FLTA_FILES)
	If @error Or $aTxt[0] = 0 Then
		_Log("ОШИБКА: нет .txt кусков в " & $sTextDir)
		Return False
	EndIf
	_ArraySort($aTxt, 0, 1)

	Local $sSeqOutDir = $sWavDir & "\_seq_tmp"
	If FileExists($sSeqOutDir) Then DirRemove($sSeqOutDir, 1)
	DirCreate($sSeqOutDir)

	Local $sTemp = StringReplace(StringStripWS(GUICtrlRead($idInTemp), 3), ",", ".")
	Local $sTopP = StringReplace(StringStripWS(GUICtrlRead($idInTopP), 3), ",", ".")
	Local $sTopK = StringStripWS(GUICtrlRead($idInTopK), 3)
	If Not StringRegExp($sTemp, "^\d+(\.\d+)?$") Then $sTemp = "1.0"
	If Not StringRegExp($sTopP, "^\d+(\.\d+)?$") Then $sTopP = "0.9"
	If Not StringRegExp($sTopK, "^\d+$") Then $sTopK = "4097"

	; Формируем batch.json и план сборки отрезков
	Local $aPlan[0][3] ; [i][0] = baseName, [i][1] = partsCount, [i][2] = doneFlag (0/1)
	Local $sJsonReqs = ""
	Local $iToGenChunks = 0
	Local $iTotalReqs   = 0
	Local $iTotal       = $aTxt[0]

	For $i = 1 To $iTotal
		Local $sBase = StringRegExpReplace($aTxt[$i], "\.txt$", "")
		Local $sTargetWav = $sWavDir & "\" & $sBase & ".wav"
		If $bSkipDone And FileExists($sTargetWav) And FileGetSize($sTargetWav) > 1000 Then
			ContinueLoop
		EndIf

		Local $sChunkText = StringStripWS(_ReadTextAutoEncoding($sTextDir & "\" & $aTxt[$i]), 3)
		If $sChunkText = "" Then ContinueLoop

		Local $aSegs = _SplitChunkByVoices($sChunkText, $bUseMale, $bUseFemale)
		Local $iParts = UBound($aSegs)
		If $iParts = 0 Then ContinueLoop

		Local $iPlanIdx = UBound($aPlan)
		ReDim $aPlan[$iPlanIdx + 1][3]
		$aPlan[$iPlanIdx][0] = $sBase
		$aPlan[$iPlanIdx][1] = $iParts
		$aPlan[$iPlanIdx][2] = 0
		$iToGenChunks += 1

		For $p = 0 To $iParts - 1
			Local $sReqId = ($iParts = 1) ? $sBase : ($sBase & StringFormat("_p%02d", $p + 1))
			Local $sVRole = $aSegs[$p][0]
			Local $sVText = $aSegs[$p][1]
			Local $sUseWav = $sAuthorWav
			Local $sUseRef = $sAuthorRef

			If $sVRole = "male" Then
				$sUseWav = $sMaleWav
				$sUseRef = $sMaleRef
			ElseIf $sVRole = "female" Then
				$sUseWav = $sFemaleWav
				$sUseRef = $sFemaleRef
			EndIf

			If $sJsonReqs <> "" Then $sJsonReqs &= "," & @CRLF
			$sJsonReqs &= '    {' & @CRLF & _
					'      "id": "' & _JsonEscape($sReqId) & '",' & @CRLF & _
					'      "text": "' & _JsonEscape($sVText) & '",' & @CRLF & _
					'      "voice_ref": "' & _JsonEscape($sUseWav) & '",' & @CRLF & _
					'      "reference_text": "' & _JsonEscape($sUseRef) & '",' & @CRLF & _
					'      "temperature": ' & $sTemp & ',' & @CRLF & _
					'      "top_p": ' & $sTopP & ',' & @CRLF & _
					'      "top_k": ' & $sTopK & @CRLF & _
					'    }'
			$iTotalReqs += 1
		Next
	Next

	If $iToGenChunks = 0 Then
		DirRemove($sSeqOutDir, 1)
		_Log("Все WAV-куски уже готовы (пропущено: " & $iTotal & ").")
		Return True
	EndIf

	If Not _CheckVramBeforeLaunch("Drama 3") Then
		DirRemove($sSeqOutDir, 1)
		Return False
	EndIf

	Local $sBatchJson = $sSeqOutDir & "\batch.json"
	Local $sJsonFull  = "{" & @CRLF & '  "requests": [' & @CRLF & $sJsonReqs & @CRLF & "  ]" & @CRLF & "}"
	If Not _WriteUtf8NoBom($sBatchJson, $sJsonFull) Then
		_Log("ОШИБКА: не удалось записать " & $sBatchJson)
		DirRemove($sSeqOutDir, 1)
		Return False
	EndIf

	Local $iCpuLayers = _GetEffectiveCpuLayers()
	Local $iVoiceCnt  = 1 + ($bUseMale ? 1 : 0) + ($bUseFemale ? 1 : 0)

	Local $sCmd = '"' & $sCli & '"' & _
			' --task tts --family fish_drama3 --backend cuda' & _
			' --model "' & $sModelPath & '"' & _
			' --request-sequence "' & $sBatchJson & '"' & _
			' --out-dir "' & $sSeqOutDir & '"' & _
			' --moe-cpu-expert-layers ' & $iCpuLayers

	_PreventSleep(True)
	_Log("Запрет сна системы включен (экран может гаснуть).")

	_Log("Запуск Drama 3 (голосов: " & $iVoiceCnt & ", отрезков: " & $iToGenChunks & " из " & $iTotal & ", запросов в JSON: " & $iTotalReqs & ", слоев в RAM: " & $iCpuLayers & ")...")
	GUICtrlSetData($idLblStatus, "Озвучка Drama 3: загрузка модели и старт (0/" & $iToGenChunks & ")...")
	_Log("CMD: " & $sCmd)
	$g_iRunningPid = Run($sCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)

	If $g_iRunningPid = 0 Then
		_PreventSleep(False)
		_Log("ОШИБКА: не удалось запустить audiocpp_cli.exe")
		DirRemove($sSeqOutDir, 1)
		Return False
	EndIf

	Local $sBuf = ""
	Local $iDone = 0
	Local $iAlreadyDone = $iTotal - $iToGenChunks
	Local $hTtsTimer = TimerInit()
	Local $iLastCheck = TimerInit()
	_UpdateProgressTimer($hTtsTimer, 0, $iToGenChunks)

	While ProcessExists($g_iRunningPid)
		Switch GUIGetMsg()
			Case $GUI_EVENT_CLOSE
				$g_bStopRequested = True
				_PreventSleep(False)
				RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
				_FlushCompletedSeqChunks($sSeqOutDir, $sWavDir, $aPlan, $sFfmpeg, False)
				DirRemove($sSeqOutDir, 1)
				_SaveSettings()
				Exit
			Case $idBtnStop
				$g_bStopRequested = True
				RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
				ExitLoop
		EndSwitch

		Local $sChunk = StdoutRead($g_iRunningPid)
		If $sChunk <> "" Then
			$sBuf &= $sChunk
			Local $aLines = StringSplit($sBuf, @LF)
			$sBuf = $aLines[$aLines[0]]
			For $k = 1 To $aLines[0] - 1
				Local $sLine = StringStripWS($aLines[$k], 3)
				If $sLine = "" Then ContinueLoop
				If StringInStr($sLine, "CUDA Graph id") And StringInStr($sLine, "reused") Then ContinueLoop
				If StringInStr($sLine, "ggml_backend_cuda_graph_compute") Then ContinueLoop
				_Log("[CLI] " & $sLine)
			Next
		EndIf

		If TimerDiff($iLastCheck) > 900 Then
			$iLastCheck = TimerInit()
			_FlushCompletedSeqChunks($sSeqOutDir, $sWavDir, $aPlan, $sFfmpeg, False)
			Local $aWavNow = _FileListToArray($sWavDir, "*.wav", $FLTA_FILES)
			If Not @error Then
				$iDone = $aWavNow[0]
				Local $iPct = Round(($iDone / $iTotal) * 100)
				If $iPct > 99 Then $iPct = 99
				GUICtrlSetData($idProgress, $iPct)
				GUICtrlSetData($idLblStatus, "Озвучка Drama 3: готово " & $iDone & " из " & $iTotal & " кусков (" & $iPct & "%)")
				Local $iDoneInRun = $iDone - $iAlreadyDone
				If $iDoneInRun < 0 Then $iDoneInRun = 0
				_UpdateProgressTimer($hTtsTimer, $iDoneInRun, $iToGenChunks)
			Else
				_UpdateProgressTimer($hTtsTimer, 0, $iToGenChunks)
			EndIf
		EndIf

		Sleep(30)
	WEnd

	$sBuf &= StdoutRead($g_iRunningPid)
	If StringStripWS($sBuf, 3) <> "" Then
		Local $aTail = StringSplit($sBuf, @LF)
		For $k = 1 To $aTail[0]
			Local $sTailLine = StringStripWS($aTail[$k], 3)
			If $sTailLine = "" Then ContinueLoop
			If StringInStr($sTailLine, "CUDA Graph id") And StringInStr($sTailLine, "reused") Then ContinueLoop
			If StringInStr($sTailLine, "ggml_backend_cuda_graph_compute") Then ContinueLoop
			_Log("[CLI] " & $sTailLine)
		Next
	EndIf

	; Финальная сборка оставшихся готовых отрезков
	_FlushCompletedSeqChunks($sSeqOutDir, $sWavDir, $aPlan, $sFfmpeg, Not $g_bStopRequested)

	_PreventSleep(False)
	_Log("Запрет сна системы снят.")

	DirRemove($sSeqOutDir, 1)
	Return (Not $g_bStopRequested)
EndFunc

; =========================================================
; РУЧНАЯ СБОРКА MP3 (ТОЛЬКО ПРИ 100% НАЛИЧИИ ВСЕХ БЛОКОВ)
; =========================================================

Func _RunMp3AssemblyOnly()
	Local $sProjDir = _ResolveCurrentProjectDir()
	If $sProjDir = "" Then
		MsgBox(48, "Сборка MP3", "Сначала загрузите проект через «Проекты...» или выберите книгу.", 0, $hGUI)
		Return
	EndIf

	Local $sChunksDir = $sProjDir & "\chunks"
	Local $sTaggedDir = $sProjDir & "\tagged"
	Local $sWavDir    = $sProjDir & "\wav"
	Local $sMp3Dir    = $sProjDir & "\mp3"
	DirCreate($sMp3Dir)

	Local $sFfmpeg = $g_sBinDir & "\ffmpeg.exe"
	If Not FileExists($sFfmpeg) Then
		_Log("ОШИБКА: не найден Bin\ffmpeg.exe")
		MsgBox(16, "Сборка MP3", "Не найден Bin\ffmpeg.exe для сборки MP3.", 0, $hGUI)
		Return
	EndIf

	; Определяем полный список ожидаемых блоков (chunks\ или tagged\)
	Local $aExpected = _FileListToArray($sChunksDir, "*.txt", $FLTA_FILES)
	If @error Or Not IsArray($aExpected) Or $aExpected[0] = 0 Then
		$aExpected = _FileListToArray($sTaggedDir, "*.txt", $FLTA_FILES)
		If @error Or Not IsArray($aExpected) Or $aExpected[0] = 0 Then
			MsgBox(48, "Сборка MP3", "В проекте не найдены текстовые блоки (chunks\ или tagged\).", 0, $hGUI)
			Return
		EndIf
	EndIf
	_ArraySort($aExpected, 0, 1)

	Local $aMissing[0]
	Local $iTotal = $aExpected[0]
	For $i = 1 To $iTotal
		Local $sBase = StringRegExpReplace($aExpected[$i], "\.txt$", "")
		Local $sWavPath = $sWavDir & "\" & $sBase & ".wav"
		If Not FileExists($sWavPath) Or FileGetSize($sWavPath) <= 1000 Then
			_ArrayAdd($aMissing, $sBase & ".wav")
		EndIf
	Next

	If UBound($aMissing) > 0 Then
		Local $iMissCnt = UBound($aMissing)
		Local $sSample = ""
		Local $iMaxShow = ($iMissCnt > 12) ? 12 : $iMissCnt
		For $m = 0 To $iMaxShow - 1
			If $sSample <> "" Then $sSample &= ", "
			$sSample &= $aMissing[$m]
		Next
		If $iMissCnt > $iMaxShow Then $sSample &= " и еще " & ($iMissCnt - $iMaxShow)

		_Log("Сборка MP3 отменена: не хватает " & $iMissCnt & " из " & $iTotal & " WAV-блоков (" & $sSample & ").")
		MsgBox(48, "Недостаточно блоков для сборки MP3", _
				"Догенерируйте, пожалуйста, недостающие блоки." & @CRLF & @CRLF & _
				"Готово WAV: " & ($iTotal - $iMissCnt) & " из " & $iTotal & @CRLF & _
				"Не хватает (" & $iMissCnt & "): " & $sSample, 0, $hGUI)
		Return
	EndIf

	$g_bStopRequested = False
	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Сборка глав в MP3...")
	_Log("Проверка комплектности WAV пройдена (100%: " & $iTotal & "/" & $iTotal & "). Начинаем сборку MP3...")

	_AssembleMp3ByChapters($sWavDir, $sMp3Dir, $sProjDir)

	If $g_bStopRequested Then
		_FinishPipeline("Сборка MP3 остановлена пользователем.")
	Else
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("Сборка MP3 завершена! Файлы в " & $sMp3Dir)
	EndIf
EndFunc

Func _AssembleMp3ByChapters($sWavDir, $sMp3Dir, $sProjDir)
	Local $sFfmpeg = $g_sBinDir & "\ffmpeg.exe"
	If Not FileExists($sFfmpeg) Then
		_Log("ВНИМАНИЕ: Bin\ffmpeg.exe не найден, сборка MP3 пропущена.")
		Return
	EndIf

	Local $aWavs = _FileListToArray($sWavDir, "*.wav", $FLTA_FILES)
	If @error Or $aWavs[0] = 0 Then
		_Log("Нет готовых .wav файлов для сборки MP3.")
		Return
	EndIf

	_ArraySort($aWavs, 0, 1)

	Local $sCurChap = ""
	Local $sConcatText = ""
	Local $sSafeName = IniRead($sProjDir & "\project.ini", "Project", "SafeName", "book")
	Local $iTotalWavs = $aWavs[0]

	For $i = 1 To $iTotalWavs
		If $g_bStopRequested Then Return
		Local $sChap = StringLeft($aWavs[$i], 2)
		If $sCurChap = "" Then $sCurChap = $sChap

		If $sChap <> $sCurChap Then
			_RunFfmpegConcat($sFfmpeg, $sWavDir, $sMp3Dir & "\" & $sSafeName & "_ch" & $sCurChap & ".mp3", $sConcatText)
			$sCurChap = $sChap
			$sConcatText = ""
			GUICtrlSetData($idProgress, Round(($i / $iTotalWavs) * 100))
		EndIf

		$sConcatText &= "file '" & StringReplace($sWavDir & "\" & $aWavs[$i], "\", "/") & "'" & @CRLF
	Next

	If $sConcatText <> "" And Not $g_bStopRequested Then
		_RunFfmpegConcat($sFfmpeg, $sWavDir, $sMp3Dir & "\" & $sSafeName & "_ch" & $sCurChap & ".mp3", $sConcatText)
	EndIf
EndFunc

Func _RunFfmpegConcat($sFfmpeg, $sWavDir, $sOutMp3, $sConcatText)
	Local $sListFile = $sWavDir & "\_concat.txt"
	_WriteUtf8NoBom($sListFile, $sConcatText)

	Local $sCmd = '"' & $sFfmpeg & '" -y -f concat -safe 0 -i "' & $sListFile & '" -c:a libmp3lame -q:a 2 "' & $sOutMp3 & '"'
	_Log("Сборка MP3: " & StringRegExpReplace($sOutMp3, "^.*\\", "") & " ...")
	Local $iRet = RunWait($sCmd, $g_sBinDir, @SW_HIDE)
	FileDelete($sListFile)

	If $iRet = 0 And FileExists($sOutMp3) Then
		_Log("Готов MP3: " & $sOutMp3)
	Else
		_Log("ОШИБКА ffmpeg при сборке " & $sOutMp3 & " (код " & $iRet & ")")
	EndIf
EndFunc

; =========================================================
; ВСТРОЕННЫЙ ЛОКАЛЬНЫЙ QC-МОДУЛЬ (WHISPER CPU + FFMPEG)
; =========================================================

Func _RunQcOnlyPipeline()
	Local $sProjDir = _ResolveCurrentProjectDir()
	If $sProjDir = "" Then
		MsgBox(48, "Проверка QC", "Сначала загрузите проект через «Проекты...» или выберите книгу.", 0, $hGUI)
		Return
	EndIf

	$g_bStopRequested = False
	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Запуск проверки QC (Whisper CPU)...")

	Local $bOk = _RunQcCore($sProjDir)

	If $g_bStopRequested Then
		_FinishPipeline("Проверка QC остановлена пользователем.")
	ElseIf $bOk Then
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("Проверка QC завершена! Нажмите «Отчет QC...» для разбора.")
	Else
		_FinishPipeline("Проверка QC завершилась с ошибкой.")
	EndIf
EndFunc

Func _RunQcCore($sProjDir)
	If Not FileExists($g_sWhisperExe) Then
		_Log("ОШИБКА (QC): не найден " & $g_sWhisperExe)
		MsgBox(16, "Проверка QC", "Не найден CPU-бинарник Whisper:" & @CRLF & $g_sWhisperExe, 0, $hGUI)
		Return False
	EndIf
	If Not FileExists($g_sWhisperModel) Then
		_Log("ОШИБКА (QC): не найдена модель " & $g_sWhisperModel)
		MsgBox(16, "Проверка QC", "Не найдена модель Whisper:" & @CRLF & $g_sWhisperModel, 0, $hGUI)
		Return False
	EndIf

	Local $sWavDir    = $sProjDir & "\wav"
	Local $sTaggedDir = $sProjDir & "\tagged"
	Local $sChunksDir = $sProjDir & "\chunks"
	Local $aWavs = _FileListToArray($sWavDir, "*.wav", $FLTA_FILES)
	If @error Or Not IsArray($aWavs) Or $aWavs[0] = 0 Then
		_Log("ОШИБКА (QC): в папке проекта нет готовых WAV (" & $sWavDir & ")")
		MsgBox(48, "Проверка QC", "В проекте нет готовых WAV-файлов для проверки.", 0, $hGUI)
		Return False
	EndIf
	_ArraySort($aWavs, 0, 1)

	; Собираем 3-граммы и 4-граммы из всех референсов voices\*.txt для детектора ref_leak
	Local $aRef3Grams[0], $aRef4Grams[0]
	_QcLoadVoiceRefNgrams($aRef3Grams, $aRef4Grams)
	_Log("QC: загружено " & UBound($aRef3Grams) & " 3-грамм и " & UBound($aRef4Grams) & " 4-грамм из voices\*.txt")

	Local $sTmpDir = $sProjDir & "\_qc_tmp"
	If FileExists($sTmpDir) Then DirRemove($sTmpDir, 1)
	DirCreate($sTmpDir)

	Local $sCsvFile   = $sProjDir & "\qc_report.csv"
	Local $sSuspFile  = $sProjDir & "\qc_suspects.txt"
	Local $sCacheFile = $sProjDir & "\qc_cache.csv"
	Local $sCsvOut    = "File,Score,Status,Reasons,Duration,CPS,Source,RefText,WhisperText" & @CRLF
	Local $sSuspOut   = ""

	; Загружаем кэш QC (имя WAV + размер файла + эталонный текст)
	Local $oQcCache = ObjCreate("Scripting.Dictionary")
	Local $bUseCache = IsObj($oQcCache)
	If $bUseCache And FileExists($sCacheFile) Then
		Local $sCacheRaw = _ReadTextAutoEncoding($sCacheFile)
		$sCacheRaw = StringReplace($sCacheRaw, @CRLF, @LF)
		$sCacheRaw = StringReplace($sCacheRaw, @CR, @LF)
		Local $aCacheLines = StringSplit($sCacheRaw, @LF, 2)
		For $c = 1 To UBound($aCacheLines) - 1
			Local $sCL = StringStripWS($aCacheLines[$c], 3)
			If $sCL = "" Then ContinueLoop
			Local $aCC = _ParseCsvLine($sCL)
			If UBound($aCC) >= 10 Then
				$oQcCache.Item(StringLower($aCC[0])) = $sCL
			EndIf
		Next
		If $oQcCache.Count > 0 Then
			_Log("QC: загружен кэш qc_cache.csv (записей: " & $oQcCache.Count & ").")
		EndIf
	EndIf

	Local $iTotal = $aWavs[0]
	Local $iBadCnt = 0, $iRevCnt = 0, $iOkCnt = 0
	Local $iCachedCnt = 0, $iCheckedNew = 0

	_PreventSleep(True)
	_Log("QC: старт проверки " & $iTotal & " WAV-файлов (CPU, потоков: " & $g_iWhisperThreads & ")...")
	Local $hQcTimer = TimerInit()
	_UpdateProgressTimer($hQcTimer, 0, $iTotal)

	For $i = 1 To $iTotal
		If $g_bStopRequested Then ExitLoop

		Local $sWavName = $aWavs[$i]
		Local $sBase    = StringRegExpReplace($sWavName, "\.wav$", "")
		Local $sWavPath = $sWavDir & "\" & $sWavName
		Local $iWavSize = FileGetSize($sWavPath)

		Local $iPct = Round((($i - 1) / $iTotal) * 100)
		GUICtrlSetData($idProgress, $iPct)
		GUICtrlSetData($idLblStatus, "QC (" & $i & "/" & $iTotal & "): " & $sWavName)
		_UpdateProgressTimer($hQcTimer, $iCheckedNew, $iTotal - $iCachedCnt)

		; 1. Эталонный текст: приоритетно tagged\, иначе chunks\ (+30% допуск)
		Local $sRefSource = "tagged"
		Local $bFallback  = False
		Local $sRefRaw    = ""
		If FileExists($sTaggedDir & "\" & $sBase & ".txt") Then
			$sRefRaw = _ReadTextAutoEncoding($sTaggedDir & "\" & $sBase & ".txt")
		ElseIf FileExists($sChunksDir & "\" & $sBase & ".txt") Then
			$sRefRaw = _ReadTextAutoEncoding($sChunksDir & "\" & $sBase & ".txt")
			$sRefSource = "chunks"
			$bFallback = True
		Else
			$sRefSource = "none"
		EndIf

		Local $sRefNorm  = _QcNormalizeText($sRefRaw, True)
		Local $iRefChars = StringLen(StringReplace($sRefNorm, " ", ""))

		; Проверяем кэш по имени WAV, размеру файла, источнику и эталонному тексту
		Local $sCacheKey = StringLower($sWavName)
		If $bUseCache And $oQcCache.Exists($sCacheKey) Then
			Local $aHit = _ParseCsvLine($oQcCache.Item($sCacheKey))
			If UBound($aHit) >= 10 And $aHit[1] = String($iWavSize) And $aHit[7] = $sRefSource And $aHit[8] = $sRefNorm Then
				Local $iCScore  = Int(Number($aHit[2]))
				Local $sCStatus = $aHit[3]
				Local $sCReason = $aHit[4]
				Local $sCDur    = $aHit[5]
				Local $sCCps    = $aHit[6]
				Local $sCWhisp  = $aHit[9]

				If $sCStatus = "BAD" Then
					$iBadCnt += 1
				ElseIf $sCStatus = "REVIEW" Then
					$iRevCnt += 1
				Else
					$iOkCnt += 1
				EndIf
				$iCachedCnt += 1

				$sCsvOut &= _CsvEscape($sWavName) & "," & $iCScore & "," & $sCStatus & "," & _CsvEscape($sCReason) & "," & _
						$sCDur & "," & $sCCps & "," & $sRefSource & "," & _
						_CsvEscape($sRefNorm) & "," & _CsvEscape($sCWhisp) & @CRLF

				If $iCScore >= 50 Then
					$sSuspOut &= $sWavName & " | score=" & $iCScore & " | " & $sCStatus & " | " & $sCReason & " | dur=" & StringFormat("%.1fs", Number($sCDur)) & " | cps=" & $sCCps & @CRLF
					$sSuspOut &= "  REF: " & $sRefNorm & @CRLF
					$sSuspOut &= "  ASR: " & $sCWhisp & @CRLF & @CRLF
				EndIf
				ContinueLoop
			EndIf
		EndIf

		; 2. Уровень 0: аудио-метрики (длительность, громкость, тишина, клиппинг, CPS)
		Local $fDur = 0.0, $fMeanDb = -20.0, $fMaxDb = -3.0, $fMaxSil = 0.0, $fSilTotal = 0.0
		_QcAnalyzeAudio($sWavPath, $fDur, $fMeanDb, $fMaxDb, $fMaxSil, $fSilTotal)

		Local $fCps = ($fDur > 0.1) ? ($iRefChars / $fDur) : 0.0
		Local $iScore0 = 0
		Local $sReasons = ""

		If $fDur < 0.35 Or $fMeanDb <= -45.0 Then
			$iScore0 += 30
			$sReasons = _QcAddReason($sReasons, "empty_audio")
		Else
			If $fMaxDb >= -0.1 Then
				$iScore0 += 10
				$sReasons = _QcAddReason($sReasons, "clip")
			EndIf
			If $fMaxSil >= 2.5 Or ($fDur > 3.0 And ($fSilTotal / $fDur) > 0.45) Then
				$iScore0 += 15
				$sReasons = _QcAddReason($sReasons, "silence")
			EndIf
			If $iRefChars >= 25 And $sRefSource <> "none" Then
				Local $fCpsHi = $bFallback ? 33.8 : 26.0
				Local $fCpsLo = $bFallback ? 3.5 : 5.0
				If $fCps > $fCpsHi Or $fCps < $fCpsLo Then
					$iScore0 += 15
					$sReasons = _QcAddReason($sReasons, "cps")
				EndIf
			EndIf
		EndIf
		If $iScore0 > 30 Then $iScore0 = 30

		; 3. Уровень 1: распознавание Whisper CPU
		Local $sWhispRaw = _QcRunWhisper($sWavPath, $sTmpDir & "\" & $sBase)
		If $g_bStopRequested Then ExitLoop

		Local $sWhispNorm = _QcNormalizeText($sWhispRaw, False)
		Local $iScore1 = 0

		; 3a. Главный триггер: утечка текста референса голоса (ref_leak)
		Local $sLeakPhrase = _QcCheckRefLeak($sWhispNorm, $sRefNorm, $aRef3Grams, $aRef4Grams)
		If $sLeakPhrase <> "" Then
			Local $iLeakWords = UBound(StringSplit($sLeakPhrase, " ", 2))
			$iScore1 += ($iLeakWords >= 4) ? 55 : 45
			$sReasons = _QcAddReason($sReasons, "ref_leak")
		EndIf

		; 3b. Сверка с эталоном (с поправкой на короткие реплики и +30% для chunks\)
		If $sRefNorm <> "" Then
			Local $iMisPts = _QcCalcMismatchScore($sRefNorm, $sWhispNorm, $bFallback)
			If $iMisPts > 0 Then
				$iScore1 += $iMisPts
				$sReasons = _QcAddReason($sReasons, "mismatch")
			EndIf
		EndIf

		; 3c. Галлюцинации Whisper
		If _QcCheckHallucination($sRefNorm, $sWhispNorm) Then
			$iScore1 += 25
			$sReasons = _QcAddReason($sReasons, "hallucination")
		EndIf

		; 3d. Детектор зацикливания целых фраз/реплик (повтор 4+ слов подряд)
		Local $sLoopPhrase = _QcCheckRepetitionLoop($sRefNorm, $sWhispNorm)
		If $sLoopPhrase <> "" Then
			$iScore1 += 50
			$sReasons = _QcAddReason($sReasons, "repeat_loop")
			_Log("QC [repeat_loop] " & $sWavName & ': повтор фразы "' & $sLoopPhrase & '"')
		EndIf

		If $iScore1 > 70 Then $iScore1 = 70
		Local $iTotalScore = $iScore0 + $iScore1
		If $iTotalScore > 100 Then $iTotalScore = 100

		Local $sStatus = "OK"
		If $iTotalScore >= 80 Then
			$sStatus = "BAD"
			$iBadCnt += 1
		ElseIf $iTotalScore >= 50 Then
			$sStatus = "REVIEW"
			$iRevCnt += 1
		Else
			$iOkCnt += 1
		EndIf

		If $sReasons = "" Then $sReasons = "-"
		Local $sDurFmt = StringFormat("%.2f", $fDur)
		Local $sCpsFmt = StringFormat("%.1f", $fCps)

		$sCsvOut &= _CsvEscape($sWavName) & "," & $iTotalScore & "," & $sStatus & "," & _CsvEscape($sReasons) & "," & _
				$sDurFmt & "," & $sCpsFmt & "," & $sRefSource & "," & _
				_CsvEscape($sRefNorm) & "," & _CsvEscape($sWhispNorm) & @CRLF

		If $bUseCache Then
			$oQcCache.Item($sCacheKey) = _CsvEscape($sWavName) & "," & $iWavSize & "," & $iTotalScore & "," & $sStatus & "," & _CsvEscape($sReasons) & "," & _
					$sDurFmt & "," & $sCpsFmt & "," & $sRefSource & "," & _CsvEscape($sRefNorm) & "," & _CsvEscape($sWhispNorm)
		EndIf
		$iCheckedNew += 1

		If $iTotalScore >= 50 Then
			$sSuspOut &= $sWavName & " | score=" & $iTotalScore & " | " & $sStatus & " | " & $sReasons & " | dur=" & StringFormat("%.1fs", $fDur) & " | cps=" & $sCpsFmt & @CRLF
			$sSuspOut &= "  REF: " & $sRefNorm & @CRLF
			$sSuspOut &= "  ASR: " & $sWhispNorm & @CRLF & @CRLF
			_Log("QC [" & $sStatus & " " & $iTotalScore & "] " & $sWavName & " (" & $sReasons & ")")
		EndIf
	Next

	_PreventSleep(False)
	DirRemove($sTmpDir, 1)

	; Сохраняем кэш QC (в том числе при досрочной остановке, чтобы не терять прогресс)
	If $bUseCache And $iCheckedNew > 0 Then
		Local $sCacheOut = "File,Size,Score,Status,Reasons,Duration,CPS,Source,RefText,WhisperText" & @CRLF
		Local $aKeys = $oQcCache.Keys()
		For $k = 0 To UBound($aKeys) - 1
			$sCacheOut &= $oQcCache.Item($aKeys[$k]) & @CRLF
		Next
		_WriteUtf8Bom($sCacheFile, $sCacheOut)
	EndIf

	If Not $g_bStopRequested Then
		_WriteUtf8Bom($sCsvFile, $sCsvOut)
		_WriteUtf8NoBom($sSuspFile, ($sSuspOut <> "") ? $sSuspOut : "Подозрительных файлов (score >= 50) не обнаружено.")
		_Log("QC итог: всего " & $iTotal & " (из кэша: " & $iCachedCnt & ", проверено заново: " & $iCheckedNew & ") | OK: " & $iOkCnt & " | REVIEW (50+): " & $iRevCnt & " | BAD (80+): " & $iBadCnt)
		_Log("QC отчеты сохранены: qc_report.csv и qc_suspects.txt")
	EndIf

	Return (Not $g_bStopRequested)
EndFunc

Func _QcAddReason($sList, $sReason)
	If $sList = "" Then Return $sReason
	If StringInStr("|" & StringReplace($sList, ";", "|") & "|", "|" & $sReason & "|") > 0 Then Return $sList
	Return $sList & ";" & $sReason
EndFunc

Func _QcNormalizeText($sText, $bStripTags = True)
	If $sText = "" Then Return ""
	If $bStripTags Then
		$sText = StringReplace($sText, "[[SEC_TITLE]]", " ")
		$sText = StringRegExpReplace($sText, "~?\[[^\]]*\]", " ")
		$sText = StringRegExpReplace($sText, "<[^>]*>", " ")
	EndIf
	$sText = StringLower($sText)
	$sText = StringReplace($sText, "ё", "е")
	$sText = StringRegExpReplace($sText, "[^a-zа-я0-9]+", " ")
	Return StringStripWS(StringRegExpReplace($sText, "\s+", " "), 3)
EndFunc

Func _QcLoadVoiceRefNgrams(ByRef $a3Grams, ByRef $a4Grams)
	Dim $a3Grams[0]
	Dim $a4Grams[0]
	Local $aTxts = _FileListToArray($g_sVoicesDir, "*.txt", $FLTA_FILES)
	If @error Or Not IsArray($aTxts) Then Return

	For $i = 1 To $aTxts[0]
		Local $sRaw = _ReadTextAutoEncoding($g_sVoicesDir & "\" & $aTxts[$i])
		Local $sNorm = _QcNormalizeText($sRaw, True)
		If $sNorm = "" Then ContinueLoop

		Local $aW = StringSplit($sNorm, " ", 2)
		Local $iN = UBound($aW)
		For $k = 0 To $iN - 3
			Local $s3 = $aW[$k] & " " & $aW[$k + 1] & " " & $aW[$k + 2]
			If StringLen($s3) >= 10 Then _AddUniqueToken($a3Grams, $s3)
			If $k <= $iN - 4 Then
				Local $s4 = $s3 & " " & $aW[$k + 3]
				If StringLen($s4) >= 14 Then _AddUniqueToken($a4Grams, $s4)
			EndIf
		Next
	Next
EndFunc

Func _QcCheckRefLeak($sWhispNorm, $sRefNorm, ByRef $a3Grams, ByRef $a4Grams)
	If $sWhispNorm = "" Then Return ""
	Local $sPadW = " " & $sWhispNorm & " "
	Local $sPadR = " " & $sRefNorm & " "

	; Сначала проверяем 4-граммы (самый надежный маркер)
	For $i = 0 To UBound($a4Grams) - 1
		Local $sG4 = " " & $a4Grams[$i] & " "
		If StringInStr($sPadW, $sG4) > 0 And StringInStr($sPadR, $sG4) = 0 Then
			Return $a4Grams[$i]
		EndIf
	Next

	; Затем 3-граммы
	For $i = 0 To UBound($a3Grams) - 1
		Local $sG3 = " " & $a3Grams[$i] & " "
		If StringInStr($sPadW, $sG3) > 0 And StringInStr($sPadR, $sG3) = 0 Then
			Return $a3Grams[$i]
		EndIf
	Next

	Return ""
EndFunc

Func _QcCalcMismatchScore($sRefNorm, $sWhispNorm, $bFallback = False)
	Local $aRef = StringSplit($sRefNorm, " ", 2)
	Local $iRefN = UBound($aRef)
	If $iRefN = 0 Then Return 0

	If $sWhispNorm = "" Then Return 40

	Local $aHyp = StringSplit($sWhispNorm, " ", 2)
	Local $iHypN = UBound($aHyp)

	; Считаем совпадения слов (с мягким сравнением основы для длинных русских слов)
	Local $aHypUsed[$iHypN]
	For $h = 0 To $iHypN - 1
		$aHypUsed[$h] = False
	Next

	Local $iMatched = 0
	For $r = 0 To $iRefN - 1
		Local $sRW = $aRef[$r]
		Local $iRLen = StringLen($sRW)
		Local $sRStem = ($iRLen >= 5) ? StringLeft($sRW, $iRLen - 2) : $sRW

		For $h = 0 To $iHypN - 1
			If $aHypUsed[$h] Then ContinueLoop
			Local $sHW = $aHyp[$h]
			If $sRW = $sHW Or ($iRLen >= 5 And StringLen($sHW) >= 4 And StringLeft($sHW, StringLen($sRStem)) = $sRStem) Then
				$aHypUsed[$h] = True
				$iMatched += 1
				ExitLoop
			EndIf
		Next
	Next

	Local $fRecall = $iMatched / $iRefN
	Local $fPrec = ($iHypN > 0) ? ($iMatched / $iHypN) : 0.0
	Local $fF1 = (($fRecall + $fPrec) > 0) ? (2.0 * $fRecall * $fPrec / ($fRecall + $fPrec)) : 0.0
	Local $fErr = 1.0 - $fF1

	; Поправка +30% допуска при сверке по chunks\ вместо tagged\
	If $bFallback Then $fErr = $fErr * 0.70

	; Поправка на короткие реплики (до 6 слов)
	Local $fThresh = ($iRefN <= 6) ? 0.55 : 0.32
	If $fErr <= $fThresh Then Return 0

	Local $iPts = Round((($fErr - $fThresh) / (1.0 - $fThresh)) * 40)
	If $iPts < 10 Then $iPts = 10
	If $iPts > 40 Then $iPts = 40
	Return $iPts
EndFunc

Func _QcCheckHallucination($sRefNorm, $sWhispNorm)
	If $sWhispNorm = "" Then Return False

	; 1. Классические фразы-галлюцинации Whisper (если их нет в эталоне)
	Local $aBadPhrases = ["субтитры сделал", "редактор субтитров", "подписывайтесь на канал", "продолжение следует", "dima torzok", "субтитры создавал"]
	For $p = 0 To UBound($aBadPhrases) - 1
		If StringInStr($sWhispNorm, $aBadPhrases[$p]) > 0 And StringInStr($sRefNorm, $aBadPhrases[$p]) = 0 Then
			Return True
		EndIf
	Next

	; 2. Зацикливание одного слова 4+ раза подряд (при отсутствии такого же в эталоне)
	Local $aRep = StringRegExp($sWhispNorm, "\b([а-яa-z0-9]{2,})(?:\s+\1){3,}\b", 1)
	If IsArray($aRep) And Not StringRegExp($sRefNorm, "\b" & $aRep[0] & "(?:\s+" & $aRep[0] & "){3,}\b") Then
		Return True
	EndIf

	; 3. Сильный перебор по длине (Whisper наговорил заметно больше эталона)
	If $sRefNorm <> "" Then
		Local $iRefW = UBound(StringSplit($sRefNorm, " ", 2))
		Local $iHypW = UBound(StringSplit($sWhispNorm, " ", 2))
		If $iRefW >= 5 And $iHypW > ($iRefW * 1.7 + 8) Then Return True
	EndIf

	Return False
EndFunc

Func _QcAnalyzeAudio($sWavPath, ByRef $fDur, ByRef $fMeanDb, ByRef $fMaxDb, ByRef $fMaxSil, ByRef $fSilTotal)
	$fDur = 0.0
	$fMeanDb = -20.0
	$fMaxDb = -3.0
	$fMaxSil = 0.0
	$fSilTotal = 0.0

	Local $sFfmpeg = $g_sBinDir & "\ffmpeg.exe"
	If Not FileExists($sFfmpeg) Then
		; Грубая оценка длительности для 44100 Hz 16-bit mono
		$fDur = FileGetSize($sWavPath) / 88200.0
		Return
	EndIf

	Local $sCmd = '"' & $sFfmpeg & '" -hide_banner -i "' & $sWavPath & '" -af "volumedetect,silencedetect=n=-45dB:d=1.2" -f null -'
	Local $iPid = Run($sCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
	If $iPid = 0 Then Return

	Local $sOut = ""
	Local $hT = TimerInit()
	While ProcessExists($iPid)
		$sOut &= StdoutRead($iPid)
		If TimerDiff($hT) > 15000 Then
			ProcessClose($iPid)
			ExitLoop
		EndIf
		Sleep(10)
	WEnd
	$sOut &= StdoutRead($iPid)

	Local $aDur = StringRegExp($sOut, "Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", 1)
	If IsArray($aDur) Then
		$fDur = Number($aDur[0]) * 3600 + Number($aDur[1]) * 60 + Number($aDur[2])
	Else
		$fDur = FileGetSize($sWavPath) / 88200.0
	EndIf

	Local $aMean = StringRegExp($sOut, "mean_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", 1)
	If IsArray($aMean) Then $fMeanDb = Number($aMean[0])

	Local $aMax = StringRegExp($sOut, "max_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", 1)
	If IsArray($aMax) Then $fMaxDb = Number($aMax[0])

	Local $aSils = StringRegExp($sOut, "silence_duration:\s*(\d+(?:\.\d+)?)", 3)
	If IsArray($aSils) Then
		For $s = 0 To UBound($aSils) - 1
			Local $fV = Number($aSils[$s])
			$fSilTotal += $fV
			If $fV > $fMaxSil Then $fMaxSil = $fV
		Next
	EndIf
EndFunc

Func _QcRunWhisper($sWavPath, $sOutPrefix)
	Local $sOutTxt = $sOutPrefix & ".txt"
	If FileExists($sOutTxt) Then FileDelete($sOutTxt)

	Local $sCmd = '"' & $g_sWhisperExe & '" -m "' & $g_sWhisperModel & '" -f "' & $sWavPath & '" -nf -l ru -t ' & $g_iWhisperThreads & ' -nt -np -otxt -of "' & $sOutPrefix & '"'
	$g_iRunningPid = Run($sCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
	If $g_iRunningPid = 0 Then
		_Log("ОШИБКА (QC): не удалось запустить whisper-cli.exe")
		Return ""
	EndIf

	Local $hT = TimerInit()
	While ProcessExists($g_iRunningPid)
		Switch GUIGetMsg()
			Case $GUI_EVENT_CLOSE
				$g_bStopRequested = True
				_PreventSleep(False)
				RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
				_SaveSettings()
				Exit
			Case $idBtnStop
				$g_bStopRequested = True
				RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
				ExitLoop
		EndSwitch

		If TimerDiff($hT) > 120000 Then
			RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
			_Log("ВНИМАНИЕ (QC): таймаут whisper-cli на файле " & StringRegExpReplace($sWavPath, "^.*\\", ""))
			ExitLoop
		EndIf
		Sleep(20)
	WEnd
	$g_iRunningPid = 0

	If $g_bStopRequested Or Not FileExists($sOutTxt) Then Return ""

	Local $sText = StringStripWS(_ReadTextAutoEncoding($sOutTxt), 3)
	FileDelete($sOutTxt)
	Return $sText
EndFunc

Func _CsvEscape($sVal)
	$sVal = StringReplace($sVal, @CRLF, " ")
	$sVal = StringReplace($sVal, @CR, " ")
	$sVal = StringReplace($sVal, @LF, " ")
	$sVal = StringReplace($sVal, '"', '""')
	Return '"' & $sVal & '"'
EndFunc

Func _ParseCsvLine($sLine)
	Local $aCols[0]
	Local $iLen = StringLen($sLine)
	Local $iPos = 1
	Local $bInQ = False
	Local $sCur = ""

	While $iPos <= $iLen
		Local $c = StringMid($sLine, $iPos, 1)
		If $bInQ Then
			If $c = '"' Then
				If $iPos < $iLen And StringMid($sLine, $iPos + 1, 1) = '"' Then
					$sCur &= '"'
					$iPos += 1
				Else
					$bInQ = False
				EndIf
			Else
				$sCur &= $c
			EndIf
		Else
			If $c = '"' Then
				$bInQ = True
			ElseIf $c = ',' Then
				_ArrayAdd($aCols, $sCur, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
				$sCur = ""
			Else
				$sCur &= $c
			EndIf
		EndIf
		$iPos += 1
	WEnd
	_ArrayAdd($aCols, $sCur, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
	Return $aCols
EndFunc

; =========================================================
; ОКНО РАЗБОРА ОТЧЕТА QC (ПРОСЛУШИВАНИЕ И УДАЛЕНИЕ БРАКА)
; =========================================================

Func _OpenQcReportDialog()
	Local $sProjDir = _ResolveCurrentProjectDir()
	If $sProjDir = "" Then
		MsgBox(48, "Отчет QC", "Сначала загрузите проект через «Проекты...» или выберите книгу.", 0, $hGUI)
		Return
	EndIf

	Local $sCsvFile = $sProjDir & "\qc_report.csv"
	If Not FileExists($sCsvFile) Then
		MsgBox(48, "Отчет QC", "Отчет qc_report.csv не найден в проекте." & @CRLF & "Сначала запустите «ПРОВЕРКА QC».", 0, $hGUI)
		Return
	EndIf

	; Загружаем строки CSV в массив [i][0..8]
	Local $sRawCsv = _ReadTextAutoEncoding($sCsvFile)
	Local $aLines = StringSplit(StringReplace($sRawCsv, @CR, ""), @LF, 2)
	Local $aRows[0][9]
	Local $iBadAll = 0, $iRevAll = 0, $iOkAll = 0

	For $i = 1 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Then ContinueLoop
		Local $aC = _ParseCsvLine($sL)
		If UBound($aC) < 9 Then ContinueLoop

		Local $iIdx = UBound($aRows)
		ReDim $aRows[$iIdx + 1][9]
		For $c = 0 To 8
			$aRows[$iIdx][$c] = $aC[$c]
		Next

		If $aC[2] = "BAD" Then
			$iBadAll += 1
		ElseIf $aC[2] = "REVIEW" Then
			$iRevAll += 1
		Else
			$iOkAll += 1
		EndIf
	Next

	Local $sWavDir = $sProjDir & "\wav"

	GUISetState(@SW_DISABLE, $hGUI)
	Local $hDlg = GUICreate("Разбор отчета QC - " & StringRegExpReplace($sProjDir, "^.*\\", ""), 860, 540, -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU), -1, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
	GUISetFont(9, 400, 0, "Segoe UI")

	Local $idChkOnlySusp = GUICtrlCreateCheckbox("Только подозрительные (score 50+)", 12, 10, 240, 20)
	GUICtrlSetState($idChkOnlySusp, $GUI_CHECKED)
	Local $idLblQcSum = GUICtrlCreateLabel("Всего: " & UBound($aRows) & "  |  BAD (80+): " & $iBadAll & "  |  REVIEW (50+): " & $iRevAll & "  |  OK: " & $iOkAll, 268, 12, 580, 18)
	GUICtrlSetFont($idLblQcSum, 9, 600, 0, "Segoe UI")

	Local $idLV = GUICtrlCreateListView("Файл|Балл|Статус|Причины|Эталон / Whisper", 12, 36, 836, 256, _
			BitOR($LVS_REPORT, $LVS_SINGLESEL, $LVS_SHOWSELALWAYS))
	_GUICtrlListView_SetExtendedListViewStyle($idLV, BitOR($LVS_EX_FULLROWSELECT, $LVS_EX_GRIDLINES))
	_GUICtrlListView_SetColumnWidth($idLV, 0, 95)
	_GUICtrlListView_SetColumnWidth($idLV, 1, 48)
	_GUICtrlListView_SetColumnWidth($idLV, 2, 72)
	_GUICtrlListView_SetColumnWidth($idLV, 3, 165)
	_GUICtrlListView_SetColumnWidth($idLV, 4, 434)

	GUICtrlCreateLabel("Эталон (очищенный):", 12, 300, 412, 18)
	Local $idEditRef = GUICtrlCreateEdit("", 12, 320, 412, 164, BitOR($ES_READONLY, $WS_VSCROLL, $ES_MULTILINE))
	GUICtrlSetFont($idEditRef, 9, 400, 0, "Segoe UI")

	GUICtrlCreateLabel("Распознано Whisper:", 436, 300, 412, 18)
	Local $idEditAsr = GUICtrlCreateEdit("", 436, 320, 412, 164, BitOR($ES_READONLY, $WS_VSCROLL, $ES_MULTILINE))
	GUICtrlSetFont($idEditAsr, 9, 400, 0, "Segoe UI")

	Local $idBtnPlay    = GUICtrlCreateButton("Прослушать", 12, 496, 120, 32)
	Local $idBtnDelOne  = GUICtrlCreateButton("Удалить WAV", 140, 496, 120, 32)
	Local $idBtnDelBad  = GUICtrlCreateButton("Удалить все BAD (80+)", 268, 496, 170, 32)
	Local $idBtnOpenCsv = GUICtrlCreateButton("Открыть CSV", 446, 496, 110, 32)
	Local $idBtnClose   = GUICtrlCreateButton("Закрыть", 752, 496, 96, 32)
	GUICtrlSetFont($idBtnPlay, 9, 700, 0, "Segoe UI")

	Local $aMapIdx[0]
	_QcFillReportList($idLV, $aRows, $sWavDir, True, $aMapIdx)

	Local $iLastSel = -1
	Local $bPlaying = False

	GUISetState(@SW_SHOW, $hDlg)

	While 1
		Local $iMsg = GUIGetMsg()
		Switch $iMsg
			Case $GUI_EVENT_CLOSE, $idBtnClose
				SoundPlay("")
				ExitLoop

			Case $idChkOnlySusp
				SoundPlay("")
				$bPlaying = False
				GUICtrlSetData($idBtnPlay, "Прослушать")
				Local $bOnly = (BitAND(GUICtrlRead($idChkOnlySusp), $GUI_CHECKED) = $GUI_CHECKED)
				_QcFillReportList($idLV, $aRows, $sWavDir, $bOnly, $aMapIdx)
				$iLastSel = -1
				GUICtrlSetData($idEditRef, "")
				GUICtrlSetData($idEditAsr, "")

			Case $idBtnPlay
				Local $iSel = _GUICtrlListView_GetNextItem($idLV)
				If $bPlaying Then
					SoundPlay("")
					$bPlaying = False
					GUICtrlSetData($idBtnPlay, "Прослушать")
				ElseIf $iSel >= 0 And $iSel < UBound($aMapIdx) Then
					Local $iRow = $aMapIdx[$iSel]
					Local $sWPath = $sWavDir & "\" & $aRows[$iRow][0]
					If FileExists($sWPath) Then
						SoundPlay($sWPath, 0)
						$bPlaying = True
						GUICtrlSetData($idBtnPlay, "Стоп звук")
					Else
						MsgBox(48, "Прослушивание", "Файл уже удален: " & $aRows[$iRow][0], 0, $hDlg)
					EndIf
				EndIf

			Case $idBtnDelOne
				Local $iSel = _GUICtrlListView_GetNextItem($idLV)
				If $iSel < 0 Or $iSel >= UBound($aMapIdx) Then ContinueLoop
				Local $iRow = $aMapIdx[$iSel]
				Local $sWName = $aRows[$iRow][0]
				Local $sWPath = $sWavDir & "\" & $sWName
				SoundPlay("")
				$bPlaying = False
				GUICtrlSetData($idBtnPlay, "Прослушать")
				If FileExists($sWPath) Then
					If FileDelete($sWPath) Then
						_Log("QC: удален бракованный WAV: " & $sWName)
						_GUICtrlListView_SetItemText($idLV, $iSel, "УДАЛЕН", 2)
					Else
						MsgBox(16, "Удаление", "Не удалось удалить файл: " & $sWName, 0, $hDlg)
					EndIf
				EndIf

			Case $idBtnDelBad
				SoundPlay("")
				$bPlaying = False
				GUICtrlSetData($idBtnPlay, "Прослушать")
				Local $iToDel = 0
				For $r = 0 To UBound($aRows) - 1
					If $aRows[$r][2] = "BAD" And FileExists($sWavDir & "\" & $aRows[$r][0]) Then $iToDel += 1
				Next
				If $iToDel = 0 Then
					MsgBox(64, "Удаление BAD", "Нет существующих WAV со статусом BAD (80+).", 0, $hDlg)
					ContinueLoop
				EndIf
				Local $iAsk = MsgBox(36, "Удаление BAD", "Удалить все WAV-файлы со статусом BAD (80+): " & $iToDel & " шт.?" & @CRLF & "При следующем запуске «ОЗВУЧИТЬ» (с пропуском готовых) они перегенерируются.", 0, $hDlg)
				If $iAsk = 6 Then
					Local $iDeleted = 0
					For $r = 0 To UBound($aRows) - 1
						If $aRows[$r][2] = "BAD" Then
							Local $sP = $sWavDir & "\" & $aRows[$r][0]
							If FileExists($sP) And FileDelete($sP) Then $iDeleted += 1
						EndIf
					Next
					_Log("QC: массово удалено BAD WAV-файлов: " & $iDeleted)
					Local $bOnly2 = (BitAND(GUICtrlRead($idChkOnlySusp), $GUI_CHECKED) = $GUI_CHECKED)
					_QcFillReportList($idLV, $aRows, $sWavDir, $bOnly2, $aMapIdx)
					$iLastSel = -1
				EndIf

			Case $idBtnOpenCsv
				ShellExecute($sCsvFile)
		EndSwitch

		; Обновление полей сверки при смене выбранной строки
		Local $iCurSel = _GUICtrlListView_GetNextItem($idLV)
		If $iCurSel <> $iLastSel Then
			$iLastSel = $iCurSel
			If $bPlaying Then
				SoundPlay("")
				$bPlaying = False
				GUICtrlSetData($idBtnPlay, "Прослушать")
			EndIf
			If $iCurSel >= 0 And $iCurSel < UBound($aMapIdx) Then
				Local $iRowIdx = $aMapIdx[$iCurSel]
				GUICtrlSetData($idEditRef, $aRows[$iRowIdx][7])
				GUICtrlSetData($idEditAsr, $aRows[$iRowIdx][8])
			Else
				GUICtrlSetData($idEditRef, "")
				GUICtrlSetData($idEditAsr, "")
			EndIf
		EndIf
	WEnd

	SoundPlay("")
	GUIDelete($hDlg)
	GUISetState(@SW_ENABLE, $hGUI)
	WinActivate($hGUI)
EndFunc

Func _QcFillReportList($idLV, ByRef $aRows, $sWavDir, $bOnlySusp, ByRef $aMapIdx)
	_GUICtrlListView_DeleteAllItems($idLV)
	Dim $aMapIdx[0]

	For $i = 0 To UBound($aRows) - 1
		Local $iScore = Number($aRows[$i][1])
		If $bOnlySusp And $iScore < 50 Then ContinueLoop

		Local $sStat = $aRows[$i][2]
		If Not FileExists($sWavDir & "\" & $aRows[$i][0]) Then $sStat = "УДАЛЕН"

		Local $sPreview = StringLeft($aRows[$i][7], 55) & "  //  " & StringLeft($aRows[$i][8], 55)
		Local $sLine = $aRows[$i][0] & "|" & $aRows[$i][1] & "|" & $sStat & "|" & $aRows[$i][3] & "|" & $sPreview
		GUICtrlCreateListViewItem($sLine, $idLV)
		_ArrayAdd($aMapIdx, $i)
	Next
EndFunc

Func _PreventSleep($bEnable = True)
	Local Const $ES_CONTINUOUS      = 0x80000000
	Local Const $ES_SYSTEM_REQUIRED = 0x00000001
	Local $iFlags = $bEnable ? BitOR($ES_CONTINUOUS, $ES_SYSTEM_REQUIRED) : $ES_CONTINUOUS
	DllCall("kernel32.dll", "dword", "SetThreadExecutionState", "dword", $iFlags)
EndFunc

; =========================================================
; ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ v12 (ТАЙМЕР, ВАЛИДАЦИЯ LLM, QC LOOP)
; =========================================================

Func _FormatDuration($iSec)
	If $iSec < 0 Then $iSec = 0
	Local $iH = Int($iSec / 3600)
	Local $iM = Int(Mod($iSec, 3600) / 60)
	Local $iS = Int(Mod($iSec, 60))
	If $iH > 0 Then
		Return StringFormat("%02d:%02d:%02d", $iH, $iM, $iS)
	Else
		Return StringFormat("%02d:%02d", $iM, $iS)
	EndIf
EndFunc

Func _UpdateProgressTimer($hStartTimer, $iDoneInRun, $iTotalInRun)
	If $hStartTimer = 0 Then
		GUICtrlSetData($idLblTimer, "")
		Return
	EndIf
	Local $iElapsed = Int(TimerDiff($hStartTimer) / 1000)
	If $iDoneInRun > 0 And $iTotalInRun > $iDoneInRun Then
		Local $iRem = Int(($iElapsed / $iDoneInRun) * ($iTotalInRun - $iDoneInRun))
		GUICtrlSetData($idLblTimer, "Прошло: " & _FormatDuration($iElapsed) & " | Осталось: ~" & _FormatDuration($iRem))
	ElseIf $iTotalInRun > 0 And $iDoneInRun >= $iTotalInRun Then
		GUICtrlSetData($idLblTimer, "Прошло: " & _FormatDuration($iElapsed) & " | Осталось: 00:00")
	Else
		GUICtrlSetData($idLblTimer, "Прошло: " & _FormatDuration($iElapsed) & " | Осталось: расчет...")
	EndIf
EndFunc

; Автопочинка очевидного обрыва скобки тега перед русским словом:
; например "[warm, expressive storytelling Молодая японка" -> "[warm, expressive storytelling] Молодая японка"
Func _RepairLlmTags($sText, ByRef $iFixedOut)
	$iFixedOut = 0
	Local $sOut = StringRegExpReplace($sText, "\[([A-Za-z][A-Za-z0-9,\s\-]{2,85}?)\s+([А-ЯЁа-яё«\x22\(])", "[$1] $2")
	$iFixedOut = @extended
	Return $sOut
EndFunc

; Строгая валидация тегов: баланс скобок [ ], отсутствие вложенности, пустых тегов и кириллицы внутри тега
Func _ValidateLlmTags($sText, ByRef $sErrOut)
	$sErrOut = ""
	Local $sNorm = StringReplace(StringReplace($sText, @CRLF, @LF), @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)

	For $i = 0 To UBound($aLines) - 1
		Local $sL = $aLines[$i]
		Local $iLen = StringLen($sL)
		Local $iDepth = 0
		Local $sTagBuf = ""

		For $p = 1 To $iLen
			Local $ch = StringMid($sL, $p, 1)
			If $ch = "[" Then
				If $iDepth > 0 Then
					$sErrOut = "вложенная скобка [ в строке " & ($i + 1)
					Return False
				EndIf
				$iDepth = 1
				$sTagBuf = ""
			ElseIf $ch = "]" Then
				If $iDepth <= 0 Then
					$sErrOut = "лишняя закрывающая скобка ] в строке " & ($i + 1)
					Return False
				EndIf
				$iDepth = 0
				Local $sTrimTag = StringStripWS($sTagBuf, 3)
				If $sTrimTag = "" Then
					$sErrOut = "пустой тег [] в строке " & ($i + 1)
					Return False
				EndIf
				If StringRegExp($sTrimTag, "[А-Яа-яЁё]") Then
					$sErrOut = "кириллица внутри тега [" & StringLeft($sTrimTag, 30) & "] в строке " & ($i + 1)
					Return False
				EndIf
				If StringLen($sTrimTag) > 120 Then
					$sErrOut = "слишком длинный тег в строке " & ($i + 1)
					Return False
				EndIf
			ElseIf $iDepth > 0 Then
				$sTagBuf &= $ch
			EndIf
		Next

		If $iDepth <> 0 Then
			$sErrOut = "незакрытая скобка [ в строке " & ($i + 1)
			Return False
		EndIf
	Next

	Return True
EndFunc

; Аварийная зачистка неисправленных битых скобок, чтобы Drama 3 не читала служебный тег вслух
Func _StripBrokenTagsFallback($sText)
	Local $sNorm = StringReplace(StringReplace($sText, @CRLF, @LF), @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)
	Local $sRes = ""

	For $i = 0 To UBound($aLines) - 1
		Local $sL = $aLines[$i]
		; Удаляем теги, внутри которых затесалась кириллица
		$sL = StringRegExpReplace($sL, "\[([^\]]*[А-Яа-яЁё][^\]]*)\]", "$1")
		; Если осталась незакрытая [ - пробуем удалить английский префикс после нее
		If StringInStr($sL, "[") > 0 Then
			Local $iOpen = 0, $iClose = 0
			StringReplace($sL, "[", "[")
			$iOpen = @extended
			StringReplace($sL, "]", "]")
			$iClose = @extended
			If $iOpen <> $iClose Then
				$sL = StringRegExpReplace($sL, "\[[A-Za-z0-9,\s\-]+", "")
				$sL = StringReplace(StringReplace($sL, "[", ""), "]", "")
			EndIf
		EndIf
		If $i > 0 Then $sRes &= @CRLF
		$sRes &= $sL
	Next

	Return $sRes
EndFunc

; Сверка слов ответа LLM с оригиналом (защита от мутаций вроде «Некоторое» -> «Некоятое»)
Func _CheckLlmWordFidelity($sOrigText, $sTaggedText, ByRef $sMissingOut)
	$sMissingOut = ""
	Local $sCleanTag = StringRegExpReplace($sTaggedText, "~?\[[^\]]*\]|<[^>]*>", " ")

	Local $sOrigNorm = StringReplace(StringLower($sOrigText), "ё", "е")
	Local $sTagNorm  = StringReplace(StringLower($sCleanTag), "ё", "е")

	Local $aOrigWords = StringRegExp($sOrigNorm, "[а-я]{4,}", 3)
	If @error Or Not IsArray($aOrigWords) Then Return 0

	Local $aTagWords = StringRegExp($sTagNorm, "[а-я]{4,}", 3)
	Local $oTagDict = ObjCreate("Scripting.Dictionary")
	If Not IsObj($oTagDict) Then Return 0

	If IsArray($aTagWords) Then
		For $j = 0 To UBound($aTagWords) - 1
			Local $sW = $aTagWords[$j]
			If $oTagDict.Exists($sW) Then
				$oTagDict.Item($sW) = $oTagDict.Item($sW) + 1
			Else
				$oTagDict.Item($sW) = 1
			EndIf
		Next
	EndIf

	Local $iMissing = 0
	For $i = 0 To UBound($aOrigWords) - 1
		Local $sOW = $aOrigWords[$i]
		; Пропускаем частые сокращения, которые LLM законно раскрывает в полные слова
		If StringRegExp($sOW, "^(млрд|тысяч|копеек|рублей)$") Then ContinueLoop
		If $oTagDict.Exists($sOW) And $oTagDict.Item($sOW) > 0 Then
			$oTagDict.Item($sOW) = $oTagDict.Item($sOW) - 1
		Else
			$iMissing += 1
			If $iMissing <= 5 Then
				If $sMissingOut <> "" Then $sMissingOut &= ", "
				$sMissingOut &= $sOW
			EndIf
		EndIf
	Next

	Return $iMissing
EndFunc

; Детектор зацикливания фраз/реплик в расшифровке Whisper (повтор цепочки из 4+ слов)
Func _QcCheckRepetitionLoop($sRefNorm, $sWhispNorm)
	If $sWhispNorm = "" Then Return ""
	Local $aW = StringSplit($sWhispNorm, " ", 2)
	Local $iN = UBound($aW)
	If $iN < 8 Then Return ""

	Local $iWin = 4
	For $i = 0 To $iN - ($iWin * 2)
		Local $sPhrase = $aW[$i] & " " & $aW[$i + 1] & " " & $aW[$i + 2] & " " & $aW[$i + 3]
		If StringLen($sPhrase) < 16 Then ContinueLoop

		; Ищем повтор той же 4-граммы на расстоянии от 4 до 36 слов
		Local $iMaxJ = $i + 36
		If $iMaxJ > ($iN - $iWin) Then $iMaxJ = $iN - $iWin

		For $j = $i + $iWin To $iMaxJ
			If $aW[$j] = $aW[$i] And $aW[$j + 1] = $aW[$i + 1] And $aW[$j + 2] = $aW[$i + 2] And $aW[$j + 3] = $aW[$i + 3] Then
				; Сверяем, не повторялась ли эта же фраза столько же раз в самом исходнике
				Local $iHypCnt = 0
				StringReplace(" " & $sWhispNorm & " ", " " & $sPhrase & " ", " ")
				$iHypCnt = @extended

				Local $iRefCnt = 0
				If $sRefNorm <> "" Then
					StringReplace(" " & $sRefNorm & " ", " " & $sPhrase & " ", " ")
					$iRefCnt = @extended
				EndIf

				If $iHypCnt > $iRefCnt Then
					; Расширяем найденную фразу для наглядного вывода в лог (до 8 слов)
					Local $iExt = $iWin
					While ($i + $iExt) < $j And ($j + $iExt) < $iN And $iExt < 8
						If $aW[$i + $iExt] <> $aW[$j + $iExt] Then ExitLoop
						$sPhrase &= " " & $aW[$i + $iExt]
						$iExt += 1
					WEnd
					Return $sPhrase
				EndIf
			EndIf
		Next
	Next

	Return ""
EndFunc
