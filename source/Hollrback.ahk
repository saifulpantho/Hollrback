#Requires AutoHotkey v2.0
#SingleInstance Force
; Built by Saiful Pantho
; Held keys repeat fast; raise the limit so AutoHotkey never asks whether to continue.
A_MaxHotkeysPerInterval := 5000
#Include version.ahk
#Include ini.ahk
#Include tally.ahk
#Include clipboard.ahk
#Include language.ahk
#Include tidy.ahk
#Include keys.ahk
#Include presets.ahk
#Include voice_openai.ahk
#Include ai.ahk
#Include net.ahk
#Include flac.ahk
#Include setup.ahk
#Include welcome.ahk
#Include voice.ahk
#Include button.ahk
#Include session.ahk
#Include winmode.ahk
#Include draw.ahk
#Include trayart.ahk
#Include drawshapes.ahk
#Include buttondraw.ahk
#Include buttonart.ahk
#Include buttonmorph.ahk
#Include bubble.ahk
#Include trayrows.ahk
#Include traymenu.ahk
#Include trayglue.ahk
#Include ring.ahk
#Include update.ahk

; Starting values for the recording controls and the floating button.
sessionInitialized := false
sessionPhase := "idle"
sessionRCtrlHeld := false
; Whether the select-and-tidy shortcut is on, the key Settings asked for, and the key it is registered with.
gPolishOn := false
gPolishWanted := ""
gPolishKey := ""
btnGui := ""
gConfigStamp := ""
; Keeps the newest cleaned text in memory so Copy last works in private mode.
gLastText := ""
; Set to true by Esc while dictation is processing, so web requests stop early.
gCancelRequest := false

; The program the words are meant for, so it can have its own preset.
global gTargetApp := ""
global gUsedStyle := ""
; Both test modes exist only when run from source; the built app leaves them out.
;@Ahk2Exe-IgnoreBegin
; Enter the silent test mode when the first argument is --test.
if (A_Args.Length >= 1 && A_Args[1] == "--test") {
    A_IconHidden := true
    RunTestMode()
    return
}
; Test mode for speech: transcribe a WAV file, clean it and write the result.
if (A_Args.Length >= 3 && A_Args[1] == "--voice-test") {
    A_IconHidden := true
    heard := TranscribeFile(A_Args[2])
    out := heard.ok ? "HEARD: " heard.text : "ERROR: " heard.error
    if (heard.ok && heard.text != "") {
        done := CleanVoice(heard.text)
        out .= "`nCLEAN: " (done.ok ? done.text : "ERROR: " done.error)
    }
    SafeWriteUtf8(A_Args[3], out)
    ExitApp()
}
;@Ahk2Exe-IgnoreEnd
; Start the tray application and register the configured hotkey.
StartApp()
; End the startup section so function definitions are not run.
return

;@Ahk2Exe-IgnoreBegin
; Run one cleanup from the command line without any GUI or clipboard use.
RunTestMode() {
    ; Require both an input path and an output path before doing any work.
    if (A_Args.Length < 3)
        ExitApp(2)
    inputPath := A_Args[2]
    outputPath := A_Args[3]
    outputText := ""
    exitCode := 1
    result := ""
    inputText := ""
    ; Read the input, clean it and remember any failure as an error line.
    try {
        ; Read the input file as UTF-8 and refuse to clean an empty string.
        inputText := ReadUtf8(inputPath)
        if (Trim(inputText, " `t`r`n") == "")
            throw Error("Input is empty.")
        ; Use the same cleanup path as the hotkey, with no clipboard calls.
        result := CleanText(inputText)
        if (!result.ok)
            throw Error(result.error)
        ; Accept only a non-empty answer as the cleanup result.
        cleaned := result.text
        if (Trim(cleaned, " `t`r`n") == "")
            throw Error("The AI returned an empty answer.")
        outputText := cleaned
        exitCode := 0
    } catch as err {
        ; Turn every failure into the required ERROR line.
        outputText := "ERROR: " err.Message
    }
    ; Write the result file and report failure only through the exit code.
    try SafeWriteUtf8(outputPath, outputText)
    catch
        exitCode := 1
    ; Save history in test mode too when the setting is enabled.
    if (exitCode == 0 && result.saveHistory) {
        ; Ignore history write failures so the cleanup result is still returned.
        try AppendHistory(result.provider, result.model, inputText, outputText)
        catch {
        }
    }
    ; Exit without any tray tip, dialog or other interaction.
    ExitApp(exitCode)
}
;@Ahk2Exe-IgnoreEnd

