; Built by Saiful Pantho
; The first-run walkthrough in the dashboard: saves each answer to config.ini and each key to Windows Credential Manager.

; Route one walk| message from the walkthrough page to the right handler.
WalkMessage(text) {
    ; Split into at most seven fields, so a key keeps any text after its own separator.
    parts := StrSplit(text, "|", , 7)
    action := parts.Length >= 2 ? parts[2] : ""
    ; Each branch checks its own field count before it reads a field.
    if (action == "hear" && parts.Length == 3)
        WalkSaveHear(parts[3])
    else if (action == "savekey" && parts.Length == 4 && parts[3] == "google")
        WalkSaveGoogle(parts[4])
    else if (action == "savekey" && parts.Length == 7 && parts[3] == "other")
        WalkSaveOther(parts[4], parts[5], parts[6], parts[7])
    else if (action == "savekey" && parts.Length == 7 && parts[3] == "cleaner")
        WalkSaveOther(parts[4], parts[5], parts[6], parts[7], false)
    else if (action == "tidy" && parts.Length >= 3 && parts.Length <= 5)
        WalkSaveTidy(parts[3], parts.Length >= 4 ? parts[4] : "", parts.Length == 5 ? parts[5] : "")
    else if (action == "savelocal" && parts.Length == 4)
        WalkSaveLocal(parts[3], parts[4])
    else if (action == "testspeech" && parts.Length == 4 && parts[3] == "google")
        WalkTestSpeech("google", "", "", parts[4])
    else if (action == "testspeech" && parts.Length == 6 && parts[3] == "other")
        WalkTestSpeech("other", parts[4], parts[5], parts[6])
    else if (action == "testtidy" && parts.Length == 4)
        WalkTestTidy(parts[3], parts[4])
    else if (action == "openkey" && parts.Length == 3 && parts[3] == "google")
        WalkOpenKeyPage()
    else if (action == "finish")
        ExitApp()
    else
        WalkReply("save", false, "That request was not understood.")
}

; Send one result back to the walkthrough page; only words and names go, never a key.
WalkReply(what, ok, text := "", id := "", name := "") {
    core.PostWebMessageAsJson('{"type":"result","what":"' what '","ok":' (ok ? "true" : "false") ',"text":"' AiJsonEscape(text) '","id":"' AiJsonEscape(id) '","name":"' AiJsonEscape(name) '"}')
}

; Save the hearing choice: Windows voice typing, or the cloud service that the speech settings name.
WalkSaveHear(kind) {
    if (kind != "windows" && kind != "cloud")
        return WalkReply("save", false, "That choice was not understood.")
    try SetIniValue(configPath, "General", "Dictation", kind)
    catch
        return WalkReply("save", false, "Could not save that setting.")
}

; Save the Google Gemini key, then make Gemini the service that listens.
WalkSaveGoogle(key) {
    key := Trim(key, " `t")
    if (StrLen(key) < 1 || StrLen(key) > 400 || InStr(key, "`n") || InStr(key, "`r"))
        return WalkReply("save", false, "A key must be one line of 1 to 400 characters.")
    ; The google section holds the key file name, so the key is stored under the same name the app reads.
    AiEnsureDefaults()
    ok := false
    try ok := SetApiKey("google", AiSection(ReadIni(configPath), "google"), key)
    if (!ok)
        return WalkReply("save", false, "Could not save the key.")
    if (!AiWriteAll([["speech", "Service", ""], ["speech", "ServiceModel", ""]]))
        return WalkReply("save", false, "Could not save that setting.")
    WalkReply("save", true, "", "google", "Google Gemini")
}

