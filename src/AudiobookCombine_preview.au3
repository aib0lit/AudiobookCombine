; =========================================================
; AudiobookCombine v17 - Немодальная прилипающая панель предпросмотра SRT (540x720)
; - Взаимоисключающая с панелью музыки (при открытии закрывает панель музыки)
; - Встроенный видеоплеер Bin\mpv.exe (--wid, --hwdec=no = 0 МБ VRAM, JSON IPC)
; - Плоская GDI+ полоса таймлайна (левый/правый соседи + зелёный текущий блок) + осциллограмма оригинала
; - Перетаскивание краёв/центра блока ЛКМ, сдвиг вида ПКМ, зум колёсиком мыши, автоцентрирование (>=25%)
; - Бегущая вертикальная линия воспроизведения (плейхед)
; - Обновление строки в списке 4 раза/сек во время перетаскивания + автоподхват внешних правок .srt
; - Квадратная кнопка открывает .srt в системном редакторе .txt (Notepad++, EditPlus, Блокнот и т.д.)
; Подключается через #include "AudiobookCombine_preview.au3"
; =========================================================
#include-once

; =========================================================
; ПУБЛИЧНЫЙ API ПАНЕЛИ
; =========================================================

Func _Prev_Toggle()
	If $g_hPrevGUI <> 0 Then
		_Prev_Close()
	Else
		_Prev_Open()
	EndIf
EndFunc

Func _Prev_Open()
	If $g_hMusicGUI <> 0 Then _Music_Close()

	If $g_hPrevGUI <> 0 Then
		_Prev_SyncDockPos()
		_Prev_ReloadProject()
		Return
	EndIf

	Local $sSrtPath = StringStripWS(GUICtrlRead($idInSrt), 3)
	Local $sVidPath = StringStripWS(GUICtrlRead($idInVideo), 3)
	If $sSrtPath = "" And $sVidPath = "" Then
		MsgBox(48, "Предпросмотр SRT", "Сначала выберите файл субтитров (.srt) или видеофайл.", 0, $hGUI)
		Return
	EndIf

	_LoadSrtMixSettingsFromIni()

	Local $iSideW = _S(540)
	Local $iSideH = _S(720)
	Local $iInitX = 0, $iInitY = 0
	_Prev_CalcDockXY($iSideW, $iInitX, $iInitY)

	$g_hPrevGUI = GUICreate("Предпросмотр SRT", $iSideW, $iSideH, $iInitX, $iInitY, _
			BitOR($WS_CAPTION, $WS_SYSMENU, $WS_CLIPCHILDREN), 0, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp, -1, $g_hPrevGUI)
	GUISetBkColor($g_iClrSandBg, $g_hPrevGUI)
	GUISetFont(9, 400, 0, "Segoe UI", $g_hPrevGUI)

	; 1. Область видео (516x260)
	$idPrevVidHost = GUICtrlCreateLabel("", _S(12), _S(10), _S(516), _S(260), $SS_BLACKRECT)
	GUICtrlSetTip($idPrevVidHost, "Область предпросмотра видео (Bin\mpv.exe, без нагрузки на VRAM)")
	$idPrevPicFallback = GUICtrlCreatePic("", _S(12), _S(10), _S(516), _S(260))
	GUICtrlSetTip($idPrevPicFallback, "Стоп-кадр видео (режим без mpv.exe)")
	GUICtrlSetState($idPrevPicFallback, $GUI_HIDE)

	; 2. Панель прослушки (все кнопки h=24, y=278)
	$idPrevBtnMix  = GUICtrlCreateButton(ChrW(0x25B6) & " Микс",  _S(12),  _S(278), _S(82), _S(24))
	$idPrevBtnOrig = GUICtrlCreateButton("Оригинал",               _S(98),  _S(278), _S(78), _S(24))
	$idPrevBtnWav  = GUICtrlCreateButton("WAV",                   _S(180), _S(278), _S(52), _S(24))
	$idPrevBtnStop = GUICtrlCreateButton(ChrW(0x25A0) & " Стоп",  _S(236), _S(278), _S(64), _S(24))
	_Prev_StyleBtn($idPrevBtnMix,  True)
	_Prev_StyleBtn($idPrevBtnOrig, False)
	_Prev_StyleBtn($idPrevBtnWav,  False)
	_Prev_StyleBtn($idPrevBtnStop, False, True)
	GUICtrlSetTip($idPrevBtnMix,  "Свести фрагмент оригинала + srt_XXXX.wav с параметрами из settings.ini и проиграть с видео (двойной клик по строке)")
	GUICtrlSetTip($idPrevBtnOrig, "Проиграть оригинальный фрагмент видео со звуком вокруг выбранного блока")
	GUICtrlSetTip($idPrevBtnWav,  "Прослушать чистый wav\srt_XXXX.wav (из временной копии, без блокировки файла)")
	GUICtrlSetTip($idPrevBtnStop, "Остановить прослушку и поставить видео на паузу")

	$idPrevLblInfo = GUICtrlCreateLabel("Выберите блок в списке", _S(308), _S(281), _S(220), _S(18))
	GUICtrlSetBkColor($idPrevLblInfo, $g_iClrSandBg)
	GUICtrlSetColor($idPrevLblInfo, $g_iClrSandSubText)
	GUICtrlSetFont($idPrevLblInfo, 8.5, 600, 0, "Segoe UI")
	GUICtrlSetTip($idPrevLblInfo, "Номер текущего блока и сравнение длительности WAV с доступным окном")

	; 3. Мелкая информационная строка параметров [SRT_Mix] из settings.ini (y=308)
	$idPrevLblIniInfo = GUICtrlCreateLabel("", _S(12), _S(308), _S(516), _S(16))
	GUICtrlSetBkColor($idPrevLblIniInfo, $g_iClrSandBg)
	GUICtrlSetColor($idPrevLblIniInfo, $g_iClrSandSubText)
	GUICtrlSetFont($idPrevLblIniInfo, 8, 400, 0, "Segoe UI")
	GUICtrlSetTip($idPrevLblIniInfo, "Текущие параметры дакинга из settings.ini (секция [SRT_Mix], перечитываются при каждой прослушке)")
	_Prev_UpdateIniInfoLabel()

	; 4. Полоса таймлайна + увеличенная осциллограмма оригинала (y=330, w=516, h=68)
	$idPrevPicTimeline = GUICtrlCreatePic("", _S(12), _S(330), _S(516), _S(68))
	GUICtrlSetStyle($idPrevPicTimeline, 0x000E) ; $SS_BITMAP без $SS_NOTIFY - клики и таскание проходят напрямую в окно
	GUICtrlSetTip($idPrevPicTimeline, _
			"Таймлайн блока (сверху) и увеличенная вейвформа оригинала (снизу)." & @CRLF & _
			"ЛКМ за края зелёного блока - изменить начало/конец; за центр - сдвинуть; по соседу - выбрать его." & @CRLF & _
			"Колёсико мыши - масштаб; СКМ - сброс масштаба; ПКМ - сдвиг вида внутри фрагмента.")

	; 5. Список блоков SRT (y=404, h=194)
	$idPrevLV = GUICtrlCreateListView("#|Время|Пол|Статус|Текст", _S(12), _S(404), _S(516), _S(194), _
			BitOR($LVS_REPORT, $LVS_SINGLESEL, $LVS_SHOWSELALWAYS))
	$g_hPrevLV = GUICtrlGetHandle($idPrevLV)
	_GUICtrlListView_SetExtendedListViewStyle($idPrevLV, BitOR($LVS_EX_FULLROWSELECT, $LVS_EX_GRIDLINES, $LVS_EX_DOUBLEBUFFER))
	_GUICtrlListView_SetColumnWidth($idPrevLV, 0, _S(42))
	_GUICtrlListView_SetColumnWidth($idPrevLV, 1, _S(72))
	_GUICtrlListView_SetColumnWidth($idPrevLV, 2, _S(46))
	_GUICtrlListView_SetColumnWidth($idPrevLV, 3, _S(78))
	_GUICtrlListView_SetColumnWidth($idPrevLV, 4, _S(250))
	GUICtrlSetTip($idPrevLV, "Список блоков SRT. Клик - выбрать и показать кадр, двойной клик - прослушать микс/оригинал")

	; 6. Редактор текста выбранного блока (уже на 20%) + поле настроения справа всклей (y=606, h=42)
	$idPrevEdText = GUICtrlCreateEdit("", _S(12), _S(606), _S(406), _S(42), BitOR($ES_MULTILINE, $ES_AUTOVSCROLL, $WS_VSCROLL))
	GUICtrlSetBkColor($idPrevEdText, $g_iClrSandInput)
	GUICtrlSetColor($idPrevEdText, $g_iClrSandText)
	GUICtrlSetFont($idPrevEdText, 9, 400, 0, "Segoe UI")
	GUICtrlSetTip($idPrevEdText, "Текст выбранного блока субтитров. После правки нажмите «Сохранить блок»")

	Local $idPrevLblEmo = GUICtrlCreateLabel("Настроение:", _S(422), _S(606), _S(106), _S(16))
	GUICtrlSetBkColor($idPrevLblEmo, $g_iClrSandBg)
	GUICtrlSetColor($idPrevLblEmo, $g_iClrSandSubText)
	GUICtrlSetFont($idPrevLblEmo, 8, 600, 0, "Segoe UI")

	$idPrevCmbEmo = GUICtrlCreateCombo("", _S(422), _S(623), _S(106), _S(24), BitOR($CBS_DROPDOWN, $WS_VSCROLL))
	GUICtrlSetData($idPrevCmbEmo, "Нейтрально|Грустно|Злость|Восторг|Радость|Смех|Напряжённо|Испуганно|Удивлённо|Устало|Шёпотом|Крик|Паника", "Нейтрально")
	GUICtrlSetTip($idPrevCmbEmo, "Настроение/эмоция блока из omni_cache.tsv. Можно выбрать из списка или вписать своё - сохраняется кнопкой «Сохранить блок»")

	; 7. Чёрная строка статуса/ошибки (зелёный текст) + кнопка открытия .srt в текстовом редакторе (y=654, h=24)
	$idPrevEdErr = GUICtrlCreateInput("Синхронизация: ошибок нет", _S(12), _S(654), _S(488), _S(24), BitOR($ES_READONLY, $ES_AUTOHSCROLL))
	GUICtrlSetBkColor($idPrevEdErr, 0x141414)
	GUICtrlSetColor($idPrevEdErr, 0x52FF70)
	GUICtrlSetFont($idPrevEdErr, 8.5, 600, 0, "Consolas")
	GUICtrlSetTip($idPrevEdErr, "Статус синхронизации и уведомления об ошибках наложения реплик")

	$idPrevBtnErrRep = GUICtrlCreateButton(ChrW(0x2261), _S(504), _S(654), _S(24), _S(24))
	_Prev_StyleBtn($idPrevBtnErrRep, True)
	GUICtrlSetTip($idPrevBtnErrRep, "Открыть текущий файл .srt в системном редакторе текста (Notepad++, EditPlus, Блокнот и т.д.)")

	; 8. Нижний ряд действий (все кнопки h=24, y=686)
	$idPrevBtnSaveTxt  = GUICtrlCreateButton("Сохранить блок",  _S(12),  _S(686), _S(126), _S(24))
	$idPrevBtnGender   = GUICtrlCreateButton("Сменить пол (M)", _S(144), _S(686), _S(130), _S(24))
	$idPrevBtnClearTxt = GUICtrlCreateButton("Очистить текст",  _S(280), _S(686), _S(120), _S(24))
	$idPrevBtnDelWav   = GUICtrlCreateButton("Удалить WAV",     _S(406), _S(686), _S(122), _S(24))
	_Prev_StyleBtn($idPrevBtnSaveTxt,  True)
	_Prev_StyleBtn($idPrevBtnGender,   False)
	_Prev_StyleBtn($idPrevBtnClearTxt, False)
	_Prev_StyleBtn($idPrevBtnDelWav,   True, True)
	GUICtrlSetTip($idPrevBtnSaveTxt,  "Сохранить текст блока в .srt, настроение в omni_cache.tsv и удалить старый WAV")
	GUICtrlSetTip($idPrevBtnGender,   "Сменить пол говорящего M/F в omni_cache.tsv (если WAV уже есть - предложит удалить его для переозвучки)")
	GUICtrlSetTip($idPrevBtnClearTxt, "Удалить ТОЛЬКО текст блока в .srt (номер и тайминг останутся) и удалить его WAV")
	GUICtrlSetTip($idPrevBtnDelWav,   "Остановить прослушку и сразу удалить wav\srt_XXXX.wav (для переозвучки)")

	_Dock_EnsureHooksRegistered()
	If Not $g_bPrevHooksReg Then
		GUIRegisterMsg($WM_NOTIFY, "_Prev_WM_NOTIFY")
		GUIRegisterMsg(0x020A, "_Prev_WM_MOUSEWHEEL")  ; WM_MOUSEWHEEL
		GUIRegisterMsg(0x0201, "_Prev_WM_LBUTTONDOWN") ; WM_LBUTTONDOWN
		GUIRegisterMsg(0x0200, "_Prev_WM_MOUSEMOVE")   ; WM_MOUSEMOVE
		GUIRegisterMsg(0x0202, "_Prev_WM_LBUTTONUP")   ; WM_LBUTTONUP
		GUIRegisterMsg(0x0204, "_Prev_WM_RBUTTONDOWN") ; WM_RBUTTONDOWN
		GUIRegisterMsg(0x0205, "_Prev_WM_RBUTTONUP")   ; WM_RBUTTONUP
		GUIRegisterMsg(0x0207, "_Prev_WM_MBUTTONDOWN") ; WM_MBUTTONDOWN
		GUIRegisterMsg(0x0020, "_Prev_WM_SETCURSOR")   ; WM_SETCURSOR
		$g_bPrevHooksReg = True
	EndIf

	GUISetState(@SW_SHOWNOACTIVATE, $g_hPrevGUI)
	GUICtrlSetData($idBtnSrtPreview, "Превью " & ChrW(0x25C0))
	_Prev_SyncDockPos()
	_Prev_SetBusyMode($g_bPrevBusy)

	_Prev_InitVideoEngine()
	_Prev_ReloadProject()
	_Prev_ApplyErrBarUI()
