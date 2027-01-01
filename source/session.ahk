; Built by Saiful Pantho
; Bring in the check that looks for a text box before pasting.
#Include textbox.ahk

; Initialize the recorder state machine, hotkeys, menu, and floating button.
SessionInit() {
    global sessionInitialized, sessionConfig, sessionPhase, sessionTargetHwnd, sessionTargetTitle
    global sessionEscActive, sessionHoldActive, sessionHoldDownTick, sessionRCtrlHeld, sessionTapArmed, sessionTapDownTick
    global sessionLastNormalHwnd, sessionTargetBox, sessionPending, sessionTalkKey, sessionBusyPress

    ; Avoid registering hotkeys and menus twice.
    if (sessionInitialized)
        return
    ; Set safe default state before loading the real configuration.
    sessionPhase := "idle"
    sessionTargetHwnd := 0
    sessionTargetTitle := ""
    sessionEscActive := false
    sessionHoldActive := false
    sessionHoldDownTick := 0
    sessionRCtrlHeld := false
    sessionTapArmed := false
    sessionTapDownTick := 0
    sessionConfig := {dictation: "cloud", trigger: "hold", sounds: false}
    ; The text box the words are meant for, and a clipboard waiting to be put back.
    sessionTargetBox := ""
    sessionPending := ""
    ; The key being listened to, and a press that came while the last words were still being written.
    sessionTalkKey := ""
    sessionBusyPress := false
    ; Remember the last normal window the user worked in, for tray or button starts.
    sessionLastNormalHwnd := 0
    session_TrackForeground()
    ; Remove recordings left behind by an earlier run, and again when the app closes.
    session_DeleteLeftoverRecording()
    OnExit(session_OnExit)
    ; Load the current settings and listen to the chosen talk key.
    session_ReloadConfig()
    session_BindTalkKey()
    ; Register Escape disabled because it is enabled only while recording; it works with Ctrl held too.
    Hotkey("*Esc", session_EscPressed, "Off")
    ; The floating button shows the same menu as the tray icon.
    ButtonInit(SessionToggle)
    sessionInitialized := true
}

; Listen to the talk key named in the settings, and let go of the earlier one.
session_BindTalkKey() {
    global sessionConfig, sessionTalkKey, sessionRCtrlHeld
    key := IsObject(sessionConfig) && sessionConfig.HasOwnProp("talkKey") ? sessionConfig.talkKey : "RCtrl"
    if (key = sessionTalkKey)
        return
    if (sessionTalkKey != "")
        session_SwitchTalkKey(sessionTalkKey, "Off")
    session_SwitchTalkKey(key, "On")
    sessionTalkKey := key
    sessionRCtrlHeld := false
}

; Turn one talk key on or off for both ways of listening.
session_SwitchTalkKey(key, state) {
    ; Right Ctrl is let through to other programs; any other talk key is kept for Hollrback.
    prefix := key = "RCtrl" ? "~" : "*"
    HotIf(session_CloudCheck)
    Hotkey(prefix key, session_RCtrlDown, state)
    Hotkey(prefix key " up", session_RCtrlUp, state)
    ; Windows mode keeps the key from Windows, or its key repeat stops voice typing.
    HotIf(session_WindowsCheck)
    Hotkey("*" key, session_WinKey, state)
    HotIf()
}

; True while the cloud way of dictating is chosen; used by the talk key.
session_CloudCheck(*) {
    return session_IsCloudMode()
}

; True while Windows voice typing is chosen; used by the talk key.
session_WindowsCheck(*) {
    return !session_IsCloudMode()
}

; Say that the last words are still being written, so a new recording has to wait.
session_SayBusy() {
    BubbleShow("note", true, "Still writing. Try again in a moment")
}

; Delete recordings left behind by an earlier run.
session_DeleteLeftoverRecording() {
    try FileDelete(ScriptPath("data\recording.wav"))
    try FileDelete(ScriptPath("data\*.flac"))
    try FileDelete(EnvGet("LOCALAPPDATA") "\Hollrback\data\*.flac")
    session_DeleteFailedAudio()
}

; Leave no recording on disk when the app closes.
session_OnExit(*) {
    session_DeleteLeftoverRecording()
}

; Put everything back to rest after an unexpected error.
session_Reset() {
    global sessionPhase, sessionHoldActive
    SetTimer(session_SafetyTimeout, 0)
    SetTimer(session_SafetyWarning, 0)
    if (sessionPhase = "recording") {
        try VoiceCancel()
    } else if (sessionPhase = "winmode") {
        try WinModeCancel()
    }
    session_EscOff()
    sessionPhase := "idle"
    sessionHoldActive := false
}

; Handle a click on the floating button by starting or finishing dictation.
SessionToggle() {
    global sessionInitialized, sessionPhase

    ; Ignore clicks before initialization completes.
    if (!sessionInitialized)
        return
    ; Refresh dictation mode and sound settings before deciding.
    session_ReloadConfig()
    ; In Windows mode, start or stop voice typing into the capture box.
    if (!session_IsCloudMode()) {
        session_WinToggle()
        return
    }
    ; Ignore starts while a previous recording is still processing.
    if (sessionPhase = "processing")
        return
    ; Start a new recording from idle.
    if (sessionPhase = "idle") {
        session_StartRecording("button")
        return
    }
    ; Finish the active recording when one is running.
    if (sessionPhase = "recording")
        session_FinishRecording()
}

; Cancel the active recording from the context menu.
SessionCancel() {
    global sessionPhase

    ; Only a live recording can be cancelled.
    if (sessionPhase = "recording")
        session_CancelRecording()
    else if (sessionPhase = "winmode") {
        WinModeCancel()
        sessionPhase := "idle"
        ButtonSetState("ready")
    }
}