; Create the tray icon, load settings and register the configured hotkey.
StartApp() {
    ; A newly downloaded copy only installs itself over the old one, then leaves.
    if (A_IsCompiled && A_Args.Length >= 2 && A_Args[1] == "--update")
        FinishUpdate(A_Args[2])
    ; Make sure the user folder has its files before anything reads them.
    SeedUserData(A_ScriptDir)
    ; An unexpected error must never leave the button or the microphone stuck.
    OnError(RecoverFromError)
    ; The built app greets a new user; after "Keep safe" the new copy is started with --setup.
    openKeys := A_Args.Length >= 1 && A_Args[1] == "--keys"
    ; The walkthrough opens after the first run, or in the safe copy that was started with --setup.
    openSetup := A_Args.Length >= 1 && A_Args[1] == "--setup"
    if (A_IsCompiled && HandOver())
        ExitApp()
    if (A_IsCompiled && WelcomeNeeded())
        openSetup := ShowWelcome()
    ; Only one copy may run, or both would type the same words.
    OnlyOneCopy()
    config := LoadAppConfig()
    ; Set the tray icon and connect the Hollrback menu.
    TraySetup()
    ; Apply the Start with Windows shortcut at startup.
    ApplyStartWithWindows(config.startWithWindows)
    InstallKeybdHook()
    SessionInit()
    ; The walkthrough opens only now, so right Ctrl already works while it is shown.
    if (openSetup)
        SetTimer(() => OpenDashboard("--setup"), -100)
    ; Connect the message bubbles to the button and their two buttons.
    BubbleInit(ButtonAnchor, SessionRetry, (*) => OpenDashboard("--keys"))
    BubbleSetMode(config.bubbles)
    ; Remove old history entries now and again every hour.
    PruneHistory()
    SetTimer(PruneHistory, 3600000)
    ; Apply the settings now, when the dashboard says they changed, and now and then for hand edits.
    WatchSettings()
    OnMessage(AppMessage(), OnAppMessage)
    SetTimer(WatchSettings, 30000)
    if (openKeys)
        SetTimer(() => OpenDashboard("--keys"), -100)
    UpdateInit()
    ; Turn the select-and-tidy shortcut on only when Settings has it on.
    ApplyPolishHotkey(config)
}

; Switch the select-and-tidy shortcut on or off to match Settings; it stays off unless switched on.
ApplyPolishHotkey(config) {
    global gPolishOn, gPolishWanted, gPolishKey
    ; Do nothing when the shortcut is already as Settings asks.
    if (config.polishHotkey == gPolishOn && config.hotkey == gPolishWanted)
        return
    gPolishWanted := config.hotkey
    ; Switch off the key that is registered now, if any.
    if (gPolishOn) {
        try Hotkey(gPolishKey, OnPolishHotkey, "Off")
        gPolishOn := false
    }
    if (!config.polishHotkey)
        return
    ; Register the key exactly as configured, or the default when it is rejected.
    try {
        Hotkey(config.hotkey, OnPolishHotkey)
        gPolishKey := config.hotkey
    } catch {
        try {
            Hotkey("^!h", OnPolishHotkey)
            gPolishKey := "^!h"
            LogErrorLine("Invalid hotkey in config.ini; using ^!h.")
        } catch {
            LogErrorLine("Could not register a hotkey.")
            ButtonSetState("error")
            return
        }
    }
    gPolishOn := true
}

; Leave when another copy is already running; a copy that is closing gets a few seconds to finish.

; Leave when another copy is already running; a copy that is closing gets a few seconds to finish.
OnlyOneCopy() {
    mutex := DllCall("CreateMutexW", "Ptr", 0, "Int", 0, "Str", "Local\HollrbackApp", "Ptr")
    state := DllCall("WaitForSingleObject", "Ptr", mutex, "UInt", 6000, "UInt")
    if (state = 0 || state = 0x80)
        return
    MsgBox("Hollrback is already running. Look for its icon near the clock.", "Hollrback", "Iconi T15")
    ExitApp()
}

; The dashboard says the settings changed, or asks for the button to flash or for the update.
OnAppMessage(what, *) {
    global gLastText
    ; The dashboard asks for the button to flash, or says the history was cleared.
    if (what = 1)
        SetTimer(ButtonFlash, -10)
    else if (what = 3)
        gLastText := ""
    ; Update now was pressed on the dashboard's About card.
    else if (what = 4)
        SetTimer(UpdateOffer.Bind(true), -10)
    else
        SetTimer(ReadSettingsSoon, -200)
}

; Read the settings again just after a change, then refresh the history rule.
ReadSettingsSoon() {
    WatchSettings()
    PruneHistory()
}

