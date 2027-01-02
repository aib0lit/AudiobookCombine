; =========================================================
; AudiobookCombine v17 - Немодальная прилипающая панель фоновой музыки (540x720)
; - Взаимоисключающая с панелью предпросмотра SRT (при открытии закрывает превью)
; - 5 интерактивных слайдеров (Темп, Настроение, Ударные, Плотность, Вариативность)
; - Живые русские подсказки над слайдерами + динамический английский промпт в реальном времени (WM_HSCROLL)
; - Генерация образца (30с) и пачки треков книги (90с) через ACE-Step 1.5 (CUDA)
; - Умная подмешка фона при сборке MP3: 40-60% тишины, отключение на интенсивных диалогах, плавные фейды и дакинг
; Подключается через #include "AudiobookCombine_music.au3"
; =========================================================
#include-once

; =========================================================
; 1. ПУБЛИЧНЫЙ API ПАНЕЛИ МУЗЫКИ
; =========================================================

Func _Music_Toggle()
	If $g_hMusicGUI <> 0 Then
		_Music_Close()
	Else
		_Music_Open()
	EndIf
EndFunc

Func _Music_Open()
	If $g_hPrevGUI <> 0 Then _Prev_Close()

	If $g_hMusicGUI <> 0 Then
		_Music_SyncDockPos()
		_Music_RefreshTracksList()
		Return
	EndIf

	_LoadMusicMixSettingsFromIni()
	_Music_LoadStylesIni()

	Local $iSideW = _S(540)
	Local $iSideH = _S(720)
	Local $iInitX = 0, $iInitY = 0
	_Prev_CalcDockXY($iSideW, $iInitX, $iInitY)

	$g_hMusicGUI = GUICreate("Фоновая музыка (ACE-Step 1.5)", $iSideW, $iSideH, $iInitX, $iInitY, _
			BitOR($WS_CAPTION, $WS_SYSMENU, $WS_CLIPCHILDREN), 0, $hGUI)
	If FileExists($g_sIcoApp) Then GUISetIcon($g_sIcoApp, -1, $g_hMusicGUI)
	GUISetBkColor($g_iClrSandBg, $g_hMusicGUI)
	GUISetFont(9, 400, 0, "Segoe UI", $g_hMusicGUI)

	; 1. Профиль жанра, сохранение пресета и динамический английский промпт (y=10..158)
	Local $idLSt = GUICtrlCreateLabel("Жанр / пресет:", _S(12), _S(12), _S(250), _S(18))
	GUICtrlSetBkColor($idLSt, $g_iClrSandBg)
	GUICtrlSetColor($idLSt, $g_iClrSandText)
	GUICtrlSetFont($idLSt, 8.5, 600, 0, "Segoe UI")

	$idMusicCmbStyle = GUICtrlCreateCombo("", _S(12), _S(32), _S(254), _S(24), BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
	_Music_RepopulateStylesCombo($g_sMusicStyleKey)
	GUICtrlSetTip($idMusicCmbStyle, "Выберите стиль или сохранённый пресет из prompts\ambient_styles.ini (тональность, инструменты и слайдеры)")

	$idMusicBtnSavePreset = GUICtrlCreateButton("Сохранить", _S(272), _S(31), _S(84), _S(24))
	_Prev_StyleBtn($idMusicBtnSavePreset, True)
	GUICtrlSetTip($idMusicBtnSavePreset, "Сохранить текущий промпт, режим и положения всех слайдеров как пресет в prompts\ambient_styles.ini")

	$idMusicBtnOpenStyles = GUICtrlCreateButton("Стили (.ini)", _S(362), _S(31), _S(84), _S(24))
	_Prev_StyleBtn($idMusicBtnOpenStyles, False)
	GUICtrlSetTip($idMusicBtnOpenStyles, "Открыть prompts\ambient_styles.ini в текстовом редакторе")

	$idMusicBtnResetSl = GUICtrlCreateButton("Сброс", _S(452), _S(31), _S(76), _S(24))
	_Prev_StyleBtn($idMusicBtnResetSl, False)
	GUICtrlSetTip($idMusicBtnResetSl, "Выключить ручной режим и сбросить все слайдеры в значения по умолчанию")

	$idMusicEdPrompt = GUICtrlCreateEdit("", _S(12), _S(60), _S(516), _S(74), BitOR($ES_MULTILINE, $ES_AUTOVSCROLL, $WS_VSCROLL))
	GUICtrlSetBkColor($idMusicEdPrompt, $g_iClrSandInput)
	GUICtrlSetColor($idMusicEdPrompt, $g_iClrSandText)
	GUICtrlSetFont($idMusicEdPrompt, 8.5, 400, 0, "Consolas")
	GUICtrlSetTip($idMusicEdPrompt, "Текущий английский промпт (caption) для ACE-Step 1.5. В режиме слайдеров обновляется автоматически; в ручном режиме уходит в модель как есть")

	$idMusicChkManual = GUICtrlCreateCheckbox("Ручной промпт (без слайдеров)", _S(12), _S(138), _S(256), _S(18))
	GUICtrlSetBkColor($idMusicChkManual, $g_iClrSandBg)
	GUICtrlSetColor($idMusicChkManual, $g_iClrSandText)
	GUICtrlSetFont($idMusicChkManual, 8.5, 600, 0, "Segoe UI")
	GUICtrlSetState($idMusicChkManual, $g_bMusicManualPrompt ? $GUI_CHECKED : $GUI_UNCHECKED)
	GUICtrlSetTip($idMusicChkManual, "Отключает первые 4 слайдера и отправляет в ACE-Step ровно ваш текст из поля выше (не запрещая ударные). Слайдер «Вариативность» остаётся активным")

	$idMusicLblMeta = GUICtrlCreateLabel("", _S(272), _S(140), _S(256), _S(16), $SS_RIGHT)
	GUICtrlSetBkColor($idMusicLblMeta, $g_iClrSandBg)
	GUICtrlSetColor($idMusicLblMeta, $g_iClrSandSubText)
	GUICtrlSetFont($idMusicLblMeta, 8, 400, 0, "Segoe UI")
	GUICtrlSetTip($idMusicLblMeta, "Текущие служебные параметры генерации: тональность (keyscale), BPM и негативный фильтр")

	; 2. Пять слайдеров с живыми русскими подсказками (y=164..394)
	Local $iSY = 164
	$idMusicLblTempo = _Music_MakeSliderLabel($iSY)
	$idMusicSlTempo  = GUICtrlCreateSlider(_S(12), _S($iSY + 17), _S(516), _S(24))
	GUICtrlSetLimit($idMusicSlTempo, 100, 0)
	GUICtrlSetData($idMusicSlTempo, $g_iMusicSlTempo)
	GUICtrlSetBkColor($idMusicSlTempo, $g_iClrSandBg)
	GUICtrlSetTip($idMusicSlTempo, "Темп и скорость развития темы: слева - медленный спокойный фон, справа - бодрый темп")

	$iSY += 46
	$idMusicLblMood = _Music_MakeSliderLabel($iSY)
	$idMusicSlMood  = GUICtrlCreateSlider(_S(12), _S($iSY + 17), _S(516), _S(24))
	GUICtrlSetLimit($idMusicSlMood, 100, 0)
	GUICtrlSetData($idMusicSlMood, $g_iMusicSlMood)
	GUICtrlSetBkColor($idMusicSlMood, $g_iClrSandBg)
	GUICtrlSetTip($idMusicSlMood, "Настроение: слева - мрачно и тревожно, в центре - спокойно и атмосферно, справа - тепло и бодро")

	$iSY += 46
	$idMusicLblDrums = _Music_MakeSliderLabel($iSY)
	$idMusicSlDrums  = GUICtrlCreateSlider(_S(12), _S($iSY + 17), _S(516), _S(24))
	GUICtrlSetLimit($idMusicSlDrums, 100, 0)
	GUICtrlSetData($idMusicSlDrums, $g_iMusicSlDrums)
	GUICtrlSetBkColor($idMusicSlDrums, $g_iClrSandBg)
	GUICtrlSetTip($idMusicSlDrums, "Ударные и ритм: 0% = жёсткий beatless без барабанов (рекомендуется для книг), выше - от лёгкой перкуссии до мощных ударных")

	$iSY += 46
	$idMusicLblDensity = _Music_MakeSliderLabel($iSY)
	$idMusicSlDensity  = GUICtrlCreateSlider(_S(12), _S($iSY + 17), _S(516), _S(24))
	GUICtrlSetLimit($idMusicSlDensity, 100, 0)
	GUICtrlSetData($idMusicSlDensity, $g_iMusicSlDensity)
	GUICtrlSetBkColor($idMusicSlDensity, $g_iClrSandBg)
	GUICtrlSetTip($idMusicSlDensity, "Плотность аранжировки: слева - воздушный минимум инструментов (не мешает голосу), справа - насыщенный оркестр")

	$iSY += 46
	$idMusicLblVar = _Music_MakeSliderLabel($iSY)
	$idMusicSlVar  = GUICtrlCreateSlider(_S(12), _S($iSY + 17), _S(516), _S(24))
	GUICtrlSetLimit($idMusicSlVar, 100, 0)
	GUICtrlSetData($idMusicSlVar, $g_iMusicSlVar)
	GUICtrlSetBkColor($idMusicSlVar, $g_iClrSandBg)
	GUICtrlSetTip($idMusicSlVar, "Вариативность относительно выбранного образца: 0-35% близко к теме (--src-audio), 36-70% свободная вариация, 71-100% новая мелодия в том же стиле")

	; 3. Управление генерацией образца и пачки (y=404..468)
	Local $idLMode = GUICtrlCreateLabel("Пачка:", _S(12), _S(407), _S(48), _S(18))
	GUICtrlSetBkColor($idLMode, $g_iClrSandBg)
	GUICtrlSetColor($idLMode, $g_iClrSandText)
	$idMusicCmbPack = GUICtrlCreateCombo("", _S(62), _S(404), _S(248), _S(24), BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
	GUICtrlSetData($idMusicCmbPack, "3 трека (calm)|5 треков (calm + tense + action)", $g_sMusicPackMode)
	GUICtrlSetTip($idMusicCmbPack, "Сколько треков генерировать для проекта: только спокойные (calm) или полная палитра с тревожными/боевыми слоями")

	Local $idLDur = GUICtrlCreateLabel("Длина:", _S(318), _S(407), _S(50), _S(18))
	GUICtrlSetBkColor($idLDur, $g_iClrSandBg)
	GUICtrlSetColor($idLDur, $g_iClrSandText)
	$idMusicCmbDur = GUICtrlCreateCombo("", _S(370), _S(404), _S(158), _S(24), BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
	GUICtrlSetData($idMusicCmbDur, "45 сек|60 сек|90 сек (книга)|120 сек", $g_sMusicDurMode)
	GUICtrlSetTip($idMusicCmbDur, "Длительность каждого сгенерированного трека в пачке проекта (90 сек - оптимально для глав аудиокниги)")

	$idMusicBtnGenSample = GUICtrlCreateButton(ChrW(0x25B6) & " Сгенерировать образец (30с)", _S(12), _S(436), _S(254), _S(30))
	$idMusicBtnGenPack   = GUICtrlCreateButton("Собрать пачку для книги", _S(274), _S(436), _S(254), _S(30))
	_Prev_StyleBtn($idMusicBtnGenSample, True)
	_Prev_StyleBtn($idMusicBtnGenPack, True)
	GUICtrlSetTip($idMusicBtnGenSample, "Быстро сгенерировать 30-секундный эталон (_sample.wav) по текущим слайдерам для прослушивания и опоры вариаций")
	GUICtrlSetTip($idMusicBtnGenPack, "Сгенерировать набор треков в output\<проект>\music\ с учётом слайдера «Вариативность»")

	; 4. Список треков проекта и прослушка (y=474..638)
	$idMusicLV = GUICtrlCreateListView("Файл|Слой|Длина|Размер", _S(12), _S(474), _S(516), _S(130), _
			BitOR($LVS_REPORT, $LVS_SINGLESEL, $LVS_SHOWSELALWAYS))
	_GUICtrlListView_SetExtendedListViewStyle($idMusicLV, BitOR($LVS_EX_FULLROWSELECT, $LVS_EX_GRIDLINES, $LVS_EX_DOUBLEBUFFER))
	_GUICtrlListView_SetColumnWidth($idMusicLV, 0, _S(210))
	_GUICtrlListView_SetColumnWidth($idMusicLV, 1, _S(110))
	_GUICtrlListView_SetColumnWidth($idMusicLV, 2, _S(85))
	_GUICtrlListView_SetColumnWidth($idMusicLV, 3, _S(90))
	GUICtrlSetTip($idMusicLV, "Сгенерированные треки текущего проекта в папке output\<проект>\music\")

	$idMusicBtnPlay   = GUICtrlCreateButton(ChrW(0x25B6) & " Слушать", _S(12),  _S(610), _S(88), _S(26))
	$idMusicBtnStop   = GUICtrlCreateButton(ChrW(0x25A0) & " Стоп",    _S(104), _S(610), _S(68), _S(26))
	$idMusicBtnRegen  = GUICtrlCreateButton("Перегенерировать",        _S(176), _S(610), _S(152), _S(26))
	$idMusicBtnDel    = GUICtrlCreateButton("Удалить",                 _S(332), _S(610), _S(78), _S(26))
	$idMusicBtnFolder = GUICtrlCreateButton("Папка music\",            _S(414), _S(610), _S(114), _S(26))
	_Prev_StyleBtn($idMusicBtnPlay, True)
	_Prev_StyleBtn($idMusicBtnStop, False, True)
	_Prev_StyleBtn($idMusicBtnRegen, False)
	_Prev_StyleBtn($idMusicBtnDel, False, True)
	_Prev_StyleBtn($idMusicBtnFolder, False)
	GUICtrlSetTip($idMusicBtnPlay,   "Прослушать выбранный в списке трек")
	GUICtrlSetTip($idMusicBtnStop,   "Остановить воспроизведение трека")
	GUICtrlSetTip($idMusicBtnRegen,  "Перегенерировать выбранный трек с новым случайным seed по текущим слайдерам")
	GUICtrlSetTip($idMusicBtnDel,    "Удалить выбранный WAV-файл из папки music\ проекта")
	GUICtrlSetTip($idMusicBtnFolder, "Открыть папку output\<проект>\music\ в Проводнике")

	; 5. Настройки подмешки в MP3 (y=646..708)
	$idMusicChkEnable = GUICtrlCreateCheckbox("Подмешивать музыку при «Собрать MP3»", _S(12), _S(648), _S(405), _S(20))
	GUICtrlSetBkColor($idMusicChkEnable, $g_iClrSandBg)
	GUICtrlSetColor($idMusicChkEnable, $g_iClrSandText)
	GUICtrlSetFont($idMusicChkEnable, 9, 600, 0, "Segoe UI")
	GUICtrlSetState($idMusicChkEnable, $g_bMusicMixEnable ? $GUI_CHECKED : $GUI_UNCHECKED)
	GUICtrlSetTip($idMusicChkEnable, "Включает автоматическое подмешивание треков из music\ при сборке глав в MP3 (40-60% тишины, отключение на интенсивных диалогах)")

	$idMusicBtnOpenIni = GUICtrlCreateButton("settings.ini", _S(426), _S(646), _S(102), _S(24))
	_Prev_StyleBtn($idMusicBtnOpenIni, False)
	GUICtrlSetTip($idMusicBtnOpenIni, "Открыть settings.ini для ручной подстройки громкости фона, фейдов, пауз тишины и дакинга")

	$idMusicLblMixInfo = GUICtrlCreateLabel("", _S(12), _S(674), _S(516), _S(32))
	GUICtrlSetBkColor($idMusicLblMixInfo, $g_iClrSandBg)
	GUICtrlSetColor($idMusicLblMixInfo, $g_iClrSandSubText)
	GUICtrlSetFont($idMusicLblMixInfo, 8, 400, 0, "Segoe UI")
	GUICtrlSetTip($idMusicLblMixInfo, "Текущие параметры секции [Music_Mix] из settings.ini")

	_Dock_EnsureHooksRegistered()
	If Not $g_bMusicHookReg Then
		GUIRegisterMsg(0x0114, "_Music_WM_HSCROLL") ; WM_HSCROLL для живого обновления слайдеров
		$g_bMusicHookReg = True
	EndIf

	_Music_ApplyManualModeUI()
	_Music_ApplySelectedStyle(False)
	_Music_UpdateMixInfoLabel()
	_Music_RefreshTracksList()

	GUISetState(@SW_SHOWNOACTIVATE, $g_hMusicGUI)
	GUICtrlSetData($idBtnMusic, "Музыка " & ChrW(0x25C0))
	_Music_SyncDockPos()
	_Music_SetBusyMode($g_bPrevBusy)
EndFunc

Func _Music_Close()
	If $g_hMusicGUI = 0 Then Return
	_Music_StopPlayback()
	_Music_SaveStateFromUI()
	GUIDelete($g_hMusicGUI)
	$g_hMusicGUI = 0
	If $idBtnMusic <> 0 Then GUICtrlSetData($idBtnMusic, "Музыка " & ChrW(0x25B6))
EndFunc

Func _Music_SetBusyMode($bBusy)
	If $g_hMusicGUI = 0 Then Return
	Local $iSt = $bBusy ? $GUI_DISABLE : $GUI_ENABLE
	GUICtrlSetState($idMusicBtnGenSample, $iSt)
	GUICtrlSetState($idMusicBtnGenPack,   $iSt)
	GUICtrlSetState($idMusicBtnRegen,     $iSt)
	GUICtrlSetState($idMusicBtnDel,       $iSt)
EndFunc

Func _Music_SyncDockPos()
	If $g_hMusicGUI = 0 Or $g_bMusicSyncingPos Then Return
	If BitAND(WinGetState($hGUI), 16) Then Return
	$g_bMusicSyncingPos = True

	Local $tM = _WinAPI_GetWindowRect($g_hMusicGUI)
	Local $iOuterW = DllStructGetData($tM, "Right") - DllStructGetData($tM, "Left")
	If $iOuterW < _S(200) Then $iOuterW = _S(546)

	Local $iX = 0, $iY = 0
	_Prev_CalcDockXY($iOuterW, $iX, $iY)

	DllCall("user32.dll", "bool", "SetWindowPos", "hwnd", $g_hMusicGUI, "hwnd", 0, _
			"int", $iX, "int", $iY, "int", 0, "int", 0, "uint", 0x0015)
	$g_bMusicSyncingPos = False
EndFunc

Func _Music_MakeSliderLabel($iY)
	Local $id = GUICtrlCreateLabel("", _S(12), _S($iY), _S(516), _S(16))
	GUICtrlSetBkColor($id, $g_iClrSandBg)
	GUICtrlSetColor($id, $g_iClrSandText)
	GUICtrlSetFont($id, 8.5, 600, 0, "Segoe UI")
	Return $id
EndFunc

Func _Music_Tick()
	If $g_hMusicGUI = 0 Then Return
	If $g_bMusicNeedUiSync Then
		$g_bMusicNeedUiSync = False
		_Music_UpdateSlidersAndPrompt(Not $g_bMusicManualPrompt)
	EndIf
EndFunc

Func _Music_WM_HSCROLL($hWnd, $iMsg, $wParam, $lParam)
	#forceref $iMsg, $wParam, $lParam
	If $g_hMusicGUI <> 0 And $hWnd = $g_hMusicGUI Then
		$g_bMusicNeedUiSync = True
	EndIf
	Return $GUI_RUNDEFMSG
EndFunc

Func _Music_HandleMsg($iCtrlId)
	If $g_hMusicGUI = 0 Or $iCtrlId = 0 Then Return
	Switch $iCtrlId
		Case $GUI_EVENT_CLOSE
			_Music_Close()
		Case $idMusicCmbStyle
			_Music_ApplySelectedStyle(True)
			_Music_SaveStateFromUI()
		Case $idMusicBtnSavePreset
			_Music_SavePreset()
		Case $idMusicChkManual
			$g_bMusicManualPrompt = (BitAND(GUICtrlRead($idMusicChkManual), $GUI_CHECKED) = $GUI_CHECKED)
			_Music_ApplyManualModeUI()
			_Music_UpdateSlidersAndPrompt(Not $g_bMusicManualPrompt)
			_Music_SaveStateFromUI()
		Case $idMusicBtnOpenStyles
			If FileExists($g_sAmbientStylesFile) Then
				Local $sEd = _Prev_FindSystemTextEditor()
				Run('"' & $sEd & '" "' & $g_sAmbientStylesFile & '"')
			Else
				MsgBox(48, "Стили музыки", "Файл не найден: " & $g_sAmbientStylesFile, 0, $g_hMusicGUI)
			EndIf
		Case $idMusicBtnResetSl
			$g_bMusicManualPrompt = False
			GUICtrlSetState($idMusicChkManual, $GUI_UNCHECKED)
			_Music_ApplyManualModeUI()
			GUICtrlSetData($idMusicSlTempo, 30)
			GUICtrlSetData($idMusicSlMood, 50)
			GUICtrlSetData($idMusicSlDrums, 0)
			GUICtrlSetData($idMusicSlDensity, 25)
			GUICtrlSetData($idMusicSlVar, 50)
			_Music_UpdateSlidersAndPrompt(True)
			_Music_SaveStateFromUI()
		Case $idMusicCmbPack, $idMusicCmbDur, $idMusicChkEnable
			_Music_SaveStateFromUI()
		Case $idMusicBtnOpenIni
			_EnsureUserSettingsIniDefaults()
			Local $sEdIni = _Prev_FindSystemTextEditor()
			Run('"' & $sEdIni & '" "' & $g_sIniFile & '"')
		Case $idMusicBtnPlay
			_Music_PlaySelectedTrack()
		Case $idMusicBtnStop
			_Music_StopPlayback()
		Case $idMusicBtnDel
			_Music_DeleteSelectedTrack()
		Case $idMusicBtnFolder
			Local $sMDir = _Music_GetProjectMusicDir(True)
			If $sMDir <> "" Then ShellExecute($sMDir)
		Case $idMusicBtnGenSample
			If Not $g_bPrevBusy Then _Music_RunGenerateSample()
		Case $idMusicBtnGenPack
			If Not $g_bPrevBusy Then _Music_RunGeneratePack()
		Case $idMusicBtnRegen
			If Not $g_bPrevBusy Then _Music_RunRegenSelected()
	EndSwitch
EndFunc

; =========================================================
; 2. ЧТЕНИЕ/СОХРАНЕНИЕ ПРЕСЕТОВ, РУЧНОЙ РЕЖИМ И СБОРКА ПРОМПТА
; =========================================================

Func _Music_EnsureStylesIniAnsi()
	If Not FileExists($g_sAmbientStylesFile) Then Return
	Local $hBin = FileOpen($g_sAmbientStylesFile, 16)
	If $hBin = -1 Then Return
	Local $dRaw = FileRead($hBin)
	FileClose($hBin)
	If BinaryLen($dRaw) < 3 Then Return

	Local $bIsUtf8 = False
	If BinaryMid($dRaw, 1, 3) = Binary("0xEFBBBF") Then
		$bIsUtf8 = True
	Else
		; Если нет UTF-16 BOM и встречаются характерные UTF-8 последовательности кириллицы (D0/D1 + 80..BF)
		If BinaryMid($dRaw, 1, 2) <> Binary("0xFFFE") And BinaryMid($dRaw, 1, 2) <> Binary("0xFEFF") Then
			Local $sTestAnsi = BinaryToString($dRaw, 1)
			If StringRegExp($sTestAnsi, "(?:Р[А-Яа-яЁё]|С[А-Яа-яЁё]){2,}") Then $bIsUtf8 = True
		EndIf
	EndIf

	If $bIsUtf8 Then
		Local $sTxt = BinaryToString($dRaw, 4) ; UTF-8 -> Unicode
		If StringLeft($sTxt, 1) = ChrW(0xFEFF) Then $sTxt = StringTrimLeft($sTxt, 1)
		Local $hOut = FileOpen($g_sAmbientStylesFile, 2 + 512) ; ANSI (Windows-1251)
		If $hOut <> -1 Then
			FileWrite($hOut, $sTxt)
			FileClose($hOut)
			_Log("[Музыка] ambient_styles.ini автоматически пересохранён из UTF-8 в ANSI.")
		EndIf
	EndIf
EndFunc

Func _Music_LoadStylesIni()
	Dim $g_aMusicStyles[0][4] ; [0]=sectionKey, [1]=name, [2]=bpm, [3]=keyscale
	If Not FileExists($g_sAmbientStylesFile) Then Return
	_Music_EnsureStylesIniAnsi()

	Local $aSecs = IniReadSectionNames($g_sAmbientStylesFile)
	If @error Or Not IsArray($aSecs) Then Return

	For $i = 1 To $aSecs[0]
		Local $sKey = StringStripWS($aSecs[$i], 3)
		If $sKey = "" Then ContinueLoop
		Local $sName = IniRead($g_sAmbientStylesFile, $sKey, "name", $sKey)
		Local $sBpm  = IniRead($g_sAmbientStylesFile, $sKey, "bpm", "72")
		Local $sKs   = IniRead($g_sAmbientStylesFile, $sKey, "keyscale", "A minor")

		Local $iR = UBound($g_aMusicStyles)
		ReDim $g_aMusicStyles[$iR + 1][4]
		$g_aMusicStyles[$iR][0] = $sKey
		$g_aMusicStyles[$iR][1] = $sName
		$g_aMusicStyles[$iR][2] = $sBpm
		$g_aMusicStyles[$iR][3] = $sKs
	Next
EndFunc

Func _Music_RepopulateStylesCombo($sSelectKey = "")
	If $idMusicCmbStyle = 0 Then Return
	Local $sStyleNames = ""
	Local $sSelStyleName = ""
	For $i = 0 To UBound($g_aMusicStyles) - 1
		If $sStyleNames <> "" Then $sStyleNames &= "|"
		$sStyleNames &= $g_aMusicStyles[$i][1]
		If $sSelectKey <> "" And $g_aMusicStyles[$i][0] = $sSelectKey Then $sSelStyleName = $g_aMusicStyles[$i][1]
	Next
	If $sStyleNames = "" Then
		$sStyleNames = "Детектив / Нуар-джаз"
		$sSelStyleName = $sStyleNames
	ElseIf $sSelStyleName = "" Then
		$sSelStyleName = $g_aMusicStyles[0][1]
	EndIf
	GUICtrlSetData($idMusicCmbStyle, "|" & $sStyleNames, $sSelStyleName)
EndFunc

Func _Music_GetSelectedStyleIdx()
	If UBound($g_aMusicStyles) = 0 Then Return -1
	Local $sSel = GUICtrlRead($idMusicCmbStyle)
	For $i = 0 To UBound($g_aMusicStyles) - 1
		If $g_aMusicStyles[$i][1] = $sSel Then Return $i
	Next
	Return 0
EndFunc

Func _Music_ApplyManualModeUI()
	If $g_hMusicGUI = 0 Then Return
	Local $iSt  = $g_bMusicManualPrompt ? $GUI_DISABLE : $GUI_ENABLE
	Local $iClr = $g_bMusicManualPrompt ? $g_iClrSandSubText : $g_iClrSandText

	GUICtrlSetState($idMusicSlTempo,   $iSt)
	GUICtrlSetState($idMusicSlMood,    $iSt)
	GUICtrlSetState($idMusicSlDrums,   $iSt)
	GUICtrlSetState($idMusicSlDensity, $iSt)

	GUICtrlSetColor($idMusicLblTempo,   $iClr)
	GUICtrlSetColor($idMusicLblMood,    $iClr)
	GUICtrlSetColor($idMusicLblDrums,   $iClr)
	GUICtrlSetColor($idMusicLblDensity, $iClr)
EndFunc

Func _Music_ApplySelectedStyle($bLoadPresetSliders = True)
	If $g_hMusicGUI = 0 Then Return
	Local $iIdx = _Music_GetSelectedStyleIdx()
	If $iIdx < 0 Then
		_Music_UpdateSlidersAndPrompt(Not $g_bMusicManualPrompt)
		Return
	EndIf

	Local $sKey = $g_aMusicStyles[$iIdx][0]
	$g_sMusicStyleKey = $sKey

	Local $bIsCustom = (IniRead($g_sAmbientStylesFile, $sKey, "custom", "0") = "1")
	Local $sSavedCap = IniRead($g_sAmbientStylesFile, $sKey, "caption", "")

	If $bLoadPresetSliders Then
		Local $sT = IniRead($g_sAmbientStylesFile, $sKey, "sl_tempo", "")
		Local $sM = IniRead($g_sAmbientStylesFile, $sKey, "sl_mood", "")
		Local $sD = IniRead($g_sAmbientStylesFile, $sKey, "sl_drums", "")
		Local $sN = IniRead($g_sAmbientStylesFile, $sKey, "sl_density", "")
		Local $sV = IniRead($g_sAmbientStylesFile, $sKey, "sl_var", "")
		Local $sMan = IniRead($g_sAmbientStylesFile, $sKey, "manual", "")

		If $sT <> "" Then GUICtrlSetData($idMusicSlTempo, Int(Number($sT)))
		If $sM <> "" Then GUICtrlSetData($idMusicSlMood, Int(Number($sM)))
		If $sD <> "" Then GUICtrlSetData($idMusicSlDrums, Int(Number($sD)))
		If $sN <> "" Then GUICtrlSetData($idMusicSlDensity, Int(Number($sN)))
		If $sV <> "" Then GUICtrlSetData($idMusicSlVar, Int(Number($sV)))

		If $sMan <> "" Then
			$g_bMusicManualPrompt = ($sMan = "1")
			GUICtrlSetState($idMusicChkManual, $g_bMusicManualPrompt ? $GUI_CHECKED : $GUI_UNCHECKED)
			_Music_ApplyManualModeUI()
		EndIf
	EndIf

	If ($bIsCustom Or $g_bMusicManualPrompt) And $sSavedCap <> "" Then
		GUICtrlSetData($idMusicEdPrompt, $sSavedCap)
		_Music_UpdateSlidersAndPrompt(False)
	Else
		_Music_UpdateSlidersAndPrompt(True)
	EndIf
EndFunc

Func _Music_SavePreset()
	If $g_hMusicGUI = 0 Then Return
	Local $sCurName = GUICtrlRead($idMusicCmbStyle)
	Local $sNewName = InputBox("Сохранить пресет музыки", _
			"Введите название пресета (новое имя создаст пункт в списке, существующее - обновит его):", _
			$sCurName, "", 400, 150, -1, -1, 0, $g_hMusicGUI)
	If @error Then Return
	$sNewName = StringStripWS($sNewName, 3)
	If $sNewName = "" Then Return

	Local $sPromptTxt = StringStripWS(StringReplace(StringReplace(GUICtrlRead($idMusicEdPrompt), @CRLF, " "), @LF, " "), 3)
	If $sPromptTxt = "" Then
		MsgBox(48, "Сохранить пресет", "Поле промпта пустое - нечего сохранять.", 0, $g_hMusicGUI)
		Return
	EndIf

	; Ищем существующую секцию с таким же именем, иначе создаём новую ASCII-секцию
	Local $sTargetKey = ""
	Local $sKeyScale = "A minor"
	Local $sBpm = "72"
	Local $iCurIdx = _Music_GetSelectedStyleIdx()
	If $iCurIdx >= 0 Then
		$sKeyScale = $g_aMusicStyles[$iCurIdx][3]
		$sBpm      = $g_aMusicStyles[$iCurIdx][2]
	EndIf

	For $i = 0 To UBound($g_aMusicStyles) - 1
		If StringLower($g_aMusicStyles[$i][1]) = StringLower($sNewName) Then
			$sTargetKey = $g_aMusicStyles[$i][0]
			$sKeyScale  = $g_aMusicStyles[$i][3]
			$sBpm       = $g_aMusicStyles[$i][2]
			ExitLoop
		EndIf
	Next
	If $sTargetKey = "" Then
		$sTargetKey = "preset_" & @YEAR & @MON & @MDAY & "_" & @HOUR & @MIN & @SEC
	EndIf

	$g_iMusicSlTempo   = GUICtrlRead($idMusicSlTempo)
	$g_iMusicSlMood    = GUICtrlRead($idMusicSlMood)
	$g_iMusicSlDrums   = GUICtrlRead($idMusicSlDrums)
	$g_iMusicSlDensity = GUICtrlRead($idMusicSlDensity)
	$g_iMusicSlVar     = GUICtrlRead($idMusicSlVar)
	$g_bMusicManualPrompt = (BitAND(GUICtrlRead($idMusicChkManual), $GUI_CHECKED) = $GUI_CHECKED)

	IniWrite($g_sAmbientStylesFile, $sTargetKey, "name",       $sNewName)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "bpm",        $sBpm)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "keyscale",   $sKeyScale)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "caption",    $sPromptTxt)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "sl_tempo",   $g_iMusicSlTempo)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "sl_mood",    $g_iMusicSlMood)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "sl_drums",   $g_iMusicSlDrums)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "sl_density", $g_iMusicSlDensity)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "sl_var",     $g_iMusicSlVar)
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "manual",     $g_bMusicManualPrompt ? "1" : "0")
	IniWrite($g_sAmbientStylesFile, $sTargetKey, "custom",     "1")

	$g_sMusicStyleKey = $sTargetKey
	_Music_LoadStylesIni()
	_Music_RepopulateStylesCombo($sTargetKey)
	_Music_SaveStateFromUI()
	_Log("[Музыка] Пресет сохранён в ambient_styles.ini: " & $sNewName & " [" & $sTargetKey & "]")