; Windows mode Right Ctrl: hold to talk, or press once to start and once to stop.
session_WinKey(*) {
    global sessionInitialized, sessionConfig, sessionTalkKey, sessionPhase

    ; Ignore the key before startup has finished.
    if (!sessionInitialized)
        return
    if (sessionPhase = "processing") {
        session_SayBusy()
        KeyWait(sessionTalkKey)
        return
    }
    if (sessionConfig.trigger = "hold") {
        session_WinStart()
        KeyWait(sessionTalkKey)
        WinModeStop()
    } else {
        session_WinToggle()
        ; Waiting for the release stops key repeat from toggling again.
        KeyWait(sessionTalkKey)
    }
}

; Start voice typing from idle, or stop it when it is already running.
session_WinToggle() {
    global sessionPhase

    ; A running capture box means this press is the stop, unless it is already finishing.
    if (sessionPhase = "winmode" && WinModeActive() && !WinModeFinishing()) {
        WinModeStop()
        return
    }
    session_WinStart()
}

; Remember the target window, then open the capture box with voice typing.
session_WinStart() {
    global sessionPhase, sessionTargetHwnd, sessionTargetTitle, sessionLastNormalHwnd, gCancelRequest, sessionTargetBox

    ; A box closed by the user leaves the phase behind, so clear it.
    if (sessionPhase = "winmode" && !WinModeActive())
        sessionPhase := "idle"
    if (sessionPhase != "idle") {
        if (WinModeFinishing())
            session_SayBusy()
        return
    }
    gCancelRequest := false
    ; Use the active window, unless it is the taskbar or this program.
    sessionTargetHwnd := WinExist("A")
    if (session_IsIgnoredWindow(sessionTargetHwnd))
        sessionTargetHwnd := session_IsUsableWindow(sessionLastNormalHwnd) ? sessionLastNormalHwnd : 0
    sessionTargetTitle := ""
    try sessionTargetTitle := WinGetTitle("ahk_id " . sessionTargetHwnd)
    ; Connect to the tidying service while the user talks.
    SetTimer(WarmServices, -10)
    sessionTargetBox := TextBoxId()
    BubbleHide()
    if (WinModeStart(session_WinDone)) {
        sessionPhase := "winmode"
        ButtonSetState("listening")
    } else {
        ButtonSetState("error")
        BubbleShow("note", true, "Could not start voice typing. Try again")
    }
}

; Tidy and paste the words that Windows voice typing wrote.
session_WinDone(words) {
    global sessionPhase, sessionTargetHwnd, sessionTargetTitle

    sessionPhase := "processing"
    ; Tell the user when nothing arrived.
    if (words = "") {
        sessionPhase := "idle"
        ButtonSetState("error")
        BubbleShow("note", true, "No words arrived")
        session_PlayProblemSound()
        return
    }
    session_ReloadConfig()
    session_EscOn()
    ButtonSetState("writing")
    try {
        session_DeliverText(words, sessionTargetHwnd, sessionTargetTitle, "")
    } catch Error as err {
        session_ReportFailure(err.Message)
    } finally {
        session_EscOff()
        sessionPhase := "idle"
    }
}

; Transcribe the kept failed recording again and paste it into the window active now.
SessionRetry() {
    global sessionInitialized, sessionPhase, gCancelRequest

    ; Ignore the request before the recorder has started.
    if (!sessionInitialized)
        return
    failedPath := ScriptPath("data\failed.wav")
    ; Tell the user when there is no kept recording.
    if (!FileExist(failedPath)) {
        ButtonSetState("error")
        BubbleShow("note", true, "No recording to try again")
        return
    }
    ; Do not overlap with a recording that is already running.
    if (sessionPhase != "idle") {
        return
    }
    ; No target window: the text goes to the clipboard, so a menu click never pastes into the wrong place.
    targetHwnd := 0
    targetTitle := ""
    sessionPhase := "processing"
    ; Start this run with no cancel pending and let Esc stop it while it works.
    gCancelRequest := false
    session_EscOn()
    ButtonSetState("writing")
    ; Run the pipeline and always return to idle afterwards.
    try {
        ; Delete the kept audio only after it has been transcribed.
        if (session_ProcessWav(failedPath, targetHwnd, targetTitle))
            session_DeleteFailedAudio()
    } catch Error as err {
        session_ReportFailure(err.Message)
    } finally {
        session_EscOff()
        sessionPhase := "idle"
    }
}

; Read the latest configuration from the application without crashing on errors.
session_ReloadConfig() {
    global sessionConfig

    ; Keep the previous settings if loading fails.
    try {
        loadedConfig := LoadAppConfig()
        ; Use the loaded object only when it is valid.
        if (IsObject(loadedConfig))
            sessionConfig := loadedConfig
    } catch {
        ; Retain the last known configuration on any load error.
    }
}

; Report whether dictation is currently set to cloud mode.
session_IsCloudMode() {
    global sessionConfig

    ; Treat a missing configuration as non-cloud.
    if (!IsObject(sessionConfig))
        return false
    return (sessionConfig.dictation = "cloud")
}

; Play the short success beep only when sounds are enabled.
session_PlayPastedSound() {
    global sessionConfig

    ; Stay silent unless the configuration explicitly enables sounds.
    if (!IsObject(sessionConfig) || !sessionConfig.sounds)
        return
    SoundBeep(1200, 80)
}

; Play the lower problem beep only when sounds are enabled.
session_PlayProblemSound() {
    global sessionConfig

    ; Stay silent unless the configuration explicitly enables sounds.
    if (!IsObject(sessionConfig) || !sessionConfig.sounds)
        return
    SoundBeep(420, 180)
}

