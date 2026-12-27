#NoTrayIcon
#Region ;**** Directives created by AutoIt3Wrapper_GUI ****
#AutoIt3Wrapper_Icon=assets\microphone.ico
#AutoIt3Wrapper_UseX64=y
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
Global Const $g_sBaseDir    = @ScriptDir
Global Const $g_sAssetsDir  = $g_sBaseDir & "\assets"
Global Const $g_sBinDir     = $g_sBaseDir & "\Bin"
Global Const $g_sLlamaExe   = $g_sBinDir & "\llama.cpp\llama-server.exe"
Global Const $g_sModelsDir  = $g_sBaseDir & "\models"
Global Const $g_sVoicesDir  = $g_sBaseDir & "\voices"
Global Const $g_sPromptsDir = $g_sBaseDir & "\prompts"
Global Const $g_sCharMapPromptFile = $g_sPromptsDir & "\character-map.txt"
Global Const $g_sOutputDir  = $g_sBaseDir & "\output"
Global Const $g_sIniFile    = $g_sBaseDir & "\settings.ini"
Global Const $g_sHelpFile   = $g_sAssetsDir & "\help\help.html"

Global Const $g_sPngGreen   = $g_sAssetsDir & "\green.png"
Global Const $g_sPngRed     = $g_sAssetsDir & "\red.png"
Global Const $g_sPngOff     = $g_sAssetsDir & "\off.png"
Global Const $g_sPngStrelka = $g_sAssetsDir & "\strelka.png"
Global Const $g_sIcoApp     = $g_sAssetsDir & "\microphone.ico"
Global Const $g_sImgBg      = $g_sAssetsDir & "\bg.jpg"
Global Const $g_sLogFile    = $g_sBaseDir & "\combine.log"

Global Const $g_iLlamaPort  = 8081
Global Const $g_sLlamaUrl   = "http://127.0.0.1:" & $g_iLlamaPort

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
Global $hGUI = GUICreate("Аудиокнижный комбайн - Drama 3", 960, 540, -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU, $WS_MINIMIZEBOX))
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
GUICtrlCreateLabel("АУДИОКНИЖНЫЙ КОМБАЙН  |  FISH DRAMA 3", 72, 24, 580, 24)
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
Global $idInBook   = GUICtrlCreateInput("", $iLeftX, $iY + 18, 356, 22)
Global $idBtnBook  = GUICtrlCreateButton("Обзор...", $iLeftX + 362, $iY + 17, 74, 24)

; Модель Drama 3
$iY += 46
_MakeLabel("Модель Drama 3 (.gguf):", $iLeftX, $iY, 260, 18)
Global $idInModel  = GUICtrlCreateInput("", $iLeftX, $iY + 18, 356, 22)
Global $idBtnModel = GUICtrlCreateButton("Обзор...", $iLeftX + 362, $iY + 17, 74, 24)

; Голос
$iY += 46
_MakeLabel("Голос диктора (.wav + .txt из voices\):", $iLeftX, $iY, 260, 18)
Global $idCmbVoice  = GUICtrlCreateCombo("", $iLeftX, $iY + 18, 296, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
Global $idBtnAddMp3 = GUICtrlCreateButton("+ Добавить MP3", $iLeftX + 302, $iY + 17, 134, 24)

; Промпт
$iY += 46
_MakeLabel("Промпт тегирования (из prompts\):", $iLeftX, $iY, 260, 18)
Global $idCmbPrompt = GUICtrlCreateCombo("", $iLeftX, $iY + 18, 436, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))

; Папка вывода
$iY += 46
_MakeLabel("Папка вывода проектов:", $iLeftX, $iY, 220, 18)
Global $idInOutDir   = GUICtrlCreateInput($g_sOutputDir, $iLeftX, $iY + 18, 356, 22)
Global $idBtnOpenOut = GUICtrlCreateButton("Открыть", $iLeftX + 362, $iY + 17, 74, 24)

; =========================================================
; 2. СРЕДНИЙ ЯРУС - Правая колонка (x=532..888, ширина 356)
; =========================================================
Local $iRightX = 532
$iY = 132

