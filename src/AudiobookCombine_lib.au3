; =========================================================
; AudiobookCombine v17 - Библиотека стабильных модулей
; (GDI+, парсинг FB2/TXT, озвучка Drama 3, MP3, QC Whisper)
; Подключается через #include "AudiobookCombine_lib.au3"
; =========================================================
#include-once

Func _InitBgCanvas()
	If Not FileExists($g_sImgBg) Then Return
	Local $hSrc = _GDIPlus_ImageLoadFromFile($g_sImgBg)
	If @error Or $hSrc = 0 Then Return

	Local $iBgW = _S(960)
	Local $iBgH = _S(720)
	$g_hBgBitmap960 = _GDIPlus_BitmapCreateFromScan0($iBgW, $iBgH)
	Local $hGfx = _GDIPlus_ImageGetGraphicsContext($g_hBgBitmap960)
	_GDIPlus_GraphicsSetInterpolationMode($hGfx, 7) ; HighQualityBicubic
	_GDIPlus_GraphicsDrawImageRect($hGfx, $hSrc, 0, 0, $iBgW, $iBgH)

	; Аккуратная горизонтальная полоса-разделитель между книжным блоком и разделом SRT (y=336)
	Local $hPenDark  = _GDIPlus_PenCreate(0xFFB4986C, 1)
	Local $hPenLight = _GDIPlus_PenCreate(0xCCF7EFE0, 1)
	_GDIPlus_GraphicsDrawLine($hGfx, _S(72), _S(336), _S(888), _S(336), $hPenDark)
	_GDIPlus_GraphicsDrawLine($hGfx, _S(72), _S(336) + 1, _S(888), _S(336) + 1, $hPenLight)
	_GDIPlus_PenDispose($hPenDark)
	_GDIPlus_PenDispose($hPenLight)

	_GDIPlus_GraphicsDispose($hGfx)
	_GDIPlus_ImageDispose($hSrc)
EndFunc

Func _ApplyBgCanvasToPic($idPic)
	If $g_hBgBitmap960 = 0 Then Return
	Local $hHBitmap = _GDIPlus_BitmapCreateHBITMAPFromBitmap($g_hBgBitmap960)
	If $hHBitmap = 0 Then Return
	Local $hOld = _SendMessage(GUICtrlGetHandle($idPic), 0x0172, 0, $hHBitmap) ; STM_SETIMAGE, IMAGE_BITMAP
	If $hOld Then _WinAPI_DeleteObject($hOld)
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

Func _ShowVramContinueDialog($sEngineName, $iFreeMB, $iTotalMB, $iUsedMB, $iNeedMB)
	GUISetState(@SW_DISABLE, $hGUI)
	Local $hDlg = GUICreate("Мало свободной видеопамяти (VRAM)", _S(470), _S(196), -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU), -1, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
	GUISetBkColor($g_iClrSandBg, $hDlg)
	GUISetFont(9, 400, 0, "Segoe UI")

	Local $sMsg = "Перед запуском " & $sEngineName & " свободно " & $iFreeMB & " MiB VRAM (из " & $iTotalMB & " MiB, занято " & $iUsedMB & " MiB)." & @CRLF & _
			"Рекомендуется свободно: не менее " & $iNeedMB & " MiB." & @CRLF & @CRLF & _
			"Закройте лишние программы, использующие видеокарту, либо нажмите «Всё равно продолжить» (будет включён безопасный режим с выгрузкой слоёв в RAM)."
	Local $idLbl = GUICtrlCreateLabel($sMsg, _S(14), _S(14), _S(442), _S(118))
	GUICtrlSetBkColor($idLbl, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLbl, $g_iClrSandText)

	Local $idBtCont   = GUICtrlCreateButton("Всё равно продолжить", _S(174), _S(148), _S(174), _S(34))
	Local $idBtCancel = GUICtrlCreateButton("Отмена", _S(356), _S(148), _S(100), _S(34))
	GUICtrlSetBkColor($idBtCont, $g_iClrSandBtn)
	GUICtrlSetColor($idBtCont, $g_iClrSandText)
	GUICtrlSetFont($idBtCont, 9, 700, 0, "Segoe UI")
	GUICtrlSetBkColor($idBtCancel, $g_iClrSandBtnStop)
	GUICtrlSetColor($idBtCancel, $g_iClrSandText)
	GUICtrlSetFont($idBtCancel, 9, 600, 0, "Segoe UI")
	GUICtrlSetTip($idBtCont,   "Продолжить запуск движка (при нехватке VRAM часть слоёв выгрузится в RAM)")
	GUICtrlSetTip($idBtCancel, "Отменить запуск, чтобы освободить видеопамять")

	GUISetState(@SW_SHOW, $hDlg)

	Local $bContinue = False
	While 1
		Switch GUIGetMsg()
			Case $GUI_EVENT_CLOSE, $idBtCancel
				$bContinue = False
				ExitLoop
			Case $idBtCont
				$bContinue = True
				ExitLoop
		EndSwitch
	WEnd

	GUIDelete($hDlg)
	GUISetState(@SW_ENABLE, $hGUI)
	WinActivate($hGUI)
	Return $bContinue