EndFunc

Func _Music_BuildPromptParts($iTempo, $iMood, $iDrums, $iDensity, $iVar, _
		ByRef $sBaseCap, ByRef $sKeyScale, ByRef $iBpmOut, ByRef $sFullCapOut, ByRef $sNegOut, _
		ByRef $sRuTempo, ByRef $sRuMood, ByRef $sRuDrums, ByRef $sRuDensity, ByRef $sRuVar)

	Local $iIdx = _Music_GetSelectedStyleIdx()
	$sBaseCap = "calm cinematic underscore, warm strings, felt piano, hi-fi, instrumental"
	$sKeyScale = "A minor"
	Local $iBaseBpm = 72
	If $iIdx >= 0 Then
		Local $sKey = $g_aMusicStyles[$iIdx][0]
		$g_sMusicStyleKey = $sKey
		$sBaseCap  = IniRead($g_sAmbientStylesFile, $sKey, "caption", $sBaseCap)
		$sKeyScale = $g_aMusicStyles[$iIdx][3]
		$iBaseBpm  = Int(Number($g_aMusicStyles[$iIdx][2]))
		If $iBaseBpm < 50 Or $iBaseBpm > 140 Then $iBaseBpm = 72
	EndIf

	; 1. Темп (лаконичные теги)
	Local $sEnTempo = ""
	Local $iCalcBpm = Int($iBaseBpm + (($iTempo - 50) * 0.5))
	If $iCalcBpm < 55 Then $iCalcBpm = 55
	If $iCalcBpm > 125 Then $iCalcBpm = 125
	If $iDrums = 0 Then
		$iBpmOut = 0
		If $iTempo < 25 Then
			$sEnTempo = "very slow"
			$sRuTempo = "Темп: Очень медленно (без бита)"
		ElseIf $iTempo < 55 Then
			$sEnTempo = "slow unhurried"
			$sRuTempo = "Темп: Спокойно, неторопливо (без бита)"
		ElseIf $iTempo < 80 Then
			$sEnTempo = "moderate flow"
			$sRuTempo = "Темп: Умеренно, плавно (без бита)"
		Else
			$sEnTempo = "flowing brisk"
			$sRuTempo = "Темп: Оживлённо, подвижно (без бита)"
		EndIf
	Else
		$iBpmOut = $iCalcBpm
		If $iTempo < 25 Then
			$sEnTempo = "slow tempo"
			$sRuTempo = "Темп: Медленно (" & $iCalcBpm & " BPM)"
		ElseIf $iTempo < 55 Then
			$sEnTempo = "mid-tempo"
			$sRuTempo = "Темп: Умеренно (" & $iCalcBpm & " BPM)"
		ElseIf $iTempo < 80 Then
			$sEnTempo = "upbeat groove"
			$sRuTempo = "Темп: Оживлённо (" & $iCalcBpm & " BPM)"
		Else
			$sEnTempo = "fast energetic"
			$sRuTempo = "Темп: Бодро (" & $iCalcBpm & " BPM)"
		EndIf
	EndIf

	; 2. Настроение / Бодрость
	Local $sEnMood = ""
	If $iMood < 20 Then
		$sEnMood = "dark, tense"
		$sRuMood = "Настроение: Мрачно, тревожно (" & $iMood & "%)"
	ElseIf $iMood < 40 Then
		$sEnMood = "melancholic, moody"
		$sRuMood = "Настроение: Меланхолично, задумчиво (" & $iMood & "%)"
	ElseIf $iMood < 65 Then
		$sEnMood = "calm, atmospheric"
		$sRuMood = "Настроение: Спокойно, атмосферно (" & $iMood & "%)"
	ElseIf $iMood < 85 Then
		$sEnMood = "warm, hopeful"
		$sRuMood = "Настроение: Тепло, светло (" & $iMood & "%)"
	Else
		$sEnMood = "bright, uplifting"
		$sRuMood = "Настроение: Бодро, приключенчески (" & $iMood & "%)"
	EndIf

	; 3. Ударные / Ритм
	Local $sEnDrums = ""
	If $iDrums = 0 Then
		$sEnDrums = "beatless"
		$sNegOut  = "vocals, singing, voice, speech, drums, percussion, drum kit, kick drum, snare, hi-hat, beat, rhythm"
		$sRuDrums = "Ударные: 0% (без ударных, beatless)"
	ElseIf $iDrums <= 35 Then
		$sEnDrums = "brushed drums, soft percussion"
		$sNegOut  = "vocals, singing, voice, speech, heavy drums, rock drums, loud snare"
		$sRuDrums = "Ударные: " & $iDrums & "% (щётки / лёгкая перкуссия)"
	ElseIf $iDrums <= 70 Then
		$sEnDrums = "live acoustic drums, steady groove"
		$sNegOut  = "vocals, singing, voice, speech, aggressive metal drums, EDM drop"
		$sRuDrums = "Ударные: " & $iDrums & "% (живые мягкие ударные)"
	Else
		$sEnDrums = "punchy live drums, driving percussion"
		$sNegOut  = "vocals, singing, voice, speech"
		$sRuDrums = "Ударные: " & $iDrums & "% (плотные драматичные барабаны)"
	EndIf

	; 4. Плотность / Насыщенность
	Local $sEnDensity = ""
	If $iDensity < 25 Then
		$sEnDensity = "sparse, minimalist, airy"
		$sRuDensity = "Плотность: Воздушно, минимум инструментов (" & $iDensity & "%)"
	ElseIf $iDensity < 55 Then
		$sEnDensity = "light balanced underscore"
		$sRuDensity = "Плотность: Лёгкий сбалансированный фон (" & $iDensity & "%)"
	ElseIf $iDensity < 80 Then
		$sEnDensity = "layered warm arrangement"
		$sRuDensity = "Плотность: Насыщенная аранжировка (" & $iDensity & "%)"
	Else
		$sEnDensity = "lush rich ensemble"
		$sRuDensity = "Плотность: Плотный кинематографичный звук (" & $iDensity & "%)"
	EndIf

	; 5. Вариативность от образца
	If $iVar <= 35 Then
		$sRuVar = "Вариативность: " & $iVar & "% (близко к теме образца, cover 0.40-0.55)"
	ElseIf $iVar <= 70 Then
		$sRuVar = "Вариативность: " & $iVar & "% (свободная вариация от образца, cover 0.15-0.35)"
	Else
		$sRuVar = "Вариативность: " & $iVar & "% (новая мелодия в том же стиле, без src-audio)"
	EndIf

	; В ручном режиме не навязываем BPM и не режем ударные в lm_negative_prompt
	If $g_bMusicManualPrompt Then
		$iBpmOut = 0
		$sNegOut = "vocals, singing, voice, speech"
	EndIf

	$sFullCapOut = $sBaseCap & ", " & $sEnMood & ", " & $sEnTempo & ", " & $sEnDrums & ", " & $sEnDensity