EndFunc

Func _Prev_Close()
	If $g_hPrevGUI = 0 Then Return
	_Prev_StopPlayback()
	_Prev_ShutdownMpv()
	_Prev_CleanupTempFiles()
	If $g_hPrevFallbackBmp <> 0 Then
		DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $g_hPrevFallbackBmp)
		$g_hPrevFallbackBmp = 0
	EndIf
	_Prev_TlDisposeBitmaps()
	GUIDelete($g_hPrevGUI)
	$g_hPrevGUI = 0
	$g_hPrevLV = 0
	$g_iPrevCurBlk = -1
	$g_iPrevPendingSelRow = -1
	$g_bPrevPendingPlayMix = False
	$g_iPrevTlDragMode = 0
	$g_bPrevTlNeedRedraw = False
	$g_sPrevLoadedVideo = ""
	If $idBtnSrtPreview <> 0 Then GUICtrlSetData($idBtnSrtPreview, "Превью " & ChrW(0x25B6))
EndFunc

Func _Prev_ShutdownProcess()
	_Prev_StopPlayback()
	_Prev_ShutdownMpv()
	_Prev_CleanupTempFiles()
	_Prev_TlDisposeBitmaps()
EndFunc

Func _Prev_EmoEnToRu($sEn)
	Switch StringLower(StringStripWS($sEn, 3))
		Case "", "neutral"
			Return "Нейтрально"
		Case "sad"
			Return "Грустно"
		Case "angry"
			Return "Злость"
		Case "excited"
			Return "Восторг"
		Case "happy"
			Return "Радость"
		Case "laughing"
			Return "Смех"
		Case "tense"
			Return "Напряжённо"
		Case "fearful"
			Return "Испуганно"
		Case "surprised"
			Return "Удивлённо"
		Case "tired"
			Return "Устало"
		Case "whispering"
			Return "Шёпотом"
		Case "shouting"
			Return "Крик"
		Case "panicked"
			Return "Паника"
		Case Else
			Return StringStripWS($sEn, 3)
	EndSwitch
EndFunc

Func _Prev_EmoRuToEn($sRu)
	Local $sLow = StringLower(StringStripWS($sRu, 3))
	Switch $sLow
		Case "", "нейтрально"
			Return "neutral"
		Case "грустно"
			Return "sad"
		Case "злость"
			Return "angry"
		Case "восторг"
			Return "excited"
		Case "радость"
			Return "happy"
		Case "смех"
			Return "laughing"
		Case "напряжённо", "напряженно"
			Return "tense"
		Case "испуганно"
			Return "fearful"
		Case "удивлённо", "удивленно"
			Return "surprised"
		Case "устало"
			Return "tired"
		Case "шёпотом", "шепотом"
			Return "whispering"
		Case "крик"
			Return "shouting"
		Case "паника"
			Return "panicked"
		Case Else
			Return $sLow
	EndSwitch
EndFunc

Func _Prev_SetBusyMode($bBusy)
	$g_bPrevBusy = $bBusy
	If $g_hPrevGUI = 0 Then Return
	Local $iMutState = $bBusy ? $GUI_DISABLE : $GUI_ENABLE
	GUICtrlSetState($idPrevBtnSaveTxt,  $iMutState)
	GUICtrlSetState($idPrevBtnGender,   $iMutState)
	GUICtrlSetState($idPrevBtnClearTxt, $iMutState)
	GUICtrlSetState($idPrevBtnDelWav,   $iMutState)
	GUICtrlSetState($idPrevEdText,      $iMutState)
	GUICtrlSetState($idPrevCmbEmo,      $iMutState)
EndFunc

Func _Prev_ShowSyncError($iFirstBlkIdx, $sChainNums, $sReportPath)
	Local $sMsg = ($sChainNums <> "") _
			? ("Блоки " & $sChainNums & " накладываются - укоротите текст") _
			: "Обнаружено наложение реплик - укоротите текст"
	$g_sPrevErrText = $sMsg
	$g_sPrevErrReportPath = $sReportPath

	If $g_hPrevGUI = 0 Then
		_Prev_Open()
	Else
		_Prev_ReloadProject()
	EndIf
	If $g_hPrevGUI = 0 Then Return

	_Prev_ApplyErrBarUI()
	If $iFirstBlkIdx >= 0 And $iFirstBlkIdx < UBound($g_aPrevBlocks) Then
		_Prev_SelectBlockIndex($iFirstBlkIdx)
	EndIf
EndFunc

Func _Prev_ClearSyncError($sStatusText = "Синхронизация: ошибок нет")
	$g_sPrevErrText = $sStatusText
	If $sStatusText = "Синхронизация: ошибок нет" Then $g_sPrevErrReportPath = ""
	If $g_hPrevGUI <> 0 Then _Prev_ApplyErrBarUI()
EndFunc

Func _Prev_ApplyErrBarUI()
	If $g_hPrevGUI = 0 Then Return
	Local $sTxt = ($g_sPrevErrText <> "") ? $g_sPrevErrText : "Синхронизация: ошибок нет"
	GUICtrlSetData($idPrevEdErr, $sTxt)

	Local $bHasSrt = ($g_sPrevSrtPath <> "" And FileExists($g_sPrevSrtPath))
	GUICtrlSetState($idPrevBtnErrRep, $bHasSrt ? $GUI_ENABLE : $GUI_DISABLE)
EndFunc

; Находит системный редактор для .txt через AssocQueryStringW (Notepad++, EditPlus и т.д.)
Func _Prev_FindSystemTextEditor()
	Local $tBuf = DllStructCreate("wchar[1024]")
	Local $aRes = DllCall("shlwapi.dll", "long", "AssocQueryStringW", _
			"dword", 0x00000040, _ ; ASSOCF_NOTRUNCATE
			"dword", 2, _          ; ASSOCSTR_EXECUTABLE
			"wstr", ".txt", _
			"wstr", "open", _
			"struct*", $tBuf, _
			"dword*", 1024)
	If Not @error And $aRes[0] = 0 Then
		Local $sExe = StringStripWS(DllStructGetData($tBuf, 1), 3)
		If $sExe <> "" And FileExists($sExe) Then Return $sExe
	EndIf
	Return @WindowsDir & "\notepad.exe"
EndFunc

Func _Prev_OpenSrtInEditor()
	If $g_sPrevSrtPath = "" Or Not FileExists($g_sPrevSrtPath) Then
		GUICtrlSetData($idPrevEdErr, "Файл субтитров (.srt) не выбран")
		Return
	EndIf
	Local $sEditor = _Prev_FindSystemTextEditor()
	Run('"' & $sEditor & '" "' & $g_sPrevSrtPath & '"')
EndFunc

Func _Prev_RecordSrtStamp()
	If $g_sPrevSrtPath <> "" And FileExists($g_sPrevSrtPath) Then
		$g_sPrevSrtMTime = FileGetTime($g_sPrevSrtPath, 0, 1)
		$g_iPrevSrtSize  = FileGetSize($g_sPrevSrtPath)
	Else
		$g_sPrevSrtMTime = ""
		$g_iPrevSrtSize  = -1
	EndIf
EndFunc

Func _Prev_CheckExternalSrtChange()
	If $g_hPrevGUI = 0 Or $g_bPrevBusy Or $g_iPrevTlDragMode <> 0 Then Return
	If $g_sPrevSrtPath = "" Or Not FileExists($g_sPrevSrtPath) Then Return
	If TimerDiff($g_hPrevSrtWatchTimer) < 700 Then Return
	$g_hPrevSrtWatchTimer = TimerInit()

	Local $sCurMTime = FileGetTime($g_sPrevSrtPath, 0, 1)
	Local $iCurSize  = FileGetSize($g_sPrevSrtPath)
	If $sCurMTime <> $g_sPrevSrtMTime Or $iCurSize <> $g_iPrevSrtSize Then
		Sleep(150) ; даём внешнему редактору дописать файл на диск
		_Log("[Превью] Обнаружено внешнее изменение .srt - автообновление списка.")
		_Prev_ReloadProject()
	EndIf
EndFunc

Func _Prev_Tick()
	If $g_hPrevGUI = 0 Then Return

	; 1. Авто-остановка прослушки по окончании клипа
	If $g_bPrevPlaying And $g_iPrevStopAfterMs > 0 And TimerDiff($g_hPrevStopTimer) >= $g_iPrevStopAfterMs Then
		_Prev_StopPlayback()
	EndIf

	; 2. Плавный бегущий плейхед во время прослушки (~22 FPS)
	If $g_bPrevPlaying And $g_iPrevPlayStartMs >= 0 And TimerDiff($g_hPrevPlayheadTimer) >= 45 Then
		$g_hPrevPlayheadTimer = TimerInit()
		Local $iCurMs = $g_iPrevPlayStartMs + Int(TimerDiff($g_hPrevStopTimer))
		_Prev_TlBlitWithPlayhead($iCurMs)
	EndIf

	; 3. Отложенная перерисовка таймлайна (после зума/перетаскивания)
	If $g_bPrevTlNeedRedraw Then
		$g_bPrevTlNeedRedraw = False
		_Prev_TlRenderBase()
	EndIf

	; 4. Обновление строки в ListView 4 раза в секунду во время перетаскивания
	If $g_iPrevTlDragMode >= 1 And $g_iPrevTlDragMode <= 3 And TimerDiff($g_hPrevDragLvTimer) >= 250 Then
		$g_hPrevDragLvTimer = TimerInit()
		_Prev_RefreshCurrentRow()
	EndIf

	; 5. Автоподхват внешних ручных правок .srt
	_Prev_CheckExternalSrtChange()

	; 6. Отложенная смена выбранной строки из WM_NOTIFY или клика по соседу на таймлайне
	If $g_iPrevPendingSelRow >= 0 Then
		Local $iRow = $g_iPrevPendingSelRow
		$g_iPrevPendingSelRow = -1
		If Not _GUICtrlListView_GetItemSelected($idPrevLV, $iRow) Then
			_GUICtrlListView_SetItemSelected($idPrevLV, $iRow, True, True)
			_GUICtrlListView_EnsureVisible($idPrevLV, $iRow)
			$g_iPrevPendingSelRow = -1
		EndIf
		_Prev_OnSelectRow($iRow)
	EndIf

	; 7. Отложенный двойной клик по строке
	If $g_bPrevPendingPlayMix Then
		$g_bPrevPendingPlayMix = False
		If $g_iPrevCurBlk >= 0 Then
			_Prev_RefreshCurrentRow()
			Local $sWavPath = _Prev_GetBlkWavPath($g_iPrevCurBlk)
			If $sWavPath <> "" And FileExists($sWavPath) Then
				_Prev_PlayMix()
			Else
				_Prev_PlayOrig()
			EndIf
		EndIf
	EndIf
EndFunc

Func _Prev_HandleMsg($iCtrlId)
	If $g_hPrevGUI = 0 Or $iCtrlId = 0 Then Return
	Switch $iCtrlId
		Case $GUI_EVENT_CLOSE
			_Prev_Close()
		Case $idPrevBtnMix
			_Prev_PlayMix()
		Case $idPrevBtnOrig
			_Prev_PlayOrig()
		Case $idPrevBtnWav
			_Prev_PlayWavOnly()
		Case $idPrevBtnStop
			_Prev_StopPlayback()
		Case $idPrevBtnErrRep
			_Prev_OpenSrtInEditor()
		Case $idPrevBtnSaveTxt
			If Not $g_bPrevBusy Then _Prev_SaveBlockText()
		Case $idPrevBtnGender
			If Not $g_bPrevBusy Then _Prev_ToggleBlockGender()
		Case $idPrevBtnClearTxt
			If Not $g_bPrevBusy Then _Prev_ClearBlockText()
		Case $idPrevBtnDelWav
			If Not $g_bPrevBusy Then _Prev_DeleteBlockWav()
	EndSwitch
EndFunc

; =========================================================
; ПРИЛИПАНИЕ И WM-ХУКИ
; =========================================================

Func _Prev_StyleBtn($idBtn, $bBold = False, $bDanger = False)
	GUICtrlSetBkColor($idBtn, $bDanger ? $g_iClrSandBtnStop : $g_iClrSandBtn)
	GUICtrlSetColor($idBtn, $g_iClrSandText)
	GUICtrlSetFont($idBtn, 8.5, $bBold ? 700 : 600, 0, "Segoe UI")
EndFunc

Func _Prev_UpdateIniInfoLabel()
	If $g_hPrevGUI = 0 Or $idPrevLblIniInfo = 0 Then Return
	Local $sTxt = "Параметры из settings.ini [SRT_Mix]: дакинг " & Round($g_fSrtDuckLevel * 100) & _
			"%, удерж. " & StringFormat("%.2f", $g_fSrtDuckHoldSec) & " с, сдвиг " & $g_iSrtVoiceoverDelayMs & " мс"
	GUICtrlSetData($idPrevLblIniInfo, $sTxt)