; Handle the Right Ctrl key-down hotkey for hold and toggle modes.
session_RCtrlDown(*) {
    global sessionInitialized, sessionRCtrlHeld, sessionPhase, sessionConfig
    global sessionHoldDownTick, sessionTapArmed, sessionTapDownTick, sessionBusyPress

    ; Ignore auto-repeat events while the physical key remains down.
    if (sessionRCtrlHeld)
        return
    sessionRCtrlHeld := true
    ; Ignore hotkeys before initialization has finished.
    if (!sessionInitialized)
        return
    ; Read the latest mode before responding to the key.
    session_ReloadConfig()
    ; Only cloud dictation uses the Right Ctrl hotkey.
    if (!session_IsCloudMode())
        return
    ; A new start waits while the last recording is being processed; the release says so.
    if (sessionPhase = "processing") {
        sessionBusyPress := true
        return
    }
    ; In hold mode, key down begins the recording immediately.
    if (sessionConfig.trigger = "hold") {
        ; Start only when no recording is already active.
        if (sessionPhase = "idle") {
            sessionHoldDownTick := A_TickCount
            session_StartRecording("hold")
        }
        return
    }
    ; In toggle mode, remember this press and decide on release.
    if (sessionPhase = "idle" || sessionPhase = "recording") {
        session_WatchMouse(true)
        sessionTapArmed := true
        sessionTapDownTick := A_TickCount
    }
}

; Handle Right Ctrl release, cancelling shortcuts and finishing real holds.
session_RCtrlUp(*) {
    global sessionInitialized, sessionRCtrlHeld, sessionPhase, sessionHoldActive
    global sessionHoldDownTick, sessionTapArmed, sessionTapDownTick, sessionConfig, sessionTalkKey, sessionBusyPress

    ; Clear the physical key flag so the next press is treated as new.
    sessionRCtrlHeld := false
    ; Ignore releases before initialization has finished.
    if (!sessionInitialized)
        return
    session_WatchMouse(false)
    keyName := GetKeyName(sessionTalkKey)
    ; A clean press while writing gets an answer; a shortcut with Right Ctrl stays silent.
    if (sessionBusyPress) {
        sessionBusyPress := false
        if (A_PriorKey = keyName && sessionPhase = "processing")
            session_SayBusy()
        return
    }
    ; A hold-started recording is decided when the key is released.
    if (sessionHoldActive) {
        ; Clear a stale hold flag when the recording already ended.
        if (sessionPhase != "recording") {
            sessionHoldActive := false
            return
        }
        heldMs := A_TickCount - sessionHoldDownTick
        ; Cancel silently when the key was held for less than half a second.
        if (heldMs < 500) {
            session_CancelRecording()
            return
        }
        ; Another key during the hold: with Right Ctrl it is a shortcut, so nothing is sent.
        if (A_PriorKey != keyName) {
            if (StrLower(sessionConfig.talkKey) = "rctrl") {
                session_CancelRecording()
                ; A long hold may have been meant as speech, so say what happened.
                if (heldMs >= 1500)
                    BubbleShow("note", true, "Recording dropped: another key was pressed")
                return
            }
            ; With another talk key, a long hold may be speech: keep its audio and offer Try again.
            if (heldMs >= 1500) {
                session_KeepForRetry()
                return
            }
            ; A short hold is dropped quietly.
            session_CancelRecording()
            return
        }
        ; Finish after a real hold.
        session_FinishRecording()
        return
    }
    ; A toggle press only matters if key down armed it.
    if (!sessionTapArmed)
        return
    sessionTapArmed := false
    ; Only working toggle mode treats release as a possible clean tap.
    if (!IsObject(sessionConfig) || sessionConfig.trigger != "toggle")
        return
    tapMs := A_TickCount - sessionTapDownTick
    ; A clean tap is short and has no other key after Right Ctrl.
    if (tapMs < 600 && A_PriorKey = keyName)
        session_HandleCleanTap()
}

; Start on the first clean tap and finish on the next one.
session_HandleCleanTap() {
    global sessionPhase

    ; Start a new recording only from idle.
    if (sessionPhase = "idle") {
        session_StartRecording("toggle")
        return
    }
    ; Finish the active recording on the next clean tap.
    if (sessionPhase = "recording")
        session_FinishRecording()
}

; Cancel the active recording when Escape is pressed, or stop a running transcription or cleanup.
session_EscPressed(*) {
    global sessionPhase, gCancelRequest

    ; Escape cancels a live recording outright.
    if (sessionPhase = "recording")
        session_CancelRecording()
    ; While the text is being processed, Escape asks the web requests to stop and still reaches the program in front.
    else if (sessionPhase = "processing") {
        gCancelRequest := true
        Send("{Blind}{Esc}")
    }
}

; Turn the Escape hotkey on so it can cancel processing.
session_EscOn() {
    global sessionEscActive

    ; Do nothing when Escape is already on.
    if (sessionEscActive)
        return
    try {
        Hotkey("*Esc", session_EscPressed, "On")
        sessionEscActive := true
    } catch {
        ; Dictation still works without the Escape hotkey.
        sessionEscActive := false
    }
}

; Turn the Escape hotkey off again once recording or processing has ended.
session_EscOff() {
    global sessionEscActive

    ; Do nothing when Escape is already off.
    if (!sessionEscActive)
        return
    try {
        Hotkey("*Esc", session_EscPressed, "Off")
    } catch {
        ; Ignore a failed hotkey update during cleanup.
    }
    sessionEscActive := false
}