; Log an unexpected error, put the recorder back to rest and show it on the button.
RecoverFromError(err, mode) {
    try LogErrorLine(err.Message " (" err.What ", line " err.Line ")")
    ; Only an error inside the recording code puts the recorder back to rest; others leave it working.
    trace := ""
    try trace := err.Stack
    if (trace == "" || RegExMatch(trace, "i)session|voice|winmode"))
        try session_Reset()
    try ButtonSetState("error")
    ; Say so on screen too, unless messages are switched off.
    try BubbleShow("note", true, "Something went wrong. Please try again.")
    return 1
}

; Clean the selected text and paste the answer into the same window.
OnPolishHotkey(*) {
    global gCancelRequest, sessionPhase, gLastText, gTargetApp
    ; Dictation and this share one busy state, so they never overlap.
    if (sessionPhase != "idle")
        return
    sessionPhase := "processing"
    gCancelRequest := false
    savedClip := ""
    clipboardSaved := false
    try {
        ; Wait until modifier keys are released before sending Ctrl+C.
        for modifier in ["Ctrl", "Alt", "Shift", "LWin", "RWin"] {
            if (!KeyWait(modifier, "T5")) {
                ButtonSetState("error")
                return
            }
        }
        ; Remember which window should receive the pasted result.
        targetHwnd := WinExist("A")
        ; Save the complete clipboard before clearing it.
        savedClip := session_TakeClipboard()
        clipboardSaved := true
        A_Clipboard := ""
        ; In a terminal Ctrl+C stops the running program, so the other copy key is used there.
        windowClass := ""
        try windowClass := WinGetClass("ahk_id " targetHwnd)
        Send(RegExMatch(windowClass, "^(ConsoleWindowClass|CASCADIA_HOSTING_WINDOW_CLASS|mintty|PuTTY|VirtualConsoleClass)$") ? "^{Insert}" : "^c")
        if (!ClipWait(2) || A_Clipboard == "") {
            ; Nothing was selected, so put the old clipboard back.
            A_Clipboard := savedClip
            ButtonSetState("error")
            BubbleShow("note", true, "Select some text first")
            return
        }
        selected := A_Clipboard
        session_EscOn()
        ButtonSetState("writing")
        ; The selected text belongs to the program in front.
        gTargetApp := ""
        try gTargetApp := WinGetProcessName("A")
        result := CleanText(selected)
        ; Esc leaves the selection as it was.
        if (gCancelRequest) {
            A_Clipboard := savedClip
            ButtonSetState("ready")
            return
        }
        ; Never replace the selection when the request fails.
        if (!result.ok) {
            A_Clipboard := savedClip
            ReportProblem(result.error)
            return
        }
        cleaned := result.text
        ; Save one history line after a successful cleanup when enabled.
        if (result.saveHistory) {
            try AppendHistory(result.provider, result.model, selected, cleaned, , true)
            catch {
            }
        }
        ; Remember the result for Copy last.
        gLastText := cleaned
        ; Paste only when the original window is still active.
        if (WinActive("ahk_id " targetHwnd)) {
            SetPrivateClipboard(session_SafeForTarget(cleaned, targetHwnd))
            session_PasteKeys(targetHwnd)
            ButtonSetState("done")
            session_RestoreLater(savedClip)
        } else {
            ; Leave the answer on the clipboard when the window changed.
            SetPrivateClipboard(cleaned)
            ButtonSetState("ready")
            BubbleShow("clipboard", true)
        }
    } catch as err {
        ; Restore the clipboard and show a clear message on unexpected errors.
        if (clipboardSaved)
            try A_Clipboard := savedClip
        ReportProblem(err.Message)
    } finally {
        session_EscOff()
        sessionPhase := "idle"
    }
}

