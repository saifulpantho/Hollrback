; Built by Saiful Pantho
; AI and keys page: saves, key storage, model lists and connection tests.
global gCancelRequest := false
; Handle one ai| message from the page.
AiMessage(text) {
    AiEnsureDefaults()
    parts := StrSplit(text, "|")
    action := parts.Length >= 2 ? parts[2] : ""
    n := parts.Length
    id := n >= 3 ? StrLower(parts[3]) : ""
    ; Dispatch by action word; each branch checks its own field count.
    if (action == "ready") {
        AiSendState()
        ; Look for a local model server once, after the page has its settings.
        SetTimer(AiFindLocal, -200)
    } else if (action == "showkey" && n == 3)
        AiShowKey(id)
    else if (action == "rename" && n == 4)
        AiRename(id, Trim(parts[4], " `t"))
    else if (InStr("|provider|backup|skip|", "|" action "|") && n == 3)
        AiSaveGeneral(action, parts[3])
    else if (InStr("|speechmodel|speechfallback|", "|" action "|") && n == 3)
        AiSaveModelValue("speech", action == "speechmodel" ? "Model" : "FallbackModel", parts[3])
    else if (action == "service" && n == 3)
        AiSaveListenService(id)
    else if (action == "servicemodel" && n == 3)
        AiSaveModelValue("speech", "ServiceModel", parts[3])
    else if (action == "model" && n == 4)
        AiSaveModelValue(StrLower(parts[3]), "Model", parts[4])
    else if (action == "backupmodel" && n == 3)
        AiSaveBackupModel(Trim(parts[3]))
    else if (action == "key")
        AiSaveKey(text)
    else if (InStr("|models|test|", "|" action "|") && n == 3 && (id == "speech" || AiIsServiceId(id)))
        SetTimer(action == "models" ? AiFetchModels.Bind(id) : AiTestService.Bind(id), -1)
    else if (action == "add")
        AiAddService(text)
    else if (action == "delete" && n == 3)
        AiDeleteService(id)
    else if (action == "reset" && n == 3)
        AiResetCard(parts[3])
    else
        SendToast("That request was not understood.")
}
; Send the AI state to the page.
AiSendState() {
    settings := ReadIni(configPath)
    general := AiSection(settings, "general")
    speech := AiSection(settings, "speech")
    ; Built-in services, then custom ones; only services with an address are listed.
    ids := ["local", "laptop", "cloud", "google"]
    for sectionName, sectionMap in settings
        if (SubStr(sectionName, 1, 4) == "svc_")
            ids.Push(sectionName)
    services := ""
    for id in ids {
        section := AiSection(settings, id)
        if (!ServiceSetUp(appDir, id, section))
            continue
        name := GetIniValue(section, "name", AiBuiltinName(id) != "" ? AiBuiltinName(id) : id)
        key := GetApiKey(appDir, id, section)
        ; A key that is not in Credential Manager came from a Windows environment setting.
        fromEnv := key != "" && !IsObject(CredRead(KeyName(id, section)))
        ; Only the last four characters are ever sent, and only for a long key.
        tail := StrLen(key) >= 8 ? SubStr(key, -4) : ""
        services .= (services == "" ? "" : ",") '{"id":"' AiJsonEscape(id) '","name":"' AiJsonEscape(name) '","model":"' AiJsonEscape(GetIniValue(section, "model", "")) '","url":"' AiJsonEscape(GetIniValue(section, "url", "")) '","hasKey":' (key != "" ? "true" : "false") ',"tail":"' AiJsonEscape(tail) '","env":"' AiJsonEscape(fromEnv ? GetIniValue(section, "keyenv", "") : "") '","canListen":' (CanListen(id, section) ? "true" : "false") '}'
    }
    presets := ""
    for row in AiPresetRows()
        presets .= (presets == "" ? "" : ",") '{"id":"' row[1] '","name":"' AiJsonEscape(row[1] == "localpc" ? "Local model on this PC" : (row[1] == "google" ? "Google Gemini (free key, listens and tidies)" : (row[2] == "" ? "Other (any OpenAI-style address)" : row[2]))) '","defaultName":"' AiJsonEscape(row[2]) '","url":"' AiJsonEscape(row[3]) '"}'
    ; This message never holds a whole key; Show sends one separately.
    core.PostWebMessageAsJson('{"type":"ai","provider":"' AiJsonEscape(GetIniValue(general, "provider", "google")) '","backup":"' AiJsonEscape(GetIniValue(general, "backup", "")) '","backupModel":"' AiJsonEscape(GetIniValue(general, "backupmodel", "")) '","skip":"' (GetIniValue(general, "skiptidy", "0") == "1" ? "1" : "0") '","speech":{"service":"' AiJsonEscape(GetIniValue(speech, "service", "")) '","serviceModel":"' AiJsonEscape(GetIniValue(speech, "servicemodel", "")) '","model":"' AiJsonEscape(GetIniValue(speech, "model", "")) '","fallback":"' AiJsonEscape(GetIniValue(speech, "fallbackmodel", "")) '","hasKey":' (GetApiKey(appDir, "speech", speech) != "" ? "true" : "false") '},"services":[' services '],"presets":[' presets ']}')
}
; Return the parsed section map for an id, or an empty map when it is missing.
AiSection(settings, id) {
    return settings.Has(StrLower(id)) ? settings[StrLower(id)] : Map()
}
; Return the display name of a built-in service, or "" for any other id.
AiBuiltinName(id) {
    names := Map("local", "Local model (this PC)", "laptop", "LM Studio", "cloud", "Cloud", "google", "Google Gemini")
    return names.Has(id) ? names[id] : ""
}
; True when an id is a built-in service or an existing custom service.
AiIsServiceId(id) {
    id := StrLower(id)
    return AiBuiltinName(id) != "" || (SubStr(id, 1, 4) == "svc_" && ReadIni(configPath).Has(id))
}
; Write several config values in order; false when any write fails.
AiWriteAll(pairs) {
    for pair in pairs
        try SetIniValue(configPath, pair[1], pair[2], pair[3])
        catch
            return false
    return true
}
; Report a save: the Saved toast and the new state, or a refusal toast.
AiFinish(ok) {
    if (!ok)
        return SendToast("Could not save that.")
    SendToast("Saved")
    AiSendState()
}
; Save a model name for a service or the speech service after checking it.
AiSaveModelValue(id, key, model) {
    if (id != "speech" && !AiIsServiceId(id))
        return SendToast("That service does not exist.")
    if (!RegExMatch(model, "^[A-Za-z0-9._\-:/@+]{1,120}$"))
        return SendToast("That model name is not allowed.")
    AiFinish(AiWriteAll([[id, key, model]]))
}
; Choose who turns speech into text: Google, or a saved service with its own address.
AiSaveListenService(id) {
    if (id != "google" && !AiIsServiceId(id))
        return SendToast("That service does not exist.")
    service := id == "google" ? "" : id
    changes := [["speech", "Service", service]]
    if (service != GetIniValue(AiSection(ReadIni(configPath), "speech"), "service", ""))
        changes.Push(["speech", "ServiceModel", ""])
    AiFinish(AiWriteAll(changes))
}
; Save provider, backup or skip after checking the value.
AiSaveGeneral(action, value) {
    value := StrLower(value)
    keyName := action == "skip" ? "SkipTidy" : (action == "provider" ? "Provider" : "Backup")
    if (action == "skip" && value != "0" && value != "1")
        return SendToast("Could not save that setting.")
    if (action != "skip" && (action == "provider" || value != "") && !AiIsServiceId(value))
        return SendToast("That service does not exist.")
    changes := [["General", keyName, value]]
    settings := ReadIni(configPath)
    general := AiSection(settings, "general")
    ; A new backup service starts with its own model.
    if (action == "backup")
        changes.Push(["General", "BackupModel", ""])
    ; A service can only back itself up with a different model, otherwise that choice is cleared.
    if (action == "provider" && StrLower(GetIniValue(general, "backup", "")) == value) {
        model := GetIniValue(general, "backupmodel", "")
        if (model == "" || model == GetIniValue(AiSection(settings, value), "model", ""))
            changes.Push(["General", "Backup", ""], ["General", "BackupModel", ""])
    }
    AiFinish(AiWriteAll(changes))
}
; Save the model the backup uses, which must differ when the backup is the main service.
AiSaveBackupModel(model) {
    if (!RegExMatch(model, "^[A-Za-z0-9._\-:/@+]{1,120}$"))
        return SendToast("That model name is not allowed.")
    settings := ReadIni(configPath)
    general := AiSection(settings, "general")
    provider := StrLower(GetIniValue(general, "provider", "google"))
    if (StrLower(GetIniValue(general, "backup", "")) == provider && model == GetIniValue(AiSection(settings, provider), "model", ""))
        return SendToast("Pick a model that differs from the main one.")
    AiFinish(AiWriteAll([["General", "BackupModel", model]]))
}
; Store a key for a service or the speech service; the key is never sent back to the page.
AiSaveKey(text) {
    parts := StrSplit(text, "|", , 4)
    if (parts.Length != 4)
        return SendToast("Could not save the key.")
    id := StrLower(parts[3])
    key := Trim(parts[4], " `t")
    if (id != "speech" && !AiIsServiceId(id))
        return SendToast("That service does not exist.")
    if (StrLen(key) < 1 || StrLen(key) > 400 || InStr(key, "`n") || InStr(key, "`r"))
        return SendToast("A key must be one line of 1 to 400 characters.")
    ok := false
    try ok := SetApiKey(id, AiSection(ReadIni(configPath), id), key)
    AiFinish(ok)
}
; Send one stored key to the page, only when the user presses Show.
AiShowKey(id) {
    if (!AiIsServiceId(id))
        return SendToast("That service does not exist.")
    cred := CredRead(KeyName(id, AiSection(ReadIni(configPath), id)))
    if (!IsObject(cred))
        return SendToast("No saved key to show.")
    core.PostWebMessageAsJson('{"type":"keyvalue","id":"' AiJsonEscape(id) '","key":"' AiJsonEscape(cred.value) '"}')
}
; Give a service the name the user wants to see.
AiRename(id, name) {
    if (!AiIsServiceId(id))
        return SendToast("That service does not exist.")
    if (!AiValidName(name))
        return SendToast("The name must be 1 to 60 characters with a letter or digit. Do not use the | or `; symbols.")
    AiFinish(AiWriteAll([[id, "Name", name]]))
}
; Move tidying, backup and listening off services that are no longer set up; returns words naming any new service.
; wasLocal: the removed service ran on this PC, so another one on this PC is preferred.
AiRepointChoices(wasLocal := false) {
    settings := ReadIni(configPath)
    ready := Map(), first := "", firstLocal := "", firstListener := "", localListener := ""
    for id, section in settings {
        if (!(AiBuiltinName(id) != "" || SubStr(id, 1, 4) == "svc_") || !ServiceSetUp(appDir, id, section))
            continue
        ready[id] := true
        here := IsLocalUrl(GetIniValue(section, "url", ""))
        if (first == "")
            first := id
        if (here && firstLocal == "")
            firstLocal := id
        if (CanListen(id, section)) {
            if (firstListener == "")
                firstListener := id
            if (here && localListener == "")
                localListener := id
        }
    }
    note := ""
    general := AiSection(settings, "general")
    provider := StrLower(GetIniValue(general, "provider", "google"))
    if (!ready.Has(provider)) {
        ; The only tidying model on this PC was removed: tidying turns off instead of moving to an online service.
        if (wasLocal && firstLocal == "") {
            AiWriteAll([["General", "SkipTidy", "1"], ["General", "Provider", "none"]])
            note .= " Tidying is now off, because no other model on this PC is set up. Choose a service under AI and keys if you want tidying again."
        } else {
            provider := wasLocal && firstLocal != "" ? firstLocal : first == "" ? "none" : first
            AiWriteAll([["General", "Provider", provider]])
            if (ready.Has(provider))
                note .= " Tidying now uses " AiName(settings, provider) "."
        }
    }
    backup := StrLower(GetIniValue(general, "backup", ""))
    backupModel := GetIniValue(general, "backupmodel", "")
    same := backup == provider && (backupModel == "" || backupModel == GetIniValue(AiSection(settings, provider), "model", ""))
    if (backup != "" && (!ready.Has(backup) || same))
        AiWriteAll([["General", "Backup", ""], ["General", "BackupModel", ""]])
    listen := StrLower(GetIniValue(AiSection(settings, "speech"), "service", ""))
    listen := listen == "" ? "google" : listen
    if (!ready.Has(listen) || !CanListen(listen, AiSection(settings, listen))) {
        off := listen == "none"
        chosen := (wasLocal || off) && localListener != "" ? localListener : firstListener
        ; Listening on this PC never moves online by itself: it stops, and the question is asked.
        online := (wasLocal || off) && localListener == ""
        ; Listening that is already off stays off, with no message.
        if (off && online)
            return note
        AiWriteAll([["speech", "Service", online ? "none" : chosen == "google" ? "" : chosen], ["speech", "ServiceModel", ""]])
        if (online) {
            note .= " Listening is off until you choose a service."
            if (chosen != "")
                SetTimer(AiAskOnline.Bind(chosen, AiName(settings, chosen)), -50)
        } else if (chosen != "")
            note .= " Listening now uses " AiName(settings, chosen) "."
    }
    return note
}
; Ask before the user's voice may be sent to an online service instead of staying on this PC.
AiAskOnline(id, name) {
    dashGui.Opt("+OwnDialogs")
    if (MsgBox("The service that listened on this PC was removed.`n`nUse " name " instead? Your voice would be sent online.", "Hollrback", "YesNo Icon! Default2") = "Yes")
        AiFinish(AiWriteAll([["speech", "Service", id == "google" ? "" : id]]))
}
; The name of a service as the user sees it.
AiName(settings, id) {
    return GetIniValue(AiSection(settings, id), "name", AiBuiltinName(id) != "" ? AiBuiltinName(id) : id)
}
; Offer to add a local model server that is running but not yet listed.
AiFindLocal() {
    settings := ReadIni(configPath)
    for server in [["LM Studio", "1234"], ["Ollama", "11434"], ["Local server", "8080"]] {
        known := false
        for name, section in settings
            if (InStr(GetIniValue(section, "url", ""), ":" server[2] "/") && ServiceSetUp(appDir, name, section))
                known := true
        if (known)
            continue
        ; Only a server that answers with a model list is offered as an AI.
        address := "http://127.0.0.1:" server[2] "/v1/"
        reply := AiHttpGet(address "models", "", false)
        parsed := ""
        if (reply.ok)
            try parsed := JpParse(reply.text)
        if ((parsed is Map) && ((parsed.Has("data") && parsed["data"] is Array) || (parsed.Has("models") && parsed["models"] is Array))) {
            core.PostWebMessageAsJson('{"type":"local","name":"' server[1] '","url":"' address 'chat/completions"}')
            return
        }
    }
}
; Put one card of the page back to its defaults.
; Put one card of the page back to its defaults; a card never points at Google without a saved key.
AiResetCard(card) {
    ; Tidying uses Google only when a Google key is saved; otherwise the chosen service is kept.
    if (card == "tidy") {
        if (GetApiKey(appDir, "google", AiSection(ReadIni(configPath), "google")) == "") {
            SendToast("Save a Google key first. The tidying service was kept.")
            AiFinish(AiWriteAll([["General", "Backup", ""], ["General", "BackupModel", ""], ["General", "SkipTidy", "0"]]))
            return
        }
        AiFinish(AiWriteAll([["General", "Provider", "google"], ["General", "Backup", ""], ["General", "BackupModel", ""], ["General", "SkipTidy", "0"]]))
    ; Listening uses Google only when a speech key is saved; otherwise the chosen service is kept.
    } else if (card == "listen") {
        if (GetApiKey(appDir, "speech", AiSection(ReadIni(configPath), "speech")) == "") {
            SendToast("Save a Google key first. The listening service was kept.")
            AiFinish(AiWriteAll([["speech", "Model", "gemini-transcribe-1"], ["speech", "FallbackModel", "gemini-3.5-flash-lite"]]))
            return
        }
        AiFinish(AiWriteAll([["speech", "Service", ""], ["speech", "Model", "gemini-transcribe-1"], ["speech", "FallbackModel", "gemini-3.5-flash-lite"]]))
    } else
        SendToast("Could not reset that card.")
}
; Add the default google and speech sections when config.ini is not empty and lacks them.
AiEnsureDefaults() {
    text := ""
    try text := ReadUtf8(configPath)
    if (Trim(text, " `t`r`n") == "")
        return
    settings := ReadIni(configPath)
    if (!settings.Has("google"))
        AiWriteAll([["google", "Url", "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"], ["google", "Model", "gemini-3.5-flash-lite"], ["google", "KeyFile", "data\gemini.key"], ["google", "DisableThinking", "0"]])
    if (!settings.Has("speech"))
        AiWriteAll([["speech", "Url", "https://generativelanguage.googleapis.com/v1beta/models/"], ["speech", "Model", "gemini-transcribe-1"], ["speech", "FallbackModel", "gemini-3.5-flash-lite"], ["speech", "KeyFile", "data\gemini.key"]])
}
; The presets offered when adding a service: id, name and address.
AiPresetRows() {
    return [["localpc", "LM Studio", "http://127.0.0.1:1234/v1/chat/completions"], ["google", "Google Gemini", "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"], ["openai", "OpenAI", "https://api.openai.com/v1/chat/completions"], ["anthropic", "Anthropic", "https://api.anthropic.com/v1/chat/completions"], ["groq", "Groq", "https://api.groq.com/openai/v1/chat/completions"], ["deepseek", "DeepSeek", "https://api.deepseek.com/v1/chat/completions"], ["mistral", "Mistral", "https://api.mistral.ai/v1/chat/completions"], ["openrouter", "OpenRouter", "https://openrouter.ai/api/v1/chat/completions"], ["other", "", ""]]
}
; True when a service name is 1 to 60 characters with a letter or digit and no separators.
AiValidName(name) {
    if (StrLen(name) < 1 || StrLen(name) > 60 || InStr(name, "|") || InStr(name, "`n") || InStr(name, "`r") || InStr(name, " `;") || InStr(name, " #"))
        return false
    return RegExMatch(name, "[\p{L}\p{N}]") > 0
}
; Tidy a chat address; returns "" when it is not allowed (https, or http for 127.0.0.1 or localhost).
AiNormalUrl(url) {
    url := RTrim(url, "/")
    if (SubStr(url, -3) == "/v1")
        url .= "/chat/completions"
    if (RegExMatch(url, "\s") || SubStr(url, -17) != "/chat/completions")
        return ""
    return (RegExMatch(url, "^https://[^/]+/") || RegExMatch(url, "i)^http://(127\.0\.0\.1|localhost)(:\d+)?/")) ? url : ""
}
; Add a custom service from the add form; the key is optional.
AiAddService(text) {
    parts := StrSplit(text, "|", , 7)
    row := ""
    if (parts.Length == 7)
        for item in AiPresetRows()
            if (item[1] == parts[3])
                row := item
    if (!IsObject(row))
        return SendToast("Could not add the service: pick a service type.")
    ; A blank name or address takes the preset value.
    name := Trim(parts[4], " `t")
    url := Trim(parts[5], " `t")
    listens := parts[6] == "1"
    key := Trim(parts[7], " `t")
    ; An online service needs its key to be added.
    if (key == "" && parts[3] != "other" && parts[3] != "localpc")
        return SendToast("Paste a key to add this service.")
    ; Google already has its place in the settings, so only its key is stored.
    if (parts[3] == "google") {
        ok := false
        if (StrLen(key) <= 400)
            try ok := SetApiKey("google", AiSection(ReadIni(configPath), "google"), key)
        if (ok)
            AiRepointChoices()
        AiFinish(ok)
        if (ok)
            SetTimer(AiFetchModels.Bind("google"), -1)
        return
    }
    name := parts[3] != "other" && name == "" ? row[2] : name
    url := AiNormalUrl(parts[3] != "other" && url == "" ? row[3] : url)
    ; The id is svc_ plus the name in lower case, other characters as dashes, 40 characters at most.
    slug := Trim(SubStr(Trim(RegExReplace(StrLower(name), "[^a-z0-9]+", "-"), "-"), 1, 40), "-")
    id := "svc_" slug
    if (!AiValidName(name))
        return SendToast("The name must be 1 to 60 characters with a letter or digit. Do not use the | or `; symbols.")
    if (url == "")
        return SendToast("The address must be https, or http for 127.0.0.1 or localhost, and end with /chat/completions.")
    if (key != "" && (StrLen(key) > 400 || InStr(key, "`n") || InStr(key, "`r")))
        return SendToast("A key must be one line of up to 400 characters.")
    ; Only English letters and digits make the id, so other letters are refused with the rule spelled out.
    if (slug == "")
        return SendToast("Use English letters a to z or digits 0 to 9 in the name, for example: My service 2. Other letters are not allowed yet.")
    if (ReadIni(configPath).Has(id))
        return SendToast("That name is already used. Pick another name.")
    ; A local server without a key must not be treated as missing one.
    keyFile := key == "" && RegExMatch(url, "i)^http://") ? "" : "data\" id ".key"
    pairs := [[id, "Name", name], [id, "Url", url], [id, "Model", ""], [id, "KeyFile", keyFile], [id, "KeyEnv", ""], [id, "DisableThinking", "0"]]
    ; Your own and local services are marked with what you chose; known providers need no mark.
    if (parts[3] == "other" || parts[3] == "localpc")
        pairs.Push([id, "CanListen", listens ? "1" : "0"])
    if (!AiWriteAll(pairs))
        return SendToast("Could not add the service.")
    ; Store the key when one was given, then fetch the model list in the background.
    ok := key == ""
    if (key != "")
        try ok := SetApiKey(id, AiSection(ReadIni(configPath), id), key)
    AiRepointChoices()
    AiFinish(ok)
    if (!ok)
        SendToast("The service was added, but its key could not be saved.")
    SetTimer(AiFetchModels.Bind(id), -1)
}
; Remove a service and its key; Google keeps its settings lines and only loses the key.
AiDeleteService(id) {
    settings := ReadIni(configPath)
    if (!AiIsServiceId(id) || !settings.Has(id))
        return SendToast("That service does not exist.")
    section := settings[id]
    name := KeyName(id, section)
    wasLocal := IsLocalUrl(GetIniValue(section, "url", ""))
    paths := KeyFilePaths(appDir, section)
    if (id != "google") {
        try IniRemoveSection(configPath, id)
        catch
            return SendToast("Could not remove the service.")
    }
    CredDelete(name)
    ; An old key file would bring the key back, so it goes too.
    for path in paths
        try FileDelete(path)
    SendToast("Removed." AiRepointChoices(wasLocal))
    AiSendState()
}
; Fetch a service's model names and send them to the page.
AiFetchModels(id) {
    listed := AiRequestModels(id)
    items := ""
    for name in listed.models
        items .= (A_Index > 1 ? "," : "") '"' AiJsonEscape(name) '"'
    core.PostWebMessageAsJson('{"type":"models","id":"' AiJsonEscape(id) '","models":[' items '],"error":"' AiJsonEscape(listed.problem) '"}')
}
; Get the model names of a service; Google's list is used for google and speech.
AiRequestModels(id) {
    section := AiSection(ReadIni(configPath), id)
    key := GetApiKey(appDir, id, section)
    url := GetIniValue(section, "url", "")
    ; Google's own list is used only while the address still points at Google.
    isGoogle := (id == "google" || id == "speech") && (url == "" || InStr(url, "https://generativelanguage.googleapis.com/") == 1)
    ; A speech address of your own lists its models one level up.
    if (id == "speech" && !isGoogle)
        url := RTrim(url, "/") "/chat/completions"
    if (!isGoogle && SubStr(url, -17) != "/chat/completions")
        return {ok: false, models: [], problem: "This service has no address yet."}
    address := isGoogle ? "https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000" : SubStr(url, 1, StrLen(url) - 17) "/models"
    ; The reply is read only after a success.
    reply := AiHttpGet(address, key, isGoogle)
    if (!reply.ok)
        return {ok: false, models: [], problem: reply.problem}
    parsed := ""
    try parsed := JpParse(reply.text)
    names := AiModelNames(parsed, isGoogle)
    if (names.Length == 0)
        return {ok: false, models: [], problem: "The service listed no models."}
    return {ok: true, models: names, problem: ""}
}
; Send one GET request that does not follow redirects; returns {ok, text, problem}.
AiHttpGet(address, key, isGoogle) {
    try {
        request := ComObject("WinHttp.WinHttpRequest.5.1")
        if !IsLocalUrl(address)
            HttpUseProxy(request)
        request.Open("GET", address, true)
        request.Option[6] := false
        request.SetTimeouts(8000, 8000, 8000, 8000)
        request.SetRequestHeader("Accept", "application/json")
        ; Put the key in the header that the service expects.
        if (key != "" && isGoogle)
            request.SetRequestHeader("x-goog-api-key", key)
        else if (key != "" && InStr(address, "://api.anthropic.com/")) {
            request.SetRequestHeader("x-api-key", key)
            request.SetRequestHeader("anthropic-version", "2023-06-01")
        } else if (key != "")
            request.SetRequestHeader("Authorization", "Bearer " key)
        request.Send()
        ; Wait in short steps so the window stays alive, with a hard limit.
        deadline := A_TickCount + 15000
        while (!request.WaitForResponse(0)) {
            Sleep(50)
            if (A_TickCount >= deadline) {
                request.Abort()
                return {ok: false, text: "", problem: "Could not reach the service."}
            }
        }
        if (request.Status < 200 || request.Status >= 300)
            return {ok: false, text: "", problem: AiTestProblem("HTTP " request.Status)}
        return {ok: true, text: request.ResponseText, problem: ""}
    } catch {
        return {ok: false, text: "", problem: "Could not reach the service."}
    }
}
; Read up to 1000 model names; Google lists keep only usable Gemini text models.
AiModelNames(parsed, isGoogle) {
    names := []
    if (!(parsed is Map))
        return names
    listKey := isGoogle ? "models" : (parsed.Has("data") ? "data" : "models")
    list := parsed.Has(listKey) ? parsed[listKey] : []
    if (!(list is Array))
        return names
    for item in list {
        if (names.Length >= 1000)
            break
        name := item is String ? item : (item is Map && item.Has("id") && item["id"] is String ? item["id"] : (item is Map && item.Has("name") && item["name"] is String ? item["name"] : ""))
        if (isGoogle) {
            name := RegExReplace(name, "^models/", "")
            methods := ""
            if (item is Map && item.Has("supportedGenerationMethods") && item["supportedGenerationMethods"] is Array)
                for method in item["supportedGenerationMethods"]
                    methods .= method "|"
            ok := InStr(methods, "generateContent|") && (SubStr(name, 1, 7) == "gemini-" || SubStr(name, 1, 6) == "gemma-")
            for word in ["tts", "image", "embedding", "live", "audio", "robotics", "computer", "banana"]
                if (InStr(name, word))
                    ok := false
            if (!ok)
                continue
        }
        if (name != "")
            names.Push(name)
    }
    return names
}
; Test one service in the background: the speech key lists models, a chat service gets one short request.
AiTestService(id) {
    global gCancelRequest
    gCancelRequest := false
    section := AiSection(ReadIni(configPath), id)
    url := GetIniValue(section, "url", "")
    model := GetIniValue(section, "model", "")
    ok := false
    problem := ""
    if (id == "speech") {
        listed := AiRequestModels("speech")
        ok := listed.ok
        problem := listed.problem
    } else if (url == "" || model == "") {
        problem := "Set an address and a model first."
    } else {
        reply := AiChat(url, model, GetApiKey(appDir, id, section), "Reply with the single word OK.", "Say OK", GetIniValue(section, "disablethinking", "0") == "1")
        ok := reply.ok
        problem := reply.ok ? "" : AiTestProblem(reply.error)
    }
    core.PostWebMessageAsJson('{"type":"test","id":"' AiJsonEscape(id) '","ok":"' (ok ? "1" : "0") '","error":"' AiJsonEscape(problem) '"}')
}
; Turn an HTTP failure message into plain words that never show a key.
AiTestProblem(message) {
    if (!RegExMatch(message, "^HTTP (\d{3})", &found))
        return "Could not reach the service."
    if (found[1] == "401" || found[1] == "403")
        return "The service did not accept the key."
    if (found[1] == "404")
        return "The address or model was not found."
    if (found[1] == "429" || found[1] == "503")
        return "The service is busy. Try again later."
    return "The service answered with an error."
}