; Check whether a window is the taskbar or one of this script's own windows.
session_IsIgnoredWindow(windowHandle) {
    ; A missing window is never a valid target.
    if (!windowHandle)
        return true
    ; Ignore the taskbar and notification-area windows by class name.
    try {
        windowClass := WinGetClass("ahk_id " . windowHandle)
    } catch {
        return true
    }
    if (windowClass = "Shell_TrayWnd" || windowClass = "Shell_SecondaryTrayWnd" || windowClass = "NotifyIconOverflowWindow")
        return true
    ; Ignore any window that belongs to this script's own process.
    try {
        windowPid := WinGetPID("ahk_id " . windowHandle)
    } catch {
        return true
    }
    return (windowPid = ProcessExist())
}

; Check that a remembered window handle still refers to an existing window.
session_IsUsableWindow(windowHandle) {
    return (windowHandle && WinExist("ahk_id " . windowHandle))
}

; Ask Windows to say when the front window changes, so nothing has to keep checking.
session_TrackForeground() {
    session_OnForeground(0, 0, WinExist("A"))
    DllCall("SetWinEventHook", "UInt", 3, "UInt", 3, "Ptr", 0, "Ptr", CallbackCreate(session_OnForeground, , 7), "UInt", 0, "UInt", 0, "UInt", 0, "Ptr")
}

; Remember the last normal window, ignoring the taskbar and this app.
session_OnForeground(hook, event, window, *) {
    global sessionLastNormalHwnd
    if (!session_IsIgnoredWindow(window))
        sessionLastNormalHwnd := window
}

; Listen for the mouse only while the talk key is down.
session_WatchMouse(on) {
    static watching := false
    if (watching = on)
        return
    watching := on
    for key in ["~*LButton", "~*RButton", "~*MButton", "~*XButton1", "~*XButton2", "~*WheelUp", "~*WheelDown"]
        try Hotkey(key, session_MouseUsed, on ? "On" : "Off")
}

; A click or scroll with the talk key down is a shortcut, so nothing is recorded or sent.
session_MouseUsed(*) {
    global sessionPhase, sessionHoldActive, sessionHoldDownTick, sessionTapArmed
    sessionTapArmed := false
    if (!sessionHoldActive || sessionPhase != "recording")
        return
    long := A_TickCount - sessionHoldDownTick >= 1500
    ; A long hold may be speech: keep its audio and offer Try again; a short one is dropped quietly.
    if (long) {
        session_KeepForRetry()
        return
    }
    session_CancelRecording()
}

; While Right Ctrl is held, make sure it really is still down in case its release was missed.
session_WatchHold() {
    static misses := 0
    global sessionPhase, sessionHoldActive, sessionRCtrlHeld, sessionTalkKey
    if (sessionPhase != "recording" || !sessionHoldActive) {
        misses := 0
        SetTimer(, 0)
        return
    }
    if (GetKeyState(sessionTalkKey, "P") || GetKeyState(sessionTalkKey)) {
        misses := 0
        return
    }
    ; Two misses in a row, then act as if the key was just released.
    if (++misses < 2)
        return
    misses := 0
    SetTimer(, 0)
    sessionRCtrlHeld := false
    session_RCtrlUp()
}

; Start a cloud recording, remember the target window, and arm safety timers.
session_StartRecording(origin) {
    global sessionPhase, sessionTargetHwnd, sessionTargetTitle, sessionEscActive, sessionHoldActive
    global sessionLastNormalHwnd, gCancelRequest, sessionTargetBox, sessionTalkKey

    ; Never start unless the state machine is idle.
    if (sessionPhase != "idle")
        return false
    ; A listening service that cannot be used is named before anything is recorded.
    problem := SpeechServiceProblem()
    if (problem != "") {
        ButtonSetState("error")
        BubbleShow("note", true, problem)
        return false
    }
    ; Without a key there is nothing to send to, so say what to do instead of recording.
    if (SpeechKeyMissing()) {
        ButtonSetState("error")
        BubbleShow("nokey")
        return false
    }
    ; A listening service with no listening model yet: say what to pick, and record nothing.
    if (SpeechModelMissing()) {
        ButtonSetState("error")
        BubbleShow("note", true, "Pick a listening model under AI and keys.")
        return false
    }
    ; Clear any cancel left from an earlier run so this recording is not stopped at once.
    gCancelRequest := false
    ; Use the active window, unless it is the taskbar or this script; then use the last normal window.
    activeHwnd := WinExist("A")
    sessionTargetHwnd := activeHwnd
    if (session_IsIgnoredWindow(activeHwnd)) {
        sessionTargetHwnd := 0
        if (session_IsUsableWindow(sessionLastNormalHwnd))
            sessionTargetHwnd := sessionLastNormalHwnd
    }
    sessionTargetTitle := ""
    ; Read the title carefully because the target could close at any moment.
    if (sessionTargetHwnd) {
        try {
            sessionTargetTitle := WinGetTitle("ahk_id " . sessionTargetHwnd)
        } catch {
            sessionTargetTitle := ""
        }
    }
    ; Ask the recording engine to start, treating an exception as a failure.
    startResult := ""
    try {
        startResult := VoiceStart()
    } catch Error as err {
        startResult := {ok: false, error: err.Message}
    }
    ; Show a plain-words error that expires on its own if the engine refuses to start.
    if (!IsObject(startResult) || !startResult.ok) {
        sessionPhase := "idle"
        sessionHoldActive := false
        ; Log the engine detail and show the problem on the button.
        session_ReportFailure(IsObject(startResult) ? startResult.error : "Could not start recording.")
        return false
    }
    ; The microphone is on first; now note the text box the words are meant for.
    sessionTargetBox := TextBoxId()
    ; Connect to the services while the user talks.
    SetTimer(WarmServices, -10)
    ; Enter recording state and remember whether this was a hold start.
    sessionPhase := "recording"
    sessionHoldActive := (origin = "hold")
    ; Cancel a hold start when Right Ctrl was already released during startup.
    if (origin = "hold" && !GetKeyState(sessionTalkKey, "P")) {
        session_CancelRecording()
        return false
    }
    sessionEscActive := false
    ; Enable Escape only while a recording is active.
    try {
        Hotkey("*Esc", session_EscPressed, "On")
        sessionEscActive := true
    } catch {
        ; Recording still works even if the Escape hotkey cannot be enabled.
        sessionEscActive := false
    }
    if (origin = "hold") {
        SetTimer(session_WatchHold, 200)
        session_WatchMouse(true)
    }
    ; Arrange automatic finish after five minutes, with a warning half a minute before.
    SetTimer(session_SafetyTimeout, -300000)
    SetTimer(session_SafetyWarning, -270000)
    ; Clear any bubble left from an earlier message before the new recording shows.
    BubbleHide()
    ; Show the listening animation.
    ButtonSetState("listening")
    return true
}

