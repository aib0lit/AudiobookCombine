#NoTrayIcon
#Region ;**** Directives created by AutoIt3Wrapper_GUI ****
#AutoIt3Wrapper_Icon=assets\microphone.ico
#AutoIt3Wrapper_UseX64=y
#AutoIt3Wrapper_Res_Description=AudiobookCombine v17 - Fish Audio Drama 3 + SRT
#AutoIt3Wrapper_Res_Fileversion=17.0.0.0
#AutoIt3Wrapper_Res_ProductName=AudiobookCombine
#AutoIt3Wrapper_Res_ProductVersion=17.0.0.0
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
#include <StructureConstants.au3>

Opt("GUIOnEventMode", 0)
OnAutoItExitRegister("_OnExitCleanup")

; === Системный DPI-скейлинг (100% / 125% / 150%+) ===
Global $g_fDpiScale = 1.0
_InitDpiScale()

Func _InitDpiScale()
	Local $sDpiOpt = StringStripWS(IniRead(@ScriptDir & "\settings.ini", "UI", "DpiScale", "1"), 3)
	If $sDpiOpt = "0" Then
		$g_fDpiScale = 1.0
		Return
	EndIf
	Local $aCtx = DllCall("user32.dll", "bool", "SetProcessDpiAwarenessContext", "ptr", Ptr(-4))
	If @error Or Not $aCtx[0] Then
		DllCall("user32.dll", "bool", "SetProcessDPIAware")
	EndIf
	Local $aDC = DllCall("user32.dll", "handle", "GetDC", "hwnd", 0)
	If Not @error And $aDC[0] <> 0 Then
		Local $aDpi = DllCall("gdi32.dll", "int", "GetDeviceCaps", "handle", $aDC[0], "int", 88) ; LOGPIXELSX
		DllCall("user32.dll", "int", "ReleaseDC", "hwnd", 0, "handle", $aDC[0])
		If Not @error And $aDpi[0] >= 96 Then
			$g_fDpiScale = $aDpi[0] / 96.0
		EndIf
	EndIf
	If $g_fDpiScale < 1.0 Then $g_fDpiScale = 1.0
EndFunc

Func _S($v)
	Return Int(Round($v * $g_fDpiScale))
EndFunc

; === Пути проекта ===
Global Const $g_sBaseDir           = @ScriptDir
Global Const $g_sAssetsDir         = $g_sBaseDir & "\assets"
Global Const $g_sBinDir            = $g_sBaseDir & "\Bin"
Global Const $g_sFfmpegExe         = $g_sBinDir & "\ffmpeg.exe"
Global Const $g_sFfprobeExe        = $g_sBinDir & "\ffprobe.exe"
Global Const $g_sLlamaExe          = $g_sBinDir & "\llama.cpp\llama-server.exe"
Global Const $g_sCrispAsrExe       = $g_sBinDir & "\CrispASR\crispasr.exe"
Global Const $g_sCrispVadModel     = $g_sBinDir & "\CrispASR\ggml-silero-v6.2.0.bin"
Global Const $g_sWhisperExe        = $g_sBinDir & "\whisper\whisper-cli.exe"
Global Const $g_sWhisperModel      = $g_sBinDir & "\whisper\ggml\ggml-base-q8_0.bin"
Global Const $g_iWhisperThreads    = 8
Global Const $g_sOnnxExe           = $g_sBinDir & "\onnx\onnx_analyze.exe"
Global Const $g_sOnnxGenderModel   = $g_sBinDir & "\onnx\gender.onnx"
Global Const $g_sOnnxEmotionModel  = $g_sBinDir & "\onnx\emotion.onnx"
Global Const $g_iOnnxThreads       = 8
Global Const $g_sModelsDir         = $g_sBaseDir & "\models"
Global Const $g_sVoicesDir         = $g_sBaseDir & "\voices"
Global Const $g_sPromptsDir        = $g_sBaseDir & "\prompts"
Global Const $g_sCharMapPromptFile = $g_sPromptsDir & "\character-map.txt"
Global Const $g_sPass1PromptFile   = $g_sPromptsDir & "\pass1_normalize.txt"
Global Const $g_sPass2PromptFile   = $g_sPromptsDir & "\pass2_roles.txt"
Global Const $g_sPass3PromptFile   = $g_sPromptsDir & "\pass3_emotions.txt"
Global Const $g_sEmotionsFile      = $g_sPromptsDir & "\emotions.txt"
Global Const $g_sSrtTransPromptFile = $g_sPromptsDir & "\srt_translate.txt"
Global Const $g_sSrtGlossPromptFile = $g_sPromptsDir & "\srt_glossary.txt"
Global Const $g_sSrtCompPromptFile  = $g_sPromptsDir & "\srt_compress.txt"
Global Const $g_sYoDictFile         = $g_sPromptsDir & "\yo_dict.txt"
Global Const $g_sDownloadIniFile    = $g_sModelsDir & "\download.ini"
Global Const $g_iQcSuspThreshold   = 30
Global Const $g_sOutputDir         = $g_sBaseDir & "\output"
Global Const $g_sAmbientStylesFile = $g_sPromptsDir & "\ambient_styles.ini"
Global Const $g_sStateFile         = $g_sBaseDir & "\combine.state"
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
Global $g_oYoDict                  = 0       ; кэш словаря ёфикации (Scripting.Dictionary)

; === Глобальные переменные ===
Global $g_iDetectedVramMB = 0
Global $g_iAutoCpuLayers  = 24
Global $g_sGpuName        = "Не определена"
Global $g_hBgBitmap960    = 0
Global $g_bStopRequested  = False
Global $g_iRunningPid     = 0
Global $g_iLlamaPid       = 0
Global $g_sActiveProjDir  = ""
Global $g_bSkipDone       = True
Global $g_sDramaModel     = ""
Global $g_sLlmModel       = ""
Global $g_sCrispAsrModel  = ""
Global $g_sAcePreset      = "Быстрый фон (Turbo Q8) | ~8 ГБ VRAM | ~5.4 ГБ | Быстро (8 шагов)"
Global $g_sAceDitModel    = ""
Global $g_sAceLmModel     = ""
Global $g_sAceEmbModel    = ""
Global $g_sSrtAsrLang     = "en"

; === Единая песочная палитра ===
Global Const $g_iClrSandBg      = 0xEFE4CE
Global Const $g_iClrSandBtn     = 0xD4B886
Global Const $g_iClrSandBtnStop = 0xD08A70
Global Const $g_iClrSandText    = 0x2B2118
Global Const $g_iClrSandSubText = 0x4A3C2C
Global Const $g_iClrSandInput   = 0xFAF5EA

; === Рабочие пороги и параметры SRT ===
Global Const $g_fSrtMaxAtempo      = 1.4
Global Const $g_iSrtMaxConsecShift = 3
Global Const $g_iSrtTransBatch     = 12
Global Const $g_fSrtTargetLufs     = -16.0
Global Const $g_fSrtTargetTp       = -1.5
Global Const $g_fSrtTargetLra      = 11.0
Global $g_fSrtDuckLevel            = 0.30 ; Читается из settings.ini ([SRT_Mix] DuckLevel)
Global $g_fSrtDuckHoldSec          = 0.50 ; Читается из settings.ini ([SRT_Mix] DuckHoldSec)
Global Const $g_fSrtLimiterLimit   = 0.95
Global Const $g_iSrtNonLatinMaxDel = 4
Global Const $g_sSrtOutSuffix      = "_ru"
Global Const $g_iSrtTimingGapMs    = 25
Global $g_iSrtVoiceoverDelayMs     = 250  ; Читается из settings.ini ([SRT_Mix] VoiceoverDelayMs)
Global Const $g_sSrtDefaultAsrLang   = "en"
Global Const $g_iSrtRetransMaxRetries = 2    ; лимит авто-доперевода строк без кириллицы
Global Const $g_iSrtMinorOverMs       = 150  ; порог мелкого шума перехлёста (мс)

; === Глобальные переменные боковой панели предпросмотра SRT ===
Global $g_hPrevGUI            = 0
Global $g_hPrevLV             = 0
Global $g_bPrevBusy           = False
Global $g_bPrevSyncingPos     = False
Global $g_bPrevHooksReg       = False
Global $g_iPrevMpvPid         = 0
Global $g_sPrevMpvPipe        = ""
Global $g_bPrevUseMpv         = False
Global $g_sPrevLoadedVideo    = ""
Global $g_iPrevVidCh          = 2
Global $g_hPrevFallbackBmp    = 0
Global $idPrevVidHost         = 0
Global $idPrevPicFallback     = 0
Global $idPrevBtnMix          = 0
Global $idPrevBtnOrig         = 0
Global $idPrevBtnWav          = 0
Global $idPrevBtnStop         = 0
Global $idPrevLblInfo         = 0
Global $idPrevLblIniInfo      = 0
Global $idPrevEdErr           = 0
Global $idPrevBtnErrRep       = 0
Global $g_sPrevErrText        = ""
Global $g_sPrevErrReportPath  = ""
Global $idPrevLV              = 0
Global $idPrevEdText          = 0
Global $idPrevCmbEmo          = 0
Global $idPrevBtnSaveTxt      = 0
Global $idPrevBtnGender       = 0
Global $idPrevBtnClearTxt     = 0
Global $idPrevBtnDelWav       = 0
Global $g_sPrevSrtPath        = ""
Global $g_sPrevVidPath        = ""
Global $g_sPrevProjDir        = ""
Global $g_sPrevWavDir         = ""
Global $g_aPrevBlocks[0][6]
Global $g_aPrevMeta[0][4]
Global $g_aPrevRowMap[0]
Global $g_iPrevCurBlk         = -1
Global $g_iPrevPendingSelRow  = -1
Global $g_bPrevPendingPlayMix = False
Global $g_bPrevPlaying        = False
Global $g_hPrevStopTimer      = 0
Global $g_iPrevStopAfterMs    = 0
Global $g_iPrevPingPong       = 0
Global $g_bDockHookReg        = False
Global $idPrevPicTimeline     = 0
Global $g_hPrevTlBaseBmp      = 0
Global $g_hPrevTlDisplayHBmp  = 0
Global $g_iPrevTlViewStartMs  = 0
Global $g_iPrevTlViewEndMs    = 5000
Global $g_dPrevWfPcm          = Binary("")
Global $g_iPrevWfStartMs      = 0
Global $g_iPrevWfDurMs        = 0
Global $g_iPrevTlDragMode     = 0
Global $g_iPrevTlDragStartX   = 0
Global $g_iPrevTlDragOrigS    = 0
Global $g_iPrevTlDragOrigE    = 0
Global $g_iPrevTlDragOrigVS   = 0
Global $g_iPrevTlDragOrigVE   = 0
Global $g_bPrevTlNeedRedraw   = False
Global $g_hPrevDragLvTimer    = 0
Global $g_hPrevPlayheadTimer  = 0
Global $g_iPrevPlayStartMs    = -1
Global $g_sPrevSrtMTime       = ""
Global $g_iPrevSrtSize        = -1
Global $g_hPrevSrtWatchTimer  = 0

; === Параметры фоновой музыки ([Music_Mix] из settings.ini) и боковая панель ===
Global $g_fMusicVolDb         = -20.0
Global $g_fMusicFadeSec       = 3.5
Global $g_iMusicSilenceMinSec = 150
Global $g_fMusicDuckDepthDb   = 4.0
Global $g_bMusicDialogueMute  = True

Global $idBtnMusic            = 0
Global $g_hMusicGUI           = 0
Global $g_bMusicSyncingPos    = False
Global $g_bMusicHookReg       = False
Global $g_bMusicNeedUiSync    = False
Global $g_aMusicStyles[0][4]
Global $g_aMusicTrackFiles[0]
Global $g_sMusicStyleKey      = "detective_jazz"
Global $g_iMusicSlTempo       = 30
Global $g_iMusicSlMood        = 50
Global $g_iMusicSlDrums       = 0
Global $g_iMusicSlDensity     = 25
Global $g_iMusicSlVar         = 50
Global $g_sMusicPackMode      = "3 трека (calm)"
Global $g_sMusicDurMode       = "90 сек (книга)"
Global $g_bMusicMixEnable     = False
Global $g_bMusicManualPrompt  = False

Global $idMusicCmbStyle       = 0
Global $idMusicBtnSavePreset  = 0
Global $idMusicChkManual      = 0
Global $idMusicBtnOpenStyles  = 0
Global $idMusicBtnResetSl     = 0
Global $idMusicEdPrompt       = 0
Global $idMusicLblMeta        = 0
Global $idMusicLblTempo       = 0
Global $idMusicSlTempo        = 0
Global $idMusicLblMood        = 0
Global $idMusicSlMood         = 0
Global $idMusicLblDrums       = 0
Global $idMusicSlDrums        = 0
Global $idMusicLblDensity     = 0
Global $idMusicSlDensity      = 0
Global $idMusicLblVar         = 0
Global $idMusicSlVar          = 0
Global $idMusicCmbPack        = 0
Global $idMusicCmbDur         = 0
Global $idMusicBtnGenSample   = 0
Global $idMusicBtnGenPack     = 0
Global $idMusicLV             = 0
Global $idMusicBtnPlay        = 0
Global $idMusicBtnStop        = 0
Global $idMusicBtnRegen       = 0
Global $idMusicBtnDel         = 0
Global $idMusicBtnFolder      = 0
Global $idMusicChkEnable      = 0
Global $idMusicBtnOpenIni     = 0
Global $idMusicLblMixInfo     = 0

_EnsureDirs()
_GDIPlus_Startup()
_InitBgCanvas()

; === Создание окна 960x720 ===
Global $hGUI = GUICreate("Аудиокнижный комбайн v17 - Drama 3", _S(960), _S(720), -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU, $WS_MINIMIZEBOX))
If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
GUISetFont(9, 400, 0, "Segoe UI")

; Фон (из GDI+ буфера с аккуратным разделителем на y=336)
Global $idPicBg = 0
If FileExists($g_sImgBg) Then
	$idPicBg = GUICtrlCreatePic("", 0, 0, _S(960), _S(720))
	_ApplyBgCanvasToPic($idPicBg)
	GUICtrlSetState($idPicBg, $GUI_DISABLE)
EndIf

; =========================================================
; 1. ВЕРХНИЙ ЯРУС - Статус, лампочки, настройки, проекты и VU-метр
; =========================================================
GUICtrlCreateLabel("АУДИОКНИЖНЫЙ КОМБАЙН v17  |  FISH DRAMA 3", _S(72), _S(24), _S(580), _S(24))
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 12, 700, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

; Кнопка справки ?
Global $idBtnHelp = GUICtrlCreateButton("?", _S(862), _S(34), _S(26), _S(26))
GUICtrlSetFont(-1, 10, 700, 0, "Segoe UI")
GUICtrlSetTip(-1, "Открыть справку")

; Стрелочный VU-метр справа (120x90)
Global $idPicStrelka = GUICtrlCreatePic("", _S(734), _S(34), _S(120), _S(90))
_SetPngOnPic($idPicStrelka, $g_sPngStrelka, _S(734), _S(34), _S(120), _S(90))

; Лампочка 1: CUDA / Drama 3 (24x24)
Global $idLampCuda = GUICtrlCreatePic("", _S(72), _S(56), _S(24), _S(24))
_SetPngOnPic($idLampCuda, $g_sPngOff, _S(72), _S(56), _S(24), _S(24))

Global $idLblCuda = GUICtrlCreateLabel("CUDA / Drama 3: проверка...", _S(102), _S(60), _S(620), _S(18))
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 9, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

; Лампочка 2: llama.cpp (24x24)
Global $idLampLlama = GUICtrlCreatePic("", _S(72), _S(88), _S(24), _S(24))
_SetPngOnPic($idLampLlama, $g_sPngOff, _S(72), _S(88), _S(24), _S(24))

Global $idLblLlama = GUICtrlCreateLabel("llama.cpp:", _S(102), _S(92), _S(82), _S(18))
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 9, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

Global $idLblLlamaSt = GUICtrlCreateLabel("проверка...", _S(186), _S(92), _S(150), _S(18))
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetColor(-1, 0x4A3C2C)

Global $idBtnCheck = GUICtrlCreateButton("Проверить", _S(434), _S(88), _S(82), _S(24))
GUICtrlSetTip($idBtnCheck, "Повторно проверить CUDA, свободную VRAM, llama-server и whisper-cli")

Global $idBtnSettings = GUICtrlCreateButton("Настройки...", _S(522), _S(88), _S(96), _S(24))
GUICtrlSetBkColor($idBtnSettings, 0xD4B886)
GUICtrlSetColor($idBtnSettings, 0x2B2118)
GUICtrlSetFont($idBtnSettings, 9, 600, 0, "Segoe UI")
GUICtrlSetTip($idBtnSettings, "Пути к моделям GGUF (Drama 3, LLM, CrispASR, ACE-Step 1.5)")

Global $idBtnProjects = GUICtrlCreateButton("Проекты...", _S(624), _S(88), _S(92), _S(24))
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
Global $idInBook  = GUICtrlCreateInput("", _S($iLeftX), _S($iY + 18), _S(356), _S(22))
Global $idBtnBook = GUICtrlCreateButton("Обзор...", _S($iLeftX + 362), _S($iY + 17), _S(74), _S(24))
GUICtrlSetTip($idInBook, "Путь к исходному файлу книги (.fb2, .fb2.zip, .txt) или имя загруженного проекта")
GUICtrlSetTip($idBtnBook, "Выбрать новую книгу для нарезки и озвучки")

; Голоса (3 компактных списка в ряд: Автор | Мужской | Женский)
$iY += 50
_MakeLabel("Автор (основной):", $iLeftX, $iY, 140, 18)
Global $idCmbVoiceAuthor = GUICtrlCreateCombo("", _S($iLeftX), _S($iY + 18), _S(140), _S(24), BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))

_MakeLabel("Мужской:", $iLeftX + 148, $iY, 140, 18)
Global $idCmbVoiceMale   = GUICtrlCreateCombo("", _S($iLeftX + 148), _S($iY + 18), _S(140), _S(24), BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))

_MakeLabel("Женский:", $iLeftX + 296, $iY, 140, 18)
Global $idCmbVoiceFemale = GUICtrlCreateCombo("", _S($iLeftX + 296), _S($iY + 18), _S(140), _S(24), BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))