; Профиль VRAM
_MakeLabel("Профиль VRAM (разгрузка MoE-слоев в RAM):", $iRightX, $iY, 356, 18)
Global $idCmbVram = GUICtrlCreateCombo("", $iRightX, $iY + 18, 356, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
GUICtrlSetData($idCmbVram, "Авто|8 ГБ (40 слоев в RAM)|12 ГБ (32 слоя в RAM)|16 ГБ (24 слоя в RAM)|24+ ГБ (4 слоя в RAM)", "Авто")

; Сэмплирование
$iY += 48
_MakeLabel("Temp:", $iRightX, $iY + 3, 40, 18)
Global $idInTemp = GUICtrlCreateInput("1.0", $iRightX + 42, $iY, 55, 22)

_MakeLabel("Top-P:", $iRightX + 114, $iY + 3, 42, 18)
Global $idInTopP = GUICtrlCreateInput("0.9", $iRightX + 158, $iY, 55, 22)

_MakeLabel("Top-K:", $iRightX + 230, $iY + 3, 42, 18)
Global $idInTopK = GUICtrlCreateInput("4097", $iRightX + 274, $iY, 55, 22)

; Чекбоксы этапов (без белых фонов - сам чекбокс 16x16 + прозрачная подпись)
$iY += 34
Global $idChkSplit    = GUICtrlCreateCheckbox("", $iRightX, $iY + 1, 16, 16)
GUICtrlSetState(-1, $GUI_CHECKED)
Global $idLblChkSplit = _MakeLabel("Нарезать книгу (куски до:", $iRightX + 20, $iY + 1, 158, 18)
Global $idInChunkSize = GUICtrlCreateInput("700", $iRightX + 180, $iY - 1, 52, 21)
_MakeLabel("симв.)", $iRightX + 238, $iY + 1, 48, 18)

; Выбор GGUF-модели для llama-server
$iY += 26
_MakeLabel("LLM (.gguf):", $iRightX, $iY + 3, 84, 18)
Global $idInLlmModel  = GUICtrlCreateInput("", $iRightX + 86, $iY, 194, 22)
Global $idBtnLlmModel = GUICtrlCreateButton("Обзор...", $iRightX + 284, $iY - 1, 72, 24)

$iY += 26
Global $idChkSkip    = GUICtrlCreateCheckbox("", $iRightX, $iY + 1, 16, 16)
GUICtrlSetState(-1, $GUI_CHECKED)
Global $idLblChkSkip = _MakeLabel("Пропускать готовые WAV / теги", $iRightX + 20, $iY + 1, 260, 18)

$iY += 26
Global $idChkMp3    = GUICtrlCreateCheckbox("", $iRightX, $iY + 1, 16, 16)
GUICtrlSetState(-1, $GUI_CHECKED)
Global $idLblChkMp3 = _MakeLabel("Собрать главы в MP3 (ffmpeg)", $iRightX + 20, $iY + 1, 260, 18)

; Кнопки ТЕГИРОВАТЬ / ОЗВУЧИТЬ / СТОП
$iY += 32
Global $idBtnTag   = GUICtrlCreateButton("ТЕГИРОВАТЬ", $iRightX,       $iY, 126, 36)
Global $idBtnStart = GUICtrlCreateButton("ОЗВУЧИТЬ",   $iRightX + 132, $iY, 126, 36)
Global $idBtnStop  = GUICtrlCreateButton("СТОП",       $iRightX + 264, $iY,  92, 36)
GUICtrlSetFont($idBtnTag,   9, 700)
GUICtrlSetFont($idBtnStart, 9, 700)
GUICtrlSetState($idBtnStop, $GUI_DISABLE)

; =========================================================
; 3. НИЖНИЙ ЯРУС - Прогресс и лог (x=72..888, ширина 816)
; =========================================================
Global $idLblStatus = GUICtrlCreateLabel("Готов к работе", 72, 376, 816, 18)
GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
GUICtrlSetFont(-1, 9, 600, 0, "Segoe UI")
GUICtrlSetColor(-1, 0x2B2118)

Global $idProgress = GUICtrlCreateProgress(72, 396, 816, 14)

Global $idEditLog = GUICtrlCreateEdit("", 72, 416, 816, 96, BitOR($ES_READONLY, $WS_VSCROLL, $ES_AUTOVSCROLL, $ES_MULTILINE))
GUICtrlSetFont(-1, 9, 400, 0, "Consolas")
GUICtrlSetBkColor(-1, 0x1E1B18)
GUICtrlSetColor(-1, 0xE8D8B0)

; === Инициализация данных и запуск проверок ===
_ScanFolders()
_LoadSettings()
GUISetState(@SW_SHOW, $hGUI)

_Log("Комбайн запущен. Рабочая папка: " & $g_sBaseDir)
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
            _ToggleCheckbox($idChkSplit)
        Case $idLblChkSkip
            _ToggleCheckbox($idChkSkip)
        Case $idLblChkMp3
            _ToggleCheckbox($idChkMp3)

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
                GUICtrlSetState($idChkSplit, $GUI_CHECKED)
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
            Local $sOut = GUICtrlRead($idInOutDir)
            If $sOut = "" Then $sOut = $g_sOutputDir
            If Not FileExists($sOut) Then DirCreate($sOut)
            ShellExecute($sOut)

        Case $idBtnCheck
            _CheckEnvironment()

        Case $idBtnProjects
            _OpenProjectsDialog()

        Case $idBtnAddMp3
            _AddVoiceFromMp3()

        Case $idBtnTag
            _SaveSettings()
            _RunTaggingPipeline()

        Case $idBtnStart
            _SaveSettings()
            _RunFullPipeline()

        Case $idBtnStop
            $g_bStopRequested = True
            _PreventSleep(False)
            _LlamaStop()
            If $g_iRunningPid > 0 Then
                ProcessClose($g_iRunningPid)
                RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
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
    _GDIPlus_GraphicsSetSmoothingMode($hGfx, 4)     ; AntiAlias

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

        Local $sTitle = IniRead($sIni, "Project", "OriginalTitle", $aDirs[$i])
        Local $iTotal = Number(IniRead($sIni, "Project", "TotalChunks", "0"))
        Local $iChunks = _CountFiles($sDir & "\chunks", "*.txt")
        If $iTotal = 0 Then $iTotal = $iChunks

        Local $iTagged = _CountFiles($sDir & "\tagged", "*.txt")
        Local $iWav    = _CountFiles($sDir & "\wav", "*.wav")
        Local $iMp3    = _CountFiles($sDir & "\mp3", "*.mp3")
        Local $sVoice  = IniRead($sIni, "Engine", "Voice", "-")

        Local $sRow = $sTitle & "|" & $iTagged & "/" & $iTotal & "|" & $iWav & "/" & $iTotal & "|" & $iMp3 & "|" & $sVoice & "|" & $aDirs[$i]
        GUICtrlCreateListViewItem($sRow, $idLV)
        _ArrayAdd($aProjPaths, $sDir)
    Next
EndFunc

Func _OpenProjectsDialog()
    Local $sOutBase = StringStripWS(GUICtrlRead($idInOutDir), 3)
    If $sOutBase = "" Then $sOutBase = $g_sOutputDir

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
                Local $sSrc    = IniRead($sIni, "Project", "SourceFile", "")

                $g_sActiveProjDir = $sSelDir
                GUICtrlSetData($idInBook, ($sSrc <> "") ? $sSrc : $sSelDir)
                GUICtrlSetState($idChkSplit, $GUI_UNCHECKED)
                GUICtrlSetState($idChkSkip,  $GUI_CHECKED)

                ; Восстанавливаем голос, модель и сэмплирование из project.ini
                Local $sPModel  = IniRead($sIni, "Engine", "Model", "")
                Local $sPVoice  = IniRead($sIni, "Engine", "Voice", "")
                Local $sPPrompt = IniRead($sIni, "Engine", "Prompt", "")
                Local $sPVram   = IniRead($sIni, "Engine", "VramProfile", "")
                Local $sPTemp   = IniRead($sIni, "Sampling", "Temp", "")
                Local $sPTopP   = IniRead($sIni, "Sampling", "TopP", "")
                Local $sPTopK   = IniRead($sIni, "Sampling", "TopK", "")

                If $sPModel <> "" Then
                    If Not FileExists($sPModel) And FileExists($g_sModelsDir & "\" & $sPModel) Then $sPModel = $g_sModelsDir & "\" & $sPModel
                    GUICtrlSetData($idInModel, $sPModel)
                EndIf
                If $sPVoice  <> "" Then GUICtrlSetData($idCmbVoice,  $sPVoice)
                If $sPPrompt <> "" Then GUICtrlSetData($idCmbPrompt, $sPPrompt)
                If $sPVram   <> "" Then GUICtrlSetData($idCmbVram,   $sPVram)
                If $sPTemp   <> "" Then GUICtrlSetData($idInTemp,    $sPTemp)
                If $sPTopP   <> "" Then GUICtrlSetData($idInTopP,    $sPTopP)
                If $sPTopK   <> "" Then GUICtrlSetData($idInTopK,    $sPTopK)

                Local $iTotal = Number(IniRead($sIni, "Project", "TotalChunks", "0"))
                Local $iWav   = _CountFiles($sSelDir & "\wav", "*.wav")
                Local $iTag   = _CountFiles($sSelDir & "\tagged", "*.txt")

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
; ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ
; =========================================================

Func _OnExitCleanup()
    _PreventSleep(False)
EndFunc

Func _MakeLabel($sText, $iX, $iY, $iW, $iH)
    Local $id = GUICtrlCreateLabel($sText, $iX, $iY, $iW, $iH)
    GUICtrlSetBkColor(-1, $GUI_BKCOLOR_TRANSPARENT)
    GUICtrlSetColor(-1, 0x2B2118)
    Return $id
EndFunc

Func _ToggleCheckbox($idChk)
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
    If FileExists($g_sCharMapPromptFile) And FileGetSize($g_sCharMapPromptFile) > 50 Then Return True

    Local $sDef = _
        "Ты - аналитик текста для подготовки аудиокниги. Твоя задача - составлять и обновлять компактную карту персонажей с описанием их базового голоса." & @CRLF & @CRLF & _
        "На вход ты получишь:" & @CRLF & _
        "1. Текущую карту персонажей (может быть пустой)." & @CRLF & _
        "2. Новый фрагмент текста книги." & @CRLF & @CRLF & _
        "Правила работы:" & @CRLF & _
        "- Добавляй в карту ТОЛЬКО именованных персонажей. Безымянных и эпизодических лиц (охранник, девушка, молодая японка, прохожий, официант и т.п.) НЕ добавляй, даже если у них есть реплики." & @CRLF & _
        "- Если в тексте упоминается уже существующий персонаж под другим именем, прозвищем или должностью (например, «Иван Петрович», «Ваня», «капитан»), НЕ создавай новую строку - допиши альтернативное имя в скобки к существующему персонажу." & @CRLF & _
        "- Если по сюжету выяснилось, что два уже записанных в карте имени относятся к одному и тому же персонажу, ОБЪЕДИНИ их в одну строку (второе имя перенеси в скобки), а дубликат удали." & @CRLF & _
        "- Если в тексте появились новые детали о голосе или возрасте уже записанного персонажа, можешь уточнить его тег, но не меняй его без причины." & @CRLF & _
        "- Описание голоса после знака `|` пиши СТРОГО НА АНГЛИЙСКОМ ЯЗЫКЕ (2-4 коротких тега через запятую)." & @CRLF & _
        "- Описывай только постоянную физическую базу голоса и манеру речи (пол, возраст, тембр, темп), НЕ привязывайся к сиюминутной эмоции сцены. Примеры хороших тегов: `low, raspy, older male voice`, `young, light, energetic female voice`, `deep, calm, authoritative male voice`, `soft, quiet, gentle female voice`." & @CRLF & _
        "- Если в новом фрагменте нет новых значимых персонажей и нечего обновлять, просто верни текущую карту без изменений." & @CRLF & @CRLF & _
        "Формат вывода:" & @CRLF & _
        "Верни ТОЛЬКО итоговый список персонажей, по одному на строку, строго в формате:" & @CRLF & _
        "Имя (прозвища, если есть) | english voice tags" & @CRLF & @CRLF & _
        "Никаких вступлений, пояснений, заголовков, нумерации и Markdown-разметки." & @CRLF & @CRLF & _
        "Пример правильного вывода:" & @CRLF & _
        "Дед Макар (старик, дед) | low, raspy, older male voice" & @CRLF & _
        "Алексей (Лёша, капитан) | deep, confident, calm male voice" & @CRLF & _
        "Анна (Аня) | young, soft, clear female voice"

    Local $bOk = _WriteUtf8NoBom($g_sCharMapPromptFile, $sDef)
    If $bLog Then
        If $bOk Then
            _Log("Восстановлен системный промпт карты персонажей: " & $g_sCharMapPromptFile)
        Else
            _Log("ОШИБКА: не удалось создать " & $g_sCharMapPromptFile)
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

    ; Выводим в окно
    Local $sOld = GUICtrlRead($idEditLog)
    If $sOld <> "" Then $sOld &= @CRLF
    GUICtrlSetData($idEditLog, $sOld & $sLine)
    Local $iLen = StringLen(GUICtrlRead($idEditLog))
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
        $sVoiceList = "(нет .wav в папке voices\)"
        $sDefVoice = $sVoiceList
    EndIf
    GUICtrlSetData($idCmbVoice, "|" & $sVoiceList, $sDefVoice)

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
        $sPromptList = "(нет .txt в папке prompts\)"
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

        If Not @error And IsArray($aVram) Then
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

            _SetPngOnPic($idLampCuda, $g_sPngGreen, 72, 56, 24, 24)
            GUICtrlSetData($idLblCuda, "CUDA: " & $g_sGpuName & " (" & $fGb & " ГБ VRAM -> авто " & $g_iAutoCpuLayers & " слоев в RAM)")
            _Log("CUDA готов: " & $g_sGpuName & " (" & $g_iDetectedVramMB & " MiB). Авто-профиль: --moe-cpu-expert-layers " & $g_iAutoCpuLayers)
        Else
            _SetPngOnPic($idLampCuda, $g_sPngRed, 72, 56, 24, 24)
            GUICtrlSetData($idLblCuda, "CUDA / Drama 3: видеокарта CUDA не обнаружена")
            _Log("ОШИБКА: CUDA-устройство не найдено в выводе audiocpp_cli --list-devices")
        EndIf
    EndIf

    _CheckLlamaServer()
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

    Local $sBook = IniRead($g_sIniFile, "Paths", "Book", "")
    If $sBook <> "" Then GUICtrlSetData($idInBook, $sBook)

    Local $sOut = IniRead($g_sIniFile, "Paths", "OutputDir", $g_sOutputDir)
    If $sOut <> "" Then GUICtrlSetData($idInOutDir, $sOut)

    Local $sModel = IniRead($g_sIniFile, "Engine", "Model", "")
    If $sModel <> "" Then
        If Not FileExists($sModel) And FileExists($g_sModelsDir & "\" & $sModel) Then $sModel = $g_sModelsDir & "\" & $sModel
        GUICtrlSetData($idInModel, $sModel)
    EndIf

    Local $sVoice = IniRead($g_sIniFile, "Engine", "Voice", "")
    If $sVoice <> "" Then GUICtrlSetData($idCmbVoice, $sVoice)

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

    GUICtrlSetState($idChkSplit, IniRead($g_sIniFile, "Stages", "Split", "1") = "1" ? $GUI_CHECKED : $GUI_UNCHECKED)
    GUICtrlSetState($idChkSkip,  IniRead($g_sIniFile, "Stages", "Skip",  "1") = "1" ? $GUI_CHECKED : $GUI_UNCHECKED)
    GUICtrlSetState($idChkMp3,   IniRead($g_sIniFile, "Stages", "Mp3",   "1") = "1" ? $GUI_CHECKED : $GUI_UNCHECKED)
EndFunc

Func _SaveSettings()
    IniWrite($g_sIniFile, "Paths", "Book",      GUICtrlRead($idInBook))
    IniWrite($g_sIniFile, "Paths", "OutputDir", GUICtrlRead($idInOutDir))

    IniWrite($g_sIniFile, "Engine", "Model",       GUICtrlRead($idInModel))
    IniWrite($g_sIniFile, "Engine", "Voice",       GUICtrlRead($idCmbVoice))
    IniWrite($g_sIniFile, "Engine", "Prompt",      GUICtrlRead($idCmbPrompt))
    IniWrite($g_sIniFile, "Engine", "VramProfile", GUICtrlRead($idCmbVram))
    IniWrite($g_sIniFile, "Engine", "LlmModel",    GUICtrlRead($idInLlmModel))

    IniWrite($g_sIniFile, "Sampling", "Temp", GUICtrlRead($idInTemp))
    IniWrite($g_sIniFile, "Sampling", "TopP", GUICtrlRead($idInTopP))
    IniWrite($g_sIniFile, "Sampling", "TopK", GUICtrlRead($idInTopK))

    IniWrite($g_sIniFile, "Stages", "ChunkSize", GUICtrlRead($idInChunkSize))
    IniWrite($g_sIniFile, "Stages", "Split", BitAND(GUICtrlRead($idChkSplit), $GUI_CHECKED) ? "1" : "0")
    IniWrite($g_sIniFile, "Stages", "Skip",  BitAND(GUICtrlRead($idChkSkip),  $GUI_CHECKED) ? "1" : "0")
    IniWrite($g_sIniFile, "Stages", "Mp3",   BitAND(GUICtrlRead($idChkMp3),   $GUI_CHECKED) ? "1" : "0")
EndFunc

Func _SaveProjectEngineSettings($sProjDir)
    Local $sProjIni = $sProjDir & "\project.ini"
    IniWrite($sProjIni, "Engine", "Model",       GUICtrlRead($idInModel))
    IniWrite($sProjIni, "Engine", "Voice",       GUICtrlRead($idCmbVoice))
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
            Local $hFile = FileOpen($sOutTxt, 2 + 256) ; UTF-8 без BOM
            FileWrite($hFile, "Впишите сюда текст, который звучит в этом образце голоса. Все цифры должны быть написаны буквами.")
            FileClose($hFile)
        EndIf
        _Log("Голос успешно добавлен: " & $sSafeName & ".wav")
        _ScanFolders()
        GUICtrlSetData($idCmbVoice, $sSafeName)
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

    ; Если работаем с загруженным проектом без перенарезки (исходный .fb2 может быть удален)
    If Not $bDoSplit And $g_sActiveProjDir <> "" And FileExists($g_sActiveProjDir) Then
        DirCreate($g_sActiveProjDir & "\chunks")
        DirCreate($g_sActiveProjDir & "\tagged")
        DirCreate($g_sActiveProjDir & "\wav")
        DirCreate($g_sActiveProjDir & "\mp3")
        _Log("Продолжение проекта (нарезка пропущена): " & $g_sActiveProjDir)
        Return $g_sActiveProjDir
    EndIf

    Local $sBookPath = StringStripWS(GUICtrlRead($idInBook), 3)
    If $sBookPath = "" Or Not FileExists($sBookPath) Then
        _Log("ОШИБКА: не выбран файл книги или файл не существует.")
        Return ""
    EndIf

    Local $sOutBase = StringStripWS(GUICtrlRead($idInOutDir), 3)
    If $sOutBase = "" Then $sOutBase = $g_sOutputDir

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
        _Log("Нарезка пропущена (галочка снята). Папка проекта: " & $sProjDir)
        Return $sProjDir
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

    ; 2. Убираем пустые инлайн-теги (например <emphasis>   </emphasis>)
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

; =========================================================
; LLAMA.CPP: ЗАПУСК LLAMA-SERVER И ТЕГИРОВАНИЕ
; =========================================================

Func _LlamaStart($sModelPath)
    _LlamaStop()

    ; Рабочая папка Bin\, чтобы подхватывались общие cublas64_13.dll / cublasLt64_13.dll / cudart64_13.dll
    Local $sCmd = '"' & $g_sLlamaExe & '" -m "' & $sModelPath & '" -ngl 99 -c 8192 -np 1 --port ' & $g_iLlamaPort & ' --reasoning-budget 0'
    _Log("Запуск llama-server: " & $sCmd)
    GUICtrlSetData($idLblStatus, "Загрузка LLM-модели в llama-server...")

    $g_iLlamaPid = Run($sCmd, $g_sBinDir, @SW_HIDE)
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
            _Log("ОШИБКА: процесс llama-server.exe завершился во время загрузки модели.")
            $g_iLlamaPid = 0
            Return False
        EndIf

        If _LlamaCheckHealth() Then
            _Log("llama-server готов к работе (порт " & $g_iLlamaPort & ").")
            Return True
        EndIf

        Sleep(300)
    WEnd

    _Log("ОШИБКА: таймаут ожидания запуска llama-server.exe.")
    _LlamaStop()
    Return False
EndFunc

Func _LlamaStop()
    If $g_iLlamaPid > 0 Then
        If ProcessExists($g_iLlamaPid) Then
            ProcessClose($g_iLlamaPid)
            RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iLlamaPid, "", @SW_HIDE)
            _Log("llama-server остановлен, VRAM освобождена.")
        EndIf
        $g_iLlamaPid = 0
    EndIf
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

Func _RunTaggingPipeline()
    $g_bStopRequested = False
    GUICtrlSetState($idBtnTag,   $GUI_DISABLE)
    GUICtrlSetState($idBtnStart, $GUI_DISABLE)
    GUICtrlSetState($idBtnStop,  $GUI_ENABLE)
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
    If $sProjDir = "" Then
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

    Local $sSysPrompt = "Ты редактор текста для аудиокниги. Расставь необходимые теги эмоций и пауз, не меняя смысл и не удаляя слова. Верни только готовый текст."
    Local $sPromptFile = $g_sPromptsDir & "\" & GUICtrlRead($idCmbPrompt)
    If FileExists($sPromptFile) Then
        Local $sP = StringStripWS(_ReadTextAutoEncoding($sPromptFile), 3)
        If $sP <> "" Then $sSysPrompt = $sP
    EndIf

    If Not _LlamaStart($sModelPath) Then
        _FinishPipeline("Ошибка запуска llama-server.")
        Return
    EndIf

    _PreventSleep(True)
    _Log("Запрет сна системы включен (экран может гаснуть).")

    Local $iTotal = $aChunks[0]
    Local $sCharMapFile = $sProjDir & "\characters.txt"
    Local $sCharMap = ""

    ; === Проход 1: Карта персонажей (characters.txt) ===
    If FileExists($sCharMapFile) And FileGetSize($sCharMapFile) > 20 Then
        $sCharMap = StringStripWS(_ReadTextAutoEncoding($sCharMapFile), 3)
        _Log("Используется готовая карта персонажей: " & $sCharMapFile)
    Else
        _EnsureCharMapPrompt(True)
        Local $sCharSysPrompt = StringStripWS(_ReadTextAutoEncoding($g_sCharMapPromptFile), 3)
        If $sCharSysPrompt = "" Then
            _Log("ВНИМАНИЕ: не удалось прочитать character-map.txt, проход карты пропущен.")
        Else
            Local $iBatchSize = 8
            Local $iTotalBatches = Ceiling($iTotal / $iBatchSize)
            Local $sCurMap = "(пусто)"

            _Log("Проход 1/2: создание карты персонажей (блоков: " & $iTotalBatches & " по " & $iBatchSize & " кусков)...")
            GUICtrlSetData($idProgress, 0)

            For $iStart = 1 To $iTotal Step $iBatchSize
                If $g_bStopRequested Then ExitLoop

                Local $iEnd = $iStart + $iBatchSize - 1
                If $iEnd > $iTotal Then $iEnd = $iTotal
                Local $iBatchNum = Int(($iStart - 1) / $iBatchSize) + 1

                Local $sBatchText = ""
                For $k = $iStart To $iEnd
                    If $sBatchText <> "" Then $sBatchText &= @CRLF
                    $sBatchText &= _ReadTextAutoEncoding($sChunksDir & "\" & $aChunks[$k])
                Next

                Local $sUserMsg = "ТЕКУЩАЯ КАРТА:" & @CRLF & $sCurMap & @CRLF & @CRLF & "ФРАГМЕНТ ТЕКСТА:" & @CRLF & $sBatchText
                GUICtrlSetData($idLblStatus, "Карта персонажей: блок " & $iBatchNum & " / " & $iTotalBatches & " (" & $aChunks[$iStart] & " - " & $aChunks[$iEnd] & ")")
                _Log("Карта персонажей: блок " & $iBatchNum & "/" & $iTotalBatches & " (" & $aChunks[$iStart] & " - " & $aChunks[$iEnd] & ")...")

                Local $sRespMap = _LlamaChatRequest($sCharSysPrompt, $sUserMsg, 0.2, 2048)
                If $g_bStopRequested Then ExitLoop

                If $sRespMap <> "" Then
                    $sCurMap = $sRespMap
                Else
                    _Log("ВНИМАНИЕ: пустой ответ llama-server на блоке карты " & $iBatchNum & ", оставлена предыдущая карта.")
                EndIf

                GUICtrlSetData($idProgress, Round(($iBatchNum / $iTotalBatches) * 100))
            Next

            If $g_bStopRequested Then
                _LlamaStop()
                _FinishPipeline("Создание карты персонажей остановлено (файл characters.txt не сохранен).")
                Return
            EndIf

            If $sCurMap <> "" And $sCurMap <> "(пусто)" Then
                $sCharMap = $sCurMap
                _WriteUtf8NoBom($sCharMapFile, $sCharMap)
                _Log("Карта персонажей сохранена: " & $sCharMapFile)
            Else
                _Log("ВНИМАНИЕ: карта персонажей получилась пустой, тегирование продолжится без нее.")
            EndIf
        EndIf
    EndIf

    If $sCharMap <> "" Then
        $sSysPrompt &= @CRLF & @CRLF & "КАРТА ПЕРСОНАЖЕЙ КНИГИ (используй эти базовые голоса для реплик соответствующих героев):" & @CRLF & $sCharMap
    EndIf

    ; === Проход 2: Тегирование кусков ===
    GUICtrlSetData($idProgress, 0)
    Local $bSkipDone = (BitAND(GUICtrlRead($idChkSkip), $GUI_CHECKED) = $GUI_CHECKED)
    Local $iDone = 0

    For $i = 1 To $iTotal
        If $g_bStopRequested Then ExitLoop

        Local $sOutFile = $sTaggedDir & "\" & $aChunks[$i]
        If $bSkipDone And FileExists($sOutFile) And FileGetSize($sOutFile) > 50 Then
            $iDone += 1
            GUICtrlSetData($idProgress, Round(($i / $iTotal) * 100))
            ContinueLoop
        EndIf

        Local $sChunkText = _ReadTextAutoEncoding($sChunksDir & "\" & $aChunks[$i])
        GUICtrlSetData($idLblStatus, "Тегирование " & $i & " / " & $iTotal & ": " & $aChunks[$i])
        _Log("Тегирование: " & $aChunks[$i] & " (" & StringLen($sChunkText) & " симв.)...")

        Local $sTagged = _LlamaChatRequest($sSysPrompt, $sChunkText)
        If $g_bStopRequested Then ExitLoop

        If $sTagged <> "" Then
            _WriteUtf8NoBom($sOutFile, $sTagged)
            $iDone += 1
        Else
            _Log("ОШИБКА: пустой ответ llama-server на куске " & $aChunks[$i])
        EndIf

        GUICtrlSetData($idProgress, Round(($i / $iTotal) * 100))
    Next

    _LlamaStop()

    If $g_bStopRequested Then
        _FinishPipeline("Тегирование остановлено. Готово: " & $iDone & " из " & $iTotal)
    Else
        GUICtrlSetData($idProgress, 100)
        _FinishPipeline("Тегирование завершено: " & $iDone & " из " & $iTotal & " -> " & $sTaggedDir)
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
; ПОЛНЫЙ ЦИКЛ: ПОДГОТОВКА -> ОЗВУЧКА -> СБОРКА MP3
; =========================================================

Func _RunFullPipeline()
    $g_bStopRequested = False
    _LlamaStop() ; На всякий случай освобождаем VRAM перед Drama 3

    GUICtrlSetState($idBtnTag,   $GUI_DISABLE)
    GUICtrlSetState($idBtnStart, $GUI_DISABLE)
    GUICtrlSetState($idBtnStop,  $GUI_ENABLE)
    GUICtrlSetData($idProgress, 0)
    GUICtrlSetData($idLblStatus, "Подготовка проекта...")

    Local $sProjDir = _PrepareAndSplitBook()
    If $sProjDir = "" Then
        _FinishPipeline("Ошибка подготовки проекта.")
        Return
    EndIf

    _SaveProjectEngineSettings($sProjDir)

    Local $sChunksDir = $sProjDir & "\chunks"
    Local $sTaggedDir = $sProjDir & "\tagged"
    Local $sWavDir    = $sProjDir & "\wav"
    Local $sMp3Dir    = $sProjDir & "\mp3"

    ; Автоматически берём tagged\, если там уже есть файлы
    Local $sTextSrcDir = $sChunksDir
    Local $aTagChk = _FileListToArray($sTaggedDir, "*.txt", $FLTA_FILES)
    If Not @error And $aTagChk[0] > 0 Then
        $sTextSrcDir = $sTaggedDir
        _Log("Используются размеченные куски из: " & $sTaggedDir)
    EndIf

    ; === Этап 1: Озвучка кусков через audiocpp_cli.exe ===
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

    ; === Этап 2: Сборка глав в MP3 через ffmpeg.exe ===
    If BitAND(GUICtrlRead($idChkMp3), $GUI_CHECKED) = $GUI_CHECKED Then
        GUICtrlSetData($idLblStatus, "Сборка глав в MP3...")
        _AssembleMp3ByChapters($sWavDir, $sMp3Dir, $sProjDir)
    EndIf

    GUICtrlSetData($idProgress, 100)
    _FinishPipeline("Готово! Результат в " & $sProjDir)
EndFunc

Func _FinishPipeline($sStatusText)
    _PreventSleep(False)
    $g_iRunningPid = 0
    GUICtrlSetData($idLblStatus, $sStatusText)
    GUICtrlSetState($idBtnTag,   $GUI_ENABLE)
    GUICtrlSetState($idBtnStart, $GUI_ENABLE)
    GUICtrlSetState($idBtnStop,  $GUI_DISABLE)
    _Log($sStatusText)
EndFunc

Func _GenerateWavBatch($sTextDir, $sWavDir, $bSkipDone)
    Local $sCli = $g_sBinDir & "\audiocpp_cli.exe"
    If Not FileExists($sCli) Then
        _Log("ОШИБКА: не найден Bin\audiocpp_cli.exe")
        Return False
    EndIf

    Local $sModelPath = StringStripWS(GUICtrlRead($idInModel), 3)
    If $sModelPath = "" Or Not FileExists($sModelPath) Then
        _Log("ОШИБКА: не выбрана или не найдена модель .gguf")
        Return False
    EndIf

    Local $sVoiceSel = StringRegExpReplace(GUICtrlRead($idCmbVoice), "\s+\(нет \.txt\)$", "")
    Local $sVoiceWav = $g_sVoicesDir & "\" & $sVoiceSel & ".wav"
    Local $sVoiceTxt = $g_sVoicesDir & "\" & $sVoiceSel & ".txt"
    If Not FileExists($sVoiceWav) Or Not FileExists($sVoiceTxt) Then
        _Log("ОШИБКА: для голоса " & $sVoiceSel & " нужен и .wav, и .txt в папке voices\")
        Return False
    EndIf

    Local $sRefText = StringStripWS(_ReadTextAutoEncoding($sVoiceTxt), 3)
    $sRefText = StringReplace($sRefText, '"', "'")
    $sRefText = StringRegExpReplace($sRefText, "\r?\n", " ")

    Local $aTxt = _FileListToArray($sTextDir, "*.txt", $FLTA_FILES)
    If @error Or $aTxt[0] = 0 Then
        _Log("ОШИБКА: нет .txt кусков в " & $sTextDir)
        Return False
    EndIf

    Local $sBatchDir = $sWavDir & "\_batch_tmp"
    If FileExists($sBatchDir) Then DirRemove($sBatchDir, 1)
    DirCreate($sBatchDir)

    Local $iToGen = 0
    Local $iTotal = $aTxt[0]
    For $i = 1 To $iTotal
        Local $sBase = StringRegExpReplace($aTxt[$i], "\.txt$", "")
        Local $sTargetWav = $sWavDir & "\" & $sBase & ".wav"
        If $bSkipDone And FileExists($sTargetWav) And FileGetSize($sTargetWav) > 1000 Then
            ContinueLoop
        EndIf
        FileCopy($sTextDir & "\" & $aTxt[$i], $sBatchDir & "\" & $aTxt[$i], 1)
        $iToGen += 1
    Next

    If $iToGen = 0 Then
        DirRemove($sBatchDir, 1)
        _Log("Все WAV-куски уже готовы (пропущено: " & $iTotal & ").")
        Return True
    EndIf

    Local $iCpuLayers = _GetEffectiveCpuLayers()
    Local $sTemp = StringStripWS(GUICtrlRead($idInTemp), 3)
    Local $sTopP = StringStripWS(GUICtrlRead($idInTopP), 3)
    Local $sTopK = StringStripWS(GUICtrlRead($idInTopK), 3)

    Local $sCmd = '"' & $sCli & '"' & _
        ' --task tts --family fish_drama3 --backend cuda' & _
        ' --model "' & $sModelPath & '"' & _
        ' --voice-ref "' & $sVoiceWav & '"' & _
        ' --reference-text "' & $sRefText & '"' & _
        ' --moe-cpu-expert-layers ' & $iCpuLayers & _
        ' --temperature ' & $sTemp & _
        ' --top-p ' & $sTopP & _
        ' --top-k ' & $sTopK & _
        ' --batch-text-dir "' & $sBatchDir & '"' & _
        ' --out-dir "' & $sWavDir & '"'

    _PreventSleep(True)
    _Log("Запрет сна системы включен (экран может гаснуть).")

    _Log("Запуск Drama 3 (кусков в очереди: " & $iToGen & " из " & $iTotal & ", слоев в RAM: " & $iCpuLayers & ")...")
    GUICtrlSetData($idLblStatus, "Озвучка Drama 3: загрузка модели и старт (0/" & $iToGen & ")...")
    _Log("CMD: " & $sCmd)
    $g_iRunningPid = Run($sCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)

    If $g_iRunningPid = 0 Then
        _PreventSleep(False)
        _Log("ОШИБКА: не удалось запустить audiocpp_cli.exe")
        DirRemove($sBatchDir, 1)
        Return False
    EndIf

    Local $sBuf = ""
    Local $iDone = 0
    Local $iLastCheck = TimerInit()

    While ProcessExists($g_iRunningPid)
        Switch GUIGetMsg()
            Case $GUI_EVENT_CLOSE
                $g_bStopRequested = True
                _PreventSleep(False)
                RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
                DirRemove($sBatchDir, 1)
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
                _Log("[CLI] " & $sLine)
            Next
        EndIf

        If TimerDiff($iLastCheck) > 800 Then
            $iLastCheck = TimerInit()
            Local $aWavNow = _FileListToArray($sWavDir, "*.wav", $FLTA_FILES)
            If Not @error Then
                $iDone = $aWavNow[0]
                Local $iPct = Round(($iDone / $iTotal) * 100)
                If $iPct > 99 Then $iPct = 99
                GUICtrlSetData($idProgress, $iPct)
                GUICtrlSetData($idLblStatus, "Озвучка Drama 3: готово " & $iDone & " из " & $iTotal & " кусков (" & $iPct & "%)")
            EndIf
        EndIf

        Sleep(30)
    WEnd

    $sBuf &= StdoutRead($g_iRunningPid)
    If StringStripWS($sBuf, 3) <> "" Then
        Local $aTail = StringSplit($sBuf, @LF)
        For $k = 1 To $aTail[0]
            Local $sTailLine = StringStripWS($aTail[$k], 3)
            If $sTailLine <> "" Then _Log("[CLI] " & $sTailLine)
        Next
    EndIf

    _PreventSleep(False)
    _Log("Запрет сна системы снят.")

    DirRemove($sBatchDir, 1)
    Return (Not $g_bStopRequested)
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

    For $i = 1 To $aWavs[0]
        Local $sChap = StringLeft($aWavs[$i], 2)
        If $sCurChap = "" Then $sCurChap = $sChap

        If $sChap <> $sCurChap Then
            _RunFfmpegConcat($sFfmpeg, $sWavDir, $sMp3Dir & "\" & $sSafeName & "_ch" & $sCurChap & ".mp3", $sConcatText)
            $sCurChap = $sChap
            $sConcatText = ""
        EndIf

        $sConcatText &= "file '" & StringReplace($sWavDir & "\" & $aWavs[$i], "\", "/") & "'" & @CRLF
    Next

    If $sConcatText <> "" Then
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

Func _PreventSleep($bEnable = True)
    Local Const $ES_CONTINUOUS      = 0x80000000
    Local Const $ES_SYSTEM_REQUIRED = 0x00000001
    Local $iFlags = $bEnable ? BitOR($ES_CONTINUOUS, $ES_SYSTEM_REQUIRED) : $ES_CONTINUOUS
    DllCall("kernel32.dll", "dword", "SetThreadExecutionState", "dword", $iFlags)
EndFunc