; Send one WAV file to the speech service named in config.ini.
TranscribeFile(wavPath) {
    config := LoadAppConfig()
    section := config.sections.Has("speech") ? config.sections["speech"] : Map()
    ; Listen with another service when one is named in [speech] Service.
    service := StrLower(Trim(GetIniValue(section, "service", "")))
    ; A listening service that no longer exists must not quietly be swapped for Google.
    if (service != "" && service != "google" && !config.sections.Has(service))
        return {ok: false, text: "", error: "Your listening service is missing. Choose one under AI and keys."}
    if (service != "" && service != "google" && config.sections.Has(service) && !CanListen(service, config.sections[service]))
        return {ok: false, text: "", error: "This service can't listen. Choose another under AI and keys."}
    ; A newly chosen service has no listening model until one is picked.
    if (service != "" && service != "google" && config.sections.Has(service) && Trim(GetIniValue(section, "servicemodel", "")) == "")
        return {ok: false, text: "", error: "Pick a listening model under AI and keys."}
    if (service != "" && service != "google" && config.sections.Has(service))
        return TranscribeElsewhere(wavPath, config.sections[service], service, GetIniValue(section, "servicemodel", ""))
    ; Read the speech key from Windows Credential Manager (an older key file is copied there first).
    if (Trim(GetIniValue(section, "keyfile", "")) == "")
        section["keyfile"] := "data\gemini.key"
    apiKey := GetApiKey(UserDir(A_ScriptDir), "speech", section)
    if (apiKey == "")
        return {ok: false, text: "", error: IsObject(StoredKey(UserDir(A_ScriptDir), "speech", section)) ? KeyProblemText(UserDir(A_ScriptDir), "speech", section) : "Add your Gemini key in the dashboard, under AI and keys."}
    ; Ask only for the spoken words, with no extras.
    instruction := LanguageListenInstruction(UserDir(A_ScriptDir))
    url := GetIniValue(section, "url", "")
    first := GetIniValue(section, "model", "gemini-3.5-flash-lite")
    spare := GetIniValue(section, "fallbackmodel", first)
    result := SendRecording(TranscribeGemini.Bind(url, [first, first, spare], apiKey, instruction), wavPath, url)
    if (result.ok)
        result.text := Trim(result.text, " `t`r`n")
    return result
}

; When the service is busy, try again, then try the spare model; a missing model goes straight to the spare.
TranscribeGemini(url, models, apiKey, instruction, audioPath) {
    index := 1
    result := {ok: false, text: "", error: "Cancelled"}
    while (index <= models.Length && !gCancelRequest) {
        result := VoiceTranscribe(audioPath, url, models[index], apiKey, instruction)
        if (result.ok || !RegExMatch(result.error, "^HTTP (404|429|500|503)"))
            break
        missing := InStr(result.error, "HTTP 404") = 1
        index := missing && index < 3 ? 3 : index + 1
        if (!missing && index <= models.Length)
            Sleep(1500)
    }
    return result
}

; True when cloud dictation has no key to listen with, so there is no point recording.
SpeechKeyMissing() {
    config := LoadAppConfig()
    section := config.sections.Has("speech") ? config.sections["speech"].Clone() : Map()
    service := StrLower(Trim(GetIniValue(section, "service", "")))
    dataHome := UserDir(A_ScriptDir)
    if (service != "" && service != "google")
        return config.sections.Has(service) && !ServiceSetUp(dataHome, service, config.sections[service])
    if (Trim(GetIniValue(section, "keyfile", "")) == "")
        section["keyfile"] := "data\gemini.key"
    ; A saved key that cannot be used is reported later with its own reason.
    return GetApiKey(dataHome, "speech", section) == "" && !IsObject(StoredKey(dataHome, "speech", section))
}

; True when a listening service is chosen but has no listening model yet, so nothing should be recorded.
SpeechModelMissing() {
    config := LoadAppConfig()
    section := config.sections.Has("speech") ? config.sections["speech"] : Map()
    service := StrLower(Trim(GetIniValue(section, "service", "")))
    return service != "" && service != "google" && config.sections.Has(service) && Trim(GetIniValue(section, "servicemodel", "")) == ""
}

; Open the connections to the services this recording will need, while the user is still talking.
WarmServices() {
    config := LoadAppConfig()
    dataHome := UserDir(A_ScriptDir)
    urls := []
    if (config.dictation == "cloud") {
        speech := config.sections.Has("speech") ? config.sections["speech"] : Map()
        service := StrLower(Trim(GetIniValue(speech, "service", "")))
        if (service == "" || service == "google") {
            ; Only when a Google key is saved.
            if (IsObject(CredRead(KeyName("speech", speech.Has("keyfile") ? speech : Map("keyfile", "data\gemini.key")))))
                urls.Push(GetIniValue(speech, "url", ""))
        } else if (config.sections.Has(service) && ServiceSetUp(dataHome, service, config.sections[service])) {
            urls.Push(GetIniValue(config.sections[service], "url", ""))
        }
    }
    if (!config.skipTidy && config.sections.Has(config.provider) && ServiceSetUp(dataHome, config.provider, config.sections[config.provider]))
        urls.Push(GetIniValue(config.sections[config.provider], "url", ""))
    ; Only online services are worth it; one on this PC connects at once.
    for url in urls
        if (InStr(url, "https://") == 1)
            HttpWarm(url)
}