EndFunc

Func _CheckVramBeforeLaunch($sEngineName, $sModelPath = "", $iMinFreeMB = 0)
	Local $iTotal = 0, $iUsed = 0, $iFree = 0
	If Not _GetNvidiaVram($iTotal, $iUsed, $iFree) Then
		_Log("ВНИМАНИЕ: не удалось проверить видеопамять через nvidia-smi перед запуском " & $sEngineName & " - продолжаем без проверки.")
		Return True
	EndIf

	Local $iNeedMB = $iMinFreeMB
	If $iNeedMB <= 0 Then
		If $sModelPath <> "" And FileExists($sModelPath) Then
			Local $iFileMB = Int(FileGetSize($sModelPath) / 1048576)
			If StringInStr(StringLower($sEngineName), "llama") > 0 Then
				$iNeedMB = $iFileMB + 512
			ElseIf StringInStr(StringLower($sEngineName), "drama") > 0 Then
				$iNeedMB = 4096
			Else
				$iNeedMB = $iFileMB + 512
			EndIf
		Else
			$iNeedMB = 2560
		EndIf
	EndIf

	_Log("VRAM (nvidia-smi) перед запуском " & $sEngineName & ": свободно " & $iFree & " MiB из " & $iTotal & " MiB (занято " & $iUsed & " MiB, нужно ~" & $iNeedMB & " MiB).")
	If $iFree < $iNeedMB Then
		_Log("ВНИМАНИЕ: мало свободной VRAM (" & $iFree & " MiB < " & $iNeedMB & " MiB) для " & $sEngineName & ".")
		If _ShowVramContinueDialog($sEngineName, $iFree, $iTotal, $iUsed, $iNeedMB) Then
			_Log("Пользователь выбрал «Всё равно продолжить» при свободной VRAM " & $iFree & " MiB.")
			Return True
		EndIf
		_Log("Запуск " & $sEngineName & " отменён пользователем из-за нехватки свободной VRAM.")
		Return False
	EndIf

	Return True
EndFunc

; =========================================================
; АВТО-СКАЧИВАНИЕ МОДЕЛЕЙ ИЗ models\download.ini (curl.exe)
; =========================================================

Func _GetModelIniInfo($sModelPath, ByRef $sUrlOut, ByRef $sSizeGbOut, ByRef $sRoleOut, ByRef $iVramMinOut, ByRef $iThinkingOut)
	$sUrlOut = ""
	$sSizeGbOut = ""
	$sRoleOut = ""
	$iVramMinOut = 0
	$iThinkingOut = -1

	Local $sIni = $g_sDownloadIniFile
	If Not FileExists($sIni) Or $sModelPath = "" Then Return False

	Local $sFileName = StringRegExpReplace($sModelPath, "^.*\\", "")
	Local $sUrl = StringStripWS(IniRead($sIni, $sFileName, "url", ""), 3)
	If $sUrl = "" Then
		; Регистронезависимый поиск секции по имени файла
		Local $aSecs = IniReadSectionNames($sIni)
		If Not @error And IsArray($aSecs) Then
			For $i = 1 To $aSecs[0]
				If StringLower($aSecs[$i]) = StringLower($sFileName) Then
					$sFileName = $aSecs[$i]
					$sUrl = StringStripWS(IniRead($sIni, $sFileName, "url", ""), 3)
					ExitLoop
				EndIf
			Next
		EndIf
	EndIf
	If $sUrl = "" Then Return False

	$sUrlOut      = $sUrl
	$sSizeGbOut   = StringStripWS(IniRead($sIni, $sFileName, "size_gb", "?"), 3)
	$sRoleOut     = StringLower(StringStripWS(IniRead($sIni, $sFileName, "role", ""), 3))
	$iVramMinOut  = Int(Number(IniRead($sIni, $sFileName, "vram_min", "0")))
	$iThinkingOut = Int(Number(IniRead($sIni, $sFileName, "thinking", "0")))
	Return True
