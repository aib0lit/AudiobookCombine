; =========================================================
; AudiobookCombine v16 - Немодальная прилипающая панель предпросмотра SRT (540x720)
; - Встроенный видеоплеер Bin\mpv.exe (--wid, --hwdec=no = 0 МБ VRAM, JSON IPC)
; - Авто-фоллбэк на стоп-кадр ffmpeg + GDI+, если Bin\mpv.exe не найден
; - Прослушка несклеенных wav\srt_XXXX.wav: Микс (0.5с до + сдвиг + WAV + 1.0с после, без loudnorm, duration=longest)
; - Параметры [SRT_Mix] читаются автоматически из settings.ini на каждую прослушку (без полей ввода)
; - Мгновенное перечитывание статуса WAV при клике/даблклике и автообновление после озвучки
; - Смена пола с подтверждением и удалением WAV, безопасная очистка текста, удаление WAV без блокировки
; - Чёрная строка статуса/ошибки (зелёный текст) + квадратная кнопка открытия sync_stop_report.txt
; Подключается через #include "AudiobookCombine_preview.au3" (глобалы объявлены в AudiobookCombine.au3)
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

	Local $iSideW = 540
	Local $iSideH = 720
	Local $iInitX = 0, $iInitY = 0
	_Prev_CalcDockXY($iSideW, $iInitX, $iInitY)

	$g_hPrevGUI = GUICreate("Предпросмотр SRT", $iSideW, $iSideH, $iInitX, $iInitY, _
			BitOR($WS_CAPTION, $WS_SYSMENU, $WS_CLIPCHILDREN), 0, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp, -1, $g_hPrevGUI)
	GUISetBkColor($g_iClrSandBg, $g_hPrevGUI)
	GUISetFont(9, 400, 0, "Segoe UI", $g_hPrevGUI)

	; 1. Область видео (516x260)
	$idPrevVidHost = GUICtrlCreateLabel("", 12, 10, 516, 260, $SS_BLACKRECT)
	$idPrevPicFallback = GUICtrlCreatePic("", 12, 10, 516, 260)
	GUICtrlSetState($idPrevPicFallback, $GUI_HIDE)

	; 2. Панель прослушки (все кнопки h=24, y=278)
	$idPrevBtnMix  = GUICtrlCreateButton(ChrW(0x25B6) & " Микс",  12, 278,  82, 24)
	$idPrevBtnOrig = GUICtrlCreateButton("Оригинал",               98, 278,  78, 24)
	$idPrevBtnWav  = GUICtrlCreateButton("WAV",                   180, 278,  52, 24)
	$idPrevBtnStop = GUICtrlCreateButton(ChrW(0x25A0) & " Стоп",  236, 278,  64, 24)
	_Prev_StyleBtn($idPrevBtnMix,  True)
	_Prev_StyleBtn($idPrevBtnOrig, False)
	_Prev_StyleBtn($idPrevBtnWav,  False)
	_Prev_StyleBtn($idPrevBtnStop, False, True)
	GUICtrlSetTip($idPrevBtnMix,  "Свести фрагмент оригинала + srt_XXXX.wav с параметрами из settings.ini и проиграть с видео (двойной клик по строке)")
	GUICtrlSetTip($idPrevBtnOrig, "Проиграть оригинальный фрагмент видео со звуком вокруг выбранного блока")
	GUICtrlSetTip($idPrevBtnWav,  "Прослушать чистый wav\srt_XXXX.wav (из временной копии, без блокировки файла)")
	GUICtrlSetTip($idPrevBtnStop, "Остановить прослушку и поставить видео на паузу")

	; Сплошной песочный фон — одна строка вровень с кнопками 24px (без обрезки и «зигзагов»)
	$idPrevLblInfo = GUICtrlCreateLabel("Выберите блок в списке", 308, 281, 220, 18)
	GUICtrlSetBkColor($idPrevLblInfo, $g_iClrSandBg)
	GUICtrlSetColor($idPrevLblInfo, $g_iClrSandSubText)
	GUICtrlSetFont($idPrevLblInfo, 8.5, 600, 0, "Segoe UI")

	; 3. Мелкая информационная строка параметров [SRT_Mix] из settings.ini (y=308)
	$idPrevLblIniInfo = GUICtrlCreateLabel("", 12, 308, 516, 16)
	GUICtrlSetBkColor($idPrevLblIniInfo, $g_iClrSandBg)
	GUICtrlSetColor($idPrevLblIniInfo, $g_iClrSandSubText)
	GUICtrlSetFont($idPrevLblIniInfo, 8, 400, 0, "Segoe UI")
	_Prev_UpdateIniInfoLabel()

	; 4. Фильтр и быстрый переход по номеру (y=330)
	$idPrevCmbFilter = GUICtrlCreateCombo("", 12, 330, 198, 24, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
	GUICtrlSetData($idPrevCmbFilter, "Все блоки|Проблемные (перехлёст)|С готовым WAV|Без WAV|Пустые", "Все блоки")

	Local $idLJ = GUICtrlCreateLabel("Блок #:", 218, 333, 48, 18)
	GUICtrlSetBkColor($idLJ, $g_iClrSandBg)
	GUICtrlSetColor($idLJ, $g_iClrSandText)
	$idPrevInJump  = GUICtrlCreateInput("", 268, 331, 56, 22)
	GUICtrlSetBkColor($idPrevInJump, $g_iClrSandInput)
	$idPrevBtnJump = GUICtrlCreateButton("Перейти", 328, 330, 76, 24)
	_Prev_StyleBtn($idPrevBtnJump, False)

	$idPrevLblCount = GUICtrlCreateLabel("0 / 0", 410, 333, 118, 18, $SS_RIGHT)
	GUICtrlSetBkColor($idPrevLblCount, $g_iClrSandBg)
	GUICtrlSetColor($idPrevLblCount, $g_iClrSandSubText)
	GUICtrlSetFont($idPrevLblCount, 8.5, 600, 0, "Segoe UI")

	; 5. Список блоков SRT (y=360, h=238, без горизонтального скролла)
	$idPrevLV = GUICtrlCreateListView("#|Время|Пол|Статус|Текст", 12, 360, 516, 238, _
			BitOR($LVS_REPORT, $LVS_SINGLESEL, $LVS_SHOWSELALWAYS))
	$g_hPrevLV = GUICtrlGetHandle($idPrevLV)
	_GUICtrlListView_SetExtendedListViewStyle($idPrevLV, BitOR($LVS_EX_FULLROWSELECT, $LVS_EX_GRIDLINES, $LVS_EX_DOUBLEBUFFER))
	_GUICtrlListView_SetColumnWidth($idPrevLV, 0, 42)
	_GUICtrlListView_SetColumnWidth($idPrevLV, 1, 72)
	_GUICtrlListView_SetColumnWidth($idPrevLV, 2, 46)
	_GUICtrlListView_SetColumnWidth($idPrevLV, 3, 78)
	_GUICtrlListView_SetColumnWidth($idPrevLV, 4, 250)

	; 6. Редактор текста выбранного блока (2 строки + вертикальная прокрутка, y=606, h=42)
	$idPrevEdText = GUICtrlCreateEdit("", 12, 606, 516, 42, BitOR($ES_MULTILINE, $ES_AUTOVSCROLL, $WS_VSCROLL))
	GUICtrlSetBkColor($idPrevEdText, $g_iClrSandInput)
	GUICtrlSetColor($idPrevEdText, $g_iClrSandText)
	GUICtrlSetFont($idPrevEdText, 9, 400, 0, "Segoe UI")

	; 7. Чёрная строка статуса/ошибки синхронизации (зелёный текст) + квадратная кнопка отчёта (y=654, h=24)
	$idPrevEdErr = GUICtrlCreateInput("Синхронизация: ошибок нет", 12, 654, 488, 24, BitOR($ES_READONLY, $ES_AUTOHSCROLL))
	GUICtrlSetBkColor($idPrevEdErr, 0x141414)
	GUICtrlSetColor($idPrevEdErr, 0x52FF70)
	GUICtrlSetFont($idPrevEdErr, 8.5, 600, 0, "Consolas")

	$idPrevBtnErrRep = GUICtrlCreateButton(ChrW(0x2261), 504, 654, 24, 24)
	_Prev_StyleBtn($idPrevBtnErrRep, True)
	GUICtrlSetTip($idPrevBtnErrRep, "Открыть отчёт синхронизации (sync_stop_report.txt)")

	; 8. Нижний ряд действий (все кнопки h=24, y=686)
	$idPrevBtnSaveTxt  = GUICtrlCreateButton("Сохранить текст", 12,  686, 126, 24)
	$idPrevBtnGender   = GUICtrlCreateButton("Сменить пол (M)", 144, 686, 130, 24)
	$idPrevBtnClearTxt = GUICtrlCreateButton("Очистить текст",  280, 686, 120, 24)
	$idPrevBtnDelWav   = GUICtrlCreateButton("Удалить WAV",     406, 686, 122, 24)
	_Prev_StyleBtn($idPrevBtnSaveTxt,  True)
	_Prev_StyleBtn($idPrevBtnGender,   False)
	_Prev_StyleBtn($idPrevBtnClearTxt, False)
	_Prev_StyleBtn($idPrevBtnDelWav,   True, True)
	GUICtrlSetTip($idPrevBtnSaveTxt,  "Сохранить отредактированный текст блока в .srt")
	GUICtrlSetTip($idPrevBtnGender,   "Сменить пол говорящего M/F в omni_cache.tsv (если WAV уже есть — предложит удалить его для переозвучки)")
	GUICtrlSetTip($idPrevBtnClearTxt, "Удалить ТОЛЬКО текст блока в .srt (номер и тайминг останутся) и удалить его WAV")
	GUICtrlSetTip($idPrevBtnDelWav,   "Остановить прослушку и сразу удалить wav\srt_XXXX.wav (для переозвучки)")

	If Not $g_bPrevHooksReg Then
		GUIRegisterMsg(0x0047, "_Prev_WM_WINDOWPOSCHANGED") ; WM_WINDOWPOSCHANGED
		GUIRegisterMsg($WM_NOTIFY, "_Prev_WM_NOTIFY")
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
	GUIDelete($g_hPrevGUI)
	$g_hPrevGUI = 0
	$g_hPrevLV = 0
	$g_iPrevCurBlk = -1
	$g_iPrevPendingSelRow = -1
	$g_bPrevPendingPlayMix = False
	$g_sPrevLoadedVideo = ""
	If $idBtnSrtPreview <> 0 Then GUICtrlSetData($idBtnSrtPreview, "Превью " & ChrW(0x25B6))
EndFunc

Func _Prev_ShutdownProcess()
	_Prev_StopPlayback()
	_Prev_ShutdownMpv()
	_Prev_CleanupTempFiles()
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
EndFunc

Func _Prev_ShowSyncError($iFirstBlkIdx, $sChainNums, $sReportPath)
	Local $sMsg = ($sChainNums <> "") _
			? ("Блоки " & $sChainNums & " накладываются — укоротите текст") _
			: "Обнаружено наложение реплик — укоротите текст"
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

	Local $sRep = _Prev_ResolveReportPath()
	GUICtrlSetState($idPrevBtnErrRep, ($sRep <> "" And FileExists($sRep)) ? $GUI_ENABLE : $GUI_DISABLE)
EndFunc

Func _Prev_ResolveReportPath()
	If $g_sPrevErrReportPath <> "" And FileExists($g_sPrevErrReportPath) Then Return $g_sPrevErrReportPath
	If $g_sPrevProjDir <> "" Then
		If FileExists($g_sPrevProjDir & "\sync_stop_report.txt") Then Return $g_sPrevProjDir & "\sync_stop_report.txt"
		If FileExists($g_sPrevProjDir & "\sync_report.txt") Then Return $g_sPrevProjDir & "\sync_report.txt"
	EndIf
	Return ""
EndFunc

Func _Prev_OpenErrorReport()
	Local $sRep = _Prev_ResolveReportPath()
	If $sRep <> "" And FileExists($sRep) Then
		ShellExecute($sRep)
	Else
		GUICtrlSetData($idPrevEdErr, "Файл отчёта синхронизации ещё не создан")
	EndIf
EndFunc

Func _Prev_Tick()
	If $g_hPrevGUI = 0 Then Return

	; Авто-остановка прослушки по окончании клипа
	If $g_bPrevPlaying And $g_iPrevStopAfterMs > 0 And TimerDiff($g_hPrevStopTimer) >= $g_iPrevStopAfterMs Then
		_Prev_StopPlayback()
	EndIf

	; Отложенная смена выбранной строки из WM_NOTIFY
	If $g_iPrevPendingSelRow >= 0 Then
		Local $iRow = $g_iPrevPendingSelRow
		$g_iPrevPendingSelRow = -1
		_Prev_OnSelectRow($iRow)
	EndIf

	; Отложенный двойной клик по строке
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
		Case $idPrevCmbFilter
			_Prev_PopulateListView()
		Case $idPrevBtnJump
			_Prev_JumpToBlockNum()
		Case $idPrevBtnErrRep
			_Prev_OpenErrorReport()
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
	Local $aMon = DllCall("user32.dll", "handle", "MonitorFromWindow", "hwnd", $hWnd, "dword", 2) ; MONITOR_DEFAULTTONEAREST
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

	$iOutY = $iMT
	If ($iMR + 4 + $iOuterW) <= $iWR Then
		$iOutX = $iMR + 4
	ElseIf ($iML - 4 - $iOuterW) >= $iWL Then
		$iOutX = $iML - 4 - $iOuterW
	Else
		$iOutX = $iWR - $iOuterW
		If $iOutX < $iWL Then $iOutX = $iWL
	EndIf
EndFunc

Func _Prev_SyncDockPos()
	If $g_hPrevGUI = 0 Or $g_bPrevSyncingPos Then Return
	If BitAND(WinGetState($hGUI), 16) Then Return ; свёрнуто
	$g_bPrevSyncingPos = True

	Local $tPrev = _WinAPI_GetWindowRect($g_hPrevGUI)
	Local $iOuterW = DllStructGetData($tPrev, "Right") - DllStructGetData($tPrev, "Left")
	If $iOuterW < 200 Then $iOuterW = 546

	Local $iX = 0, $iY = 0
	_Prev_CalcDockXY($iOuterW, $iX, $iY)

	; SWP_NOSIZE (0x01) | SWP_NOZORDER (0x04) | SWP_NOACTIVATE (0x10) = 0x15
	DllCall("user32.dll", "bool", "SetWindowPos", "hwnd", $g_hPrevGUI, "hwnd", 0, _
			"int", $iX, "int", $iY, "int", 0, "int", 0, "uint", 0x0015)
	$g_bPrevSyncingPos = False
EndFunc

Func _Prev_WM_WINDOWPOSCHANGED($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam, $lParam
	If $hWnd = $hGUI And $g_hPrevGUI <> 0 Then
		_Prev_SyncDockPos()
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
		_Log("[Превью] Bin\mpv.exe не найден — включён режим стоп-кадра (ffmpeg). Положите mpv.exe в Bin\ для живого видео.")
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
		_Log("[Превью] Не удалось запустить " & $sMpvExe & " — переключение на стоп-кадр ffmpeg.")
		Return
	EndIf

	; Ждём готовности именованного пайпа mpv (до 3.5 сек)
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
			"dword", 0x40000000, _ ; GENERIC_WRITE
			"dword", 0, _
			"ptr", 0, _
			"dword", 3, _          ; OPEN_EXISTING
			"dword", 0, _
			"handle", 0)
	If @error Or $aFile[0] = Ptr(-1) Or $aFile[0] = 0 Then Return False
	Local $hPipe = $aFile[0]

	Local $dBytes = StringToBinary($sJsonLine & @LF, 4) ; UTF-8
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
			' -frames:v 1 -vf "scale=516:260:force_original_aspect_ratio=decrease,pad=516:260:(ow-iw)/2:(oh-ih)/2:black" -q:v 3 "' & $sTmpJpg & '"'
	RunWait($sCmd, $g_sBinDir, @SW_HIDE)
	If Not FileExists($sTmpJpg) Then Return

	Local $hImg = _GDIPlus_BitmapCreateFromFile($sTmpJpg)
	If $hImg <> 0 Then
		Local $hBmp = _GDIPlus_BitmapCreateHBITMAPFromBitmap($hImg)
		_GDIPlus_BitmapDispose($hImg)
		If $hBmp <> 0 Then
			Local $hOld = DllCall("user32.dll", "handle", "SendMessageW", _
					"hwnd", GUICtrlGetHandle($idPrevPicFallback), _
					"uint", 0x0172, _ ; STM_SETIMAGE
					"wparam", 0, _    ; IMAGE_BITMAP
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

	; Если переключились на другой проект — сбрасываем сообщение об ошибке
	If $sOldProjDir <> "" And $g_sPrevProjDir <> $sOldProjDir Then
		$g_sPrevErrText = "Синхронизация: ошибок нет"
		$g_sPrevErrReportPath = ""
		$iKeepBlk = -1
	EndIf

	; Перечитываем параметры микса из settings.ini
	_LoadSrtMixSettingsFromIni()
	_Prev_UpdateIniInfoLabel()

	; Загружаем SRT
	If $g_sPrevSrtPath <> "" And FileExists($g_sPrevSrtPath) Then
		$g_aPrevBlocks = _SrtParseFile($g_sPrevSrtPath)
	Else
		ReDim $g_aPrevBlocks[0][6]
	EndIf

	; Загружаем omni_cache.tsv (пол и эмоции)
	_Prev_LoadOmniMeta()

	; Загружаем видео в mpv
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

	; Ищем старт следующего непустого блока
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

	Local $sFilter = GUICtrlRead($idPrevCmbFilter)
	Local $iN = UBound($g_aPrevBlocks)
	ReDim $g_aPrevRowMap[$iN]
	Local $iShown = 0
	Local $iSelectRow = -1

	For $i = 0 To $iN - 1
		Local $sTxt = StringStripWS($g_aPrevBlocks[$i][5], 3)
		Local $bProb = False, $bHasWav = False
		Local $sStatus = _Prev_FormatRowStatus($i, $bProb, $bHasWav)

		Local $bMatch = True
		Switch $sFilter
			Case "Проблемные (перехлёст)"
				$bMatch = $bProb
			Case "С готовым WAV"
				$bMatch = $bHasWav
			Case "Без WAV"
				$bMatch = ($sTxt <> "" And Not $bHasWav)
			Case "Пустые"
				$bMatch = ($sTxt = "")
		EndSwitch
		If Not $bMatch Then ContinueLoop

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
	GUICtrlSetData($idPrevLblCount, $iShown & " / " & $iN)

	If $iShown > 0 Then
		If $iSelectRow < 0 Then $iSelectRow = 0
		_GUICtrlListView_SetItemSelected($idPrevLV, $iSelectRow, True, True)
		_GUICtrlListView_EnsureVisible($idPrevLV, $iSelectRow)
		_Prev_OnSelectRow($iSelectRow)
	Else
		$g_iPrevCurBlk = -1
		GUICtrlSetData($idPrevEdText, "")
		GUICtrlSetData($idPrevLblInfo, "Нет блоков по фильтру")
	EndIf
EndFunc

Func _Prev_RefreshRowAt($iRow)
	If $iRow < 0 Or $iRow >= UBound($g_aPrevRowMap) Then Return
	Local $iBlk = $g_aPrevRowMap[$iRow]
	Local $bProb = False, $bHasWav = False
	Local $sStatus = _Prev_FormatRowStatus($iBlk, $bProb, $bHasWav)
	Local $sGen = ($iBlk < UBound($g_aPrevMeta)) ? $g_aPrevMeta[$iBlk][0] : "M"
	Local $sOneLine = StringReplace(StringStripWS($g_aPrevBlocks[$iBlk][5], 3), @LF, " / ")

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
	Local $sInfo = ($iWavMs > 0) _
			? ("#" & $g_aPrevBlocks[$iBlk][0] & " · WAV " & StringFormat("%.2fс / %.2fс", $iWavMs / 1000.0, $iAvailMs / 1000.0)) _
			: ("#" & $g_aPrevBlocks[$iBlk][0] & " · нет WAV (окно " & StringFormat("%.2fс", $iAvailMs / 1000.0) & ")")
	GUICtrlSetData($idPrevLblInfo, $sInfo)
EndFunc

Func _Prev_OnSelectRow($iRow)
	If $iRow < 0 Or $iRow >= UBound($g_aPrevRowMap) Then Return
	Local $iBlk = $g_aPrevRowMap[$iRow]
	$g_iPrevCurBlk = $iBlk

	_Prev_StopPlayback()

	Local $sTxt = StringReplace($g_aPrevBlocks[$iBlk][5], @LF, @CRLF)
	GUICtrlSetData($idPrevEdText, $sTxt)

	; Перечитываем реальный статус WAV на диске и перерисовываем строку
	_Prev_RefreshRowAt($iRow)

	; Ставим видеокадр на начало реплики (+250 мс от старта, чтобы уже был нужный план)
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

	; Если фильтр скрыл этот блок — переключаемся на "Все блоки"
	GUICtrlSetData($idPrevCmbFilter, "Все блоки")
	_Prev_PopulateListView($iTargetBlk)
EndFunc

Func _Prev_JumpToBlockNum()
	Local $sWant = StringStripWS(GUICtrlRead($idPrevInJump), 3)
	If $sWant = "" Then Return

	For $i = 0 To UBound($g_aPrevBlocks) - 1
		If $g_aPrevBlocks[$i][0] = $sWant Or String($i + 1) = $sWant Then
			_Prev_SelectBlockIndex($i)
			Return
		EndIf
	Next
	GUICtrlSetData($idPrevLblInfo, "Блок #" & $sWant & " не найден")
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

	; Всегда перечитываем актуальные [SRT_Mix] из settings.ini
	_LoadSrtMixSettingsFromIni()
	_Prev_UpdateIniInfoLabel()
	Local $fDuck  = $g_fSrtDuckLevel
	Local $fHold  = $g_fSrtDuckHoldSec
	Local $iDelay = $g_iSrtVoiceoverDelayMs

	Local $iWavMs = 0, $iAvailMs = 0, $fTempo = 1.0, $iOverMs = 0
	_Prev_CalcBlockTiming($g_iPrevCurBlk, $iWavMs, $iAvailMs, $fTempo, $iOverMs)
	If $iWavMs <= 0 Then Return

	; Запас: 0.5с до начала блока + VoiceoverDelayMs + длина WAV + 1.0с хвоста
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

	; Без loudnorm (не обрезает короткий кусок), сброс PTS и duration=longest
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
		_Log("[Превью] Ошибка сборки превью-микса — проигрываем чистый WAV.")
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
	$g_iPrevStopAfterMs = $iClipDurMs + 350
EndFunc

; =========================================================
; ПРАВКА БЛОКОВ, СМЕНА ПОЛА И УДАЛЕНИЕ WAV
; =========================================================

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
	_Log("[Превью] Сохранён текст блока #" & $g_aPrevBlocks[$g_iPrevCurBlk][0] & " в " & $g_sPrevSrtPath & ($bDel ? " + удалён WAV." : "."))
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
		If $iAns <> 6 Then Return ; Отмена — ничего не меняем
	EndIf

	$g_aPrevMeta[$g_iPrevCurBlk][0] = $sNewGen
	$g_aPrevMeta[$g_iPrevCurBlk][2] = $sNewGen

	Local $sKey = $g_aPrevBlocks[$g_iPrevCurBlk][1] & "_" & $g_aPrevBlocks[$g_iPrevCurBlk][2]
	Local $sNewLine = $sKey & @TAB & $sNewGen & @TAB & $g_aPrevMeta[$g_iPrevCurBlk][1] & @TAB & $sNewGen & @TAB & $g_aPrevMeta[$g_iPrevCurBlk][3]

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
