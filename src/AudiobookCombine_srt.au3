; =========================================================
; AudiobookCombine v16 - Модуль субтитров (.srt), ASR, фильтрации, озвучки и сведения
; - Автономное создание .srt через CrispASR + Silero VAD (без -falign / -am)
; - Пост-чек таймингов, зацикливаний и контроль trans_<lang>.tsv
; - Анализ пола и эмоций через Qwen2.5-Omni + mmproj (безъякорный промпт)
; - Пакетный перевод через LLM (с сохранением буквы «ё»)
; - Пред-озвучный фильтр на лету (pron_cache.tsv, правило 4 симв., .srt не меняется)
; - Двуголосая озвучка Drama 3 с режиссёрскими тегами (без male, дефис до [...])
; - Синхронизация (atempo <= 1.4, стоп после 3 сдвигов) -> dub_track.wav
; - Сведение (даунмикс 5.1/7.1, 2-pass LUFS, дакинг/задержка из settings.ini, лимитер) + ремукс _ru + субтитры
; Подключается через #include "AudiobookCombine_srt.au3"
; =========================================================
#include-once

; =========================================================
; 1. ВЫБОР ФАЙЛОВ, МЕТАДАННЫЕ ПРОЕКТА И ВЫПАДАЮЩЕЕ МЕНЮ «ФАЙЛЫ»
; =========================================================

Func _SrtBrowseSrt()
	Local $sCur = StringStripWS(GUICtrlRead($idInSrt), 3)
	Local $sInitDir = ($sCur <> "" And FileExists($sCur)) ? StringRegExpReplace($sCur, "\\[^\\]+$", "") : $g_sBaseDir

	Local $sFile = FileOpenDialog("Выберите файл субтитров (.srt)", $sInitDir, "Субтитры (*.srt)|Все файлы (*.*)", 1)
	If @error Or $sFile = "" Then Return

	GUICtrlSetData($idInSrt, $sFile)
	_Log("[SRT] Выбраны субтитры: " & $sFile)

	Local $sAutoVideo = _SrtFindMatchingVideo($sFile)
	If $sAutoVideo <> "" Then
		GUICtrlSetData($idInVideo, $sAutoVideo)
		_Log("[SRT] Автоподхват видео: " & $sAutoVideo)
	EndIf

	Local $sProjDir = _SrtGetProjDir($sFile, GUICtrlRead($idInVideo))
	_SrtSaveProjectMeta($sProjDir, $sFile, "", GUICtrlRead($idInVideo), GUICtrlRead($idCmbSrtLang), "", "")
	_SaveSettings()
EndFunc