EndFunc

Func _IsThinkingModel($sModelPath)
	Local $sUrl = "", $sSize = "", $sRole = "", $iVram = 0, $iThink = -1
	If _GetModelIniInfo($sModelPath, $sUrl, $sSize, $sRole, $iVram, $iThink) And $iThink >= 0 Then
		Return ($iThink = 1)
	EndIf
	Local $sLow = StringLower(StringRegExpReplace($sModelPath, "^.*\\", ""))
	If StringRegExp($sLow, "(gemma[\-_]?4|qwen3|deepseek[\-_]?r1|qwq)") Then Return True
	Return False
EndFunc

Func _FindDefaultModelInIni($sRole, $fAvailVramGB = 8.0)
	Local $sIni = $g_sDownloadIniFile
	If Not FileExists($sIni) Then Return ""
	Local $aSecs = IniReadSectionNames($sIni)
	If @error Or Not IsArray($aSecs) Then Return ""

	Local $sBestFit = ""
	Local $iBestVram = -1
	Local $sSmallest = ""
	Local $iSmallVram = 9999

	For $i = 1 To $aSecs[0]
		Local $sSec = $aSecs[$i]
		Local $sR = StringLower(StringStripWS(IniRead($sIni, $sSec, "role", ""), 3))
		If $sR <> StringLower($sRole) Then ContinueLoop
		Local $iV = Int(Number(IniRead($sIni, $sSec, "vram_min", "8")))
		If $iV < $iSmallVram Then
			$iSmallVram = $iV
			$sSmallest = $sSec
		EndIf
		; Допуск +1.5 ГБ, чтобы карта на 16 ГБ (~15.4 ГБ свободно) попадала в профиль vram_min=16
		If $iV <= ($fAvailVramGB + 1.5) And $iV > $iBestVram Then
			$iBestVram = $iV
			$sBestFit = $sSec
		EndIf
	Next

	Return ($sBestFit <> "") ? $sBestFit : $sSmallest
EndFunc