; Send the recording to an OpenAI-style service, built from its chat address.
TranscribeElsewhere(wavPath, section, sectionId, model) {
    url := RegExReplace(Trim(GetIniValue(section, "url", "")), "/chat/completions$", "/audio/transcriptions")
    if (url == "" || model == "")
        return {ok: false, text: "", error: "Choose a listening service and model in the dashboard."}
    apiKey := GetApiKey(UserDir(A_ScriptDir), sectionId, section)
    language := LanguageCode(UserDir(A_ScriptDir))
    result := SendRecording((audioPath) => VoiceTranscribeOpenAI(audioPath, url, model, apiKey, language), wavPath, url)
    if (result.ok)
        result.text := Trim(result.text, " `t`r`n")
    return result
}

; Read the settings file again when it changed.
WatchSettings() {
    global gConfigStamp
    ; Compare the text itself: two changes within one second share a file time.
    stamp := ""
    try stamp := FileRead(ScriptPath("config.ini"), "UTF-8")
    catch
        return
    if (stamp == gConfigStamp)
        return
    gConfigStamp := stamp
    config := LoadAppConfig()
    ; The talk key and how it behaves may have changed, so read them again.
    session_ReloadConfig()
    session_BindTalkKey()
    TrayTip_Update()
    ; Refresh the floating button and the message setting.
    ButtonApply(config.showButton, config.buttonSize, config.opacity)
    BubbleSetMode(config.bubbles)
    ; Keep the Start with Windows shortcut in step with the setting.
    ApplyStartWithWindows(config.startWithWindows)
    ; Switch the select-and-tidy shortcut to match Settings.
    ApplyPolishHotkey(config)
}

; Copy the newest cleaned dictation (from memory, else from history) to the clipboard.
CopyLast() {
    global gLastText
    try {
        text := gLastText
        ; Fall back to the newest history line after a restart.
        if (text == "") {
            lines := StrSplit(Trim(ReadUtf8(ScriptPath("data\history.jsonl")), " `t`r`n"), "`n", "`r")
            text := JpParse(lines[lines.Length])["after"]
        }
        SetPrivateClipboard(text)
        BubbleShow("clipboard", false)
    } catch {
        ; Nothing to copy: the button shakes.
        ButtonSetState("error")
    }
}

; Open the new dashboard window as its own program, so closing it frees all its memory.
OpenDashboard(page := "") {
    ; The installed app has its own dashboard program; from source the script is run.
    command := A_IsCompiled ? '"' A_ScriptDir '\dashboard\HollrbackDashboard.exe"' : '"' A_AhkPath '" "' A_ScriptDir '\dashboard\dashboard.ahk"'
    if (page == "--keys" || page == "--setup")
        command .= " " page
    try Run(command, A_ScriptDir "\dashboard")
    catch as err {
        LogErrorLine("Could not open the dashboard: " err.Message)
        ButtonSetState("error")
    }
}

; Report whether a raw error means the key was refused or is missing.
IsKeyProblem(rawText) {
    lower := StrLower(rawText)
    return RegExMatch(rawText, "^HTTP (401|403)") || InStr(lower, "api key") || InStr(lower, "gemini key")
}

; Show a problem on the button, log it and say what went wrong.
ReportProblem(rawText) {
    LogErrorLine(rawText)
    ButtonSetState("error")
    if (IsKeyProblem(rawText))
        BubbleShow("key")
    else
        BubbleShow("note", true, FriendlyError(rawText))
}

; Tidy spoken words, or keep them exactly as heard when Skip tidying is on.
CleanVoice(text) {
    config := LoadAppConfig()
    ; With no tidying service set up, the words are kept as spoken without an error.
    ready := false
    for id in [config.provider, config.backup]
        if (id != "" && config.sections.Has(id) && ServiceSetUp(UserDir(A_ScriptDir), id, config.sections[id]))
            ready := true
    if (config.skipTidy || !ready)
        return {ok: true, text: text, error: "", provider: "none", model: "", saveHistory: config.saveHistory}
    return CleanText(text)
}

; Tidy with the chosen service, and try the backup once when that fails.
CleanText(text) {
    global gCancelRequest
    config := LoadAppConfig()
    result := CleanWith(text, config.provider)
    ; The backup is only used when one was chosen and the user has not pressed Esc.
    if (result.ok || gCancelRequest || config.backup == "" || !config.sections.Has(config.backup))
        return result
    ; The same service may back itself up, but only with a different model.
    if (config.backup == config.provider && (config.backupModel == "" || config.backupModel == result.model))
        return result
    spare := CleanWith(text, config.backup, config.backupModel)
    ; Report the first problem when the backup fails too.
    return spare.ok ? spare : result
}