EndFunc

Func _Prev_GetWorkAreaForHwnd($hWnd, ByRef $iWL, ByRef $iWT, ByRef $iWR, ByRef $iWB)
	$iWL = 0
	$iWT = 0
	$iWR = @DesktopWidth
	$iWB = @DesktopHeight
	Local $aMon = DllCall("user32.dll", "handle", "MonitorFromWindow", "hwnd", $hWnd, "dword", 2)
	If @error Or $aMon[0] = 0 Then Return
	Local $tMI = DllStructCreate("dword cbSize;long rcMon[4];long rcWork[4];dword dwFlags")
	DllStructSetData($tMI, "cbSize", DllStructGetSize($tMI))
	Local $aRes = DllCall("user32.dll", "bool", "GetMonitorInfoW", "handle", $aMon[0], "struct*", $tMI)
	If Not @error And $aRes[0] Then
		$iWL = DllStructGetData($tMI, "rcWork", 1)
		$iWT = DllStructGetData($tMI, "rcWork", 2)
		$iWR = DllStructGetData($tMI, "rcWork", 3)
		$iWB = DllStructGetData($tMI, "rcWork", 4)
	EndIf
EndFunc

Func _Prev_CalcDockXY($iOuterW, ByRef $iOutX, ByRef $iOutY)
	Local $tMain = _WinAPI_GetWindowRect($hGUI)
	Local $iML = DllStructGetData($tMain, "Left")
	Local $iMT = DllStructGetData($tMain, "Top")
	Local $iMR = DllStructGetData($tMain, "Right")

	Local $iWL = 0, $iWT = 0, $iWR = @DesktopWidth, $iWB = @DesktopHeight
	_Prev_GetWorkAreaForHwnd($hGUI, $iWL, $iWT, $iWR, $iWB)

	Local $iGap = _S(4)
	$iOutY = $iMT
	If ($iMR + $iGap + $iOuterW) <= $iWR Then
		$iOutX = $iMR + $iGap
	ElseIf ($iML - $iGap - $iOuterW) >= $iWL Then
		$iOutX = $iML - $iGap - $iOuterW
	Else
		$iOutX = $iWR - $iOuterW
		If $iOutX < $iWL Then $iOutX = $iWL
	EndIf
EndFunc

Func _Prev_SyncDockPos()
	If $g_hPrevGUI = 0 Or $g_bPrevSyncingPos Then Return
	If BitAND(WinGetState($hGUI), 16) Then Return
	$g_bPrevSyncingPos = True

	Local $tPrev = _WinAPI_GetWindowRect($g_hPrevGUI)
	Local $iOuterW = DllStructGetData($tPrev, "Right") - DllStructGetData($tPrev, "Left")
	If $iOuterW < _S(200) Then $iOuterW = _S(546)

	Local $iX = 0, $iY = 0
	_Prev_CalcDockXY($iOuterW, $iX, $iY)

	DllCall("user32.dll", "bool", "SetWindowPos", "hwnd", $g_hPrevGUI, "hwnd", 0, _
			"int", $iX, "int", $iY, "int", 0, "int", 0, "uint", 0x0015)
	$g_bPrevSyncingPos = False
EndFunc

Func _Dock_EnsureHooksRegistered()
	If Not $g_bDockHookReg Then
		GUIRegisterMsg(0x0047, "_Dock_WM_WINDOWPOSCHANGED")
		$g_bDockHookReg = True
	EndIf
EndFunc

Func _Dock_WM_WINDOWPOSCHANGED($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam, $lParam
	If $hWnd = $hGUI Then
		If $g_hPrevGUI <> 0 Then _Prev_SyncDockPos()
		If $g_hMusicGUI <> 0 Then _Music_SyncDockPos()
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc

Func _Prev_WM_NOTIFY($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Or $g_hPrevLV = 0 Then Return $GUI_RUNDEFMSG
	Local $tHdr = DllStructCreate($tagNMHDR, $lParam)
	If DllStructGetData($tHdr, "hWndFrom") <> $g_hPrevLV Then Return $GUI_RUNDEFMSG

	Local $iCode = DllStructGetData($tHdr, "Code")
	If $iCode = $LVN_ITEMCHANGED Then
		Local $tNmlv = DllStructCreate($tagNMLISTVIEW, $lParam)
		Local $iNewState = DllStructGetData($tNmlv, "NewState")
		Local $iOldState = DllStructGetData($tNmlv, "OldState")
		Local $iItem     = DllStructGetData($tNmlv, "Item")
		If BitAND($iNewState, 0x0002) And Not BitAND($iOldState, 0x0002) And $iItem >= 0 Then
			$g_iPrevPendingSelRow = $iItem
		EndIf
	ElseIf $iCode = $NM_DBLCLK Then
		Local $tAct = DllStructCreate($tagNMITEMACTIVATE, $lParam)
		Local $iIdx = DllStructGetData($tAct, "Index")
		If $iIdx >= 0 Then
			$g_iPrevPendingSelRow = $iIdx
			$g_bPrevPendingPlayMix = True
		EndIf
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc

; =========================================================
; ТАЙМЛАЙН БЛОКОВ + ВЕЙВФОРМА ОРИГИНАЛА (GDI+, 516x40)
; =========================================================

Func _Prev_TlDisposeBitmaps()
	If $g_hPrevTlBaseBmp <> 0 Then
		_GDIPlus_BitmapDispose($g_hPrevTlBaseBmp)
		$g_hPrevTlBaseBmp = 0
	EndIf
	If $g_hPrevTlDisplayHBmp <> 0 Then
		DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $g_hPrevTlDisplayHBmp)
		$g_hPrevTlDisplayHBmp = 0
	EndIf
EndFunc

Func _Prev_TlMsToX($iMs)
	Local $iSpan = $g_iPrevTlViewEndMs - $g_iPrevTlViewStartMs
	If $iSpan <= 0 Then Return 0
	Return (($iMs - $g_iPrevTlViewStartMs) / $iSpan) * Number(_S(516))
EndFunc

Func _Prev_TlXToMs($fX)
	Local $iSpan = $g_iPrevTlViewEndMs - $g_iPrevTlViewStartMs
	Return Int(Round($g_iPrevTlViewStartMs + ($fX / Number(_S(516))) * $iSpan))
EndFunc

Func _Prev_TlGetNeighborBounds($iBlk, ByRef $iPrevEndOut, ByRef $iNextStartOut)
	$iPrevEndOut = 0
	$iNextStartOut = 999999999
	Local $iN = UBound($g_aPrevBlocks)
	If $iBlk > 0 Then $iPrevEndOut = $g_aPrevBlocks[$iBlk - 1][2]
	If $iBlk >= 0 And $iBlk < ($iN - 1) Then $iNextStartOut = $g_aPrevBlocks[$iBlk + 1][1]
EndFunc

; Сброс окна просмотра так, чтобы слева и справа было видно ~1/10 соседних блоков (с ограничением на большие паузы)
Func _Prev_TlResetViewForBlock($iBlk)
	If $iBlk < 0 Or $iBlk >= UBound($g_aPrevBlocks) Then Return
	Local $iS = $g_aPrevBlocks[$iBlk][1]
	Local $iE = $g_aPrevBlocks[$iBlk][2]
	Local $iDur = $iE - $iS
	If $iDur < 300 Then $iDur = 300

	Local $iPrevEnd = 0, $iNextStart = 999999999
	_Prev_TlGetNeighborBounds($iBlk, $iPrevEnd, $iNextStart)

	Local $iGapL = ($iBlk > 0) ? ($iS - $iPrevEnd) : 1500
	Local $iGapR = ($iBlk < UBound($g_aPrevBlocks) - 1) ? ($iNextStart - $iE) : 1500
	If $iGapL < 0 Then $iGapL = 0
	If $iGapR < 0 Then $iGapR = 0
	If $iGapL > 4000 Then $iGapL = 4000
	If $iGapR > 4000 Then $iGapR = 4000

	; Внутренняя зона (8/10) = gapL + block + gapR, по 1/10 с боков на края соседей
	Local $iInnerSpan = $iGapL + $iDur + $iGapR
	If $iInnerSpan < 1500 Then $iInnerSpan = 1500
	Local $iTotalSpan = Int($iInnerSpan / 0.80)
	Local $iSideSpan  = Int($iTotalSpan * 0.10)

	Local $iMid = Int(($iS + $iE) / 2)
	Local $iVStart = ($iBlk > 0 And $iGapL < 4000) ? ($iPrevEnd - $iSideSpan) : ($iMid - Int($iTotalSpan / 2))
	Local $iVEnd   = $iVStart + $iTotalSpan
	If $iVStart < 0 Then
		$iVStart = 0
		$iVEnd = $iTotalSpan
	EndIf

	$g_iPrevTlViewStartMs = $iVStart
	$g_iPrevTlViewEndMs   = $iVEnd
EndFunc

; Извлекает лёгкий буфер PCM 2000 Гц (+/- 10 сек вокруг текущего блока) для мгновенной вейвформы
Func _Prev_TlLoadWaveformForBlock($iBlk)
	$g_dPrevWfPcm = Binary("")
	$g_iPrevWfStartMs = 0
	$g_iPrevWfDurMs = 0
	If $iBlk < 0 Or $iBlk >= UBound($g_aPrevBlocks) Then Return
	If $g_sPrevVidPath = "" Or Not FileExists($g_sPrevVidPath) Or Not FileExists($g_sFfmpegExe) Then Return

	Local $iMidMs = Int(($g_aPrevBlocks[$iBlk][1] + $g_aPrevBlocks[$iBlk][2]) / 2)
	Local $iWinStart = $iMidMs - 10000
	If $iWinStart < 0 Then $iWinStart = 0
	Local $iWinDur = 20000

	Local $sTmpPcm = _Prev_GetTmpDir() & "\_preview_wf.pcm"
	FileDelete($sTmpPcm)
	Local $sStartSec = StringReplace(StringFormat("%.3f", $iWinStart / 1000.0), ",", ".")
	Local $sDurSec   = StringReplace(StringFormat("%.3f", $iWinDur / 1000.0), ",", ".")
	Local $sCmd = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -ss ' & $sStartSec & ' -t ' & $sDurSec & _
			' -i "' & $g_sPrevVidPath & '" -map 0:a:0 -vn -ac 1 -ar 2000 -f s16le "' & $sTmpPcm & '"'
	RunWait($sCmd, $g_sBinDir, @SW_HIDE)

	If FileExists($sTmpPcm) And FileGetSize($sTmpPcm) >= 200 Then
		Local $hF = FileOpen($sTmpPcm, 16)
		If $hF <> -1 Then
			$g_dPrevWfPcm = FileRead($hF)
			FileClose($hF)
			$g_iPrevWfStartMs = $iWinStart
			$g_iPrevWfDurMs   = Int((BinaryLen($g_dPrevWfPcm) / 4000.0) * 1000.0) ; 2000 Hz * 2 bytes = 4000 B/s
		EndIf
		FileDelete($sTmpPcm)
	EndIf
EndFunc

Func _Prev_TlRenderBase()
	If $g_hPrevGUI = 0 Or $idPrevPicTimeline = 0 Then Return
	Local $iW = _S(516), $iH = _S(68)
	Local $iTopH = _S(20)
	Local $iBotH = $iH - $iTopH
	Local $iWfMidY = $iTopH + Int($iBotH / 2)
	Local $iWfMaxAmp = Int($iBotH / 2) - _S(2)
	If $iWfMaxAmp < 10 Then $iWfMaxAmp = 10

	If $g_hPrevTlBaseBmp <> 0 Then _GDIPlus_BitmapDispose($g_hPrevTlBaseBmp)
	$g_hPrevTlBaseBmp = _GDIPlus_BitmapCreateFromScan0($iW, $iH)
	Local $hGfx = _GDIPlus_ImageGetGraphicsContext($g_hPrevTlBaseBmp)
	_GDIPlus_GraphicsSetSmoothingMode($hGfx, 2)

	; Фон верхней полосы (таймлайн) и нижней полосы (увеличенная вейвформа)
	Local $hBrTopBg  = _GDIPlus_BrushCreateSolid(0xFF2B241C)
	Local $hBrBotBg  = _GDIPlus_BrushCreateSolid(0xFF191613)
	Local $hBrNeigh  = _GDIPlus_BrushCreateSolid(0xFFB58E58)
	Local $hBrCur    = _GDIPlus_BrushCreateSolid(0xFF3E9E47)
	Local $hBrHandle = _GDIPlus_BrushCreateSolid(0xFFA8F0A8)
	Local $hPenSep   = _GDIPlus_PenCreate(0xFF5A4A38, 1)
	Local $hPenCurBd = _GDIPlus_PenCreate(0xFF7BE884, 1)
	Local $hPenWf    = _GDIPlus_PenCreate(0xFFD6A85C, 1)
	Local $hPenWfMid = _GDIPlus_PenCreate(0xFF3A3128, 1)

	_GDIPlus_GraphicsFillRect($hGfx, 0, 0, $iW, $iTopH, $hBrTopBg)
	_GDIPlus_GraphicsFillRect($hGfx, 0, $iTopH, $iW, $iBotH, $hBrBotBg)
	_GDIPlus_GraphicsDrawLine($hGfx, 0, $iTopH, $iW, $iTopH, $hPenSep)
	_GDIPlus_GraphicsDrawLine($hGfx, 0, $iWfMidY, $iW, $iWfMidY, $hPenWfMid)

	Local $iN = UBound($g_aPrevBlocks)
	If $g_iPrevCurBlk >= 0 And $g_iPrevCurBlk < $iN Then
		; Рисуем видимые соседние блоки (до 5 слева и 5 справа)
		Local $iMinB = ($g_iPrevCurBlk - 5 >= 0) ? ($g_iPrevCurBlk - 5) : 0
		Local $iMaxB = ($g_iPrevCurBlk + 5 < $iN) ? ($g_iPrevCurBlk + 5) : ($iN - 1)
		Local $iBlkPadY = _S(3)
		Local $iBlkH    = $iTopH - ($iBlkPadY * 2)
		Local $iHdlW    = _S(3)

		For $b = $iMinB To $iMaxB
			If $b = $g_iPrevCurBlk Then ContinueLoop
			Local $fX1 = _Prev_TlMsToX($g_aPrevBlocks[$b][1])
			Local $fX2 = _Prev_TlMsToX($g_aPrevBlocks[$b][2])
			If $fX2 < 0 Or $fX1 > $iW Then ContinueLoop
			If $fX1 < 0 Then $fX1 = 0
			If $fX2 > $iW Then $fX2 = $iW
			If ($fX2 - $fX1) < 2 Then $fX2 = $fX1 + 2
			_GDIPlus_GraphicsFillRect($hGfx, $fX1, $iBlkPadY, $fX2 - $fX1, $iBlkH, $hBrNeigh)
		Next

		; Рисуем текущий зелёный блок + светлые ручки по краям
		Local $fCX1 = _Prev_TlMsToX($g_aPrevBlocks[$g_iPrevCurBlk][1])
		Local $fCX2 = _Prev_TlMsToX($g_aPrevBlocks[$g_iPrevCurBlk][2])
		If $fCX2 >= 0 And $fCX1 <= $iW Then
			Local $fDrawX1 = ($fCX1 < 0) ? 0 : $fCX1
			Local $fDrawX2 = ($fCX2 > $iW) ? $iW : $fCX2
			Local $fDrawW  = $fDrawX2 - $fDrawX1
			If $fDrawW < 4 Then $fDrawW = 4
			_GDIPlus_GraphicsFillRect($hGfx, $fDrawX1, 1, $fDrawW, $iTopH - 2, $hBrCur)
			_GDIPlus_GraphicsDrawRect($hGfx, $fDrawX1, 1, $fDrawW, $iTopH - 3, $hPenCurBd)
			If $fCX1 >= 0 And $fCX1 <= $iW - 2 Then _GDIPlus_GraphicsFillRect($hGfx, $fCX1, $iBlkPadY, $iHdlW, $iBlkH, $hBrHandle)
			If $fCX2 >= 2 And $fCX2 <= $iW Then _GDIPlus_GraphicsFillRect($hGfx, $fCX2 - $iHdlW, $iBlkPadY, $iHdlW, $iBlkH, $hBrHandle)
		EndIf

		; Рисуем осциллограмму оригинала из кэша PCM (2000 Гц, s16le)
		Local $iPcmBytes = BinaryLen($g_dPrevWfPcm)
		If $iPcmBytes >= 4 Then
			Local $iTotalSamples = Int($iPcmBytes / 2)
			Local $tBytes = DllStructCreate("byte[" & $iPcmBytes & "]")
			DllStructSetData($tBytes, 1, $g_dPrevWfPcm)
			Local $tPcm = DllStructCreate("short[" & $iTotalSamples & "]", DllStructGetPtr($tBytes))

			Local $iViewSpan = $g_iPrevTlViewEndMs - $g_iPrevTlViewStartMs
			Local $fMsPerPx  = $iViewSpan / $iW

			For $px = 0 To $iW - 1 Step 2
				Local $fMs0 = $g_iPrevTlViewStartMs + ($px * $fMsPerPx)
				Local $fMs1 = $fMs0 + ($fMsPerPx * 2.0)
				Local $iS0 = Int(($fMs0 - $g_iPrevWfStartMs) * 2.0) ; 2 samples per ms
				Local $iS1 = Int(($fMs1 - $g_iPrevWfStartMs) * 2.0)
				If $iS1 < 1 Or $iS0 >= $iTotalSamples Then ContinueLoop
				If $iS0 < 1 Then $iS0 = 1
				If $iS1 > $iTotalSamples Then $iS1 = $iTotalSamples

				Local $iStep = Int(($iS1 - $iS0) / 12)
				If $iStep < 1 Then $iStep = 1
				Local $iPeak = 0
				For $s = $iS0 To $iS1 Step $iStep
					Local $iV = Abs(DllStructGetData($tPcm, 1, $s))
					If $iV > $iPeak Then $iPeak = $iV
				Next

				Local $iBarH = Int(($iPeak / 22000.0) * Number($iWfMaxAmp))
				If $iBarH = 0 And $iPeak > 250 Then $iBarH = 1
				If $iBarH > $iWfMaxAmp Then $iBarH = $iWfMaxAmp
				If $iBarH >= 1 Then
					_GDIPlus_GraphicsDrawLine($hGfx, $px, $iWfMidY - $iBarH, $px, $iWfMidY + $iBarH, $hPenWf)
				EndIf
			Next
		EndIf
	EndIf

	_GDIPlus_BrushDispose($hBrTopBg)
	_GDIPlus_BrushDispose($hBrBotBg)
	_GDIPlus_BrushDispose($hBrNeigh)
	_GDIPlus_BrushDispose($hBrCur)
	_GDIPlus_BrushDispose($hBrHandle)
	_GDIPlus_PenDispose($hPenSep)
	_GDIPlus_PenDispose($hPenCurBd)
	_GDIPlus_PenDispose($hPenWf)
	_GDIPlus_PenDispose($hPenWfMid)
	_GDIPlus_GraphicsDispose($hGfx)

	_Prev_TlBlitWithPlayhead(-1)
EndFunc

Func _Prev_TlBlitWithPlayhead($iPlayheadMs = -1)
	If $g_hPrevTlBaseBmp = 0 Or $idPrevPicTimeline = 0 Then Return
	Local $iW = _S(516), $iH = _S(68)
	Local $hBmp = _GDIPlus_BitmapCloneArea($g_hPrevTlBaseBmp, 0, 0, $iW, $iH, $GDIP_PXF32ARGB)
	If $hBmp = 0 Then Return

	If $iPlayheadMs >= 0 Then
		Local $fPX = _Prev_TlMsToX($iPlayheadMs)
		If $fPX >= 0 And $fPX <= $iW Then
			Local $hGfx = _GDIPlus_ImageGetGraphicsContext($hBmp)
			Local $hPenPh = _GDIPlus_PenCreate(0xFFFF453A, 2)
			_GDIPlus_GraphicsDrawLine($hGfx, $fPX, 0, $fPX, $iH, $hPenPh)
			_GDIPlus_PenDispose($hPenPh)
			_GDIPlus_GraphicsDispose($hGfx)
		EndIf
	EndIf

	Local $hHBitmap = _GDIPlus_BitmapCreateHBITMAPFromBitmap($hBmp)
	_GDIPlus_BitmapDispose($hBmp)
	If $hHBitmap = 0 Then Return

	Local $hOld = DllCall("user32.dll", "handle", "SendMessageW", _
			"hwnd", GUICtrlGetHandle($idPrevPicTimeline), _
			"uint", 0x0172, _
			"wparam", 0, _
			"lparam", $hHBitmap)
	If $g_hPrevTlDisplayHBmp <> 0 Then
		DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $g_hPrevTlDisplayHBmp)
	EndIf
	$g_hPrevTlDisplayHBmp = $hHBitmap
	If Not @error And $hOld[0] <> 0 And $hOld[0] <> $hHBitmap Then
		DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $hOld[0])
	EndIf
