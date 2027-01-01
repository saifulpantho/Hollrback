; Built by Saiful Pantho

; Set up the tray icon, its tooltip and the Hollrback tray menu.
TraySetup() {
    ; Point the tray icon, tooltip and tray menu at the Hollrback app.
    iconPath := A_ScriptDir "\hollrback.ico"
    ; Load the icon only when the file exists, and freeze it so Windows keeps it in memory.
    if FileExist(iconPath)
        TraySetIcon(iconPath, 1, true)
    ; Show the same hint on the tray icon tooltip.
    TrayTip_Update()
    ; Remove the default tray menu items before building the Hollrback menu.
    A_TrayMenu.Delete()
    ; Give the menu builder the state reader and the command runner.
    TrayMenuInit(TrayState, TrayAction)
    ; Listen for tray icon mouse messages so right click and double click work.
    OnMessage(0x404, TrayIconMessage)
}

; The tooltip names the key that is set for talking.
TrayTip_Update() {
    A_IconTip := "Hollrback - " TalkHint(LoadAppConfig())
}

; How to start talking, in the words that match the Hold or Tap once setting.
TalkHint(config) {
    return (config.trigger = "toggle" ? "tap " : "hold ") TalkKeyName(config.talkKey) " to talk"
}

; React to left click, right click and double click on the tray icon.
TrayIconMessage(wParam, lParam, *) {
    static doubleAt := -10000
    ; Handle tray icon mouse messages sent by Windows.
    if (lParam = 0x202) {
        ; Left button released: show where the button is, unless this is the end of a double click.
        if (A_TickCount - doubleAt > DllCall("GetDoubleClickTime", "UInt"))
            SetTimer(ButtonFlash, -DllCall("GetDoubleClickTime", "UInt"))
        return 1
    }
    if (lParam = 0x205) {
        ; Right button released: open the tray menu just after the click ends.
        SetTimer(TrayMenuShow, -10)
        return 1
    }
    if (lParam = 0x204) {
        ; Right button pressed: swallow it so the menu does not open twice.
        return 1
    }
    if (lParam = 0x203) {
        ; Double click on the tray icon: open the dashboard window.
        doubleAt := A_TickCount
        SetTimer(ButtonFlash, 0)
        SetTimer(OpenDashboard, -10)
        return 1
    }
    ; Any other tray message is passed on to the rest of the app.
    return 0
}

; Gather what the tray menu needs to show.
TrayState() {
    ; Describe the current app state for the tray menu.
    global sessionPhase
    config := LoadAppConfig()
    ; Turn the internal session phase into the wording shown in the menu.
    status := "Ready"
    if (sessionPhase = "recording" || sessionPhase = "winmode")
        status := "Listening"
    else if (sessionPhase = "processing")
        status := "Writing"
    ; Hand the whole state object to the menu builder in one step.
    return {talkKey: TalkKeyName(config.talkKey), status: status, dictation: config.dictation, providers: TrayProviders(config), provider: config.provider, privateMode: !config.saveHistory, startWithWindows: config.startWithWindows, style: config.style, styles: TrayStyles(config), hint: TalkHint(config), update: UpdateWaiting()}
}

; Run the command picked in the tray menu.
TrayAction(action, value := "") {
    ; Run the tray menu command that matches the chosen action.
    switch action {
        case "toggle":
            ; Start or stop dictation for the current session.
            SessionToggle()
        case "copy":
            ; Copy the last written text to the clipboard.
            CopyLast()
        case "retry":
            ; Run the last session again.
            SessionRetry()
        case "dictation":
            ; Save the chosen dictation engine into the config file.
            try
                SetIniValue(ScriptPath("config.ini"), "General", "Dictation", value)
            catch as err
                LogErrorLine(err.Message)
        case "provider":
            ; Switch the active transcription provider.
            SwitchProvider(value)
            try TallyFlag(UserDir(A_ScriptDir), "switch", 1, true)
        case "style":
            ; Use one of the starred styles from now on.
            try
                SetIniValue(ScriptPath("config.ini"), "General", "Style", value), TallyFlag(UserDir(A_ScriptDir), "switch", 1, true)
            catch as err
                LogErrorLine(err.Message)
        case "update":
            SetTimer(UpdateOffer, -10)
        case "private":
            ; Flip history saving on and off in the config file.
            try
                SetIniValue(ScriptPath("config.ini"), "General", "SaveHistory", LoadAppConfig().saveHistory ? "0" : "1")
            catch as err
                LogErrorLine(err.Message)
        case "dashboard":
            ; Open the main dashboard window.
            OpenDashboard()
        case "startup":
            ; Turn run-at-startup on or off.
            ToggleStartWithWindows()
        case "exit":
            ; Close the whole app.
            ExitApp()
    }
}

; The styles offered in the menu: the starred ones, and always the one in use.
TrayStyles(config) {
    favorites := config.sections.Has("favorites") ? config.sections["favorites"] : Map()
    list := []
    for item in PresetList(UserDir(A_ScriptDir))
        if (item.id = config.style || (list.Length < 10 && GetIniValue(favorites, item.id, "") = "1"))
            list.Push({id: item.id, name: item.name})
    return list
}

; List the clean-up services offered under Tidy with.
TrayProviders(config) {
    sections := config.sections
    list := Array()
    ; Check the four built in providers in the order they must appear.
    fixed := [["local", "Local model"], ["laptop", "LM Studio"], ["cloud", "Cloud"], ["google", "Gemini"]]
    for entry in fixed {
        id := entry[1]
        ; Keep the provider only when its section exists and its url is not empty.
        if (sections.Has(id) && ServiceSetUp(UserDir(A_ScriptDir), id, sections[id]))
            list.Push({id: id, name: GetIniValue(sections[id], "name", entry[2])})
    }
    ; Add every extra service section named svc_... after the built in ones.
    for name, sectionMap in sections {
        ; Skip sections without a url, and label them by their name key or by the section name.
        if (SubStr(name, 1, 4) = "svc_" && GetIniValue(sectionMap, "url", "") != "") {
            label := GetIniValue(sectionMap, "name", "")
            if (label = "")
                label := name
            list.Push({id: name, name: label})
        }
    }
    return list
}