; Read the settings and the preset, then tidy with one service and return a result object.
CleanWith(text, provider, otherModel := "") {
    global gTargetApp
    config := LoadAppConfig()
    ; Use only the chosen provider section, never another one.
    section := config.sections.Has(provider) ? config.sections[provider] : Map()
    url := Trim(GetIniValue(section, "url", ""), " `t")
    model := otherModel != "" ? otherModel : Trim(GetIniValue(section, "model", ""), " `t")
    fail := {ok: false, error: "", provider: provider, model: model, saveHistory: config.saveHistory}
    ; Stop with a clear error when the provider is not fully configured.
    if (!config.sections.Has(provider)) {
        fail.error := "No tidying service is chosen. Pick one under AI and keys."
        return fail
    }
    if (url == "" || model == "") {
        fail.error := "No " (url == "" ? "Url" : "Model") " configured for provider " provider "."
        return fail
    }
    dataHome := UserDir(A_ScriptDir)
    apiKey := GetApiKey(dataHome, provider, section)
    ; A service that expects a stored key cannot be used without one.
    if (apiKey == "" && Trim(GetIniValue(section, "keyfile", "")) != "") {
        fail.error := KeyProblemText(dataHome, provider, section)
        return fail
    }
    disableThinking := (Trim(GetIniValue(section, "disablethinking", "0"), " `t") == "1")
    try {
        ; A program can have its own preset.
        style := PresetForApp(dataHome, gTargetApp, config.style)
        global gUsedStyle := style
        promptText := PresetText(dataHome, style)
        if (Trim(promptText, " `t`r`n") == "") {
            fail.error := "The instruction file is empty."
            return fail
        }
        ai := TidyAsk(dataHome, style, promptText, text, url, model, apiKey, disableThinking)
    } catch {
        fail.error := "Cannot read the instruction file or words.txt."
        return fail
    }
    if (!ai.ok) {
        fail.error := ai.error
        return fail
    }
    return {ok: true, text: ai.text, error: "", provider: provider, model: model, saveHistory: config.saveHistory}
}

; Load config.ini values and provide defaults for missing settings.
LoadAppConfig() {
    ; Parse config.ini as UTF-8 into lower-case section and key maps.
    sections := ReadIni(ScriptPath("config.ini"))
    general := Map()
    ; Use the [General] section when it exists.
    if (sections.Has("general"))
        general := sections["general"]
    ; Read the hotkey and fall back to Ctrl+Alt+H when it is missing.
    hotkeyText := Trim(GetIniValue(general, "hotkey", "^!h"), " `t")
    if (hotkeyText == "")
        hotkeyText := "^!h"
    ; Accept local, laptop, cloud, google, or a configured svc_ section as the provider.
    provider := StrLower(Trim(GetIniValue(general, "provider", "google"), " `t"))
    ; An unknown name stays as it is, so it is reported and never swapped for Google.
    if (provider == "")
        provider := "none"
    ; Save history only when the setting is exactly 1.
    saveHistory := (Trim(GetIniValue(general, "savehistory", "0"), " `t") == "1")
    ; Read the chosen preset; anything that is not a plain preset name means clean.
    style := StrLower(Trim(GetIniValue(general, "style", "clean"), " `t"))
    if (style == "" || !RegExMatch(style, "^[a-z0-9_-]+$"))
        style := "clean"
    ; Accept only windows or cloud as the way of dictating; the dashboard shows the same default.
    dictation := StrLower(Trim(GetIniValue(general, "dictation", "cloud"), " `t"))
    if (dictation != "windows")
        dictation := "cloud"
    ; Read how Right Ctrl behaves, sounds and the floating button settings.
    trigger := StrLower(GetIniValue(general, "trigger", "hold")) == "toggle" ? "toggle" : "hold"
    ; Pause sends its release at once, so holding it cannot work: it is always tap once.
    if (StrLower(GetIniValue(general, "talkkey", "")) == "pause")
        trigger := "toggle"
    sounds := GetIniValue(general, "sounds", "0") == "1"
    showButton := GetIniValue(general, "showbutton", "1") == "0" ? 0 : 1
    buttonSize := StrLower(GetIniValue(general, "buttonsize", "medium"))
    opacity := GetIniValue(general, "buttonopacity", "90")
    opacity := IsInteger(opacity) ? Integer(opacity) : 90
    ; Read how many days of history to keep; 0 keeps everything.
    keepDays := Trim(GetIniValue(general, "keepdays", "0"), " `t")
    keepDays := IsInteger(keepDays) ? Integer(keepDays) : 0
    ; Read whether the app starts with Windows; only the value 1 turns it on.
    startWithWindows := Trim(GetIniValue(general, "startwithwindows", "0"), " `t") == "1"
    ; Read which message bubbles to show: all, problems (default) or off.
    bubbles := StrLower(Trim(GetIniValue(general, "bubbles", "problems"), " `t"))
    if (bubbles != "all" && bubbles != "off")
        bubbles := "problems"
    ; Read the backup service and whether tidying is skipped for spoken words.
    backup := StrLower(Trim(GetIniValue(general, "backup", ""), " `t"))
    skipTidy := Trim(GetIniValue(general, "skiptidy", "0"), " `t") == "1"
    backupModel := Trim(GetIniValue(general, "backupmodel", ""), " `t")
    ; The key to talk with, and whether to look for a newer version each week.
    talkKey := StrLower(Trim(GetIniValue(general, "talkkey", "rctrl"), " `t"))
    if (TalkKeyName(talkKey) == "")
        talkKey := "rctrl"
    checkUpdates := Trim(GetIniValue(general, "checkupdates", "1"), " `t") != "0"
    ; The select-and-tidy shortcut (Ctrl+Alt+H) is off unless switched on in Settings.
    polishHotkey := GetIniValue(general, "polishhotkey", "0") == "1"
    return {talkKey: talkKey, checkUpdates: checkUpdates, polishHotkey: polishHotkey, backupModel: backupModel, backup: backup, skipTidy: skipTidy, bubbles: bubbles, trigger: trigger, sounds: sounds, showButton: showButton, buttonSize: buttonSize, opacity: opacity, dictation: dictation, style: style, hotkey: hotkeyText, provider: provider, saveHistory: saveHistory, keepDays: keepDays, startWithWindows: startWithWindows, sections: sections}
}