Func _EnsureModelAvailable(ByRef $sModelPath, $sRole)
	$sModelPath = StringStripWS($sModelPath, 3)
	If $sModelPath <> "" And FileExists($sModelPath) Then Return True

	If Not FileExists($g_sDownloadIniFile) Then
		_Log("[Download] ВНИМАНИЕ: файл реестра моделей не найден: " & $g_sDownloadIniFile)
		Return False
	EndIf

	Local $iTotal = 0, $iUsed = 0, $iFree = 0
	Local $fVramGB = 8.0
	If _GetNvidiaVram($iTotal, $iUsed, $iFree) And $iFree > 0 Then
		$fVramGB = $iFree / 1024.0
	ElseIf $g_iDetectedVramMB > 0 Then
		$fVramGB = $g_iDetectedVramMB / 1024.0
	EndIf

	Local $sTargetPath = $sModelPath
	Local $sUrl = "", $sSizeGb = "", $sIniRole = "", $iVramMin = 0, $iThinking = 0
	Local $bFoundInIni = False

	If $sTargetPath <> "" Then
		$bFoundInIni = _GetModelIniInfo($sTargetPath, $sUrl, $sSizeGb, $sIniRole, $iVramMin, $iThinking)
		If Not $bFoundInIni Then
			_Log("[Download] Указанная модель не найдена на диске и отсутствует в download.ini (" & $sTargetPath & ") - подбор модели по умолчанию для роли " & $sRole & "...")
			$sTargetPath = ""
		EndIf
	EndIf

	If $sTargetPath = "" Then
		Local $sDefFile = _FindDefaultModelInIni($sRole, $fVramGB)
		If $sDefFile = "" Then
			_Log("[Download] ВНИМАНИЕ: в models\download.ini нет записей для роли " & $sRole & ".")
			Return False
		EndIf
		$sTargetPath = $g_sModelsDir & "\" & $sDefFile
		If FileExists($sTargetPath) Then
			$sModelPath = $sTargetPath
			_SaveSettings()
			_Log("Автоподхват модели (" & $sRole & ") из models\: " & $sDefFile)
			Return True
		EndIf
		$bFoundInIni = _GetModelIniInfo($sTargetPath, $sUrl, $sSizeGb, $sIniRole, $iVramMin, $iThinking)
	EndIf

	If Not $bFoundInIni Then Return False

	Local $sFileName = StringRegExpReplace($sTargetPath, "^.*\\", "")
	Local $iAns = MsgBox(4 + 32, "Загрузка модели (" & StringUpper($sRole) & ")", _
			"Модель " & $sFileName & " не найдена в папке models\." & @CRLF & @CRLF & _
			"Скачать (~" & $sSizeGb & " ГБ) с HuggingFace?" & @CRLF & _
			"Поддерживается докачка при обрыве связи (*.part).", 0, $hGUI)
	If $iAns <> 6 Then Return False

	DirCreate($g_sModelsDir)
	Local $sFinalPath = $g_sModelsDir & "\" & $sFileName
	Local $sPartPath  = $sFinalPath & ".part"

	Local $sCurlExe = @SystemDir & "\curl.exe"
	If Not FileExists($sCurlExe) Then $sCurlExe = "curl.exe"

	Local $sCmd = '"' & $sCurlExe & '" -L -C - --fail --retry 3 -o "' & $sPartPath & '" "' & $sUrl & '"'
	_Log("[Download] Старт загрузки " & $sFileName & " (~" & $sSizeGb & " ГБ): " & $sUrl)
	GUICtrlSetData($idLblStatus, "Загрузка модели " & $sFileName & " (~" & $sSizeGb & " ГБ)...")
	GUICtrlSetData($idProgress, 0)

	_PreventSleep(True)
	$g_iRunningPid = Run($sCmd, $g_sModelsDir, @SW_HIDE, $STDERR_MERGED)
	If $g_iRunningPid = 0 Then
		_PreventSleep(False)
		_Log("[Download] ОШИБКА: не удалось запустить curl.exe")
		MsgBox(16, "Загрузка модели", "Не удалось запустить системный curl.exe.", 0, $hGUI)
		Return False
	EndIf

	Local $hTimer = TimerInit()
	Local $iLastTick = TimerInit()
	Local $fExpectedBytes = Number(StringReplace($sSizeGb, ",", ".")) * 1073741824.0
	Local $bCancelled = False

	While ProcessExists($g_iRunningPid)
		Switch GUIGetMsg()
			Case $GUI_EVENT_CLOSE
				$bCancelled = True
				$g_bStopRequested = True
				RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
				_PreventSleep(False)
				_SaveSettings()
				Exit
			Case $idBtnStop
				$bCancelled = True
				$g_bStopRequested = True
				RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
				ExitLoop
		EndSwitch

		If TimerDiff($iLastTick) > 800 Then
			$iLastTick = TimerInit()
			Local $iCurBytes = FileExists($sPartPath) ? FileGetSize($sPartPath) : 0
			Local $fCurMB = $iCurBytes / 1048576.0
			Local $iPct = ($fExpectedBytes > 0) ? Int(($iCurBytes / $fExpectedBytes) * 100) : 0
			If $iPct > 99 Then $iPct = 99
			GUICtrlSetData($idProgress, $iPct)
			GUICtrlSetData($idLblStatus, "Загрузка " & $sFileName & ": " & StringFormat("%.0f", $fCurMB) & " МБ (" & $iPct & "%)")
			GUICtrlSetData($idLblTimer, "Прошло: " & _FormatDuration(Int(TimerDiff($hTimer) / 1000)))
		EndIf
		Sleep(40)
	WEnd

	$g_iRunningPid = 0
	_PreventSleep(False)

	If $bCancelled Then
		_Log("[Download] Загрузка прервана пользователем. Недокачанный файл оставлен для докачки: " & $sPartPath)
		Return False
	EndIf

	If FileExists($sPartPath) And FileGetSize($sPartPath) > 1048576 Then
		If FileMove($sPartPath, $sFinalPath, 1) Then
			$sModelPath = $sFinalPath
			_SaveSettings()
			GUICtrlSetData($idProgress, 100)
			_Log("[Download] Модель успешно загружена: " & $sFinalPath)
			Return True
		EndIf
	EndIf

	_Log("[Download] ОШИБКА: загрузка " & $sFileName & " не завершилась корректно. Проверьте интернет/прокси и ссылку в models\download.ini.")
	MsgBox(16, "Ошибка загрузки", "Не удалось скачать модель " & $sFileName & "." & @CRLF & "Проверьте соединение с HuggingFace и ссылки в models\download.ini.", 0, $hGUI)
	Return False