EndFunc

Func _Music_UpdateSlidersAndPrompt($bOverwriteEdit = True)
	If $g_hMusicGUI = 0 Then Return
	$g_iMusicSlTempo   = GUICtrlRead($idMusicSlTempo)
	$g_iMusicSlMood    = GUICtrlRead($idMusicSlMood)
	$g_iMusicSlDrums   = GUICtrlRead($idMusicSlDrums)
	$g_iMusicSlDensity = GUICtrlRead($idMusicSlDensity)
	$g_iMusicSlVar     = GUICtrlRead($idMusicSlVar)

	Local $sBaseCap = "", $sKs = "", $iBpm = 0, $sFullCap = "", $sNeg = ""
	Local $sRuT = "", $sRuM = "", $sRuD = "", $sRuDen = "", $sRuV = ""
	_Music_BuildPromptParts($g_iMusicSlTempo, $g_iMusicSlMood, $g_iMusicSlDrums, $g_iMusicSlDensity, $g_iMusicSlVar, _
			$sBaseCap, $sKs, $iBpm, $sFullCap, $sNeg, $sRuT, $sRuM, $sRuD, $sRuDen, $sRuV)

	GUICtrlSetData($idMusicLblTempo,   $sRuT)
	GUICtrlSetData($idMusicLblMood,    $sRuM)
	GUICtrlSetData($idMusicLblDrums,   $sRuD)
	GUICtrlSetData($idMusicLblDensity, $sRuDen)
	GUICtrlSetData($idMusicLblVar,     $sRuV)

	If $bOverwriteEdit And Not $g_bMusicManualPrompt Then GUICtrlSetData($idMusicEdPrompt, $sFullCap)

	If $g_bMusicManualPrompt Then
		GUICtrlSetData($idMusicLblMeta, "Key: " & $sKs & " | BPM: авто | Neg: только вокал")
	Else
		Local $sBpmLbl = ($iBpm > 0) ? ($iBpm & " BPM") : "авто (beatless)"
		GUICtrlSetData($idMusicLblMeta, "Key: " & $sKs & " | BPM: " & $sBpmLbl)
	EndIf
