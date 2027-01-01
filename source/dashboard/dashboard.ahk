; Built by Saiful Pantho
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Include ..\version.ahk
#Include ..\ini.ahk
#Include ..\tally.ahk
#Include ..\clipboard.ahk
#Include ..\ai.ahk
#Include ..\net.ahk
#Include ..\flac.ahk
#Include ..\setup.ahk
#Include ..\language.ahk
#Include ..\tidy.ahk
#Include ..\keys.ahk
#Include services.ahk
#Include stats.ahk
#Include book.ahk
#Include ..\presets.ahk
#Include engineer.ahk
#Include ..\lib\WebView2\WebView2.ahk
#Include ..\voice.ahk
#Include ..\voice_openai.ahk
#Include setup.ahk

; Helper mode: shrink one recording to FLAC for the main app, then leave.
if (A_Args.Length >= 3 && A_Args[1] == "--flac")
    ExitApp(WavToFlac(A_Args[2], A_Args[3]) ? 0 : 1)

; Keep the controller, the page object and the event tokens in globals so they are not freed.
global controller := ''
global core := ''
global navToken := ''
global newWinToken := ''
global msgToken := ''

; Settings table: key -> [allowed values, value the app uses when the line is missing].
global settingTable := Map(
    "Dictation", [["cloud", "windows"], "cloud"],
    "Trigger", [["hold", "toggle"], "hold"],
    "TalkKey", [["rctrl", "ralt", "f8", "f9", "pause", "scrolllock", "capslock", "appskey"], "rctrl"],
    "CheckUpdates", [["0", "1"], "1"],
    "Sounds", [["0", "1"], "0"],
    "Bubbles", [["all", "problems", "off"], "problems"],
    "ShowButton", [["0", "1"], "1"],
    "ButtonSize", [["small", "medium", "large"], "medium"],
    "StartWithWindows", [["0", "1"], "0"],
    "SaveHistory", [["0", "1"], "0"],
    "PolishHotkey", [["0", "1"], "0"],
    "KeepDays", [["7", "30", "0"], "0"])

; Reset cards: card name and the keys that belong to it.
global resetTable := Map(
    "listen", ["Dictation"],
    "dictation", ["TalkKey", "Trigger", "Sounds"],
    "button", ["Bubbles", "ShowButton", "ButtonSize"],
    "history", ["SaveHistory", "KeepDays"])

; What Reset puts back where it differs from the value used for a missing line: the same as a new install.
global resetDefaults := Map("ButtonSize", "small", "SaveHistory", "1", "KeepDays", "7")

; Paths used by the program: its own folder, and the folder that holds the user's files.
global programDir := A_ScriptDir '\..', webFolder := A_ScriptDir '\web'
global appDir := UserDir(programDir), configPath := appDir '\config.ini'
global dataDir := EnvGet('LOCALAPPDATA') '\Hollrback\webview2'

; Only one dashboard at a time, even when it is asked for twice at once.
DllCall('CreateMutexW', 'Ptr', 0, 'Int', 0, 'Str', 'Local\HollrbackDashboard')
if (A_LastError = 183) {
    if (hExisting := WinWait('Hollrback Dashboard ahk_class AutoHotkeyGUI', , 10)) {
        try WinActivate(hExisting)
        ; "Add key" was pressed while the dashboard was open: ask it to show the key page.
        if (A_Args.Length >= 1 && A_Args[1] == '--keys')
            try PostMessage(AppMessage(), 2, 0, , hExisting)
    }
    ExitApp()
}
SeedUserData(programDir)
; Stop any microphone recording and delete the test recording when the window closes.
OnExit(WalkCleanup)

; The dashboard window.
try TraySetIcon(programDir '\hollrback.ico')
global dashGui := Gui('+Resize +MinSize720x520', 'Hollrback Dashboard')
dashGui.OnEvent('Close', (*) => ExitApp())
dashGui.OnEvent('Size', GuiSize)
dashGui.Show('w1100 h760 Center')