; End a recording: block new starts, then do the slow work on its own thread.
session_FinishRecording() {
    global sessionPhase, sessionHoldActive, gCancelRequest

    ; Only finish an active recording and block new starts immediately.
    if (sessionPhase != "recording")
        return
    sessionPhase := "processing"
    sessionHoldActive := false
    ; Start processing with no cancel pending; Esc stays on so it can cancel this run.
    gCancelRequest := false
    ; Stop the safety timers while processing.
    SetTimer(session_SafetyTimeout, 0)
    SetTimer(session_SafetyWarning, 0)
    session_EscOn()
    ; Run the rest later, so the talk key that ended the recording is free again at once.
    SetTimer(session_RunJob, -1)
}

; Stop the microphone, transcribe, clean, save history, paste, and always delete the live WAV.
session_RunJob() {
    global sessionPhase, sessionHoldActive, sessionTargetHwnd, sessionTargetTitle

    ; Create the data folder, choose the recording path, and copy the target.
    wavPath := ScriptPath("data\recording.wav")
    SplitPath(wavPath, , &dataDir)
    targetHwnd := sessionTargetHwnd
    targetTitle := sessionTargetTitle
    ; Reload configuration so sounds and history settings are current.
    session_ReloadConfig()
    ; Show the amber writing state while the engine stops.
    ButtonSetState("writing")
    ; Run the full pipeline and always clean up in the finally block.
    try {
        ; Create the data folder before the engine writes the recording.
        DirCreate(dataDir)
        ; Stop the recording engine and turn a failure into a message.
        stopResult := VoiceStop(wavPath)
        ; Report a stop failure and skip the rest of the pipeline.
        if (!IsObject(stopResult) || !stopResult.ok) {
            ; Log the engine detail and show the problem on the button.
            session_ReportFailure(IsObject(stopResult) ? stopResult.error : "Could not stop the recording.")
            return
        }
        ; Transcribe, clean, and paste the saved recording.
        session_ProcessWav(wavPath, targetHwnd, targetTitle)
    } catch Error as err {
        ; Log any unexpected exception and show the problem on the button.
        session_ReportFailure(err.Message)
    } finally {
        ; Delete the live WAV file; a kept failed copy was already moved away.
        try {
            FileDelete(wavPath)
        } catch {
            ; A missing or locked WAV file is harmless at this point.
        }
        ; Turn Escape back off now that processing has ended.
        session_EscOff()
        sessionPhase := "idle"
        sessionHoldActive := false
        sessionTargetHwnd := 0
        sessionTargetTitle := ""
    }
}

; Transcribe a WAV file, clean the text, save history, and paste it; returns true once transcription succeeded.
session_ProcessWav(wavPath, targetHwnd, targetTitle) {
    global gCancelRequest
    ; A recording of pure silence means the microphone is blocked or muted, so nothing is sent.
    if (session_IsDeadSilent(wavPath)) {
        session_ReportFailure("The recording was completely silent.", "note", "No sound from the microphone. Check it is allowed and not muted")
        return true
    }
    transResult := TranscribeFile(wavPath)
    ; Esc throws the recording away and pastes nothing.
    if (gCancelRequest) {
        session_ReportCancelled()
        return true
    }
    ; A real failure keeps the audio for a short while, so it can be tried again.
    if (!IsObject(transResult) || !transResult.ok) {
        session_KeepFailedAudio(wavPath)
        session_ReportFailure(IsObject(transResult) ? transResult.error : "Transcription failed.", "retry")
        return false
    }
    ; Silence has nothing worth trying again, so the recording is not kept.
    if (Trim(transResult.text) = "") {
        session_ReportFailure("No speech was heard.", "note", "Didn't catch that")
        return true
    }
    return session_DeliverText(transResult.text, targetHwnd, targetTitle, wavPath)
}

; True when every sample in a WAV file is zero.
session_IsDeadSilent(wavPath) {
    try {
        data := FileRead(wavPath, "RAW")
        ; Find where the sound starts: just after the "data" mark and its length.
        start := 0
        Loop Min(data.Size - 8, 200)
            if (StrGet(data.Ptr + A_Index - 1, 4, "CP0") == "data") {
                start := A_Index + 7
                break
            }
        length := (data.Size - start) & ~3
        if (!start || length < 4)
            return false
        return DllCall("ntdll\RtlCompareMemoryUlong", "Ptr", data.Ptr + start, "UPtr", length, "UInt", 0, "UPtr") = length
    } catch {
        return false
    }
}