EndFunc

Func _Music_UpdateMixInfoLabel()
	If $g_hMusicGUI = 0 Or $idMusicLblMixInfo = 0 Then Return
	Local $sDlgTxt = $g_bMusicDialogueMute ? "выкл. на диалогах" : "играет всегда"
	Local $sInfo = "settings.ini [Music_Mix]: громкость " & StringFormat("%.1f", $g_fMusicVolDb) & " дБ, фейд " & _
			StringFormat("%.1f", $g_fMusicFadeSec) & " с, пауза тишины >= " & $g_iMusicSilenceMinSec & " с, дакинг " & _
			StringFormat("%.1f", $g_fMusicDuckDepthDb) & " дБ, " & $sDlgTxt
	GUICtrlSetData($idMusicLblMixInfo, $sInfo)
EndFunc

Func _Music_SaveStateFromUI()
	If $g_hMusicGUI = 0 Then Return
	$g_iMusicSlTempo   = GUICtrlRead($idMusicSlTempo)
	$g_iMusicSlMood    = GUICtrlRead($idMusicSlMood)
	$g_iMusicSlDrums   = GUICtrlRead($idMusicSlDrums)
	$g_iMusicSlDensity = GUICtrlRead($idMusicSlDensity)
	$g_iMusicSlVar     = GUICtrlRead($idMusicSlVar)
	$g_sMusicPackMode  = GUICtrlRead($idMusicCmbPack)
	$g_sMusicDurMode   = GUICtrlRead($idMusicCmbDur)
	$g_bMusicMixEnable = (BitAND(GUICtrlRead($idMusicChkEnable), $GUI_CHECKED) = $GUI_CHECKED)
	$g_bMusicManualPrompt = (BitAND(GUICtrlRead($idMusicChkManual), $GUI_CHECKED) = $GUI_CHECKED)
	_SaveSettings()