EndFunc

; =========================================================
; СЛОВАРНАЯ ЁФИКАЦИЯ (prompts\yo_dict.txt, без LLM)
; =========================================================

Func _EnsureYoDictLoaded()
	If IsObj($g_oYoDict) Then Return True
	$g_oYoDict = ObjCreate("Scripting.Dictionary")
	If Not IsObj($g_oYoDict) Then Return False
	If Not FileExists($g_sYoDictFile) Then Return False

	Local $sRaw = _ReadTextAutoEncoding($g_sYoDictFile)
	$sRaw = StringReplace(StringReplace($sRaw, @CRLF, @LF), @CR, @LF)
	Local $aLines = StringSplit($sRaw, @LF, 2)
	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Or StringLeft($sL, 1) = "#" Or StringLeft($sL, 1) = ";" Then ContinueLoop
		Local $iEq = StringInStr($sL, "=")
		If $iEq < 2 Then ContinueLoop
		Local $sK = StringLower(StringStripWS(StringLeft($sL, $iEq - 1), 3))
		Local $sV = StringLower(StringStripWS(StringMid($sL, $iEq + 1), 3))
		If $sK <> "" And $sV <> "" And Not $g_oYoDict.Exists($sK) Then
			$g_oYoDict.Add($sK, $sV)
		EndIf
	Next
	Return ($g_oYoDict.Count > 0)
EndFunc

Func _YoApplyCase($sOrig, $sYoLower)
	If StringUpper($sOrig) == $sOrig Then Return StringUpper($sYoLower)
	Local $sFirst = StringLeft($sOrig, 1)
	If StringUpper($sFirst) == $sFirst And Not (StringLower($sFirst) == $sFirst) Then
		Return StringUpper(StringLeft($sYoLower, 1)) & StringMid($sYoLower, 2)
	EndIf
	Return $sYoLower
EndFunc

Func _YoifyRussianText($sText)
	If $sText = "" Then Return ""
	If Not _EnsureYoDictLoaded() Then Return $sText

	Local $iLen = StringLen($sText)
	Local $sOut = ""
	Local $iPos = 1

	While $iPos <= $iLen
		Local $aTok = StringRegExp($sText, "(\[[^\]]*\]|<[^>]*>|[А-Яа-яЁё]+)", 1, $iPos)
		Local $iErr = @error
		Local $iEnd = @extended
		If $iErr Or Not IsArray($aTok) Or $iEnd <= $iPos Then
			$sOut &= StringMid($sText, $iPos)
			ExitLoop
		EndIf

		Local $sMatch = $aTok[0]
		Local $iStart = $iEnd - StringLen($sMatch)
		If $iStart > $iPos Then $sOut &= StringMid($sText, $iPos, $iStart - $iPos)

		Local $sFirstCh = StringLeft($sMatch, 1)
		If $sFirstCh = "[" Or $sFirstCh = "<" Then
			$sOut &= $sMatch
		Else
			Local $sLow = StringLower($sMatch)
			If StringInStr($sLow, "е") > 0 And StringInStr($sLow, "ё") = 0 And $g_oYoDict.Exists($sLow) Then
				$sOut &= _YoApplyCase($sMatch, $g_oYoDict.Item($sLow))
			Else
				$sOut &= $sMatch
			EndIf
		EndIf

		$iPos = $iEnd
	WEnd

	Return $sOut