; Tidy the heard words, save history and paste them; wavPath is "" when there is no recording.
session_DeliverText(heardText, targetHwnd, targetTitle, wavPath) {
    global gCancelRequest
    cleanedText := heardText
    cleanResult := ""
    ; Remember which program the words are meant for.
    global gTargetApp
    gTargetApp := ""
    try gTargetApp := WinGetProcessName(targetHwnd)
    ; Treat a cleaner exception the same as an unsuccessful clean result.
    try {
        cleanResult := CleanVoice(heardText)
    } catch {
        cleanResult := ""
    }
    ; Use the cleaned text only when cleaning succeeded.
    ; Stop without pasting when the user cancelled during the clean-up.
    if (gCancelRequest) {
        session_ReportCancelled()
        return true
    }
    cleanOk := (IsObject(cleanResult) && cleanResult.ok)
    if (cleanOk)
        cleanedText := cleanResult.text
    ; Save history whenever the cleaner asks for it, even after a failed clean.
    if (IsObject(cleanResult) && cleanResult.saveHistory) {
        ; Keep dictation working even if the history write fails.
        try {
            AppendHistory(cleanResult.provider, cleanResult.model, heardText, cleanedText, gTargetApp)
        } catch {
            ; Ignore a history write failure so the paste can continue.
        }
    }
    ; Fall back to the heard text when cleaning produced nothing.
    if (Trim(cleanedText) = "")
        cleanedText := heardText
    ; Remember the result for Copy last.
    global gLastText := cleanedText
    ; Paste the text or leave it on the clipboard with a bubble.
    pasteStatus := session_PasteToTarget(cleanedText, targetHwnd, targetTitle)
    ; A successful paste already shows the done state; add the success sound.
    if (pasteStatus = "pasted") {
        ; A refused clean-up key still needs telling, even though the plain words were pasted.
        if (!cleanOk && IsObject(cleanResult) && IsKeyProblem(cleanResult.error))
            BubbleShow("key")
        else if (!cleanOk)
            BubbleShow("note", true, "Pasted without tidying: " (IsObject(cleanResult) ? session_ShortReason(cleanResult.error) : "something went wrong"))
        session_PlayPastedSound()
        return true
    }
    ; Report a clipboard failure as an error with the problem sound.
    if (pasteStatus = "copyfailed") {
        session_ReportFailure("Could not copy the text to the clipboard.")
        ; Keep the audio so the words are not lost.
        if (wavPath != "")
            session_KeepFailedAudio(wavPath)
        return false
    }
    ; Leave the text on the clipboard and say so.
    ButtonSetState("ready")
    BubbleShow("clipboard", true)
    session_PlayProblemSound()
    return true
}

; Turn a tidy error into a few plain words for the message.
session_ShortReason(rawText) {
    lower := StrLower(rawText)
    ; Setup problems and cut-off replies are named; everything else is the service not answering properly.
    if (InStr(lower, "no model"))
        return "no model is chosen"
    if (InStr(lower, "no url"))
        return "no service is set up"
    if (InStr(lower, "cut off"))
        return "the reply was cut off"
    if (InStr(lower, "another address"))
        return "add the key again"
    if (RegExMatch(rawText, "^HTTP (429|503)"))
        return "the service is busy"
    return "the service did not answer"
}

; Return the button to ready after the user pressed Esc.
session_ReportCancelled() {
    ButtonSetState("ready")
}

; Keep a failed recording for ten minutes, replacing any older one.
session_KeepFailedAudio(wavPath) {
    failedPath := ScriptPath("data\failed.wav")
    ; A retry is already using the kept file.
    if (wavPath != failedPath)
        try FileMove(wavPath, failedPath, true)
    SetTimer(session_DeleteFailedAudio, -600000)
}

; Delete the kept recording.
session_DeleteFailedAudio() {
    try FileDelete(ScriptPath("data\failed.wav"))
}

; Stop a long recording that another key or a click interrupted: keep its audio and wait for Try again.
session_KeepForRetry() {
    global sessionPhase, sessionHoldActive, sessionTapArmed, sessionTargetHwnd, sessionTargetTitle
    ; Only a recording that is still running can be stopped here.
    if (sessionPhase != "recording")
        return
    ; Block new starts and stop the timers and the Escape key while the audio is saved.
    sessionPhase := "processing"
    sessionHoldActive := false
    sessionTapArmed := false
    session_WatchMouse(false)
    SetTimer(session_SafetyTimeout, 0)
    SetTimer(session_SafetyWarning, 0)
    session_EscOff()
    wavPath := ScriptPath("data\recording.wav")
    ; Make sure the recording folder exists, or the audio cannot be saved there.
    SplitPath(wavPath, , &dataDir)
    try DirCreate(dataDir)
    stopResult := ""
    try stopResult := VoiceStop(wavPath)
    ; Keep the audio for Try again only when the engine really saved it.
    if (IsObject(stopResult) && stopResult.ok && FileExist(wavPath)) {
        session_KeepFailedAudio(wavPath)
        sessionPhase := "idle"
        ButtonSetState("ready")
        BubbleShow("retry", true, "Recording kept. Tap Try again to send it")
        return
    }
    ; Otherwise drop it, as a cancel would.
    try FileDelete(wavPath)
    BubbleShow("note", true, "Recording dropped: it could not be saved")
    sessionPhase := "idle"
    sessionTargetHwnd := 0
    sessionTargetTitle := ""
    ButtonSetState("ready")
}