EndFunc

; =========================================================
; 3. СПИСОК ТРЕКОВ ПРОЕКТА И ПРОСЛУШКА
; =========================================================

Func _Music_GetProjectMusicDir($bCreate = False)
	Local $sProjDir = _ResolveCurrentProjectDir()
	If $sProjDir = "" Then
		Local $sTmpDir = $g_sOutputDir & "\_music_sandbox"
		If $bCreate Then DirCreate($sTmpDir)
		Return $sTmpDir
	EndIf
	Local $sMDir = $sProjDir & "\music"
	If $bCreate Then DirCreate($sMDir)
	Return $sMDir
EndFunc

Func _Music_RefreshTracksList()
	If $g_hMusicGUI = 0 Or $idMusicLV = 0 Then Return
	_GUICtrlListView_DeleteAllItems($idMusicLV)
	Dim $g_aMusicTrackFiles[0]

	Local $sMDir = _Music_GetProjectMusicDir(False)
	If $sMDir = "" Or Not FileExists($sMDir) Then Return

	Local $aWavs = _FileListToArray($sMDir, "*.wav", $FLTA_FILES)
	If @error Or Not IsArray($aWavs) Then Return
	_ArraySort($aWavs, 0, 1)

	For $i = 1 To $aWavs[0]
		Local $sName = $aWavs[$i]
		Local $sPath = $sMDir & "\" & $sName
		Local $iDurMs = _SrtGetWavDurationMsFast($sPath)
		Local $sDur = ($iDurMs > 0) ? StringFormat("%.1f с", $iDurMs / 1000.0) : "?"
		Local $sSz  = StringFormat("%.1f МБ", FileGetSize($sPath) / 1048576.0)
		Local $sLayer = "фон"
		Local $sLow = StringLower($sName)
		If StringInStr($sLow, "_sample") > 0 Then
			$sLayer = "образец"
		ElseIf StringInStr($sLow, "calm") > 0 Then
			$sLayer = "спокойный (calm)"
		ElseIf StringInStr($sLow, "tense") > 0 Then
			$sLayer = "тревожный (tense)"
		ElseIf StringInStr($sLow, "action") > 0 Then
			$sLayer = "динамика (action)"
		EndIf

		Local $iRow = _GUICtrlListView_AddItem($idMusicLV, $sName)
		_GUICtrlListView_AddSubItem($idMusicLV, $iRow, $sLayer, 1)
		_GUICtrlListView_AddSubItem($idMusicLV, $iRow, $sDur, 2)
		_GUICtrlListView_AddSubItem($idMusicLV, $iRow, $sSz, 3)
		_ArrayAdd($g_aMusicTrackFiles, $sPath)
	Next
EndFunc

Func _Music_StopPlayback()
	_Prev_MciSend("stop ac_music_snd")
	_Prev_MciSend("close ac_music_snd")
EndFunc

Func _Music_PlaySelectedTrack()
	Local $iSel = _GUICtrlListView_GetNextItem($idMusicLV)
	If $iSel < 0 Or $iSel >= UBound($g_aMusicTrackFiles) Then
		MsgBox(48, "Прослушка музыки", "Выберите трек из списка.", 0, $g_hMusicGUI)
		Return
	EndIf
	Local $sPath = $g_aMusicTrackFiles[$iSel]
	If Not FileExists($sPath) Then Return
	_Music_StopPlayback()
	_Prev_MciSend('open "' & $sPath & '" type waveaudio alias ac_music_snd')
	_Prev_MciSend("play ac_music_snd")
EndFunc

Func _Music_DeleteSelectedTrack()
	Local $iSel = _GUICtrlListView_GetNextItem($idMusicLV)
	If $iSel < 0 Or $iSel >= UBound($g_aMusicTrackFiles) Then Return
	Local $sPath = $g_aMusicTrackFiles[$iSel]
	_Music_StopPlayback()
	If FileExists($sPath) Then
		FileDelete($sPath)
		_Log("[Музыка] Удалён трек: " & StringRegExpReplace($sPath, "^.*\\", ""))
		_Music_RefreshTracksList()
	EndIf
EndFunc

; =========================================================
; 4. ГЕНЕРАЦИЯ ТРЕКОВ ЧЕРЕЗ ACE-STEP 1.5 (CUDA)
; =========================================================