Func _SrtBrowseVideo()
	Local $sCur = StringStripWS(GUICtrlRead($idInVideo), 3)
	Local $sInitDir = ($sCur <> "" And FileExists($sCur)) ? StringRegExpReplace($sCur, "\\[^\\]+$", "") : $g_sBaseDir

	Local $sFile = FileOpenDialog("Выберите видеофайл", $sInitDir, "Видео (*.mkv;*.mp4;*.avi;*.mov;*.webm)|Все файлы (*.*)", 1)
	If @error Or $sFile = "" Then Return

	GUICtrlSetData($idInVideo, $sFile)
	_Log("[SRT] Выбрано видео: " & $sFile)

	Local $sVidDir  = StringRegExpReplace($sFile, "\\[^\\]+$", "")
	Local $sVidStem = StringRegExpReplace(StringRegExpReplace($sFile, "^.*\\", ""), "\.[^\.]+$", "")
	Local $sCurSrt  = StringStripWS(GUICtrlRead($idInSrt), 3)

	Local $bKeepCur = False
	If $sCurSrt <> "" And FileExists($sCurSrt) Then
		Local $sSrtDir  = StringRegExpReplace($sCurSrt, "\\[^\\]+$", "")
		Local $sSrtStem = StringRegExpReplace(StringRegExpReplace($sCurSrt, "^.*\\", ""), "(?i)\.srt$", "")
		If StringLower($sSrtDir) = StringLower($sVidDir) And StringLeft(StringLower($sSrtStem), StringLen($sVidStem)) = StringLower($sVidStem) Then
			$bKeepCur = True
		EndIf
	EndIf

	If Not $bKeepCur Then
		Local $sAutoSrt = ""
		If FileExists($sVidDir & "\" & $sVidStem & "_ru.srt") Then
			$sAutoSrt = $sVidDir & "\" & $sVidStem & "_ru.srt"
		ElseIf FileExists($sVidDir & "\" & $sVidStem & ".srt") Then
			$sAutoSrt = $sVidDir & "\" & $sVidStem & ".srt"
		EndIf

		GUICtrlSetData($idInSrt, $sAutoSrt)
		If $sAutoSrt <> "" Then
			_Log("[SRT] Автоматически подхвачены субтитры: " & $sAutoSrt)
		ElseIf $sCurSrt <> "" Then
			_Log("[SRT] Поле субтитров очищено (для нового видео .srt ещё не найден).")
		EndIf
	EndIf

	Local $sSrtNow = StringStripWS(GUICtrlRead($idInSrt), 3)
	Local $sProjDir = _SrtGetProjDir($sSrtNow, $sFile)
	_SrtSaveProjectMeta($sProjDir, $sSrtNow, "", $sFile, GUICtrlRead($idCmbSrtLang), "", "")
	_SaveSettings()
EndFunc

Func _SrtFindMatchingVideo($sSrtPath)
	Local $sDir  = StringRegExpReplace($sSrtPath, "\\[^\\]+$", "")
	Local $sName = StringRegExpReplace($sSrtPath, "^.*\\", "")
	Local $sStem = StringRegExpReplace($sName, "(?i)\.srt$", "")
	Local $sBaseStem = StringRegExpReplace($sStem, "(?i)[\.\-_](kr|ko|en|ru|tt|kk|ka|hy|jp|ja|zh)(?:_[\w]+)?$", "")

	Local $aExts = [".mkv", ".mp4", ".avi", ".mov", ".webm"]
	For $i = 0 To UBound($aExts) - 1
		If FileExists($sDir & "\" & $sStem & $aExts[$i]) Then Return $sDir & "\" & $sStem & $aExts[$i]
		If $sBaseStem <> $sStem And FileExists($sDir & "\" & $sBaseStem & $aExts[$i]) Then Return $sDir & "\" & $sBaseStem & $aExts[$i]
	Next
	Return ""
EndFunc

Func _SrtSaveProjectMeta($sProjDir, $sSrcSrt = "", $sTrSrt = "", $sVidPath = "", $sLangUi = "", $sAsrLang = "", $sMixedVid = "")
	If $sProjDir = "" Then Return
	DirCreate($sProjDir)
	Local $sIni = $sProjDir & "\srt_project.ini"

	Local $sTitle = IniRead($sIni, "SRT", "Title", "")
	If $sTitle = "" Then
		Local $sRef = ($sVidPath <> "") ? $sVidPath : (($sSrcSrt <> "") ? $sSrcSrt : $sProjDir)
		$sTitle = StringRegExpReplace(StringRegExpReplace($sRef, "^.*\\", ""), "(?i)\.(mkv|mp4|avi|mov|webm|srt)$", "")
		If StringLeft(StringLower($sTitle), 4) = "srt_" Then $sTitle = StringTrimLeft($sTitle, 4)
		IniWrite($sIni, "SRT", "Title", $sTitle)
	EndIf

	If $sSrcSrt <> "" Then
		Local $sExistingSrc = IniRead($sIni, "SRT", "SourceSrt", "")
		If $sExistingSrc = "" Or $sTrSrt = "" Then IniWrite($sIni, "SRT", "SourceSrt", $sSrcSrt)
	EndIf
	If $sTrSrt <> "" Then IniWrite($sIni, "SRT", "TranslatedSrt", $sTrSrt)
	If $sVidPath <> "" Then IniWrite($sIni, "SRT", "VideoFile", $sVidPath)
	If $sLangUi <> "" Then IniWrite($sIni, "SRT", "Lang", $sLangUi)
	If $sAsrLang <> "" Then IniWrite($sIni, "SRT", "AsrLang", $sAsrLang)
	If $sMixedVid <> "" Then IniWrite($sIni, "SRT", "MixedVideo", $sMixedVid)
EndFunc

Func _SrtShowFilesMenu()
	Local $sSrtPath = StringStripWS(GUICtrlRead($idInSrt), 3)
	Local $sVidPath = StringStripWS(GUICtrlRead($idInVideo), 3)
	Local $sLangUi  = StringStripWS(GUICtrlRead($idCmbSrtLang), 3)
	If $sLangUi = "" Then $sLangUi = "Русский"

	Local $sLangSuffix = "", $sLangEng = ""
	_SrtGetLangInfo($sLangUi, $sLangSuffix, $sLangEng)

	Local $sProjDir = ""
	If $sSrtPath <> "" Or $sVidPath <> "" Then
		$sProjDir = _SrtGetProjDir($sSrtPath, $sVidPath)
	EndIf

	Local $sIni = ($sProjDir <> "") ? ($sProjDir & "\srt_project.ini") : ""
	Local $sSrcSrt = ($sIni <> "" And FileExists($sIni)) ? IniRead($sIni, "SRT", "SourceSrt", "") : ""
	Local $sTrSrt  = ($sIni <> "" And FileExists($sIni)) ? IniRead($sIni, "SRT", "TranslatedSrt", "") : ""

	If $sSrcSrt = "" And $sSrtPath <> "" And FileExists($sSrtPath) Then $sSrcSrt = $sSrtPath
	If $sTrSrt = "" And $sSrtPath <> "" Then
		Local $sCandTr = StringRegExpReplace($sSrtPath, "(?i)\.srt$", "") & "_" & $sLangSuffix & ".srt"
		If FileExists($sCandTr) Then $sTrSrt = $sCandTr
	EndIf
	Local $sTsvPath   = ($sProjDir <> "") ? ($sProjDir & "\trans_" & $sLangSuffix & ".tsv") : ""
	Local $sGlossPath = ($sProjDir <> "") ? ($sProjDir & "\glossary.txt") : ""
	Local $sPrefPath  = ($sProjDir <> "") ? ($sProjDir & "\preflight_report.txt") : ""

	Local $aMenu = DllCall("user32.dll", "handle", "CreatePopupMenu")
	If @error Or $aMenu[0] = 0 Then Return
	Local $hMenu = $aMenu[0]

	Local Const $MF_STRING = 0x0000
	Local Const $MF_GRAYED = 0x0001
	Local Const $MF_SEPARATOR = 0x0800

	Local $iFlgSrc   = ($sSrcSrt <> "" And FileExists($sSrcSrt)) ? $MF_STRING : $MF_GRAYED
	Local $iFlgTr    = ($sTrSrt <> "" And FileExists($sTrSrt)) ? $MF_STRING : $MF_GRAYED
	Local $iFlgTsv   = ($sTsvPath <> "" And FileExists($sTsvPath)) ? $MF_STRING : $MF_GRAYED
	Local $iFlgGloss = ($sGlossPath <> "" And FileExists($sGlossPath)) ? $MF_STRING : $MF_GRAYED
	Local $iFlgPref  = ($sPrefPath <> "" And FileExists($sPrefPath)) ? $MF_STRING : $MF_GRAYED
	Local $iFlgDir   = ($sProjDir <> "" And FileExists($sProjDir)) ? $MF_STRING : $MF_GRAYED

	DllCall("user32.dll", "bool", "AppendMenuW", "handle", $hMenu, "uint", $iFlgSrc,   "uint_ptr", 101, "wstr", "Исходный .srt")
	DllCall("user32.dll", "bool", "AppendMenuW", "handle", $hMenu, "uint", $iFlgTr,    "uint_ptr", 102, "wstr", "Переведённый .srt")
	DllCall("user32.dll", "bool", "AppendMenuW", "handle", $hMenu, "uint", $iFlgTsv,   "uint_ptr", 103, "wstr", "Таблица trans_" & $sLangSuffix & ".tsv")
	DllCall("user32.dll", "bool", "AppendMenuW", "handle", $hMenu, "uint", $iFlgGloss, "uint_ptr", 105, "wstr", "Глоссарий (glossary.txt)")
	DllCall("user32.dll", "bool", "AppendMenuW", "handle", $hMenu, "uint", $iFlgPref,  "uint_ptr", 106, "wstr", "Отчёт preflight_report.txt")
	DllCall("user32.dll", "bool", "AppendMenuW", "handle", $hMenu, "uint", $MF_SEPARATOR, "uint_ptr", 0, "wstr", "")
	DllCall("user32.dll", "bool", "AppendMenuW", "handle", $hMenu, "uint", $iFlgDir,   "uint_ptr", 104, "wstr", "Папка проекта SRT")

	Local $tRect = _WinAPI_GetWindowRect(GUICtrlGetHandle($idBtnSrtFiles))
	Local $iX = DllStructGetData($tRect, "Left")
	Local $iY = DllStructGetData($tRect, "Bottom")

	; TPM_RETURNCMD (0x0100) | TPM_LEFTALIGN (0x0000) | TPM_TOPALIGN (0x0000)
	Local $aCmd = DllCall("user32.dll", "int", "TrackPopupMenu", "handle", $hMenu, "uint", 0x0100, "int", $iX, "int", $iY, "int", 0, "hwnd", $hGUI, "ptr", 0)
	DllCall("user32.dll", "bool", "DestroyMenu", "handle", $hMenu)

	If @error Or $aCmd[0] = 0 Then Return
	Switch $aCmd[0]
		Case 101
			ShellExecute($sSrcSrt)
		Case 102
			ShellExecute($sTrSrt)
		Case 103
			ShellExecute($sTsvPath)
		Case 104
			ShellExecute($sProjDir)
		Case 105
			ShellExecute($sGlossPath)
		Case 106
			ShellExecute($sPrefPath)
	EndSwitch
EndFunc

; =========================================================
; 2. ПАРСИНГ, ОЧИСТКА, ПОСТ-ЧЕК И КОНТРОЛЬ TRANS_<LANG>.TSV
; =========================================================

Func _SrtTimeToMs($sTime)
	Local $aM = StringRegExp(StringStripWS($sTime, 3), "^(\d+):(\d+):(\d+)[,\.](\d+)$", 1)
	If @error Or Not IsArray($aM) Then Return 0
	Local $iH  = Int($aM[0])
	Local $iM  = Int($aM[1])
	Local $iS  = Int($aM[2])
	Local $sMs = StringLeft($aM[3] & "000", 3)
	Return (($iH * 3600 + $iM * 60 + $iS) * 1000) + Int($sMs)
EndFunc

Func _SrtMsToTime($iMs)
	If $iMs < 0 Then $iMs = 0
	Local $iH  = Int($iMs / 3600000)
	Local $iRem = Mod($iMs, 3600000)
	Local $iM  = Int($iRem / 60000)
	$iRem = Mod($iRem, 60000)
	Local $iS  = Int($iRem / 1000)
	Local $iMSec = Mod($iRem, 1000)
	Return StringFormat("%02d:%02d:%02d,%03d", $iH, $iM, $iS, $iMSec)
EndFunc

; Очистка текста субтитров: HTML/ASS теги, (speaker N), [speaker N], ремарки (...), [...], ноты
Func _SrtCleanSubtitleText($sRaw)
	$sRaw = StringReplace($sRaw, @CRLF, @LF)
	$sRaw = StringReplace($sRaw, @CR, @LF)
	$sRaw = StringReplace($sRaw, ChrW(0x00A0), " ")

	Local $aLines = StringSplit($sRaw, @LF, 2)
	Local $sOut = ""

	For $i = 0 To UBound($aLines) - 1
		Local $sL = $aLines[$i]
		; 1. Убираем HTML-теги (<i>, <b>, <font ...>) и ASS-теги ({\an8})
		$sL = StringRegExpReplace($sL, "<[^>]+>", "")
		$sL = StringRegExpReplace($sL, "\{\\[^\}]*\}", "")
		; 2. Убираем музыкальные символы
		$sL = StringReplace($sL, ChrW(0x266A), "")
		$sL = StringReplace($sL, ChrW(0x266B), "")
		; 3. Убираем служебные метки диктора: (speaker 0), (speaker 2), [speaker 1], Speaker 2:
		$sL = StringRegExpReplace($sL, "(?i)\(\s*speaker\s*\d*\s*\)\s*", "")
		$sL = StringRegExpReplace($sL, "(?i)\[\s*speaker\s*\d*\s*\]\s*", "")
		$sL = StringRegExpReplace($sL, "(?i)^\s*speaker\s*\d+\s*:\s*", "")
		; 4. Убираем ремарки и SDH-метки в круглых и квадратных скобках (музыка), (смех), [laughter]
		$sL = StringRegExpReplace($sL, "\([^\)]*\)", "")
		$sL = StringRegExpReplace($sL, "\[[^\]]*\]", "")
		; 5. Нормализуем длинные/средние тире в обычный дефис
		$sL = StringReplace($sL, ChrW(0x2014), "-")
		$sL = StringReplace($sL, ChrW(0x2013), "-")
		$sL = StringRegExpReplace($sL, "[ \t]{2,}", " ")
		$sL = StringStripWS($sL, 3)

		; Если осталась только пунктуация/дефисы без букв и цифр - пропускаем строку
		If $sL = "" Then ContinueLoop
		Local $sAlphaChk = StringRegExpReplace($sL, '[\s\-\.,!\?;:\x22\x27«»…\(\)\[\]\{\}\/\\\*~_=\+\|]+', "")
		If $sAlphaChk = "" Then ContinueLoop
		; Аккуратный формат ведущего дефиса диалога "- Текст"
		If StringRegExp($sL, "^\-\s*\S") Then
			$sL = "- " & StringStripWS(StringRegExpReplace($sL, "^\-+\s*", ""), 3)
		EndIf

		If $sOut <> "" Then $sOut &= @LF
		$sOut &= $sL
	Next

	Return $sOut
EndFunc

; Парсит .srt в 2D массив [i][6]:
; [0]=Index, [1]=StartMs, [2]=EndMs, [3]=TimeLine, [4]=RawText, [5]=CleanText
Func _SrtParseFile($sSrtPath)
	Local $aBlocks[0][6]
	Local $sRaw = _ReadTextAutoEncoding($sSrtPath)
	If $sRaw = "" Then Return $aBlocks

	$sRaw = StringReplace($sRaw, @CRLF, @LF)
	$sRaw = StringReplace($sRaw, @CR, @LF)
	Local $aLines = StringSplit($sRaw, @LF, 2)
	Local $iN = UBound($aLines)
	Local $i = 0

	While $i < $iN
		Local $sLine = StringStripWS($aLines[$i], 3)
		If $sLine = "" Then
			$i += 1
			ContinueLoop
		EndIf

		Local $sIdxStr = ""
		Local $sTimeStr = ""
		If StringRegExp($sLine, "^\d+$") And ($i + 1 < $iN) And StringInStr($aLines[$i + 1], "-->") > 0 Then
			$sIdxStr = $sLine
			$sTimeStr = StringStripWS($aLines[$i + 1], 3)
			$i += 2
		ElseIf StringInStr($sLine, "-->") > 0 Then
			$sIdxStr = String(UBound($aBlocks) + 1)
			$sTimeStr = $sLine
			$i += 1
		Else
			$i += 1
			ContinueLoop
		EndIf

		Local $aT = StringRegExp($sTimeStr, "(\d+:\d+:\d+[,\.]\d+)\s*-->\s*(\d+:\d+:\d+[,\.]\d+)", 1)
		If @error Or Not IsArray($aT) Then ContinueLoop

		Local $iStartMs = _SrtTimeToMs($aT[0])
		Local $iEndMs   = _SrtTimeToMs($aT[1])

		Local $sTextRaw = ""
		While $i < $iN
			Local $sTL = $aLines[$i]
			If StringStripWS($sTL, 3) = "" Then
				$i += 1
				ExitLoop
			EndIf
			If $sTextRaw <> "" Then $sTextRaw &= @LF
			$sTextRaw &= StringStripWS($sTL, 3)
			$i += 1
		WEnd

		Local $iRow = UBound($aBlocks)
		ReDim $aBlocks[$iRow + 1][6]
		$aBlocks[$iRow][0] = $sIdxStr
		$aBlocks[$iRow][1] = $iStartMs
		$aBlocks[$iRow][2] = $iEndMs
		$aBlocks[$iRow][3] = _SrtMsToTime($iStartMs) & " --> " & _SrtMsToTime($iEndMs)
		$aBlocks[$iRow][4] = $sTextRaw
		$aBlocks[$iRow][5] = _SrtCleanSubtitleText($sTextRaw)
	WEnd

	Return $aBlocks
EndFunc

; Пост-чек .srt: разводка стыков end >= start (зазор 25 мс), нулевые/отрицательные интервалы, пустые блоки и зацикливания
Func _SrtPostCheckFile($sSrtPath)
	If Not FileExists($sSrtPath) Then Return False
	Local $aBlocks = _SrtParseFile($sSrtPath)
	Local $iN = UBound($aBlocks)
	If $iN = 0 Then
		_Log("[SRT-Check] ВНИМАНИЕ: файл пуст или не распарсен: " & $sSrtPath)
		Return False
	EndIf

	Local $aKeep[0][4] ; [0]=StartMs, [1]=EndMs, [2]=CleanText, [3]=OrigIdx
	Local $iEmptyCnt = 0
	Local $iBadDurCnt = 0
	Local $iOverlapCnt = 0
	Local $iLoopGroups = 0

	For $i = 0 To $iN - 1
		Local $sClean = StringStripWS($aBlocks[$i][5], 3)
		If $sClean = "" Then
			$iEmptyCnt += 1
			ContinueLoop
		EndIf

		Local $iS = Number($aBlocks[$i][1])
		Local $iE = Number($aBlocks[$i][2])
		If $iE <= $iS Then
			$iBadDurCnt += 1
			$iE = $iS + 500
		EndIf

		Local $iR = UBound($aKeep)
		ReDim $aKeep[$iR + 1][4]
		$aKeep[$iR][0] = $iS
		$aKeep[$iR][1] = $iE
		$aKeep[$iR][2] = $sClean
		$aKeep[$iR][3] = $aBlocks[$i][0]
	Next

	Local $iK = UBound($aKeep)
	If $iK = 0 Then
		_Log("[SRT-Check] ВНИМАНИЕ: после удаления пустых блоков субтитров не осталось.")
		Return False
	EndIf

	; Разводим стыки end >= nextStart с зазором $g_iSrtTimingGapMs (25 мс)
	For $i = 0 To $iK - 2
		Local $iCurS = $aKeep[$i][0]
		Local $iCurE = $aKeep[$i][1]
		Local $iNextS = $aKeep[$i + 1][0]
		If $iCurE >= $iNextS Then
			$iOverlapCnt += 1
			Local $iNewE = $iNextS - $g_iSrtTimingGapMs
			If $iNewE <= ($iCurS + 150) Then
				$iNewE = $iCurS + 150
				If $aKeep[$i + 1][0] < ($iNewE + $g_iSrtTimingGapMs) Then
					$aKeep[$i + 1][0] = $iNewE + $g_iSrtTimingGapMs
					If $aKeep[$i + 1][1] <= $aKeep[$i + 1][0] Then $aKeep[$i + 1][1] = $aKeep[$i + 1][0] + 400
				EndIf
			EndIf
			$aKeep[$i][1] = $iNewE
		EndIf
	Next

	; Детектор зацикливания коротких одинаковых реплик на шуме/тишине (3+ подряд)
	Local $sPrevNorm = ""
	Local $iRunStart = 0
	Local $iRunLen = 0
	For $i = 0 To $iK - 1
		Local $sNorm = StringLower(StringStripWS(StringRegExpReplace($aKeep[$i][2], "[\s\.,!\?;:\-\x22\x27]+", " "), 3))
		Local $iDurMs = $aKeep[$i][1] - $aKeep[$i][0]
		Local $bShort = (StringLen($sNorm) <= 28 Or $iDurMs <= 2500)

		If $bShort And $sNorm <> "" And $sNorm = $sPrevNorm Then
			$iRunLen += 1
		Else
			If $iRunLen >= 3 Then
				$iLoopGroups += 1
				_Log('[SRT-Check] Зацикливание (блоки #' & ($iRunStart + 1) & '..#' & $i & ', ' & $iRunLen & 'x): "' & $sPrevNorm & '"')
			EndIf
			$sPrevNorm = $bShort ? $sNorm : ""
			$iRunStart = $i
			$iRunLen = $bShort ? 1 : 0
		EndIf
	Next
	If $iRunLen >= 3 Then
		$iLoopGroups += 1
		_Log('[SRT-Check] Зацикливание (блоки #' & ($iRunStart + 1) & '..#' & $iK & ', ' & $iRunLen & 'x): "' & $sPrevNorm & '"')
	EndIf

	; Перезаписываем очищенный .srt, только если были исправления таймингов или пустых блоков
	If $iEmptyCnt > 0 Or $iBadDurCnt > 0 Or $iOverlapCnt > 0 Then
		Local $sOut = ""
		For $i = 0 To $iK - 1
			$sOut &= ($i + 1) & @CRLF & _SrtMsToTime($aKeep[$i][0]) & " --> " & _SrtMsToTime($aKeep[$i][1]) & @CRLF & _
					StringReplace($aKeep[$i][2], @LF, @CRLF) & @CRLF & @CRLF
		Next
		_WriteUtf8NoBom($sSrtPath, $sOut)
	EndIf

	_Log("[SRT-Check] Итог: блоков " & $iK & " | пустых удалено: " & $iEmptyCnt & " | битых интервалов исправлено: " & $iBadDurCnt & " | стыков разведено (" & $g_iSrtTimingGapMs & " мс): " & $iOverlapCnt & " | циклов: " & $iLoopGroups)
	Return True
EndFunc

; Контроль таблицы trans_<lang>.tsv: смешанные токены внутри слова, диакритика, чужие алфавиты (чистая английская латиница не ошибка)
Func _SrtCheckTransTsv($sTransTsv, $sLangSuffix)
	If Not FileExists($sTransTsv) Then Return
	Local $sRaw = _ReadTextAutoEncoding($sTransTsv)
	$sRaw = StringReplace(StringReplace($sRaw, @CRLF, @LF), @CR, @LF)
	Local $aLines = StringSplit($sRaw, @LF, 2)

	Local $iMixedCnt = 0, $iDiacCnt = 0, $iForeignCnt = 0
	Local $sMixedSample = "", $sDiacSample = "", $sForeignSample = ""

	For $i = 0 To UBound($aLines) - 1
		Local $sL = $aLines[$i]
		If $sL = "" Then ContinueLoop
		Local $iTab = StringInStr($sL, @TAB)
		If $iTab < 2 Then ContinueLoop
		Local $iBlkNo = Int(StringLeft($sL, $iTab - 1)) + 1
		Local $sTxt = StringReplace(StringMid($sL, $iTab + 1), "\n", " ")

		; 1. Смешанные токены внутри одного слова (кириллица + латиница в одном слове)
		Local $aMixed = StringRegExp($sTxt, "(?:[А-Яа-яЁё]+[A-Za-z]+|[A-Za-z]+[А-Яа-яЁё]+)[А-Яа-яЁёA-Za-z]*", 3)
		If IsArray($aMixed) Then
			$iMixedCnt += 1
			If $iMixedCnt <= 5 Then $sMixedSample &= ($sMixedSample <> "" ? ", " : "") & "#" & $iBlkNo & "(" & $aMixed[0] & ")"
		EndIf

		; 2. Латинская/комбинирующая диакритика (для русского перевода)
		If $sLangSuffix = "ru" And StringRegExp($sTxt, "[\x{00C0}-\x{024F}\x{0300}-\x{036F}\x{1E00}-\x{1EFF}]") Then
			$iDiacCnt += 1
			If $iDiacCnt <= 5 Then $sDiacSample &= ($sDiacSample <> "" ? ", " : "") & "#" & $iBlkNo
		EndIf

		; 3. Чужие непереведённые алфавиты (CJK, Hangul, Kana, арабский, иврит, тайский, деванагари, греческий и др.)
		If StringRegExp($sTxt, "[\x{0370}-\x{03FF}\x{0590}-\x{06FF}\x{0900}-\x{0E7F}\x{1100}-\x{11FF}\x{2E80}-\x{9FFF}\x{AC00}-\x{D7AF}\x{F900}-\x{FAFF}]") Then
			$iForeignCnt += 1
			If $iForeignCnt <= 5 Then $sForeignSample &= ($sForeignSample <> "" ? ", " : "") & "#" & $iBlkNo
		EndIf
	Next

	If $iMixedCnt = 0 And $iDiacCnt = 0 And $iForeignCnt = 0 Then
		_Log("[SRT-TSV] Контроль " & StringRegExpReplace($sTransTsv, "^.*\\", "") & ": чисто (смешанных токенов, диакритики и чужих алфавитов не найдено).")
	Else
		If $iMixedCnt > 0 Then _Log("[SRT-TSV] ВНИМАНИЕ: смешанные кириллица+латиница внутри слова (" & $iMixedCnt & "): " & $sMixedSample)
		If $iDiacCnt > 0 Then _Log("[SRT-TSV] ВНИМАНИЕ: диакритика (" & $iDiacCnt & "): " & $sDiacSample)
		If $iForeignCnt > 0 Then _Log("[SRT-TSV] ВНИМАНИЕ: хвосты чужих алфавитов (" & $iForeignCnt & "): " & $sForeignSample)
	EndIf
EndFunc

; Проверяет, является ли блок двуголосым диалогом (несколько строк с дефисом внутри одного блока)
Func _SrtIsDialogueBlock($sCleanText)
	If StringInStr($sCleanText, @LF) = 0 Then Return False
	Local $aL = StringSplit($sCleanText, @LF, 2)
	If UBound($aL) < 2 Then Return False
	Local $iDashCnt = 0
	For $i = 0 To UBound($aL) - 1
		If StringRegExp(StringStripWS($aL[$i], 3), "^\-\s+") Then $iDashCnt += 1
	Next
	Return ($iDashCnt >= 1)
EndFunc

; Возвращает массив реплик для блока (сохраняя ведущий "- " для диалоговых строк)
Func _SrtSplitBlockSegments($sCleanText)
	Local $aOut[0]
	If $sCleanText = "" Then Return $aOut

	If _SrtIsDialogueBlock($sCleanText) Then
		Local $aL = StringSplit($sCleanText, @LF, 2)
		For $i = 0 To UBound($aL) - 1
			Local $sT = StringStripWS($aL[$i], 3)
			If $sT <> "" Then _ArrayAdd($aOut, $sT, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
		Next
	Else
		Local $sOne = StringStripWS(StringRegExpReplace($sCleanText, "\s*\n\s*", " "), 3)
		If $sOne <> "" Then _ArrayAdd($aOut, $sOne, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
	EndIf
	Return $aOut
EndFunc

Func _SrtGetProjDir($sSrtPath, $sVideoPath)
	Local $sRef = ($sVideoPath <> "" And FileExists($sVideoPath)) ? $sVideoPath : $sSrtPath
	Local $sName = StringRegExpReplace($sRef, "^.*\\", "")
	Local $sStem = StringRegExpReplace($sName, "(?i)\.(mkv|mp4|avi|mov|webm|srt)$", "")
	$sStem = StringRegExpReplace($sStem, "(?i)[\.\-_](kr|ko|en|ru|tt|kk|ka|hy|jp|ja|zh)(?:_[\w]+)?$", "")
	Local $sSafe = _TranslitSafe($sStem, 40)
	If $sSafe = "" Then $sSafe = "srt_" & @YEAR & @MON & @MDAY
	Local $sDir = $g_sOutputDir & "\srt_" & $sSafe
	DirCreate($sDir)
	Return $sDir
EndFunc

Func _SrtGetLangInfo($sLangUi, ByRef $sSuffixOut, ByRef $sEngNameOut)
	Local $sLow = StringLower(StringStripWS($sLangUi, 3))
	Switch $sLow
		Case "русский", "russian", "ru"
			$sSuffixOut = "ru"
			$sEngNameOut = "Russian"
		Case "татарский", "tatar", "tt"
			$sSuffixOut = "tt"
			$sEngNameOut = "Tatar"
		Case "казахский", "kazakh", "kk"
			$sSuffixOut = "kk"
			$sEngNameOut = "Kazakh"
		Case "грузинский", "georgian", "ka"
			$sSuffixOut = "ka"
			$sEngNameOut = "Georgian"
		Case "армянский", "armenian", "hy"
			$sSuffixOut = "hy"
			$sEngNameOut = "Armenian"
		Case Else
			$sSuffixOut = _TranslitSafe($sLow, 10)
			If $sSuffixOut = "" Then $sSuffixOut = "tr"
			$sEngNameOut = StringStripWS($sLangUi, 3)
	EndSwitch
EndFunc

; =========================================================
; 2.5. АВТОНОМНОЕ СОЗДАНИЕ SRT ИЗ ВИДЕО (CRISPASR + SILERO VAD)
; =========================================================

Func _SrtSelectAsrLangDialog($sDefaultLang = "en")
	If $sDefaultLang = "" Then $sDefaultLang = $g_sSrtDefaultAsrLang

	GUISetState(@SW_DISABLE, $hGUI)
	Local $hDlg = GUICreate("Язык оригинала для ASR (CrispASR)", 340, 134, -1, -1, BitOR($WS_CAPTION, $WS_SYSMENU), -1, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp)
	GUISetBkColor($g_iClrSandBg, $hDlg)
	GUISetFont(9, 400, 0, "Segoe UI")

	Local $idLbl = GUICtrlCreateLabel("Выберите язык аудиодорожки оригинала:", 14, 14, 312, 18)
	GUICtrlSetBkColor($idLbl, $GUI_BKCOLOR_TRANSPARENT)
	GUICtrlSetColor($idLbl, $g_iClrSandText)

	Local $idCmb = GUICtrlCreateCombo("", 14, 38, 312, 24, BitOR($CBS_DROPDOWN, $WS_VSCROLL))
	GUICtrlSetData($idCmb, "en|ko|ja|zh|ru|de|fr|es|auto", $sDefaultLang)

	Local $idBtOk     = GUICtrlCreateButton("Создать SRT", 118, 84, 104, 30)
	Local $idBtCancel = GUICtrlCreateButton("Отмена", 228, 84, 98, 30)
	GUICtrlSetBkColor($idBtOk, $g_iClrSandBtn)
	GUICtrlSetColor($idBtOk, $g_iClrSandText)
	GUICtrlSetFont($idBtOk, 9, 700, 0, "Segoe UI")
	GUICtrlSetBkColor($idBtCancel, $g_iClrSandBtn)
	GUICtrlSetColor($idBtCancel, $g_iClrSandText)
	GUICtrlSetFont($idBtCancel, 9, 600, 0, "Segoe UI")

	GUISetState(@SW_SHOW, $hDlg)

	Local $sRes = ""
	While 1
		Switch GUIGetMsg()
			Case $GUI_EVENT_CLOSE, $idBtCancel
				$sRes = ""
				ExitLoop
			Case $idBtOk
				$sRes = StringLower(StringStripWS(GUICtrlRead($idCmb), 3))
				If $sRes = "" Then $sRes = $g_sSrtDefaultAsrLang
				ExitLoop
		EndSwitch
	WEnd

	GUIDelete($hDlg)
	GUISetState(@SW_ENABLE, $hGUI)
	WinActivate($hGUI)
	Return $sRes
EndFunc

Func _SrtProbeAudioInfo($sVidPath, ByRef $iChannelsOut, ByRef $iAudioStreamsOut)
	$iChannelsOut = 2
	$iAudioStreamsOut = 1

	; 1. Пробуем ffprobe.exe (самый точный способ)
	If FileExists($g_sFfprobeExe) Then
		Local $sCmd = '"' & $g_sFfprobeExe & '" -v error -select_streams a -show_entries stream=channels -of csv=p=0 "' & $sVidPath & '"'
		Local $iPid = Run($sCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
		If $iPid <> 0 Then
			Local $sOut = ""
			Local $hT = TimerInit()
			While ProcessExists($iPid)
				$sOut &= StdoutRead($iPid)
				If TimerDiff($hT) > 12000 Then
					ProcessClose($iPid)
					ExitLoop
				EndIf
				Sleep(15)
			WEnd
			$sOut &= StdoutRead($iPid)
			Local $aCh = StringRegExp($sOut, "(?m)^\s*(\d+)\s*$", 3)
			If IsArray($aCh) And UBound($aCh) > 0 Then
				$iChannelsOut = Int($aCh[0])
				$iAudioStreamsOut = UBound($aCh)
				Return True
			EndIf
		EndIf
	EndIf

	; 2. Фоллбэк: парсим вывод ffmpeg -hide_banner -i
	If FileExists($g_sFfmpegExe) Then
		Local $sCmd2 = '"' & $g_sFfmpegExe & '" -hide_banner -i "' & $sVidPath & '"'
		Local $iPid2 = Run($sCmd2, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
		If $iPid2 <> 0 Then
			Local $sOut2 = ""
			Local $hT2 = TimerInit()
			While ProcessExists($iPid2)
				$sOut2 &= StdoutRead($iPid2)
				If TimerDiff($hT2) > 12000 Then
					ProcessClose($iPid2)
					ExitLoop
				EndIf
				Sleep(15)
			WEnd
			$sOut2 &= StdoutRead($iPid2)

			Local $aAudLines = StringRegExp($sOut2, "(?im)^\s*Stream\s+#\d+:\d+[^:]*:\s*Audio:\s*([^\r\n]+)$", 3)
			If IsArray($aAudLines) And UBound($aAudLines) > 0 Then
				$iAudioStreamsOut = UBound($aAudLines)
				Local $sFirst = StringLower($aAudLines[0])
				If StringInStr($sFirst, "7.1") > 0 Then
					$iChannelsOut = 8
				ElseIf StringInStr($sFirst, "5.1") > 0 Or StringInStr($sFirst, "6 channels") > 0 Then
					$iChannelsOut = 6
				ElseIf StringInStr($sFirst, "mono") > 0 Or StringInStr($sFirst, "1 channels") > 0 Then
					$iChannelsOut = 1
				Else
					$iChannelsOut = 2
				EndIf
				Return True
			EndIf
		EndIf
	EndIf

	Return False
EndFunc

Func _SrtProbeSubtitleCount($sVidPath)
	If FileExists($g_sFfprobeExe) Then
		Local $sCmd = '"' & $g_sFfprobeExe & '" -v error -select_streams s -show_entries stream=index -of csv=p=0 "' & $sVidPath & '"'
		Local $iPid = Run($sCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
		If $iPid <> 0 Then
			Local $sOut = ""
			Local $hT = TimerInit()
			While ProcessExists($iPid)
				$sOut &= StdoutRead($iPid)
				If TimerDiff($hT) > 12000 Then
					ProcessClose($iPid)
					ExitLoop
				EndIf
				Sleep(15)
			WEnd
			$sOut &= StdoutRead($iPid)
			Local $aSub = StringRegExp($sOut, "(?m)^\s*(\d+)\s*$", 3)
			If IsArray($aSub) Then Return UBound($aSub)
			Return 0
		EndIf
	EndIf
	If FileExists($g_sFfmpegExe) Then
		Local $sCmd2 = '"' & $g_sFfmpegExe & '" -hide_banner -i "' & $sVidPath & '"'
		Local $iPid2 = Run($sCmd2, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
		If $iPid2 <> 0 Then
			Local $sOut2 = ""
			Local $hT2 = TimerInit()
			While ProcessExists($iPid2)
				$sOut2 &= StdoutRead($iPid2)
				If TimerDiff($hT2) > 12000 Then
					ProcessClose($iPid2)
					ExitLoop
				EndIf
				Sleep(15)
			WEnd
			$sOut2 &= StdoutRead($iPid2)
			Local $aSubLines = StringRegExp($sOut2, "(?im)^\s*Stream\s+#\d+:\d+[^:]*:\s*Subtitle:", 3)
			If IsArray($aSubLines) Then Return UBound($aSubLines)
		EndIf
	EndIf
	Return 0
EndFunc

Func _SrtGetIsoLangCode($sLangSuffix)
	Switch StringLower($sLangSuffix)
		Case "ru"
			Return "rus"
		Case "tt"
			Return "tat"
		Case "kk"
			Return "kaz"
		Case "ka"
			Return "kat"
		Case "hy"
			Return "hye"
		Case Else
			Return "und"
	EndSwitch
EndFunc

Func _SrtBuildCleanSubFile($sSrcSrt, $sOutSrt)
	If $sSrcSrt = "" Or Not FileExists($sSrcSrt) Then Return False
	Local $aBlk = _SrtParseFile($sSrcSrt)
	Local $iN = UBound($aBlk)
	If $iN = 0 Then Return False
	Local $sOut = ""
	Local $iSeq = 0
	For $i = 0 To $iN - 1
		Local $sTxt = StringStripWS($aBlk[$i][5], 3)
		If $sTxt = "" Then ContinueLoop
		$iSeq += 1
		$sOut &= $iSeq & @CRLF & $aBlk[$i][3] & @CRLF & StringReplace($sTxt, @LF, @CRLF) & @CRLF & @CRLF
	Next
	If $iSeq = 0 Then Return False
	Return _WriteUtf8NoBom($sOutSrt, $sOut)
EndFunc

Func _SrtRunCreateAsr()
	Local $sVidPath = StringStripWS(GUICtrlRead($idInVideo), 3)
	If $sVidPath = "" Or Not FileExists($sVidPath) Then
		Local $sPick = FileOpenDialog("Выберите видеофайл для создания SRT", $g_sBaseDir, "Видео (*.mkv;*.mp4;*.avi;*.mov;*.webm)|Все файлы (*.*)", 1)
		If @error Or $sPick = "" Then Return
		$sVidPath = $sPick
		GUICtrlSetData($idInVideo, $sVidPath)
		_SaveSettings()
	EndIf

	If Not FileExists($g_sFfmpegExe) Then
		MsgBox(16, "Создание SRT", "Не найден " & $g_sFfmpegExe, 0, $hGUI)
		Return
	EndIf
	If Not FileExists($g_sCrispAsrExe) Then
		MsgBox(16, "Создание SRT", "Не найден " & $g_sCrispAsrExe, 0, $hGUI)
		Return
	EndIf
	If Not FileExists($g_sCrispVadModel) Then
		MsgBox(16, "Создание SRT", "Не найден Silero VAD: " & $g_sCrispVadModel, 0, $hGUI)
		Return
	EndIf
	If Not _EnsureModelAvailable($g_sCrispAsrModel, "asr") Then
		MsgBox(48, "Создание SRT", "Не задана модель CrispASR (.gguf)." & @CRLF & "Укажите путь в кнопке «Настройки...».", 0, $hGUI)
		Return
	EndIf

	Local $sAsrLang = _SrtSelectAsrLangDialog($g_sSrtAsrLang)
	If $sAsrLang = "" Then Return
	$g_sSrtAsrLang = $sAsrLang
	_SaveSettings()

	$g_bStopRequested = False
	_LlamaStop(True)
	If Not _CheckVramBeforeLaunch("CrispASR", $g_sCrispAsrModel, 2200) Then Return

	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 5)
	GUICtrlSetData($idLblStatus, "ASR: анализ аудиодорожки и извлечение 16 kHz WAV...")

	Local $sProjDir = _SrtGetProjDir("", $sVidPath)
	Local $sTmpWav  = $sProjDir & "\_asr_16k.wav"
	If FileExists($sTmpWav) Then FileDelete($sTmpWav)

	Local $iCh = 2, $iAudCnt = 1
	_SrtProbeAudioInfo($sVidPath, $iCh, $iAudCnt)

	; Диалоговый даунмикс для 5.1/7.1 (приоритет центрального канала, отсечение LFE, приглушение тылов)
	Local $sAfOpt = ""
	If $iCh >= 8 Then
		$sAfOpt = ' -af "pan=mono|c0=0.20*c0+0.20*c1+0.44*c2+0.0*c3+0.04*c4+0.04*c5+0.04*c6+0.04*c7"'
		_Log("[SRT-ASR] Обнаружено 7.1 (" & $iCh & " кан.) -> диалоговый даунмикс в моно 16 кГц (приоритет FC, LFE=0).")
	ElseIf $iCh >= 6 Then
		$sAfOpt = ' -af "pan=mono|c0=0.22*c0+0.22*c1+0.46*c2+0.0*c3+0.05*c4+0.05*c5"'
		_Log("[SRT-ASR] Обнаружено 5.1 (" & $iCh & " кан.) -> диалоговый даунмикс в моно 16 кГц (приоритет FC, LFE=0).")
	Else
		_Log("[SRT-ASR] Аудио " & $iCh & " кан. -> штатное приведение к моно 16 кГц.")
	EndIf

	_PreventSleep(True)
	Local $sFfCmd = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -i "' & $sVidPath & '" -vn' & $sAfOpt & ' -ac 1 -ar 16000 -c:a pcm_s16le "' & $sTmpWav & '"'
	Local $iFfRet = RunWait($sFfCmd, $g_sBinDir, @SW_HIDE)
	If $iFfRet <> 0 Or Not FileExists($sTmpWav) Or FileGetSize($sTmpWav) < 1000 Then
		FileDelete($sTmpWav)
		_FinishPipeline("[SRT-ASR] ОШИБКА: ffmpeg не смог извлечь 16 kHz WAV (код " & $iFfRet & ").")
		Return
	EndIf

	; Определяем путь сохранения .srt (рядом с видео, либо в папку проекта если нет прав записи)
	Local $sVidDir  = StringRegExpReplace($sVidPath, "\\[^\\]+$", "")
	Local $sVidStem = StringRegExpReplace(StringRegExpReplace($sVidPath, "^.*\\", ""), "(?i)\.[^.]+$", "")
	Local $sLangTag = ($sAsrLang = "auto") ? "asr" : $sAsrLang
	Local $sOutPrefix = $sVidDir & "\" & $sVidStem & "_" & $sLangTag
	Local $sOutSrt = $sOutPrefix & ".srt"

	Local $hTestW = FileOpen($sOutPrefix & "._wtest", 2)
	If $hTestW = -1 Then
		$sOutPrefix = $sProjDir & "\" & $sVidStem & "_" & $sLangTag
		$sOutSrt = $sOutPrefix & ".srt"
	Else
		FileClose($hTestW)
		FileDelete($sOutPrefix & "._wtest")
	EndIf

	Local $sLangArg = ($sAsrLang <> "auto") ? (' -l ' & $sAsrLang) : ""
	; Строго без -falign и без -am
	Local $sAsrCmd = '"' & $g_sCrispAsrExe & '" --backend qwen3 -m "' & $g_sCrispAsrModel & '"' & _
			' --vad -vm "' & $g_sCrispVadModel & '" -vt 0.55 -vspd 350 -vsd 350 -vmsd 8' & $sLangArg & _
			' -sp -sow -osrt -of "' & $sOutPrefix & '" -v -f "' & $sTmpWav & '"'

	_Log("[SRT-ASR] Запуск CrispASR (язык: " & $sAsrLang & "): " & $sAsrCmd)
	GUICtrlSetData($idProgress, 20)
	GUICtrlSetData($idLblStatus, "CrispASR (" & $sAsrLang & "): распознавание речи...")

	$g_iRunningPid = Run($sAsrCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
	If $g_iRunningPid = 0 Then
		FileDelete($sTmpWav)
		_FinishPipeline("[SRT-ASR] ОШИБКА: не удалось запустить crispasr.exe.")
		Return
	EndIf

	Local $sBuf = ""
	Local $sVadLog = ""
	Local $iVadSegs = 0
	Local $hTimer = TimerInit()
	Local $iLastTick = TimerInit()
	While ProcessExists($g_iRunningPid)
		Switch GUIGetMsg()
			Case $GUI_EVENT_CLOSE
				$g_bStopRequested = True
				_PreventSleep(False)
				RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
				FileDelete($sTmpWav)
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
			Local $aL = StringSplit($sBuf, @LF)
			$sBuf = $aL[$aL[0]]
			For $k = 1 To $aL[0] - 1
				Local $sLine = StringStripWS($aL[$k], 3)
				If $sLine = "" Then ContinueLoop
				If StringInStr($sLine, "zero-duration") > 0 Then ContinueLoop
				; Сохраняем сегменты Silero VAD из stdout CrispASR (для диагностики и нарезки без silencedetect)
				Local $aVadM = StringRegExp($sLine, "(\d+:\d+:\d+[\.,]\d+|\d+\.\d+)\s*(?:-->|-)\s*(\d+:\d+:\d+[\.,]\d+|\d+\.\d+)", 1)
				If IsArray($aVadM) Then
					$sVadLog &= $aVadM[0] & @TAB & $aVadM[1] & @CRLF
					$iVadSegs += 1
				EndIf
				If StringRegExp($sLine, "(?i)(error|warn|vad|loaded|segments|elapsed|srt|done|model)") Then
					_Log("[ASR] " & $sLine)
				EndIf
			Next
		EndIf

		If TimerDiff($iLastTick) > 1000 Then
			$iLastTick = TimerInit()
			GUICtrlSetData($idLblTimer, "Прошло: " & _FormatDuration(Int(TimerDiff($hTimer) / 1000)))
		EndIf
		Sleep(30)
	WEnd

	$g_iRunningPid = 0
	FileDelete($sTmpWav)
	_Log("[SRT-ASR] Временный файл удалён: " & $sTmpWav)

	If $g_bStopRequested Then
		_FinishPipeline("[SRT-ASR] Распознавание остановлено пользователем.")
		Return
	EndIf

	If Not FileExists($sOutSrt) Or FileGetSize($sOutSrt) < 10 Then
		_FinishPipeline("[SRT-ASR] ОШИБКА: итоговый .srt не создан (" & $sOutSrt & ").")
		Return
	EndIf

	If $iVadSegs > 0 Then
		_WriteUtf8NoBom($sProjDir & "\vad_segments.tsv", $sVadLog)
		_Log("[SRT-ASR] Silero VAD: сохранено сегментов речи: " & $iVadSegs & " -> vad_segments.tsv")
	EndIf
	_SrtPostCheckFile($sOutSrt)
	_SrtSaveProjectMeta($sProjDir, $sOutSrt, "", $sVidPath, GUICtrlRead($idCmbSrtLang), $sAsrLang, "")
	GUICtrlSetData($idInSrt, $sOutSrt)
	_SaveSettings()

	Local $sSrtFileName = StringRegExpReplace($sOutSrt, "^.*\\", "")
	_Log("[SRT-ASR] Создан файл: " & $sSrtFileName)
	_Log("[SRT-ASR] Полный путь: " & $sOutSrt)
	_Log("[SRT-ASR] Папка проекта: " & $sProjDir)

	GUICtrlSetData($idProgress, 100)
	_FinishPipeline("[SRT-ASR] Черновик SRT готов: " & $sSrtFileName)
EndFunc

; =========================================================
; 3. АНАЛИЗ ПОЛА И ЭМОЦИЙ ЧЕРЕЗ QWEN2.5-OMNI + MMPROJ
; =========================================================

Func _SrtParseGenderToken($sText)
	Local $sLow = StringLower($sText)
	If StringInStr($sLow, "female") > 0 Or StringInStr($sLow, "woman") > 0 Or StringInStr($sLow, "girl") > 0 Then Return "F"
	Return "M"
EndFunc

Func _SrtParseEmotionToken($sText)
	Local $sClean = StringLower(StringStripWS($sText, 3))
	$sClean = StringRegExpReplace($sClean, "[^a-z\s\-]", "")
	$sClean = StringStripWS($sClean, 3)
	If $sClean = "" Then Return "neutral"
	Local $aW = StringSplit($sClean, " ", 2)
	Return $aW[0]
EndFunc

Func _SrtRunOnnxBatchAnalysis(ByRef $aBlocks, $sVideoPath, $sProjDir, ByRef $aMeta, ByRef $oCache, $bHasDict, $sCacheFile, $iNeedAnalyze, $iCachedHits)
	Local $iN = UBound($aBlocks)
	Local $sTmpDir = $sProjDir & "\_onnx_tmp"
	DirRemove($sTmpDir, 1)
	DirCreate($sTmpDir)

	Local $sListFile = $sTmpDir & "\list.txt"
	Local $hList = FileOpen($sListFile, 2 + 256)
	If $hList = -1 Then
		_Log("[SRT][ONNX] Ошибка создания списка " & $sListFile)
		DirRemove($sTmpDir, 1)
		Return False
	EndIf

	_PreventSleep(True)
	Local $bHasEmo = FileExists($g_sOnnxEmotionModel)
	_Log("[SRT][ONNX] Подготовка клипов для CPU-анализа: " & $iNeedAnalyze & " реплик (из кэша: " & $iCachedHits & ", эмоции: " & ($bHasEmo ? "да" : "нет") & ")...")
	Local $hTimer = TimerInit()
	Local $iExtracted = 0
	Local $iClipTotal = 0

	For $i = 0 To $iN - 1
		If $g_bStopRequested Then ExitLoop
		If $aBlocks[$i][5] = "" Then ContinueLoop
		Local $sKey = $aBlocks[$i][1] & "_" & $aBlocks[$i][2]
		If $bHasDict And $oCache.Exists($sKey) Then ContinueLoop

		Local $fStartSec = $aBlocks[$i][1] / 1000.0
		Local $fDurSec   = ($aBlocks[$i][2] - $aBlocks[$i][1]) / 1000.0
		If $fDurSec < 0.8 Then $fDurSec = 0.8
		If $fDurSec > 10.0 Then $fDurSec = 10.0

		Local $sWavPath = $sTmpDir & "\blk_" & StringFormat("%05d", $i) & ".wav"
		Local $sFfCmd = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -ss ' & StringFormat("%.3f", $fStartSec) & _
				' -i "' & $sVideoPath & '" -t ' & StringFormat("%.3f", $fDurSec) & ' -vn -af "highpass=f=80,lowpass=f=4000" -ac 1 -ar 16000 -c:a pcm_s16le "' & $sWavPath & '"'
		RunWait($sFfCmd, $g_sBinDir, @SW_HIDE)

		$iExtracted += 1
		If FileExists($sWavPath) And FileGetSize($sWavPath) > 1000 Then
			FileWriteLine($hList, $sWavPath)
			$iClipTotal += 1
		EndIf

		If Mod($iExtracted, 10) = 0 Or $iExtracted = $iNeedAnalyze Then
			GUICtrlSetData($idLblStatus, "ONNX: нарезка клипов (" & $iExtracted & "/" & $iNeedAnalyze & ")...")
			GUICtrlSetData($idProgress, Int(($iExtracted / $iNeedAnalyze) * 35))
			_UpdateProgressTimer($hTimer, $iExtracted, $iNeedAnalyze)
		EndIf
	Next
	FileClose($hList)

	If $g_bStopRequested Or $iClipTotal = 0 Then
		DirRemove($sTmpDir, 1)
		_PreventSleep(False)
		If $g_bStopRequested Then Return False
		Return True
	EndIf

	Local $sCmd = '"' & $g_sOnnxExe & '" --gender "' & $g_sOnnxGenderModel & '"'
	If $bHasEmo Then $sCmd &= ' --emotion "' & $g_sOnnxEmotionModel & '"'
	$sCmd &= ' --list "' & $sListFile & '" --threads ' & $g_iOnnxThreads

	_Log("[SRT][ONNX] Запуск onnx_analyze.exe (" & $iClipTotal & " клипов, " & $g_iOnnxThreads & " потоков CPU)...")
	GUICtrlSetData($idLblStatus, "ONNX: загрузка моделей в RAM...")
	Local $iPid = Run($sCmd, $g_sBinDir & "\onnx", @SW_HIDE, $STDOUT_CHILD + $STDERR_MERGED)
	If $iPid = 0 Then
		_Log("[SRT][ONNX] Не удалось запустить onnx_analyze.exe.")
		DirRemove($sTmpDir, 1)
		_PreventSleep(False)
		Return False
	EndIf

	Local $hTimerRun = TimerInit()
	Local $sBuf = ""
	Local $iDone = 0
	Local $iMaleCnt = 0, $iFemCnt = 0
	Local $hCache = FileOpen($sCacheFile, 1 + 256)

	While 1
		If $g_bStopRequested Then
			ProcessClose($iPid)
			ExitLoop
		EndIf

		Local $sChunk = StdoutRead($iPid)
		Local $bEof = (@error <> 0)
		If $sChunk <> "" Then
			$sBuf &= $sChunk
			While 1
				Local $iNl = StringInStr($sBuf, @LF)
				If $iNl = 0 Then ExitLoop
				Local $sLine = StringStripWS(StringLeft($sBuf, $iNl - 1), 3)
				$sBuf = StringMid($sBuf, $iNl + 1)
				If $sLine = "" Then ContinueLoop

				Local $aP = StringSplit($sLine, "|", 2)
				If UBound($aP) >= 3 Then
					Local $aIdxM = StringRegExp($aP[0], "blk_(\d+)\.wav$", 1)
					If Not @error Then
						Local $iIdx = Int($aIdxM[0])
						If $iIdx >= 0 And $iIdx < $iN Then
							Local $sG = (StringUpper(StringStripWS($aP[1], 3)) = "F") ? "F" : "M"
							Local $sE = _SrtParseEmotionToken($aP[2])
							$aMeta[$iIdx][0] = $sG
							$aMeta[$iIdx][1] = $sE
							$aMeta[$iIdx][2] = $sG
							$aMeta[$iIdx][3] = $sE

							Local $sKey = $aBlocks[$iIdx][1] & "_" & $aBlocks[$iIdx][2]
							Local $sRow = $sKey & @TAB & $sG & @TAB & $sE & @TAB & $sG & @TAB & $sE
							If $bHasDict Then $oCache.Item($sKey) = $sRow
							If $hCache <> -1 Then FileWriteLine($hCache, $sRow)

							If $sG = "F" Then
								$iFemCnt += 1
							Else
								$iMaleCnt += 1
							EndIf
							$iDone += 1
							If Mod($iDone, 5) = 0 Or $iDone = $iClipTotal Then
								GUICtrlSetData($idLblStatus, "ONNX CPU (" & $iDone & "/" & $iClipTotal & "): M=" & $iMaleCnt & " / F=" & $iFemCnt)
								GUICtrlSetData($idProgress, 35 + Int(($iDone / $iClipTotal) * 65))
								_UpdateProgressTimer($hTimerRun, $iDone, $iClipTotal)
							EndIf
						EndIf
					EndIf
				ElseIf StringInStr($sLine, "ERROR") Then
					_Log("[SRT][ONNX] " & $sLine)
				EndIf
			WEnd
		EndIf

		If $bEof And Not ProcessExists($iPid) Then ExitLoop
		Sleep(25)
	WEnd

	If $hCache <> -1 Then FileClose($hCache)
	DirRemove($sTmpDir, 1)
	_PreventSleep(False)

	If $g_bStopRequested Then
		_Log("[SRT][ONNX] Анализ остановлен пользователем (успели обработать: " & $iDone & "/" & $iClipTotal & ").")
		Return False
	EndIf

	_Log("[SRT][ONNX] Анализ завершён: " & $iDone & "/" & $iClipTotal & " (M=" & $iMaleCnt & ", F=" & $iFemCnt & ").")
	Return True
EndFunc

Func _SrtEnsureOmniAnalysis(ByRef $aBlocks, $sVideoPath, $sProjDir, ByRef $aMeta)
	Local $iN = UBound($aBlocks)
	ReDim $aMeta[$iN][4]
	For $i = 0 To $iN - 1
		$aMeta[$i][0] = "M"
		$aMeta[$i][1] = "neutral"
		$aMeta[$i][2] = "M"
		$aMeta[$i][3] = "neutral"
	Next

	Local $sCacheFile = $sProjDir & "\omni_cache.tsv"
	Local $oCache = ObjCreate("Scripting.Dictionary")
	Local $bHasDict = IsObj($oCache)

	If $bHasDict And FileExists($sCacheFile) Then
		Local $sRawC = _ReadTextAutoEncoding($sCacheFile)
		$sRawC = StringReplace(StringReplace($sRawC, @CRLF, @LF), @CR, @LF)
		Local $aCL = StringSplit($sRawC, @LF, 2)
		For $c = 0 To UBound($aCL) - 1
			Local $sL = StringStripWS($aCL[$c], 3)
			If $sL = "" Then ContinueLoop
			Local $aP = StringSplit($sL, @TAB, 2)
			If UBound($aP) >= 5 Then
				$oCache.Item($aP[0]) = $sL
			EndIf
		Next
	EndIf

	Local $iNeedAnalyze = 0
	Local $iCachedHits = 0
	For $i = 0 To $iN - 1
		If $aBlocks[$i][5] = "" Then ContinueLoop
		Local $sKey = $aBlocks[$i][1] & "_" & $aBlocks[$i][2]
		If $bHasDict And $oCache.Exists($sKey) Then
			Local $aP = StringSplit($oCache.Item($sKey), @TAB, 2)
			$aMeta[$i][0] = $aP[1]
			$aMeta[$i][1] = $aP[2]
			$aMeta[$i][2] = $aP[3]
			$aMeta[$i][3] = $aP[4]
			$iCachedHits += 1
		Else
			$iNeedAnalyze += 1
		EndIf
	Next

	If $iNeedAnalyze = 0 Then
		If $iCachedHits > 0 Then _Log("[SRT][ONNX] Анализ пола/эмоций загружен из кэша (" & $iCachedHits & " реплик).")
		Return True
	EndIf

	If $sVideoPath = "" Or Not FileExists($sVideoPath) Then
		_Log("[SRT][ONNX] Видеофайл не указан - анализ пола/эмоций пропущен.")
		Return True
	EndIf
	If Not FileExists($g_sFfmpegExe) Or Not FileExists($g_sOnnxExe) Or Not FileExists($g_sOnnxGenderModel) Then
		_Log("[SRT][ONNX] Не найден Bin\onnx\onnx_analyze.exe или gender.onnx - анализ аудио пропущен (будет голос Автора).")
		Return True
	EndIf

	Return _SrtRunOnnxBatchAnalysis($aBlocks, $sVideoPath, $sProjDir, $aMeta, $oCache, $bHasDict, $sCacheFile, $iNeedAnalyze, $iCachedHits)
EndFunc

Func _SrtRoleLabelFromMeta($sGen, $sEmo)
	Local $sRole = ($sGen = "F") ? "F" : "M"
	Local $sE = StringStripWS($sEmo, 3)
	If $sE <> "" And StringLower($sE) <> "neutral" Then
		$sRole &= "|" & StringLower($sE)
	EndIf
	Return $sRole
EndFunc

Func _SrtExtractSeriesKey($sFilePath)
	Local $sName = StringRegExpReplace($sFilePath, "^.*\\", "")
	Local $sStem = StringRegExpReplace($sName, "(?i)\.(mkv|mp4|avi|mov|webm|srt)$", "")
	$sStem = StringRegExpReplace($sStem, "(?i)[\.\-_](kr|ko|en|ru|tt|kk|ka|hy|jp|ja|zh)(?:_[\w]+)?$", "")
	; Режем имя до маркера серии (S01E02, 1x02, Ep02, E02, Серия 2, Выпуск 2)
	Local $sCut = StringRegExpReplace($sStem, "(?i)[\s\.\-_]*(?:S\d{1,2}E\d{1,3}|\d{1,2}x\d{1,3}|Ep\.?\s*\d+|Episode\s*\d+|E\d{2,3}|Серия\s*\d+|Выпуск\s*\d+).*$", "")
	If $sCut = $sStem Then
		; Фоллбэк: убираем цифры в конце имени (например video_01 -> video)
		$sCut = StringRegExpReplace($sStem, "[\s\.\-_]*\d+$", "")
	EndIf
	Local $sKey = StringLower(_TranslitSafe($sCut, 40))
	Return $sKey
EndFunc

Func _SrtFindSeriesGlossary($sCurrentProjDir, $sSeriesKey, ByRef $sFoundProjNameOut)
	$sFoundProjNameOut = ""
	If $sSeriesKey = "" Or StringLen($sSeriesKey) < 3 Then Return ""
	Local $aDirs = _FileListToArray($g_sOutputDir, "srt_*", $FLTA_FOLDERS)
	If @error Or Not IsArray($aDirs) Then Return ""

	Local $sBestPath = ""
	Local $sBestTime = ""
	Local $sCurLow = StringLower($sCurrentProjDir)

	For $i = 1 To $aDirs[0]
		Local $sDir = $g_sOutputDir & "\" & $aDirs[$i]
		If StringLower($sDir) = $sCurLow Then ContinueLoop
		Local $sGloss = $sDir & "\glossary.txt"
		If Not FileExists($sGloss) Or FileGetSize($sGloss) < 10 Then ContinueLoop

		Local $sIni = $sDir & "\srt_project.ini"
		Local $sTitle = FileExists($sIni) ? IniRead($sIni, "SRT", "Title", StringTrimLeft($aDirs[$i], 4)) : StringTrimLeft($aDirs[$i], 4)
		Local $sKey = _SrtExtractSeriesKey($sTitle)
		If $sKey = $sSeriesKey Then
			Local $sMTime = FileGetTime($sGloss, 0, 1)
			If $sMTime > $sBestTime Then
				$sBestTime = $sMTime
				$sBestPath = $sGloss
				$sFoundProjNameOut = $sTitle
			EndIf
		EndIf
	Next
	Return $sBestPath
EndFunc

Func _SrtLoadGlossaryPrompt($sLangEng)
	Local $sDefault = _
			"You are a localization editor preparing a compact translation glossary for {{LANG}} voice-over." & @CRLF & @CRLF & _
			"Input: source file name and sample lines from the source subtitles." & @CRLF & @CRLF & _
			"Output format:" & @CRLF & _
			"Context: 1-2 short sentences in English describing the genre and setting." & @CRLF & _
			"Then list key character names, nicknames, show titles, and recurring terms (one per line):" & @CRLF & _
			"Original term = {{LANG}} translation" & @CRLF & @CRLF & _
			"Strict rules:" & @CRLF & _
			"1. Left side of ""="": copy the exact original term from the source subtitles (keep its original language/script)." & @CRLF & _
			"2. Right side of ""="": write ONLY in the {{LANG}} alphabet/script. Transliterate all English/foreign names, brands, and show titles into the {{LANG}} alphabet (never leave Latin letters on the right side for Cyrillic languages)." & @CRLF & _
			"3. Keep concise (max 30-40 entries). Plain text only, no markdown, no bullet points, no intro or commentary."

	If Not FileExists($g_sSrtGlossPromptFile) Then
		DirCreate($g_sPromptsDir)
		_WriteUtf8NoBom($g_sSrtGlossPromptFile, $sDefault)
	EndIf
	Local $sTpl = _ReadTextAutoEncoding($g_sSrtGlossPromptFile)
	If StringStripWS($sTpl, 3) = "" Then $sTpl = $sDefault
	Return StringReplace($sTpl, "{{LANG}}", $sLangEng)
EndFunc

Func _SrtLoadCompressPrompt($sLangEng)
	Local $sDefault = _
			"You are a dubbing timer and editor for {{LANG}} voice-over." & @CRLF & _
			"Shorten each numbered line to fit within its [max Nch] character budget while keeping meaning, tone, and names." & @CRLF & _
			"NEVER output [max Nch] tags, brackets, or notes. Keep leading '- ' if present. Output ONLY numbered lines (1: ...)."

	If Not FileExists($g_sSrtCompPromptFile) Then
		DirCreate($g_sPromptsDir)
		_WriteUtf8NoBom($g_sSrtCompPromptFile, $sDefault)
	EndIf
	Local $sTpl = _ReadTextAutoEncoding($g_sSrtCompPromptFile)
	If StringStripWS($sTpl, 3) = "" Then $sTpl = $sDefault
	Return StringReplace($sTpl, "{{LANG}}", $sLangEng)
EndFunc

Func _SrtEnsureGlossary($sProjDir, $sSrcSrtPath, $sVidPath, ByRef $aBlocks, $sLangEng, $sLangSuffix, ByRef $bLlamaStartedOut)
	Local $sGlossFile = $sProjDir & "\glossary.txt"

	; 1. Если глоссарий уже есть в текущем проекте - используем его (чекпоинт Прохода 0)
	If FileExists($sGlossFile) Then
		Local $sEx = StringStripWS(_ReadTextAutoEncoding($sGlossFile), 3)
		If $sEx <> "" Then
			_Log("[SRT][Glossary] Подключён существующий glossary.txt (" & StringLen($sEx) & " симв.).")
		Else
			_Log("[SRT][Glossary] Файл glossary.txt пуст - перевод пойдёт без глоссария.")
		EndIf
		Return $sEx
	EndIf

	; 2. Режим сериала: ищем похожий проект в output\ по ключу названия
	Local $sRefPath = ($sVidPath <> "") ? $sVidPath : $sSrcSrtPath
	Local $sSeriesKey = _SrtExtractSeriesKey($sRefPath)
	Local $sPrevName = ""
	Local $sPrevGloss = _SrtFindSeriesGlossary($sProjDir, $sSeriesKey, $sPrevName)
	If $sPrevGloss <> "" Then
		Local $iUsePrev = MsgBox(4 + 32, "Режим сериала - глоссарий", _
				"Похоже, это ещё один эпизод сериала, который уже есть в проектах." & @CRLF & _
				"Найден глоссарий от: " & $sPrevName & @CRLF & @CRLF & _
				"Использовать этот глоссарий для перевода?", 0, $hGUI)
		If $iUsePrev = 6 Then
			FileCopy($sPrevGloss, $sGlossFile, 1)
			Local $sCopied = StringStripWS(_ReadTextAutoEncoding($sGlossFile), 3)
			_Log("[SRT][Glossary] Подключён глоссарий от предыдущего эпизода: " & $sPrevName)
			Return $sCopied
		EndIf
	EndIf

	; 3. Проход 0: авто-генерация черновика glossary.txt через LLM
	Local $iN = UBound($aBlocks)
	Local $iMaxSample = 90
	Local $iStep = ($iN > $iMaxSample) ? Int($iN / $iMaxSample) : 1
	If $iStep < 1 Then $iStep = 1

	Local $sSample = "File name: " & StringRegExpReplace($sRefPath, "^.*\\", "") & @LF & @LF & "Sample lines:" & @LF
	Local $iTaken = 0
	For $i = 0 To $iN - 1 Step $iStep
		Local $sTxt = StringStripWS(StringReplace($aBlocks[$i][5], @LF, " "), 3)
		If $sTxt = "" Then ContinueLoop
		$sSample &= "- " & $sTxt & @LF
		$iTaken += 1
		If $iTaken >= $iMaxSample Then ExitLoop
	Next

	If Not $bLlamaStartedOut Then
		If Not _LlamaStart($g_sLlmModel, 128) Then Return ""
		$bLlamaStartedOut = True
	EndIf

	GUICtrlSetData($idLblStatus, "Проход 0: авто-сборка глоссария (glossary.txt)...")
	_Log("[SRT][Glossary] Проход 0: генерация черновика glossary.txt по " & $iTaken & " репликам...")
	Local $sSysP = _SrtLoadGlossaryPrompt($sLangEng)
	Local $sResp = _SrtLlmTranslateBatchRequest($sSysP, $sSample)
	If $g_bStopRequested Then Return ""

	$sResp = StringRegExpReplace($sResp, "(?m)^```[^\r\n]*\r?\n?", "")
	$sResp = StringStripWS($sResp, 3)
	If $sResp = "" Then
		_Log("[SRT][Glossary] LLM вернула пустой глоссарий - продолжаем без него.")
		Return ""
	EndIf

	_WriteUtf8NoBom($sGlossFile, $sResp)
	ShellExecute($sGlossFile)

	Local $iOk = MsgBox(1 + 64, "Проверка глоссария (Проход 0)", _
			"Глоссарий собран автоматически и открыт в блокноте:" & @CRLF & _
			$sGlossFile & @CRLF & @CRLF & _
			"Можно подправить имена/термины и сохранить файл, либо просто нажать ОК для запуска перевода.", 0, $hGUI)
	If $iOk = 2 Then
		$g_bStopRequested = True
		Return ""
	EndIf

	; Перечитываем файл после возможной правки (устойчиво к пустому файлу)
	Local $sFinalGloss = StringStripWS(_ReadTextAutoEncoding($sGlossFile), 3)
	_Log("[SRT][Glossary] Глоссарий подтверждён (" & StringLen($sFinalGloss) & " симв.).")
	#forceref $sLangSuffix
	Return $sFinalGloss
EndFunc

Func _SrtLoadTranslatePrompt($sLangEng, $sLangSuffix)
	Local $sDefault = _
			"You are a professional subtitle translator and dubbing adapter for {{LANG}} voice-over." & @CRLF & @CRLF & _
			"Input sections:" & @CRLF & _
			"- GLOSSARY (optional): show context, character names, and fixed term translations." & @CRLF & _
			"- CONTEXT BEFORE (optional): last already-translated lines - use ONLY for continuity, NEVER re-translate." & @CRLF & _
			"- CURRENT BATCH: numbered lines with internal speaker metadata [M], [F], [M|shouting], etc." & @CRLF & _
			"- CONTEXT AFTER (optional): first source lines of the next batch - use ONLY for split sentences, NEVER translate." & @CRLF & @CRLF & _
			"Rules:" & @CRLF & _
			"1. Translate 100% of every numbered line in CURRENT BATCH into natural, spoken {{LANG}} suitable for voice-over." & @CRLF & _
			"2. Collapse 3 or more repeated exclamations into 1-2 natural words." & @CRLF & _
			"3. {{YO_RULE}}" & @CRLF & _
			"4. NEVER leave untranslated characters, Hangul, Kanji, Kana, or foreign words from the source language." & @CRLF & _
			"5. STRICTLY NEVER output speaker tags, brackets, gender labels, or emotion/tone words from metadata." & @CRLF & _
			"6. If a line starts with ""- "", keep ""- "" at the start." & @CRLF & _
			"7. Preserve exact line numbering (1: ..., 2: ...) and exact line count of CURRENT BATCH. Output ONLY the translated numbered lines."

	If Not FileExists($g_sSrtTransPromptFile) Then
		DirCreate($g_sPromptsDir)
		_WriteUtf8NoBom($g_sSrtTransPromptFile, $sDefault)
		_Log("[SRT] Создан шаблон промпта перевода: " & $g_sSrtTransPromptFile)
	EndIf

	Local $sTpl = _ReadTextAutoEncoding($g_sSrtTransPromptFile)
	If StringStripWS($sTpl, 3) = "" Then $sTpl = $sDefault

	Local $sYoRule = ($sLangSuffix = "ru") _
			? "Use the Russian letter ""ё"" where appropriate (ещё, всё, идёт, её, тёмный, серьёзный, вперёд, etc.)." _
			: "Use standard natural spelling and punctuation for " & $sLangEng & "."

	$sTpl = StringReplace($sTpl, "{{LANG}}", $sLangEng)
	$sTpl = StringReplace($sTpl, "{{YO_RULE}}", $sYoRule)
	Return $sTpl
EndFunc

Func _SrtHasUntranslatedScript($sText, $sLangSuffix)
	If $sText = "" Then Return False
	; 1. Чужие нелатинские алфавиты (CJK, Hangul, Kana, арабский, иврит, тайский, деванагари, греческий)
	If StringRegExp($sText, "[\x{0370}-\x{03FF}\x{0590}-\x{06FF}\x{0900}-\x{0E7F}\x{1100}-\x{11FF}\x{2E80}-\x{9FFF}\x{AC00}-\x{D7AF}\x{F900}-\x{FAFF}]") Then Return True
	; 2. Для кириллических языков (ru/tt/kk): ловим латинские слова от 4 букв или 2+ латинских слова подряд даже внутри русской строки
	; (короткие аббревиатуры капсом вроде UDT, WBA, KBO, MMA, VIP, OK не считаются ошибкой)
	If $sLangSuffix = "ru" Or $sLangSuffix = "tt" Or $sLangSuffix = "kk" Then
		Local $sChkLat = StringRegExpReplace($sText, "\b[A-Z]{2,3}\b", "")
		If StringRegExp($sChkLat, "[A-Za-z]{4,}") Then Return True
		If StringRegExp($sChkLat, "\b[A-Za-z]{2,}\s+[A-Za-z]{2,}\b") Then Return True
	EndIf
	Return False
EndFunc

Func _SrtSanitizeTranslatedLine($sLine, $sGenCode)
	Local $sVal = StringStripWS($sLine, 3)
	; Детерминированная зачистка утечек метаданных и артефактов формата (AutoIt + RegExp)
	$sVal = StringStripWS(StringRegExpReplace($sVal, "(?i)^\[\s*[MF](?:\s*\|[^\]]+)?\s*\]\s*:?\s*", ""), 3)
	$sVal = StringStripWS(StringRegExpReplace($sVal, "(?i)^\[?(?:fe)?male(?:\s+speaker)?(?:\s*,\s*tone\s*:\s*[^\]]+)?\]?\s*:?\s*", ""), 3)
	$sVal = StringStripWS(StringRegExpReplace($sVal, "(?iu)^\(\s*(?:кричит|радостно|грустно|восторженно|устал(?:о|а)?|зло(?:й|бно)?|испуганно|тихо|шёпотом|шепотом|спокойно|нервно|возбуждённо|возбужденно|сердито|с\s+усталостью|с\s+грустью)\s*\)\s*:?\s*", ""), 3)
	$sVal = StringStripWS(StringRegExpReplace($sVal, "(?iu)^\*\s*(?:кричит|радостно|грустно|восторженно|устало|зло|испуганно)\s*\*\s*:?\s*", ""), 3)
	$sVal = StringReplace($sVal, ChrW(0x2014), "-")
	$sVal = StringReplace($sVal, ChrW(0x2013), "-")
	$sVal = StringRegExpReplace($sVal, "[ \t]{2,}", " ")
	If $sGenCode = "F" Then
		$sVal = StringRegExpReplace($sVal, "(?iu)\b(спортивн|модн|топ|известн|лучш|главн|популярн)ый\s+модель\b", "$1ая модель")
	EndIf
	Return StringStripWS($sVal, 3)
EndFunc

Func _SrtLlmTranslateBatchRequest($sSysPrompt, $sUserText, $fTemp = 0.2, $iMaxTokens = 1024)
	Local $sJson = '{"temperature":' & StringFormat("%.2f", $fTemp) & ',"repeat_penalty":1.12,"max_tokens":' & Int($iMaxTokens) & ',"messages":[' & _
			'{"role":"system","content":"' & _JsonEscape($sSysPrompt) & '"},' & _
			'{"role":"user","content":"' & _JsonEscape($sUserText) & '"}' & _
			']}'

	Local $oHttp = ObjCreate("WinHttp.WinHttpRequest.5.1")
	If Not IsObj($oHttp) Then Return ""

	Local $oErr = ObjEvent("AutoIt.Error", "_DummyComErr")
	$oHttp.SetTimeouts(10000, 10000, 30000, 180000)
	$oHttp.Open("POST", $g_sLlamaUrl & "/v1/chat/completions", True)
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
			_Log("[SRT] ОШИБКА: таймаут ответа LLM (180 сек).")
			Return ""
		EndIf
	WEnd

	If @error Or $oHttp.Status <> 200 Then
		_Log("[SRT] HTTP ошибка llama-server: статус " & $oHttp.Status)
		Return ""
	EndIf

	Local $sResp = BinaryToString($oHttp.ResponseBody, 4)
	#forceref $oErr
	Return _JsonExtractContent($sResp)
EndFunc

Func _SrtRetranslateSingleLineBounded($sText, $sLangEng, $sLangSuffix, $sGenCode, $sOrigSource = "")
	Local $sCur = $sText
	Local $sPromptSrc = ($sOrigSource <> "") ? $sOrigSource : $sText
	Local $sYoRule = ($sLangSuffix = "ru") ? "Use natural Russian Cyrillic spelling and transliterate foreign names/titles into Cyrillic (no Latin words). " : ""
	For $try = 1 To $g_iSrtRetransMaxRetries
		If $g_bStopRequested Then ExitLoop
		Local $fTemp = ($try = 1) ? 0.2 : 0.4
		Local $sFix = _SrtLlmTranslateBatchRequest( _
				"Translate this single line 100% into " & $sLangEng & " with NO untranslated characters or foreign scripts. " & $sYoRule & "Reply ONLY with the translated text.", _
				$sPromptSrc, $fTemp, 256)
		If $sFix <> "" Then
			Local $sCand = _SrtSanitizeTranslatedLine($sFix, $sGenCode)
			Local $iMaxOkLen = StringLen($sPromptSrc) * 4 + 40
			If $iMaxOkLen > 300 Then $iMaxOkLen = 300
			If $sCand <> "" And StringLen($sCand) <= $iMaxOkLen Then
				$sCur = $sCand
				If Not _SrtHasUntranslatedScript($sCur, $sLangSuffix) Then ExitLoop
			EndIf
		EndIf
	Next

	; Страховка регэкспом: если после попыток в кириллической строке остался короткий чужой хвост (<= $g_iSrtNonLatinMaxDel симв.), вырезаем его
	If ($sLangSuffix = "ru" Or $sLangSuffix = "tt" Or $sLangSuffix = "kk") And StringRegExp($sCur, "[А-Яа-яЁё]") Then
		Local $sForPat = "[\x{0370}-\x{03FF}\x{0590}-\x{06FF}\x{0900}-\x{0E7F}\x{1100}-\x{11FF}\x{2E80}-\x{9FFF}\x{AC00}-\x{D7AF}\x{F900}-\x{FAFF}]+"
		Local $aForM = StringRegExp($sCur, $sForPat, 3)
		If IsArray($aForM) Then
			For $m = 0 To UBound($aForM) - 1
				If StringLen($aForM[$m]) <= $g_iSrtNonLatinMaxDel Then
					$sCur = StringReplace($sCur, $aForM[$m], "", 1)
				EndIf
			Next
			$sCur = StringRegExpReplace($sCur, "[ \t]{2,}", " ")
			$sCur = StringRegExpReplace($sCur, "\s+([,\.!\?;:])", "$1")
			$sCur = StringRegExpReplace($sCur, ",\s*,+", ",")
			$sCur = StringStripWS($sCur, 3)
		EndIf
	EndIf

	Return $sCur
EndFunc

Func _SrtRewriteTransCache($sTransCache, ByRef $aTranslated, ByRef $aHasTrans)
	Local $sOut = ""
	For $i = 0 To UBound($aTranslated) - 1
		If $aHasTrans[$i] Then
			$sOut &= $i & @TAB & StringReplace(StringReplace($aTranslated[$i], @CRLF, "\n"), @LF, "\n") & @CRLF
		EndIf
	Next
	_WriteUtf8NoBom($sTransCache, $sOut)
EndFunc

Func _SrtRunTranslate()
	Local $sSrtPath = StringStripWS(GUICtrlRead($idInSrt), 3)
	Local $sVidPath = StringStripWS(GUICtrlRead($idInVideo), 3)
	Local $sLangUi  = StringStripWS(GUICtrlRead($idCmbSrtLang), 3)

	If $sSrtPath = "" Or Not FileExists($sSrtPath) Then
		MsgBox(48, "Перевод SRT", "Сначала выберите файл субтитров (.srt).", 0, $hGUI)
		Return
	EndIf
	If $sLangUi = "" Then $sLangUi = "Русский"
	If Not FileExists($g_sLlamaExe) Then
		MsgBox(16, "Перевод SRT", "Не найден " & $g_sLlamaExe, 0, $hGUI)
		Return
	EndIf
	If Not _EnsureModelAvailable($g_sLlmModel, "llm") Then
		MsgBox(48, "Перевод SRT", "Не выбрана LLM-модель (.gguf)." & @CRLF & "Укажите путь в кнопке «Настройки...».", 0, $hGUI)
		Return
	EndIf

	$g_bStopRequested = False
	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Парсинг и очистка субтитров...")

	Local $aBlocks = _SrtParseFile($sSrtPath)
	Local $iN = UBound($aBlocks)
	If $iN = 0 Then
		_FinishPipeline("[SRT] ОШИБКА: не найдено ни одного блока субтитров в " & $sSrtPath)
		Return
	EndIf

	Local $sLangSuffix = "", $sLangEng = ""
	_SrtGetLangInfo($sLangUi, $sLangSuffix, $sLangEng)

	Local $sProjDir = _SrtGetProjDir($sSrtPath, $sVidPath)
	_SrtSaveProjectMeta($sProjDir, $sSrtPath, "", $sVidPath, $sLangUi, "", "")
	_Log("[SRT] Старт перевода v16 (" & $iN & " блоков) -> " & $sLangUi & " (" & $sLangSuffix & ")")

	Local $aMeta[1][4]
	If Not _SrtEnsureOmniAnalysis($aBlocks, $sVidPath, $sProjDir, $aMeta) Then
		_FinishPipeline("[SRT] Перевод остановлен на этапе анализа аудио (кэш сохранен).")
		Return
	EndIf

	Local $bHasMeta = (UBound($aMeta, 0) = 2)
	Local $iMetaRows = $bHasMeta ? UBound($aMeta, 1) : 0
	If $bHasMeta And $iMetaRows < $iN Then
		ReDim $aMeta[$iN][4]
		$iMetaRows = $iN
	EndIf

	; === Чекпоинт 0: Глоссарий (режим сериала или авто-генерация Прохода 0) ===
	Local $bLlamaStarted = False
	Local $sGlossary = _SrtEnsureGlossary($sProjDir, $sSrtPath, $sVidPath, $aBlocks, $sLangEng, $sLangSuffix, $bLlamaStarted)
	If $g_bStopRequested Then
		If $bLlamaStarted Then _LlamaStop(True)
		_FinishPipeline("[SRT] Перевод остановлен пользователем на этапе глоссария.")
		Return
	EndIf

	; === Чекпоинт 1: Чистый пакетный перевод (trans_<lang>.tsv) ===
	Local $sTransCache = $sProjDir & "\trans_" & $sLangSuffix & ".tsv"
	Local $sCkptRetrans = $sProjDir & "\trans_" & $sLangSuffix & "_retrans.done"
	Local $sCkptYo      = $sProjDir & "\trans_" & $sLangSuffix & "_yo.done"

	Local $aTranslated[$iN]
	Local $aHasTrans[$iN]
	For $i = 0 To $iN - 1
		$aTranslated[$i] = ""
		$aHasTrans[$i] = False
	Next

	If FileExists($sTransCache) Then
		Local $sRawTC = _ReadTextAutoEncoding($sTransCache)
		$sRawTC = StringReplace(StringReplace($sRawTC, @CRLF, @LF), @CR, @LF)
		Local $aTCL = StringSplit($sRawTC, @LF, 2)
		For $c = 0 To UBound($aTCL) - 1
			Local $sL = $aTCL[$c]
			If $sL = "" Then ContinueLoop
			Local $iTab = StringInStr($sL, @TAB)
			If $iTab < 2 Then ContinueLoop
			Local $iIdx = Int(StringLeft($sL, $iTab - 1))
			If $iIdx >= 0 And $iIdx < $iN Then
				$aTranslated[$iIdx] = StringReplace(StringMid($sL, $iTab + 1), "\n", @CRLF)
				$aHasTrans[$iIdx] = True
			EndIf
		Next
	EndIf

	Local $aPending[0]
	For $i = 0 To $iN - 1
		If $aBlocks[$i][5] = "" Then
			$aTranslated[$i] = ""
			$aHasTrans[$i] = True
		ElseIf Not $aHasTrans[$i] Then
			_ArrayAdd($aPending, $i)
		EndIf
	Next

	Local $iPendCnt = UBound($aPending)
	If $iPendCnt > 0 Then
		If Not $bLlamaStarted Then
			If Not _LlamaStart($g_sLlmModel, 128) Then
				_FinishPipeline("[SRT] ОШИБКА: не удалось запустить llama-server с LLM-моделью.")
				Return
			EndIf
			$bLlamaStarted = True
		EndIf

		Local $sSysPrompt = _SrtLoadTranslatePrompt($sLangEng, $sLangSuffix)
		If $sGlossary <> "" Then
			$sSysPrompt &= @CRLF & @CRLF & "GLOSSARY:" & @CRLF & $sGlossary
		EndIf

		_PreventSleep(True)
		Local $iBatchSz = ($g_iSrtTransBatch > 0) ? $g_iSrtTransBatch : 12
		Local $iBatches = Ceiling($iPendCnt / $iBatchSz)
		Local $hTimer = TimerInit()
		_UpdateProgressTimer($hTimer, 0, $iPendCnt)
		Local $iDoneCnt = 0

		For $b = 0 To $iBatches - 1
			If $g_bStopRequested Then ExitLoop

			Local $iStart = $b * $iBatchSz
			Local $iEnd = $iStart + $iBatchSz - 1
			If $iEnd >= $iPendCnt Then $iEnd = $iPendCnt - 1

			; Скользящее окно: CONTEXT BEFORE (последние 3 уже переведённые реплики)
			Local $sCtxBefore = ""
			Local $iFirstBlk = $aPending[$iStart]
			Local $iCtxTaken = 0
			For $cb = $iFirstBlk - 1 To 0 Step -1
				If $aHasTrans[$cb] And $aTranslated[$cb] <> "" Then
					Local $sOneB = StringReplace(StringReplace($aTranslated[$cb], @CRLF, " "), @LF, " ")
					$sCtxBefore = $sOneB & ($sCtxBefore <> "" ? @LF & $sCtxBefore : "")
					$iCtxTaken += 1
					If $iCtxTaken >= 3 Then ExitLoop
				EndIf
			Next

			; Скользящее окно: CONTEXT AFTER (первые 3 исходные реплики после пачки)
			Local $sCtxAfter = ""
			Local $iLastBlk = $aPending[$iEnd]
			Local $iAfterTaken = 0
			For $ca = $iLastBlk + 1 To $iN - 1
				If $aBlocks[$ca][5] <> "" Then
					Local $sOneA = StringReplace($aBlocks[$ca][5], @LF, " ")
					$sCtxAfter &= ($sCtxAfter <> "" ? @LF : "") & $sOneA
					$iAfterTaken += 1
					If $iAfterTaken >= 3 Then ExitLoop
				EndIf
			Next

			Local $sBatchLines = ""
			Local $aLineMap[0][3]
			Local $iLineNo = 0

			For $p = $iStart To $iEnd
				Local $iBlk = $aPending[$p]
				Local $sClean = $aBlocks[$iBlk][5]
				If _SrtIsDialogueBlock($sClean) Then
					Local $aSub = StringSplit($sClean, @LF, 2)
					For $s = 0 To UBound($aSub) - 1
						Local $sSubL = StringStripWS($aSub[$s], 3)
						If $sSubL = "" Then ContinueLoop
						$iLineNo += 1
						Local $sGenCode = "M", $sEmoCode = "neutral"
						If $bHasMeta And $iBlk < $iMetaRows Then
							If $s = 0 Then
								$sGenCode = $aMeta[$iBlk][0]
								$sEmoCode = $aMeta[$iBlk][1]
							Else
								$sGenCode = $aMeta[$iBlk][2]
								$sEmoCode = $aMeta[$iBlk][3]
							EndIf
						EndIf
						Local $sRoleCtx = _SrtRoleLabelFromMeta($sGenCode, $sEmoCode)
						If $sBatchLines <> "" Then $sBatchLines &= @LF
						$sBatchLines &= $iLineNo & " [" & $sRoleCtx & "]: " & $sSubL
						Local $iM = UBound($aLineMap)
						ReDim $aLineMap[$iM + 1][3]
						$aLineMap[$iM][0] = $iBlk
						$aLineMap[$iM][1] = $s
						$aLineMap[$iM][2] = 1
					Next
				Else
					$iLineNo += 1
					Local $sOne = StringStripWS(StringRegExpReplace($sClean, "\s*\n\s*", " "), 3)
					Local $sGenCode = "M", $sEmoCode = "neutral"
					If $bHasMeta And $iBlk < $iMetaRows Then
						$sGenCode = $aMeta[$iBlk][0]
						$sEmoCode = $aMeta[$iBlk][1]
					EndIf
					Local $sRoleCtx = _SrtRoleLabelFromMeta($sGenCode, $sEmoCode)
					If $sBatchLines <> "" Then $sBatchLines &= @LF
					$sBatchLines &= $iLineNo & " [" & $sRoleCtx & "]: " & $sOne
					Local $iM = UBound($aLineMap)
					ReDim $aLineMap[$iM + 1][3]
					$aLineMap[$iM][0] = $iBlk
					$aLineMap[$iM][1] = 0
					$aLineMap[$iM][2] = 0
				EndIf
			Next

			If $iLineNo <= 0 Then ContinueLoop

			Local $sUserPayload = ""
			If $sCtxBefore <> "" Then
				$sUserPayload &= "CONTEXT BEFORE:" & @LF & $sCtxBefore & @LF & @LF
			EndIf
			$sUserPayload &= "CURRENT BATCH:" & @LF & $sBatchLines
			If $sCtxAfter <> "" Then
				$sUserPayload &= @LF & @LF & "CONTEXT AFTER:" & @LF & $sCtxAfter
			EndIf

			GUICtrlSetData($idLblStatus, "Перевод SRT (" & $sLangUi & "): пачка " & ($b + 1) & " / " & $iBatches)
			_Log("[SRT] Перевод пачки " & ($b + 1) & "/" & $iBatches & " (строк: " & $iLineNo & ")...")

			Local $sResp = _SrtLlmTranslateBatchRequest($sSysPrompt, $sUserPayload)
			If $g_bStopRequested Then ExitLoop

			Local $aParsed[$iLineNo]
			For $k = 0 To $iLineNo - 1
				$aParsed[$k] = ""
			Next
			Local $iParsedCnt = 0
			If $sResp <> "" Then
				Local $aRL = StringSplit(StringReplace(StringReplace($sResp, @CRLF, @LF), @CR, @LF), @LF, 2)
				For $r = 0 To UBound($aRL) - 1
					Local $aRM = StringRegExp($aRL[$r], "^\s*(\d+)\s*[:\.\)]\s*(.+)$", 1)
					If Not @error And IsArray($aRM) Then
						Local $iNum = Int($aRM[0]) - 1
						If $iNum >= 0 And $iNum < $iLineNo Then
							Local $sGenForRow = "M"
							Local $iBlkM = $aLineMap[$iNum][0]
							Local $iSubM = $aLineMap[$iNum][1]
							If $bHasMeta And $iBlkM < $iMetaRows Then
								$sGenForRow = ($iSubM = 0) ? $aMeta[$iBlkM][0] : $aMeta[$iBlkM][2]
							EndIf
							Local $sVal = _SrtSanitizeTranslatedLine($aRM[1], $sGenForRow)
							If $sVal <> "" And $aParsed[$iNum] = "" Then $iParsedCnt += 1
							$aParsed[$iNum] = $sVal
						EndIf
					EndIf
				Next
			EndIf

			; Авто-повтор пачки, если LLM вернула ответ не по формату
			If Not $g_bStopRequested And $iLineNo >= 4 And $iParsedCnt < Ceiling($iLineNo / 2) Then
				_Log("[SRT] Пачка " & ($b + 1) & ": распарсено " & $iParsedCnt & "/" & $iLineNo & " -> повторный запрос...")
				Local $sRetryResp = _SrtLlmTranslateBatchRequest($sSysPrompt, $sUserPayload)
				If Not $g_bStopRequested And $sRetryResp <> "" Then
					Local $aRL2 = StringSplit(StringReplace(StringReplace($sRetryResp, @CRLF, @LF), @CR, @LF), @LF, 2)
					For $r = 0 To UBound($aRL2) - 1
						Local $aRM2 = StringRegExp($aRL2[$r], "^\s*(\d+)\s*[:\.\)]\s*(.+)$", 1)
						If Not @error And IsArray($aRM2) Then
							Local $iNum2 = Int($aRM2[0]) - 1
							If $iNum2 >= 0 And $iNum2 < $iLineNo And $aParsed[$iNum2] = "" Then
								Local $sGen2 = "M"
								Local $iBlk2 = $aLineMap[$iNum2][0]
								Local $iSub2 = $aLineMap[$iNum2][1]
								If $bHasMeta And $iBlk2 < $iMetaRows Then
									$sGen2 = ($iSub2 = 0) ? $aMeta[$iBlk2][0] : $aMeta[$iBlk2][2]
								EndIf
								$aParsed[$iNum2] = _SrtSanitizeTranslatedLine($aRM2[1], $sGen2)
							EndIf
						EndIf
					Next
				EndIf
			EndIf

			Local $hTC = FileOpen($sTransCache, 1 + 256)
			For $p = $iStart To $iEnd
				Local $iBlk = $aPending[$p]
				Local $sBlkOut = ""
				For $k = 0 To $iLineNo - 1
					If $aLineMap[$k][0] <> $iBlk Then ContinueLoop
					Local $sPart = $aParsed[$k]
					If $sPart <> "" Then
						If $aLineMap[$k][2] = 1 And Not StringRegExp($sPart, "^\-\s+") Then
							$sPart = "- " & StringStripWS(StringRegExpReplace($sPart, "^\-+\s*", ""), 3)
						EndIf
						If $sBlkOut <> "" Then $sBlkOut &= @CRLF
						$sBlkOut &= $sPart
					EndIf
				Next
				If $sBlkOut = "" Then
					$sBlkOut = StringReplace($aBlocks[$iBlk][5], @LF, @CRLF)
					_Log("[SRT] ВНИМАНИЕ: блок #" & $aBlocks[$iBlk][0] & " не распарсен, оставлен оригинал (пойдёт в авто-доперевод).")
				EndIf
				$aTranslated[$iBlk] = $sBlkOut
				$aHasTrans[$iBlk] = True
				If $hTC <> -1 Then
					FileWriteLine($hTC, $iBlk & @TAB & StringReplace(StringReplace($sBlkOut, @CRLF, "\n"), @LF, "\n"))
				EndIf
				$iDoneCnt += 1
			Next
			If $hTC <> -1 Then FileClose($hTC)

			GUICtrlSetData($idProgress, Round(($iDoneCnt / $iPendCnt) * 85))
			_UpdateProgressTimer($hTimer, $iDoneCnt, $iPendCnt)
		Next
		_PreventSleep(False)
	Else
		_Log("[SRT] Все блоки уже переведены (загружены из кэша " & $sTransCache & ").")
	EndIf

	If $g_bStopRequested Then
		If $bLlamaStarted Then _LlamaStop(True)
		_FinishPipeline("[SRT] Перевод остановлен пользователем (чекпоинт сохранён в кэше).")
		Return
	EndIf

	; === Чекпоинт 2: Детерминированный отлов (RegExp) непереведённых строк + лимит попыток (макс. 2) ===
	If Not FileExists($sCkptRetrans) Then
		Local $aBadIdx[0]
		For $i = 0 To $iN - 1
			If $aTranslated[$i] <> "" And _SrtHasUntranslatedScript($aTranslated[$i], $sLangSuffix) Then
				_ArrayAdd($aBadIdx, $i)
			EndIf
		Next

		Local $iBadCnt = UBound($aBadIdx)
		If $iBadCnt > 0 Then
			_Log("[SRT][RegExp] Найдено непереведённых блоков: " & $iBadCnt & ". Авто-доперевод (лимит " & $g_iSrtRetransMaxRetries & " попытки)...")
			If Not $bLlamaStarted Then
				If _LlamaStart($g_sLlmModel, 128) Then $bLlamaStarted = True
			EndIf
			If $bLlamaStarted Then
				Local $iFixedCnt = 0
				For $u = 0 To $iBadCnt - 1
					If $g_bStopRequested Then ExitLoop
					Local $iBIdx = $aBadIdx[$u]
					Local $sGenU = ($bHasMeta And $iBIdx < $iMetaRows) ? $aMeta[$iBIdx][0] : "M"
					GUICtrlSetData($idLblStatus, "Авто-доперевод хвостов (" & ($u + 1) & "/" & $iBadCnt & ")...")
					Local $sFixed = _SrtRetranslateSingleLineBounded($aTranslated[$iBIdx], $sLangEng, $sLangSuffix, $sGenU, $aBlocks[$iBIdx][5])
					If $sFixed <> "" And $sFixed <> $aTranslated[$iBIdx] Then
						$aTranslated[$iBIdx] = $sFixed
						If Not _SrtHasUntranslatedScript($sFixed, $sLangSuffix) Then $iFixedCnt += 1
					EndIf
				Next
				_SrtRewriteTransCache($sTransCache, $aTranslated, $aHasTrans)
				_Log("[SRT][RegExp] Авто-доперевод завершён: исправлено " & $iFixedCnt & " из " & $iBadCnt & ".")
			EndIf
		EndIf
		If Not $g_bStopRequested Then _WriteUtf8NoBom($sCkptRetrans, "OK")
	EndIf

	If $bLlamaStarted Then
		_LlamaStop(True)
		$bLlamaStarted = False
	EndIf

	If $g_bStopRequested Then
		_FinishPipeline("[SRT] Перевод остановлен пользователем.")
		Return
	EndIf

	; === Чекпоинт 3: Словарная ёфикация (для русского языка, без LLM) ===
	If $sLangSuffix = "ru" And Not FileExists($sCkptYo) Then
		GUICtrlSetData($idLblStatus, "Словарная ёфикация перевода...")
		Local $iYoChanged = 0
		For $i = 0 To $iN - 1
			If $aTranslated[$i] <> "" Then
				Local $sYo = _YoifyRussianText($aTranslated[$i])
				If $sYo <> $aTranslated[$i] Then
					$aTranslated[$i] = $sYo
					$iYoChanged += 1
				EndIf
			EndIf
		Next
		If $iYoChanged > 0 Then
			_SrtRewriteTransCache($sTransCache, $aTranslated, $aHasTrans)
			_Log("[SRT][Yo] Словарная ёфикация: обновлено блоков " & $iYoChanged & ".")
		EndIf
		_WriteUtf8NoBom($sCkptYo, "OK")
	EndIf

	_SrtCheckTransTsv($sTransCache, $sLangSuffix)

	Local $sOutSrt = StringRegExpReplace($sSrtPath, "(?i)\.srt$", "") & "_" & $sLangSuffix & ".srt"
	If StringLower($sOutSrt) = StringLower($sSrtPath) Then
		$sOutSrt = StringRegExpReplace($sSrtPath, "(?i)\.srt$", "") & "_" & $sLangSuffix & "_out.srt"
	EndIf

	Local $sSrtOutTxt = ""
	For $i = 0 To $iN - 1
		Local $sBody = ($aTranslated[$i] <> "") ? $aTranslated[$i] : StringReplace($aBlocks[$i][5], @LF, @CRLF)
		$sSrtOutTxt &= $aBlocks[$i][0] & @CRLF & $aBlocks[$i][3] & @CRLF & $sBody & @CRLF & @CRLF
	Next

	If _WriteUtf8NoBom($sOutSrt, $sSrtOutTxt) Then
		_SrtPostCheckFile($sOutSrt)
		; Бэкап сырого перевода до возможного авто-сжатия CPS (Правило #2)
		Local $sRawBackup = StringRegExpReplace($sOutSrt, "(?i)\.srt$", "") & "_raw.srt"
		If Not FileExists($sRawBackup) Then
			FileCopy($sOutSrt, $sRawBackup, 1)
			_Log("[SRT] Сохранён бэкап сырого перевода: " & StringRegExpReplace($sRawBackup, "^.*\\", ""))
		EndIf
		_SrtSaveProjectMeta($sProjDir, $sSrtPath, $sOutSrt, $sVidPath, $sLangUi, "", "")
		GUICtrlSetData($idInSrt, $sOutSrt)
		_SaveSettings()
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("[SRT] Перевод завершен! Сохранен: " & $sOutSrt)
	Else
		_FinishPipeline("[SRT] ОШИБКА: не удалось записать файл " & $sOutSrt)
	EndIf
EndFunc

; =========================================================
; 5. ПРЕД-ОЗВУЧНЫЙ ФИЛЬТР (.SRT НЕ МЕНЯЕТСЯ) И РЕЖИССЁРСКИЕ ТЕГИ DRAMA 3
; =========================================================

Func _SrtFilterForeignScripts($sText, $sBlkLabel, ByRef $bHasLongTailOut)
	$bHasLongTailOut = False
	Local $sForPat = "[\x{0370}-\x{03FF}\x{0590}-\x{06FF}\x{0900}-\x{0E7F}\x{1100}-\x{11FF}\x{2E80}-\x{9FFF}\x{AC00}-\x{D7AF}\x{F900}-\x{FAFF}]+"
	Local $aMatches = StringRegExp($sText, $sForPat, 3)
	If @error Or Not IsArray($aMatches) Then Return $sText

	Local $sOut = $sText
	For $m = 0 To UBound($aMatches) - 1
		Local $sFrag = $aMatches[$m]
		If StringLen($sFrag) <= $g_iSrtNonLatinMaxDel Then
			$sOut = StringReplace($sOut, $sFrag, "", 1)
			_Log('[SRT-Filter] Блок #' & $sBlkLabel & ': удалён короткий хвост (<=' & $g_iSrtNonLatinMaxDel & ' симв.): "' & $sFrag & '"')
		Else
			$bHasLongTailOut = True
		EndIf
	Next

	$sOut = StringRegExpReplace($sOut, "[ \t]{2,}", " ")
	$sOut = StringStripWS($sOut, 3)
	Return $sOut
EndFunc

Func _SrtPrepareSegmentsForDub(ByRef $aItemsText, ByRef $aItemsBlkNo, $sProjDir)
	Local $iCnt = UBound($aItemsText)
	If $iCnt = 0 Then Return True

	Local $sCacheFile = $sProjDir & "\pron_cache.tsv"
	Local $oCache = ObjCreate("Scripting.Dictionary")
	Local $bHasDict = IsObj($oCache)

	If $bHasDict And FileExists($sCacheFile) Then
		Local $sRawC = _ReadTextAutoEncoding($sCacheFile)
		$sRawC = StringReplace(StringReplace($sRawC, @CRLF, @LF), @CR, @LF)
		Local $aCL = StringSplit($sRawC, @LF, 2)
		For $c = 0 To UBound($aCL) - 1
			Local $sL = $aCL[$c]
			If $sL = "" Then ContinueLoop
			Local $iTab = StringInStr($sL, @TAB)
			If $iTab < 2 Then ContinueLoop
			$oCache.Item(StringLeft($sL, $iTab - 1)) = StringMid($sL, $iTab + 1)
		Next
	EndIf

	Local $aNeedIdx[0]
	Local $aNeedTail[0]

	For $i = 0 To $iCnt - 1
		Local $sOrig = $aItemsText[$i]
		Local $bLongTail = False
		Local $sStep1 = _SrtFilterForeignScripts($sOrig, $aItemsBlkNo[$i], $bLongTail)
		$aItemsText[$i] = $sStep1

		Local $bHasLatOrNum = (StringRegExp($sStep1, "[A-Za-z0-9]") = 1)
		If Not $bHasLatOrNum And Not $bLongTail Then
			ContinueLoop
		EndIf

		If $bHasDict And $oCache.Exists($sStep1) Then
			Local $sCached = $oCache.Item($sStep1)
			If $sCached <> "" And $sCached <> $sStep1 Then
				Local $sTailMark = $bLongTail ? " [хвост в .srt]" : ""
				_Log('[SRT-Filter] Блок #' & $aItemsBlkNo[$i] & ' (кэш' & $sTailMark & '): "' & $sStep1 & '" -> "' & $sCached & '"')
				$aItemsText[$i] = $sCached
			EndIf
		Else
			_ArrayAdd($aNeedIdx, $i)
			_ArrayAdd($aNeedTail, $bLongTail ? 1 : 0)
		EndIf
	Next

	Local $iNeed = UBound($aNeedIdx)
	If $iNeed = 0 Then Return True

	If Not FileExists($g_sLlamaExe) Or $g_sLlmModel = "" Or Not FileExists($g_sLlmModel) Then
		_Log("[SRT-Filter] ВНИМАНИЕ: LLM-модель не задана - латиница/цифры/хвосты (" & $iNeed & " реплик) пойдут без прописи.")
		Return True
	EndIf

	If Not _LlamaStart($g_sLlmModel, 0) Then
		_Log("[SRT-Filter] ВНИМАНИЕ: не удалось запустить LLM для пред-озвучного фильтра - продолжаем без прописи.")
		Return True
	EndIf

	Local $sSysPrompt = "Ты - корректор текста перед русской озвучкой (TTS). " & _
			"Для каждой пронумерованной строки подготовь её к чтению вслух на русском языке:" & @LF & _
			"1. Все цифры, числа, даты, время и проценты напиши русскими словами в правильном падеже." & @LF & _
			"2. Все английские слова, бренды и аббревиатуры передай естественной русской фонетикой/прописью в нужном падеже." & @LF & _
			"3. Если встретились слова на других алфавитах (корейский, японский, китайский и т.д.), переведи их на русский по смыслу, а если прямого русского аналога нет (термин вроде калистеники, эндуро, имя собственное) - дай естественную русскую транслитерацию в нужном падеже." & @LF & _
			"4. Всегда используй русскую букву «ё» в очевидных словах (ещё, всё, идёт, её и т.д.)." & @LF & _
			"5. НЕ меняй остальной русский текст, сохраняй ведущий дефис '- ' если он есть, НЕ добавляй теги и комментарии." & @LF & _
			"Верни ТОЛЬКО пронумерованные строки вида '1: текст'."

	Local $iBatchSz = 12
	Local $iBatches = Ceiling($iNeed / $iBatchSz)
	_Log("[SRT-Filter] Пред-озвучная обработка через LLM: " & $iNeed & " реплик (пачек: " & $iBatches & ")...")

	For $b = 0 To $iBatches - 1
		If $g_bStopRequested Then ExitLoop

		Local $iS = $b * $iBatchSz
		Local $iE = $iS + $iBatchSz - 1
		If $iE >= $iNeed Then $iE = $iNeed - 1

		Local $sPayload = ""
		Local $iLocalN = 0
		For $k = $iS To $iE
			$iLocalN += 1
			If $sPayload <> "" Then $sPayload &= @LF
			$sPayload &= $iLocalN & ": " & $aItemsText[$aNeedIdx[$k]]
		Next

		GUICtrlSetData($idLblStatus, "Пред-озвучный фильтр LLM: пачка " & ($b + 1) & " / " & $iBatches)
		Local $sResp = _SrtLlmTranslateBatchRequest($sSysPrompt, $sPayload)
		If $g_bStopRequested Then ExitLoop

		If $sResp <> "" Then
			Local $aRL = StringSplit(StringReplace(StringReplace($sResp, @CRLF, @LF), @CR, @LF), @LF, 2)
			Local $hC = FileOpen($sCacheFile, 1 + 256)
			For $r = 0 To UBound($aRL) - 1
				Local $aRM = StringRegExp($aRL[$r], "^\s*(\d+)\s*[:\.\)]\s*(.+)$", 1)
				If Not @error And IsArray($aRM) Then
					Local $iNum = Int($aRM[0]) - 1
					If $iNum >= 0 And $iNum < $iLocalN Then
						Local $iGlobalArrIdx = $aNeedIdx[$iS + $iNum]
						Local $bWasTail = ($aNeedTail[$iS + $iNum] = 1)
						Local $sBefore = $aItemsText[$iGlobalArrIdx]
						Local $sAfter  = StringStripWS($aRM[1], 3)
						$sAfter = StringRegExpReplace($sAfter, "\[[^\]]*\]|<[^>]*>", "")
						$sAfter = StringStripWS($sAfter, 3)

						If $sAfter <> "" Then
							$aItemsText[$iGlobalArrIdx] = $sAfter
							If $bHasDict Then $oCache.Item($sBefore) = $sAfter
							If $hC <> -1 Then FileWriteLine($hC, $sBefore & @TAB & $sAfter)
							Local $sTailTag = $bWasTail ? " [хвост в .srt]" : ""
							_Log('[SRT-Filter] Блок #' & $aItemsBlkNo[$iGlobalArrIdx] & $sTailTag & ': "' & $sBefore & '" -> "' & $sAfter & '"')
						EndIf
					EndIf
				EndIf
			Next
			If $hC <> -1 Then FileClose($hC)
		EndIf
	Next

	_LlamaStop(True)
	Return (Not $g_bStopRequested)
EndFunc

Func _SrtFormatSegmentTextWithTags($sText, $sGen, $sEmo, $fDurSec)
	$sText = StringStripWS($sText, 3)
	If $sText = "" Then Return ""

	; Начальный дефис диалога "- " всегда ставится ДО квадратных скобок
	Local $sLeadDash = ""
	If StringRegExp($sText, "^\-\s+") Then
		$sLeadDash = "- "
		$sText = StringStripWS(StringRegExpReplace($sText, "^\-+\s*", ""), 3)
	EndIf

	; Убираем ведущую запятую/пробелы, чтобы запятая не шла сразу после "]"
	$sText = StringStripWS(StringRegExpReplace($sText, "^[,\s]+", ""), 3)
	If $sText = "" Then Return ""

	Local $sLowEmo = StringLower(StringStripWS($sEmo, 3))
	If $sLowEmo = "" Then $sLowEmo = "neutral"

	If $sLowEmo = "whispering" Or $sLowEmo = "whisper" Or $sLowEmo = "quiet" Then
		Return $sLeadDash & "<whisper> " & $sText & " <whisper>"
	EndIf

	Local $sTags = ""
	Local $bNoConv = ($sLowEmo = "shouting" Or $sLowEmo = "yelling" Or $sLowEmo = "screaming" Or _
			$sLowEmo = "laughing" Or $sLowEmo = "panicked")

	If Not $bNoConv Then
		$sTags = "conversational"
	EndIf

	If $sGen = "F" And $sLowEmo <> "angry" And $sLowEmo <> "furious" And $sLowEmo <> "shouting" And $sLowEmo <> "yelling" And $sLowEmo <> "screaming" And $sLowEmo <> "panicked" Then
		$sTags &= ($sTags <> "" ? ", " : "") & "warm"
	EndIf

	Local $iTextLen = StringLen($sText)
	Local $bIsQuestion = (StringRight($sText, 1) = "?")
	Local $bIsExcl = (StringInStr($sText, "!") > 0)
	If $sLowEmo = "neutral" And $iTextLen <= 25 And Not $bIsQuestion And Not $bIsExcl Then
		$sTags &= ($sTags <> "" ? ", " : "") & "dry"
	EndIf

	If $bIsQuestion And Not $bNoConv Then
		$sTags &= ($sTags <> "" ? ", " : "") & "ironic"
	EndIf

	If $fDurSec >= 0.4 Then
		Local $fCps = $iTextLen / $fDurSec
		If $fCps > 16.0 Then
			$sTags &= ($sTags <> "" ? ", " : "") & "brisk"
		ElseIf $fCps >= 13.0 Then
			$sTags &= ($sTags <> "" ? ", " : "") & "expressive storytelling"
		EndIf
	EndIf

	Local $sEmoAdd = ""
	Switch $sLowEmo
		Case "excited", "enthusiastic", "energetic"
			$sEmoAdd = "excited"
		Case "angry", "furious", "annoyed", "irritated"
			$sEmoAdd = "angry"
		Case "shouting", "yelling", "screaming"
			$sEmoAdd = "fierce, shouting"
		Case "tense", "nervous", "anxious", "worried"
			$sEmoAdd = "tense"
		Case "sad", "melancholic", "crying", "sorrowful"
			$sEmoAdd = "sad"
		Case "laughing", "amused", "happy", "cheerful", "joyful"
			$sEmoAdd = "lively, laughing"
		Case "tired", "exhausted", "weary"
			$sEmoAdd = "weary"
		Case "surprised", "shocked", "amazed"
			$sEmoAdd = "surprised"
		Case "fearful", "scared", "afraid"
			$sEmoAdd = "fearful, shaky"
		Case "panicked"
			$sEmoAdd = "panicked, urgent, fast-paced"
	EndSwitch
	If $sEmoAdd <> "" Then
		$sTags &= ($sTags <> "" ? ", " : "") & $sEmoAdd
	EndIf

	If $sTags = "" Then $sTags = "conversational"
	$sTags = StringRegExpReplace($sTags, "(?i)\b(?:fe)?male\s+voice\b,?\s*", "")
	$sTags = StringRegExpReplace($sTags, "(?i)\b(?:fe)?male\b,?\s*", "")
	$sTags = StringStripWS(StringRegExpReplace($sTags, ",\s*,", ","), 3)

	Local $sResult = $sLeadDash & "[" & $sTags & "] " & $sText
	$sResult = StringRegExpReplace($sResult, "\]\s*,\s*", "] ")
	Return $sResult
EndFunc

; =========================================================
; 6. ДВУГОЛОСАЯ ОЗВУЧКА SUBTITLES + СИНХРОНИЗАЦИЯ (ATEMPO <= 1.4)
; =========================================================

Func _SrtGetWavDurationMs($sWavPath)
	If Not FileExists($sWavPath) Then Return 0
	Local $hF = FileOpen($sWavPath, 16)
	If $hF = -1 Then Return 0
	Local $dHead = FileRead($hF, 4096)
	FileClose($hF)

	Local $iLen = BinaryLen($dHead)
	If $iLen < 44 Then Return Int((FileGetSize($sWavPath) / 88200.0) * 1000)

	Local $tBuf = DllStructCreate("byte[" & $iLen & "]")
	DllStructSetData($tBuf, 1, $dHead)

	Local $iByteRate = 0
	Local $iDataSize = 0
	Local $iPos = 12

	While ($iPos + 8) <= $iLen
		Local $sTag = Chr(DllStructGetData($tBuf, 1, $iPos + 1)) & _
				Chr(DllStructGetData($tBuf, 1, $iPos + 2)) & _
				Chr(DllStructGetData($tBuf, 1, $iPos + 3)) & _
				Chr(DllStructGetData($tBuf, 1, $iPos + 4))
		Local $iChunkSz = BitOR( _
				DllStructGetData($tBuf, 1, $iPos + 5), _
				BitShift(DllStructGetData($tBuf, 1, $iPos + 6), -8), _
				BitShift(DllStructGetData($tBuf, 1, $iPos + 7), -16), _
				BitShift(DllStructGetData($tBuf, 1, $iPos + 8), -24))

		If $sTag = "fmt " And ($iPos + 20) <= $iLen Then
			$iByteRate = BitOR( _
					DllStructGetData($tBuf, 1, $iPos + 17), _
					BitShift(DllStructGetData($tBuf, 1, $iPos + 18), -8), _
					BitShift(DllStructGetData($tBuf, 1, $iPos + 19), -16), _
					BitShift(DllStructGetData($tBuf, 1, $iPos + 20), -24))
		ElseIf $sTag = "data" Then
			$iDataSize = $iChunkSz
			ExitLoop
		EndIf

		If $iChunkSz < 0 Then ExitLoop
		$iPos += 8 + $iChunkSz
		If Mod($iChunkSz, 2) = 1 Then $iPos += 1
	WEnd

	If $iByteRate > 0 And $iDataSize > 0 Then
		Return Round(($iDataSize / $iByteRate) * 1000)
	EndIf
	Return Round((FileGetSize($sWavPath) / 88200.0) * 1000)
EndFunc

Func _SrtExtractWavPcmBinary($sWavPath)
	Local $hF = FileOpen($sWavPath, 16)
	If $hF = -1 Then Return Binary("")
	Local $dAll = FileRead($hF)
	FileClose($hF)

	Local $iLen = BinaryLen($dAll)
	If $iLen < 44 Then Return Binary("")

	Local $iScanMax = ($iLen < 4096) ? $iLen : 4096
	Local $tBuf = DllStructCreate("byte[" & $iScanMax & "]")
	DllStructSetData($tBuf, 1, BinaryMid($dAll, 1, $iScanMax))

	Local $iPos = 12
	While ($iPos + 8) <= $iScanMax
		Local $sTag = Chr(DllStructGetData($tBuf, 1, $iPos + 1)) & _
				Chr(DllStructGetData($tBuf, 1, $iPos + 2)) & _
				Chr(DllStructGetData($tBuf, 1, $iPos + 3)) & _
				Chr(DllStructGetData($tBuf, 1, $iPos + 4))
		Local $iChunkSz = BitOR( _
				DllStructGetData($tBuf, 1, $iPos + 5), _
				BitShift(DllStructGetData($tBuf, 1, $iPos + 6), -8), _
				BitShift(DllStructGetData($tBuf, 1, $iPos + 7), -16), _
				BitShift(DllStructGetData($tBuf, 1, $iPos + 8), -24))
		If $sTag = "data" Then
			Local $iDataStart = $iPos + 9
			Local $iAvail = $iLen - $iDataStart + 1
			Local $iCopy = ($iChunkSz > 0 And $iChunkSz <= $iAvail) ? $iChunkSz : $iAvail
			$iCopy = $iCopy - Mod($iCopy, 2)
			Return BinaryMid($dAll, $iDataStart, $iCopy)
		EndIf
		If $iChunkSz < 0 Then ExitLoop
		$iPos += 8 + $iChunkSz
		If Mod($iChunkSz, 2) = 1 Then $iPos += 1
	WEnd

	Return Binary("")
EndFunc

Func _SrtWriteZeroBytes($hFile, $iBytes)
	If $iBytes <= 0 Then Return
	$iBytes = $iBytes - Mod($iBytes, 2)
	Local Const $iBufSz = 65536
	Local $tZero = DllStructCreate("byte[" & $iBufSz & "]")
	Local $dZero = DllStructGetData($tZero, 1)

	While $iBytes >= $iBufSz
		FileWrite($hFile, $dZero)
		$iBytes -= $iBufSz
	WEnd
	If $iBytes > 0 Then
		FileWrite($hFile, BinaryMid($dZero, 1, $iBytes))
	EndIf
EndFunc

Func _SrtMakeWavHeader($iDataBytes, $iSampleRate = 44100, $iChannels = 1, $iBits = 16)
	Local $tHdr = DllStructCreate("char riff[4];dword riffSize;char wave[4];char fmt[4];dword fmtSize;word audioFmt;word channels;dword sampleRate;dword byteRate;word blockAlign;word bitsPerSample;char data[4];dword dataSize")
	Local $iBlockAlign = $iChannels * ($iBits / 8)
	Local $iByteRate   = $iSampleRate * $iBlockAlign
	DllStructSetData($tHdr, "riff", "RIFF")
	DllStructSetData($tHdr, "riffSize", 36 + $iDataBytes)
	DllStructSetData($tHdr, "wave", "WAVE")
	DllStructSetData($tHdr, "fmt", "fmt ")
	DllStructSetData($tHdr, "fmtSize", 16)
	DllStructSetData($tHdr, "audioFmt", 1)
	DllStructSetData($tHdr, "channels", $iChannels)
	DllStructSetData($tHdr, "sampleRate", $iSampleRate)
	DllStructSetData($tHdr, "byteRate", $iByteRate)
	DllStructSetData($tHdr, "blockAlign", $iBlockAlign)
	DllStructSetData($tHdr, "bitsPerSample", $iBits)
	DllStructSetData($tHdr, "data", "data")
	DllStructSetData($tHdr, "dataSize", $iDataBytes)

	Local $tRaw = DllStructCreate("byte[44]", DllStructGetPtr($tHdr))
	Return DllStructGetData($tRaw, 1)
EndFunc

Func _SrtGetWavDurationMsFast($sWavPath)
	Local $h = FileOpen($sWavPath, 16)
	If $h = -1 Then Return 0
	Local $b = FileRead($h, 44)
	FileClose($h)
	If BinaryLen($b) < 44 Then Return 0
	If BinaryToString(BinaryMid($b, 1, 4)) <> "RIFF" Or BinaryToString(BinaryMid($b, 9, 4)) <> "WAVE" Then Return 0

	Local $iByteRate = Int(BinaryMid($b, 29, 4))
	If $iByteRate <= 0 Then Return 0

	Local $iFileSize = FileGetSize($sWavPath)
	Local $iDataSize = 0
	If BinaryToString(BinaryMid($b, 37, 4)) = "data" Then
		$iDataSize = Int(BinaryMid($b, 41, 4))
		If $iFileSize < ($iDataSize + 44) Then Return 0
	Else
		$iDataSize = $iFileSize - 44
	EndIf
	If $iDataSize <= 0 Then Return 0

	Return Int(Round(($iDataSize / $iByteRate) * 1000.0))
EndFunc

Func _SrtWriteBlocksToSrt($sSrtPath, ByRef $aBlocks)
	Local $sOut = ""
	For $i = 0 To UBound($aBlocks) - 1
		$sOut &= $aBlocks[$i][0] & @CRLF & $aBlocks[$i][3] & @CRLF & StringReplace($aBlocks[$i][5], @LF, @CRLF) & @CRLF & @CRLF
	Next
	Return _WriteUtf8NoBom($sSrtPath, $sOut)
EndFunc

Func _SrtAnalyzeSyncForecast(ByRef $aBlocks, $sWavDir, $sLangSuffix, _
		ByRef $iValidCntOut, ByRef $iSeriousOverOut, ByRef $iMinorOverOut, ByRef $iCascadesOut, _
		ByRef $aCulpritsOut, ByRef $aUntransOut, ByRef $sMajorReportOut, ByRef $sUntransReportOut)

	$iValidCntOut = 0
	$iSeriousOverOut = 0
	$iMinorOverOut = 0
	$iCascadesOut = 0
	Dim $aCulpritsOut[0][2] ; [k][0] = blockIdx, [k][1] = targetMaxChars
	Dim $aUntransOut[0]
	$sMajorReportOut = ""
	$sUntransReportOut = ""

	Local $iN = UBound($aBlocks)
	Local $aValid[0]
	For $i = 0 To $iN - 1
		If $aBlocks[$i][5] <> "" Then _ArrayAdd($aValid, $i)
	Next
	Local $iCnt = UBound($aValid)
	$iValidCntOut = $iCnt
	If $iCnt < 3 Then Return

	Local $iEffStart = 0
	Local $iConsec = 0
	Local $iPrevOverflow = 0

	For $k = 0 To $iCnt - 1
		Local $iIdx = $aValid[$k]
		Local $sTxt = $aBlocks[$iIdx][5]
		Local $sOneLine = StringReplace($sTxt, @LF, " / ")
		Local $sWavName = StringFormat("srt_%04d.wav", $iIdx + 1)

		; Проверка на непереведённый хвост (AutoIt + RegExp)
		If _SrtHasUntranslatedScript($sTxt, $sLangSuffix) Then
			_ArrayAdd($aUntransOut, $iIdx)
			$sUntransReportOut &= "Блок #" & $aBlocks[$iIdx][0] & " [" & $aBlocks[$iIdx][3] & "]" & @CRLF & _
					"  Текст: " & $sOneLine & @CRLF & _
					"  Совет: перевести вручную в .srt (авто-доперевод не справился)." & @CRLF & @CRLF
		EndIf

		Local $iOrigStart = $aBlocks[$iIdx][1]
		Local $iOrigEnd   = $aBlocks[$iIdx][2]
		If $iEffStart < $iOrigStart Then $iEffStart = $iOrigStart

		Local $iNextStart = ($k < $iCnt - 1) ? $aBlocks[$aValid[$k + 1]][1] : ($iOrigEnd + 10000)
		Local $sWavPath = $sWavDir & "\" & $sWavName

		Local $iEstMs = 0
		If FileExists($sWavPath) And FileGetSize($sWavPath) > 1000 Then
			$iEstMs = _SrtGetWavDurationMsFast($sWavPath)
		EndIf
		Local $iChars = StringLen(StringStripWS($sTxt, 7))
		If $iEstMs <= 0 Then
			Local $fOrigSec = ($iOrigEnd - $iOrigStart) / 1000.0
			If $fOrigSec < 0.4 Then $fOrigSec = 0.4
			Local $fRate = (($iChars / $fOrigSec) > 16.0) ? 16.0 : 14.0
			$iEstMs = Int(Round(($iChars / $fRate + 0.25) * 1000.0))
		EndIf

		Local $iAvailMs = $iNextStart - $iEffStart
		Local $iOwnSlotMs = $iNextStart - $iOrigStart
		Local $iMinMs = Int(Round($iEstMs / $g_fSrtMaxAtempo))

		If $iMinMs > $iAvailMs And $k < $iCnt - 1 Then
			Local $iOverMs = ($iEffStart + $iMinMs) - $iNextStart
			Local $bIsVictim = ($iPrevOverflow > 150 And $iChars < 25)

			If $iOverMs <= $g_iSrtMinorOverMs And $iConsec = 0 Then
				; Мелкий шум < 150 мс без каскада - не пугаем пользователя
				$iMinorOverOut += 1
				$iPrevOverflow = 0
				$iEffStart = $iEffStart + $iMinMs
			Else
				$iSeriousOverOut += 1
				$iConsec += 1
				If $iConsec = $g_iSrtMaxConsecShift Then $iCascadesOut += 1

				; Виновник для авто-сжатия (длинная фраза с реальным перехлёстом, а не короткая жертва каскада)
				If Not $bIsVictim And $iChars >= 25 And $iOverMs > 200 Then
					Local $fSlotSec = ($iOwnSlotMs > 400 ? $iOwnSlotMs : 400) / 1000.0
					Local $iTargetCh = Int(($fSlotSec * 14.0 * $g_fSrtMaxAtempo) * 0.88)
					If $iTargetCh < 16 Then $iTargetCh = 16
					If $iTargetCh < $iChars - 4 Then
						Local $iCIdx = UBound($aCulpritsOut)
						ReDim $aCulpritsOut[$iCIdx + 1][2]
						$aCulpritsOut[$iCIdx][0] = $iIdx
						$aCulpritsOut[$iCIdx][1] = $iTargetCh
					EndIf
				EndIf

				; В отчёт включаем только реальные проблемы и корни каскадов (не жертв вроде «Как?»)
				If Not $bIsVictim And ($iOverMs >= 250 Or $iConsec = 1) Then
					Local $sHint = ($iChars >= 25) _
							? "длинная фраза (" & $iChars & " симв.) - сократить в .srt" _
							: "короткий выкрик в тесном окне - можно игнорировать, в озвучке чуть ускорится"
					$sMajorReportOut &= "Блок #" & $aBlocks[$iIdx][0] & " (" & $sWavName & ") [" & $aBlocks[$iIdx][3] & "]" & @CRLF & _
							"  Прогноз WAV: ~" & $iEstMs & " мс (при x" & $g_fSrtMaxAtempo & ": " & $iMinMs & " мс), окно: " & $iAvailMs & " мс, перехлёст: +" & $iOverMs & " мс" & @CRLF & _
							"  Текст: " & $sOneLine & @CRLF & _
							"  Совет: " & $sHint & @CRLF & @CRLF
				EndIf

				$iPrevOverflow = $iOverMs
				$iEffStart = $iEffStart + $iMinMs
			EndIf
		Else
			$iConsec = 0
			$iPrevOverflow = 0
			Local $iUsedMs = ($iEstMs > $iAvailMs) ? $iAvailMs : $iEstMs
			$iEffStart = $iEffStart + $iUsedMs
		EndIf
	Next
EndFunc

Func _SrtPreflightSyncCheck(ByRef $aBlocks, $sSrtPath, $sWavDir, $sProjDir, $sLangSuffix = "ru", $sLangEng = "Russian")
	Local $iCnt = 0, $iSerious = 0, $iMinor = 0, $iCascades = 0
	Local $aCulprits[0][2], $aUntrans[0]
	Local $sMajorRep = "", $sUntransRep = ""

	_SrtAnalyzeSyncForecast($aBlocks, $sWavDir, $sLangSuffix, $iCnt, $iSerious, $iMinor, $iCascades, $aCulprits, $aUntrans, $sMajorRep, $sUntransRep)
	If $iCnt < 3 Then Return True

	Local $fSerPct = ($iSerious / $iCnt) * 100.0
	_Log("[SRT][Pre-flight] Первичный прогноз: значимых перехлёстов " & $iSerious & "/" & $iCnt & " (" & StringFormat("%.1f", $fSerPct) & "%), мелких (<" & $g_iSrtMinorOverMs & " мс): " & $iMinor & ", каскадов 3+: " & $iCascades & ", непереведённых: " & UBound($aUntrans) & ".")

	; === Авто-лечение ДО вывода отчёта (Проход 2 сжатия CPS + авто-доперевод хвостов) ===
	Local $iCulpCnt = UBound($aCulprits)
	Local $iUntrCnt = UBound($aUntrans)
	If ($iCulpCnt > 0 Or $iUntrCnt > 0) And FileExists($g_sLlamaExe) And $g_sLlmModel <> "" And FileExists($g_sLlmModel) Then
		; Бэкап сырого перевода до авто-сжатия (Правило #2)
		Local $sRawBackup = StringRegExpReplace($sSrtPath, "(?i)\.srt$", "") & "_raw.srt"
		If Not FileExists($sRawBackup) Then
			FileCopy($sSrtPath, $sRawBackup, 1)
			_Log("[SRT][Auto-Heal] Сохранён бэкап до сжатия: " & StringRegExpReplace($sRawBackup, "^.*\\", ""))
		EndIf

		_Log("[SRT][Auto-Heal] Запуск авто-лечения: длинных виновников " & $iCulpCnt & ", непереведённых " & $iUntrCnt & "...")
		If _LlamaStart($g_sLlmModel, 128) Then
			Local $bModified = False

			; 1. Авто-сжатие длинных виновников пачками (Проход 2 CPS)
			If $iCulpCnt > 0 Then
				Local $sCompSys = _SrtLoadCompressPrompt($sLangEng)
				Local $iBatchSz = 10
				Local $iBatches = Ceiling($iCulpCnt / $iBatchSz)
				Local $iCompressed = 0

				For $b = 0 To $iBatches - 1
					If $g_bStopRequested Then ExitLoop
					Local $iS = $b * $iBatchSz
					Local $iE = $iS + $iBatchSz - 1
					If $iE >= $iCulpCnt Then $iE = $iCulpCnt - 1

					Local $sPay = ""
					Local $iLocN = 0
					For $k = $iS To $iE
						$iLocN += 1
						Local $iBIdx = $aCulprits[$k][0]
						Local $iMaxCh = $aCulprits[$k][1]
						Local $sOrigOne = StringReplace($aBlocks[$iBIdx][5], @LF, " ")
						$sPay &= ($sPay <> "" ? @LF : "") & $iLocN & " [max " & $iMaxCh & "ch]: " & $sOrigOne
					Next

					GUICtrlSetData($idLblStatus, "Pre-flight авто-сжатие CPS: пачка " & ($b + 1) & " / " & $iBatches)
					Local $sRespC = _SrtLlmTranslateBatchRequest($sCompSys, $sPay)
					If $g_bStopRequested Then ExitLoop

					If $sRespC <> "" Then
						Local $aRL = StringSplit(StringReplace(StringReplace($sRespC, @CRLF, @LF), @CR, @LF), @LF, 2)
						For $r = 0 To UBound($aRL) - 1
							Local $aRM = StringRegExp($aRL[$r], "^\s*(\d+)\s*[:\.\)]\s*(.+)$", 1)
							If Not @error And IsArray($aRM) Then
								Local $iNum = Int($aRM[0]) - 1
								If $iNum >= 0 And $iNum < $iLocN Then
									Local $iGlobIdx = $aCulprits[$iS + $iNum][0]
									Local $sNewTxt = StringStripWS(StringRegExpReplace($aRM[1], "(?i)^\[max\s+\d+ch\]\s*:?\s*", ""), 3)
									$sNewTxt = _SrtSanitizeTranslatedLine($sNewTxt, "M")
									If $sLangSuffix = "ru" Then $sNewTxt = _YoifyRussianText($sNewTxt)
									If $sNewTxt <> "" And StringLen($sNewTxt) < StringLen($aBlocks[$iGlobIdx][5]) Then
										$aBlocks[$iGlobIdx][5] = $sNewTxt
										$iCompressed += 1
										$bModified = True
									EndIf
								EndIf
							EndIf
						Next
					EndIf
				Next
				_Log("[SRT][Auto-Heal] Сжато длинных реплик: " & $iCompressed & " из " & $iCulpCnt & ".")
			EndIf

			; 2. Авто-доперевод оставшихся непереведённых строк (с лимитом 2 попытки)
			If $iUntrCnt > 0 And Not $g_bStopRequested Then
				Local $iUntrFixed = 0
				For $u = 0 To $iUntrCnt - 1
					If $g_bStopRequested Then ExitLoop
					Local $iUIdx = $aUntrans[$u]
					GUICtrlSetData($idLblStatus, "Pre-flight авто-доперевод (" & ($u + 1) & "/" & $iUntrCnt & ")...")
					Local $sFixU = _SrtRetranslateSingleLineBounded($aBlocks[$iUIdx][5], $sLangEng, $sLangSuffix, "M")
					If $sLangSuffix = "ru" Then $sFixU = _YoifyRussianText($sFixU)
					If $sFixU <> "" And $sFixU <> $aBlocks[$iUIdx][5] Then
						$aBlocks[$iUIdx][5] = $sFixU
						$bModified = True
						If Not _SrtHasUntranslatedScript($sFixU, $sLangSuffix) Then $iUntrFixed += 1
					EndIf
				Next
				_Log("[SRT][Auto-Heal] Допереведено хвостов: " & $iUntrFixed & " из " & $iUntrCnt & ".")
			EndIf

			_LlamaStop(True)

			If $bModified Then
				_SrtWriteBlocksToSrt($sSrtPath, $aBlocks)
				; Повторный расчёт прогноза после авто-лечения
				_SrtAnalyzeSyncForecast($aBlocks, $sWavDir, $sLangSuffix, $iCnt, $iSerious, $iMinor, $iCascades, $aCulprits, $aUntrans, $sMajorRep, $sUntransRep)
				$fSerPct = ($iSerious / $iCnt) * 100.0
				_Log("[SRT][Pre-flight] После авто-лечения: значимых перехлёстов " & $iSerious & "/" & $iCnt & " (" & StringFormat("%.1f", $fSerPct) & "%), каскадов 3+: " & $iCascades & ", непереведённых: " & UBound($aUntrans) & ".")
			EndIf
		EndIf
	EndIf

	If $g_bStopRequested Then Return False

	; === Показываем отчёт, только если после авто-лечения всё ещё остались реальные проблемы ===
	Local $iRemUntr = UBound($aUntrans)
	If $fSerPct > 20.0 Or $iCascades >= 3 Or $iRemUntr > 0 Then
		Local $sRep = $sProjDir & "\preflight_report.txt"
		Local $sHdr = "=== PRE-FLIGHT ОТЧЁТ СИНХРОНИЗАЦИИ SRT (v16) ===" & @CRLF & @CRLF & _
				"ИНСТРУКЦИЯ - ЧТО ДЕЛАТЬ:" & @CRLF & _
				"Авто-лечение уже попыталось сжать длинные фразы и доперевести хвосты (копия до правок: *_raw.srt)." & @CRLF & _
				"Ниже остались только те блоки, которые реально мешают синхронизации. У вас 2 простых варианта:" & @CRLF & _
				"  1) Открыть рабочий .srt, сократить только длинные фразы из Раздела 1 (и доперевести Раздел 2, если он есть)," & @CRLF & _
				"     сохранить файл и снова нажать «ОЗВУЧИТЬ SRT»." & @CRLF & _
				"  2) Если блок нужно убрать совсем: оставьте его номер и тайминг, удалите ТОЛЬКО текст реплики" & @CRLF & _
				"     (не удаляйте блок целиком с таймингом, иначе собьётся нумерация готовых wav\srt_XXXX.wav)." & @CRLF & _
				"  3) Ничего не править и озвучивать как есть - в диалоговом окне нажмите «Нет» (озвучить как есть)." & @CRLF & _
				"============================================================" & @CRLF & @CRLF & _
				"Статистика после авто-лечения:" & @CRLF & _
				"  Значимых перехлёстов: " & $iSerious & " из " & $iCnt & " (" & StringFormat("%.1f", $fSerPct) & "%)" & @CRLF & _
				"  Каскадов из " & $g_iSrtMaxConsecShift & "+ сдвигов подряд: " & $iCascades & @CRLF & _
				"  Непереведённых строк: " & $iRemUntr & @CRLF & @CRLF

		Local $sBody = ""
		If $sMajorRep <> "" Then
			$sBody &= "--- РАЗДЕЛ 1: ЧТО РЕАЛЬНО ТРЕБУЕТ ВНИМАНИЯ ---" & @CRLF & @CRLF & $sMajorRep
		EndIf
		If $sUntransRep <> "" Then
			$sBody &= "--- РАЗДЕЛ 2: НЕПЕРЕВЕДЁННЫЕ СТРОКИ ---" & @CRLF & @CRLF & $sUntransRep
		EndIf
		$sBody &= "--- РАЗДЕЛ 3: МЕЛОЧЬ ---" & @CRLF & _
				"Ещё " & $iMinor & " мелких сдвигов (< " & $g_iSrtMinorOverMs & " мс) - не критично, TTS подгонит темпом автоматически." & @CRLF

		_WriteUtf8NoBom($sRep, $sHdr & $sBody)
		ShellExecute($sRep)
		Local $iAns = MsgBox(4 + 48, "Pre-flight проверка SRT", _
				"После авто-лечения в субтитрах ещё остались проблемы:" & @CRLF & _
				"- Значимых перехлёстов: " & $iSerious & " из " & $iCnt & " (" & StringFormat("%.1f", $fSerPct) & "%)" & @CRLF & _
				"- Каскадов " & $g_iSrtMaxConsecShift & "+ сдвигов подряд: " & $iCascades & @CRLF & _
				"- Непереведённых строк: " & $iRemUntr & @CRLF & @CRLF & _
				"Отчёт preflight_report.txt с инструкцией открыт." & @CRLF & _
				"Остановить озвучку сейчас, чтобы подправить .srt? (Да = остановить, Нет = всё равно озвучить)", 0, $hGUI)
		If $iAns = 6 Then Return False
	EndIf
	Return True
EndFunc

Func _SrtRollingSyncCheck(ByRef $aBlocks, $sWavDir, $sProjDir, ByRef $iOutConsec)
	$iOutConsec = 0
	Local $iN = UBound($aBlocks)
	Local $aValid[0]
	For $i = 0 To $iN - 1
		If $aBlocks[$i][5] <> "" Then _ArrayAdd($aValid, $i)
	Next
	Local $iCnt = UBound($aValid)
	If $iCnt < $g_iSrtMaxConsecShift Then Return True

	Local $iEffStart = 0
	Local $iConsec = 0
	Local $sChainLog = ""

	For $k = 0 To $iCnt - 1
		Local $iIdx = $aValid[$k]
		Local $sWavName = StringFormat("srt_%04d.wav", $iIdx + 1)
		Local $sWavPath = $sWavDir & "\" & $sWavName
		If Not FileExists($sWavPath) Then ExitLoop

		Local $iDurMs = _SrtGetWavDurationMsFast($sWavPath)
		If $iDurMs <= 0 Then ExitLoop

		Local $iOrigStart = $aBlocks[$iIdx][1]
		Local $iOrigEnd   = $aBlocks[$iIdx][2]
		If $iEffStart < $iOrigStart Then $iEffStart = $iOrigStart

		Local $iNextStart = ($k < $iCnt - 1) ? $aBlocks[$aValid[$k + 1]][1] : ($iOrigEnd + 10000)
		Local $iAvailMs = $iNextStart - $iEffStart
		Local $iMinMs = Int(Round($iDurMs / $g_fSrtMaxAtempo))

		If $iMinMs > $iAvailMs And $k < $iCnt - 1 Then
			$iConsec += 1
			Local $iOverMs = ($iEffStart + $iMinMs) - $iNextStart
			Local $sEntry = "Блок #" & $aBlocks[$iIdx][0] & " (" & $sWavName & ") [" & $aBlocks[$iIdx][3] & "]" & @CRLF & _
					"  Старт: " & _SrtMsToTime($iOrigStart) & " -> сдвинут на " & _SrtMsToTime($iEffStart) & @CRLF & _
					"  WAV: " & $iDurMs & " мс (при x" & $g_fSrtMaxAtempo & ": " & $iMinMs & " мс), окно: " & $iAvailMs & " мс, перехлёст: +" & $iOverMs & " мс" & @CRLF & _
					"  Текст: " & StringReplace($aBlocks[$iIdx][5], @LF, " / ") & @CRLF & _
					"  Что делать: сократите текст (или очистите только текст, оставив номер и тайминг) и удалите wav\" & $sWavName & @CRLF & @CRLF
			$sChainLog &= $sEntry
			$iEffStart = $iEffStart + $iMinMs

			If $iConsec >= $g_iSrtMaxConsecShift Then
				$iOutConsec = $iConsec
				Local $sStopRep = $sProjDir & "\sync_stop_report.txt"
				Local $sHdr = "=== ОСТАНОВКА СИНХРОНИЗАЦИИ SRT (" & $iConsec & " СДВИГА ПОДРЯД, ЖИВОЙ КОНТРОЛЬ) ===" & @CRLF & _
						"Обнаружено прямо во время озвучки Drama 3 - процесс остановлен досрочно." & @CRLF & _
						"Порог ускорения: atempo <= " & $g_fSrtMaxAtempo & ", подряд сдвигов: " & $iConsec & @CRLF & @CRLF & _
						"ИНСТРУКЦИЯ - ЧТО ДЕЛАТЬ:" & @CRLF & _
						"  1) Откройте рабочий .srt и сократите текст проблемных блоков ниже (достаточно укоротить 1-2 самые длинные реплики в цепочке)." & @CRLF & _
						"  2) Если блок нужно убрать совсем: оставьте его номер и тайминг, удалите ТОЛЬКО текст реплики" & @CRLF & _
						"     (НЕ удаляйте блок целиком с номером и таймингом, иначе собьётся нумерация готовых wav\srt_XXXX.wav)." & @CRLF & _
						"  3) Удалите в папке wav\ файлы srt_XXXX.wav только для изменённых/очищенных блоков (остальные подхватятся из кэша)." & @CRLF & _
						"  4) Сохраните .srt и снова нажмите «ОЗВУЧИТЬ SRT»." & @CRLF & _
						"============================================================" & @CRLF & @CRLF
				_WriteUtf8NoBom($sStopRep, $sHdr & $sChainLog)
				_Log("[SRT][RollingSync] СТОП! 3 сдвига подряд на " & $sWavName & " (Блок #" & $aBlocks[$iIdx][0] & "). Отчёт: " & $sStopRep)
				ShellExecute($sStopRep)
				Return False
			EndIf
		Else
			$iConsec = 0
			$sChainLog = ""
			Local $iUsedMs = ($iDurMs > $iAvailMs) ? $iAvailMs : $iDurMs
			$iEffStart = $iEffStart + $iUsedMs
		EndIf
	Next

	$iOutConsec = $iConsec
	Return True
EndFunc

Func _SrtRunDubbing()
	Local $sSrtPath = StringStripWS(GUICtrlRead($idInSrt), 3)
	Local $sVidPath = StringStripWS(GUICtrlRead($idInVideo), 3)

	If $sSrtPath = "" Or Not FileExists($sSrtPath) Then
		MsgBox(48, "Озвучка SRT", "Сначала выберите файл субтитров (.srt).", 0, $hGUI)
		Return
	EndIf

	Local $sCli = $g_sBinDir & "\audiocpp_cli.exe"
	If Not FileExists($sCli) Then
		MsgBox(16, "Озвучка SRT", "Не найден Bin\audiocpp_cli.exe", 0, $hGUI)
		Return
	EndIf
	If Not FileExists($g_sFfmpegExe) Then
		MsgBox(16, "Озвучка SRT", "Не найден " & $g_sFfmpegExe, 0, $hGUI)
		Return
	EndIf
	If Not _EnsureModelAvailable($g_sDramaModel, "tts") Then
		MsgBox(48, "Озвучка SRT", "Не выбрана модель Drama 3 (.gguf)." & @CRLF & "Укажите путь в кнопке «Настройки...».", 0, $hGUI)
		Return
	EndIf

	Local $sMaleWav = "", $sMaleRef = ""
	If Not _LoadVoiceRefData(GUICtrlRead($idCmbVoiceAuthor), $sMaleWav, $sMaleRef) Then
		MsgBox(48, "Озвучка SRT", "Выберите корректный мужской голос в поле «Автор (основной)».", 0, $hGUI)
		Return
	EndIf

	Local $sFemaleWav = "", $sFemaleRef = "", $bHasFemale = False
	Local $sFemSel = StringStripWS(GUICtrlRead($idCmbVoiceFemale), 3)
	If $sFemSel <> "" And $sFemSel <> "Нет" Then
		If _LoadVoiceRefData($sFemSel, $sFemaleWav, $sFemaleRef) Then
			$bHasFemale = True
		Else
			Return
		EndIf
	Else
		$sFemaleWav = $sMaleWav
		$sFemaleRef = $sMaleRef
		_Log("[SRT] ВНИМАНИЕ: поле «Женский» = Нет - все реплики будут озвучены мужским голосом («Автор»).")
	EndIf

	$g_bStopRequested = False
	_LlamaStop(True)
	_SetActionButtonsState(True)
	GUICtrlSetData($idProgress, 0)
	GUICtrlSetData($idLblStatus, "Парсинг и очистка субтитров...")

	Local $aBlocks = _SrtParseFile($sSrtPath)
	Local $iN = UBound($aBlocks)
	If $iN = 0 Then
		_FinishPipeline("[SRT] ОШИБКА: не найдено ни одного блока субтитров в " & $sSrtPath)
		Return
	EndIf

	Local $sProjDir = _SrtGetProjDir($sSrtPath, $sVidPath)
	_SrtSaveProjectMeta($sProjDir, "", $sSrtPath, $sVidPath, GUICtrlRead($idCmbSrtLang), "", "")
	Local $sWavDir  = $sProjDir & "\wav"
	Local $sSyncDir = $sProjDir & "\sync_wav"
	DirCreate($sWavDir)
	DirCreate($sSyncDir)

	_Log("[SRT] Подготовка двуголосой озвучки (" & $iN & " блоков). Папка проекта: " & $sProjDir)

	; Шаг 1: Анализ пола и эмоций через ONNX CPU (создаёт omni_cache.tsv)
	Local $aMeta[1][4]
	If Not _SrtEnsureOmniAnalysis($aBlocks, $sVidPath, $sProjDir, $aMeta) Then
		_FinishPipeline("[SRT] Озвучка остановлена на этапе анализа аудио.")
		Return
	EndIf

	; Шаг 1.5: Умный Pre-flight и авто-лечение (до сборки плана озвучки)
	Local $sDubLangUi = StringStripWS(GUICtrlRead($idCmbSrtLang), 3)
	If $sDubLangUi = "" Then $sDubLangUi = "Русский"
	Local $sDubLangSfx = "ru", $sDubLangEng = "Russian"
	_SrtGetLangInfo($sDubLangUi, $sDubLangSfx, $sDubLangEng)
	If Not _SrtPreflightSyncCheck($aBlocks, $sSrtPath, $sWavDir, $sProjDir, $sDubLangSfx, $sDubLangEng) Then
		_FinishPipeline("[SRT] Озвучка отменена по результатам Pre-flight проверки (см. preflight_report.txt).")
		Return
	EndIf

	; Шаг 2: Пред-озвучная подготовка и сборка отдельного JSON-плана для Drama 3
	Local $sSeqOutDir = $sWavDir & "\_seq_tmp"
	If FileExists($sSeqOutDir) Then DirRemove($sSeqOutDir, 1)
	DirCreate($sSeqOutDir)

	Local $sTemp = StringReplace(StringStripWS(GUICtrlRead($idInTemp), 3), ",", ".")
	Local $sTopP = StringReplace(StringStripWS(GUICtrlRead($idInTopP), 3), ",", ".")
	Local $sTopK = StringStripWS(GUICtrlRead($idInTopK), 3)
	If Not StringRegExp($sTemp, "^\d+(\.\d+)?$") Then $sTemp = "1.0"
	If Not StringRegExp($sTopP, "^\d+(\.\d+)?$") Then $sTopP = "0.9"
	If Not StringRegExp($sTopK, "^\d+$") Then $sTopK = "4097"

	Local $aPlan[0][3]
	Local $aReqId[0], $aReqText[0], $aReqBlkNo[0], $aReqGen[0], $aReqEmo[0], $aReqDur[0]
	Local $iToGen = 0
	Local $iValidBlocks = 0

	For $i = 0 To $iN - 1
		Local $sClean = $aBlocks[$i][5]
		If $sClean = "" Then ContinueLoop

		Local $aSegs = _SrtSplitBlockSegments($sClean)
		Local $iParts = UBound($aSegs)
		If $iParts = 0 Then ContinueLoop
		$iValidBlocks += 1

		Local $sBase = StringFormat("srt_%04d", $i + 1)
		Local $sTargetWav = $sWavDir & "\" & $sBase & ".wav"
		If FileExists($sTargetWav) And FileGetSize($sTargetWav) > 1000 Then
			ContinueLoop
		EndIf

		Local $iPIdx = UBound($aPlan)
		ReDim $aPlan[$iPIdx + 1][3]
		$aPlan[$iPIdx][0] = $sBase
		$aPlan[$iPIdx][1] = $iParts
		$aPlan[$iPIdx][2] = 0
		$iToGen += 1

		Local $fBlkDurSec = ($aBlocks[$i][2] - $aBlocks[$i][1]) / 1000.0
		If $fBlkDurSec < 0.4 Then $fBlkDurSec = 0.4
		Local $fSegDurSec = $fBlkDurSec / $iParts

		For $p = 0 To $iParts - 1
			Local $sId = ($iParts = 1) ? $sBase : ($sBase & StringFormat("_p%02d", $p + 1))
			Local $sGen = ($p = 0) ? $aMeta[$i][0] : $aMeta[$i][2]
			Local $sEmo = ($p = 0) ? $aMeta[$i][1] : $aMeta[$i][3]

			_ArrayAdd($aReqId, $sId, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			_ArrayAdd($aReqText, $aSegs[$p], 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			_ArrayAdd($aReqBlkNo, $aBlocks[$i][0], 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			_ArrayAdd($aReqGen, $sGen, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			_ArrayAdd($aReqEmo, $sEmo, 0, "|", @CRLF, $ARRAYFILL_FORCE_SINGLEITEM)
			_ArrayAdd($aReqDur, $fSegDurSec)
		Next
	Next

	Local $iTotalReqs = UBound($aReqId)
	If $iToGen > 0 And $iTotalReqs > 0 Then
		If Not _SrtPrepareSegmentsForDub($aReqText, $aReqBlkNo, $sProjDir) Then
			DirRemove($sSeqOutDir, 1)
			_FinishPipeline("[SRT] Озвучка остановлена на этапе пред-озвучного фильтра.")
			Return
		EndIf



		Local $sJsonReqs = ""
		For $r = 0 To $iTotalReqs - 1
			Local $sUseWav = ($aReqGen[$r] = "F" And $bHasFemale) ? $sFemaleWav : $sMaleWav
			Local $sUseRef = ($aReqGen[$r] = "F" And $bHasFemale) ? $sFemaleRef : $sMaleRef
			Local $sTaggedSeg = _SrtFormatSegmentTextWithTags($aReqText[$r], $aReqGen[$r], $aReqEmo[$r], Number($aReqDur[$r]))
			If $sTaggedSeg = "" Then $sTaggedSeg = "[conversational] ..."

			If $sJsonReqs <> "" Then $sJsonReqs &= "," & @CRLF
			$sJsonReqs &= '    {' & @CRLF & _
					'      "id": "' & _JsonEscape($aReqId[$r]) & '",' & @CRLF & _
					'      "text": "' & _JsonEscape($sTaggedSeg) & '",' & @CRLF & _
					'      "voice_ref": "' & _JsonEscape($sUseWav) & '",' & @CRLF & _
					'      "reference_text": "' & _JsonEscape($sUseRef) & '",' & @CRLF & _
					'      "temperature": ' & $sTemp & ',' & @CRLF & _
					'      "top_p": ' & $sTopP & ',' & @CRLF & _
					'      "top_k": ' & $sTopK & @CRLF & _
					'    }'
		Next

		If Not _CheckVramBeforeLaunch("Drama 3 (SRT)", $g_sDramaModel, 4096) Then
			DirRemove($sSeqOutDir, 1)
			_FinishPipeline("[SRT] Озвучка отменена (недостаточно свободной VRAM).")
			Return
		EndIf

		Local $sBatchJson = $sProjDir & "\dub_batch.json"
		Local $sJsonFull  = "{" & @CRLF & '  "requests": [' & @CRLF & $sJsonReqs & @CRLF & "  ]" & @CRLF & "}"
		_WriteUtf8NoBom($sBatchJson, $sJsonFull)
		_Log("[SRT] План озвучки сохранён: " & $sBatchJson & " (исходный .srt не изменялся).")

		Local $iCpuLayers = _GetEffectiveCpuLayers()
		Local $sCmd = '"' & $sCli & '"' & _
				' --task tts --family fish_drama3 --backend cuda' & _
				' --model "' & $g_sDramaModel & '"' & _
				' --request-sequence "' & $sBatchJson & '"' & _
				' --out-dir "' & $sSeqOutDir & '"' & _
				' --moe-cpu-expert-layers ' & $iCpuLayers

		_PreventSleep(True)
		_Log("[SRT] Запуск Drama 3: реплик к озвучке " & $iToGen & " (запросов: " & $iTotalReqs & ", слоев в RAM: " & $iCpuLayers & ")...")
		GUICtrlSetData($idLblStatus, "Озвучка SRT (Drama 3): загрузка модели...")
		$g_iRunningPid = Run($sCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
		If $g_iRunningPid = 0 Then
			_PreventSleep(False)
			DirRemove($sSeqOutDir, 1)
			_FinishPipeline("[SRT] ОШИБКА: не удалось запустить audiocpp_cli.exe")
			Return
		EndIf

		Local $sBuf = ""
		Local $bRollingStop = False
		Local $iAlreadyDone = $iValidBlocks - $iToGen
		Local $hTtsTimer = TimerInit()
		Local $iLastCheck = TimerInit()
		_UpdateProgressTimer($hTtsTimer, 0, $iToGen)

		While ProcessExists($g_iRunningPid)
			Switch GUIGetMsg()
				Case $GUI_EVENT_CLOSE
					$g_bStopRequested = True
					_PreventSleep(False)
					RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
					_FlushCompletedSeqChunks($sSeqOutDir, $sWavDir, $aPlan, $g_sFfmpegExe, False)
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
				_FlushCompletedSeqChunks($sSeqOutDir, $sWavDir, $aPlan, $g_sFfmpegExe, False)
				Local $iLiveConsec = 0
				If Not _SrtRollingSyncCheck($aBlocks, $sWavDir, $sProjDir, $iLiveConsec) Then
					$g_bStopRequested = True
					RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
					$bRollingStop = True
					ExitLoop
				EndIf
				Local $aWavNow = _FileListToArray($sWavDir, "srt_*.wav", $FLTA_FILES)
				If Not @error Then
					Local $iDoneNow = $aWavNow[0]
					Local $iPct = Round(($iDoneNow / $iValidBlocks) * 100)
					If $iPct > 99 Then $iPct = 99
					GUICtrlSetData($idProgress, $iPct)
					Local $sShiftTag = ($iLiveConsec > 0) ? (" | сдвиги: " & $iLiveConsec & "/" & $g_iSrtMaxConsecShift) : ""
					GUICtrlSetData($idLblStatus, "Озвучка SRT: готово " & $iDoneNow & " из " & $iValidBlocks & " (" & $iPct & "%)" & $sShiftTag)
					Local $iDoneRun = $iDoneNow - $iAlreadyDone
					If $iDoneRun < 0 Then $iDoneRun = 0
					_UpdateProgressTimer($hTtsTimer, $iDoneRun, $iToGen)
				EndIf
			EndIf
			Sleep(30)
		WEnd

		_FlushCompletedSeqChunks($sSeqOutDir, $sWavDir, $aPlan, $g_sFfmpegExe, Not $g_bStopRequested)
		_PreventSleep(False)
		DirRemove($sSeqOutDir, 1)

		If $bRollingStop Then
			_FinishPipeline("[SRT] ОСТАНОВКА СИНХРОНИЗАЦИИ (3 сдвига подряд). См. sync_stop_report.txt.")
			Return
		EndIf
		If $g_bStopRequested Then
			_FinishPipeline("[SRT] Озвучка остановлена пользователем. Готовые WAV сохранены в " & $sWavDir)
			Return
		EndIf
	Else
		DirRemove($sSeqOutDir, 1)
		_Log("[SRT] Все WAV-реплики уже готовы (" & $iValidBlocks & " шт.), переходим к синхронизации.")
	EndIf

	GUICtrlSetData($idLblStatus, "Синхронизация таймингов и сборка dub_track.wav...")
	_SrtSyncAndAssembleTrack($aBlocks, $sWavDir, $sSyncDir, $sProjDir, $g_sFfmpegExe)
EndFunc

Func _SrtSyncAndAssembleTrack(ByRef $aBlocks, $sWavDir, $sSyncDir, $sProjDir, $sFfmpeg)
	Local $iN = UBound($aBlocks)
	Local $aItems[0][8]

	For $i = 0 To $iN - 1
		If $aBlocks[$i][5] = "" Then ContinueLoop
		Local $sWav = $sWavDir & "\" & StringFormat("srt_%04d.wav", $i + 1)
		If Not FileExists($sWav) Or FileGetSize($sWav) <= 1000 Then ContinueLoop

		Local $iDur = _SrtGetWavDurationMs($sWav)
		If $iDur <= 0 Then ContinueLoop

		Local $iR = UBound($aItems)
		ReDim $aItems[$iR + 1][8]
		$aItems[$iR][0] = $i
		$aItems[$iR][1] = $aBlocks[$i][1]
		$aItems[$iR][2] = $aBlocks[$i][2]
		$aItems[$iR][3] = $sWav
		$aItems[$iR][4] = $iDur
		$aItems[$iR][5] = $aBlocks[$i][1]
		$aItems[$iR][6] = 1.0
		$aItems[$iR][7] = $sWav
	Next

	Local $iCnt = UBound($aItems)
	If $iCnt = 0 Then
		_FinishPipeline("[SRT] ОШИБКА: нет готовых WAV-реплик для сборки дорожки.")
		Return
	EndIf

	Local $iCursorEndMs = 0
	Local $iConsecShifts = 0
	Local $iTotalShifts = 0
	Local $iTotalSpedUp = 0
	Local $fMaxTempoUsed = 1.0
	Local $sShiftChainReport = ""
	Local $sAllShiftsLog = ""

	For $k = 0 To $iCnt - 1
		Local $iBlkIdx  = $aItems[$k][0]
		Local $iStartMs = $aItems[$k][1]
		Local $iEndMs   = $aItems[$k][2]
		Local $iWavMs   = $aItems[$k][4]

		Local $iEffStart = ($iCursorEndMs > $iStartMs) ? $iCursorEndMs : $iStartMs
		Local $iSlotMs   = $iEndMs - $iEffStart
		If $iSlotMs < 250 Then $iSlotMs = 250

		Local $iNextStartMs = ($k < ($iCnt - 1)) ? $aItems[$k + 1][1] : ($iEffStart + $iWavMs + 5000)
		Local $iAvailToNext = $iNextStartMs - $iEffStart - 40

		Local $fTempo = 1.0
		Local $bShiftedNext = False

		If $iWavMs <= $iSlotMs Then
			$fTempo = 1.0
		ElseIf $iWavMs <= $iAvailToNext Then
			If $iWavMs > ($iSlotMs * 1.15) Then
				$fTempo = $iWavMs / ($iSlotMs * 1.10)
				If $fTempo > 1.15 Then $fTempo = 1.15
			EndIf
		Else
			Local $fReq = ($iAvailToNext > 200) ? ($iWavMs / $iAvailToNext) : 9.9
			If $fReq <= $g_fSrtMaxAtempo Then
				$fTempo = $fReq
			Else
				$fTempo = $g_fSrtMaxAtempo
				$bShiftedNext = True
			EndIf
		EndIf

		Local $iAdjMs = Round($iWavMs / $fTempo)
		$aItems[$k][5] = $iEffStart
		$aItems[$k][6] = $fTempo
		$iCursorEndMs  = $iEffStart + $iAdjMs + 40

		If $fTempo > 1.01 Then $iTotalSpedUp += 1
		If $fTempo > $fMaxTempoUsed Then $fMaxTempoUsed = $fTempo

		If $bShiftedNext Then
			$iConsecShifts += 1
			$iTotalShifts += 1
			Local $iOverflowMs = ($iEffStart + $iAdjMs) - $iNextStartMs
			Local $sWavName = StringRegExpReplace($aItems[$k][3], "^.*\\", "")
			Local $sEntry = "Блок #" & $aBlocks[$iBlkIdx][0] & " (" & $sWavName & ") [" & $aBlocks[$iBlkIdx][3] & "]" & @CRLF & _
					"  Старт факт: " & _SrtMsToTime($iEffStart) & " | WAV: " & StringFormat("%.2fс", $iWavMs / 1000.0) & _
					" | Доступно до след.: " & StringFormat("%.2fс", $iAvailToNext / 1000.0) & _
					" | Перехлест даже при atempo=" & $g_fSrtMaxAtempo & ": +" & $iOverflowMs & " мс" & @CRLF & _
					"  Текст: " & StringReplace($aBlocks[$iBlkIdx][5], @LF, " / ") & @CRLF & _
					"  Что делать: сократите текст (или очистите только текст, оставив номер и тайминг) и удалите wav\" & $sWavName & @CRLF
			$sShiftChainReport &= $sEntry & @CRLF
			$sAllShiftsLog &= $sEntry & @CRLF

			If $iConsecShifts >= $g_iSrtMaxConsecShift Then
				Local $sStopReport = $sProjDir & "\sync_stop_report.txt"
				Local $sHeader = "=== ОСТАНОВКА СИНХРОНИЗАЦИИ SRT (" & $g_iSrtMaxConsecShift & " СДВИГА ПОДРЯД) ===" & @CRLF & _
						"Превышен лимит ускорения atempo=" & $g_fSrtMaxAtempo & " на " & $g_iSrtMaxConsecShift & " последовательных репликах." & @CRLF & @CRLF & _
						"ИНСТРУКЦИЯ - ЧТО ДЕЛАТЬ:" & @CRLF & _
						"  1) Откройте рабочий .srt и сократите текст проблемных блоков ниже (достаточно укоротить 1-2 самые длинные реплики в цепочке)." & @CRLF & _
						"  2) Если блок нужно убрать совсем: оставьте его номер и тайминг, удалите ТОЛЬКО текст реплики" & @CRLF & _
						"     (НЕ удаляйте блок целиком с номером и таймингом, иначе собьётся нумерация готовых wav\srt_XXXX.wav)." & @CRLF & _
						"  3) Удалите в папке wav\ файлы srt_XXXX.wav только для изменённых/очищенных блоков (остальные подхватятся из кэша)." & @CRLF & _
						"  4) Сохраните .srt и снова нажмите «ОЗВУЧИТЬ SRT»." & @CRLF & _
						"============================================================" & @CRLF & @CRLF
				_WriteUtf8NoBom($sStopReport, $sHeader & $sShiftChainReport)
				_Log("[SRT] СТОП СИНХРОНИЗАЦИИ: " & $g_iSrtMaxConsecShift & " сдвига подряд (блок #" & $aBlocks[$iBlkIdx][0] & "). Отчет: " & $sStopReport)
				ShellExecute($sStopReport)
				MsgBox(48, "Остановка синхронизации SRT", _
						"Синхронизация остановлена: " & $g_iSrtMaxConsecShift & " сдвига реплик подряд (потолок atempo = " & $g_fSrtMaxAtempo & ")." & @CRLF & _
						"Проблемное место около блока #" & $aBlocks[$iBlkIdx][0] & " (" & _SrtMsToTime($iStartMs) & ")." & @CRLF & @CRLF & _
						"Подробный отчет открыт: " & $sStopReport, 0, $hGUI)
				_FinishPipeline("[SRT] Синхронизация остановлена (3 сдвига подряд). См. sync_stop_report.txt")
				Return
			EndIf
		Else
			$iConsecShifts = 0
			$sShiftChainReport = ""
		EndIf
	Next

	_Log("[SRT] Расчет таймингов пройден! Ускоряемых реплик: " & $iTotalSpedUp & " из " & $iCnt & ", одиночных сдвигов: " & $iTotalShifts & ", макс. atempo: " & StringFormat("%.2f", $fMaxTempoUsed))
	GUICtrlSetData($idLblStatus, "Применение atempo и сборка dub_track.wav...")

	For $k = 0 To $iCnt - 1
		If $g_bStopRequested Then
			_FinishPipeline("[SRT] Сборка остановлена пользователем.")
			Return
		EndIf
		Local $fT = $aItems[$k][6]
		If $fT > 1.01 Then
			Local $sDst = $sSyncDir & "\" & StringFormat("sync_%04d.wav", $k + 1)
			Local $sCmd = '"' & $sFfmpeg & '" -y -hide_banner -loglevel error -i "' & $aItems[$k][3] & _
					'" -af "atempo=' & StringFormat("%.4f", $fT) & '" -ar 44100 -ac 1 -c:a pcm_s16le "' & $sDst & '"'
			Local $iRet = RunWait($sCmd, $g_sBinDir, @SW_HIDE)
			If $iRet = 0 And FileExists($sDst) And FileGetSize($sDst) > 500 Then
				$aItems[$k][7] = $sDst
			EndIf
		EndIf
		GUICtrlSetData($idProgress, Round((($k + 1) / $iCnt) * 50))
	Next

	Local $sOutWav = $sProjDir & "\dub_track.wav"
	Local $hOut = FileOpen($sOutWav, 2 + 16)
	If $hOut = -1 Then
		_FinishPipeline("[SRT] ОШИБКА: не удалось создать файл " & $sOutWav)
		Return
	EndIf

	FileWrite($hOut, _SrtMakeWavHeader(0))
	Local $iWrittenBytes = 0

	For $k = 0 To $iCnt - 1
		If $g_bStopRequested Then
			FileClose($hOut)
			_FinishPipeline("[SRT] Сборка остановлена пользователем.")
			Return
		EndIf

		Local $iTargetByte = Round(($aItems[$k][5] / 1000.0) * 88200.0)
		$iTargetByte = $iTargetByte - Mod($iTargetByte, 2)
		If $iTargetByte > $iWrittenBytes Then
			Local $iGapBytes = $iTargetByte - $iWrittenBytes
			_SrtWriteZeroBytes($hOut, $iGapBytes)
			$iWrittenBytes += $iGapBytes
		EndIf

		Local $dPcm = _SrtExtractWavPcmBinary($aItems[$k][7])
		Local $iPcmLen = BinaryLen($dPcm)
		If $iPcmLen > 0 Then
			FileWrite($hOut, $dPcm)
			$iWrittenBytes += $iPcmLen
		EndIf

		GUICtrlSetData($idProgress, 50 + Round((($k + 1) / $iCnt) * 45))
	Next

	FileSetPos($hOut, 0, 0)
	FileWrite($hOut, _SrtMakeWavHeader($iWrittenBytes))
	FileClose($hOut)

	Local $sSyncRep = $sProjDir & "\sync_report.txt"
	Local $sRepTxt = "Отчет синхронизации SRT" & @CRLF & _
			"Реплик озвучено: " & $iCnt & @CRLF & _
			"Реплик ускорено (atempo > 1.01): " & $iTotalSpedUp & @CRLF & _
			"Макс. примененный atempo: " & StringFormat("%.2f", $fMaxTempoUsed) & @CRLF & _
			"Одиночных сдвигов (1-2 подряд): " & $iTotalShifts & @CRLF & _
			"Итоговая дорожка WAV: " & $sOutWav & @CRLF & @CRLF
	If $sAllShiftsLog <> "" Then
		$sRepTxt &= "Список сдвигов:" & @CRLF & $sAllShiftsLog
	EndIf
	_WriteUtf8NoBom($sSyncRep, $sRepTxt)

	GUICtrlSetData($idProgress, 100)
	_FinishPipeline("[SRT] Озвучка и синхронизация завершены! Дорожка: " & $sOutWav & " (для сведения нажмите «Свести _ru»).")
EndFunc

; =========================================================
; 7. СВЕДЕНИЕ (ДАУНМИКС, 2-PASS LUFS, ДАКИНГ 30% / 0.5с, ЛИМИТЕР) И РЕМУКС _RU
; =========================================================

Func _SrtRunFfmpegWithStop($sCmd, $sStatusMsg)
	GUICtrlSetData($idLblStatus, $sStatusMsg)
	$g_iRunningPid = Run($sCmd, $g_sBinDir, @SW_HIDE, $STDERR_MERGED)
	If $g_iRunningPid = 0 Then Return SetError(1, 0, "")

	Local $sOut = ""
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
				$g_iRunningPid = 0
				Return SetError(2, 0, "")
		EndSwitch
		$sOut &= StdoutRead($g_iRunningPid)
		Sleep(25)
	WEnd
	$sOut &= StdoutRead($g_iRunningPid)
	$g_iRunningPid = 0
	Return $sOut
EndFunc

Func _SrtLoudnormTwoPass($sInWav, $sOutWav, $sLabel)
	Local $sI   = StringFormat("%.1f", $g_fSrtTargetLufs)
	Local $sTp  = StringFormat("%.1f", $g_fSrtTargetTp)
	Local $sLra = StringFormat("%.1f", $g_fSrtTargetLra)

	Local $sCmd1 = '"' & $g_sFfmpegExe & '" -hide_banner -i "' & $sInWav & '" -af "loudnorm=I=' & $sI & ':TP=' & $sTp & ':LRA=' & $sLra & ':print_format=json" -f null -'
	Local $sOut1 = _SrtRunFfmpegWithStop($sCmd1, "Сведение: LUFS проход 1 (" & $sLabel & ")...")
	If $g_bStopRequested Or @error Then Return False

	Local $aMI   = StringRegExp($sOut1, '"input_i"\s*:\s*"(-?\d+(?:\.\d+)?)"', 1)
	Local $aMTp  = StringRegExp($sOut1, '"input_tp"\s*:\s*"(-?\d+(?:\.\d+)?)"', 1)
	Local $aMLra = StringRegExp($sOut1, '"input_lra"\s*:\s*"(-?\d+(?:\.\d+)?)"', 1)
	Local $aMThr = StringRegExp($sOut1, '"input_thresh"\s*:\s*"(-?\d+(?:\.\d+)?)"', 1)
	Local $aMOff = StringRegExp($sOut1, '"target_offset"\s*:\s*"(-?\d+(?:\.\d+)?)"', 1)

	Local $sFilter2 = ""
	If IsArray($aMI) And IsArray($aMTp) And IsArray($aMLra) And IsArray($aMThr) And IsArray($aMOff) Then
		_Log("[SRT-Mix] " & $sLabel & " (pass1): I=" & $aMI[0] & " LUFS, TP=" & $aMTp[0] & " dBTP, LRA=" & $aMLra[0] & " -> цель " & $sI & " LUFS.")
		$sFilter2 = "loudnorm=I=" & $sI & ":TP=" & $sTp & ":LRA=" & $sLra & _
				":measured_I=" & $aMI[0] & ":measured_TP=" & $aMTp[0] & ":measured_LRA=" & $aMLra[0] & _
				":measured_thresh=" & $aMThr[0] & ":offset=" & $aMOff[0] & ":linear=true"
	Else
		_Log("[SRT-Mix] ВНИМАНИЕ: не удалось распарсить JSON loudnorm для " & $sLabel & " - применён однопроходный loudnorm.")
		$sFilter2 = "loudnorm=I=" & $sI & ":TP=" & $sTp & ":LRA=" & $sLra
	EndIf

	Local $sCmd2 = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -i "' & $sInWav & '" -af "' & $sFilter2 & '" -ar 48000 -ac 2 -c:a pcm_s16le "' & $sOutWav & '"'
	_SrtRunFfmpegWithStop($sCmd2, "Сведение: LUFS проход 2 (" & $sLabel & ")...")
	If $g_bStopRequested Or Not FileExists($sOutWav) Or FileGetSize($sOutWav) < 1000 Then Return False
	Return True
EndFunc

Func _SrtRunMixAndRemux()
	Local $sVidPath = StringStripWS(GUICtrlRead($idInVideo), 3)
	Local $sSrtPath = StringStripWS(GUICtrlRead($idInSrt), 3)

	If $sVidPath = "" Or Not FileExists($sVidPath) Then
		MsgBox(48, "Сведение и ремукс _ru", "Сначала выберите исходный видеофайл в поле «Видео».", 0, $hGUI)
		Return
	EndIf
	If Not FileExists($g_sFfmpegExe) Then
		MsgBox(16, "Сведение и ремукс _ru", "Не найден " & $g_sFfmpegExe, 0, $hGUI)
		Return
	EndIf

	Local $sProjDir = _SrtGetProjDir($sSrtPath, $sVidPath)
	Local $sDubWav  = $sProjDir & "\dub_track.wav"
	If Not FileExists($sDubWav) Or FileGetSize($sDubWav) < 1000 Then
		MsgBox(48, "Сведение и ремукс _ru", "Не найдена готовая дорожка озвучки:" & @CRLF & $sDubWav & @CRLF & @CRLF & "Сначала выполните «ОЗВУЧИТЬ SRT».", 0, $hGUI)
		Return
	EndIf

	_LoadSrtMixSettingsFromIni()

	$g_bStopRequested = False
	_SetActionButtonsState(True)
	_PreventSleep(True)
	GUICtrlSetData($idProgress, 5)
	GUICtrlSetData($idLblStatus, "Сведение: анализ оригинала...")

	Local $iCh = 2, $iOrigAudCnt = 1
	_SrtProbeAudioInfo($sVidPath, $iCh, $iOrigAudCnt)
	Local $iOrigSubCnt = _SrtProbeSubtitleCount($sVidPath)

	Local $sTmpOrigRaw  = $sProjDir & "\_mix_orig_raw.wav"
	Local $sTmpOrigNorm = $sProjDir & "\_mix_orig_norm.wav"
	Local $sTmpDubNorm  = $sProjDir & "\_mix_dub_norm.wav"
	Local $sTmpMixM4a   = $sProjDir & "\_mix_final_ru.m4a"
	Local $sTmpSubSrt   = $sProjDir & "\_mix_subs_ru.srt"
	FileDelete($sTmpOrigRaw)
	FileDelete($sTmpOrigNorm)
	FileDelete($sTmpDubNorm)
	FileDelete($sTmpMixM4a)
	FileDelete($sTmpSubSrt)

	Local $sDownmixAf = ""
	If $iCh >= 8 Then
		$sDownmixAf = ' -af "pan=stereo|FL=0.28*c0+0.26*c2+0.14*c4+0.14*c6+0.08*c3|FR=0.28*c1+0.26*c2+0.14*c5+0.14*c7+0.08*c3"'
		_Log("[SRT-Mix] Оригинал 7.1 (" & $iCh & " кан.) -> матричный даунмикс в стерео 48 кГц.")
	ElseIf $iCh >= 6 Then
		$sDownmixAf = ' -af "pan=stereo|FL=0.32*c0+0.28*c2+0.20*c4+0.10*c3|FR=0.32*c1+0.28*c2+0.20*c5+0.10*c3"'
		_Log("[SRT-Mix] Оригинал 5.1 (" & $iCh & " кан.) -> матричный даунмикс в стерео 48 кГц.")
	Else
		_Log("[SRT-Mix] Оригинал " & $iCh & " кан. -> стерео 48 кГц.")
	EndIf

	Local $sCmdOrig = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -i "' & $sVidPath & '" -map 0:a:0 -vn' & $sDownmixAf & ' -ar 48000 -ac 2 -c:a pcm_s16le "' & $sTmpOrigRaw & '"'
	_SrtRunFfmpegWithStop($sCmdOrig, "Сведение (1/4): извлечение и даунмикс оригинала...")
	If $g_bStopRequested Or Not FileExists($sTmpOrigRaw) Then
		_SrtCleanupMixTmp($sTmpOrigRaw, $sTmpOrigNorm, $sTmpDubNorm, $sTmpMixM4a)
		_FinishPipeline($g_bStopRequested ? "[SRT-Mix] Остановлено пользователем." : "[SRT-Mix] ОШИБКА извлечения аудио из видео.")
		Return
	EndIf
	GUICtrlSetData($idProgress, 20)

	If Not _SrtLoudnormTwoPass($sTmpOrigRaw, $sTmpOrigNorm, "оригинал") Then
		_SrtCleanupMixTmp($sTmpOrigRaw, $sTmpOrigNorm, $sTmpDubNorm, $sTmpMixM4a)
		_FinishPipeline($g_bStopRequested ? "[SRT-Mix] Остановлено пользователем." : "[SRT-Mix] ОШИБКА нормализации оригинала.")
		Return
	EndIf
	GUICtrlSetData($idProgress, 45)

	If Not _SrtLoudnormTwoPass($sDubWav, $sTmpDubNorm, "русская озвучка") Then
		_SrtCleanupMixTmp($sTmpOrigRaw, $sTmpOrigNorm, $sTmpDubNorm, $sTmpMixM4a)
		_FinishPipeline($g_bStopRequested ? "[SRT-Mix] Остановлено пользователем." : "[SRT-Mix] ОШИБКА нормализации русской озвучки.")
		Return
	EndIf
	GUICtrlSetData($idProgress, 68)

	Local $fWetMix = 1.0 - $g_fSrtDuckLevel
	Local $iRelMs  = Int($g_fSrtDuckHoldSec * 1000)
	Local $sDelayFilter = ($g_iSrtVoiceoverDelayMs > 0) ? ("adelay=" & $g_iSrtVoiceoverDelayMs & ":all=1,") : ""
	Local $sFc = '[1:a]' & $sDelayFilter & 'asplit=2[dub_sc][dub_mix];' & _
			'[0:a][dub_sc]sidechaincompress=threshold=0.015:ratio=6:attack=25:release=' & $iRelMs & ':makeup=1:mix=' & StringFormat("%.2f", $fWetMix) & '[orig_duck];' & _
			'[orig_duck][dub_mix]amix=inputs=2:duration=first:dropout_transition=0:normalize=0,alimiter=limit=' & StringFormat("%.2f", $g_fSrtLimiterLimit) & ':attack=5:release=50[mixout]'

	_Log("[SRT-Mix] Дакинг оригинала до " & Round($g_fSrtDuckLevel * 100) & "% (удержание " & $iRelMs & " мс, сдвиг озвучки +" & $g_iSrtVoiceoverDelayMs & " мс) + лимитер (" & $g_fSrtLimiterLimit & ")...")
	Local $sCmdMix = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -i "' & $sTmpOrigNorm & '" -i "' & $sTmpDubNorm & '" -filter_complex "' & $sFc & '" -map "[mixout]" -c:a aac -b:a 256k -ar 48000 -ac 2 "' & $sTmpMixM4a & '"'
	_SrtRunFfmpegWithStop($sCmdMix, "Сведение (3/4): дакинг, микс и лимитер...")
	If $g_bStopRequested Or Not FileExists($sTmpMixM4a) Or FileGetSize($sTmpMixM4a) < 1000 Then
		_SrtCleanupMixTmp($sTmpOrigRaw, $sTmpOrigNorm, $sTmpDubNorm, $sTmpMixM4a)
		_FinishPipeline($g_bStopRequested ? "[SRT-Mix] Остановлено пользователем." : "[SRT-Mix] ОШИБКА при сведении дорожек.")
		Return
	EndIf
	GUICtrlSetData($idProgress, 85)

	Local $sVidDir  = StringRegExpReplace($sVidPath, "\\[^\\]+$", "")
	Local $sVidName = StringRegExpReplace($sVidPath, "^.*\\", "")
	Local $sExt     = StringRegExpReplace($sVidName, "^.*(\.[^.]+)$", "$1")
	Local $sStem    = StringRegExpReplace($sVidName, "\.[^.]+$", "")
	Local $sOutVid  = $sVidDir & "\" & $sStem & $g_sSrtOutSuffix & $sExt

	Local $hTestW = FileOpen($sVidDir & "\._ru_wtest", 2)
	If $hTestW = -1 Then
		$sOutVid = $sProjDir & "\" & $sStem & $g_sSrtOutSuffix & $sExt
	Else
		FileClose($hTestW)
		FileDelete($sVidDir & "\._ru_wtest")
	EndIf

	Local $sLangUi = StringStripWS(GUICtrlRead($idCmbSrtLang), 3)
	If $sLangUi = "" Then $sLangUi = "Русский"
	Local $sLangSfx = "ru", $sLangEng = "Russian"
	_SrtGetLangInfo($sLangUi, $sLangSfx, $sLangEng)
	Local $sIsoLang = _SrtGetIsoLangCode($sLangSfx)

	; Определяем файл переведённых субтитров для мягкого вшивания
	Local $sEmbedSrt = $sSrtPath
	If $sEmbedSrt = "" Or Not FileExists($sEmbedSrt) Then
		Local $sMetaIni = $sProjDir & "\srt_project.ini"
		If FileExists($sMetaIni) Then $sEmbedSrt = IniRead($sMetaIni, "SRT", "TranslatedSrt", "")
	EndIf
	Local $sSubCodec = ""
	Local $sExtLow = StringLower($sExt)
	Switch $sExtLow
		Case ".mkv"
			$sSubCodec = "srt"
		Case ".mp4", ".mov"
			$sSubCodec = "mov_text"
		Case ".webm"
			$sSubCodec = "webvtt"
	EndSwitch
	Local $bEmbedSubs = False
	If $sEmbedSrt <> "" And FileExists($sEmbedSrt) Then
		If $sSubCodec <> "" Then
			If _SrtBuildCleanSubFile($sEmbedSrt, $sTmpSubSrt) Then $bEmbedSubs = True
		Else
			_Log("[SRT-Mix] Контейнер " & $sExtLow & " не поддерживает мягкие субтитры SRT — вшиваем только аудиодорожку.")
		EndIf
	EndIf

	Local $iNewAudIdx = $iOrigAudCnt
	Local $iNewSubIdx = $iOrigSubCnt
	Local $sSubInArg  = $bEmbedSubs ? (' -sub_charenc UTF-8 -i "' & $sTmpSubSrt & '"') : ""
	Local $sSubMapArg = $bEmbedSubs ? (' -map 2:0') : ""
	Local $sSubOptArg = $bEmbedSubs ? ( _
			' -c:s:' & $iNewSubIdx & ' ' & $sSubCodec & _
			' -disposition:s:' & $iNewSubIdx & ' 0' & _
			' -metadata:s:s:' & $iNewSubIdx & ' language=' & $sIsoLang & _
			' -metadata:s:s:' & $iNewSubIdx & ' title="' & $sLangEng & '"') : ""

	Local $sCmdRemux = '"' & $g_sFfmpegExe & '" -y -hide_banner -loglevel error -i "' & $sVidPath & '" -i "' & $sTmpMixM4a & '"' & $sSubInArg & _
			' -map 0 -map 1:a:0' & $sSubMapArg & ' -c copy' & $sSubOptArg & _
			' -disposition:a 0 -disposition:a:' & $iNewAudIdx & ' default' & _
			' -metadata:s:a:' & $iNewAudIdx & ' language=' & $sIsoLang & ' -metadata:s:a:' & $iNewAudIdx & ' title="' & $sLangEng & '"' & _
			' "' & $sOutVid & '"'

	Local $sSubLogNote = $bEmbedSubs ? (" + субтитры s:" & $iNewSubIdx & " = " & $sIsoLang & " (" & $sSubCodec & ", не default)") : ""
	_Log("[SRT-Mix] Ремукс без перекодирования -> " & $sOutVid & " (новая дорожка a:" & $iNewAudIdx & " = " & $sIsoLang & " default" & $sSubLogNote & ").")
	_SrtRunFfmpegWithStop($sCmdRemux, "Сведение (4/4): ремукс без перекодирования...")

	_SrtCleanupMixTmp($sTmpOrigRaw, $sTmpOrigNorm, $sTmpDubNorm, $sTmpMixM4a, $sTmpSubSrt)

	If $g_bStopRequested Then
		_FinishPipeline("[SRT-Mix] Ремукс остановлен пользователем.")
		Return
	EndIf

	If FileExists($sOutVid) And FileGetSize($sOutVid) > 10000 Then
		_SrtSaveProjectMeta($sProjDir, "", "", $sVidPath, GUICtrlRead($idCmbSrtLang), "", $sOutVid)
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("[SRT-Mix] Готово! Итоговое видео: " & $sOutVid)
	Else
		_FinishPipeline("[SRT-Mix] ОШИБКА: не удалось собрать итоговый файл " & $sOutVid)
	EndIf
EndFunc

Func _SrtCleanupMixTmp($s1, $s2, $s3, $s4, $s5 = "")
	FileDelete($s1)
	FileDelete($s2)
	FileDelete($s3)
	FileDelete($s4)
	If $s5 <> "" Then FileDelete($s5)
EndFunc