; Save your own online service and its key; model is the listening model when listens, else the cleanup model.
WalkSaveOther(name, address, model, key, listens := true) {
    ; Services this window made, so going Back may save the same name again.
    static made := Map()
    name := Trim(name, " `t")
    url := AiNormalUrl(Trim(address, " `t"))
    model := Trim(model, " `t")
    key := Trim(key, " `t")
    if (!AiValidName(name))
        return WalkReply("save", false, "The name must be 1 to 60 characters with a letter or digit. Do not use the | or `; symbols.")
    if (url == "")
        return WalkReply("save", false, "The address must be https, or http for 127.0.0.1 or localhost, and end with /chat/completions.")
    if (!RegExMatch(model, "^[A-Za-z0-9._\-:/@+]{1,120}$"))
        return WalkReply("save", false, "That model name is not allowed.")
    if (StrLen(key) < 1 || StrLen(key) > 400 || InStr(key, "`n") || InStr(key, "`r"))
        return WalkReply("save", false, "A key must be one line of 1 to 400 characters.")
    ; The id is svc_ plus the name in lower case, as the AI and keys page builds it.
    slug := Trim(SubStr(Trim(RegExReplace(StrLower(name), "[^a-z0-9]+", "-"), "-"), 1, 40), "-")
    id := "svc_" slug
    ; Only English letters and digits make the id, so other letters are refused with the rule spelled out.
    if (slug == "")
        return WalkReply("save", false, "Use English letters a to z or digits 0 to 9 in the name, for example: My service 2. Other letters are not allowed yet.")
    if (ReadIni(configPath).Has(id) && !made.Has(id))
        return WalkReply("save", false, "That name is already used. Pick another name.")
    ; Write the service first, since the key is tied to its address; the listener is set only when the key is saved.
    keyFile := "data\" id ".key"
    if (!AiWriteAll([[id, "Name", name], [id, "Url", url], [id, "Model", model], [id, "KeyFile", keyFile], [id, "KeyEnv", ""], [id, "DisableThinking", "0"], [id, "CanListen", listens ? "1" : "0"]]))
        return WalkReply("save", false, "Could not save the service.")
    ok := false
    try ok := SetApiKey(id, AiSection(ReadIni(configPath), id), key)
    if (!ok) {
        try IniRemoveSection(configPath, id)
        return WalkReply("save", false, "Could not save the key.")
    }
    made[id] := true
    ; A listening service also becomes the one that hears, with its own listening model.
    if (listens && !AiWriteAll([["speech", "Service", id], ["speech", "ServiceModel", model]]))
        return WalkReply("save", false, "Could not save that setting.")
    WalkReply("save", true, "", id, name)
}

; Save the tidying choice: none (words as heard), this PC's model (set up next), or an online service already added.
WalkSaveTidy(choice, id, model := "") {
    model := Trim(model, " `t")
    if (model != "" && !RegExMatch(model, "^[A-Za-z0-9._\-:/@+]{1,120}$"))
        return WalkReply("save", false, "That model name is not allowed.")
    if (choice == "none")
        pairs := [["General", "SkipTidy", "1"]]
    else if (choice == "local")
        pairs := [["General", "SkipTidy", "0"]]
    else if (choice == "online" && AiIsServiceId(id))
        pairs := [["General", "SkipTidy", "0"], ["General", "Provider", StrLower(id)]]
    else
        return WalkReply("save", false, "That choice was not understood.")
    ; Your own service tidies with the cleanup model, which may differ from the listening one.
    if (choice == "online" && model != "")
        pairs.Push([StrLower(id), "Model", model])
    if (!AiWriteAll(pairs))
        return WalkReply("save", false, "Could not save that setting.")
    WalkReply("save", true)
}

; Save the model on this PC as the tidying service; its address must point at this computer.
WalkSaveLocal(address, model) {
    url := AiNormalUrl(Trim(address, " `t"))
    model := Trim(model, " `t")
    if (url == "" || !IsLocalUrl(url))
        return WalkReply("save", false, "Use an address on this PC, such as http://localhost:1234/v1.")
    if (!RegExMatch(model, "^[A-Za-z0-9._\-:/@+]{1,120}$"))
        return WalkReply("save", false, "That model name is not allowed.")
    ; A local model has no key, so no key file is named; it is used for tidying only.
    id := "svc_local-model"
    if (!AiWriteAll([[id, "Name", "Local model"], [id, "Url", url], [id, "Model", model], [id, "KeyFile", ""], [id, "KeyEnv", ""], [id, "DisableThinking", "0"], [id, "CanListen", "0"], ["General", "Provider", id], ["General", "SkipTidy", "0"]]))
        return WalkReply("save", false, "Could not save the model.")
    WalkReply("save", true, "", id, "Local model")
}