Func _Music_FindAceStepBin($sExeName)
	If FileExists($g_sBinDir & "\acestep\" & $sExeName) Then Return $g_sBinDir & "\acestep\" & $sExeName
	If FileExists($g_sBinDir & "\" & $sExeName) Then Return $g_sBinDir & "\" & $sExeName
	Return ""
EndFunc

Func _Music_FindModelByMask($sMask)
	Local $aF = _FileListToArray($g_sModelsDir, $sMask, $FLTA_FILES)
	If Not @error And IsArray($aF) And $aF[0] > 0 Then Return $g_sModelsDir & "\" & $aF[1]
	Return ""
EndFunc

Func _Music_ResolveAceStepEnv(ByRef $sLmExe, ByRef $sSynthExe, ByRef $sLmModel, ByRef $sDitModel, ByRef $sEmbModel, ByRef $sVaeModel)
	$sLmExe    = _Music_FindAceStepBin("ace-lm.exe")
	$sSynthExe = _Music_FindAceStepBin("ace-synth.exe")
	If $sLmExe = "" Or $sSynthExe = "" Then
		MsgBox(16, "ACE-Step 1.5", "Не найдены ace-lm.exe и/или ace-synth.exe в папке Bin\ или Bin\acestep\.", 0, $g_hMusicGUI)
		Return False
	EndIf

	; Используем выбранные в Настройках GGUF-модели (или дефолтный пресет 2) + автодокачка VAE и недостающих моделей
	$sDitModel = ($g_sAceDitModel <> "") ? $g_sAceDitModel : ($g_sModelsDir & "\acestep-v15-turbo-Q8_0.gguf")
	$sLmModel  = ($g_sAceLmModel  <> "") ? $g_sAceLmModel  : ($g_sModelsDir & "\acestep-5Hz-lm-1.7B-Q8_0.gguf")
	$sEmbModel = ($g_sAceEmbModel <> "") ? $g_sAceEmbModel : ($g_sModelsDir & "\Qwen3-Embedding-0.6B-Q8_0.gguf")
	$sVaeModel = $g_sModelsDir & "\vae-BF16.gguf"

	If Not _EnsureModelAvailable($sDitModel, "music") Then Return False
	If Not _EnsureModelAvailable($sLmModel,  "music") Then Return False
	If Not _EnsureModelAvailable($sEmbModel, "music") Then Return False
	If Not _EnsureModelAvailable($sVaeModel, "music") Then Return False

	$g_sAceDitModel = $sDitModel
	$g_sAceLmModel  = $sLmModel
	$g_sAceEmbModel = $sEmbModel
	Return True
EndFunc

Func _Music_RunOneAceStepTrack($sOutWav, $sCaption, $sNegPrompt, $sKeyScale, $iBpm, $fDurSec, $sSrcAudio = "", $fCoverStrength = 0.0)
	Local $sLmExe = "", $sSynthExe = "", $sLmModel = "", $sDitModel = "", $sEmbModel = "", $sVaeModel = ""
	If Not _Music_ResolveAceStepEnv($sLmExe, $sSynthExe, $sLmModel, $sDitModel, $sEmbModel, $sVaeModel) Then Return False

	Local $sOutDir = StringRegExpReplace($sOutWav, "\\[^\\]+$", "")
	DirCreate($sOutDir)
	Local $sReqJson   = $sOutDir & "\_ace_req.json"
	Local $sLmOutJson = $sOutDir & "\_ace_req0.json"   ; ace-lm: input.json -> input0.json
	Local $sSynthWav  = $sOutDir & "\_ace_req00.wav"   ; ace-synth --wav: input0.json -> input00.wav
	Local $sSynthWav2 = $sOutDir & "\_ace_req0.wav"    ; фоллбэк, если synth запускался от _ace_req.json
	FileDelete($sReqJson)
	FileDelete($sLmOutJson)
	FileDelete($sSynthWav)
	FileDelete($sSynthWav2)

	Local $iSeed = Random(10000, 9999999, 1)
	Local $sBpmField = ($iBpm > 0) ? ('  "bpm": ' & $iBpm & ',' & @CRLF) : ""
	Local $sCoverField = ($sSrcAudio <> "" And FileExists($sSrcAudio) And $fCoverStrength > 0.01) _
			? ('  "audio_cover_strength": ' & StringReplace(StringFormat("%.2f", $fCoverStrength), ",", ".") & ',' & @CRLF) : ""

	Local $sJson = "{" & @CRLF & _
			'  "caption": "' & _JsonEscape($sCaption) & '",' & @CRLF & _
			'  "lyrics": "[intro]\n[inst]\n[outro]",' & @CRLF & _
			'  "instrumental": true,' & @CRLF & _
			'  "keyscale": "' & _JsonEscape($sKeyScale) & '",' & @CRLF & _
			$sBpmField & _
			'  "duration": ' & StringReplace(StringFormat("%.1f", $fDurSec), ",", ".") & ',' & @CRLF & _
			'  "seed": ' & $iSeed & ',' & @CRLF & _
			'  "use_cot_caption": false,' & @CRLF & _
			'  "lm_cfg_scale": 2.5,' & @CRLF & _
			'  "lm_negative_prompt": "' & _JsonEscape($sNegPrompt) & '",' & @CRLF & _
			$sCoverField & _
			'  "inference_steps": ' & ((StringInStr(StringLower($sDitModel), "turbo") > 0) ? 8 : 32) & @CRLF & _
			"}"
	_WriteUtf8NoBom($sReqJson, $sJson)

	; Фаза 1: ace-lm.exe --request <json> --model <gguf> -> создаёт _ace_req0.json
	Local $sCmdLm = '"' & $sLmExe & '" --request "' & $sReqJson & '" --model "' & $sLmModel & '"'
	_Log("[Музыка] ACE-Step Фаза 1 (ace-lm, " & Int($fDurSec) & "с, seed=" & $iSeed & ")...")
	GUICtrlSetData($idLblStatus, "Музыка ACE-Step: генерация кодов (ace-lm, " & Int($fDurSec) & "с)...")

	If Not _Music_RunProcessWaitable($sCmdLm, $g_sBinDir) Then
		FileDelete($sReqJson)
		FileDelete($sLmOutJson)
		Return False
	EndIf

	Local $sSynthReq = FileExists($sLmOutJson) ? $sLmOutJson : $sReqJson
	Local $sExpectedWav = FileExists($sLmOutJson) ? $sSynthWav : $sSynthWav2

	; Фаза 2: ace-synth.exe --request <json> --text-encoder <gguf> --dit <gguf> --vae <gguf> --wav
	Local $sSrcArg = ($sSrcAudio <> "" And FileExists($sSrcAudio) And $fCoverStrength > 0.01) ? (' --src-audio "' & $sSrcAudio & '"') : ""
	Local $sCmdSy = '"' & $sSynthExe & '" --request "' & $sSynthReq & '" --text-encoder "' & $sEmbModel & '" --dit "' & $sDitModel & '" --vae "' & $sVaeModel & '" --wav' & $sSrcArg
	_Log("[Музыка] ACE-Step Фаза 2 (ace-synth -> " & StringRegExpReplace($sOutWav, "^.*\\", "") & ")...")
	GUICtrlSetData($idLblStatus, "Музыка ACE-Step: синтез аудио (ace-synth)...")

	Local $bOk = _Music_RunProcessWaitable($sCmdSy, $g_sBinDir)
	Local $bMoved = False
	If $bOk And FileExists($sExpectedWav) And FileGetSize($sExpectedWav) > 4000 Then
		$bMoved = FileMove($sExpectedWav, $sOutWav, 1)
	EndIf

	FileDelete($sReqJson)
	FileDelete($sLmOutJson)
	FileDelete($sSynthWav)
	FileDelete($sSynthWav2)
	Return ($bMoved And FileExists($sOutWav) And FileGetSize($sOutWav) > 4000)
EndFunc

Func _Music_RunProcessWaitable($sCmd, $sWorkDir)
	_Log("[Музыка] CMD: " & $sCmd)
	$g_iRunningPid = Run($sCmd, $sWorkDir, @SW_HIDE, $STDERR_MERGED)
	If $g_iRunningPid = 0 Then
		_Log("[Музыка] ОШИБКА: не удалось запустить процесс.")
		Return False
	EndIf

	Local $sBuf = ""
	While ProcessExists($g_iRunningPid)
		Local $aMsg = GUIGetMsg(1)
		_Prev_Tick()
		_Music_Tick()
		If $g_hMusicGUI <> 0 And $aMsg[1] = $g_hMusicGUI Then
			If $aMsg[0] = $GUI_EVENT_CLOSE Then _Music_Close()
		ElseIf $aMsg[1] = $hGUI Then
			Switch $aMsg[0]
				Case $idBtnStop
					$g_bStopRequested = True
					RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
					$g_iRunningPid = 0
					Return False
				Case $GUI_EVENT_CLOSE
					$g_bStopRequested = True
					RunWait(@ComSpec & " /c taskkill /F /T /PID " & $g_iRunningPid, "", @SW_HIDE)
					_Prev_Close()
					_Music_Close()
					_PreventSleep(False)
					_SaveSettings()
					Exit
			EndSwitch
		EndIf
		Local $sCh = StdoutRead($g_iRunningPid)
		If $sCh <> "" Then $sBuf &= $sCh
		Sleep(25)
	WEnd
	$sBuf &= StdoutRead($g_iRunningPid)
	$g_iRunningPid = 0

	$sBuf = StringReplace(StringReplace($sBuf, @CRLF, @LF), @CR, @LF)
	Local $aLines = StringSplit($sBuf, @LF, 2)
	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL <> "" Then _Log("[ACE] " & $sL)
	Next
	Return (Not $g_bStopRequested)
EndFunc

Func _Music_GetSelectedDurSec()
	Local $sD = GUICtrlRead($idMusicCmbDur)
	Local $aM = StringRegExp($sD, "(\d+)", 1)
	If IsArray($aM) Then Return Number($aM[0])
	Return 90.0
EndFunc

Func _Music_CalcCoverStrengthFromVar($iVar)
	If $iVar > 70 Then Return 0.0 ; новая мелодия без src-audio
	If $iVar <= 35 Then
		Return 0.55 - ($iVar / 35.0) * 0.15 ; 0.55 .. 0.40
	EndIf
	Return 0.35 - (($iVar - 35.0) / 35.0) * 0.20 ; 0.35 .. 0.15
EndFunc

Func _Music_RunGenerateSample()
	_Music_SaveStateFromUI()
	_Music_StopPlayback()
	_LlamaStop(True)

	Local $sBaseCap = "", $sKs = "", $iBpm = 0, $sAutoCap = "", $sNeg = ""
	Local $sRuT = "", $sRuM = "", $sRuD = "", $sRuDen = "", $sRuV = ""
	_Music_BuildPromptParts($g_iMusicSlTempo, $g_iMusicSlMood, $g_iMusicSlDrums, $g_iMusicSlDensity, $g_iMusicSlVar, _
			$sBaseCap, $sKs, $iBpm, $sAutoCap, $sNeg, $sRuT, $sRuM, $sRuD, $sRuDen, $sRuV)

	Local $sUseCap = StringStripWS(GUICtrlRead($idMusicEdPrompt), 3)
	If $sUseCap = "" Then $sUseCap = $sAutoCap

	Local $sMDir = _Music_GetProjectMusicDir(True)
	Local $sSampleWav = $sMDir & "\_sample.wav"

	$g_bStopRequested = False
	_SetActionButtonsState(True)
	_PreventSleep(True)
	GUICtrlSetData($idProgress, 20)

	Local $bOk = _Music_RunOneAceStepTrack($sSampleWav, $sUseCap, $sNeg, $sKs, $iBpm, 30.0)
	_PreventSleep(False)

	If $bOk Then
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("[Музыка] Образец (30с) готов: " & $sSampleWav)
		_Music_RefreshTracksList()
		_Prev_MciSend('open "' & $sSampleWav & '" type waveaudio alias ac_music_snd')
		_Prev_MciSend("play ac_music_snd")
	Else
		_FinishPipeline($g_bStopRequested ? "[Музыка] Генерация образца остановлена." : "[Музыка] ОШИБКА генерации образца ACE-Step.")
	EndIf
EndFunc

Func _Music_RunGeneratePack()
	_Music_SaveStateFromUI()
	_Music_StopPlayback()
	_LlamaStop(True)

	Local $sMDir = _Music_GetProjectMusicDir(True)
	Local $fDurSec = _Music_GetSelectedDurSec()
	Local $bFullPack = (StringInStr(GUICtrlRead($idMusicCmbPack), "5 ") > 0)

	Local $aPlan[0][3] ; [0]=fileName, [1]=moodOverride (-1 = from slider), [2]=drumsOverride (-1 = from slider)
	Local $iR = 0
	For $c = 1 To 3
		ReDim $aPlan[$iR + 1][3]
		$aPlan[$iR][0] = "calm_0" & $c & ".wav"
		$aPlan[$iR][1] = -1
		$aPlan[$iR][2] = -1
		$iR += 1
	Next
	If $bFullPack Then
		ReDim $aPlan[$iR + 2][3]
		$aPlan[$iR][0] = "tense_01.wav"
		$aPlan[$iR][1] = 15 ; мрачно/тревожно
		$aPlan[$iR][2] = ($g_iMusicSlDrums > 20) ? $g_iMusicSlDrums : 0
		$aPlan[$iR + 1][0] = "action_01.wav"
		$aPlan[$iR + 1][1] = 80 ; бодро/напряжённо
		$aPlan[$iR + 1][2] = ($g_iMusicSlDrums > 45) ? $g_iMusicSlDrums : 45
	EndIf

	Local $sSampleWav = $sMDir & "\_sample.wav"
	Local $fCover = _Music_CalcCoverStrengthFromVar($g_iMusicSlVar)
	Local $sUseSrc = (FileExists($sSampleWav) And $fCover > 0.01) ? $sSampleWav : ""

	$g_bStopRequested = False
	_SetActionButtonsState(True)
	_PreventSleep(True)
	GUICtrlSetData($idProgress, 0)

	Local $iTot = UBound($aPlan)
	Local $iDone = 0
	For $i = 0 To $iTot - 1
		If $g_bStopRequested Then ExitLoop
		Local $iUseMood  = ($aPlan[$i][1] >= 0) ? $aPlan[$i][1] : $g_iMusicSlMood
		Local $iUseDrums = ($aPlan[$i][2] >= 0) ? $aPlan[$i][2] : $g_iMusicSlDrums

		Local $sBaseCap = "", $sKs = "", $iBpm = 0, $sFullCap = "", $sNeg = ""
		Local $sRuT = "", $sRuM = "", $sRuD = "", $sRuDen = "", $sRuV = ""
		_Music_BuildPromptParts($g_iMusicSlTempo, $iUseMood, $iUseDrums, $g_iMusicSlDensity, $g_iMusicSlVar, _
				$sBaseCap, $sKs, $iBpm, $sFullCap, $sNeg, $sRuT, $sRuM, $sRuD, $sRuDen, $sRuV)

		; Для спокойных слоёв берём ручные правки из поля, если пользователь что-то дописал
		If $aPlan[$i][1] < 0 Then
			Local $sEdCap = StringStripWS(GUICtrlRead($idMusicEdPrompt), 3)
			If $sEdCap <> "" Then $sFullCap = $sEdCap
		EndIf

		Local $sOutWav = $sMDir & "\" & $aPlan[$i][0]
		_Log("[Музыка] Сборка пачки (" & ($i + 1) & "/" & $iTot & "): " & $aPlan[$i][0] & " (" & Int($fDurSec) & "с)...")
		If _Music_RunOneAceStepTrack($sOutWav, $sFullCap, $sNeg, $sKs, $iBpm, $fDurSec, $sUseSrc, $fCover) Then
			$iDone += 1
			_Music_RefreshTracksList()
		EndIf
		GUICtrlSetData($idProgress, Round((($i + 1) / $iTot) * 100))
	Next

	_PreventSleep(False)
	If $g_bStopRequested Then
		_FinishPipeline("[Музыка] Сборка пачки остановлена (готово: " & $iDone & "/" & $iTot & ").")
	Else
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("[Музыка] Пачка готова: " & $iDone & "/" & $iTot & " треков -> " & $sMDir)
	EndIf
EndFunc

Func _Music_RunRegenSelected()
	Local $iSel = _GUICtrlListView_GetNextItem($idMusicLV)
	If $iSel < 0 Or $iSel >= UBound($g_aMusicTrackFiles) Then
		MsgBox(48, "Перегенерация", "Выберите трек в списке для перегенерации.", 0, $g_hMusicGUI)
		Return
	EndIf
	Local $sTargetWav = $g_aMusicTrackFiles[$iSel]
	Local $sName = StringLower(StringRegExpReplace($sTargetWav, "^.*\\", ""))
	Local $fDurSec = (StringInStr($sName, "_sample") > 0) ? 30.0 : _Music_GetSelectedDurSec()

	_Music_SaveStateFromUI()
	_Music_StopPlayback()
	_LlamaStop(True)

	Local $sBaseCap = "", $sKs = "", $iBpm = 0, $sFullCap = "", $sNeg = ""
	Local $sRuT = "", $sRuM = "", $sRuD = "", $sRuDen = "", $sRuV = ""
	_Music_BuildPromptParts($g_iMusicSlTempo, $g_iMusicSlMood, $g_iMusicSlDrums, $g_iMusicSlDensity, $g_iMusicSlVar, _
			$sBaseCap, $sKs, $iBpm, $sFullCap, $sNeg, $sRuT, $sRuM, $sRuD, $sRuDen, $sRuV)
	Local $sEdCap = StringStripWS(GUICtrlRead($idMusicEdPrompt), 3)
	If $sEdCap <> "" Then $sFullCap = $sEdCap

	Local $sMDir = _Music_GetProjectMusicDir(True)
	Local $sSampleWav = $sMDir & "\_sample.wav"
	Local $fCover = (StringInStr($sName, "_sample") > 0) ? 0.0 : _Music_CalcCoverStrengthFromVar($g_iMusicSlVar)
	Local $sUseSrc = (FileExists($sSampleWav) And $fCover > 0.01) ? $sSampleWav : ""

	$g_bStopRequested = False
	_SetActionButtonsState(True)
	_PreventSleep(True)
	GUICtrlSetData($idProgress, 20)

	Local $bOk = _Music_RunOneAceStepTrack($sTargetWav, $sFullCap, $sNeg, $sKs, $iBpm, $fDurSec, $sUseSrc, $fCover)
	_PreventSleep(False)

	If $bOk Then
		GUICtrlSetData($idProgress, 100)
		_FinishPipeline("[Музыка] Трек перегенерирован: " & $sName)
		_Music_RefreshTracksList()
	Else
		_FinishPipeline($g_bStopRequested ? "[Музыка] Перегенерация остановлена." : "[Музыка] ОШИБКА перегенерации трека.")
	EndIf
EndFunc

; =========================================================
; 5. ПОДМЕШКА ФОНОВОЙ МУЗЫКИ ПРИ СБОРКЕ ГЛАВ MP3
; =========================================================

Func _Music_CollectProjectPool($sProjDir, ByRef $aCalmOut, ByRef $aTenseOut, ByRef $aActionOut)
	Dim $aCalmOut[0]
	Dim $aTenseOut[0]
	Dim $aActionOut[0]
	Local $sMDir = $sProjDir & "\music"
	If Not FileExists($sMDir) Then Return 0

	Local $aWavs = _FileListToArray($sMDir, "*.wav", $FLTA_FILES)
	If @error Or Not IsArray($aWavs) Then Return 0
	_ArraySort($aWavs, 0, 1)

	Local $iTotal = 0
	For $i = 1 To $aWavs[0]
		Local $sLow = StringLower($aWavs[$i])
		If StringInStr($sLow, "_sample") > 0 Then ContinueLoop
		Local $sFull = $sMDir & "\" & $aWavs[$i]
		If FileGetSize($sFull) < 4000 Then ContinueLoop
		If StringInStr($sLow, "tense") > 0 Then
			_ArrayAdd($aTenseOut, $sFull)
		ElseIf StringInStr($sLow, "action") > 0 Then
			_ArrayAdd($aActionOut, $sFull)
		Else
			_ArrayAdd($aCalmOut, $sFull)
		EndIf
		$iTotal += 1
	Next
	Return $iTotal
EndFunc

; Анализирует текст куска (tagged\ или chunks\): интенсивный диалог, тревога/динамика, отбивка сцены
Func _Music_AnalyzeChunkText($sProjDir, $sWavName, ByRef $bIntenseDialogue, ByRef $sMoodOut, ByRef $bHasBreak)
	$bIntenseDialogue = False
	$sMoodOut = "calm"
	$bHasBreak = False

	Local $sBase = StringRegExpReplace($sWavName, "\.wav$", "")
	Local $sTxtPath = $sProjDir & "\tagged\" & $sBase & ".txt"
	If Not FileExists($sTxtPath) Then $sTxtPath = $sProjDir & "\chunks\" & $sBase & ".txt"
	If Not FileExists($sTxtPath) Then Return

	Local $sRaw = _ReadTextAutoEncoding($sTxtPath)
	If $sRaw = "" Then Return

	If StringInStr($sRaw, "[long pause]") > 0 Then $bHasBreak = True

	Local $aLines = StringSplit(StringReplace(StringReplace($sRaw, @CRLF, @LF), @CR, @LF), @LF, 2)
	Local $iNonEmpty = 0, $iDashLines = 0
	For $i = 0 To UBound($aLines) - 1
		Local $sL = StringStripWS($aLines[$i], 3)
		If $sL = "" Then ContinueLoop
		$iNonEmpty += 1
		If StringRegExp($sL, "^(\-\s+|\[[^\]]+\]\s*\-\s+)") Then $iDashLines += 1
	Next

	Local $aVoiceTags = StringRegExp($sRaw, "(?i)\[(?:fe)?male\s+voice", 3)
	Local $iSwitches = IsArray($aVoiceTags) ? UBound($aVoiceTags) : 0

	; Интенсивный диалог: >50% строк с дефисом или 3+ переключения голосов в одном куске
	If ($iNonEmpty > 0 And ($iDashLines / $iNonEmpty) > 0.50) Or $iSwitches >= 3 Then
		$bIntenseDialogue = True
	EndIf

	; Настроение по тегам эмоций
	If StringRegExp($sRaw, "(?i)\b(fierce|shouting|urgent|fast-paced|panicked)\b") Then
		$sMoodOut = "action"
	ElseIf StringRegExp($sRaw, "(?i)\b(tense|anxious|fearful|shaky|menacing|angry|guarded)\b") Then
		$sMoodOut = "tense"
	EndIf
EndFunc

Func _Music_AssembleChapterWithBg($sFfmpeg, $sWavDir, $sOutMp3, $sConcatText, $aChapWavs, $sProjDir)
	_LoadMusicMixSettingsFromIni()
	Local $aCalm[0], $aTense[0], $aAction[0]
	Local $iPoolCnt = _Music_CollectProjectPool($sProjDir, $aCalm, $aTense, $aAction)
	If $iPoolCnt = 0 Then
		_RunFfmpegConcat($sFfmpeg, $sWavDir, $sOutMp3, $sConcatText)
		Return
	EndIf

	; 1. Склеиваем чистый голос главы во временный WAV
	Local $sListFile  = $sWavDir & "\_concat.txt"
	Local $sVoiceWav  = $sWavDir & "\_chap_voice.wav"
	_WriteUtf8NoBom($sListFile, $sConcatText)
	Local $sCmdV = '"' & $sFfmpeg & '" -y -hide_banner -loglevel error -f concat -safe 0 -i "' & $sListFile & '" -ar 48000 -ac 2 -c:a pcm_s16le "' & $sVoiceWav & '"'
	Local $iRetV = RunWait($sCmdV, $g_sBinDir, @SW_HIDE)
	FileDelete($sListFile)
	If $iRetV <> 0 Or Not FileExists($sVoiceWav) Then
		_Log("[Музыка] Ошибка сборки временного голоса главы - откат на обычный MP3.")
		_RunFfmpegConcat($sFfmpeg, $sWavDir, $sOutMp3, $sConcatText)
		Return
	EndIf

	; 2. Строим расписание музыкальных вставок (40-60% тишины + выключение на интенсивных диалогах)
	Local $fCursorSec = 0.0
	Local $fMusicEndSec = 0.0
	Local $fCooldownUntil = 0.0
	Local $iCalmIdx = 0, $iTenseIdx = 0, $iActIdx = 0
	Local $aEvents[0][3] ; [0]=trackPath, [1]=startSec, [2]=durSec

	For $i = 0 To UBound($aChapWavs) - 1
		Local $sWPath = $sWavDir & "\" & $aChapWavs[$i]
		Local $fChunkDur = _SrtGetWavDurationMsFast($sWPath) / 1000.0
		If $fChunkDur <= 0.1 Then $fChunkDur = 5.0

		Local $bDlg = False, $sMood = "calm", $bBreak = False
		_Music_AnalyzeChunkText($sProjDir, $aChapWavs[$i], $bDlg, $sMood, $bBreak)

		; Если начался интенсивный диалог и музыка ещё играет - мягко обрываем её на старте диалога
		If $g_bMusicDialogueMute And $bDlg And $fMusicEndSec > ($fCursorSec + $g_fMusicFadeSec + 1.0) Then
			Local $iLastEv = UBound($aEvents) - 1
			If $iLastEv >= 0 Then
				Local $fNewDur = ($fCursorSec + $g_fMusicFadeSec) - $aEvents[$iLastEv][1]
				If $fNewDur >= ($g_fMusicFadeSec * 2 + 2.0) Then
					$aEvents[$iLastEv][2] = $fNewDur
					$fMusicEndSec = $aEvents[$iLastEv][1] + $fNewDur
					$fCooldownUntil = $fMusicEndSec + $g_iMusicSilenceMinSec
				EndIf
			EndIf
		EndIf

		; Проверяем, можно ли запустить новый музыкальный блок
		Local $bCanStart = ($fCursorSec >= $fMusicEndSec And $fCursorSec >= $fCooldownUntil)
		If $g_bMusicDialogueMute And $bDlg Then $bCanStart = False

		If $bCanStart And ($i = 0 Or $bBreak Or $sMood <> "calm" Or ($fCursorSec - $fCooldownUntil) > 30.0) Then
			Local $sPick = ""
			If $sMood = "action" And UBound($aAction) > 0 Then
				$sPick = $aAction[Mod($iActIdx, UBound($aAction))]
				$iActIdx += 1
			ElseIf $sMood = "tense" And UBound($aTense) > 0 Then
				$sPick = $aTense[Mod($iTenseIdx, UBound($aTense))]
				$iTenseIdx += 1
			ElseIf UBound($aCalm) > 0 Then
				$sPick = $aCalm[Mod($iCalmIdx, UBound($aCalm))]
				$iCalmIdx += 1
			ElseIf UBound($aTense) > 0 Then
				$sPick = $aTense[0]
			ElseIf UBound($aAction) > 0 Then
				$sPick = $aAction[0]
			EndIf

			If $sPick <> "" Then
				Local $fTrkDur = _SrtGetWavDurationMsFast($sPick) / 1000.0
				If $fTrkDur < 10.0 Then $fTrkDur = 60.0
				Local $iEv = UBound($aEvents)
				ReDim $aEvents[$iEv + 1][3]
				$aEvents[$iEv][0] = $sPick
				$aEvents[$iEv][1] = $fCursorSec
				$aEvents[$iEv][2] = $fTrkDur
				$fMusicEndSec = $fCursorSec + $fTrkDur
				$fCooldownUntil = $fMusicEndSec + $g_iMusicSilenceMinSec
			EndIf
		EndIf

		$fCursorSec += $fChunkDur
	Next

	Local $iEvCnt = UBound($aEvents)
	If $iEvCnt = 0 Then
		Local $sCmdOnlyV = '"' & $sFfmpeg & '" -y -hide_banner -loglevel error -i "' & $sVoiceWav & '" -c:a libmp3lame -q:a 2 "' & $sOutMp3 & '"'
		RunWait($sCmdOnlyV, $g_sBinDir, @SW_HIDE)
		FileDelete($sVoiceWav)
		Return
	EndIf

	; Ограничиваем последний трек концом главы
	Local $iLast = $iEvCnt - 1
	If ($aEvents[$iLast][1] + $aEvents[$iLast][2]) > $fCursorSec Then
		$aEvents[$iLast][2] = $fCursorSec - $aEvents[$iLast][1]
		If $aEvents[$iLast][2] < 4.0 Then
			$iEvCnt -= 1
		EndIf
	EndIf

	If $iEvCnt <= 0 Then
		Local $sCmdOnlyV2 = '"' & $sFfmpeg & '" -y -hide_banner -loglevel error -i "' & $sVoiceWav & '" -c:a libmp3lame -q:a 2 "' & $sOutMp3 & '"'
		RunWait($sCmdOnlyV2, $g_sBinDir, @SW_HIDE)
		FileDelete($sVoiceWav)
		Return
	EndIf

	; 3. Собираем filter_complex для ffmpeg: входы + фейды + громкость + дакинг под голос -> MP3
	Local $sInputs = '-i "' & $sVoiceWav & '"'
	Local $sFc = '[0:a]asplit=2[v_sc][v_mix];'
	Local $sBgMixIns = ""
	Local $fFade = $g_fMusicFadeSec

	For $e = 0 To $iEvCnt - 1
		$sInputs &= ' -i "' & $aEvents[$e][0] & '"'
		Local $iInIdx = $e + 1
		Local $fDur = $aEvents[$e][2]
		Local $fF = ($fFade * 2.2 < $fDur) ? $fFade : ($fDur / 3.0)
		Local $fOutSt = $fDur - $fF
		If $fOutSt < 0 Then $fOutSt = 0
		Local $iDelayMs = Int(Round($aEvents[$e][1] * 1000.0))

		$sFc &= '[' & $iInIdx & ':a]aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,' & _
				'atrim=0:' & StringReplace(StringFormat("%.2f", $fDur), ",", ".") & ',asetpts=PTS-STARTPTS,' & _
				'afade=t=in:st=0:d=' & StringReplace(StringFormat("%.2f", $fF), ",", ".") & ',' & _
				'afade=t=out:st=' & StringReplace(StringFormat("%.2f", $fOutSt), ",", ".") & ':d=' & StringReplace(StringFormat("%.2f", $fF), ",", ".") & ',' & _
				'adelay=' & $iDelayMs & ':all=1[m' & $e & '];'
		$sBgMixIns &= '[m' & $e & ']'
	Next

	If $iEvCnt = 1 Then
		$sFc &= '[m0]volume=' & StringReplace(StringFormat("%.1f", $g_fMusicVolDb), ",", ".") & 'dB[bg_raw];'
	Else
		$sFc &= $sBgMixIns & 'amix=inputs=' & $iEvCnt & ':duration=longest:normalize=0,volume=' & StringReplace(StringFormat("%.1f", $g_fMusicVolDb), ",", ".") & 'dB[bg_raw];'
	EndIf

	; Лёгкий дакинг музыки под голосом + финальный микс с лимитером
	$sFc &= '[bg_raw][v_sc]sidechaincompress=threshold=0.02:ratio=3:attack=40:release=600:makeup=1:mix=0.55[bg_duck];' & _
			'[v_mix][bg_duck]amix=inputs=2:duration=first:dropout_transition=0:normalize=0,alimiter=limit=0.95:attack=5:release=50[out]'

	Local $sCmdMix = '"' & $sFfmpeg & '" -y -hide_banner -loglevel error ' & $sInputs & ' -filter_complex "' & $sFc & '" -map "[out]" -c:a libmp3lame -q:a 2 "' & $sOutMp3 & '"'
	_Log("[Музыка] Сведение MP3 с фоном (" & $iEvCnt & " вставок, громкость " & $g_fMusicVolDb & " дБ): " & StringRegExpReplace($sOutMp3, "^.*\\", ""))
	Local $iRetM = RunWait($sCmdMix, $g_sBinDir, @SW_HIDE)
	FileDelete($sVoiceWav)

	If $iRetM = 0 And FileExists($sOutMp3) Then
		_Log("Готов MP3 (с фоновой музыкой): " & $sOutMp3)
	Else
		_Log("[Музыка] ВНИМАНИЕ: ошибка сведения с фоном (код " & $iRetM & ") - собираем обычный MP3.")
		_RunFfmpegConcat($sFfmpeg, $sWavDir, $sOutMp3, $sConcatText)
	EndIf
EndFunc