; Discard an active recording, clean up timers, and return to ready.
session_CancelRecording() {
    global sessionPhase, sessionHoldActive, sessionEscActive, sessionTargetHwnd, sessionTargetTitle, sessionTapArmed

    ; Only cancel when a recording is actually active.
    if (sessionPhase != "recording")
        return
    ; Block new starts while the recording engine is being cancelled.
    sessionPhase := "processing"
    sessionHoldActive := false
    sessionTapArmed := false
    session_WatchMouse(false)
    ; Stop the safety timers immediately.
    SetTimer(session_SafetyTimeout, 0)
    SetTimer(session_SafetyWarning, 0)
    ; Turn off the Escape hotkey.
    session_EscOff()
    ; Ask the recording engine to discard its current recording.
    try {
        VoiceCancel()
    } catch {
        ; A cancel failure must not leave the state machine stuck.
    }
    ; Remove any partial recording file left behind.
    wavPath := ScriptPath("data\recording.wav")
    ; Delete the partial WAV only when it actually exists.
    if (FileExist(wavPath)) {
        try {
            FileDelete(wavPath)
        } catch {
            ; A locked or missing WAV file is harmless during cancellation.
        }
    }
    ; Clear any bubble that is still showing.
    BubbleHide()
    ; Clear the remembered target and return to the ready state.
    sessionPhase := "idle"
    sessionTargetHwnd := 0
    sessionTargetTitle := ""
    ButtonSetState("ready")
}

; Finish a recording that is still running after five minutes.
session_SafetyTimeout() {
    global sessionPhase

    ; Only finish when the recording is still active, and say why it stopped.
    if (sessionPhase = "recording") {
        BubbleShow("note", true, "Five minutes reached. Writing it now")
        session_FinishRecording()
    }
}

; Warn half a minute before a recording is stopped by the time limit.
session_SafetyWarning() {
    global sessionPhase
    if (sessionPhase = "recording")
        BubbleShow("note", true, "30 seconds left")
}

; Log the problem, shake the button, say what went wrong and play the problem beep.
session_ReportFailure(rawText, bubbleKind := "note", words := "") {
    LogErrorLine(rawText)
    ButtonSetState("error")
    if (IsKeyProblem(rawText))
        BubbleShow("key")
    else
        BubbleShow(bubbleKind, true, words != "" ? words : FriendlyError(rawText))
    session_PlayProblemSound()
}

; Press the paste keys for a window: Shift+Insert in terminals, where Ctrl+V does not paste; Ctrl+V elsewhere.
session_PasteKeys(windowHandle) {
    windowClass := ""
    try windowClass := WinGetClass("ahk_id " windowHandle)
    Send(RegExMatch(windowClass, "^(ConsoleWindowClass|CASCADIA_HOSTING_WINDOW_CLASS|mintty|PuTTY|VirtualConsoleClass)$") ? "+{Insert}" : "^v")
}

; Paste text into the remembered target window, or leave it on the clipboard.
session_PasteToTarget(textToPaste, targetHwnd, targetTitle) {
    ; Save the complete clipboard before putting the dictated text on it.
    previousClip := ""
    try {
        previousClip := session_TakeClipboard()
    } catch {
        return "copyfailed"
    }
    ; Put the dictated text on the clipboard and report a copy failure.
    if (!session_SetClipboardText(session_SafeForTarget(textToPaste, targetHwnd)))
        return "copyfailed"
    ; Find which window is active now.
    activeHwnd := WinExist("A")
    ; Paste directly when the recording window is still active, whatever its title.
    if (targetHwnd && activeHwnd = targetHwnd) {
        ; Give up when modifier keys stay down past the time limit.
        if (!session_WaitForNoModifiers())
            return "notpasted"
        ; Check that focus did not move while waiting for modifiers.
        if (WinExist("A") != targetHwnd)
            return "notpasted"
        ; With another tab, leave the text on the clipboard.
        if (!session_SameBox(targetHwnd, targetTitle))
            return "notpasted"
        ; With nowhere to type, leave the text on the clipboard.
        spot := TextBoxState(targetHwnd)
        if (spot = "none")
            return "notpasted"
        ; Send the paste keys.
        session_PasteKeys(targetHwnd)
        ; A web page with no box picked may ignore the paste; if the words did not land, they stay on the clipboard.
        if (spot = "page" && !TextBoxLanded(targetHwnd, textToPaste))
            return "notpasted"
        ; Show the check mark; the old clipboard comes back a moment later.
        ButtonSetState("done")
        session_RestoreLater(previousClip)
        return "pasted"
    }
    ; The other-window path requires the target to exist.
    if (!targetHwnd || !WinExist("ahk_id " . targetHwnd))
        return "notpasted"
    ; Read the current title, since the user has left the recording window.
    currentTitle := ""
    try {
        currentTitle := WinGetTitle("ahk_id " . targetHwnd)
    } catch {
        return "notpasted"
    }
    ; Do not switch windows when the cleaned title no longer matches the start title.
    if (session_NormalizeTitle(currentTitle) != session_NormalizeTitle(targetTitle))
        return "notpasted"
    ; Remember the active window so it can be restored after pasting.
    previousHwnd := activeHwnd
    ; Activate the remembered target window.
    try {
        WinActivate("ahk_id " . targetHwnd)
    } catch {
        return "notpasted"
    }
    ; Wait up to one second for the target to become active.
    if (!WinWaitActive("ahk_id " . targetHwnd, , 1)) {
        ; Return to the previous window when activation fails.
        session_Reactivate(previousHwnd)
        return "notpasted"
    }
    ; Wait for physical modifier keys before sending Ctrl+V, giving up after the time limit.
    if (!session_WaitForNoModifiers()) {
        session_Reactivate(previousHwnd)
        return "notpasted"
    }
    ; Never paste if focus moved away while waiting for modifiers.
    if (WinExist("A") != targetHwnd) {
        ; Restore the previous window after the aborted paste attempt.
        session_Reactivate(previousHwnd)
        return "notpasted"
    }
    ; With nowhere to type, go back and leave the text on the clipboard.
    spot := TextBoxState(targetHwnd)
    if (spot = "none") {
        session_Reactivate(previousHwnd)
        return "notpasted"
    }
    ; Send the paste, let the keys arrive, go back, and restore the clipboard a moment later.
    session_PasteKeys(targetHwnd)
    ; With a box picked, give the keys a moment; on a bare web page, look whether the words landed.
    landed := true
    if (spot = "box") {
        ButtonSetState("done")
        Sleep(200)
    } else
        landed := TextBoxLanded(targetHwnd, textToPaste)
    session_Reactivate(previousHwnd)
    ; Words that did not land stay on the clipboard.
    if (!landed)
        return "notpasted"
    ; The bare web page case gets its check mark only now.
    if (spot = "page")
        ButtonSetState("done")
    session_RestoreLater(previousClip)
    return "pasted"
}