EndFunc

Func _Prev_TlClientToLocal($iClientX, $iClientY, ByRef $iLocalX, ByRef $iLocalY)
	$iLocalX = $iClientX - _S(12)
	$iLocalY = $iClientY - _S(330)
	Return ($iLocalX >= 0 And $iLocalX <= _S(516) And $iLocalY >= 0 And $iLocalY <= _S(68))
EndFunc

Func _Prev_WM_MOUSEWHEEL($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $lParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Or $g_iPrevCurBlk < 0 Then Return $GUI_RUNDEFMSG

	; Проверяем, находится ли курсор над полосой таймлайна
	Local $tPt = DllStructCreate("long x;long y")
	DllCall("user32.dll", "bool", "GetCursorPos", "struct*", $tPt)
	DllCall("user32.dll", "bool", "ScreenToClient", "hwnd", $g_hPrevGUI, "struct*", $tPt)
	Local $iLX = 0, $iLY = 0
	If Not _Prev_TlClientToLocal(DllStructGetData($tPt, "x"), DllStructGetData($tPt, "y"), $iLX, $iLY) Then
		Return $GUI_RUNDEFMSG
	EndIf

	Local $iDelta = BitShift($wParam, 16)
	If $iDelta >= 32768 Then $iDelta -= 65536
	If $iDelta = 0 Then Return 0

	Local $iSpan = $g_iPrevTlViewEndMs - $g_iPrevTlViewStartMs
	Local $iNewSpan = ($iDelta > 0) ? Int($iSpan * 0.80) : Int($iSpan * 1.25)
	If $iNewSpan < 800 Then $iNewSpan = 800
	If $iNewSpan > 20000 Then $iNewSpan = 20000

	; Центрируем зум вокруг середины текущего блока
	Local $iMid = Int(($g_aPrevBlocks[$g_iPrevCurBlk][1] + $g_aPrevBlocks[$g_iPrevCurBlk][2]) / 2)
	Local $iNewS = $iMid - Int($iNewSpan / 2)
	If $iNewS < 0 Then $iNewS = 0
	$g_iPrevTlViewStartMs = $iNewS
	$g_iPrevTlViewEndMs   = $iNewS + $iNewSpan
	$g_bPrevTlNeedRedraw  = True
	Return 0
EndFunc

Func _Prev_WM_MBUTTONDOWN($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Or $g_iPrevCurBlk < 0 Then Return $GUI_RUNDEFMSG
	Local $iCX = BitAND($lParam, 0xFFFF)
	Local $iCY = BitShift($lParam, 16)
	Local $iLX = 0, $iLY = 0
	If _Prev_TlClientToLocal($iCX, $iCY, $iLX, $iLY) Then
		_Prev_TlResetViewForBlock($g_iPrevCurBlk)
		$g_bPrevTlNeedRedraw = True
		Return 0
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc

Func _Prev_TlFindNeighborAtX($iLX)
	Local $iN = UBound($g_aPrevBlocks)
	If $g_iPrevCurBlk < 0 Or $g_iPrevCurBlk >= $iN Then Return -1
	Local $iW = _S(516)
	Local $iMinB = ($g_iPrevCurBlk - 5 >= 0) ? ($g_iPrevCurBlk - 5) : 0
	Local $iMaxB = ($g_iPrevCurBlk + 5 < $iN) ? ($g_iPrevCurBlk + 5) : ($iN - 1)
	For $b = $iMinB To $iMaxB
		If $b = $g_iPrevCurBlk Then ContinueLoop
		Local $fBX1 = _Prev_TlMsToX($g_aPrevBlocks[$b][1])
		Local $fBX2 = _Prev_TlMsToX($g_aPrevBlocks[$b][2])
		If $fBX2 < 0 Or $fBX1 > $iW Then ContinueLoop
		If $fBX1 < 0 Then $fBX1 = 0
		If $fBX2 > $iW Then $fBX2 = $iW
		If ($fBX2 - $fBX1) < _S(4) Then $fBX2 = $fBX1 + _S(4)
		If $iLX >= $fBX1 And $iLX <= $fBX2 Then Return $b
	Next
	Return -1
EndFunc

Func _Prev_WM_LBUTTONDOWN($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Or $g_iPrevCurBlk < 0 Then Return $GUI_RUNDEFMSG
	Local $iCX = BitAND($lParam, 0xFFFF)
	Local $iCY = BitShift($lParam, 16)
	Local $iLX = 0, $iLY = 0
	If Not _Prev_TlClientToLocal($iCX, $iCY, $iLX, $iLY) Then Return $GUI_RUNDEFMSG

	Local $fX1 = _Prev_TlMsToX($g_aPrevBlocks[$g_iPrevCurBlk][1])
	Local $fX2 = _Prev_TlMsToX($g_aPrevBlocks[$g_iPrevCurBlk][2])

	Local $iMode = 0
	If Not $g_bPrevBusy Then
		If Abs($iLX - $fX1) <= _S(7) Then
			$iMode = 1 ; левый край
		ElseIf Abs($iLX - $fX2) <= _S(7) Then
			$iMode = 2 ; правый край
		ElseIf $iLX > $fX1 And $iLX < $fX2 Then
			$iMode = 3 ; центр (перемещение)
		EndIf
	EndIf

	If $iMode > 0 Then
		$g_iPrevTlDragMode    = $iMode
		$g_iPrevTlDragStartX  = $iLX
		$g_iPrevTlDragOrigS   = $g_aPrevBlocks[$g_iPrevCurBlk][1]
		$g_iPrevTlDragOrigE   = $g_aPrevBlocks[$g_iPrevCurBlk][2]
		$g_hPrevDragLvTimer   = TimerInit()
		DllCall("user32.dll", "hwnd", "SetCapture", "hwnd", $g_hPrevGUI)
		Return 0
	EndIf

	; Клик по соседнему блоку на таймлайне -> выделяем его (становится зелёным и центрируется)
	Local $iHitBlk = _Prev_TlFindNeighborAtX($iLX)
	If $iHitBlk >= 0 Then
		For $r = 0 To UBound($g_aPrevRowMap) - 1
			If $g_aPrevRowMap[$r] = $iHitBlk Then
				$g_iPrevPendingSelRow = $r
				Return 0
			EndIf
		Next
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc

Func _Prev_WM_RBUTTONDOWN($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Or $g_iPrevCurBlk < 0 Then Return $GUI_RUNDEFMSG
	Local $iCX = BitAND($lParam, 0xFFFF)
	Local $iCY = BitShift($lParam, 16)
	Local $iLX = 0, $iLY = 0
	If _Prev_TlClientToLocal($iCX, $iCY, $iLX, $iLY) Then
		$g_iPrevTlDragMode    = 4 ; панорамирование вида ПКМ
		$g_iPrevTlDragStartX  = $iLX
		$g_iPrevTlDragOrigVS  = $g_iPrevTlViewStartMs
		$g_iPrevTlDragOrigVE  = $g_iPrevTlViewEndMs
		DllCall("user32.dll", "hwnd", "SetCapture", "hwnd", $g_hPrevGUI)
		Return 0
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc

Func _Prev_WM_MOUSEMOVE($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Or $g_iPrevCurBlk < 0 Then Return $GUI_RUNDEFMSG
	If $g_iPrevTlDragMode = 0 Then Return $GUI_RUNDEFMSG

	Local $iCX = BitAND($lParam, 0xFFFF)
	If $iCX >= 32768 Then $iCX -= 65536
	Local $iLX = $iCX - _S(12)
	Local $iDx = $iLX - $g_iPrevTlDragStartX
	Local $iSpan = $g_iPrevTlViewEndMs - $g_iPrevTlViewStartMs
	Local $iDms = Int(Round(($iDx / Number(_S(516))) * $iSpan))

	If $g_iPrevTlDragMode = 4 Then
		; Сдвиг вида внутри вырезанного буфера вейвформы
		Local $iNewVS = $g_iPrevTlDragOrigVS - $iDms
		Local $iNewVE = $g_iPrevTlDragOrigVE - $iDms
		Local $iMinBound = ($g_iPrevWfDurMs > 0) ? $g_iPrevWfStartMs : 0
		Local $iMaxBound = ($g_iPrevWfDurMs > 0) ? ($g_iPrevWfStartMs + $g_iPrevWfDurMs) : ($g_aPrevBlocks[$g_iPrevCurBlk][2] + 10000)
		If $iNewVS < $iMinBound Then
			$iNewVS = $iMinBound
			$iNewVE = $iNewVS + $iSpan
		EndIf
		If $iNewVE > $iMaxBound Then
			$iNewVE = $iMaxBound
			$iNewVS = $iNewVE - $iSpan
			If $iNewVS < 0 Then $iNewVS = 0
		EndIf
		$g_iPrevTlViewStartMs = $iNewVS
		$g_iPrevTlViewEndMs   = $iNewVE
		$g_bPrevTlNeedRedraw  = True
		Return 0
	EndIf

	Local $iPrevEnd = 0, $iNextStart = 999999999
	_Prev_TlGetNeighborBounds($g_iPrevCurBlk, $iPrevEnd, $iNextStart)
	Local $iMinStart = ($g_iPrevCurBlk > 0) ? ($iPrevEnd + $g_iSrtTimingGapMs) : 0
	Local $iMaxEnd   = ($g_iPrevCurBlk < UBound($g_aPrevBlocks) - 1) ? ($iNextStart - $g_iSrtTimingGapMs) : 999999999

	Local $iNewS = $g_iPrevTlDragOrigS
	Local $iNewE = $g_iPrevTlDragOrigE

	If $g_iPrevTlDragMode = 1 Then
		$iNewS = $g_iPrevTlDragOrigS + $iDms
		If $iNewS < $iMinStart Then $iNewS = $iMinStart
		If $iNewS > ($iNewE - 250) Then $iNewS = $iNewE - 250
	ElseIf $g_iPrevTlDragMode = 2 Then
		$iNewE = $g_iPrevTlDragOrigE + $iDms
		If $iNewE > $iMaxEnd Then $iNewE = $iMaxEnd
		If $iNewE < ($iNewS + 250) Then $iNewE = $iNewS + 250
	ElseIf $g_iPrevTlDragMode = 3 Then
		Local $iDur = $g_iPrevTlDragOrigE - $g_iPrevTlDragOrigS
		$iNewS = $g_iPrevTlDragOrigS + $iDms
		If $iNewS < $iMinStart Then $iNewS = $iMinStart
		If ($iNewS + $iDur) > $iMaxEnd Then $iNewS = $iMaxEnd - $iDur
		If $iNewS < $iMinStart Then $iNewS = $iMinStart
		$iNewE = $iNewS + $iDur
	EndIf

	$g_aPrevBlocks[$g_iPrevCurBlk][1] = $iNewS
	$g_aPrevBlocks[$g_iPrevCurBlk][2] = $iNewE
	$g_aPrevBlocks[$g_iPrevCurBlk][3] = _SrtMsToTime($iNewS) & " --> " & _SrtMsToTime($iNewE)
	$g_bPrevTlNeedRedraw = True
	Return 0
EndFunc

Func _Prev_WM_LBUTTONUP($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam, $lParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Then Return $GUI_RUNDEFMSG
	If $g_iPrevTlDragMode >= 1 And $g_iPrevTlDragMode <= 3 Then
		$g_iPrevTlDragMode = 0
		DllCall("user32.dll", "bool", "ReleaseCapture")

		; Автоцентрирование: если центр зелёного блока ушёл >= 25% от центра полосы - центрируем
		Local $iBlkMid = Int(($g_aPrevBlocks[$g_iPrevCurBlk][1] + $g_aPrevBlocks[$g_iPrevCurBlk][2]) / 2)
		Local $iSpan   = $g_iPrevTlViewEndMs - $g_iPrevTlViewStartMs
		Local $iViewMid = $g_iPrevTlViewStartMs + Int($iSpan / 2)
		If $iSpan > 0 And Abs($iBlkMid - $iViewMid) >= ($iSpan * 0.25) Then
			Local $iNS = $iBlkMid - Int($iSpan / 2)
			If $iNS < 0 Then $iNS = 0
			$g_iPrevTlViewStartMs = $iNS
			$g_iPrevTlViewEndMs   = $iNS + $iSpan
		EndIf

		; Сохраняем обновлённый тайминг в .srt и обновляем штамп файла
		If $g_sPrevSrtPath <> "" And FileExists($g_sPrevSrtPath) Then
			_SrtWriteBlocksToSrt($g_sPrevSrtPath, $g_aPrevBlocks)
			_Prev_RecordSrtStamp()
		EndIf

		_Prev_RefreshCurrentRow()
		$g_bPrevTlNeedRedraw = True

		; Обновляем кадр mpv на новое начало блока
		Local $iSeekMs = $g_aPrevBlocks[$g_iPrevCurBlk][1] + 250
		If $iSeekMs > $g_aPrevBlocks[$g_iPrevCurBlk][2] Then $iSeekMs = $g_aPrevBlocks[$g_iPrevCurBlk][1]
		_Prev_SeekFrameMs($iSeekMs)
		Return 0
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc


Func _Prev_WM_SETCURSOR($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Or $g_iPrevCurBlk < 0 Then Return $GUI_RUNDEFMSG
	Local $iHitTest = BitAND($lParam, 0xFFFF)
	If $iHitTest <> 1 Then Return $GUI_RUNDEFMSG ; HTCLIENT = 1

	Local $iCurId = 0
	If $g_iPrevTlDragMode = 1 Or $g_iPrevTlDragMode = 2 Then
		$iCurId = 32644 ; IDC_SIZEWE (<->)
	ElseIf $g_iPrevTlDragMode = 3 Or $g_iPrevTlDragMode = 4 Then
		$iCurId = 32646 ; IDC_SIZEALL (move)
	Else
		Local $tPt = DllStructCreate("long x;long y")
		DllCall("user32.dll", "bool", "GetCursorPos", "struct*", $tPt)
		DllCall("user32.dll", "bool", "ScreenToClient", "hwnd", $g_hPrevGUI, "struct*", $tPt)
		Local $iLX = 0, $iLY = 0
		If _Prev_TlClientToLocal(DllStructGetData($tPt, "x"), DllStructGetData($tPt, "y"), $iLX, $iLY) Then
			Local $fX1 = _Prev_TlMsToX($g_aPrevBlocks[$g_iPrevCurBlk][1])
			Local $fX2 = _Prev_TlMsToX($g_aPrevBlocks[$g_iPrevCurBlk][2])
			If Not $g_bPrevBusy And (Abs($iLX - $fX1) <= _S(7) Or Abs($iLX - $fX2) <= _S(7)) Then
				$iCurId = 32644 ; IDC_SIZEWE
			ElseIf Not $g_bPrevBusy And ($iLX > $fX1 And $iLX < $fX2) Then
				$iCurId = 32646 ; IDC_SIZEALL
			ElseIf _Prev_TlFindNeighborAtX($iLX) >= 0 Then
				$iCurId = 32649 ; IDC_HAND (выбор соседнего блока)
			EndIf
		EndIf
	EndIf

	If $iCurId <> 0 Then
		Local $aCur = DllCall("user32.dll", "handle", "LoadCursorW", "handle", 0, "ptr", $iCurId)
		If Not @error And $aCur[0] <> 0 Then
			DllCall("user32.dll", "handle", "SetCursor", "handle", $aCur[0])
			Return 1
		EndIf
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc

Func _Prev_WM_RBUTTONUP($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam, $lParam
	If $g_hPrevGUI = 0 Or $hWnd <> $g_hPrevGUI Then Return $GUI_RUNDEFMSG
	If $g_iPrevTlDragMode = 4 Then
		$g_iPrevTlDragMode = 0
		DllCall("user32.dll", "bool", "ReleaseCapture")
		Return 0
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc

; =========================================================
; ДВИЖОК ВИДЕО: BIN\MPV.EXE (JSON IPC) + ФОЛЛБЭК FFMPEG
; =========================================================

Func _Prev_FindMpvExe()
	If FileExists($g_sBinDir & "\mpv.exe") Then Return $g_sBinDir & "\mpv.exe"
	If FileExists($g_sBinDir & "\mpv\mpv.exe") Then Return $g_sBinDir & "\mpv\mpv.exe"
	Return ""
EndFunc

Func _Prev_InitVideoEngine()
	_Prev_ShutdownMpv()
	Local $sMpvExe = _Prev_FindMpvExe()
	If $sMpvExe = "" Then
		$g_bPrevUseMpv = False
		GUICtrlSetState($idPrevVidHost, $GUI_HIDE)
		GUICtrlSetState($idPrevPicFallback, $GUI_SHOW)
		_Log("[Превью] Bin\mpv.exe не найден - включён режим стоп-кадра (ffmpeg). Положите mpv.exe в Bin\ для живого видео.")
		Return
	EndIf

	$g_bPrevUseMpv = True
	GUICtrlSetState($idPrevPicFallback, $GUI_HIDE)
	GUICtrlSetState($idPrevVidHost, $GUI_SHOW)

	$g_sPrevMpvPipe = "\\.\pipe\ac_mpv_" & @AutoItPID
	Local $iWid = Number(GUICtrlGetHandle($idPrevVidHost))
	Local $sCmd = '"' & $sMpvExe & '" --wid=' & $iWid & _
			' --no-border --no-osc --osd-level=0 --no-input-default-bindings' & _
			' --idle=yes --force-window=yes --keep-open=yes --pause --hwdec=no --no-sub' & _
			' --input-ipc-server=' & $g_sPrevMpvPipe

	$g_iPrevMpvPid = Run($sCmd, $g_sBinDir, @SW_HIDE)
	If $g_iPrevMpvPid = 0 Then
		$g_bPrevUseMpv = False
		GUICtrlSetState($idPrevVidHost, $GUI_HIDE)
		GUICtrlSetState($idPrevPicFallback, $GUI_SHOW)
		_Log("[Превью] Не удалось запустить " & $sMpvExe & " - переключение на стоп-кадр ffmpeg.")
		Return
	EndIf

	Local $hT = TimerInit()
	Local $bReady = False
	While TimerDiff($hT) < 3500 And ProcessExists($g_iPrevMpvPid)
		Local $aWait = DllCall("kernel32.dll", "bool", "WaitNamedPipeW", "wstr", $g_sPrevMpvPipe, "dword", 50)
		If Not @error And $aWait[0] Then
			$bReady = True
			ExitLoop
		EndIf
		Sleep(25)
	WEnd

	If $bReady Then
		_Log("[Превью] mpv запущен (--hwdec=no, PID=" & $g_iPrevMpvPid & ").")
	Else
		_Log("[Превью] Внимание: пайп mpv не откликнулся за 3.5с (PID=" & $g_iPrevMpvPid & ").")
	EndIf
EndFunc

Func _Prev_MpvSend($sJsonLine)
	If Not $g_bPrevUseMpv Or $g_iPrevMpvPid = 0 Or Not ProcessExists($g_iPrevMpvPid) Then Return False
	If $g_sPrevMpvPipe = "" Then Return False

	Local $aFile = DllCall("kernel32.dll", "handle", "CreateFileW", _
			"wstr", $g_sPrevMpvPipe, _
			"dword", 0x40000000, _
			"dword", 0, _
			"ptr", 0, _
			"dword", 3, _
			"dword", 0, _
			"handle", 0)
	If @error Or $aFile[0] = Ptr(-1) Or $aFile[0] = 0 Then Return False
	Local $hPipe = $aFile[0]

	Local $dBytes = StringToBinary($sJsonLine & @LF, 4)
	Local $iLen = BinaryLen($dBytes)
	Local $tBuf = DllStructCreate("byte[" & $iLen & "]")
	DllStructSetData($tBuf, 1, $dBytes)

	Local $aWr = DllCall("kernel32.dll", "bool", "WriteFile", _
			"handle", $hPipe, _
			"struct*", $tBuf, _
			"dword", $iLen, _
			"dword*", 0, _
			"ptr", 0)
	DllCall("kernel32.dll", "bool", "CloseHandle", "handle", $hPipe)
	If @error Then Return False
	Return ($aWr[0] <> 0)
EndFunc

Func _Prev_ShutdownMpv()
	If $g_iPrevMpvPid > 0 Then
		_Prev_MpvSend('{"command":["quit"]}')
		Local $hT = TimerInit()
		While ProcessExists($g_iPrevMpvPid) And TimerDiff($hT) < 500
			Sleep(20)
		WEnd
		If ProcessExists($g_iPrevMpvPid) Then
			ProcessClose($g_iPrevMpvPid)
		EndIf
		$g_iPrevMpvPid = 0
	EndIf
	$g_sPrevLoadedVideo = ""
EndFunc

Func _Prev_EnsureVideoLoaded($sVidPath)
	If $sVidPath = "" Or Not FileExists($sVidPath) Then Return False
	If $sVidPath = $g_sPrevLoadedVideo Then Return True

	Local $iCh = 2, $iAudCnt = 1
	_SrtProbeAudioInfo($sVidPath, $iCh, $iAudCnt)
	$g_iPrevVidCh = $iCh
	$g_sPrevLoadedVideo = $sVidPath

	If $g_bPrevUseMpv Then
		If $g_iPrevMpvPid = 0 Or Not ProcessExists($g_iPrevMpvPid) Then _Prev_InitVideoEngine()
		If $g_bPrevUseMpv Then
			_Prev_MpvSend('{"command":["set_property","pause",true]}')
			_Prev_MpvSend('{"command":["set_property","mute",true]}')
			_Prev_MpvSend('{"command":["loadfile","' & _JsonEscape($sVidPath) & '","replace"]}')
			Sleep(120)
		EndIf
	EndIf
	Return True
EndFunc

Func _Prev_SeekFrameMs($iMs)
	If $g_sPrevVidPath = "" Or Not FileExists($g_sPrevVidPath) Then Return
	_Prev_EnsureVideoLoaded($g_sPrevVidPath)

	Local $sSec = StringReplace(StringFormat("%.3f", $iMs / 1000.0), ",", ".")
	If $g_bPrevUseMpv Then
		_Prev_MpvSend('{"command":["set_property","pause",true]}')
		_Prev_MpvSend('{"command":["set_property","mute",true]}')
		_Prev_MpvSend('{"command":["seek",' & $sSec & ',"absolute+exact"]}')
	Else
		_Prev_RenderFallbackFrame($sSec)
	EndIf
EndFunc

Func _Prev_RenderFallbackFrame($sSec)
	If Not FileExists($g_sFfmpegExe) Or $g_sPrevVidPath = "" Or Not FileExists($g_sPrevVidPath) Then Return
	Local $sTmpJpg = _Prev_GetTmpDir() & "\_preview_frame.jpg"
	FileDelete($sTmpJpg)
	Local $sCmd = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -ss ' & $sSec & ' -i "' & $g_sPrevVidPath & '"' & _
			' -frames:v 1 -vf "scale=' & _S(516) & ':' & _S(260) & ':force_original_aspect_ratio=decrease,pad=' & _S(516) & ':' & _S(260) & ':(ow-iw)/2:(oh-ih)/2:black" -q:v 3 "' & $sTmpJpg & '"'
	RunWait($sCmd, $g_sBinDir, @SW_HIDE)
	If Not FileExists($sTmpJpg) Then Return

	Local $hImg = _GDIPlus_BitmapCreateFromFile($sTmpJpg)
	If $hImg <> 0 Then
		Local $hBmp = _GDIPlus_BitmapCreateHBITMAPFromBitmap($hImg)
		_GDIPlus_BitmapDispose($hImg)
		If $hBmp <> 0 Then
			Local $hOld = DllCall("user32.dll", "handle", "SendMessageW", _
					"hwnd", GUICtrlGetHandle($idPrevPicFallback), _
					"uint", 0x0172, _
					"wparam", 0, _
					"lparam", $hBmp)
			If $g_hPrevFallbackBmp <> 0 Then
				DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $g_hPrevFallbackBmp)
			EndIf
			$g_hPrevFallbackBmp = $hBmp
			If Not @error And $hOld[0] <> 0 And $hOld[0] <> $hBmp Then
				DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $hOld[0])
			EndIf
		EndIf
	EndIf
EndFunc

; =========================================================
; ЗАГРУЗКА ДАННЫХ ПРОЕКТА И ЗАПОЛНЕНИЕ СПИСКА
; =========================================================

Func _Prev_ReloadProject()
	If $g_hPrevGUI = 0 Then Return
	_Prev_StopPlayback()

	Local $sOldProjDir = $g_sPrevProjDir
	Local $iKeepBlk = $g_iPrevCurBlk
	$g_sPrevSrtPath = StringStripWS(GUICtrlRead($idInSrt), 3)
	$g_sPrevVidPath = StringStripWS(GUICtrlRead($idInVideo), 3)
	$g_sPrevProjDir = _SrtGetProjDir($g_sPrevSrtPath, $g_sPrevVidPath)
	$g_sPrevWavDir  = ($g_sPrevProjDir <> "") ? ($g_sPrevProjDir & "\wav") : ""

	If $sOldProjDir <> "" And $g_sPrevProjDir <> $sOldProjDir Then
		$g_sPrevErrText = "Синхронизация: ошибок нет"
		$g_sPrevErrReportPath = ""
		$iKeepBlk = -1
	EndIf

	_LoadSrtMixSettingsFromIni()
	_Prev_UpdateIniInfoLabel()

	If $g_sPrevSrtPath <> "" And FileExists($g_sPrevSrtPath) Then
		$g_aPrevBlocks = _SrtParseFile($g_sPrevSrtPath)
	Else
		ReDim $g_aPrevBlocks[0][6]
	EndIf
	_Prev_RecordSrtStamp()
	$g_hPrevSrtWatchTimer = TimerInit()

	_Prev_LoadOmniMeta()

	If $g_sPrevVidPath <> "" And FileExists($g_sPrevVidPath) Then
		_Prev_EnsureVideoLoaded($g_sPrevVidPath)
	EndIf

	_Prev_PopulateListView($iKeepBlk)
	_Prev_ApplyErrBarUI()
EndFunc

Func _Prev_LoadOmniMeta()
	Local $iN = UBound($g_aPrevBlocks)
	ReDim $g_aPrevMeta[$iN][4]
	For $i = 0 To $iN - 1
		$g_aPrevMeta[$i][0] = "M"
		$g_aPrevMeta[$i][1] = "neutral"
		$g_aPrevMeta[$i][2] = "M"
		$g_aPrevMeta[$i][3] = "neutral"
	Next
	If $iN = 0 Or $g_sPrevProjDir = "" Then Return

	Local $sCacheFile = $g_sPrevProjDir & "\omni_cache.tsv"
	If Not FileExists($sCacheFile) Then Return

	Local $oCache = ObjCreate("Scripting.Dictionary")
	If Not IsObj($oCache) Then Return

	Local $sRaw = _ReadTextAutoEncoding($sCacheFile)
	$sRaw = StringReplace(StringReplace($sRaw, @CRLF, @LF), @CR, @LF)
	Local $aL = StringSplit($sRaw, @LF, 2)
	For $c = 0 To UBound($aL) - 1
		Local $sLine = StringStripWS($aL[$c], 3)
		If $sLine = "" Then ContinueLoop
		Local $aP = StringSplit($sLine, @TAB, 2)
		If UBound($aP) >= 5 Then $oCache.Item($aP[0]) = $sLine
	Next

	For $i = 0 To $iN - 1
		Local $sKey = $g_aPrevBlocks[$i][1] & "_" & $g_aPrevBlocks[$i][2]
		If $oCache.Exists($sKey) Then
			Local $aP = StringSplit($oCache.Item($sKey), @TAB, 2)
			$g_aPrevMeta[$i][0] = $aP[1]
			$g_aPrevMeta[$i][1] = $aP[2]
			$g_aPrevMeta[$i][2] = $aP[3]
			$g_aPrevMeta[$i][3] = $aP[4]
		EndIf
	Next
EndFunc

Func _Prev_GetBlkWavPath($iBlkIdx)
	If $g_sPrevWavDir = "" Or $iBlkIdx < 0 Then Return ""
	Return $g_sPrevWavDir & "\" & StringFormat("srt_%04d.wav", $iBlkIdx + 1)
EndFunc

Func _Prev_CalcBlockTiming($iBlkIdx, ByRef $iWavMsOut, ByRef $iAvailMsOut, ByRef $fTempoOut, ByRef $iOverMsOut)
	$iWavMsOut = 0
	$iAvailMsOut = 0
	$fTempoOut = 1.0
	$iOverMsOut = 0

	Local $iN = UBound($g_aPrevBlocks)
	If $iBlkIdx < 0 Or $iBlkIdx >= $iN Then Return

	Local $iStartMs = $g_aPrevBlocks[$iBlkIdx][1]
	Local $iEndMs   = $g_aPrevBlocks[$iBlkIdx][2]
	Local $iSlotMs  = $iEndMs - $iStartMs
	If $iSlotMs < 250 Then $iSlotMs = 250

	Local $iNextStartMs = $iEndMs + 5000
	For $j = $iBlkIdx + 1 To $iN - 1
		If StringStripWS($g_aPrevBlocks[$j][5], 3) <> "" Then
			$iNextStartMs = $g_aPrevBlocks[$j][1]
			ExitLoop
		EndIf
	Next
	$iAvailMsOut = $iNextStartMs - $iStartMs - 40
	If $iAvailMsOut < 250 Then $iAvailMsOut = 250

	Local $sWav = _Prev_GetBlkWavPath($iBlkIdx)
	If $sWav <> "" And FileExists($sWav) Then
		$iWavMsOut = _SrtGetWavDurationMsFast($sWav)
	EndIf
	If $iWavMsOut <= 0 Then Return

	If $iWavMsOut <= $iSlotMs Then
		$fTempoOut = 1.0
	ElseIf $iWavMsOut <= $iAvailMsOut Then
		If $iWavMsOut > ($iSlotMs * 1.15) Then
			$fTempoOut = $iWavMsOut / ($iSlotMs * 1.10)
			If $fTempoOut > 1.15 Then $fTempoOut = 1.15
		EndIf
	Else
		Local $fReq = ($iAvailMsOut > 200) ? ($iWavMsOut / $iAvailMsOut) : 9.9
		If $fReq <= $g_fSrtMaxAtempo Then
			$fTempoOut = $fReq
		Else
			$fTempoOut = $g_fSrtMaxAtempo
			Local $iAdjMs = Int(Round($iWavMsOut / $fTempoOut))
			$iOverMsOut = ($iStartMs + $iAdjMs) - $iNextStartMs
		EndIf
	EndIf
EndFunc

Func _Prev_FormatRowStatus($iBlkIdx, ByRef $bIsProblemOut, ByRef $bHasWavOut)
	$bIsProblemOut = False
	$bHasWavOut = False
	Local $sTxt = StringStripWS($g_aPrevBlocks[$iBlkIdx][5], 3)
	If $sTxt = "" Then Return "пусто"

	Local $iWavMs = 0, $iAvailMs = 0, $fTempo = 1.0, $iOverMs = 0
	_Prev_CalcBlockTiming($iBlkIdx, $iWavMs, $iAvailMs, $fTempo, $iOverMs)
	If $iWavMs <= 0 Then Return "нет WAV"

	$bHasWavOut = True
	If $iOverMs > 0 Then
		$bIsProblemOut = True
		Return "+" & $iOverMs & "мс!"
	ElseIf $fTempo > 1.18 Then
		$bIsProblemOut = True
		Return "x" & StringFormat("%.2f", $fTempo)
	ElseIf $fTempo > 1.03 Then
		Return "x" & StringFormat("%.2f", $fTempo)
	Else
		Return "OK " & StringFormat("%.1fс", $iWavMs / 1000.0)
	EndIf
EndFunc

Func _Prev_MsToShortTime($iMs)
	If $iMs < 0 Then $iMs = 0
	Local $iH = Int($iMs / 3600000)
	Local $iM = Int(Mod($iMs, 3600000) / 60000)
	Local $iS = Int(Mod($iMs, 60000) / 1000)
	Return StringFormat("%02d:%02d:%02d", $iH, $iM, $iS)
EndFunc

Func _Prev_PopulateListView($iRestoreBlkIdx = -1)
	If $g_hPrevGUI = 0 Then Return

	_GUICtrlListView_BeginUpdate($idPrevLV)
	_GUICtrlListView_DeleteAllItems($idPrevLV)

	Local $iN = UBound($g_aPrevBlocks)
	ReDim $g_aPrevRowMap[$iN]
	Local $iShown = 0
	Local $iSelectRow = -1

	For $i = 0 To $iN - 1
		Local $sTxt = StringStripWS($g_aPrevBlocks[$i][5], 3)
		Local $bProb = False, $bHasWav = False
		Local $sStatus = _Prev_FormatRowStatus($i, $bProb, $bHasWav)

		Local $sOneLine = StringReplace($sTxt, @LF, " / ")
		Local $sGen = ($i < UBound($g_aPrevMeta)) ? $g_aPrevMeta[$i][0] : "M"

		Local $iRow = _GUICtrlListView_AddItem($idPrevLV, $g_aPrevBlocks[$i][0])
		_GUICtrlListView_AddSubItem($idPrevLV, $iRow, _Prev_MsToShortTime($g_aPrevBlocks[$i][1]), 1)
		_GUICtrlListView_AddSubItem($idPrevLV, $iRow, $sGen, 2)
		_GUICtrlListView_AddSubItem($idPrevLV, $iRow, $sStatus, 3)
		_GUICtrlListView_AddSubItem($idPrevLV, $iRow, $sOneLine, 4)

		$g_aPrevRowMap[$iShown] = $i
		If $i = $iRestoreBlkIdx Then $iSelectRow = $iShown
		$iShown += 1
	Next
	ReDim $g_aPrevRowMap[$iShown]

	_GUICtrlListView_EndUpdate($idPrevLV)

	If $iShown > 0 Then
		If $iSelectRow < 0 Then $iSelectRow = 0
		_GUICtrlListView_SetItemSelected($idPrevLV, $iSelectRow, True, True)
		_GUICtrlListView_EnsureVisible($idPrevLV, $iSelectRow)
		_Prev_OnSelectRow($iSelectRow)
	Else
		$g_iPrevCurBlk = -1
		GUICtrlSetData($idPrevEdText, "")
		GUICtrlSetData($idPrevCmbEmo, "Нейтрально")
		GUICtrlSetData($idPrevLblInfo, "Нет блоков в .srt")
		_Prev_TlRenderBase()
	EndIf
EndFunc

Func _Prev_RefreshRowAt($iRow)
	If $iRow < 0 Or $iRow >= UBound($g_aPrevRowMap) Then Return
	Local $iBlk = $g_aPrevRowMap[$iRow]
	Local $bProb = False, $bHasWav = False
	Local $sStatus = _Prev_FormatRowStatus($iBlk, $bProb, $bHasWav)
	Local $sGen = ($iBlk < UBound($g_aPrevMeta)) ? $g_aPrevMeta[$iBlk][0] : "M"
	Local $sOneLine = StringReplace(StringStripWS($g_aPrevBlocks[$iBlk][5], 3), @LF, " / ")

	_GUICtrlListView_SetItemText($idPrevLV, $iRow, _Prev_MsToShortTime($g_aPrevBlocks[$iBlk][1]), 1)
	_GUICtrlListView_SetItemText($idPrevLV, $iRow, $sGen, 2)
	_GUICtrlListView_SetItemText($idPrevLV, $iRow, $sStatus, 3)
	_GUICtrlListView_SetItemText($idPrevLV, $iRow, $sOneLine, 4)
	_Prev_UpdateInfoLabel($iBlk)
	GUICtrlSetData($idPrevBtnGender, "Сменить пол (" & $sGen & ")")
EndFunc

Func _Prev_RefreshCurrentRow()
	Local $iRow = _GUICtrlListView_GetNextItem($idPrevLV)
	If $iRow < 0 Then Return
	_Prev_RefreshRowAt($iRow)
EndFunc

Func _Prev_UpdateInfoLabel($iBlk)
	If $iBlk < 0 Or $iBlk >= UBound($g_aPrevBlocks) Then
		GUICtrlSetData($idPrevLblInfo, "Выберите блок")
		Return
	EndIf
	Local $iWavMs = 0, $iAvailMs = 0, $fTempo = 1.0, $iOverMs = 0
	_Prev_CalcBlockTiming($iBlk, $iWavMs, $iAvailMs, $fTempo, $iOverMs)
	Local $fSlotSec = ($g_aPrevBlocks[$iBlk][2] - $g_aPrevBlocks[$iBlk][1]) / 1000.0
	Local $sInfo = ($iWavMs > 0) _
			? ("#" & $g_aPrevBlocks[$iBlk][0] & " · WAV " & StringFormat("%.2fс / %.2fс", $iWavMs / 1000.0, $iAvailMs / 1000.0)) _
			: ("#" & $g_aPrevBlocks[$iBlk][0] & " · слот " & StringFormat("%.2fс (окно %.2fс)", $fSlotSec, $iAvailMs / 1000.0))
	GUICtrlSetData($idPrevLblInfo, $sInfo)
EndFunc

Func _Prev_OnSelectRow($iRow)
	If $iRow < 0 Or $iRow >= UBound($g_aPrevRowMap) Then Return
	Local $iBlk = $g_aPrevRowMap[$iRow]
	$g_iPrevCurBlk = $iBlk

	_Prev_StopPlayback()

	Local $sTxt = StringReplace($g_aPrevBlocks[$iBlk][5], @LF, @CRLF)
	GUICtrlSetData($idPrevEdText, $sTxt)

	Local $sEmo = ($iBlk < UBound($g_aPrevMeta)) ? StringStripWS($g_aPrevMeta[$iBlk][1], 3) : "neutral"
	If $sEmo = "" Then $sEmo = "neutral"
	GUICtrlSetData($idPrevCmbEmo, $sEmo)

	_Prev_RefreshRowAt($iRow)
	_Prev_TlResetViewForBlock($iBlk)
	_Prev_TlLoadWaveformForBlock($iBlk)
	_Prev_TlRenderBase()

	Local $iSeekMs = $g_aPrevBlocks[$iBlk][1] + 250
	If $iSeekMs > $g_aPrevBlocks[$iBlk][2] Then $iSeekMs = $g_aPrevBlocks[$iBlk][1]
	_Prev_SeekFrameMs($iSeekMs)
EndFunc

Func _Prev_SelectBlockIndex($iTargetBlk)
	If $g_hPrevGUI = 0 Or $iTargetBlk < 0 Or $iTargetBlk >= UBound($g_aPrevBlocks) Then Return

	For $r = 0 To UBound($g_aPrevRowMap) - 1
		If $g_aPrevRowMap[$r] = $iTargetBlk Then
			_GUICtrlListView_SetItemSelected($idPrevLV, $r, True, True)
			_GUICtrlListView_EnsureVisible($idPrevLV, $r)
			_Prev_OnSelectRow($r)
			Return
		EndIf
	Next

	_Prev_PopulateListView($iTargetBlk)
EndFunc

; =========================================================
; ПРОСЛУШКА: МИКС С ДАКИНГОМ / ОРИГИНАЛ / ЧИСТЫЙ WAV
; =========================================================

Func _Prev_GetTmpDir()
	If $g_sPrevProjDir <> "" And FileExists($g_sPrevProjDir) Then Return $g_sPrevProjDir
	Return @TempDir
EndFunc

Func _Prev_MciSend($sCmd)
	DllCall("winmm.dll", "dword", "mciSendStringW", "wstr", $sCmd, "wstr", "", "uint", 0, "ptr", 0)
EndFunc

Func _Prev_StopPlayback()
	_Prev_MciSend("stop ac_prev_snd")
	_Prev_MciSend("close ac_prev_snd")
	If $g_bPrevUseMpv And $g_iPrevMpvPid > 0 And ProcessExists($g_iPrevMpvPid) Then
		_Prev_MpvSend('{"command":["set_property","pause",true]}')
		_Prev_MpvSend('{"command":["set_property","mute",true]}')
	EndIf
	$g_bPrevPlaying = False
	$g_iPrevStopAfterMs = 0
	$g_iPrevPlayStartMs = -1
	_Prev_TlBlitWithPlayhead(-1)
EndFunc

Func _Prev_CleanupTempFiles()
	Local $sDir = _Prev_GetTmpDir()
	FileDelete($sDir & "\_preview_mix_0.wav")
	FileDelete($sDir & "\_preview_mix_1.wav")
	FileDelete($sDir & "\_preview_wav_0.wav")
	FileDelete($sDir & "\_preview_wav_1.wav")
	FileDelete($sDir & "\_preview_orig_0.wav")
	FileDelete($sDir & "\_preview_orig_1.wav")
	FileDelete($sDir & "\_preview_frame.jpg")
	FileDelete($sDir & "\_preview_wf.pcm")
EndFunc

Func _Prev_PlayWavOnly()
	If $g_iPrevCurBlk < 0 Or $g_iPrevCurBlk >= UBound($g_aPrevBlocks) Then Return
	_Prev_RefreshCurrentRow()
	Local $sWav = _Prev_GetBlkWavPath($g_iPrevCurBlk)
	If $sWav = "" Or Not FileExists($sWav) Then
		GUICtrlSetData($idPrevLblInfo, "#" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & " · нет WAV")
		Return
	EndIf

	_Prev_StopPlayback()
	$g_iPrevPingPong = 1 - $g_iPrevPingPong
	Local $sTmpWav = _Prev_GetTmpDir() & "\_preview_wav_" & $g_iPrevPingPong & ".wav"
	FileCopy($sWav, $sTmpWav, 1)
	If Not FileExists($sTmpWav) Then Return

	Local $iDurMs = _SrtGetWavDurationMsFast($sTmpWav)
	If $iDurMs < 300 Then $iDurMs = 3000

	_Prev_MciSend('open "' & $sTmpWav & '" type waveaudio alias ac_prev_snd')
	_Prev_MciSend("play ac_prev_snd")
	$g_bPrevPlaying = True
	$g_hPrevStopTimer = TimerInit()
	$g_hPrevPlayheadTimer = TimerInit()
	$g_iPrevPlayStartMs = $g_aPrevBlocks[$g_iPrevCurBlk][1]
	$g_iPrevStopAfterMs = $iDurMs + 450
EndFunc

Func _Prev_PlayOrig()
	If $g_iPrevCurBlk < 0 Or $g_iPrevCurBlk >= UBound($g_aPrevBlocks) Then Return
	If $g_sPrevVidPath = "" Or Not FileExists($g_sPrevVidPath) Then
		GUICtrlSetData($idPrevLblInfo, "Видеофайл не выбран")
		Return
	EndIf

	_Prev_StopPlayback()
	_Prev_EnsureVideoLoaded($g_sPrevVidPath)

	Local $iStartMs     = $g_aPrevBlocks[$g_iPrevCurBlk][1]
	Local $iEndMs       = $g_aPrevBlocks[$g_iPrevCurBlk][2]
	Local $iLeadMs      = ($iStartMs >= 500) ? 500 : $iStartMs
	Local $iClipStartMs = $iStartMs - $iLeadMs
	Local $iClipDurMs   = ($iEndMs - $iClipStartMs) + 1000
	If $iClipDurMs < 1500 Then $iClipDurMs = 1500
	If $iClipDurMs > 20000 Then $iClipDurMs = 20000

	Local $sStartSec = StringReplace(StringFormat("%.3f", $iClipStartMs / 1000.0), ",", ".")
	Local $sDurSec   = StringReplace(StringFormat("%.3f", $iClipDurMs / 1000.0), ",", ".")

	If $g_bPrevUseMpv Then
		_Prev_MpvSend('{"command":["set_property","mute",false]}')
		_Prev_MpvSend('{"command":["seek",' & $sStartSec & ',"absolute+exact"]}')
		Sleep(60)
		_Prev_MpvSend('{"command":["set_property","pause",false]}')
		$g_bPrevPlaying = True
		$g_hPrevStopTimer = TimerInit()
		$g_hPrevPlayheadTimer = TimerInit()
		$g_iPrevPlayStartMs = $iClipStartMs
		$g_iPrevStopAfterMs = $iClipDurMs + 200
	Else
		If Not FileExists($g_sFfmpegExe) Then Return
		$g_iPrevPingPong = 1 - $g_iPrevPingPong
		Local $sTmpOrig = _Prev_GetTmpDir() & "\_preview_orig_" & $g_iPrevPingPong & ".wav"
		FileDelete($sTmpOrig)
		Local $sCmd = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -ss ' & $sStartSec & ' -t ' & $sDurSec & _
				' -i "' & $g_sPrevVidPath & '" -map 0:a:0 -vn -ar 48000 -ac 2 -c:a pcm_s16le "' & $sTmpOrig & '"'
		RunWait($sCmd, $g_sBinDir, @SW_HIDE)
		If FileExists($sTmpOrig) Then
			_Prev_MciSend('open "' & $sTmpOrig & '" type waveaudio alias ac_prev_snd')
			_Prev_MciSend("play ac_prev_snd")
			$g_bPrevPlaying = True
			$g_hPrevStopTimer = TimerInit()
			$g_hPrevPlayheadTimer = TimerInit()
			$g_iPrevPlayStartMs = $iClipStartMs
			$g_iPrevStopAfterMs = $iClipDurMs + 350
		EndIf
	EndIf
EndFunc

Func _Prev_PlayMix()
	If $g_iPrevCurBlk < 0 Or $g_iPrevCurBlk >= UBound($g_aPrevBlocks) Then Return
	_Prev_RefreshCurrentRow()

	Local $sWav = _Prev_GetBlkWavPath($g_iPrevCurBlk)
	If $sWav = "" Or Not FileExists($sWav) Then
		GUICtrlSetData($idPrevLblInfo, "#" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & " · нет WAV")
		Return
	EndIf
	If $g_sPrevVidPath = "" Or Not FileExists($g_sPrevVidPath) Then
		_Prev_PlayWavOnly()
		Return
	EndIf
	If Not FileExists($g_sFfmpegExe) Then
		_Prev_PlayWavOnly()
		Return
	EndIf

	_Prev_StopPlayback()
	_Prev_EnsureVideoLoaded($g_sPrevVidPath)

	_LoadSrtMixSettingsFromIni()
	_Prev_UpdateIniInfoLabel()
	Local $fDuck  = $g_fSrtDuckLevel
	Local $fHold  = $g_fSrtDuckHoldSec
	Local $iDelay = $g_iSrtVoiceoverDelayMs

	Local $iWavMs = 0, $iAvailMs = 0, $fTempo = 1.0, $iOverMs = 0
	_Prev_CalcBlockTiming($g_iPrevCurBlk, $iWavMs, $iAvailMs, $fTempo, $iOverMs)
	If $iWavMs <= 0 Then Return

	Local $iStartMs     = $g_aPrevBlocks[$g_iPrevCurBlk][1]
	Local $iLeadMs      = ($iStartMs >= 500) ? 500 : $iStartMs
	Local $iClipStartMs = $iStartMs - $iLeadMs
	Local $iAdjWavMs    = Int(Round($iWavMs / $fTempo))
	Local $iDubDelayMs  = $iLeadMs + $iDelay
	Local $iClipDurMs   = $iDubDelayMs + $iAdjWavMs + 1000
	If $iClipDurMs < 2000 Then $iClipDurMs = 2000
	If $iClipDurMs > 25000 Then $iClipDurMs = 25000

	Local $sStartSec = StringReplace(StringFormat("%.3f", $iClipStartMs / 1000.0), ",", ".")
	Local $sDurSec   = StringReplace(StringFormat("%.3f", $iClipDurMs / 1000.0), ",", ".")
	Local $fWetMix   = 1.0 - $fDuck
	Local $iRelMs    = Int($fHold * 1000)

	Local $sDownmix = ""
	If $g_iPrevVidCh >= 8 Then
		$sDownmix = "pan=stereo|FL=0.28*c0+0.26*c2+0.14*c4+0.14*c6+0.08*c3|FR=0.28*c1+0.26*c2+0.14*c5+0.14*c7+0.08*c3,"
	ElseIf $g_iPrevVidCh >= 6 Then
		$sDownmix = "pan=stereo|FL=0.32*c0+0.28*c2+0.20*c4+0.10*c3|FR=0.32*c1+0.28*c2+0.20*c5+0.10*c3,"
	EndIf

	Local $sTempoAf = ($fTempo > 1.01) ? ("atempo=" & StringReplace(StringFormat("%.3f", $fTempo), ",", ".") & ",") : ""
	Local $sFc = '[0:a:0]' & $sDownmix & 'aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,asetpts=PTS-STARTPTS[orig];' & _
			'[1:a:0]' & $sTempoAf & 'aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,asetpts=PTS-STARTPTS,adelay=' & $iDubDelayMs & ':all=1,apad,atrim=0:' & $sDurSec & ',asplit=2[dub_sc][dub_mix];' & _
			'[orig][dub_sc]sidechaincompress=threshold=0.015:ratio=6:attack=25:release=' & $iRelMs & ':makeup=1:mix=' & StringReplace(StringFormat("%.2f", $fWetMix), ",", ".") & '[orig_duck];' & _
			'[orig_duck][dub_mix]amix=inputs=2:duration=longest:dropout_transition=0:normalize=0,alimiter=limit=' & StringReplace(StringFormat("%.2f", $g_fSrtLimiterLimit), ",", ".") & ':attack=5:release=50[mixout]'

	$g_iPrevPingPong = 1 - $g_iPrevPingPong
	Local $sTmpMix = _Prev_GetTmpDir() & "\_preview_mix_" & $g_iPrevPingPong & ".wav"
	FileDelete($sTmpMix)

	GUICtrlSetData($idPrevLblInfo, "#" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & " · сборка микса...")

	Local $sCmd = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error' & _
			' -ss ' & $sStartSec & ' -t ' & $sDurSec & ' -i "' & $g_sPrevVidPath & '"' & _
			' -i "' & $sWav & '"' & _
			' -filter_complex "' & $sFc & '" -map "[mixout]" -t ' & $sDurSec & _
			' -ar 48000 -ac 2 -c:a pcm_s16le "' & $sTmpMix & '"'
	RunWait($sCmd, $g_sBinDir, @SW_HIDE)

	_Prev_UpdateInfoLabel($g_iPrevCurBlk)
	If Not FileExists($sTmpMix) Or FileGetSize($sTmpMix) < 1000 Then
		_Log("[Превью] Ошибка сборки превью-микса - проигрываем чистый WAV.")
		_Prev_PlayWavOnly()
		Return
	EndIf

	_Prev_MciSend('open "' & $sTmpMix & '" type waveaudio alias ac_prev_snd')
	If $g_bPrevUseMpv Then
		_Prev_MpvSend('{"command":["set_property","mute",true]}')
		_Prev_MpvSend('{"command":["set_property","pause",true]}')
		_Prev_MpvSend('{"command":["seek",' & $sStartSec & ',"absolute+exact"]}')
		Sleep(70)
		_Prev_MpvSend('{"command":["set_property","pause",false]}')
	EndIf
	_Prev_MciSend("play ac_prev_snd")

	$g_bPrevPlaying = True
	$g_hPrevStopTimer = TimerInit()
	$g_hPrevPlayheadTimer = TimerInit()
	$g_iPrevPlayStartMs = $iClipStartMs
	$g_iPrevStopAfterMs = $iClipDurMs + 350
EndFunc

; =========================================================
; ПРАВКА БЛОКОВ, СМЕНА ПОЛА И УДАЛЕНИЕ WAV
; =========================================================

Func _Prev_SaveOmniCacheRow($iBlk)
	If $iBlk < 0 Or $iBlk >= UBound($g_aPrevBlocks) Or $iBlk >= UBound($g_aPrevMeta) Then Return
	If $g_sPrevProjDir = "" Then Return

	Local $sKey = $g_aPrevBlocks[$iBlk][1] & "_" & $g_aPrevBlocks[$iBlk][2]
	Local $sNewLine = $sKey & @TAB & $g_aPrevMeta[$iBlk][0] & @TAB & $g_aPrevMeta[$iBlk][1] & @TAB & $g_aPrevMeta[$iBlk][2] & @TAB & $g_aPrevMeta[$iBlk][3]

	DirCreate($g_sPrevProjDir)
	Local $sCacheFile = $g_sPrevProjDir & "\omni_cache.tsv"
	Local $sOut = ""
	Local $bReplaced = False
	If FileExists($sCacheFile) Then
		Local $sRaw = _ReadTextAutoEncoding($sCacheFile)
		$sRaw = StringReplace(StringReplace($sRaw, @CRLF, @LF), @CR, @LF)
		Local $aL = StringSplit($sRaw, @LF, 2)
		For $c = 0 To UBound($aL) - 1
			Local $sL = StringStripWS($aL[$c], 3)
			If $sL = "" Then ContinueLoop
			Local $aP = StringSplit($sL, @TAB, 2)
			If UBound($aP) >= 1 And $aP[0] = $sKey Then
				$sOut &= $sNewLine & @LF
				$bReplaced = True
			Else
				$sOut &= $sL & @LF
			EndIf
		Next
	EndIf
	If Not $bReplaced Then $sOut &= $sNewLine & @LF
	_WriteUtf8NoBom($sCacheFile, $sOut)
EndFunc

Func _Prev_SaveBlockText()
	If $g_iPrevCurBlk < 0 Or $g_iPrevCurBlk >= UBound($g_aPrevBlocks) Then Return
	If $g_sPrevSrtPath = "" Or Not FileExists($g_sPrevSrtPath) Then Return

	Local $sNew = GUICtrlRead($idPrevEdText)
	$sNew = StringReplace($sNew, @CRLF, @LF)
	$sNew = StringReplace($sNew, @CR, @LF)
	$sNew = StringStripWS($sNew, 3)

	$g_aPrevBlocks[$g_iPrevCurBlk][5] = $sNew
	If Not _SrtWriteBlocksToSrt($g_sPrevSrtPath, $g_aPrevBlocks) Then
		MsgBox(16, "Предпросмотр SRT", "Не удалось записать файл:" & @CRLF & $g_sPrevSrtPath, 0, $g_hPrevGUI)
		Return
	EndIf
	_Prev_RecordSrtStamp()

	Local $sNewEmo = StringLower(StringStripWS(GUICtrlRead($idPrevCmbEmo), 3))
	If $sNewEmo = "" Then $sNewEmo = "neutral"
	If $g_iPrevCurBlk < UBound($g_aPrevMeta) Then
		$g_aPrevMeta[$g_iPrevCurBlk][1] = $sNewEmo
		$g_aPrevMeta[$g_iPrevCurBlk][3] = $sNewEmo
		_Prev_SaveOmniCacheRow($g_iPrevCurBlk)
	EndIf

	Local $sWav = _Prev_GetBlkWavPath($g_iPrevCurBlk)
	Local $bDel = False
	If $sWav <> "" And FileExists($sWav) Then
		_Prev_StopPlayback()
		FileDelete($sWav)
		If FileExists($sWav) Then
			Sleep(100)
			FileDelete($sWav)
		EndIf
		$bDel = Not FileExists($sWav)
	EndIf

	_Prev_RefreshCurrentRow()
	_Log("[Превью] Сохранён блок #" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & " (настроение: " & $sNewEmo & ") в " & $g_sPrevSrtPath & ($bDel ? " + удалён WAV." : "."))
EndFunc

Func _Prev_ToggleBlockGender()
	If $g_iPrevCurBlk < 0 Or $g_iPrevCurBlk >= UBound($g_aPrevBlocks) Then Return
	If $g_sPrevProjDir = "" Then Return

	Local $sCurGen = $g_aPrevMeta[$g_iPrevCurBlk][0]
	Local $sNewGen = ($sCurGen = "F") ? "M" : "F"
	Local $sWav = _Prev_GetBlkWavPath($g_iPrevCurBlk)
	Local $bHasWav = ($sWav <> "" And FileExists($sWav))

	If $bHasWav Then
		Local $sWavName = StringRegExpReplace($sWav, "^.*\\", "")
		Local $iAns = MsgBox(36, "Смена пола блока #" & $g_aPrevBlocks[$g_iPrevCurBlk][0], _
				"Сменить пол говорящего (" & $sCurGen & " -> " & $sNewGen & ") и сразу удалить " & $sWavName & " для переозвучки?", 0, $g_hPrevGUI)
		If $iAns <> 6 Then Return
	EndIf

	$g_aPrevMeta[$g_iPrevCurBlk][0] = $sNewGen
	$g_aPrevMeta[$g_iPrevCurBlk][2] = $sNewGen
	_Prev_SaveOmniCacheRow($g_iPrevCurBlk)

	Local $bDelWav = False
	If $bHasWav Then
		_Prev_StopPlayback()
		FileDelete($sWav)
		If FileExists($sWav) Then
			Sleep(100)
			FileDelete($sWav)
		EndIf
		$bDelWav = Not FileExists($sWav)
	EndIf

	_Prev_RefreshCurrentRow()
	_Log("[Превью] Блок #" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & ": пол изменён " & $sCurGen & " -> " & $sNewGen & " (omni_cache.tsv)" & ($bDelWav ? " + удалён WAV." : "."))
EndFunc

Func _Prev_ClearBlockText()
	If $g_iPrevCurBlk < 0 Or $g_iPrevCurBlk >= UBound($g_aPrevBlocks) Then Return
	If $g_sPrevSrtPath = "" Or Not FileExists($g_sPrevSrtPath) Then Return

	_Prev_StopPlayback()
	$g_aPrevBlocks[$g_iPrevCurBlk][5] = ""
	GUICtrlSetData($idPrevEdText, "")
	_SrtWriteBlocksToSrt($g_sPrevSrtPath, $g_aPrevBlocks)
	_Prev_RecordSrtStamp()

	Local $sWav = _Prev_GetBlkWavPath($g_iPrevCurBlk)
	Local $bDel = False
	If $sWav <> "" And FileExists($sWav) Then
		FileDelete($sWav)
		$bDel = Not FileExists($sWav)
	EndIf

	_Prev_RefreshCurrentRow()
	_Log("[Превью] Очищен текст блока #" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & " (номер и тайминг сохранены)" & ($bDel ? " + удалён WAV." : "."))
EndFunc

Func _Prev_DeleteBlockWav()
	If $g_iPrevCurBlk < 0 Or $g_iPrevCurBlk >= UBound($g_aPrevBlocks) Then Return
	Local $sWav = _Prev_GetBlkWavPath($g_iPrevCurBlk)
	If $sWav = "" Or Not FileExists($sWav) Then
		GUICtrlSetData($idPrevLblInfo, "#" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & " · WAV уже отсутствует")
		Return
	EndIf

	_Prev_StopPlayback()
	FileDelete($sWav)
	If FileExists($sWav) Then
		Sleep(100)
		FileDelete($sWav)
	EndIf

	Local $sWavName = StringRegExpReplace($sWav, "^.*\\", "")
	If Not FileExists($sWav) Then
		_Prev_RefreshCurrentRow()
		_Log("[Превью] Удалён WAV: " & $sWavName & " (блок #" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & ").")
	Else
		MsgBox(48, "Предпросмотр SRT", "Не удалось удалить файл (возможно, занят внешней программой):" & @CRLF & $sWav, 0, $g_hPrevGUI)
	EndIf
EndFunc