; Build the page and the controller.
try {
    global controller := WebView2.CreateControllerAsync(dashGui.Hwnd, 0, dataDir).await()
    global core := controller.CoreWebView2
} catch {
    if (MsgBox('The free Microsoft Edge WebView2 runtime is needed for the Hollrback dashboard.`n`nOpen its download page now?', 'Hollrback', 'YesNo Icon!') = 'Yes')
        try Run('https://developer.microsoft.com/microsoft-edge/webview2/#download')
    ExitApp()
}

; A second start can ask this window to show the key page.
OnMessage(AppMessage(), OnDashboardMessage)

; Page settings that keep the control quiet and simple.
core.Settings.AreDevToolsEnabled := false
core.Settings.AreDefaultContextMenusEnabled := false
core.Settings.IsStatusBarEnabled := false
core.Settings.IsZoomControlEnabled := false
; No browser shortcuts, form filling or password offers; older runtimes lack these switches.
try core.Settings.AreBrowserAcceleratorKeysEnabled := false
try core.Settings.IsGeneralAutofillEnabled := false
try core.Settings.IsPasswordAutosaveEnabled := false

; Block every address outside of the page folder.
global navToken := core.add_NavigationStarting(NavigationStarting)
; Block every frame inside the page that would load an address outside of the page folder.
global frameNavToken := core.add_FrameNavigationStarting(FrameNavigationStarting)
; Refuse every request to open a new window.
global newWinToken := core.add_NewWindowRequested(NewWindowRequested)
; Read the messages sent by the page.
global msgToken := core.add_WebMessageReceived(WebMessageReceived)

; Serve the web folder from a fixed address and open the page.
core.SetVirtualHostNameToFolderMapping('hollrback.example', webFolder, 2)
; The walkthrough opens its own page; the normal window opens the settings page.
startPage := (A_Args.Length >= 1 && A_Args[1] == '--setup') ? 'setup.html' : 'index.html'
core.Navigate('https://hollrback.example/' startPage)

; Show the key page when a second start asked for it.
OnDashboardMessage(what, *) {
    if (what = 2)
        try core.PostWebMessageAsJson('{"type":"open","tab":"aikeys"}')
}

; Only the page folder may load.
NavigationStarting(sender, args) {
    if (InStr(args.Uri, 'https://hollrback.example/') != 1)
        args.Cancel := true
}

; Refuse a frame inside the page that tries to load an address outside of the page folder.
FrameNavigationStarting(sender, args) {
    if (InStr(args.Uri, 'https://hollrback.example/') != 1)
        args.Cancel := true
}

; New windows are never allowed.
NewWindowRequested(sender, args) {
    args.Handled := true
}