; True when the front window still shows the same page, or at least the same text box.
session_SameBox(windowHandle, startTitle) {
    global sessionTargetBox
    title := ""
    try title := WinGetTitle("ahk_id " . windowHandle)
    if (session_NormalizeTitle(title) == session_NormalizeTitle(startTitle))
        return true
    ; The title changed, perhaps another browser tab, so it must be the very same box.
    box := TextBoxId()
    return box != "" && box == sessionTargetBox
}

; The text as it may be typed: no control characters, and no line breaks into a terminal.
session_SafeForTarget(text, windowHandle) {
    text := StripControls(text)
    windowClass := ""
    try windowClass := WinGetClass("ahk_id " . windowHandle)
    if RegExMatch(windowClass, "^(ConsoleWindowClass|CASCADIA_HOSTING_WINDOW_CLASS|mintty|PuTTY|VirtualConsoleClass)$")
        text := RegExReplace(text, "[\r\n]+", " ")
    return text
}

; The clipboard to put back later; while a restore is still waiting, that is the one it is holding.
session_TakeClipboard() {
    global sessionPending
    if (IsObject(sessionPending) && DllCall("GetClipboardSequenceNumber", "UInt") = sessionPending.seq)
        saved := sessionPending.clip
    else
        saved := ClipboardAll()
    sessionPending := ""
    SetTimer(session_RestorePending, 0)
    return saved
}

; Arrange to put the old clipboard back after the app has had time to read the paste.
session_RestoreLater(clip) {
    global sessionPending
    sessionPending := {clip: clip, seq: DllCall("GetClipboardSequenceNumber", "UInt")}
    ; A slow program may read the paste late, so the old contents wait a few seconds.
    SetTimer(session_RestorePending, -2500)
}

; Put the old clipboard back, unless something else was copied in the meantime.
session_RestorePending() {
    global sessionPending
    if (IsObject(sessionPending) && DllCall("GetClipboardSequenceNumber", "UInt") = sessionPending.seq)
        session_RestoreClipboard(sessionPending.clip)
    sessionPending := ""
}

; Reduce a window title to its core text by removing unsaved markers and counts such as (3).
session_NormalizeTitle(titleText) {
    cleaned := Trim(titleText)
    ; Remove a count at the end, such as (3).
    cleaned := RegExReplace(cleaned, "\s*\(\d+\)$", "")
    ; Remove a count at the start, such as (3).
    cleaned := RegExReplace(cleaned, "^\(\d+\)\s*", "")
    ; Remove a leading star or bullet marker.
    cleaned := RegExReplace(cleaned, "^[\s\*" . Chr(0x2022) . "]+", "")
    ; Remove a trailing star or bullet marker.
    cleaned := RegExReplace(cleaned, "[\s\*" . Chr(0x2022) . "]+$", "")
    return cleaned
}

; Put text on the clipboard, retrying briefly if another program holds it.
session_SetClipboardText(textToCopy) {
    ; Try a few times to set the clipboard text.
    Loop 10 {
        try {
            ; Mark the text so clipboard history and cloud sync skip it.
            SetPrivateClipboard(textToCopy)
            return true
        } catch {
            ; Wait briefly and try again while another program holds the clipboard.
            Sleep(20)
        }
    }
    return false
}

; Put the saved clipboard contents back after a successful paste.
session_RestoreClipboard(previousClip) {
    ; Retry a few times in case another program briefly locks the clipboard.
    Loop 5 {
        try {
            A_Clipboard := previousClip
            return
        } catch {
            ; Wait briefly and try again while another program holds the clipboard.
            Sleep(20)
        }
    }
}

; Activate a remembered window when it still exists.
session_Reactivate(windowHandle) {
    ; Skip activation when there is no valid window to restore.
    if (!windowHandle || !WinExist("ahk_id " . windowHandle))
        return
    ; Ignore an activation failure because pasting has already finished.
    try {
        WinActivate("ahk_id " . windowHandle)
    } catch {
        ; Ignore an activation failure after the paste has been sent.
    }
}

; Wait up to three seconds for modifier keys to release, and report whether they did.
session_WaitForNoModifiers(maxWaitMs := 3000) {
    deadlineTick := A_TickCount + maxWaitMs
    ; Keep polling while any physical modifier remains down.
    while (session_AnyModifierDown()) {
        ; Give up once the time limit has passed.
        if (A_TickCount >= deadlineTick)
            return false
        Sleep(10)
    }
    return true
}

; Report whether any physical Ctrl, Shift, Alt, or Windows key is held.
session_AnyModifierDown() {
    ; Check both left and right Ctrl keys.
    if (GetKeyState("LControl", "P") || GetKeyState("RControl", "P"))
        return true
    ; Check both left and right Shift keys.
    if (GetKeyState("LShift", "P") || GetKeyState("RShift", "P"))
        return true
    ; Check both left and right Alt keys.
    if (GetKeyState("LAlt", "P") || GetKeyState("RAlt", "P"))
        return true
    ; Check both left and right Windows keys.
    if (GetKeyState("LWin", "P") || GetKeyState("RWin", "P"))
        return true
    return false
}