; Start a four-second microphone test; the address is checked and tidied as Save does, before anything is recorded or sent.
WalkTestSpeech(kind, address, model, key) {
    key := Trim(key, " `t")
    if (key == "")
        return WalkReply("speech", false, "Paste the key first.")
    ; The listening address and model are worked out before the microphone starts.
    listenUrl := "", listenModel := ""
    if (kind == "google") {
        ; Google listens with the speech settings, which hold its address and model.
        speech := AiSection(ReadIni(configPath), "speech")
        listenUrl := GetIniValue(speech, "url", "https://generativelanguage.googleapis.com/v1beta/models/")
        listenModel := GetIniValue(speech, "model", "gemini-transcribe-1")
    } else {
        ; The chat address is checked exactly as Save checks it, including /v1 and http rules.
        url := AiNormalUrl(Trim(address, " `t"))
        if (url == "")
            return WalkReply("speech", false, "The address must be https, or http for 127.0.0.1 or localhost, and end with /chat/completions.")
        ; Another service listens at its transcription address, built from its chat address.
        listenUrl := RegExReplace(url, "/chat/completions$", "/audio/transcriptions")
        listenModel := Trim(model, " `t")
    }
    wav := DataPath(appDir, "data\walk-test.wav")
    SplitPath(wav, , &folder)
    try DirCreate(folder)
    started := VoiceStart()
    if (!started.ok) {
        VoiceCancel()
        return WalkReply("speech", false, "The microphone did not work.")
    }
    ; The four seconds run on a timer, so the window keeps answering while the microphone records.
    SetTimer(WalkFinishSpeech.Bind(kind, listenUrl, listenModel, key, wav), -4000)
}

; Stop the test recording, send it to the chosen service, and report what was heard.
WalkFinishSpeech(kind, listenUrl, listenModel, key, wav) {
    stopped := VoiceStop(wav)
    if (!stopped.ok) {
        try FileDelete(wav)
        return WalkReply("speech", false, "The microphone did not work.")
    }
    result := {ok: false, text: "", error: "Could not reach the service."}
    try {
        if (kind == "google")
            result := SendRecording((path) => VoiceTranscribe(path, listenUrl, listenModel, key, LanguageListenInstruction(appDir)), wav, listenUrl)
        else
            result := SendRecording((path) => VoiceTranscribeOpenAI(path, listenUrl, listenModel, key), wav, listenUrl)
    } catch {
        result := {ok: false, text: "", error: "Could not reach the service."}
    } finally {
        ; The test recording never stays on the disk.
        try FileDelete(wav)
    }
    if (!result.ok)
        return WalkReply("speech", false, WalkPlainError(result.error))
    WalkReply("speech", true, Trim(result.text, " `t`r`n"))
}

; Ask the local model to tidy one sample sentence, using the Clean preset, and report the answer.
WalkTestTidy(address, model) {
    url := AiNormalUrl(Trim(address, " `t"))
    model := Trim(model, " `t")
    if (url == "" || !IsLocalUrl(url))
        return WalkReply("tidy", false, "Use an address on this PC, such as http://localhost:1234/v1.")
    if (model == "")
        return WalkReply("tidy", false, "Type the model name first.")
    ai := {ok: false, text: "", error: "Could not reach the service."}
    try {
        promptText := PresetText(appDir, "clean")
        ai := TidyAsk(appDir, "clean", promptText, "um this is a quick test of hollrback", url, model, "", false)
    } catch {
        ai := {ok: false, text: "", error: "Could not read the instruction file."}
    }
    if (!ai.ok)
        return WalkReply("tidy", false, AiTestProblem(ai.error))
    WalkReply("tidy", true, Trim(ai.text, " `t`r`n"))
}

; Open the Google Gemini key page in the default browser; the address is fixed here, never taken from the page.
WalkOpenKeyPage() {
    try Run("https://aistudio.google.com/apikey")
}

; Turn a raw test error into one plain sentence; a key is never part of the text.
WalkPlainError(raw) {
    if (InStr(raw, "MCI "))
        return "The microphone did not work."
    if (RegExMatch(raw, "^HTTP \d"))
        return AiTestProblem(raw)
    if (InStr(raw, "blocked"))
        return "The service refused this recording."
    return "Could not reach the service."
}

; Remove the test recording and stop any microphone use when the walkthrough window closes.
WalkCleanup(*) {
    try VoiceCancel()
    try FileDelete(DataPath(appDir, "data\walk-test.wav"))
    try FileDelete(DataPath(appDir, "data\walk-test.flac"))
}