; Handle one message from the page.
WebMessageReceived(sender, args) {
    ; Ignore senders from anywhere else.
    if (InStr(args.Source, 'https://hollrback.example/') != 1)
        return
    text := args.TryGetWebMessageAsString()
    ; Messages of the AI and keys page go to services.ahk.
    if SubStr(text, 1, 3) = 'ai|' {
        AiMessage(text)
        return
    }
    ; The Home numbers are worked out in stats.ahk.
    if SubStr(text, 1, 5) = 'home|' {
        StatsMessage(text)
        return
    }
    ; History and Word book messages go to book.ahk.
    if (SubStr(text, 1, 5) = 'hist|' || SubStr(text, 1, 6) = 'words|') {
        BookMessage(text)
        return
    }
    ; Prompt Engineer messages go to engineer.ahk.
    if SubStr(text, 1, 3) = 'pe|' {
        EngineerMessage(text)
        return
    }
    ; Messages of the first-run walkthrough go to setup.ahk.
    if SubStr(text, 1, 5) = 'walk|' {
        WalkMessage(text)
        return
    }
    if SubStr(text, 1, 6) = 'theme|' {
        SetTitleBar(SubStr(text, 7) = 'dark')
        ; Remember the look, so the tray menu and welcome window match it.
        SaveTheme(SubStr(text, 7) = 'dark' ? 'dark' : 'light')
        return
    }
    if text = 'ready' {
        SendState()
        ; The welcome screen asks for the key page.
        if (A_Args.Length >= 1 && A_Args[1] = '--keys')
            core.PostWebMessageAsJson('{"type":"open","tab":"aikeys"}')
        return
    }
    if (text = 'remove|0' || text = 'remove|1') {
        ; Out of the page's own call first, so the question box does not freeze it.
        SetTimer(AskRemove.Bind(text = 'remove|1'), -10)
        return
    }
    if SubStr(text, 1, 4) = 'set|' {
        HandleSet(SubStr(text, 5))
        return
    }
    if SubStr(text, 1, 6) = 'reset|' {
        HandleReset(SubStr(text, 7))
        return
    }
    if SubStr(text, 1, 5) = 'lang|' {
        LanguageMessage(text)
        return
    }
    if text = 'keycap' {
        ; Out of the page's own call first, so waiting for a key does not freeze it.
        SetTimer(CaptureTalkKey, -10)
        return
    }
    if text = 'find' {
        BringButtonBack()
        return
    }
    ; The About card's update buttons; the check runs outside the page's own call.
    if text = 'update' {
        SetTimer(CheckForUpdates, -10)
        return
    }
    if text = 'installupdate' {
        InstallUpdate()
        return
    }
    if text = 'getupdate' {
        try Run('https://github.com/' AppRepo() '/releases/latest')
        return
    }
    ; The About card's button opens the author's website in the browser.
    if text = 'site' {
        try Run('https://github.com/Saifulpantho')
    }
}

; Ask GitHub for the newest release when the button is pressed, and tell the page.
CheckForUpdates() {
    release := LatestRelease()
    if (release.status = 0)
        SendUpdate('Could not reach GitHub. Check your internet and try again.')
    else if (release.status = 404)
        SendUpdate('No released version was found yet.')
    else if (release.version = '')
        SendUpdate('GitHub could not be checked just now. Please try again later.')
    else if (VerCompare(release.version, AppVersionText()) > 0)
        SendUpdate('Version ' release.version ' is available.', true, ReleaseInstallable(release))
    else
        SendUpdate('You have the newest version.')
}

; Show the result of the update check on the About card, with the buttons that fit it.
SendUpdate(text, newer := false, install := false) {
    core.PostWebMessageAsJson('{"type":"update","text":"' AiJsonEscape(text) '","newer":' (newer ? 'true' : 'false') ',"install":' (install ? 'true' : 'false') '}')
}

; Ask the running app to install the newer version; it shows its own progress window.
InstallUpdate() {
    if (!AppRunning()) {
        SendUpdate('Hollrback is not running. Start it, then press Update now.', true, true)
        return
    }
    NotifyApp(4)
    SendUpdate('Updating. Watch the small window in the corner of your screen.')
}

; True when the main app is open, known by the lock it holds while it runs.
AppRunning() {
    handle := DllCall('OpenMutexW', 'UInt', 0x100000, 'Int', 0, 'Str', 'Local\HollrbackApp', 'Ptr')
    if handle
        DllCall('CloseHandle', 'Ptr', handle)
    return handle != 0
}

; Write the chosen look to the settings, only when it has changed.
SaveTheme(mode) {
    settings := ReadIni(configPath)
    if !(settings.Has('general') && GetIniValue(settings['general'], 'theme', '') = mode)
        try SetIniValue(configPath, 'General', 'Theme', mode)
}
; Colour the title bar like the page, so it stays on theme when the window is not active.
SetTitleBar(dark) {
    ; Windows 11 numbers: 20 dark buttons, 35 bar colour, 36 text colour. Colours are blue-green-red.
    for pair in [[20, dark ? 1 : 0], [35, dark ? 0x1A1B0F : 0xECF8FF], [36, dark ? 0xDCECF4 : 0x2E3014]]
        try DllCall('dwmapi\DwmSetWindowAttribute', 'ptr', dashGui.Hwnd, 'int', pair[1], 'int*', pair[2], 'int', 4)
}