EndFunc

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
	Local $bSkipDone = $g_bSkipDone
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

	If Not _EnsureModelAvailable($g_sDramaModel, "tts") Then
		_Log("ОШИБКА: не выбрана или не найдена модель Drama 3 (.gguf) - укажите путь в меню «Настройки...»")
		Return False
	EndIf
	Local $sModelPath = StringStripWS($g_sDramaModel, 3)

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

	If Not _CheckVramBeforeLaunch("Drama 3", $sModelPath, 4096) Then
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
	Local $aChapWavs[0]
	Local $sSafeName = IniRead($sProjDir & "\project.ini", "Project", "SafeName", "book")
	Local $iTotalWavs = $aWavs[0]

	For $i = 1 To $iTotalWavs
		If $g_bStopRequested Then Return
		Local $sChap = StringLeft($aWavs[$i], 2)
		If $sCurChap = "" Then $sCurChap = $sChap

		If $sChap <> $sCurChap Then
			Local $sOutChapMp3 = $sMp3Dir & "\" & $sSafeName & "_ch" & $sCurChap & ".mp3"
			If $g_bMusicMixEnable Then
				_Music_AssembleChapterWithBg($sFfmpeg, $sWavDir, $sOutChapMp3, $sConcatText, $aChapWavs, $sProjDir)
			Else
				_RunFfmpegConcat($sFfmpeg, $sWavDir, $sOutChapMp3, $sConcatText)
			EndIf
			$sCurChap = $sChap
			$sConcatText = ""
			Dim $aChapWavs[0]
			GUICtrlSetData($idProgress, Round(($i / $iTotalWavs) * 100))
		EndIf

		$sConcatText &= "file '" & StringReplace($sWavDir & "\" & $aWavs[$i], "\", "/") & "'" & @CRLF
		_ArrayAdd($aChapWavs, $aWavs[$i])
	Next

	If $sConcatText <> "" And Not $g_bStopRequested Then
		Local $sOutChapLast = $sMp3Dir & "\" & $sSafeName & "_ch" & $sCurChap & ".mp3"
		If $g_bMusicMixEnable Then
			_Music_AssembleChapterWithBg($sFfmpeg, $sWavDir, $sOutChapLast, $sConcatText, $aChapWavs, $sProjDir)
		Else
			_RunFfmpegConcat($sFfmpeg, $sWavDir, $sOutChapLast, $sConcatText)
		EndIf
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

				If $iCScore >= $g_iQcSuspThreshold Then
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
		ElseIf $iTotalScore >= $g_iQcSuspThreshold Then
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

		If $iTotalScore >= $g_iQcSuspThreshold Then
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
		_WriteUtf8NoBom($sSuspFile, ($sSuspOut <> "") ? $sSuspOut : "Подозрительных файлов (score >= " & $g_iQcSuspThreshold & ") не обнаружено.")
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
	Local $hDlg = GUICreate("Разбор отчета QC - " & StringRegExpReplace($sProjDir, "^.*\\", ""), _S(860), _S(540), -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU), -1, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
	GUISetBkColor($g_iClrSandBg, $hDlg)
	GUISetFont(9, 400, 0, "Segoe UI")

	Local $idChkOnlySusp = GUICtrlCreateCheckbox("Только подозрительные (score 50+)", _S(12), _S(10), _S(240), _S(20))
	GUICtrlSetBkColor($idChkOnlySusp, $g_iClrSandBg)
	GUICtrlSetColor($idChkOnlySusp, $g_iClrSandText)
	GUICtrlSetState($idChkOnlySusp, $GUI_CHECKED)
	Local $idLblQcSum = GUICtrlCreateLabel("Всего: " & UBound($aRows) & "  |  BAD (80+): " & $iBadAll & "  |  REVIEW (50+): " & $iRevAll & "  |  OK: " & $iOkAll, _S(268), _S(12), _S(580), _S(18))
	GUICtrlSetBkColor($idLblQcSum, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLblQcSum, $g_iClrSandText)
	GUICtrlSetFont($idLblQcSum, 9, 600, 0, "Segoe UI")

	Local $idLV = GUICtrlCreateListView("Файл|Балл|Статус|Причины|Эталон / Whisper", _S(12), _S(36), _S(836), _S(256), _
			BitOR($LVS_REPORT, $LVS_SINGLESEL, $LVS_SHOWSELALWAYS))
	GUICtrlSetBkColor($idLV, $g_iClrSandInput)
	GUICtrlSetColor($idLV, $g_iClrSandText)
	_GUICtrlListView_SetExtendedListViewStyle($idLV, BitOR($LVS_EX_FULLROWSELECT, $LVS_EX_GRIDLINES))
	_GUICtrlListView_SetColumnWidth($idLV, 0, _S(95))
	_GUICtrlListView_SetColumnWidth($idLV, 1, _S(48))
	_GUICtrlListView_SetColumnWidth($idLV, 2, _S(72))
	_GUICtrlListView_SetColumnWidth($idLV, 3, _S(165))
	_GUICtrlListView_SetColumnWidth($idLV, 4, _S(434))

	Local $idLblRef = GUICtrlCreateLabel("Эталон (очищенный):", _S(12), _S(300), _S(412), _S(18))
	GUICtrlSetBkColor($idLblRef, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLblRef, $g_iClrSandText)
	Local $idEditRef = GUICtrlCreateEdit("", _S(12), _S(320), _S(412), _S(164), BitOR($ES_READONLY, $WS_VSCROLL, $ES_MULTILINE))
	GUICtrlSetBkColor($idEditRef, $g_iClrSandInput)
	GUICtrlSetColor($idEditRef, $g_iClrSandText)
	GUICtrlSetFont($idEditRef, 9, 400, 0, "Segoe UI")

	Local $idLblAsr = GUICtrlCreateLabel("Распознано Whisper:", _S(436), _S(300), _S(412), _S(18))
	GUICtrlSetBkColor($idLblAsr, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLblAsr, $g_iClrSandText)
	Local $idEditAsr = GUICtrlCreateEdit("", _S(436), _S(320), _S(412), _S(164), BitOR($ES_READONLY, $WS_VSCROLL, $ES_MULTILINE))
	GUICtrlSetBkColor($idEditAsr, $g_iClrSandInput)
	GUICtrlSetColor($idEditAsr, $g_iClrSandText)
	GUICtrlSetFont($idEditAsr, 9, 400, 0, "Segoe UI")

	Local $idBtnPlay    = GUICtrlCreateButton("Прослушать", _S(12), _S(496), _S(120), _S(32))
	Local $idBtnDelOne  = GUICtrlCreateButton("Удалить WAV", _S(140), _S(496), _S(120), _S(32))
	Local $idBtnDelBad  = GUICtrlCreateButton("Удалить все BAD (80+)", _S(268), _S(496), _S(170), _S(32))
	Local $idBtnOpenCsv = GUICtrlCreateButton("Открыть CSV", _S(446), _S(496), _S(110), _S(32))
	Local $idBtnClose   = GUICtrlCreateButton("Закрыть", _S(752), _S(496), _S(96), _S(32))
	Local $aQcBtns[5] = [$idBtnPlay, $idBtnDelOne, $idBtnDelBad, $idBtnOpenCsv, $idBtnClose]
	For $b = 0 To 4
		GUICtrlSetBkColor($aQcBtns[$b], $g_iClrSandBtn)
		GUICtrlSetColor($aQcBtns[$b], $g_iClrSandText)
		GUICtrlSetFont($aQcBtns[$b], 9, 600, 0, "Segoe UI")
	Next
	GUICtrlSetBkColor($idBtnDelBad, $g_iClrSandBtnStop)
	GUICtrlSetFont($idBtnPlay, 9, 700, 0, "Segoe UI")
	GUICtrlSetTip($idChkOnlySusp, "Показывать только подозрительные файлы с баллом выше порога QC")
	GUICtrlSetTip($idLV,          "Список проверенных WAV-кусков с баллами и причинами брака")
	GUICtrlSetTip($idEditRef,     "Исходный эталонный текст выбранного куска")
	GUICtrlSetTip($idEditAsr,     "Текст, распознанный Whisper из сгенерированного WAV")
	GUICtrlSetTip($idBtnPlay,     "Прослушать выбранный WAV-файл для ручной проверки")
	GUICtrlSetTip($idBtnDelOne,   "Удалить выбранный бракованный WAV (при следующей озвучке перегенерируется)")
	GUICtrlSetTip($idBtnDelBad,   "Массово удалить все WAV-файлы со статусом BAD (80+)")
	GUICtrlSetTip($idBtnOpenCsv,  "Открыть полный отчёт qc_report.csv во внешней программе")
	GUICtrlSetTip($idBtnClose,    "Закрыть окно разбора отчёта QC")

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
		If $bOnlySusp And $iScore < $g_iQcSuspThreshold Then ContinueLoop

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