; Turn a raw error into a few plain words for the message on screen.
FriendlyError(rawText) {
    raw := String(rawText)
    lower := StrLower(raw)
    ; Messages already written for people are shown as they are.
    if RegExMatch(raw, "^(No tidying service|Your listening service|This service can|Choose a listening|Pick a listening|Add your Gemini|The saved key|No recording)")
        return raw
    if (InStr(lower, "cut off") || InStr(lower, "stopped early"))
        return "The reply was cut off. Try again."
    if (InStr(lower, "blocked this recording"))
        return "The service refused this recording."
    ; Timeouts and connection failures mean the service could not be reached.
    if (InStr(lower, "timeout") || InStr(lower, "timed out") || InStr(lower, "longer than") || InStr(lower, "did not answer") || InStr(lower, "0x80072e") || InStr(lower, "0x80072f"))
        return "No internet, or the service did not answer."
    if RegExMatch(raw, "^HTTP (429|503)")
        return "The service is busy. Try again in a moment."
    if RegExMatch(raw, "^HTTP 404")
        return "The model or address was not found."
    if IsKeyProblem(raw)
        return "The key did not work. Check it in the dashboard."
    if RegExMatch(raw, "^HTTP \d")
        return "The service answered with an error."
    ; Microphone failures come from the MCI recording calls.
    if (InStr(raw, "MCI "))
        return "The microphone did not work."
    if (InStr(lower, "clipboard"))
        return "Could not use the clipboard."
    if (InStr(lower, "no model") || InStr(lower, "no url") || InStr(lower, "no api key"))
        return "Finish setting up the service in the dashboard."
    return "Something went wrong."
}