; Save one setting from the page.
HandleSet(body) {
    ; Split the body into key and value.
    parts := StrSplit(body, '|')
    if parts.Length != 2 {
        SendToast('Could not save')
        return
    }
    key := parts[1], value := StrLower(parts[2])
    ; Only keys and values from the fixed table are accepted.
    if !settingTable.Has(key) || !SettingAllowed(key, value) {
        SendToast('Could not save')
        return
    }
    ; Pause sends its release at once, so it works with Tap once only.
    if (key = 'Trigger' && value = 'hold' && GetIniValue(ReadGeneral(), 'talkkey', '') = 'pause') {
        SendToast('Pause works with Tap once only')
        SendState()
        return
    }
    try {
        SetIniValue(configPath, 'General', key, value)
        if (key = 'TalkKey' && value = 'pause') {
            SetIniValue(configPath, 'General', 'Trigger', 'toggle')
            SendToast('Saved. Pause works with Tap once')
            SendState()
            return
        }
        SendToast('Saved')
        ; The page shows the talk key's name, which only the program knows.
        if (key = 'TalkKey')
            SendState()
    } catch {
        SendToast('Could not save')
        SendState()
    }
}

; The [General] lines of the settings, or an empty map.
ReadGeneral() {
    ini := ReadIni(configPath)
    return ini.Has('general') ? ini['general'] : Map()
}

; The language choice as the page reads it.
LanguageJson(section) {
    choice := LanguageChoice(section)
    others := ''
    for name in choice.others
        others .= (others = '' ? '' : ',') '"' AiJsonEscape(name) '"'
    return '{"main":"' AiJsonEscape(choice.main) '","others":[' others '],"writing":"' choice.writing '"}'
}

; Change the main language, add or remove another, or choose how mixed speech is written.
LanguageMessage(text) {
    parts := StrSplit(text, '|')
    if (parts.Length < 2)
        return
    verb := parts[2], value := parts.Length >= 3 ? Trim(parts[3]) : ''
    ini := ReadIni(configPath)
    choice := LanguageChoice(ini.Has('general') ? ini['general'] : Map())
    main := choice.main, others := choice.others, writing := choice.writing
    if ((verb = 'main' || verb = 'add') && !LanguageNameOk(value)) {
        SendToast('Use letters for the language name, up to 40')
        return
    }
    if (verb = 'main' && value != main) {
        ; The old main language stays as another one, except when one kind of English replaces another.
        keep := []
        for name in others
            if (name != value && !(LanguageIsEnglish(value) && LanguageIsEnglish(name)))
                keep.Push(name)
        if !(LanguageIsEnglish(value) && LanguageIsEnglish(main))
            keep.Push(main)
        main := value, others := keep
    } else if (verb = 'add') {
        for name in others
            if (name = value)
                return
        if (value = main || others.Length >= 6) {
            SendToast(value = main ? 'That is already your main language' : 'Six other languages is the most')
            return
        }
        others.Push(value)
    } else if (verb = 'del') {
        for i, name in others
            if (name = value) {
                others.RemoveAt(i)
                break
            }
    } else if (verb = 'writing' && ListHas(['own', 'latin', 'translate'], value)) {
        writing := value
    } else if (verb = 'reset') {
        main := 'English (American)', others := [], writing := 'own'
    } else if (verb != 'main') {
        return
    }
    list := ''
    for name in others
        list .= (list = '' ? '' : ',') name
    try {
        SetIniValue(configPath, 'General', 'Language', main)
        SetIniValue(configPath, 'General', 'OtherLanguages', list)
        SetIniValue(configPath, 'General', 'Writing', writing)
        SendToast('Saved')
    } catch {
        SendToast('Could not save')
    }
    SendState()
}