; Кнопки добавления голоса и открытия папки вывода (50/50 по ширине колонки 436 px)
$iY += 50
Global $idBtnAddMp3  = GUICtrlCreateButton("+ Добавить MP3", _S($iLeftX), _S($iY + 14), _S(142), _S(28))
Global $idBtnOpenOut = GUICtrlCreateButton("Папка вывода",   _S($iLeftX + 148), _S($iY + 14), _S(142), _S(28))
$idBtnMusic          = GUICtrlCreateButton("Музыка " & ChrW(0x25B6), _S($iLeftX + 296), _S($iY + 14), _S(140), _S(28))
GUICtrlSetBkColor($idBtnMusic, $g_iClrSandBtn)
GUICtrlSetColor($idBtnMusic, $g_iClrSandText)
GUICtrlSetFont($idBtnMusic, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnAddMp3, "Конвертировать MP3/WAV в референс голоса (44100 Hz, mono) и добавить в voices\")
GUICtrlSetTip($idBtnOpenOut, "Открыть папку проектов: " & $g_sOutputDir)
GUICtrlSetTip($idBtnMusic, "Открыть/закрыть боковую панель фоновой музыки (ACE-Step 1.5, слайдеры, генерация и подмешка в MP3)")

; Полоса QC и ручной сборки MP3 (y=286, на одном уровне с ТЕГИРОВАТЬ / ОЗВУЧИТЬ / СТОП)
Global $idBtnQcRun    = GUICtrlCreateButton("ПРОВЕРКА QC", _S($iLeftX), _S(286), _S(142), _S(36))
Global $idBtnQcReport = GUICtrlCreateButton("Отчет QC...", _S($iLeftX + 148), _S(286), _S(136), _S(36))
Global $idBtnMp3      = GUICtrlCreateButton("Собрать MP3", _S($iLeftX + 290), _S(286), _S(146), _S(36))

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
Global $idCmbVram = GUICtrlCreateCombo("", _S($iRightX), _S($iY + 18), _S(210), _S(24), BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
GUICtrlSetData($idCmbVram, "Авто|8 ГБ (40 слоев в RAM)|12 ГБ (32 слоя в RAM)|16 ГБ (24 слоя в RAM)|24+ ГБ (4 слоя в RAM)", "Авто")
GUICtrlSetTip($idCmbVram, "Количество MoE-слоев Drama 3, выгружаемых в оперативную память (--moe-cpu-expert-layers)")

; Сэмплирование
$iY += 50
_MakeLabel("Temp:", $iRightX, $iY + 3, 40, 18)
Global $idInTemp = GUICtrlCreateInput("1.0", _S($iRightX + 42), _S($iY), _S(55), _S(22))
GUICtrlSetTip($idInTemp, "Temperature для Drama 3 (1.0 - живые эмоции и выразительность, ниже - ровнее)")

_MakeLabel("Top-P:", $iRightX + 114, $iY + 3, 42, 18)
Global $idInTopP = GUICtrlCreateInput("0.9", _S($iRightX + 158), _S($iY), _S(55), _S(22))
GUICtrlSetTip($idInTopP, "Top-P (nucleus sampling) для Drama 3 (рекомендуется 0.9)")

_MakeLabel("Top-K:", $iRightX + 230, $iY + 3, 42, 18)
Global $idInTopK = GUICtrlCreateInput("4097", _S($iRightX + 274), _S($iY), _S(55), _S(22))
GUICtrlSetTip($idInTopK, "Top-K для Drama 3 (рекомендуется 4097)")

; Чекбокс нарезки
$iY += 32
Global $idChkSplit    = GUICtrlCreateCheckbox("", _S($iRightX), _S($iY + 1), _S(16), _S(16))
GUICtrlSetState(-1, $GUI_CHECKED)
Global $idLblChkSplit = _MakeLabel("Нарезать книгу (куски до:", $iRightX + 20, $iY + 1, 158, 18)
Global $idInChunkSize = GUICtrlCreateInput("700", _S($iRightX + 180), _S($iY - 1), _S(52), _S(21))
Global $idLblChunkSym = _MakeLabel("симв.)", $iRightX + 238, $iY + 1, 48, 18)
GUICtrlSetTip($idChkSplit, "Нарезать исходный файл книги на текстовые куски в папку chunks\")
GUICtrlSetTip($idInChunkSize, "Максимальный размер одного текстового куска в символах")
GUICtrlSetTip($idLblChkSplit, "Нарезать исходный файл книги на текстовые куски в папку chunks\")
GUICtrlSetTip($idLblChunkSym, "Максимальный размер одного текстового куска в символах")

; Авто-QC и Карта персонажей
$iY += 28
Global $idChkAutoQc       = GUICtrlCreateCheckbox("", _S($iRightX), _S($iY + 9), _S(16), _S(16))
GUICtrlSetState($idChkAutoQc, $GUI_UNCHECKED)
Global $idLblChkAutoQc    = _MakeLabel("Авто-QC (CPU)", $iRightX + 20, $iY + 9, 114, 18)
GUICtrlSetTip($idChkAutoQc, "Автоматически запускать проверку качества WAV через Whisper (CPU) сразу после завершения озвучки")
GUICtrlSetTip($idLblChkAutoQc, "Автоматически запускать проверку качества WAV через Whisper (CPU) сразу после завершения озвучки")

Global $idBtnCharMap      = GUICtrlCreateButton("Создать карту", _S($iRightX + 140), _S($iY), _S(106), _S(36))
Global $idBtnCharMapClean = GUICtrlCreateButton("Карта готова",  _S($iRightX + 250), _S($iY), _S(106), _S(36))
GUICtrlSetBkColor($idBtnCharMap, 0xD4B886)
GUICtrlSetColor($idBtnCharMap, 0x2B2118)
GUICtrlSetFont($idBtnCharMap, 8.5, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnCharMap, "Проход 1: собрать сырую карту персонажей в characters.txt и открыть для проверки строки (я)")

GUICtrlSetBkColor($idBtnCharMapClean, 0xD4B886)
GUICtrlSetColor($idBtnCharMapClean, 0x2B2118)
GUICtrlSetFont($idBtnCharMapClean, 8.5, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnCharMapClean, "Проход 2 (парсер, без LLM): очистить проверенный characters.txt и сохранить characters-final.txt")

; Кнопки ТЕГИРОВАТЬ / ОЗВУЧИТЬ / СТОП (y=286)
Global $idBtnTag   = GUICtrlCreateButton("ТЕГИРОВАТЬ", _S($iRightX),       _S(286), _S(126), _S(36))
Global $idBtnStart = GUICtrlCreateButton("ОЗВУЧИТЬ",   _S($iRightX + 132), _S(286), _S(126), _S(36))
Global $idBtnStop  = GUICtrlCreateButton("СТОП",       _S($iRightX + 264), _S(286), _S(92),  _S(36))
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
; 2.5. БЛОК СУБТИТРОВ И ВИДЕО (SRT, y=350..452)
; =========================================================
Local $iSrtY = 350

; Левая колонка (x=72..508)
_MakeLabel("Субтитры (.srt):", $iLeftX, $iSrtY, 240, 18)
Global $idInSrt  = GUICtrlCreateInput("", _S($iLeftX), _S($iSrtY + 18), _S(356), _S(22))
Global $idBtnSrt = GUICtrlCreateButton("Обзор...", _S($iLeftX + 362), _S($iSrtY + 17), _S(74), _S(24))
GUICtrlSetTip($idInSrt, "Путь к файлу субтитров (.srt)")
GUICtrlSetTip($idBtnSrt, "Выбрать файл субтитров (.srt) с автоподхватом видео")

_MakeLabel("Видео (авто / опц.):", $iLeftX, $iSrtY + 48, 240, 18)
Global $idInVideo  = GUICtrlCreateInput("", _S($iLeftX), _S($iSrtY + 66), _S(356), _S(22))
Global $idBtnVideo = GUICtrlCreateButton("Обзор...", _S($iLeftX + 362), _S($iSrtY + 65), _S(74), _S(24))
GUICtrlSetTip($idInVideo, "Видеофайл для анализа пола/эмоций (ONNX CPU) и сведения _ru (подхватывается автоматически рядом с .srt)")
GUICtrlSetTip($idBtnVideo, "Выбрать видеофайл вручную")

; Правая колонка (x=532..888, 2 ряда)
_MakeLabel("Язык перевода:", $iRightX, $iSrtY, 112, 18)
Global $idCmbSrtLang = GUICtrlCreateCombo("", _S($iRightX), _S($iSrtY + 18), _S(112), _S(24), BitOR($CBS_DROPDOWN, $WS_VSCROLL))
GUICtrlSetData($idCmbSrtLang, "Русский|Татарский|Казахский|Грузинский|Армянский", "Русский")
GUICtrlSetTip($idCmbSrtLang, "Выберите язык перевода из списка или впишите любой язык руками")

Global $idBtnSrtTrans = GUICtrlCreateButton("Перевод", _S($iRightX + 118), _S($iSrtY + 6), _S(128), _S(36))
GUICtrlSetBkColor($idBtnSrtTrans, $g_iClrSandBtn)
GUICtrlSetColor($idBtnSrtTrans, $g_iClrSandText)
GUICtrlSetFont($idBtnSrtTrans, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnSrtTrans, "Пакетный перевод .srt через локальную LLM с глоссарием, скользящим контекстом и словарной ёфикацией")

Global $idBtnSrtPreview = GUICtrlCreateButton("Превью " & ChrW(0x25B6), _S($iRightX + 252), _S($iSrtY + 6), _S(104), _S(36))
GUICtrlSetBkColor($idBtnSrtPreview, $g_iClrSandBtn)
GUICtrlSetColor($idBtnSrtPreview, $g_iClrSandText)
GUICtrlSetFont($idBtnSrtPreview, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnSrtPreview, "Открыть/закрыть боковую панель предпросмотра видео (Bin\mpv.exe), прослушки WAV/дакинга и правки блоков")

Global $idBtnSrtAsr = GUICtrlCreateButton("Создать SRT", _S($iRightX), _S($iSrtY + 54), _S(114), _S(36))
GUICtrlSetBkColor($idBtnSrtAsr, $g_iClrSandBtn)
GUICtrlSetColor($idBtnSrtAsr, $g_iClrSandText)
GUICtrlSetFont($idBtnSrtAsr, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnSrtAsr, "Автономное создание черновика .srt из видео через CrispASR + Silero VAD (с выбором языка оригинала)")

Global $idBtnSrtDub = GUICtrlCreateButton("ОЗВУЧИТЬ SRT", _S($iRightX + 120), _S($iSrtY + 54), _S(124), _S(36))
GUICtrlSetBkColor($idBtnSrtDub, $g_iClrSandBtn)
GUICtrlSetColor($idBtnSrtDub, $g_iClrSandText)
GUICtrlSetFont($idBtnSrtDub, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnSrtDub, "Двуголосая озвучка субтитров (Автор = мужской, Женский = женский) с пред-озвучным фильтром и синхронизацией")

Global $idBtnSrtMix = GUICtrlCreateButton("Свести _ru", _S($iRightX + 250), _S($iSrtY + 54), _S(106), _S(36))
GUICtrlSetBkColor($idBtnSrtMix, $g_iClrSandBtn)
GUICtrlSetColor($idBtnSrtMix, $g_iClrSandText)
GUICtrlSetFont($idBtnSrtMix, 9, 700, 0, "Segoe UI")
GUICtrlSetTip($idBtnSrtMix, "Даунмикс оригинала, 2-pass LUFS, дакинг до 30%, лимитер и ремукс без перекодирования с суффиксом _ru")

; =========================================================
; 3. НИЖНИЙ ЯРУС - Прогресс и лог (ниже линии y=478, x=72..888)
; =========================================================
Global $idLblStatus = GUICtrlCreateLabel("Готов к работе", _S(72), _S(494), _S(456), _S(18))
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 9, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

Global $idLblTimer = GUICtrlCreateLabel("", _S(532), _S(494), _S(356), _S(18), $SS_RIGHT)
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 8.5, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x4A3C2C)

Global $idProgress = GUICtrlCreateProgress(_S(72), _S(516), _S(816), _S(14))

Global $idEditLog = GUICtrlCreateEdit("", _S(72), _S(538), _S(816), _S(148), BitOR($ES_READONLY, $WS_VSCROLL, $ES_AUTOVSCROLL, $ES_MULTILINE))
GUICtrlSetFont(-1, 9, 400, 0, "Consolas")
GUICtrlSetBkColor(-1, 0x1E1B18)
GUICtrlSetColor(-1, 0xE8D8B0)
GUICtrlSendMsg($idEditLog, 0x00C5, 0, 0) ; EM_SETLIMITTEXT = 0 (снимаем стандартный лимит 30 КБ)
GUICtrlSetTip($idLblStatus, "Текущий этап и статус выполнения операции")
GUICtrlSetTip($idLblTimer, "Прошедшее время и примерная оценка оставшегося времени")
GUICtrlSetTip($idProgress, "Общий прогресс текущей операции")
GUICtrlSetTip($idEditLog, "Журнал работы комбайна (дублируется в файл combine.log)")

; === Инициализация данных и запуск проверок ===
_ScanFolders()
_LoadSettings()
_UpdateVoiceTooltips()
GUISetState(@SW_SHOW, $hGUI)

_Log("Комбайн v17 запущен. Рабочая папка: " & $g_sBaseDir)
_CheckEnvironment()

; === Главный цикл ===
While 1
	Local $aMsg = GUIGetMsg(1)
	If $aMsg[0] = 0 Then
		_Prev_Tick()
		_Music_Tick()
		ContinueLoop
	EndIf
	If $g_hPrevGUI <> 0 And $aMsg[1] = $g_hPrevGUI Then
		_Prev_HandleMsg($aMsg[0])
		ContinueLoop
	EndIf
	If $g_hMusicGUI <> 0 And $aMsg[1] = $g_hMusicGUI Then
		_Music_HandleMsg($aMsg[0])
		ContinueLoop
	EndIf
	If $aMsg[1] <> $hGUI Then ContinueLoop
	Switch $aMsg[0]
		Case $GUI_EVENT_CLOSE
			_Prev_Close()
			_Music_Close()
			_PreventSleep(False)
			_LlamaStop()
			_SaveSettings()
			If $g_hBgBitmap960 Then _GDIPlus_BitmapDispose($g_hBgBitmap960)
			_GDIPlus_Shutdown()
			Exit

		Case $idLblChkSplit
			If $g_sActiveProjDir = "" Then _ToggleCheckbox($idChkSplit)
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

		Case $idBtnSettings
			_OpenSettingsDialog()

		Case $idBtnSrt
			_SrtBrowseSrt()

		Case $idBtnVideo
			_SrtBrowseVideo()

		Case $idBtnSrtPreview
			_Prev_Toggle()

		Case $idBtnMusic
			_Music_Toggle()

		Case $idBtnSrtAsr
			_SaveSettings()
			_SrtRunCreateAsr()

		Case $idBtnSrtTrans
			_SaveSettings()
			_SrtRunTranslate()

		Case $idBtnSrtDub
			_SaveSettings()
			_SrtRunDubbing()

		Case $idBtnSrtMix
			_SaveSettings()
			_SrtRunMixAndRemux()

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

		Case $idBtnCharMapClean
			_SaveSettings()
			_RunCharMapCleanPipeline()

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



; =========================================================
; ОКНО ГЛОБАЛЬНЫХ НАСТРОЕК (ПУТИ К GGUF-МОДЕЛЯМ)
; =========================================================

Func _OpenSettingsDialog()
	GUISetState(@SW_DISABLE, $hGUI)
	Local $hDlg = GUICreate("Настройки моделей (GGUF)", _S(720), _S(490), -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU), -1, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
	GUISetBkColor($g_iClrSandBg, $hDlg)
	GUISetFont(9, 400, 0, "Segoe UI")

	Local $sAceP1 = "Lite (Q4-микс) | ~5 ГБ VRAM | ~3.2 ГБ | Очень быстро (8 шагов)"
	Local $sAceP2 = "Быстрый фон (Turbo Q8) | ~8 ГБ VRAM | ~5.4 ГБ | Быстро (8 шагов)"
	Local $sAceP3 = "Максимум (XL 4B SFT) | ~13-15 ГБ VRAM | ~10.3 ГБ | Медленно (32-50 шагов)"
	Local $sAcePM = "Вручную (свои GGUF)"

	Local $iY = 14
	Local $idL1 = GUICtrlCreateLabel("Модель Drama 3 (.gguf) - озвучка книг и субтитров:", _S(14), _S($iY), _S(690), _S(18))
	GUICtrlSetBkColor($idL1, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idL1, $g_iClrSandText)
	Local $idEdDrama  = GUICtrlCreateInput($g_sDramaModel, _S(14), _S($iY + 18), _S(606), _S(22))
	GUICtrlSetBkColor($idEdDrama, $g_iClrSandInput)
	GUICtrlSetColor($idEdDrama, $g_iClrSandText)
	Local $idBtDrama  = GUICtrlCreateButton("Обзор...", _S(626), _S($iY + 17), _S(80), _S(24))

	$iY += 50
	Local $idL2 = GUICtrlCreateLabel("LLM-модель (.gguf) - тегирование книг, перевод и пред-озвучный фильтр (gemma-4-12B):", _S(14), _S($iY), _S(690), _S(18))
	GUICtrlSetBkColor($idL2, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idL2, $g_iClrSandText)
	Local $idEdLlm    = GUICtrlCreateInput($g_sLlmModel, _S(14), _S($iY + 18), _S(606), _S(22))
	GUICtrlSetBkColor($idEdLlm, $g_iClrSandInput)
	GUICtrlSetColor($idEdLlm, $g_iClrSandText)
	Local $idBtLlm    = GUICtrlCreateButton("Обзор...", _S(626), _S($iY + 17), _S(80), _S(24))

	$iY += 50
	Local $idL5 = GUICtrlCreateLabel("Модель CrispASR (.gguf) - автономное создание черновика .srt из видео (qwen3-asr):", _S(14), _S($iY), _S(690), _S(18))
	GUICtrlSetBkColor($idL5, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idL5, $g_iClrSandText)
	Local $idEdCrisp  = GUICtrlCreateInput($g_sCrispAsrModel, _S(14), _S($iY + 18), _S(606), _S(22))
	GUICtrlSetBkColor($idEdCrisp, $g_iClrSandInput)
	GUICtrlSetColor($idEdCrisp, $g_iClrSandText)
	Local $idBtCrisp  = GUICtrlCreateButton("Обзор...", _S(626), _S($iY + 17), _S(80), _S(24))

	; === Блок фоновой музыки ACE-Step 1.5 ===
	$iY += 56
	Local $idLAceHdr = GUICtrlCreateLabel("Фоновая музыка ACE-Step 1.5 - пресет моделей (VRAM / размер на диске / скорость):", _S(14), _S($iY), _S(692), _S(18))
	GUICtrlSetBkColor($idLAceHdr, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLAceHdr, $g_iClrSandText)
	GUICtrlSetFont($idLAceHdr, 9, 700, 0, "Segoe UI")

	Local $idCmbAcePreset = GUICtrlCreateCombo("", _S(14), _S($iY + 20), _S(692), _S(24), BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
	Local $sCurAceP = ($g_sAcePreset <> "") ? $g_sAcePreset : $sAceP2
	GUICtrlSetData($idCmbAcePreset, $sAceP1 & "|" & $sAceP2 & "|" & $sAceP3 & "|" & $sAcePM, $sCurAceP)

	$iY += 52
	Local $idLAceDit = GUICtrlCreateLabel("ACE-Step DiT (.gguf) - синтез аудио (acestep-v15-...):", _S(14), _S($iY), _S(690), _S(18))
	GUICtrlSetBkColor($idLAceDit, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLAceDit, $g_iClrSandText)
	Local $idEdAceDit = GUICtrlCreateInput($g_sAceDitModel, _S(14), _S($iY + 18), _S(606), _S(22))
	GUICtrlSetBkColor($idEdAceDit, $g_iClrSandInput)
	GUICtrlSetColor($idEdAceDit, $g_iClrSandText)
	Local $idBtAceDit = GUICtrlCreateButton("Обзор...", _S(626), _S($iY + 17), _S(80), _S(24))

	$iY += 50
	Local $idLAceLm = GUICtrlCreateLabel("ACE-Step LM 5Hz (.gguf) - мелодия и структура (acestep-5Hz-lm-...):", _S(14), _S($iY), _S(690), _S(18))
	GUICtrlSetBkColor($idLAceLm, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLAceLm, $g_iClrSandText)
	Local $idEdAceLm = GUICtrlCreateInput($g_sAceLmModel, _S(14), _S($iY + 18), _S(606), _S(22))
	GUICtrlSetBkColor($idEdAceLm, $g_iClrSandInput)
	GUICtrlSetColor($idEdAceLm, $g_iClrSandText)
	Local $idBtAceLm = GUICtrlCreateButton("Обзор...", _S(626), _S($iY + 17), _S(80), _S(24))

	$iY += 50
	Local $idLAceEmb = GUICtrlCreateLabel("ACE-Step Text-Enc (.gguf) - энкодер промпта (Qwen3-Embedding-0.6B-Q8_0.gguf):", _S(14), _S($iY), _S(690), _S(18))
	GUICtrlSetBkColor($idLAceEmb, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLAceEmb, $g_iClrSandText)
	Local $idEdAceEmb = GUICtrlCreateInput($g_sAceEmbModel, _S(14), _S($iY + 18), _S(606), _S(22))
	GUICtrlSetBkColor($idEdAceEmb, $g_iClrSandInput)
	GUICtrlSetColor($idEdAceEmb, $g_iClrSandText)
	Local $idBtAceEmb = GUICtrlCreateButton("Обзор...", _S(626), _S($iY + 17), _S(80), _S(24))

	$iY += 48
	Local $idLAceNote = GUICtrlCreateLabel("VAE (vae-BF16.gguf, 322 МБ) и отсутствующие файлы выбранного пресета докачиваются в models\ автоматически.", _S(14), _S($iY), _S(692), _S(18))
	GUICtrlSetBkColor($idLAceNote, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLAceNote, $g_iClrSandSubText)
	GUICtrlSetFont($idLAceNote, 8.5, 400, 0, "Segoe UI")

	Local $idBtSave   = GUICtrlCreateButton("Сохранить", _S(498), _S(444), _S(102), _S(32))
	Local $idBtCancel = GUICtrlCreateButton("Отмена",    _S(606), _S(444), _S(100), _S(32))

	Local $aBtns[8] = [$idBtDrama, $idBtLlm, $idBtCrisp, $idBtAceDit, $idBtAceLm, $idBtAceEmb, $idBtSave, $idBtCancel]
	For $b = 0 To 7
		GUICtrlSetBkColor($aBtns[$b], $g_iClrSandBtn)
		GUICtrlSetColor($aBtns[$b], $g_iClrSandText)
		GUICtrlSetFont($aBtns[$b], 9, 600, 0, "Segoe UI")
	Next
	GUICtrlSetFont($idBtSave, 9, 700, 0, "Segoe UI")
	GUICtrlSetTip($idEdDrama,      "Путь к GGUF-модели Fish Audio Drama 3 для озвучки")
	GUICtrlSetTip($idBtDrama,      "Выбрать файл модели Drama 3 (.gguf)")
	GUICtrlSetTip($idEdLlm,        "Путь к GGUF-модели LLM для тегирования, перевода и фильтра")
	GUICtrlSetTip($idBtLlm,        "Выбрать файл LLM-модели (.gguf)")
	GUICtrlSetTip($idEdCrisp,      "Путь к GGUF-модели CrispASR (qwen3-asr) для создания субтитров")
	GUICtrlSetTip($idBtCrisp,      "Выбрать файл модели CrispASR (.gguf)")
	GUICtrlSetTip($idCmbAcePreset, "Выбор готового набора моделей ACE-Step 1.5 - автоматически подставляет пути в 3 поля ниже")
	GUICtrlSetTip($idEdAceDit,     "Путь к DiT-модели ACE-Step 1.5 (.gguf)")
	GUICtrlSetTip($idEdAceLm,      "Путь к LM-модели ACE-Step 1.5 (.gguf)")
	GUICtrlSetTip($idEdAceEmb,     "Путь к текстовому энкодеру ACE-Step 1.5 (.gguf)")
	GUICtrlSetTip($idBtSave,       "Сохранить пути к моделям в combine.state")
	GUICtrlSetTip($idBtCancel,     "Закрыть без сохранения изменений")

	GUISetState(@SW_SHOW, $hDlg)

	While 1
		Local $aMSet = GUIGetMsg(1)
		If $aMSet[0] = 0 Then
			_Prev_Tick()
			_Music_Tick()
			ContinueLoop
		EndIf
		If $aMSet[1] <> $hDlg Then ContinueLoop
		Switch $aMSet[0]
			Case $GUI_EVENT_CLOSE, $idBtCancel
				ExitLoop

			Case $idCmbAcePreset
				Local $sSelP = GUICtrlRead($idCmbAcePreset)
				If $sSelP = $sAceP1 Then
					GUICtrlSetData($idEdAceDit, $g_sModelsDir & "\acestep-v15-turbo-Q4_K_M.gguf")
					GUICtrlSetData($idEdAceLm,  $g_sModelsDir & "\acestep-5Hz-lm-0.6B-Q8_0.gguf")
					GUICtrlSetData($idEdAceEmb, $g_sModelsDir & "\Qwen3-Embedding-0.6B-Q8_0.gguf")
				ElseIf $sSelP = $sAceP2 Then
					GUICtrlSetData($idEdAceDit, $g_sModelsDir & "\acestep-v15-turbo-Q8_0.gguf")
					GUICtrlSetData($idEdAceLm,  $g_sModelsDir & "\acestep-5Hz-lm-1.7B-Q8_0.gguf")
					GUICtrlSetData($idEdAceEmb, $g_sModelsDir & "\Qwen3-Embedding-0.6B-Q8_0.gguf")
				ElseIf $sSelP = $sAceP3 Then
					GUICtrlSetData($idEdAceDit, $g_sModelsDir & "\acestep-v15-xl-sft-Q8_0.gguf")
					GUICtrlSetData($idEdAceLm,  $g_sModelsDir & "\acestep-5Hz-lm-4B-Q8_0.gguf")
					GUICtrlSetData($idEdAceEmb, $g_sModelsDir & "\Qwen3-Embedding-0.6B-Q8_0.gguf")
				EndIf

			Case $idBtDrama
				Local $sCur = StringStripWS(GUICtrlRead($idEdDrama), 3)
				Local $sDir = ($sCur <> "" And FileExists($sCur)) ? StringRegExpReplace($sCur, "\\[^\\]+$", "") : (FileExists($g_sModelsDir) ? $g_sModelsDir : $g_sBaseDir)
				Local $sF = FileOpenDialog("Выберите модель Drama 3 (.gguf)", $sDir, "GGUF модели (*.gguf)|Все файлы (*.*)", 1, "", $hDlg)
				If Not @error And $sF <> "" Then GUICtrlSetData($idEdDrama, $sF)

			Case $idBtLlm
				Local $sCur = StringStripWS(GUICtrlRead($idEdLlm), 3)
				Local $sDir = ($sCur <> "" And FileExists($sCur)) ? StringRegExpReplace($sCur, "\\[^\\]+$", "") : (FileExists($g_sModelsDir) ? $g_sModelsDir : $g_sBaseDir)
				Local $sF = FileOpenDialog("Выберите LLM-модель (.gguf)", $sDir, "GGUF модели (*.gguf)|Все файлы (*.*)", 1, "", $hDlg)
				If Not @error And $sF <> "" Then GUICtrlSetData($idEdLlm, $sF)

			Case $idBtCrisp
				Local $sCur = StringStripWS(GUICtrlRead($idEdCrisp), 3)
				Local $sDir = ($sCur <> "" And FileExists($sCur)) ? StringRegExpReplace($sCur, "\\[^\\]+$", "") : (FileExists($g_sModelsDir) ? $g_sModelsDir : $g_sBaseDir)
				Local $sF = FileOpenDialog("Выберите модель CrispASR (.gguf)", $sDir, "GGUF модели (*.gguf)|Все файлы (*.*)", 1, "", $hDlg)
				If Not @error And $sF <> "" Then GUICtrlSetData($idEdCrisp, $sF)

			Case $idBtAceDit
				Local $sCur = StringStripWS(GUICtrlRead($idEdAceDit), 3)
				Local $sDir = ($sCur <> "" And FileExists($sCur)) ? StringRegExpReplace($sCur, "\\[^\\]+$", "") : (FileExists($g_sModelsDir) ? $g_sModelsDir : $g_sBaseDir)
				Local $sF = FileOpenDialog("Выберите модель ACE-Step DiT (.gguf)", $sDir, "GGUF модели (*.gguf)|Все файлы (*.*)", 1, "", $hDlg)
				If Not @error And $sF <> "" Then
					GUICtrlSetData($idEdAceDit, $sF)
					GUICtrlSetData($idCmbAcePreset, $sAcePM)
				EndIf

			Case $idBtAceLm
				Local $sCur = StringStripWS(GUICtrlRead($idEdAceLm), 3)
				Local $sDir = ($sCur <> "" And FileExists($sCur)) ? StringRegExpReplace($sCur, "\\[^\\]+$", "") : (FileExists($g_sModelsDir) ? $g_sModelsDir : $g_sBaseDir)
				Local $sF = FileOpenDialog("Выберите модель ACE-Step LM (.gguf)", $sDir, "GGUF модели (*.gguf)|Все файлы (*.*)", 1, "", $hDlg)
				If Not @error And $sF <> "" Then
					GUICtrlSetData($idEdAceLm, $sF)
					GUICtrlSetData($idCmbAcePreset, $sAcePM)
				EndIf

			Case $idBtAceEmb
				Local $sCur = StringStripWS(GUICtrlRead($idEdAceEmb), 3)
				Local $sDir = ($sCur <> "" And FileExists($sCur)) ? StringRegExpReplace($sCur, "\\[^\\]+$", "") : (FileExists($g_sModelsDir) ? $g_sModelsDir : $g_sBaseDir)
				Local $sF = FileOpenDialog("Выберите модель ACE-Step Text-Enc (.gguf)", $sDir, "GGUF модели (*.gguf)|Все файлы (*.*)", 1, "", $hDlg)
				If Not @error And $sF <> "" Then
					GUICtrlSetData($idEdAceEmb, $sF)
					GUICtrlSetData($idCmbAcePreset, $sAcePM)
				EndIf

			Case $idBtSave
				$g_sDramaModel    = StringStripWS(GUICtrlRead($idEdDrama), 3)
				$g_sLlmModel      = StringStripWS(GUICtrlRead($idEdLlm), 3)
				$g_sCrispAsrModel = StringStripWS(GUICtrlRead($idEdCrisp), 3)
				$g_sAcePreset     = StringStripWS(GUICtrlRead($idCmbAcePreset), 3)
				$g_sAceDitModel   = StringStripWS(GUICtrlRead($idEdAceDit), 3)
				$g_sAceLmModel    = StringStripWS(GUICtrlRead($idEdAceLm), 3)
				$g_sAceEmbModel   = StringStripWS(GUICtrlRead($idEdAceEmb), 3)
				_SaveSettings()
				_Log("Настройки моделей сохранены в combine.state ([Models]).")
				ExitLoop
		EndSwitch
	WEnd

	GUIDelete($hDlg)
	GUISetState(@SW_ENABLE, $hGUI)
	WinActivate($hGUI)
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

Func _FillProjectsList($idLV, $sOutBase, ByRef $aProjPaths, ByRef $aProjTypes)
	_GUICtrlListView_DeleteAllItems($idLV)
	Dim $aProjPaths[0]
	Dim $aProjTypes[0]

	If Not FileExists($sOutBase) Then Return
	Local $aDirs = _FileListToArray($sOutBase, "*", $FLTA_FOLDERS)
	If @error Or Not IsArray($aDirs) Then Return

	For $i = 1 To $aDirs[0]
		Local $sDir = $sOutBase & "\" & $aDirs[$i]
		Local $sBookIni = $sDir & "\project.ini"
		Local $sSrtIni  = $sDir & "\srt_project.ini"

		If FileExists($sBookIni) Then
			Local $sTitle  = IniRead($sBookIni, "Project", "OriginalTitle", $aDirs[$i])
			Local $iTotal  = Number(IniRead($sBookIni, "Project", "TotalChunks", "0"))
			Local $iChunks = _CountFiles($sDir & "\chunks", "*.txt")
			If $iTotal = 0 Then $iTotal = $iChunks

			Local $iTagged = _CountFiles($sDir & "\tagged", "*.txt")
			Local $iWav    = _CountFiles($sDir & "\wav", "*.wav")
			Local $iMp3    = _CountFiles($sDir & "\mp3", "*.mp3")

			Local $sVoice  = IniRead($sBookIni, "Engine", "Voice", "-")
			Local $sVMale  = IniRead($sBookIni, "Engine", "VoiceMale", "Нет")
			Local $sVFem   = IniRead($sBookIni, "Engine", "VoiceFemale", "Нет")
			Local $iExtra  = 0
			If $sVMale <> "" And $sVMale <> "Нет" And $sVMale <> $sVoice Then $iExtra += 1
			If $sVFem  <> "" And $sVFem  <> "Нет" And $sVFem  <> $sVoice Then $iExtra += 1
			If $iExtra > 0 Then $sVoice &= " (+" & $iExtra & ")"

			Local $sRow = $sTitle & "|" & $iTagged & "/" & $iTotal & "|" & $iWav & "/" & $iTotal & "|" & $iMp3 & "|" & $sVoice & "|" & $aDirs[$i]
			GUICtrlCreateListViewItem($sRow, $idLV)
			_ArrayAdd($aProjPaths, $sDir)
			_ArrayAdd($aProjTypes, "BOOK")
		ElseIf FileExists($sSrtIni) Or (StringLeft(StringLower($aDirs[$i]), 4) = "srt_" And (FileExists($sDir & "\omni_cache.tsv") Or FileExists($sDir & "\wav") Or FileExists($sDir & "\dub_track.wav") Or _CountFiles($sDir, "trans_*.tsv") > 0)) Then
			Local $sSrtTitle = IniRead($sSrtIni, "SRT", "Title", StringTrimLeft($aDirs[$i], (StringLeft(StringLower($aDirs[$i]), 4) = "srt_") ? 4 : 0))
			Local $iSrtWav   = _CountFiles($sDir & "\wav", "srt_*.wav")
			Local $sHasOmni  = FileExists($sDir & "\omni_cache.tsv") ? "ONNX" : "-"
			Local $sOutMark  = FileExists($sDir & "\dub_track.wav") ? "WAV" : "-"
			Local $sRuVid    = IniRead($sSrtIni, "SRT", "MixedVideo", "")
			If $sRuVid <> "" And FileExists($sRuVid) Then $sOutMark = "_ru"
			Local $sSrtLang  = IniRead($sSrtIni, "SRT", "Lang", "Русский")

			Local $sRowS = "[SRT] " & $sSrtTitle & "|" & $sHasOmni & "|" & $iSrtWav & " WAV|" & $sOutMark & "|" & $sSrtLang & "|" & $aDirs[$i]
			GUICtrlCreateListViewItem($sRowS, $idLV)
			_ArrayAdd($aProjPaths, $sDir)
			_ArrayAdd($aProjTypes, "SRT")
		EndIf
	Next
EndFunc

Func _OpenProjectsDialog()
	Local $sOutBase = $g_sOutputDir

	GUISetState(@SW_DISABLE, $hGUI)
	Local $hDlg = GUICreate("Проекты (книги и [SRT])", _S(740), _S(380), -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU), -1, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
	GUISetBkColor($g_iClrSandBg, $hDlg)
	GUISetFont(9, 400, 0, "Segoe UI")

	Local $idLblOut = GUICtrlCreateLabel("Папка проектов: " & $sOutBase, _S(12), _S(10), _S(716), _S(18))
	GUICtrlSetBkColor($idLblOut, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLblOut, $g_iClrSandText)

	Local $idLV = GUICtrlCreateListView("Проект|Теги / ONNX|Озвучка (WAV)|Итог|Диктор / Язык|Папка", _S(12), _S(32), _S(716), _S(296), _
			BitOR($LVS_REPORT, $LVS_SINGLESEL, $LVS_SHOWSELALWAYS))
	GUICtrlSetBkColor($idLV, $g_iClrSandInput)
	GUICtrlSetColor($idLV, $g_iClrSandText)
	_GUICtrlListView_SetExtendedListViewStyle($idLV, BitOR($LVS_EX_FULLROWSELECT, $LVS_EX_GRIDLINES))
	_GUICtrlListView_SetColumnWidth($idLV, 0, _S(240))
	_GUICtrlListView_SetColumnWidth($idLV, 1, _S(78))
	_GUICtrlListView_SetColumnWidth($idLV, 2, _S(100))
	_GUICtrlListView_SetColumnWidth($idLV, 3, _S(46))
	_GUICtrlListView_SetColumnWidth($idLV, 4, _S(102))
	_GUICtrlListView_SetColumnWidth($idLV, 5, _S(130))

	Local $idBtnLoad    = GUICtrlCreateButton("Загрузить проект", _S(12), _S(338), _S(150), _S(30))
	Local $idBtnFolder  = GUICtrlCreateButton("Открыть папку", _S(170), _S(338), _S(120), _S(30))
	Local $idBtnRefresh = GUICtrlCreateButton("Обновить", _S(298), _S(338), _S(96), _S(30))
	Local $idBtnClose   = GUICtrlCreateButton("Закрыть", _S(632), _S(338), _S(96), _S(30))
	Local $aPBtns[4] = [$idBtnLoad, $idBtnFolder, $idBtnRefresh, $idBtnClose]
	For $b = 0 To 3
		GUICtrlSetBkColor($aPBtns[$b], $g_iClrSandBtn)
		GUICtrlSetColor($aPBtns[$b], $g_iClrSandText)
		GUICtrlSetFont($aPBtns[$b], 9, 600, 0, "Segoe UI")
	Next
	GUICtrlSetFont($idBtnLoad, 9, 700, 0, "Segoe UI")
	GUICtrlSetTip($idLV,         "Список начатых книжных и SRT-проектов в папке output\")
	GUICtrlSetTip($idBtnLoad,    "Загрузить выбранный проект в главное окно для продолжения работы")
	GUICtrlSetTip($idBtnFolder,  "Открыть папку выбранного проекта в Проводнике")
	GUICtrlSetTip($idBtnRefresh, "Перечитать список проектов в папке output\")
	GUICtrlSetTip($idBtnClose,   "Закрыть окно проектов")

	Local $aProjPaths[0]
	Local $aProjTypes[0]
	_FillProjectsList($idLV, $sOutBase, $aProjPaths, $aProjTypes)

	GUISetState(@SW_SHOW, $hDlg)

	While 1
		Local $aMPrj = GUIGetMsg(1)
		If $aMPrj[0] = 0 Then
			_Prev_Tick()
			ContinueLoop
		EndIf
		If $aMPrj[1] <> $hDlg Then ContinueLoop
		Switch $aMPrj[0]
			Case $GUI_EVENT_CLOSE, $idBtnClose
				ExitLoop

			Case $idBtnRefresh
				_FillProjectsList($idLV, $sOutBase, $aProjPaths, $aProjTypes)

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

				Local $sSelDir  = $aProjPaths[$iSel]
				Local $sSelType = $aProjTypes[$iSel]

				If $sSelType = "SRT" Then
					Local $sSIni = $sSelDir & "\srt_project.ini"
					Local $sSTitle = IniRead($sSIni, "SRT", "Title", StringRegExpReplace($sSelDir, "^.*\\", ""))
					Local $sTrSrt  = IniRead($sSIni, "SRT", "TranslatedSrt", "")
					Local $sSrcSrt = IniRead($sSIni, "SRT", "SourceSrt", "")
					Local $sVid    = IniRead($sSIni, "SRT", "VideoFile", "")
					Local $sLang   = IniRead($sSIni, "SRT", "Lang", "Русский")
					Local $sAsrL   = IniRead($sSIni, "SRT", "AsrLang", "")

					Local $sPickSrt = ($sTrSrt <> "" And FileExists($sTrSrt)) ? $sTrSrt : $sSrcSrt
					If $sPickSrt = "" Then
						Local $aFoundSrt = _FileListToArray($sSelDir, "*.srt", $FLTA_FILES)
						If Not @error And $aFoundSrt[0] > 0 Then $sPickSrt = $sSelDir & "\" & $aFoundSrt[1]
					EndIf

					GUICtrlSetData($idInSrt, $sPickSrt)
					GUICtrlSetData($idInVideo, $sVid)
					If $sLang <> "" Then GUICtrlSetData($idCmbSrtLang, $sLang)
					If $sAsrL <> "" Then $g_sSrtAsrLang = $sAsrL

					Local $iSWav = _CountFiles($sSelDir & "\wav", "srt_*.wav")
					_SaveSettings()
					_Log("[SRT] Загружен проект: " & $sSTitle & " (" & $sSelDir & ")")
					GUICtrlSetData($idLblStatus, "[SRT] Проект загружен: " & $sSTitle & " (WAV: " & $iSWav & ")")
					If $g_hPrevGUI <> 0 Then _Prev_ReloadProject()
					ExitLoop
				EndIf

				Local $sIni    = $sSelDir & "\project.ini"
				Local $sTitle  = IniRead($sIni, "Project", "OriginalTitle", "")

				$g_sActiveProjDir = $sSelDir
				Local $sDispTitle = ($sTitle <> "") ? $sTitle : StringRegExpReplace($sSelDir, "^.*\\", "")
				GUICtrlSetData($idInBook, "[Проект загружен] " & $sDispTitle)
				_SetSplitControlsLocked(True)
				$g_bSkipDone = (IniRead($g_sStateFile, "Stages", "Skip", "1") = "1")

				Local $sPModel  = IniRead($sIni, "Engine", "Model", "")
				Local $sPVoice  = IniRead($sIni, "Engine", "Voice", "")
				Local $sPVMale  = IniRead($sIni, "Engine", "VoiceMale", "Нет")
				Local $sPVFem   = IniRead($sIni, "Engine", "VoiceFemale", "Нет")
				Local $sPVram   = IniRead($sIni, "Engine", "VramProfile", "")
				Local $sPTemp   = IniRead($sIni, "Sampling", "Temp", "")
				Local $sPTopP   = IniRead($sIni, "Sampling", "TopP", "")
				Local $sPTopK   = IniRead($sIni, "Sampling", "TopK", "")

				If $sPModel <> "" Then
					If Not FileExists($sPModel) And FileExists($g_sModelsDir & "\" & $sPModel) Then $sPModel = $g_sModelsDir & "\" & $sPModel
					$g_sDramaModel = $sPModel
				EndIf
				If $sPVoice  <> "" Then GUICtrlSetData($idCmbVoiceAuthor, $sPVoice)
				GUICtrlSetData($idCmbVoiceMale,   ($sPVMale <> "") ? $sPVMale : "Нет")
				GUICtrlSetData($idCmbVoiceFemale, ($sPVFem  <> "") ? $sPVFem  : "Нет")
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
				If $g_hMusicGUI <> 0 Then _Music_RefreshTracksList()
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
	_Prev_ShutdownProcess()
	_Music_StopPlayback()
	SoundPlay("")
	_PreventSleep(False)
EndFunc

Func _MakeLabel($sText, $iX, $iY, $iW, $iH)
	Local $id = GUICtrlCreateLabel($sText, _S($iX), _S($iY), _S($iW), _S($iH))
	GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor(-1, 0x2B2118)
	Return $id
EndFunc

Func _SetActionButtonsState($bRunning)
	Local $iMainState = $bRunning ? $GUI_DISABLE : $GUI_ENABLE
	Local $iStopState = $bRunning ? $GUI_ENABLE : $GUI_DISABLE
	GUICtrlSetState($idBtnCharMap,      $iMainState)
	GUICtrlSetState($idBtnCharMapClean, $iMainState)
	GUICtrlSetState($idBtnTag,      $iMainState)
	GUICtrlSetState($idBtnStart,    $iMainState)
	GUICtrlSetState($idBtnQcRun,    $iMainState)
	GUICtrlSetState($idBtnQcReport, $iMainState)
	GUICtrlSetState($idBtnMp3,      $iMainState)
	GUICtrlSetState($idBtnSettings, $iMainState)
	GUICtrlSetState($idBtnProjects, $iMainState)
	GUICtrlSetState($idBtnSrtTrans, $iMainState)
	GUICtrlSetState($idBtnSrtAsr,   $iMainState)
	GUICtrlSetState($idBtnSrtDub,   $iMainState)
	GUICtrlSetState($idBtnSrtMix,   $iMainState)
	GUICtrlSetState($idBtnStop,     $iStopState)
	_Prev_SetBusyMode($bRunning)
	_Music_SetBusyMode($bRunning)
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

EndFunc

Func _CheckEnvironment()
	Local $sCli    = $g_sBinDir & "\audiocpp_cli.exe"
	Local $sFfmpeg = $g_sBinDir & "\ffmpeg.exe"
	Local $s7za    = $g_sBinDir & "\7za.exe"

	If Not FileExists($sFfmpeg) Then _Log("ВНИМАНИЕ: не найден Bin\ffmpeg.exe")
	If Not FileExists($s7za)    Then _Log("ВНИМАНИЕ: не найден Bin\7za.exe (нужен для .fb2.zip)")

	If Not FileExists($sCli) Then
		_SetPngOnPic($idLampCuda, $g_sPngRed, _S(72), _S(56), _S(24), _S(24))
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

			_SetPngOnPic($idLampCuda, $g_sPngGreen, _S(72), _S(56), _S(24), _S(24))
			If $bHasNv Then
				GUICtrlSetData($idLblCuda, "CUDA: " & $g_sGpuName & " (" & $fGb & " ГБ VRAM -> авто " & $g_iAutoCpuLayers & " слоев в RAM)")
				_Log("CUDA готов: " & $g_sGpuName & " (" & $g_iDetectedVramMB & " MiB). Авто-профиль: --moe-cpu-expert-layers " & $g_iAutoCpuLayers)
				Local $sVramTier = ($iNvFree >= 16000) ? "16+ ГБ" : (($iNvFree >= 11000) ? "16 ГБ" : "8 ГБ")
				_Log("VRAM (nvidia-smi): свободно " & $iNvFree & " MiB из " & $iNvTotal & " MiB (занято " & $iNvUsed & " MiB) -> рекомендуемый профиль LLM: " & $sVramTier & ".")
			Else
				GUICtrlSetData($idLblCuda, "CUDA: " & $g_sGpuName & " (" & $fGb & " ГБ VRAM -> авто " & $g_iAutoCpuLayers & " слоев в RAM)")
				_Log("CUDA готов: " & $g_sGpuName & " (" & $g_iDetectedVramMB & " MiB). Авто-профиль: --moe-cpu-expert-layers " & $g_iAutoCpuLayers)
				_Log("ВНИМАНИЕ: не удалось проверить занятость видеопамяти через nvidia-smi.")
			EndIf
		Else
			_SetPngOnPic($idLampCuda, $g_sPngRed, _S(72), _S(56), _S(24), _S(24))
			GUICtrlSetData($idLblCuda, "CUDA / Drama 3: видеокарта CUDA не обнаружена")
			_Log("ОШИБКА: CUDA-устройство не найдено в выводе audiocpp_cli --list-devices")
		EndIf
	EndIf

	_CheckLlamaServer()
	_CheckWhisperQc()
EndFunc

Func _CheckLlamaServer()
	If FileExists($g_sLlamaExe) Then
		_SetPngOnPic($idLampLlama, $g_sPngGreen, _S(72), _S(88), _S(24), _S(24))
		GUICtrlSetData($idLblLlamaSt, "готов")
		_Log("llama-server готов: " & $g_sLlamaExe)
	Else
		_SetPngOnPic($idLampLlama, $g_sPngRed, _S(72), _S(88), _S(24), _S(24))
		GUICtrlSetData($idLblLlamaSt, "не найден llama-server.exe")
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

Func _ResolveModelPathFromIni($sVal)
	$sVal = StringStripWS($sVal, 3)
	If $sVal <> "" And Not FileExists($sVal) And FileExists($g_sModelsDir & "\" & $sVal) Then
		Return $g_sModelsDir & "\" & $sVal
	EndIf
	Return $sVal
EndFunc

Func _EnsureStateFileTemplate()
	If FileExists($g_sStateFile) And FileGetSize($g_sStateFile) > 20 Then Return
	Local $sTpl = _
			"; =========================================================" & @CRLF & _
			"; AudiobookCombine v17 - Служебный файл состояния (combine.state)" & @CRLF & _
			"; Перезаписывается программой автоматически. Ручные настройки дакинга и музыки - в settings.ini." & @CRLF & _
			"; =========================================================" & @CRLF & @CRLF & _
			"; Последние пути книги и активного проекта" & @CRLF & _
			"[Paths]" & @CRLF & @CRLF & _
			"; Пути к GGUF-моделям (Drama 3, LLM, CrispASR)" & @CRLF & _
			"[Models]" & @CRLF & @CRLF & _
			"; Выбранные голоса дикторов и профиль VRAM" & @CRLF & _
			"[Engine]" & @CRLF & @CRLF & _
			"; Последние пути субтитров, видео и языки SRT" & @CRLF & _
			"[SRT]" & @CRLF & @CRLF & _
			"; Параметры сэмплирования Drama 3" & @CRLF & _
			"[Sampling]" & @CRLF & @CRLF & _
			"; Флаги этапов (нарезка, пропуск готовых, авто-QC)" & @CRLF & _
			"[Stages]" & @CRLF & @CRLF & _
			"; Последние положения слайдеров и режима панели музыки" & @CRLF & _
			"[Music_State]" & @CRLF
	Local $hOut = FileOpen($g_sStateFile, 2 + 512) ; ANSI (совместимо с WinAPI IniRead/IniWrite)
	If $hOut <> -1 Then
		FileWrite($hOut, $sTpl)
		FileClose($hOut)
	EndIf
EndFunc

Func _EnsureUserSettingsIniDefaults($sDuck = "0.30", $sHold = "0.50", $sDelay = "250")
	Local $bNeedCreate = (Not FileExists($g_sIniFile) Or FileGetSize($g_sIniFile) < 10)
	If $bNeedCreate Then
		Local $sBlock = _
				"; =========================================================" & @CRLF & _
				"; AudiobookCombine v17 - Пользовательские настройки (settings.ini)" & @CRLF & _
				"; Файл предназначен для ручной правки. Служебные пути и состояние хранятся в combine.state." & @CRLF & _
				"; =========================================================" & @CRLF & @CRLF & _
				"[SRT_Mix]" & @CRLF & _
				"; Уровень громкости оригинала при дакинге во время озвучки (0.05..0.95 или 5..95%; по умолчанию 0.30 = 30%)" & @CRLF & _
				"DuckLevel=" & $sDuck & @CRLF & _
				"; Время удержания приглушения после окончания фразы, в секундах (0.05..3.00; по умолчанию 0.50)" & @CRLF & _
				"DuckHoldSec=" & $sHold & @CRLF & _
				"; Задержка старта русской озвучки для закадрового эффекта, в мс (0..1500; 0 = отключить, по умолчанию 250)" & @CRLF & _
				"VoiceoverDelayMs=" & $sDelay & @CRLF & @CRLF & _
				"[Music_Mix]" & @CRLF & _
				"; Громкость фоновой музыки под голосом при сборке MP3, в дБ (-35.0..-6.0; по умолчанию -20.0)" & @CRLF & _
				"MusicVolumeDb=-20.0" & @CRLF & _
				"; Длительность плавного входа и выхода (фейда) музыки, в секундах (1.0..10.0; по умолчанию 3.5)" & @CRLF & _
				"FadeSec=3.5" & @CRLF & _
				"; Минимальная пауза тишины между музыкальными вставками, в секундах (30..600; по умолчанию 150 = 2.5 мин)" & @CRLF & _
				"SilenceMinSec=150" & @CRLF & _
				"; Глубина дополнительного дакинга музыки под голосом, в дБ (0.0..12.0; по умолчанию 4.0)" & @CRLF & _
				"DuckDepthDb=4.0" & @CRLF & _
				"; Выключать/приглушать музыку во время интенсивных диалогов (1 = да, 0 = нет)" & @CRLF & _
				"DialogueMute=1" & @CRLF & @CRLF & _
				"[UI]" & @CRLF & _
				"; Системный DPI-скейлинг интерфейса (1 = масштабировать под Windows DPI, 0 = не масштабировать)" & @CRLF & _
				"DpiScale=1" & @CRLF
		Local $hOut = FileOpen($g_sIniFile, 2 + 512)
		If $hOut <> -1 Then
			FileWrite($hOut, $sBlock)
			FileClose($hOut)
		EndIf
		Return
	EndIf

	; Дописываем недостающие секции, не затирая правки пользователя
	Local $aSecSrt = IniReadSection($g_sIniFile, "SRT_Mix")
	If @error Then
		Local $hA1 = FileOpen($g_sIniFile, 1 + 512)
		If $hA1 <> -1 Then
			FileWrite($hA1, @CRLF & _
					"[SRT_Mix]" & @CRLF & _
					"; Уровень громкости оригинала при дакинге (0.05..0.95; по умолчанию 0.30)" & @CRLF & _
					"DuckLevel=" & $sDuck & @CRLF & _
					"; Время удержания приглушения, сек (0.05..3.00; по умолчанию 0.50)" & @CRLF & _
					"DuckHoldSec=" & $sHold & @CRLF & _
					"; Задержка старта озвучки, мс (0..1500; по умолчанию 250)" & @CRLF & _
					"VoiceoverDelayMs=" & $sDelay & @CRLF)
			FileClose($hA1)
		EndIf
	EndIf

	Local $aSecMus = IniReadSection($g_sIniFile, "Music_Mix")
	If @error Then
		Local $hA2 = FileOpen($g_sIniFile, 1 + 512)
		If $hA2 <> -1 Then
			FileWrite($hA2, @CRLF & _
					"[Music_Mix]" & @CRLF & _
					"; Громкость фоновой музыки под голосом при сборке MP3, в дБ (-35.0..-6.0; по умолчанию -20.0)" & @CRLF & _
					"MusicVolumeDb=-20.0" & @CRLF & _
					"; Длительность плавного входа/выхода (фейда), сек (1.0..10.0; по умолчанию 3.5)" & @CRLF & _
					"FadeSec=3.5" & @CRLF & _
					"; Минимальная пауза тишины между музыкальными вставками, сек (30..600; по умолчанию 150)" & @CRLF & _
					"SilenceMinSec=150" & @CRLF & _
					"; Глубина дакинга музыки под голосом, дБ (0.0..12.0; по умолчанию 4.0)" & @CRLF & _
					"DuckDepthDb=4.0" & @CRLF & _
					"; Выключать музыку во время интенсивных диалогов (1 = да, 0 = нет)" & @CRLF & _
					"DialogueMute=1" & @CRLF)
			FileClose($hA2)
		EndIf
	EndIf

	Local $aSecUi = IniReadSection($g_sIniFile, "UI")
	If @error Then
		Local $hA3 = FileOpen($g_sIniFile, 1 + 512)
		If $hA3 <> -1 Then
			FileWrite($hA3, @CRLF & _
					"[UI]" & @CRLF & _
					"; Системный DPI-скейлинг интерфейса (1 = масштабировать под Windows DPI, 0 = не масштабировать)" & @CRLF & _
					"DpiScale=1" & @CRLF)
			FileClose($hA3)
		EndIf
	EndIf
EndFunc

; Мягкая миграция со старого единого settings.ini (v16) на combine.state + чистый settings.ini (v17)
Func _MigrateLegacySettingsIni()
	If FileExists($g_sStateFile) Then Return
	If Not FileExists($g_sIniFile) Then
		_EnsureStateFileTemplate()
		_EnsureUserSettingsIniDefaults()
		Return
	EndIf

	Local $aOldModels = IniReadSection($g_sIniFile, "Models")
	Local $aOldPaths  = IniReadSection($g_sIniFile, "Paths")
	Local $aOldEngine = IniReadSection($g_sIniFile, "Engine")
	If @error And Not IsArray($aOldModels) And Not IsArray($aOldPaths) Then
		_EnsureStateFileTemplate()
		_EnsureUserSettingsIniDefaults()
		Return
	EndIf

	_EnsureStateFileTemplate()
	Local $aSysSecs[6] = ["Paths", "Models", "Engine", "SRT", "Sampling", "Stages"]
	For $s = 0 To UBound($aSysSecs) - 1
		Local $aKV = IniReadSection($g_sIniFile, $aSysSecs[$s])
		If Not @error And IsArray($aKV) Then
			For $k = 1 To $aKV[0][0]
				IniWrite($g_sStateFile, $aSysSecs[$s], $aKV[$k][0], $aKV[$k][1])
			Next
		EndIf
	Next

	Local $sOldDuck  = IniRead($g_sIniFile, "SRT_Mix", "DuckLevel", "0.30")
	Local $sOldHold  = IniRead($g_sIniFile, "SRT_Mix", "DuckHoldSec", "0.50")
	Local $sOldDelay = IniRead($g_sIniFile, "SRT_Mix", "VoiceoverDelayMs", "250")

	FileDelete($g_sIniFile)
	_EnsureUserSettingsIniDefaults($sOldDuck, $sOldHold, $sOldDelay)
	_Log("Миграция v17: служебные настройки перенесены в combine.state, settings.ini очищен для ручных параметров.")
EndFunc

Func _LoadSettings()
	_MigrateLegacySettingsIni()
	_EnsureStateFileTemplate()

	Local $sActiveProj = IniRead($g_sStateFile, "Paths", "ActiveProjDir", "")
	If $sActiveProj <> "" And FileExists($sActiveProj & "\project.ini") And FileExists($sActiveProj & "\chunks") Then
		$g_sActiveProjDir = $sActiveProj
		Local $sPTitle = IniRead($sActiveProj & "\project.ini", "Project", "OriginalTitle", "")
		If $sPTitle = "" Then $sPTitle = StringRegExpReplace($sActiveProj, "^.*\\", "")
		GUICtrlSetData($idInBook, "[Проект загружен] " & $sPTitle)
	Else
		$g_sActiveProjDir = ""
		Local $sBook = IniRead($g_sStateFile, "Paths", "Book", "")
		If $sBook <> "" And StringLeft($sBook, 17) <> "[Проект загружен]" Then GUICtrlSetData($idInBook, $sBook)
	EndIf

	Local $sModel = IniRead($g_sStateFile, "Models", "Drama3", "")
	If $sModel = "" Then $sModel = IniRead($g_sStateFile, "Engine", "Model", "")
	If $sModel <> "" Then $g_sDramaModel = _ResolveModelPathFromIni($sModel)

	Local $sLlmModel = IniRead($g_sStateFile, "Models", "Llm", "")
	If $sLlmModel = "" Then $sLlmModel = IniRead($g_sStateFile, "Engine", "LlmModel", "")
	If $sLlmModel <> "" Then $g_sLlmModel = _ResolveModelPathFromIni($sLlmModel)

	Local $sCrispModel = IniRead($g_sStateFile, "Models", "CrispAsr", "")
	If $sCrispModel <> "" Then $g_sCrispAsrModel = _ResolveModelPathFromIni($sCrispModel)

	Local $sAceP = IniRead($g_sStateFile, "Models", "AcePreset", "")
	If $sAceP <> "" Then $g_sAcePreset = $sAceP
	Local $sAceDit = IniRead($g_sStateFile, "Models", "AceDit", "")
	$g_sAceDitModel = ($sAceDit <> "") ? _ResolveModelPathFromIni($sAceDit) : ($g_sModelsDir & "\acestep-v15-turbo-Q8_0.gguf")
	Local $sAceLm = IniRead($g_sStateFile, "Models", "AceLm", "")
	$g_sAceLmModel  = ($sAceLm <> "")  ? _ResolveModelPathFromIni($sAceLm)  : ($g_sModelsDir & "\acestep-5Hz-lm-1.7B-Q8_0.gguf")
	Local $sAceEmb = IniRead($g_sStateFile, "Models", "AceEmb", "")
	$g_sAceEmbModel = ($sAceEmb <> "") ? _ResolveModelPathFromIni($sAceEmb) : ($g_sModelsDir & "\Qwen3-Embedding-0.6B-Q8_0.gguf")

	Local $sVoice = IniRead($g_sStateFile, "Engine", "Voice", "")
	If $sVoice <> "" Then GUICtrlSetData($idCmbVoiceAuthor, $sVoice)

	Local $sVMale = IniRead($g_sStateFile, "Engine", "VoiceMale", "Нет")
	GUICtrlSetData($idCmbVoiceMale, ($sVMale <> "") ? $sVMale : "Нет")

	Local $sVFem = IniRead($g_sStateFile, "Engine", "VoiceFemale", "Нет")
	GUICtrlSetData($idCmbVoiceFemale, ($sVFem <> "") ? $sVFem : "Нет")

	Local $sVram = IniRead($g_sStateFile, "Engine", "VramProfile", "Авто")
	GUICtrlSetData($idCmbVram, $sVram)

	Local $sSrtFile = IniRead($g_sStateFile, "SRT", "SrtFile", "")
	If $sSrtFile <> "" Then GUICtrlSetData($idInSrt, $sSrtFile)

	Local $sVidFile = IniRead($g_sStateFile, "SRT", "VideoFile", "")
	If $sVidFile <> "" Then GUICtrlSetData($idInVideo, $sVidFile)

	Local $sSrtLang = IniRead($g_sStateFile, "SRT", "Lang", "Русский")
	If $sSrtLang <> "" Then GUICtrlSetData($idCmbSrtLang, $sSrtLang)

	Local $sAsrL = StringStripWS(IniRead($g_sStateFile, "SRT", "AsrLang", $g_sSrtDefaultAsrLang), 3)
	$g_sSrtAsrLang = ($sAsrL <> "") ? $sAsrL : $g_sSrtDefaultAsrLang

	GUICtrlSetData($idInTemp,      IniRead($g_sStateFile, "Sampling", "Temp", "1.0"))
	GUICtrlSetData($idInTopP,      IniRead($g_sStateFile, "Sampling", "TopP", "0.9"))
	GUICtrlSetData($idInTopK,      IniRead($g_sStateFile, "Sampling", "TopK", "4097"))
	GUICtrlSetData($idInChunkSize, IniRead($g_sStateFile, "Stages", "ChunkSize", "700"))

	If $g_sActiveProjDir <> "" Then
		_SetSplitControlsLocked(True)
	Else
		_SetSplitControlsLocked(False, IniRead($g_sStateFile, "Stages", "Split", "1") = "1")
	EndIf
	$g_bSkipDone = (IniRead($g_sStateFile, "Stages", "Skip", "1") = "1")
	GUICtrlSetState($idChkAutoQc, IniRead($g_sStateFile, "Stages", "AutoQc", "0") = "1" ? $GUI_CHECKED : $GUI_UNCHECKED)

	; Состояние панели музыки
	$g_sMusicStyleKey  = IniRead($g_sStateFile, "Music_State", "StyleKey", "detective")
	$g_iMusicSlTempo   = Int(Number(IniRead($g_sStateFile, "Music_State", "SlTempo", "30")))
	$g_iMusicSlMood    = Int(Number(IniRead($g_sStateFile, "Music_State", "SlMood", "50")))
	$g_iMusicSlDrums   = Int(Number(IniRead($g_sStateFile, "Music_State", "SlDrums", "0")))
	$g_iMusicSlDensity = Int(Number(IniRead($g_sStateFile, "Music_State", "SlDensity", "25")))
	$g_iMusicSlVar     = Int(Number(IniRead($g_sStateFile, "Music_State", "SlVar", "50")))
	$g_sMusicPackMode  = IniRead($g_sStateFile, "Music_State", "PackMode", "3 трека (calm)")
	$g_sMusicDurMode   = IniRead($g_sStateFile, "Music_State", "DurMode", "90 сек (книга)")
	$g_bMusicMixEnable = (IniRead($g_sStateFile, "Music_State", "MixEnable", "0") = "1")
	$g_bMusicManualPrompt = (IniRead($g_sStateFile, "Music_State", "ManualPrompt", "0") = "1")

	_LoadSrtMixSettingsFromIni()
	_LoadMusicMixSettingsFromIni()
EndFunc

Func _LoadSrtMixSettingsFromIni()
	_EnsureUserSettingsIniDefaults()
	Local $sDuck = StringStripWS(IniRead($g_sIniFile, "SRT_Mix", "DuckLevel", "0.30"), 8)
	$sDuck = StringReplace(StringReplace($sDuck, "%", ""), ",", ".")
	If StringRegExp($sDuck, "^[0-9]+(?:\.[0-9]+)?$") Then
		Local $fDuck = Number($sDuck)
		If $fDuck > 1.0 And $fDuck <= 100.0 Then $fDuck /= 100.0
		If $fDuck < 0.05 Then $fDuck = 0.05
		If $fDuck > 0.95 Then $fDuck = 0.95
		$g_fSrtDuckLevel = $fDuck
	Else
		$g_fSrtDuckLevel = 0.30
	EndIf

	Local $sHold = StringStripWS(IniRead($g_sIniFile, "SRT_Mix", "DuckHoldSec", "0.50"), 8)
	$sHold = StringReplace($sHold, ",", ".")
	If StringRegExp($sHold, "^[0-9]+(?:\.[0-9]+)?$") Then
		Local $fHold = Number($sHold)
		If $fHold < 0.05 Then $fHold = 0.05
		If $fHold > 3.00 Then $fHold = 3.00
		$g_fSrtDuckHoldSec = $fHold
	Else
		$g_fSrtDuckHoldSec = 0.50
	EndIf

	Local $sDel = StringStripWS(IniRead($g_sIniFile, "SRT_Mix", "VoiceoverDelayMs", "250"), 8)
	$sDel = StringReplace($sDel, ",", ".")
	If StringRegExp($sDel, "^[0-9]+(?:\.[0-9]+)?$") Then
		Local $iDel = Int(Round(Number($sDel)))
		If $iDel < 0 Then $iDel = 0
		If $iDel > 1500 Then $iDel = 1500
		$g_iSrtVoiceoverDelayMs = $iDel
	Else
		$g_iSrtVoiceoverDelayMs = 250
	EndIf
EndFunc

Func _LoadMusicMixSettingsFromIni()
	_EnsureUserSettingsIniDefaults()
	Local $sVol = StringReplace(StringStripWS(IniRead($g_sIniFile, "Music_Mix", "MusicVolumeDb", "-20.0"), 8), ",", ".")
	If StringRegExp($sVol, "^-?[0-9]+(?:\.[0-9]+)?$") Then
		$g_fMusicVolDb = Number($sVol)
		If $g_fMusicVolDb < -35.0 Then $g_fMusicVolDb = -35.0
		If $g_fMusicVolDb > -6.0 Then $g_fMusicVolDb = -6.0
	Else
		$g_fMusicVolDb = -20.0
	EndIf

	Local $sFade = StringReplace(StringStripWS(IniRead($g_sIniFile, "Music_Mix", "FadeSec", "3.5"), 8), ",", ".")
	If StringRegExp($sFade, "^[0-9]+(?:\.[0-9]+)?$") Then
		$g_fMusicFadeSec = Number($sFade)
		If $g_fMusicFadeSec < 1.0 Then $g_fMusicFadeSec = 1.0
		If $g_fMusicFadeSec > 10.0 Then $g_fMusicFadeSec = 10.0
	Else
		$g_fMusicFadeSec = 3.5
	EndIf

	Local $sSil = StringStripWS(IniRead($g_sIniFile, "Music_Mix", "SilenceMinSec", "150"), 8)
	If StringRegExp($sSil, "^[0-9]+$") Then
		$g_iMusicSilenceMinSec = Int(Number($sSil))
		If $g_iMusicSilenceMinSec < 30 Then $g_iMusicSilenceMinSec = 30
		If $g_iMusicSilenceMinSec > 600 Then $g_iMusicSilenceMinSec = 600
	Else
		$g_iMusicSilenceMinSec = 150
	EndIf

	Local $sDk = StringReplace(StringStripWS(IniRead($g_sIniFile, "Music_Mix", "DuckDepthDb", "4.0"), 8), ",", ".")
	If StringRegExp($sDk, "^[0-9]+(?:\.[0-9]+)?$") Then
		$g_fMusicDuckDepthDb = Number($sDk)
		If $g_fMusicDuckDepthDb < 0.0 Then $g_fMusicDuckDepthDb = 0.0
		If $g_fMusicDuckDepthDb > 12.0 Then $g_fMusicDuckDepthDb = 12.0
	Else
		$g_fMusicDuckDepthDb = 4.0
	EndIf

	$g_bMusicDialogueMute = (IniRead($g_sIniFile, "Music_Mix", "DialogueMute", "1") = "1")
EndFunc

Func _SaveSettings()
	_EnsureStateFileTemplate()
	Local $sBookField = StringStripWS(GUICtrlRead($idInBook), 3)
	If StringLeft($sBookField, 17) <> "[Проект загружен]" Then
		IniWrite($g_sStateFile, "Paths", "Book", $sBookField)
	EndIf
	IniWrite($g_sStateFile, "Paths", "ActiveProjDir", $g_sActiveProjDir)

	IniWrite($g_sStateFile, "Models", "Drama3",     $g_sDramaModel)
	IniWrite($g_sStateFile, "Models", "Llm",        $g_sLlmModel)
	IniWrite($g_sStateFile, "Models", "CrispAsr",   $g_sCrispAsrModel)
	IniWrite($g_sStateFile, "Models", "AcePreset",  $g_sAcePreset)
	IniWrite($g_sStateFile, "Models", "AceDit",     $g_sAceDitModel)
	IniWrite($g_sStateFile, "Models", "AceLm",      $g_sAceLmModel)
	IniWrite($g_sStateFile, "Models", "AceEmb",     $g_sAceEmbModel)

	IniWrite($g_sStateFile, "Engine", "Voice",       GUICtrlRead($idCmbVoiceAuthor))
	IniWrite($g_sStateFile, "Engine", "VoiceMale",   GUICtrlRead($idCmbVoiceMale))
	IniWrite($g_sStateFile, "Engine", "VoiceFemale", GUICtrlRead($idCmbVoiceFemale))
	IniWrite($g_sStateFile, "Engine", "VramProfile", GUICtrlRead($idCmbVram))

	IniWrite($g_sStateFile, "SRT", "SrtFile",    StringStripWS(GUICtrlRead($idInSrt), 3))
	IniWrite($g_sStateFile, "SRT", "VideoFile",  StringStripWS(GUICtrlRead($idInVideo), 3))
	IniWrite($g_sStateFile, "SRT", "Lang",       StringStripWS(GUICtrlRead($idCmbSrtLang), 3))
	IniWrite($g_sStateFile, "SRT", "AsrLang",    $g_sSrtAsrLang)

	IniWrite($g_sStateFile, "Sampling", "Temp", GUICtrlRead($idInTemp))
	IniWrite($g_sStateFile, "Sampling", "TopP", GUICtrlRead($idInTopP))
	IniWrite($g_sStateFile, "Sampling", "TopK", GUICtrlRead($idInTopK))

	IniWrite($g_sStateFile, "Stages", "ChunkSize", GUICtrlRead($idInChunkSize))
	IniWrite($g_sStateFile, "Stages", "Split",  BitAND(GUICtrlRead($idChkSplit),  $GUI_CHECKED) ? "1" : "0")
	IniWrite($g_sStateFile, "Stages", "Skip",   $g_bSkipDone ? "1" : "0")
	IniWrite($g_sStateFile, "Stages", "AutoQc", BitAND(GUICtrlRead($idChkAutoQc), $GUI_CHECKED) ? "1" : "0")

	IniWrite($g_sStateFile, "Music_State", "StyleKey",  $g_sMusicStyleKey)
	IniWrite($g_sStateFile, "Music_State", "SlTempo",   $g_iMusicSlTempo)
	IniWrite($g_sStateFile, "Music_State", "SlMood",    $g_iMusicSlMood)
	IniWrite($g_sStateFile, "Music_State", "SlDrums",   $g_iMusicSlDrums)
	IniWrite($g_sStateFile, "Music_State", "SlDensity", $g_iMusicSlDensity)
	IniWrite($g_sStateFile, "Music_State", "SlVar",     $g_iMusicSlVar)
	IniWrite($g_sStateFile, "Music_State", "PackMode",  $g_sMusicPackMode)
	IniWrite($g_sStateFile, "Music_State", "DurMode",   $g_sMusicDurMode)
	IniWrite($g_sStateFile, "Music_State", "MixEnable", $g_bMusicMixEnable ? "1" : "0")
	IniWrite($g_sStateFile, "Music_State", "ManualPrompt", $g_bMusicManualPrompt ? "1" : "0")
EndFunc

Func _SaveProjectEngineSettings($sProjDir)
	Local $sProjIni = $sProjDir & "\project.ini"
	IniWrite($sProjIni, "Engine", "Model",       $g_sDramaModel)
	IniWrite($sProjIni, "Engine", "Voice",       GUICtrlRead($idCmbVoiceAuthor))
	IniWrite($sProjIni, "Engine", "VoiceMale",   GUICtrlRead($idCmbVoiceMale))
	IniWrite($sProjIni, "Engine", "VoiceFemale", GUICtrlRead($idCmbVoiceFemale))
	IniWrite($sProjIni, "Engine", "VramProfile", GUICtrlRead($idCmbVram))
	IniWrite($sProjIni, "Sampling", "Temp",      GUICtrlRead($idInTemp))
	IniWrite($sProjIni, "Sampling", "TopP",      GUICtrlRead($idInTopP))
	IniWrite($sProjIni, "Sampling", "TopK",      GUICtrlRead($idInTopK))
EndFunc

; =========================================================
; КОНВЕРТАЦИЯ ГОЛОСА (MP3 -> WAV)
; =========================================================

; =========================================================
; ТРАНСЛИТЕРАЦИЯ И ОЧИСТКА ИМЁН (ASCII для CLI)
; =========================================================

; =========================================================
; РАСПАКОВКА .FB2.ZIP ЧЕРЕЗ 7za.exe
; =========================================================

; =========================================================
; ПОДГОТОВКА ПРОЕКТА И НАРЕЗКА КНИГИ (.FB2 / .FB2.ZIP / .TXT)
; =========================================================


; =========================================================
; LLAMA.CPP: ЗАПУСК LLAMA-SERVER И ТЕГИРОВАНИЕ
; =========================================================

Func _LlamaStart(ByRef $sModelPath, $iReasoningBudget = 0)
	_LlamaStop(True)

	If Not _EnsureModelAvailable($sModelPath, "llm") Then
		_Log("ОШИБКА: LLM-модель не найдена и не была загружена.")
		Return False
	EndIf
	If $sModelPath <> "" And $g_sLlmModel <> $sModelPath Then
		$g_sLlmModel = $sModelPath
		_SaveSettings()
	EndIf

	If Not _CheckVramBeforeLaunch("llama-server", $sModelPath) Then Return False

	If FileExists($g_sLlamaLogFile) And FileGetSize($g_sLlamaLogFile) > $g_iLlamaLogMaxBytes Then
		FileDelete($g_sLlamaLogFile)
		_Log("Лог llama_server.log превысил 2 МБ и был очищен.")
	EndIf

	; Динамический расчёт параметров запуска от (свободная VRAM - размер GGUF)
	Local $iTotal = 0, $iUsed = 0, $iFree = 0
	Local $iModelMB = Int(FileGetSize($sModelPath) / 1048576)
	Local $sDynFlags = "-ngl 99 -fit on -fitt 1536 -c 8192 -ctk q8_0 -ctv q8_0"
	Local $sProfileNote = "сбалансированный"

	If _GetNvidiaVram($iTotal, $iUsed, $iFree) And $iModelMB > 0 Then
		Local $iHeadroomMB = $iFree - $iModelMB
		If $iHeadroomMB >= 2560 Then
			$sDynFlags = "-ngl 99 -fit on -fitt 1024 -c 16384"
			$sProfileNote = "свободный (запас +" & $iHeadroomMB & " MiB, ctx=16384)"
		ElseIf $iHeadroomMB >= 512 Then
			$sDynFlags = "-ngl 99 -fit on -fitt 1536 -c 8192 -ctk q8_0 -ctv q8_0"
			$sProfileNote = "впритык (запас +" & $iHeadroomMB & " MiB, ctx=8192, KV=q8_0)"
		Else
			$sDynFlags = "-fit on -fitt 1536 -c 4096 -ctk q8_0 -ctv q8_0"
			$sProfileNote = "выгрузка в RAM (запас " & $iHeadroomMB & " MiB, ctx=4096, KV=q8_0)"
		EndIf
	EndIf

	; Условный --reasoning-budget только для думающих моделей (по download.ini или имени файла)
	Local $sReasonFlag = ""
	If _IsThinkingModel($sModelPath) Then
		$sReasonFlag = " --reasoning-budget " & Int($iReasoningBudget)
	EndIf

	; Рабочая папка Bin\, чтобы подхватывались общие cublas64_13.dll / cublasLt64_13.dll / cudart64_13.dll
	Local $sCmd = '"' & $g_sLlamaExe & '" -m "' & $sModelPath & '" ' & $sDynFlags & ' -np 1 --port ' & $g_iLlamaPort & $sReasonFlag
	_Log("Динамический профиль LLM (" & $iModelMB & " MiB GGUF): " & $sProfileNote & ($sReasonFlag <> "" ? " | thinking budget=" & Int($iReasoningBudget) : " | non-thinking"))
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
		Local $aM1 = GUIGetMsg(1)
		_Prev_Tick()
		If $g_hPrevGUI <> 0 And $aM1[1] = $g_hPrevGUI Then
			_Prev_HandleMsg($aM1[0])
		ElseIf $aM1[1] = $hGUI Then
			Switch $aM1[0]
				Case $idBtnStop
					$g_bStopRequested = True
					_LlamaStop()
					Return False
				Case $idBtnSrtPreview
					_Prev_Toggle()
				Case $GUI_EVENT_CLOSE
					$g_bStopRequested = True
					_Prev_Close()
					_LlamaStop()
					_SaveSettings()
					Exit
			EndSwitch
		EndIf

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

	If Not _EnsureModelAvailable($g_sLlmModel, "llm") Then
		_FinishPipeline("ОШИБКА: не выбрана или не найдена LLM-модель (.gguf) - укажите путь в «Настройки...».")
		Return
	EndIf
	Local $sModelPath = StringStripWS($g_sLlmModel, 3)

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
		_WriteUtf8NoBom($sCharMapFile, _GetCharMapHeaderComment() & $sCharMap)
		DirRemove($sTempMapDir, 1)
		GUICtrlSetData($idProgress, 100)
		If $bFromTagBtn Then
			_FinishPipeline("Сырая карта characters.txt готова. Проверьте строку (я), сохраните файл и нажмите «Карта готова».")
		Else
			_FinishPipeline("Сырая карта готова: " & $sCharMapFile & " (проверьте (я) и нажмите «Карта готова»).")
		EndIf
		ShellExecute($sCharMapFile)
		Return True
	Else
		DirRemove($sTempMapDir, 1)
		_FinishPipeline("ВНИМАНИЕ: карта персонажей получилась пустой.")
		Return False
	EndIf
EndFunc

Func _GetCharMapHeaderComment()
	Return "# ПРОВЕРЬТЕ КАРТУ ПЕРЕД ЗАПУСКОМ ПРОХОДА 2 (строки с # игнорируются):" & @CRLF & _
			"# 1. Слово (я) должно быть ТОЛЬКО в одной строке - у главного героя-рассказчика." & @CRLF & _
			"# 2. В скобках у (я) оставьте все имена/прозвища героя и уберите чужих персонажей." & @CRLF & _
			"# 3. В описании голоса у (я) НЕ должно быть слов male или female." & @CRLF & _
			"# 4. Удалите явный мусор, если заметите, сохраните файл и нажмите «Карта готова»." & @CRLF & @CRLF
EndFunc

Func _StripNarratorGender($sVoiceTags, ByRef $bWasFixed)
	Local $sOrig = $sVoiceTags
	$sVoiceTags = StringRegExpReplace($sVoiceTags, "(?i)\b(?:fe)?male\s+voice\b", "voice")
	$sVoiceTags = StringRegExpReplace($sVoiceTags, "(?i)\b(?:fe)?male\b,?\s*", "")
	$sVoiceTags = StringRegExpReplace($sVoiceTags, ",\s*,", ",")
	$sVoiceTags = StringRegExpReplace($sVoiceTags, "\s{2,}", " ")
	$sVoiceTags = StringStripWS($sVoiceTags, 3)
	If $sVoiceTags <> $sOrig Then $bWasFixed = True
	Return $sVoiceTags
EndFunc

Func _StripCharMapCommentsAndValidate($sRawText, ByRef $iNarratorCnt, ByRef $bFixedMale)
	$iNarratorCnt = 0
	$bFixedMale = False
	Local $sNorm = StringReplace($sRawText, @CRLF, @LF)
	$sNorm = StringReplace($sNorm, @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)
	Local $sOut = ""

	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Or StringLeft($sL, 1) = "#" Then ContinueLoop

		Local $iBar = StringInStr($sL, "|")
		If $iBar > 1 Then
			Local $sLeft  = StringStripWS(StringLeft($sL, $iBar - 1), 3)
			Local $sRight = StringStripWS(StringMid($sL, $iBar + 1), 3)
			If _IsNarratorCharLeft($sLeft) Then
				$iNarratorCnt += 1
				$sRight = _StripNarratorGender($sRight, $bFixedMale)
				$sL = $sLeft & " | " & $sRight
			EndIf
		EndIf

		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $sL
	Next
	Return $sOut
EndFunc

Func _IsCharGarbageName($sCoreName)
	Local $sLow = StringLower(StringStripWS($sCoreName, 3))
	If $sLow = "" Then Return True
	; Нарицательные роли, национальности, родство
	If StringRegExp($sLow, "^(?:первый|второй|третий|главный|старый|молодой|незнакомый)?\s*(?:китаец|русский|японец|американец|индус|кореец|ветеран|дамочка|крупье|псих|телохранитель|охранник|охранница|девушка|парень|мужчина|женщина|старик|старуха|прохожий|официант|продавец|водитель|незнакомец|незнакомка|солдат|боец|полицейский|врач|доктор|бармен|хозяин|хозяйка|сосед|соседка|голос|толпа|уродец)$") Then
		Return True
	EndIf
	If StringRegExp($sLow, "^(?:сестра|брат|отец|мать|жена|муж|сын|дочь|дед|бабка)\s+") Then
		Return True
	EndIf
	Return False
EndFunc

Func _IsCharGarbageAlias($sAlias, $sMainName)
	Local $sLow = StringLower(StringStripWS($sAlias, 3))
	If $sLow = "" Then Return True
	If $sLow = StringLower(StringStripWS($sMainName, 3)) Then Return True
	If StringRegExp($sLow, "^(?:китаец|русский|японец|американец|индус|кореец|капитан|ветеран|дамочка|крупье|псих|уродец|буратино|джедай|довакин|старик|дед|парень|девушка|мужчина|женщина|учитель|глава\s+клана|телохранитель)$") Then
		Return True
	EndIf
	If StringRegExp($sLow, "^(?:отец|мать|сестра|брат|жена|муж|сын|дочь)\s+") Then
		Return True
	EndIf
	Return False
EndFunc

Func _StandardizeCharVoiceTag($sVoice, $bIsNarrator, ByRef $bFixedNarr)
	$sVoice = StringStripWS($sVoice, 3)
	If $bIsNarrator Then
		Return _StripNarratorGender($sVoice, $bFixedNarr)
	EndIf

	Local $sLow = StringLower($sVoice)
	; Особые нетипичные голоса оставляем как есть
	If StringRegExp($sLow, "\b(robotic|monotonous|synthetic|mechanical|child|ethereal|echo|distorted)\b") Then
		Return $sVoice
	EndIf

	Local $sGender = "male"
	If StringRegExp($sLow, "\bfemale\b") Then
		$sGender = "female"
	ElseIf StringRegExp($sLow, "\bmale\b") Then
		$sGender = "male"
	EndIf

	Local $sAge = "mature"
	If StringRegExp($sLow, "\b(young|teen|youthful|boyish|girlish)\b") Then
		$sAge = "young"
	ElseIf StringRegExp($sLow, "\b(old|older|elderly|aged)\b") Then
		$sAge = "old"
	EndIf

	Return $sAge & " " & $sGender & " voice"
EndFunc

Func _GetVoiceGenderKey($sVoiceTag)
	Local $sLow = StringLower($sVoiceTag)
	If StringRegExp($sLow, "\bfemale\b") Then Return "F"
	If StringRegExp($sLow, "\bmale\b") Then Return "M"
	Return "N"
EndFunc

Func _CleanCharAliases($sMainName, $sParensRaw, $bIsNarrator)
	If $sParensRaw = "" Then Return ""
	Local $aParts = StringSplit($sParensRaw, ",;/", 2)
	Local $aKept[0]
	If $bIsNarrator Then _ArrayAdd($aKept, "я")

	For $i = 0 To UBound($aParts) - 1
		Local $sA = StringStripWS($aParts[$i], 3)
		If $sA = "" Then ContinueLoop
		If StringLower($sA) = "я" Then ContinueLoop
		If Not $bIsNarrator And _IsCharGarbageAlias($sA, $sMainName) Then ContinueLoop

		Local $bDup = False
		For $k = 0 To UBound($aKept) - 1
			If StringLower($aKept[$k]) = StringLower($sA) Then
				$bDup = True
				ExitLoop
			EndIf
		Next
		If Not $bDup Then _ArrayAdd($aKept, $sA)
	Next

	Local $sRes = ""
	For $i = 0 To UBound($aKept) - 1
		If $sRes <> "" Then $sRes &= ", "
		$sRes &= $aKept[$i]
	Next
	Return $sRes
EndFunc

Func _MergeAliasesUnique($sMainTarget, $sTargetAliases, $sExtraName, $sExtraAliases)
	Local $sCombined = $sTargetAliases
	If $sExtraName <> "" Then
		If $sCombined <> "" Then $sCombined &= ", "
		$sCombined &= $sExtraName
	EndIf
	If $sExtraAliases <> "" Then
		If $sCombined <> "" Then $sCombined &= ", "
		$sCombined &= $sExtraAliases
	EndIf
	Return _CleanCharAliases($sMainTarget, $sCombined, False)
EndFunc

Func _DoesShortMatchFull($sShortCore, $sFullCore, $sFullAliases)
	Local $sS = StringLower(StringStripWS($sShortCore, 3))
	If StringLen($sS) < 2 Then Return False
	Local $sF = StringLower(StringStripWS($sFullCore, 3))
	If $sS = $sF Then Return True

	; Проверяем совпадение целым словом в полном имени (например "Сэн" -> "Охаяси Сэн", "Маклауд" -> "Андрей Маклауд Вятов")
	If StringRegExp($sF, "(?:^|[\s\-])" & "\Q" & $sS & "\E" & "(?:$|[\s\-])") Then Return True

	; Проверяем совпадение в скобках полного персонажа
	If $sFullAliases <> "" Then
		Local $aAl = StringSplit($sFullAliases, ",;/", 2)
		For $i = 0 To UBound($aAl) - 1
			If StringLower(StringStripWS($aAl[$i], 3)) = $sS Then Return True
		Next
	EndIf
	Return False
EndFunc

; Проход 2 (детерминированный парсер, без LLM): чистка мусора, удаление дублей (я), склейка дублей, стандартизация голосов
Func _CleanCharMapParserCore($sProjDir, ByRef $iPackedCntOut)
	Local $sRawMapFile   = $sProjDir & "\characters.txt"
	Local $sFinalMapFile = $sProjDir & "\characters-final.txt"

	If Not FileExists($sRawMapFile) Or FileGetSize($sRawMapFile) < 10 Then
		_Log("ОШИБКА: не найден файл сырой карты " & $sRawMapFile)
		MsgBox(48, "Очистка карты", "Файл characters.txt не найден в проекте." & @CRLF & "Сначала нажмите «Создать карту».", 0, $hGUI)
		Return SetError(1, 0, "")
	EndIf

	Local $sRawText = _ReadTextAutoEncoding($sRawMapFile)
	Local $iNarrCnt = 0, $bFixedIn = False
	Local $sCleanInput = _StripCharMapCommentsAndValidate($sRawText, $iNarrCnt, $bFixedIn)
	If $sCleanInput = "" Then
		_Log("ОШИБКА: в characters.txt нет ни одной строки персонажей (кроме комментариев #).")
		Return SetError(1, 0, "")
	EndIf

	If $bFixedIn Then
		_Log("Автозащита (characters.txt): у строки рассказчика (я) автоматически удалено слово male/female.")
	EndIf

	If $iNarrCnt > 1 Then
		_Log("ОШИБКА: в characters.txt пометка (я) встречается " & $iNarrCnt & " раз(а). Должна быть ровно одна строка.")
		MsgBox(48, "Проверка карты", _
				"В файле characters.txt пометка (я) встречается " & $iNarrCnt & " раз(а)." & @CRLF & @CRLF & _
				"Оставьте (я) ТОЛЬКО в одной строке (у главного героя-рассказчика), сохраните файл и снова нажмите «Карта готова».", 0, $hGUI)
		ShellExecute($sRawMapFile)
		Return SetError(3, 0, "")
	ElseIf $iNarrCnt = 0 Then
		Local $iAsk0 = MsgBox(36, "Проверка карты", _
				"В файле characters.txt не найдена строка с пометкой (я)." & @CRLF & @CRLF & _
				"Если книга от 3-го лица - нажмите «Да» для продолжения." & @CRLF & _
				"Если от 1-го лица - нажмите «Нет», добавьте (я) главному герою и сохраните файл.", 0, $hGUI)
		If $iAsk0 <> 6 Then
			ShellExecute($sRawMapFile)
			Return SetError(3, 0, "")
		EndIf
	EndIf

	; Разбираем строки в таблицу: [i][0]=MainName, [i][1]=Aliases, [i][2]=VoiceTag, [i][3]=IsNarrator(0/1), [i][4]=Deleted(0/1)
	Local $aLines = StringSplit(StringReplace($sCleanInput, @CRLF, @LF), @LF, 2)
	Local $aChars[0][5]
	Local $iNarrIdx = -1
	Local $iRemovedGarbage = 0

	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Then ContinueLoop
		Local $iBar = StringInStr($sL, "|")
		If $iBar < 2 Then ContinueLoop

		Local $sLeft  = StringStripWS(StringLeft($sL, $iBar - 1), 3)
		Local $sRight = StringStripWS(StringMid($sL, $iBar + 1), 3)
		If $sLeft = "" Or $sRight = "" Then ContinueLoop

		Local $bIsNarr = _IsNarratorCharLeft($sLeft)
		Local $sMain = StringStripWS(StringRegExpReplace($sLeft, "\([^\)]*\)", ""), 3)
		Local $sParens = ""
		Local $aP = StringRegExp($sLeft, "\(([^\)]+)\)", 1)
		If IsArray($aP) Then $sParens = StringStripWS($aP[0], 3)

		If Not $bIsNarr And _IsCharGarbageName($sMain) Then
			$iRemovedGarbage += 1
			ContinueLoop
		EndIf

		Local $sCleanAliases = _CleanCharAliases($sMain, $sParens, $bIsNarr)
		Local $bFixN = False
		Local $sStdVoice = _StandardizeCharVoiceTag($sRight, $bIsNarr, $bFixN)

		Local $iIdx = UBound($aChars)
		ReDim $aChars[$iIdx + 1][5]
		$aChars[$iIdx][0] = $sMain
		$aChars[$iIdx][1] = $sCleanAliases
		$aChars[$iIdx][2] = $sStdVoice
		$aChars[$iIdx][3] = $bIsNarr ? 1 : 0
		$aChars[$iIdx][4] = 0
		If $bIsNarr Then $iNarrIdx = $iIdx
	Next

	; Шаг 1: Удаляем отдельные строки, чьи имена/прозвища уже есть в эталонной строке рассказчика (я)
	Local $iRemovedNarrDups = 0
	If $iNarrIdx >= 0 Then
		Local $sNarrMain = $aChars[$iNarrIdx][0]
		Local $sNarrAl   = $aChars[$iNarrIdx][1]
		For $i = 0 To UBound($aChars) - 1
			If $i = $iNarrIdx Or $aChars[$i][4] = 1 Then ContinueLoop
			Local $bMatch = _DoesShortMatchFull($aChars[$i][0], $sNarrMain, $sNarrAl)
			If Not $bMatch And $aChars[$i][1] <> "" Then
				Local $aSub = StringSplit($aChars[$i][1], ",;/", 2)
				For $s = 0 To UBound($aSub) - 1
					Local $sToken = StringStripWS($aSub[$s], 3)
					If StringLen($sToken) >= 3 And _DoesShortMatchFull($sToken, $sNarrMain, $sNarrAl) Then
						$bMatch = True
						ExitLoop
					EndIf
				Next
			EndIf
			If $bMatch Then
				$aChars[$i][4] = 1
				$iRemovedNarrDups += 1
			EndIf
		Next
	EndIf

	; Шаг 2: Склеиваем очевидные дубли одного пола (короткое имя входит в полное имя или скобки другого персонажа)
	Local $iMergedDups = 0
	For $i = 0 To UBound($aChars) - 1
		If $aChars[$i][4] = 1 Or $aChars[$i][3] = 1 Then ContinueLoop
		Local $sGenI = _GetVoiceGenderKey($aChars[$i][2])
		Local $iLenI = StringLen($aChars[$i][0])

		For $j = 0 To UBound($aChars) - 1
			If $j = $i Or $aChars[$j][4] = 1 Or $aChars[$j][3] = 1 Then ContinueLoop
			If _GetVoiceGenderKey($aChars[$j][2]) <> $sGenI Then ContinueLoop
			If StringLen($aChars[$j][0]) <= $iLenI Then ContinueLoop

			If _DoesShortMatchFull($aChars[$i][0], $aChars[$j][0], $aChars[$j][1]) Then
				$aChars[$j][1] = _MergeAliasesUnique($aChars[$j][0], $aChars[$j][1], $aChars[$i][0], $aChars[$i][1])
				$aChars[$i][4] = 1
				$iMergedDups += 1
				ExitLoop
			EndIf
		Next
	Next

	; Собираем итоговый список
	Local $aFinalLines[0]
	For $i = 0 To UBound($aChars) - 1
		If $aChars[$i][4] = 1 Then ContinueLoop
		Local $sEntry = $aChars[$i][0]
		If $aChars[$i][1] <> "" Then $sEntry &= " (" & $aChars[$i][1] & ")"
		$sEntry &= " | " & $aChars[$i][2]
		_ArrayAdd($aFinalLines, $sEntry, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
	Next

	If UBound($aFinalLines) = 0 Then
		_Log("ОШИБКА: после очистки парсером получилась пустая карта.")
		Return SetError(2, 0, "")
	EndIf

	If UBound($aFinalLines) > 1 Then _ArraySort($aFinalLines)

	Local $sFlatMap = ""
	For $i = 0 To UBound($aFinalLines) - 1
		If $sFlatMap <> "" Then $sFlatMap &= @CRLF
		$sFlatMap &= $aFinalLines[$i]
	Next

	$iPackedCntOut = 0
	Local $sPackedMap = _PackCharMapForTagging($sFlatMap, 7, $iPackedCntOut)
	If $sPackedMap = "" Then
		_Log("ОШИБКА: после упаковки парсером получилась пустая карта.")
		Return SetError(2, 0, "")
	EndIf

	_WriteUtf8NoBom($sFinalMapFile, $sPackedMap)
	_Log("Проход 2 (парсер): готово за 0 сек. Персонажей: " & UBound($aFinalLines) & " -> строк/пачек: " & $iPackedCntOut & " | мусора: " & $iRemovedGarbage & " | дублей (я): " & $iRemovedNarrDups & " | склеено: " & $iMergedDups)
	_Log("Итоговая карта сохранена (упакована пачками по 7): " & $sFinalMapFile)
	Return $sPackedMap
EndFunc

Func _PackCharMapForTagging($sFinalMap, $iBatchSize, ByRef $iPackedLinesOut)
	$iPackedLinesOut = 0
	If $iBatchSize < 2 Then $iBatchSize = 7

	Local $aLabels[6] = ["Молодые парни", "Девушки", "Взрослые мужчины", "Взрослые женщины", "Пожилые мужчины", "Пожилые женщины"]
	Local $aStdTags[6] = ["young male voice", "young female voice", "mature male voice", "mature female voice", "old male voice", "old female voice"]

	Local $aNarrator[0]
	Local $aSpecial[0]
	Local $aB0[0], $aB1[0], $aB2[0], $aB3[0], $aB4[0], $aB5[0]

	Local $sNorm = StringReplace($sFinalMap, @CRLF, @LF)
	$sNorm = StringReplace($sNorm, @CR, @LF)
	Local $aLines = StringSplit($sNorm, @LF, 2)

	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Or StringLeft($sL, 1) = "#" Then ContinueLoop
		Local $iBar = StringInStr($sL, "|")
		If $iBar < 2 Then ContinueLoop

		Local $sLeft  = StringStripWS(StringLeft($sL, $iBar - 1), 3)
		Local $sRight = StringStripWS(StringMid($sL, $iBar + 1), 3)
		If $sLeft = "" Or $sRight = "" Then ContinueLoop

		If _IsNarratorCharLeft($sLeft) Then
			Local $bFix = False
			$sRight = _StripNarratorGender($sRight, $bFix)
			_ArrayAdd($aNarrator, $sLeft & " | " & $sRight, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			ContinueLoop
		EndIf

		Local $sLowR = StringLower(StringRegExpReplace($sRight, "\s+", " "))
		If $sLowR = "male voice" Then $sLowR = "mature male voice"
		If $sLowR = "female voice" Then $sLowR = "mature female voice"

		Switch $sLowR
			Case $aStdTags[0]
				_ArrayAdd($aB0, $sLeft, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			Case $aStdTags[1]
				_ArrayAdd($aB1, $sLeft, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			Case $aStdTags[2]
				_ArrayAdd($aB2, $sLeft, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			Case $aStdTags[3]
				_ArrayAdd($aB3, $sLeft, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			Case $aStdTags[4]
				_ArrayAdd($aB4, $sLeft, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			Case $aStdTags[5]
				_ArrayAdd($aB5, $sLeft, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			Case Else
				_ArrayAdd($aSpecial, $sLeft & " | " & $sRight, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
		EndSwitch
	Next

	Local $sOut = ""
	For $i = 0 To UBound($aNarrator) - 1
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $aNarrator[$i]
		$iPackedLinesOut += 1
	Next
	For $i = 0 To UBound($aSpecial) - 1
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $aSpecial[$i]
		$iPackedLinesOut += 1
	Next

	_AppendPackedBucket($sOut, $aB0, $aLabels[0], $aStdTags[0], $iBatchSize, $iPackedLinesOut)
	_AppendPackedBucket($sOut, $aB1, $aLabels[1], $aStdTags[1], $iBatchSize, $iPackedLinesOut)
	_AppendPackedBucket($sOut, $aB2, $aLabels[2], $aStdTags[2], $iBatchSize, $iPackedLinesOut)
	_AppendPackedBucket($sOut, $aB3, $aLabels[3], $aStdTags[3], $iBatchSize, $iPackedLinesOut)
	_AppendPackedBucket($sOut, $aB4, $aLabels[4], $aStdTags[4], $iBatchSize, $iPackedLinesOut)
	_AppendPackedBucket($sOut, $aB5, $aLabels[5], $aStdTags[5], $iBatchSize, $iPackedLinesOut)

	Return $sOut
EndFunc

Func _AppendPackedBucket(ByRef $sOut, ByRef $aItems, $sLabel, $sVoiceTag, $iBatchSize, ByRef $iLineCnt)
	Local $iN = UBound($aItems)
	If $iN = 0 Then Return

	Local $iBatches = Ceiling($iN / $iBatchSize)
	For $b = 0 To $iBatches - 1
		Local $iStart = $b * $iBatchSize
		Local $iEnd = $iStart + $iBatchSize - 1
		If $iEnd >= $iN Then $iEnd = $iN - 1

		Local $sJoined = ""
		For $k = $iStart To $iEnd
			If $sJoined <> "" Then $sJoined &= "; "
			$sJoined &= $aItems[$k]
		Next

		Local $sGrpName = ($iBatches > 1) ? ($sLabel & " " & ($b + 1)) : $sLabel
		If $sOut <> "" Then $sOut &= @CRLF
		$sOut &= $sGrpName & " (" & $sJoined & ") | " & $sVoiceTag
		$iLineCnt += 1
	Next
EndFunc

Func _RunCharMapCleanPipeline()
	$g_bStopRequested = False
	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Проход 2 карты персонажей (парсер, без LLM)...")

	Local $sProjDir = _ResolveCurrentProjectDir()
	If $sProjDir = "" Then
		$sProjDir = _PrepareAndSplitBook()
		If @error = 2 Then
			_FinishPipeline("Операция отменена.")
			Return
		ElseIf $sProjDir = "" Then
			_FinishPipeline("Ошибка подготовки проекта.")
			Return
		EndIf
	EndIf

	Local $iPackedCnt = 0
	Local $sFinalMap = _CleanCharMapParserCore($sProjDir, $iPackedCnt)
	Local $iErr = @error
	If $iErr = 3 Then
		_FinishPipeline("Проверьте строку (я) в characters.txt, сохраните файл и снова нажмите «Карта готова».")
		Return
	ElseIf $sFinalMap = "" Then
		_FinishPipeline("Ошибка Прохода 2 очистки карты.")
		Return
	EndIf

	GUICtrlSetData($idProgress, 100)
	_FinishPipeline("Итоговая карта characters-final.txt готова (строк: " & $iPackedCnt & "). Можно нажимать «ТЕГИРОВАТЬ».")
	ShellExecute($sProjDir & "\characters-final.txt")
EndFunc

Func _RunTaggingPipeline()
	$g_bStopRequested = False
	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Подготовка текста к 3-проходному тегированию...")

	If Not FileExists($g_sLlamaExe) Then
		_FinishPipeline("ОШИБКА: не найден " & $g_sLlamaExe)
		Return
	EndIf

	If Not _EnsureModelAvailable($g_sLlmModel, "llm") Then
		_FinishPipeline("ОШИБКА: не выбрана или не найдена LLM-модель (.gguf) - укажите путь в «Настройки...».")
		Return
	EndIf
	Local $sModelPath = StringStripWS($g_sLlmModel, 3)

	Local $sProjDir = _PrepareAndSplitBook()
	If @error = 2 Then
		_FinishPipeline("Операция отменена.")
		Return
	ElseIf $sProjDir = "" Then
		_FinishPipeline("Ошибка подготовки проекта.")
		Return
	EndIf

	Local $sChunksDir = $sProjDir & "\chunks"
	Local $sNormDir   = $sProjDir & "\pass1_norm"
	Local $sRolesDir  = $sProjDir & "\pass2_roles"
	Local $sTaggedDir = $sProjDir & "\tagged"
	If Not FileExists($sNormDir)  Then DirCreate($sNormDir)
	If Not FileExists($sRolesDir) Then DirCreate($sRolesDir)

	Local $aChunks = _FileListToArray($sChunksDir, "*.txt", $FLTA_FILES)
	If @error Or $aChunks[0] = 0 Then
		_FinishPipeline("ОШИБКА: нет кусков в " & $sChunksDir)
		Return
	EndIf
	_ArraySort($aChunks, 0, 1)

	; === Проверка карты персонажей ДО запуска llama-server ===
	Local $sCharMapFile      = $sProjDir & "\characters.txt"
	Local $sCharMapFinalFile = $sProjDir & "\characters-final.txt"
	Local $sTempMapDir       = $sProjDir & "\temp_charmap"
	Local $sCharMap          = ""

	If FileExists($sCharMapFinalFile) And FileGetSize($sCharMapFinalFile) > 20 Then
		Local $sRawFinal = _ReadTextAutoEncoding($sCharMapFinalFile)
		Local $iFinalNarr = 0, $bFinalFix = False
		$sCharMap = _StripCharMapCommentsAndValidate($sRawFinal, $iFinalNarr, $bFinalFix)
		If $iFinalNarr > 1 Then
			_FinishPipeline("ОШИБКА: в characters-final.txt пометка (я) встречается " & $iFinalNarr & " раз(а). Исправьте файл.")
			ShellExecute($sCharMapFinalFile)
			Return
		EndIf
		If $bFinalFix Then
			_Log("Автозащита (characters-final.txt): у строки рассказчика (я) удалено слово male/female.")
		EndIf
		_Log("Используется итоговая карта characters-final.txt (как есть, без пересборки).")
	ElseIf FileExists($sCharMapFile) And FileGetSize($sCharMapFile) > 20 Then
		Local $iAnsClean = MsgBox(35, "Карта персонажей", _
				"Найдена сырая карта characters.txt, но итоговая characters-final.txt еще не создана." & @CRLF & @CRLF & _
				"Да - мгновенно очистить парсером (-> characters-final.txt) и сразу запустить тегирование" & @CRLF & _
				"Нет - запустить тегирование напрямую с сырой characters.txt" & @CRLF & _
				"Отмена - прервать", 0, $hGUI)
		If $iAnsClean = 2 Then
			_FinishPipeline("Тегирование отменено.")
			Return
		ElseIf $iAnsClean = 6 Then
			Local $iPackedLines2 = 0
			Local $sCleaned = _CleanCharMapParserCore($sProjDir, $iPackedLines2)
			Local $iCErr = @error
			If $iCErr = 3 Then
				_FinishPipeline("Проверьте строку (я) в characters.txt, сохраните и повторите.")
				Return
			ElseIf $sCleaned = "" Then
				_FinishPipeline("Ошибка Прохода 2 очистки карты.")
				Return
			EndIf
			$sCharMap = $sCleaned
			_Log("Парсер очистил и упаковал карту в " & $iPackedLines2 & " строк (characters-final.txt).")
		Else
			Local $sRawOnly = _ReadTextAutoEncoding($sCharMapFile)
			Local $iRawNarr = 0, $bRawFix = False
			$sCharMap = _StripCharMapCommentsAndValidate($sRawOnly, $iRawNarr, $bRawFix)
			If $iRawNarr > 1 Then
				_FinishPipeline("ОШИБКА: в characters.txt пометка (я) встречается " & $iRawNarr & " раз(а). Исправьте файл.")
				ShellExecute($sCharMapFile)
				Return
			EndIf
			If $bRawFix Then
				_Log("Автозащита (characters.txt): у строки рассказчика (я) удалено слово male/female.")
			EndIf
			_Log("Используется сырая карта characters.txt (без комментариев #).")
		EndIf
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

		If $iAns = 2 Then
			_FinishPipeline("Тегирование отменено.")
			Return
		ElseIf $iAns = 6 Then
			_BuildCharMapWorkflow($sProjDir, $aChunks, $sModelPath, True)
			Return
		Else
			_Log("Создание карты персонажей пропущено. Запуск тегирования без карты.")
		EndIf
	EndIf

	; === Загрузка промптов v13 и словаря эмоций ===
	Local $sP1Sys = FileExists($g_sPass1PromptFile) ? StringStripWS(_ReadTextAutoEncoding($g_sPass1PromptFile), 3) : ""
	Local $sP2Sys = FileExists($g_sPass2PromptFile) ? StringStripWS(_ReadTextAutoEncoding($g_sPass2PromptFile), 3) : ""
	Local $sP3Sys = FileExists($g_sPass3PromptFile) ? StringStripWS(_ReadTextAutoEncoding($g_sPass3PromptFile), 3) : ""

	If $sP1Sys = "" Or $sP2Sys = "" Or $sP3Sys = "" Or Not FileExists($g_sEmotionsFile) Then
		_FinishPipeline("ОШИБКА: не найдены файлы промптов v13 в prompts\ (pass1_normalize.txt, pass2_roles.txt, pass3_emotions.txt, emotions.txt).")
		Return
	EndIf

	Local $aEmoKeys[0], $aEmoVals[0], $aEmoTypes[0]
	Local $sEmoKeyList = ""
	If Not _LoadEmotionsDict($aEmoKeys, $aEmoVals, $aEmoTypes, $sEmoKeyList) Then
		_FinishPipeline("ОШИБКА: пустой или некорректный словарь эмоций " & $g_sEmotionsFile)
		Return
	EndIf

	If $sCharMap <> "" Then
		$sP2Sys &= @CRLF & @CRLF & "КАРТА ПЕРСОНАЖЕЙ КНИГИ:" & @CRLF & $sCharMap
	EndIf
	$sP3Sys &= @CRLF & @CRLF & "РАЗРЕШЕННЫЕ КЛЮЧИ ЭМОЦИЙ:" & @CRLF & $sEmoKeyList

	If Not _LlamaStart($sModelPath) Then
		_FinishPipeline("Ошибка запуска llama-server.")
		Return
	EndIf

	_PreventSleep(True)
	_Log("Запрет сна системы включен. Запуск 3-проходного тегирования (v17).")

	Local $iTotal = $aChunks[0]
	Local $bSkipDone = $g_bSkipDone

	; =========================================================
	; ПРОХОД 1: Нормализация текста (е -> ё, цифры, сокращения)
	; =========================================================
	Local $iP1ToRun = 0
	For $c = 1 To $iTotal
		Local $sChkN = $sNormDir & "\" & $aChunks[$c]
		If Not ($bSkipDone And FileExists($sChkN) And FileGetSize($sChkN) > 20) Then $iP1ToRun += 1
	Next
	Local $hTimer = TimerInit()
	Local $iP1Run = 0
	_UpdateProgressTimer($hTimer, 0, $iP1ToRun)

	For $i = 1 To $iTotal
		If $g_bStopRequested Then ExitLoop
		Local $sNormFile = $sNormDir & "\" & $aChunks[$i]
		If $bSkipDone And FileExists($sNormFile) And FileGetSize($sNormFile) > 20 Then
			GUICtrlSetData($idProgress, Round(($i / $iTotal) * 33))
			ContinueLoop
		EndIf

		Local $sOrig = StringStripWS(_ReadTextAutoEncoding($sChunksDir & "\" & $aChunks[$i]), 3)
		GUICtrlSetData($idLblStatus, "Проход 1/3 (нормализация) " & $i & " / " & $iTotal & ": " & $aChunks[$i])
		_UpdateProgressTimer($hTimer, $iP1Run, $iP1ToRun)
		_Log("Проход 1/3 (текст): " & $aChunks[$i] & " (" & StringLen($sOrig) & " симв.)...")

		Local $sNorm = _LlamaChatRequest($sP1Sys, $sOrig, 0.2, 1600)
		If $g_bStopRequested Then ExitLoop

		If $sNorm <> "" Then
			$sNorm = StringRegExpReplace($sNorm, "(?m)^```[^\r\n]*\r?\n?", "")
			$sNorm = StringRegExpReplace($sNorm, "\[(?!\[SEC_TITLE\])[^\]]*\]|<[^>]*>", "")
			$sNorm = StringStripWS($sNorm, 3)

			Local $sMiss = ""
			Local $iMiss = _CheckLlmWordFidelity($sOrig, $sNorm, $sMiss)
			If $iMiss > 0 Then
				_Log("ВНИМАНИЕ (Проход 1, " & $aChunks[$i] & "): расхождений слов (" & $iMiss & "): " & $sMiss & " - повтор...")
				Local $sRetry = _LlamaChatRequest($sP1Sys, $sOrig, 0.15, 1600)
				If $g_bStopRequested Then ExitLoop
				If $sRetry <> "" Then
					$sRetry = StringRegExpReplace($sRetry, "(?m)^```[^\r\n]*\r?\n?", "")
					$sRetry = StringRegExpReplace($sRetry, "\[(?!\[SEC_TITLE\])[^\]]*\]|<[^>]*>", "")
					$sRetry = StringStripWS($sRetry, 3)
					Local $sMissR = ""
					Local $iMissR = _CheckLlmWordFidelity($sOrig, $sRetry, $sMissR)
					If $iMissR < $iMiss Then
						$sNorm = $sRetry
						$iMiss = $iMissR
						$sMiss = $sMissR
					EndIf
				EndIf
				If $iMiss > 0 Then
					_Log("ПРЕДУПРЕЖДЕНИЕ (Проход 1, " & $aChunks[$i] & "): остались расхождения (" & $iMiss & "): " & $sMiss)
				EndIf
			EndIf
			$sNorm = _YoifyRussianText($sNorm)
			_WriteUtf8NoBom($sNormFile, $sNorm)
		Else
			_Log("ОШИБКА (Проход 1): пустой ответ на " & $aChunks[$i] & " - использован оригинал.")
			_WriteUtf8NoBom($sNormFile, $sOrig)
		EndIf

		$iP1Run += 1
		GUICtrlSetData($idProgress, Round(($i / $iTotal) * 33))
		_UpdateProgressTimer($hTimer, $iP1Run, $iP1ToRun)
	Next

	; =========================================================
	; ПРОХОД 2: Разметка ролей [А], [М], [Ж] без переписывания текста
	; =========================================================
	If Not $g_bStopRequested Then
		Local $iP2ToRun = 0
		For $c = 1 To $iTotal
			Local $sChkR = $sRolesDir & "\" & $aChunks[$c]
			If Not ($bSkipDone And FileExists($sChkR) And FileGetSize($sChkR) > 10) Then $iP2ToRun += 1
		Next
		$hTimer = TimerInit()
		Local $iP2Run = 0
		_UpdateProgressTimer($hTimer, 0, $iP2ToRun)

		For $i = 1 To $iTotal
			If $g_bStopRequested Then ExitLoop
			Local $sRoleFile = $sRolesDir & "\" & $aChunks[$i]
			If $bSkipDone And FileExists($sRoleFile) And FileGetSize($sRoleFile) > 10 Then
				GUICtrlSetData($idProgress, 33 + Round(($i / $iTotal) * 33))
				ContinueLoop
			EndIf

			Local $sNormText = StringStripWS(_ReadTextAutoEncoding($sNormDir & "\" & $aChunks[$i]), 3)
			Local $aSegs = _SplitTextToSegments($sNormText)
			Local $iSegCnt = UBound($aSegs)
			If $iSegCnt = 0 Then
				_WriteUtf8NoBom($sRoleFile, "")
				ContinueLoop
			EndIf

			; КОНТЕКСТ ДО берем из уже размеченного pass2_roles\ (последние 3 строки с ролями!)
			Local $sPrevCtx = ""
			If $i > 1 Then
				Local $sPrevRolePath = $sRolesDir & "\" & $aChunks[$i - 1]
				If FileExists($sPrevRolePath) Then
					$sPrevCtx = _GetEdgeLines(_ReadTextAutoEncoding($sPrevRolePath), 3, True)
				Else
					$sPrevCtx = _GetEdgeLines(_ReadTextAutoEncoding($sNormDir & "\" & $aChunks[$i - 1]), 3, True)
				EndIf
			EndIf
			Local $sNextCtx = ""
			If $i < $iTotal Then
				$sNextCtx = _GetEdgeLines(_ReadTextAutoEncoding($sNormDir & "\" & $aChunks[$i + 1]), 3, False)
			EndIf

			Local $sNumbered = ""
			For $s = 0 To $iSegCnt - 1
				$sNumbered &= ($s + 1) & ": " & $aSegs[$s][1] & $aSegs[$s][2] & @CRLF
			Next

			Local $sPayload = ""
			If $sPrevCtx <> "" Then
				$sPayload &= "КОНТЕКСТ ДО (уже с ролями, НЕ размечай его):" & @CRLF & $sPrevCtx & @CRLF & @CRLF
			EndIf
			$sPayload &= "ТЕКУЩИЙ БЛОК (верни роли для номеров 1.." & $iSegCnt & "):" & @CRLF & StringStripWS($sNumbered, 3)
			If $sNextCtx <> "" Then
				$sPayload &= @CRLF & @CRLF & "КОНТЕКСТ ПОСЛЕ (только для понимания, НЕ размечай его):" & @CRLF & $sNextCtx
			EndIf

			GUICtrlSetData($idLblStatus, "Проход 2/3 (роли) " & $i & " / " & $iTotal & ": " & $aChunks[$i])
			_UpdateProgressTimer($hTimer, $iP2Run, $iP2ToRun)
			_Log("Проход 2/3 (роли): " & $aChunks[$i] & " (фрагментов: " & $iSegCnt & ")...")

			Local $sResp2 = _LlamaChatRequest($sP2Sys, $sPayload, 0.15, 600)
			If $g_bStopRequested Then ExitLoop

			Local $aRoles = _ParsePass2Roles($sResp2, $iSegCnt)
			_PostCheckFirstPersonRoles($aSegs, $aRoles)
			_WriteUtf8NoBom($sRoleFile, _FormatRolesFile($aSegs, $aRoles))

			$iP2Run += 1
			GUICtrlSetData($idProgress, 33 + Round(($i / $iTotal) * 33))
			_UpdateProgressTimer($hTimer, $iP2Run, $iP2ToRun)
		Next
	EndIf

	; =========================================================
	; ПРОХОД 3: Эмоции по словарю + треугольные теги <> + сборка Drama 3
	; =========================================================
	Local $iDone = 0
	If Not $g_bStopRequested Then
		Local $iP3ToRun = 0
		For $c = 1 To $iTotal
			Local $sChkOut = $sTaggedDir & "\" & $aChunks[$c]
			If Not ($bSkipDone And FileExists($sChkOut) And FileGetSize($sChkOut) > 20) Then $iP3ToRun += 1
		Next
		$hTimer = TimerInit()
		Local $iP3Run = 0
		_UpdateProgressTimer($hTimer, 0, $iP3ToRun)

		For $i = 1 To $iTotal
			If $g_bStopRequested Then ExitLoop
			Local $sOutFile = $sTaggedDir & "\" & $aChunks[$i]
			If $bSkipDone And FileExists($sOutFile) And FileGetSize($sOutFile) > 20 Then
				$iDone += 1
				GUICtrlSetData($idProgress, 66 + Round(($i / $iTotal) * 34))
				ContinueLoop
			EndIf

			Local $aSegs[0][4], $aRoles[0]
			If Not _LoadRolesFile($sRolesDir & "\" & $aChunks[$i], $aSegs, $aRoles) Then
				_Log("ОШИБКА (Проход 3): не удалось прочитать роли для " & $aChunks[$i])
				ContinueLoop
			EndIf

			Local $iSegCnt = UBound($aSegs)
			Local $sNumbered = ""
			For $s = 0 To $iSegCnt - 1
				$sNumbered &= ($s + 1) & ": [" & $aRoles[$s] & "] " & $aSegs[$s][1] & $aSegs[$s][2] & @CRLF
			Next

			GUICtrlSetData($idLblStatus, "Проход 3/3 (эмоции) " & $i & " / " & $iTotal & ": " & $aChunks[$i])
			_UpdateProgressTimer($hTimer, $iP3Run, $iP3ToRun)
			_Log("Проход 3/3 (эмоции): " & $aChunks[$i] & " (фрагментов: " & $iSegCnt & ")...")

			Local $sResp3 = _LlamaChatRequest($sP3Sys, StringStripWS($sNumbered, 3), 0.25, 800)
			If $g_bStopRequested Then ExitLoop

			Local $aEmo = _ParsePass3Emotions($sResp3, $iSegCnt)
			Local $sFinal = _AssembleDrama3FromPasses($aSegs, $aRoles, $aEmo, $aEmoKeys, $aEmoVals, $aEmoTypes)
			_WriteUtf8NoBom($sOutFile, $sFinal)
			$iDone += 1

			$iP3Run += 1
			GUICtrlSetData($idProgress, 66 + Round(($i / $iTotal) * 34))
			_UpdateProgressTimer($hTimer, $iP3Run, $iP3ToRun)
		Next
	EndIf

	_LlamaStop()

	If $g_bStopRequested Then
		_FinishPipeline("Тегирование остановлено. Готово финальных: " & $iDone & " из " & $iTotal)
	Else
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("3-проходное тегирование завершено: " & $iDone & " из " & $iTotal & " -> " & $sTaggedDir)
	EndIf
EndFunc

Func _LoadEmotionsDict(ByRef $aKeys, ByRef $aVals, ByRef $aTypes, ByRef $sKeyListOut)
	Local $sRaw = _ReadTextAutoEncoding($g_sEmotionsFile)
	If $sRaw = "" Then Return False
	Local $aLines = StringSplit(StringReplace($sRaw, @CRLF, @LF), @LF, 2)
	Local $iCnt = 0
	$sKeyListOut = ""
	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Or StringLeft($sL, 1) = "#" Or StringLeft($sL, 1) = ";" Then ContinueLoop
		Local $iEq = StringInStr($sL, "=")
		If $iEq < 2 Then ContinueLoop
		Local $sK = StringLower(StringStripWS(StringLeft($sL, $iEq - 1), 3))
		Local $sV = StringStripWS(StringMid($sL, $iEq + 1), 3)
		If $sK = "" Or $sV = "" Then ContinueLoop
		Local $sT = "NORMAL"
		If StringLeft($sV, 5) = "WRAP:" Then
			$sT = "WRAP"
			$sV = StringStripWS(StringMid($sV, 6), 3)
		ElseIf StringLeft($sV, 4) = "TAG:" Then
			$sT = "TAG"
			$sV = StringStripWS(StringMid($sV, 5), 3)
		EndIf
		ReDim $aKeys[$iCnt + 1]
		ReDim $aVals[$iCnt + 1]
		ReDim $aTypes[$iCnt + 1]
		$aKeys[$iCnt]  = $sK
		$aVals[$iCnt]  = $sV
		$aTypes[$iCnt] = $sT
		$iCnt += 1
		If $sT <> "TAG" Then
			$sKeyListOut &= ($sKeyListOut <> "" ? ", " : "") & $sK
		EndIf
	Next
	Return ($iCnt > 0)
EndFunc

Func _SplitTextToSegments($sText)
	Local $aLines = StringSplit(StringReplace($sText, @CRLF, @LF), @LF, 2)
	Local $aOut[0][4]
	Local $iOut = 0

	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Then ContinueLoop

		If StringInStr($sL, "[[SEC_TITLE]]") > 0 Then
			ReDim $aOut[$iOut + 1][4]
			$aOut[$iOut][0] = $i
			$aOut[$iOut][1] = ""
			$aOut[$iOut][2] = $sL
			$aOut[$iOut][3] = 0
			$iOut += 1
			ContinueLoop
		EndIf

		If StringRegExp($sL, "^[\-—–]\s+") Then
			Local $sLead = StringRegExpReplace($sL, "^([\-—–]\s+).*$", "$1")
			Local $sRest = StringRegExpReplace($sL, "^[\-—–]\s+", "")
			; 1) Разрыв по тире после знака препинания (как и было)
			Local $sMarked = StringRegExpReplace($sRest, "([,\.\!\?…])\s+([\-—–]\s+)", "$1" & Chr(1) & "$2")
			; 2) Разрыв после ? / ! / … перед строчной русской буквой, если тире потерялось
			$sMarked = StringRegExpReplace($sMarked, "([\!\?…])\s+(?=[а-яё])", "$1" & Chr(1))
			Local $aParts = StringSplit($sMarked, Chr(1), 2)
			For $p = 0 To UBound($aParts) - 1
				Local $sPart = StringStripWS($aParts[$p], 3)
				If $sPart = "" Then ContinueLoop
				Local $sPref = ($p = 0) ? $sLead : ""
				If $p > 0 And StringRegExp($sPart, "^[\-—–]\s+") Then
					$sPref = StringRegExpReplace($sPart, "^([\-—–]\s+).*$", "$1")
					$sPart = StringRegExpReplace($sPart, "^[\-—–]\s+", "")
				EndIf
				ReDim $aOut[$iOut + 1][4]
				$aOut[$iOut][0] = $i
				$aOut[$iOut][1] = $sPref
				$aOut[$iOut][2] = $sPart
				$aOut[$iOut][3] = $p
				$iOut += 1
			Next
		Else
			ReDim $aOut[$iOut + 1][4]
			$aOut[$iOut][0] = $i
			$aOut[$iOut][1] = ""
			$aOut[$iOut][2] = $sL
			$aOut[$iOut][3] = 0
			$iOut += 1
		EndIf
	Next
	Return $aOut
EndFunc

Func _ParsePass2Roles($sResp, $iCount)
	Local $aRoles[$iCount]
	For $i = 0 To $iCount - 1
		$aRoles[$i] = "А"
	Next
	Local $aLines = StringSplit(StringReplace($sResp, @CRLF, @LF), @LF, 2)
	For $i = 0 To UBound($aLines) - 1
		Local $aM = StringRegExp($aLines[$i], "^\s*(\d+)\s*[:\.\-]\s*\[?\s*([АаAaМмMmЖжFf])", 1)
		If Not @error Then
			Local $iIdx = Int($aM[0]) - 1
			If $iIdx >= 0 And $iIdx < $iCount Then
				Local $sC = StringUpper($aM[1])
				If $sC = "M" Or $sC = "М" Then
					$aRoles[$iIdx] = "М"
				ElseIf $sC = "F" Or $sC = "Ж" Then
					$aRoles[$iIdx] = "Ж"
				Else
					$aRoles[$iIdx] = "А"
				EndIf
			EndIf
		EndIf
	Next
	Return $aRoles
EndFunc

Func _PostCheckFirstPersonRoles(ByRef $aSegs, ByRef $aRoles)
	Local $iCnt = UBound($aSegs)
	For $i = 0 To $iCnt - 1
		If $aSegs[$i][3] = 1 And StringRegExp(StringLower($aSegs[$i][2]), "(сказал|ответил|спросил|вздохнул|прошептал|подумал|усмехнулся|фыркнул|крикнул|буркнул|кивнул|хмыкнул|протянул|добавил|перебил|пробормотал)\s+я\b") Then
			Local $iLine = $aSegs[$i][0]
			For $j = 0 To $iCnt - 1
				If $aSegs[$j][0] = $iLine Then $aRoles[$j] = "А"
			Next
		EndIf
	Next
EndFunc

Func _FormatRolesFile(ByRef $aSegs, ByRef $aRoles)
	Local $sOut = ""
	For $i = 0 To UBound($aSegs) - 1
		$sOut &= $aSegs[$i][0] & "|" & $aSegs[$i][3] & "|[" & $aRoles[$i] & "]|" & $aSegs[$i][1] & "|" & $aSegs[$i][2] & @CRLF
	Next
	Return $sOut
EndFunc

Func _LoadRolesFile($sPath, ByRef $aSegs, ByRef $aRoles)
	If Not FileExists($sPath) Then Return False
	Local $sRaw = _ReadTextAutoEncoding($sPath)
	Local $aLines = StringSplit(StringReplace($sRaw, @CRLF, @LF), @LF, 2)
	Local $iCnt = 0
	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Then ContinueLoop
		Local $aP = StringSplit($sL, "|", 2)
		If UBound($aP) < 5 Then ContinueLoop
		ReDim $aSegs[$iCnt + 1][4]
		ReDim $aRoles[$iCnt + 1]
		$aSegs[$iCnt][0] = Int($aP[0])
		$aSegs[$iCnt][3] = Int($aP[1])
		$aRoles[$iCnt]   = StringRegExpReplace($aP[2], "[\[\]]", "")
		$aSegs[$iCnt][1] = $aP[3]
		Local $sBody = $aP[4]
		For $k = 5 To UBound($aP) - 1
			$sBody &= "|" & $aP[$k]
		Next
		$aSegs[$iCnt][2] = $sBody
		$iCnt += 1
	Next
	Return ($iCnt > 0)
EndFunc

Func _ParsePass3Emotions($sResp, $iCount)
	Local $aEmo[$iCount][3]
	For $i = 0 To $iCount - 1
		$aEmo[$i][0] = "спокойно"
		$aEmo[$i][1] = ""
		$aEmo[$i][2] = ""
	Next
	Local $aLines = StringSplit(StringReplace($sResp, @CRLF, @LF), @LF, 2)
	For $i = 0 To UBound($aLines) - 1
		Local $aM = StringRegExp($aLines[$i], "^\s*(\d+)\s*[:\.\-]\s*(.+)$", 1)
		If Not @error Then
			Local $iIdx = Int($aM[0]) - 1
			If $iIdx >= 0 And $iIdx < $iCount Then
				Local $sRest = StringStripWS($aM[1], 3)
				Local $iPipe = StringInStr($sRest, "|")
				If $iPipe > 0 Then
					$aEmo[$iIdx][0] = StringLower(StringStripWS(StringLeft($sRest, $iPipe - 1), 3))
					Local $sEff = StringLower(StringStripWS(StringMid($sRest, $iPipe + 1), 3))
					If StringInStr($sEff, "до:") > 0 Then
						$aEmo[$iIdx][1] = StringStripWS(StringReplace($sEff, "до:", ""), 3)
					ElseIf StringInStr($sEff, "после:") > 0 Then
						$aEmo[$iIdx][2] = StringStripWS(StringReplace($sEff, "после:", ""), 3)
					EndIf
				Else
					$aEmo[$iIdx][0] = StringLower($sRest)
				EndIf
			EndIf
		EndIf
	Next
	Return $aEmo
EndFunc

Func _LookupEmotion($sKey, ByRef $aKeys, ByRef $aVals, ByRef $aTypes, ByRef $sTypeOut)
	$sKey = StringLower(StringStripWS($sKey, 3))
	For $i = 0 To UBound($aKeys) - 1
		If $aKeys[$i] = $sKey Then
			$sTypeOut = $aTypes[$i]
			Return $aVals[$i]
		EndIf
	Next
	$sTypeOut = ""
	Return ""
EndFunc

Func _AssembleDrama3FromPasses(ByRef $aSegs, ByRef $aRoles, ByRef $aEmo, ByRef $aEKeys, ByRef $aEVals, ByRef $aETypes)
	Local $sOut = ""
	Local $iPrevLine = -1
	Local $sLastTag = ""

	For $i = 0 To UBound($aSegs) - 1
		Local $iLine = $aSegs[$i][0]
		Local $sPref = $aSegs[$i][1]
		Local $sBody = $aSegs[$i][2]
		Local $sRole = $aRoles[$i]

		If $i > 0 Then
			If $iLine <> $iPrevLine Then
				$sOut &= @CRLF
			Else
				$sOut &= " "
			EndIf
		EndIf
		$iPrevLine = $iLine

		If StringInStr($sBody, "[[SEC_TITLE]]") > 0 Then
			$sOut &= $sBody
			$sLastTag = ""
			ContinueLoop
		EndIf

		Local $aParts = StringSplit($aEmo[$i][0], "+", 2)
		Local $sEngEmo = ""
		Local $sWrapTag = ""
		For $p = 0 To UBound($aParts) - 1
			Local $sT = ""
			Local $sV = _LookupEmotion($aParts[$p], $aEKeys, $aEVals, $aETypes, $sT)
			If $sV <> "" Then
				If $sT = "WRAP" Then
					$sWrapTag = $sV
				ElseIf $sT = "NORMAL" Then
					$sEngEmo &= ($sEngEmo <> "" ? ", " : "") & $sV
				EndIf
			EndIf
		Next
		If $sEngEmo = "" Then $sEngEmo = "conversational, brisk"

		Local $sBracket = ""
		If $sRole = "М" Then
			$sBracket = "[male voice, " & $sEngEmo & "]"
		ElseIf $sRole = "Ж" Then
			$sBracket = "[female voice, " & $sEngEmo & "]"
		Else
			$sBracket = "[" & $sEngEmo & "]"
		EndIf

		If $sWrapTag <> "" Then
			$sBody = $sWrapTag & " " & $sBody & $sWrapTag
		EndIf

		If $aEmo[$i][1] <> "" Then
			Local $sTPre = ""
			Local $sVPre = _LookupEmotion($aEmo[$i][1], $aEKeys, $aEVals, $aETypes, $sTPre)
			If $sVPre <> "" Then $sBody = $sVPre & " " & $sBody
		EndIf
		If $aEmo[$i][2] <> "" Then
			Local $sTPost = ""
			Local $sVPost = _LookupEmotion($aEmo[$i][2], $aEKeys, $aEVals, $aETypes, $sTPost)
			If $sVPost <> "" Then $sBody = $sBody & " " & $sVPost
		EndIf

		If $sBracket = $sLastTag And $sPref = "" And $sRole = "А" Then
			$sOut &= $sBody
		Else
			$sOut &= $sPref & $sBracket & " " & $sBody
			$sLastTag = $sBracket
		EndIf
	Next
	Return StringStripWS($sOut, 3)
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
		Local $aM2 = GUIGetMsg(1)
		_Prev_Tick()
		If $g_hPrevGUI <> 0 And $aM2[1] = $g_hPrevGUI Then
			_Prev_HandleMsg($aM2[0])
		ElseIf $aM2[1] = $hGUI Then
			Switch $aM2[0]
				Case $idBtnStop
					$g_bStopRequested = True
					$oHttp.Abort()
					Return ""
				Case $idBtnSrtPreview
					_Prev_Toggle()
				Case $GUI_EVENT_CLOSE
					$g_bStopRequested = True
					$oHttp.Abort()
					_Prev_Close()
					_LlamaStop()
					_SaveSettings()
					Exit
			EndSwitch
		EndIf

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
	#forceref $oErr
	Return _JsonExtractContent($sResp)
EndFunc

; Безопасное извлечение поля "content" из JSON без рекурсивного PCRE (защита от Stack Overflow на длинных ответах)
Func _JsonExtractContent($sJsonResp)
	If $sJsonResp = "" Then Return ""
	Local $iSearch = 1
	Local $iLen = StringLen($sJsonResp)
	While $iSearch <= $iLen
		Local $iKey = StringInStr($sJsonResp, '"content"', 0, 1, $iSearch)
		If $iKey = 0 Then Return ""
		Local $iPos = $iKey + 9
		While $iPos <= $iLen And StringRegExp(StringMid($sJsonResp, $iPos, 1), "[\s\r\n\t]")
			$iPos += 1
		WEnd
		If $iPos > $iLen Or StringMid($sJsonResp, $iPos, 1) <> ":" Then
			$iSearch = $iKey + 9
			ContinueLoop
		EndIf
		$iPos += 1
		While $iPos <= $iLen And StringRegExp(StringMid($sJsonResp, $iPos, 1), "[\s\r\n\t]")
			$iPos += 1
		WEnd
		If $iPos > $iLen Or StringMid($sJsonResp, $iPos, 1) <> '"' Then
			$iSearch = $iPos
			ContinueLoop
		EndIf
		Local $iValStart = $iPos + 1
		Local $iCur = $iValStart
		While $iCur <= $iLen
			Local $iQ = StringInStr($sJsonResp, '"', 0, 1, $iCur)
			If $iQ = 0 Then Return ""
			Local $iBs = 0
			Local $iBack = $iQ - 1
			While $iBack >= $iValStart And StringMid($sJsonResp, $iBack, 1) = "\"
				$iBs += 1
				$iBack -= 1
			WEnd
			If Mod($iBs, 2) = 0 Then
				Return _JsonUnescape(StringMid($sJsonResp, $iValStart, $iQ - $iValStart))
			EndIf
			$iCur = $iQ + 1
		WEnd
		Return ""
	WEnd
	Return ""
EndFunc


; =========================================================
; ОЗВУЧКА DRAMA 3 (БЕЗ АВТОСБОРКИ MP3) + ОПЦИОНАЛЬНЫЙ АВТО-QC
; =========================================================


Func _FinishPipeline($sStatusText)
	_PreventSleep(False)
	$g_iRunningPid = 0
	GUICtrlSetData($idLblStatus, $sStatusText)
	_SetActionButtonsState(False)
	_Log($sStatusText)
EndFunc


; =========================================================
; РУЧНАЯ СБОРКА MP3 (ТОЛЬКО ПРИ 100% НАЛИЧИИ ВСЕХ БЛОКОВ)
; =========================================================


; =========================================================
; ВСТРОЕННЫЙ ЛОКАЛЬНЫЙ QC-МОДУЛЬ (WHISPER CPU + FFMPEG)
; =========================================================


; =========================================================
; ОКНО РАЗБОРА ОТЧЕТА QC (ПРОСЛУШИВАНИЕ И УДАЛЕНИЕ БРАКА)
; =========================================================


; =========================================================
; ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ v12 (ТАЙМЕР, ВАЛИДАЦИЯ LLM, QC LOOP)
; =========================================================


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

; === Подключение библиотеки стабильных модулей ===
#include "AudiobookCombine_lib.au3"
#include "AudiobookCombine_srt.au3"
#include "AudiobookCombine_preview.au3"
#include "AudiobookCombine_music.au3"