; Append one timestamped raw error line to data\errors.log and keep the file under about 100 KB.
LogErrorLine(rawText) {
    logPath := ScriptPath("data\errors.log")
    ; Make the text one short line so long server replies stay small.
    oneLine := RegExReplace(rawText, "[\r\n]+", " ")
    ; A server's error reply may repeat what was said, so only its status number is kept.
    oneLine := RegExReplace(oneLine, "(HTTP \d{3}).*", "$1")
    if (StrLen(oneLine) > 300)
        oneLine := SubStr(oneLine, 1, 300) "..."
    try {
        DirCreate(ScriptPath("data"))
        ; Keep only the newest part of the log once it grows past about 90 KB.
        if (FileExist(logPath) && FileGetSize(logPath) > 90000) {
            oldText := ReadUtf8(logPath)
            SafeWriteUtf8(logPath, SubStr(oldText, -50000))
        }
        FileAppend(FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss") "  " oneLine "`n", logPath, "UTF-8")
    } catch {
        ; A failed log write must never block the message shown to the user.
    }
}

; Create or remove the Startup shortcut that runs this script when Windows signs in.
ApplyStartWithWindows(enabled) {
    shortcutPath := A_Startup "\Hollrback.lnk"
    try {
        ; Remove the shortcut left by the old app name.
        if FileExist(A_Startup "\Polish Dictation.lnk")
            FileDelete(A_Startup "\Polish Dictation.lnk")
        if (enabled) {
            ; The installed app starts itself; from source AutoHotkey starts the script.
            if A_IsCompiled
                FileCreateShortcut(A_ScriptFullPath, shortcutPath, A_ScriptDir)
            else
                FileCreateShortcut(A_AhkPath, shortcutPath, A_ScriptDir, '"' A_ScriptFullPath '"')
        } else if (FileExist(shortcutPath)) {
            FileDelete(shortcutPath)
        }
    } catch as err {
        LogErrorLine(err.Message)
        ButtonSetState("error")
    }
}

; Flip the Start with Windows setting, save it, and apply the shortcut.
ToggleStartWithWindows() {
    newEnabled := !LoadAppConfig().startWithWindows
    try SetIniValue(ScriptPath("config.ini"), "General", "StartWithWindows", newEnabled ? "1" : "0")
    catch as err {
        LogErrorLine(err.Message)
        ButtonSetState("error")
        return
    }
    ApplyStartWithWindows(newEnabled)
}

; Save a provider choice to config.ini.
SwitchProvider(provider) {
    try {
        SetIniValue(ScriptPath("config.ini"), "General", "Provider", provider)
    } catch as err {
        LogErrorLine("Could not save provider setting: " err.Message)
        ButtonSetState("error")
    }
}

; Append one UTF-8 JSON line with the cleanup details to history.jsonl.
AppendHistory(provider, model, before, after, appName := "", typed := false) {
    DirCreate(ScriptPath("data"))
    ; Build one JSON line with escaped text fields and a readable time.
    line := '{"time":"' AiJsonEscape(FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss")) '","provider":"' AiJsonEscape(provider) '","model":"' AiJsonEscape(model) '","before":"' AiJsonEscape(before) '","after":"' AiJsonEscape(after) '"' (appName == "" ? "" : ',"app":"' AiJsonEscape(appName) '"') (typed ? ',"typed":1' : "") '}' "`n"
    ; Add to the Home page totals first, so a first-time build from history does not count this line twice.
    ; Typed text that was only tidied (Ctrl+Alt+H) was not spoken, so it is left out.
    if !typed {
        title := ""
        try title := WinGetTitle("A")
        try TallyEdit(UserDir(A_ScriptDir), (t) => TallyAdd(t, A_Now, before, after, appName, title, gUsedStyle))
    }
    ; The dashboard rewrites this file too, so add the line under the shared lock.
    FileLock(AppendLine.Bind(ScriptPath("data\history.jsonl"), line))
}

; Add one line at the end of a UTF-8 file.
AppendLine(path, line) {
    FileAppend(line, path, "UTF-8-RAW")
}

; Delete history lines older than KeepDays; unreadable lines are kept and fixes.jsonl is never touched.
PruneHistory(*) {
    static done := ""
    ; Never let a pruning problem stop the tool.
    try {
        keepDays := LoadAppConfig().keepDays
        ; Once a day is enough, and again when the number of days is changed.
        today := SubStr(A_Now, 1, 8) "/" keepDays
        if (today == done)
            return
        if (keepDays > 0 && FileExist(ScriptPath("data\history.jsonl")))
            FileLock(PruneFile.Bind(ScriptPath("data\history.jsonl"), keepDays))
        ; Program names in the totals follow the same Keep for days.
        if (keepDays > 0)
            try TallyEdit(UserDir(A_ScriptDir), (t) => TallyPruneNames(keepDays, t))
        done := today
    } catch {
    }
}

; Rewrite the history file without the old lines.
PruneFile(path, keepDays) {
    historyText := ReadUtf8(path)
    if (Trim(historyText, " `t`r`n") == "")
        return
    ; The oldest time to keep, in the same text form as the history entries.
    cutoffText := FormatTime(DateAdd(A_Now, -keepDays, "Days"), "yyyy-MM-dd HH:mm:ss")
    keptText := ""
    droppedCount := 0
    for line in IniLines(historyText) {
        if (Trim(line, " `t") == "")
            continue
        ; Keep a line unless it parses and its time is older than the cutoff.
        ; Only the time at the start of the line is read; unpacking whole entries froze the app.
        keepLine := true
        if (RegExMatch(line, '^\{"time":"(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)"', &stamped) && StrCompare(stamped[1], cutoffText) < 0)
            keepLine := false
        if (keepLine)
            keptText .= line "`n"
        else
            droppedCount += 1
    }
    ; Rewrite only when something is actually old enough to remove.
    if (droppedCount > 0)
        SafeWriteUtf8(path, keptText)
}

; Build a full path inside the user's own folder.
ScriptPath(relative) {
    return DataPath(UserDir(A_ScriptDir), relative)
}