; True when the value may be saved for the setting; the talk key also takes a key of the user's own.
SettingAllowed(key, value) {
    return ListHas(settingTable[key][1], value) || (key = 'TalkKey' && TalkKeyName(value) != '')
}

; Wait for one key press and make it the talk key; Esc or eight seconds of nothing leaves it as it was.
CaptureTalkKey() {
    static busy := false
    if (busy)
        return
    busy := true
    hook := InputHook('T8')
    ; Every key ends the wait and is kept from the page.
    hook.KeyOpt('{All}', 'ES')
    hook.Start()
    hook.Wait()
    busy := false
    name := hook.EndReason = 'EndKey' ? StrLower(hook.EndKey) : ''
    name := name = 'rcontrol' ? 'rctrl' : name
    if (name = '' || name = 'escape') {
        SendState()
        return
    }
    if (TalkKeyName(name) = '') {
        SendToast('That key is for typing. Try an F key, Insert, Pause or Right Alt')
        core.PostWebMessageAsJson('{"type":"keycap"}')
        return
    }
    HandleSet('TalkKey|' name)
}

; Put one card back to its defaults.
HandleReset(card) {
    ; Unknown cards do nothing.
    if !resetTable.Has(card)
        return
    ; Write every key of the card with the value a new install has.
    for key in resetTable[card] {
        try
            SetIniValue(configPath, 'General', key, resetDefaults.Has(key) ? resetDefaults[key] : settingTable[key][2])
    }
    SendState()
    SendToast('Back to the default')
}

; Ask once more, then undo the set-up and close.
AskRemove(deleteData) {
    ; From source the program folder is the project itself, so nothing is removed.
    if (!A_IsCompiled) {
        SendToast('Only the built app can be removed')
        return
    }
    question := 'Remove Hollrback from this computer?`n`nIts startup entry, icons and safe copy go. Only the files Hollrback put there are deleted.'
    question .= deleteData ? '`n`nYour settings, words, history and saved AI keys will be DELETED for good.' : '`n`nYour settings, words, history and saved AI keys are kept.'
    if (MsgBox(question, 'Remove Hollrback', 'YesNo Icon! Default2 Owner' dashGui.Hwnd) != 'Yes')
        return
    message := 'Hollrback was removed. You can also delete the folder you unzipped.'
    if (!RemoveHollrback(deleteData))
        message .= '`n`nSome saved AI keys could not be deleted. Open Windows Credential Manager and remove the entries that start with Hollrback/.'
    MsgBox(message, 'Hollrback', 'Iconi')
    ExitApp()
}

; Ask the main app to show the floating button again.
BringButtonBack() {
    NotifyApp(1)
    SendToast('Your badge is flashing')
}


; Send every setting to the page.
SendState() {
    ; Read the settings file again so the page always shows the saved values.
    settings := ReadIni(configPath)
    section := settings.Has('general') ? settings['general'] : Map()
    json := '{"type":"state","settings":{'
    for key, allowed in settingTable {
        value := section.Has(StrLower(key)) ? StrLower(section[StrLower(key)]) : ''
        if !SettingAllowed(key, value)
            value := allowed[2]
        json .= '"' key '":"' value '",'
    }
    if SubStr(json, -1) = ','
        json := SubStr(json, 1, -1)
    talk := section.Has('talkkey') ? TalkKeyName(section['talkkey']) : ''
    core.PostWebMessageAsJson(json '},"language":' LanguageJson(section) ',"talkKeyName":"' AiJsonEscape(talk = '' ? 'Right Ctrl' : talk) '","version":"' AppVersionText() '"}')
}

; Send one short message to the page.
SendToast(text) {
    core.PostWebMessageAsJson('{"type":"toast","text":"' AiJsonEscape(text) '"}')
}

; True when value is one of the items of the list.
ListHas(list, value) {
    for item in list {
        if item = value
            return true
    }
    return false
}

; Resize the page to fill the window.
GuiSize(thisGui, minMax, width, height) {
    ; Nothing is done while the window is minimised.
    if (minMax != -1 && controller)
        controller.Fill()
}