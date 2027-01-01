; Built by Saiful Pantho
; Writing styles page messages for the dashboard.

; Handle one "pe|..." message from the dashboard page.
EngineerMessage(text) {
    ; Only messages that start with pe| belong to this handler.
    if (SubStr(text, 1, 3) != "pe|")
        return
    ; Split on pipes; "new" carries JSON, so it gets two parts and the rest is kept.
    body := SubStr(text, 4)
    p := PeParts(body, SubStr(body, 1, 4) = "new|" ? 2 : RegExMatch(body, "^tryb?\|") ? 4 : 3)
    ; Run the command the page asked for, and say so plainly when a file cannot be used.
    try {
        switch StrLower(p[1]) {
            case "load": PeSendState()
            case "use": PeUse(p)
            case "save": PeSave(p)
            case "reset": PeReset(p)
            case "new": PeNew(p)
            case "delete": PeDelete(p)
            case "app": PeApp(p)
            case "restore": PeRestore(p)
            case "try": PeTry(p)
            case "tryb": PeTry(p, "b")
            case "order": PeOrder(p)
            case "export": SetTimer(PeExport, -10)
            case "import": SetTimer(PeImport, -10)
            case "apps": PeSendApps()
            case "fav": PeFavorite(p)
            case "cat": PeAddCategory(p)
            case "catren": PeRenameCategory(p)
            case "catdel": PeRemoveCategory(p)
            case "move": PeMove(p)
        }
    } catch {
        SendToast("Could not do that. A file may be open in another program.")
    }
}

; Split a pipe separated message into at most n parts; the last part keeps the rest.
PeParts(body, n) {
    out := []
    ; Cut at each pipe until only the last part is left.
    while (out.Length < n - 1) {
        i := InStr(body, "|")
        if (!i)
            break
        out.Push(SubStr(body, 1, i - 1))
        body := SubStr(body, i + 1)
    }
    out.Push(body)
    return out
}

; Read a preset id from message field i and stop with a toast when it does not exist.
PeId(p, i) {
    id := p.Length >= i ? Trim(p[i]) : ""
    if (id != "" && PresetExists(appDir, id))
        return id
    SendToast("Unknown style")
    return ""
}

; The display name of a preset, or its id when it is unknown.
PeName(id) {
    for item in PresetList(appDir)
        if (item.id = id)
            return item.name
    return id
}

; Make a lower case id "my_" plus up to 30 letters and digits from a name.
PeSlug(name) {
    slug := Trim(RegExReplace(StrLower(name), "[^a-z0-9]+", "_"), "_")
    if (slug = "")
        return ""
    return "my_" SubStr(slug, 1, 30)
}

; Send the whole Writing styles state to the page.
PeSendState() {
    SendJson(PeState())
}

; Make a preset the current style.
PeUse(p) {
    ; The id must exist before it can be used.
    id := PeId(p, 2)
    if (id = "")
        return
    SetIniValue(configPath, "General", "Style", id)
    SendToast(PeName(id) " is now in use")
    PeSendState()
}

; Save new text over a preset, keeping the old text as a version.
PeSave(p) {
    id := PeId(p, 2)
    if (id = "")
        return
    text := p.Length >= 3 ? p[3] : ""
    if (Trim(text) = "") {
        SendToast("Nothing to save")
        return
    }
    PeVersion(id, PresetText(appDir, id))
    PeWrite(id, text)
    SendToast("Saved")
    PeSendState()
}

; Put a built-in style back to its original text.
PeReset(p) {
    id := PeId(p, 2)
    if (id = "")
        return
    ; Only built-in presets can be reset.
    if (!PresetIsBuiltin(id)) {
        SendToast("Only built-in styles can be reset")
        return
    }
    PeVersion(id, PresetText(appDir, id))
    PeWrite(id, PresetDefault(id))
    SendToast("Reset")
    PeSendState()
}

; Make a new custom preset from a JSON object with a name and text.
PeNew(p) {
    ; The JSON must parse to an object.
    obj := ""
    if (p.Length >= 2)
        try obj := JpParse(p[2])
    if (!(obj is Map)) {
        SendToast("That style could not be saved")
        PeMade(false)
        return
    }
    ; The same checks as for an imported style.
    problem := PeCreate(Trim(obj.Has("name") ? String(obj["name"]) : ""), obj.Has("text") ? String(obj["text"]) : "", obj.Has("cat") ? String(obj["cat"]) : "")
    if (problem != "") {
        SendToast(problem)
        PeMade(false)
        return
    }
    try TallyFlag(appDir, "own", 1, true)
    SendToast("Created")
    PeSendState()
    PeMade(true)
}

; Tell the page whether the new style was made, so it only clears the form then.
PeMade(ok) {
    SendJson('{"type":"made","ok":"' (ok ? "1" : "0") '"}')
}

; Make one style of the user's own; returns "" when it was made, else why not.
PeCreate(name, text, cat) {
    ; The name must be short and on one line.
    if (name = "" || StrLen(name) > 40 || InStr(name, "`n") || InStr(name, "`r"))
        return "The name must be 1 to 40 characters on one line"
    if RegExMatch(name, "[\x00-\x1F\x7F]")
        return "The name has a hidden character in it. Type it again"
    ; These marks would be read as part of the settings file, not the name.
    if (InStr(name, " `;") || InStr(name, " #") || InStr(name, "|"))
        return "Do not use | in the name, or # or `; after a space"
    if (Trim(text) = "")
        return "Write the instructions first"
    ; The id must be new and the name must not repeat another one.
    id := PeSlug(name)
    if (id = "")
        return "Use English letters a to z and numbers 0 to 9 in the name, like Client emails"
    for item in PresetList(appDir)
        if (item.id = id || StrLower(item.name) = StrLower(name))
            return "That name is already taken"
    PeWrite(id, text)
    SetIniValue(configPath, "Presets", id, name)
    ; The category is kept only when it is one that exists.
    if (PeIsCategory(cat))
        SetIniValue(configPath, "PresetCategory", id, cat)
    return ""
}

; Remember a style's new place: right before or right after the one it was dropped on.
PeOrder(p) {
    drag := PeId(p, 2)
    rest := p.Length >= 3 ? StrSplit(p[3], "|") : []
    if (drag = "" || rest.Length != 2 || rest[1] = drag || !PresetExists(appDir, rest[1]))
        return
    order := ""
    for item in PresetList(appDir) {
        if (item.id = drag)
            continue
        if (item.id = rest[1])
            order .= rest[2] = "after" ? "," item.id "," drag : "," drag "," item.id
        else
            order .= "," item.id
    }
    SetIniValue(configPath, "StyleOrder", "Order", SubStr(order, 2))
    PeSendState()
}

; Save the user's own styles to a file they choose; settings, keys and history are never in it.
PeExport() {
    mine := []
    for item in PresetList(appDir)
        if (!item.builtin)
            mine.Push('{"name":"' AiJsonEscape(item.name) '","category":"' AiJsonEscape(item.cat) '","text":"' AiJsonEscape(PresetText(appDir, item.id)) '"}')
    if (!mine.Length) {
        SendToast("You have no styles of your own to export yet")
        return
    }
    dashGui.Opt("+OwnDialogs")
    path := FileSelect("S16", "my-hollrback-styles.json", "Export my styles", "Style files (*.json)")
    if (path = "")
        return
    if !RegExMatch(path, "i)\.json$")
        path .= ".json"
    try {
        SafeWriteUtf8(path, '{"hollrback_styles":1,"styles":[' PeJoin(mine, ",") ']}')
        try TallyFlag(appDir, "export", 1)
        SendToast("Exported " mine.Length (mine.Length = 1 ? " style" : " styles"))
    } catch {
        SendToast("The file could not be saved there")
    }
}

; Add the styles from an exported file; a name that is already used is skipped, never overwritten.
PeImport() {
    dashGui.Opt("+OwnDialogs")
    path := FileSelect(1, , "Import styles", "Style files (*.json)")
    if (path = "")
        return
    data := ""
    try {
        if (FileGetSize(path) <= 500000)
            data := JpParse(ReadUtf8(path))
    }
    if !(data is Map && data.Has("hollrback_styles") && data.Has("styles") && data["styles"] is Array) {
        SendToast("That is not a Hollrback styles file")
        return
    }
    added := 0, skipped := 0
    for style in data["styles"] {
        if (A_Index > 100 || !(style is Map)) {
            skipped += 1
            continue
        }
        ; One bad entry is skipped and the rest still come in.
        try {
            name := Trim(PeField(style, "name"))
            cat := PeField(style, "category")
            if (PeCreate(name, PeField(style, "text"), "") != "") {
                skipped += 1
                continue
            }
            added += 1
            ; A category that is not here yet is made only once its style was accepted.
            if (cat != "" && !PeIsCategory(cat))
                PeKeepCategory(cat)
            if PeIsCategory(cat)
                SetIniValue(configPath, "PresetCategory", PeSlug(name), cat)
        } catch {
            skipped += 1
        }
    }
    SendToast("Added " added (added = 1 ? " style" : " styles") (skipped ? ", skipped " skipped " already there or not usable" : ""))
    PeSendState()
}

; One value of an imported style as text; a list or object is refused.
PeField(style, key) {
    if !style.Has(key)
        return ""
    if IsObject(style[key])
        throw Error("Not text")
    return String(style[key])
}

; Make an imported category when its name is a good one; no message either way.
PeKeepCategory(name) {
    if (StrLen(name) > 24 || RegExMatch(name, "[|=\[\]\x00-\x1F\x7F]") || InStr(name, " `;") || InStr(name, " #") || !RegExMatch(name, "[\p{L}\p{N}]") || name = "Favorites" || name = "Mine")
        return
    ini := PeIni()
    Loop 99
        if (PeGet(ini, "categories", "c" A_Index, "") = "")
            return SetIniValue(configPath, "Categories", "c" A_Index, name)
}

; Delete a custom preset and everything that belongs to it.
PeDelete(p) {
    id := PeId(p, 2)
    if (id = "")
        return
    if (PresetIsBuiltin(id)) {
        SendToast("Built-in styles cannot be deleted")
        return
    }
    ; Remove the list line, the file and the versions.
    IniRemoveKey(configPath, "Presets", id)
    IniRemoveKey(configPath, "PresetCategory", id)
    IniRemoveKey(configPath, "Favorites", id)
    if (FileExist(PresetPath(appDir, id)))
        FileDelete(PresetPath(appDir, id))
    PeRemoveTree(appDir "\presets\versions\" id)
    ; Remove every app that used this preset.
    for exe, used in PeApps() {
        if (StrLower(used) = id)
            IniRemoveKey(configPath, "Apps", exe)
    }
    ; Fall back to clean when the deleted preset was in use.
    if (StrLower(PeGet(PeIni(), "general", "style", "clean")) = id)
        SetIniValue(configPath, "General", "Style", "clean")
    SendToast("Deleted")
    PeSendState()
}

; Bind a preset to an executable, or unbind it when the id is empty.
PeApp(p) {
    ; Add .exe when only the program name was typed, such as chrome.
    exe := PresetExeName(p.Length >= 2 ? Trim(p[2]) : "")
    ; The exe name must look like a file name ending in exe.
    if (!RegExMatch(exe, "i)^(?!\[)[A-Za-z0-9 _.+()\[\]\-]{1,60}\.exe$")) {
        SendToast("Name not allowed")
        return
    }
    exe := StrLower(exe)
    id := p.Length >= 3 ? Trim(p[3]) : ""
    if (id = "") {
        IniRemoveKey(configPath, "Apps", exe)
    } else {
        ; The preset must exist before it can be bound.
        if (!PresetExists(appDir, id)) {
            SendToast("Unknown style")
            return
        }
        SetIniValue(configPath, "Apps", exe, id)
    }
    SendToast("Saved")
    PeSendState()
}

; True when the name is one of the built-in or added categories, in the same letters.
PeIsCategory(name) {
    for list in [PresetCategories(), PresetOwnCategories(appDir)]
        for item in list
            if (item == name)
                return true
    return false
}

; Star a style, or take its star away.
PeFavorite(p) {
    id := PeId(p, 2)
    if (id = "")
        return
    if (PeGet(PeIni(), "favorites", id, "") = "1")
        IniRemoveKey(configPath, "Favorites", id)
    else
        SetIniValue(configPath, "Favorites", id, "1")
    PeSendState()
}

; True when the name can be a new category; otherwise says why. Own is the name being renamed, which may be kept.
PeCategoryOk(name, own := "") {
    ; Short, on one line, and free of marks the settings file or the message would misread.
    if (StrLen(name) < 1 || StrLen(name) > 24 || RegExMatch(name, "[|=\[\]\x00-\x1F\x7F]") || InStr(name, " `;") || InStr(name, " #") || !RegExMatch(name, "[\p{L}\p{N}]")) {
        SendToast("Use 1 to 24 characters for the category, with a letter or digit")
        return false
    }
    ; A name that a tab already has is refused.
    for list in [PresetCategories(), PresetOwnCategories(appDir), ["Favorites", "Mine"]]
        for item in list
            if (item = name && !(own != "" && item = own)) {
                SendToast("That category already exists")
                return false
            }
    return true
}

; Add a category of the user's own, as the next free line of [Categories].
PeAddCategory(p) {
    name := p.Length >= 2 ? Trim(p[2]) : ""
    if (!PeCategoryOk(name))
        return
    ini := PeIni()
    Loop 99 {
        if (PeGet(ini, "categories", "c" A_Index, "") = "") {
            SetIniValue(configPath, "Categories", "c" A_Index, name)
            SendToast("Category added")
            PeSendState()
            return
        }
    }
    SendToast("No room for another category")
}

; The [Categories] key of one of the user's own categories, or "" when there is no such one.
PeCategoryKey(name) {
    ini := PeIni()
    Loop 99 {
        if (PeGet(ini, "categories", "c" A_Index, "") == name)
            return "c" A_Index
    }
    return ""
}

; The ids of the saved styles that show under a category.
PeStylesIn(name) {
    ids := []
    ini := PeIni()
    if ini.Has("presetcategory")
        for id, cat in ini["presetcategory"]
            if (cat == name)
                ids.Push(id)
    return ids
}

; Give one of the user's own categories a new name; its styles come with it.
PeRenameCategory(p) {
    old := p.Length >= 2 ? p[2] : "", name := p.Length >= 3 ? Trim(p[3]) : ""
    key := PeCategoryKey(old)
    if (key = "" || !PeCategoryOk(name, old))
        return
    ; The styles are moved first, so none is left behind if the second write fails.
    for id in PeStylesIn(old)
        SetIniValue(configPath, "PresetCategory", id, name)
    SetIniValue(configPath, "Categories", key, name)
    SendToast("Category renamed")
    PeSendState()
}

; Remove one of the user's own categories; its styles are kept and show under Mine.
PeRemoveCategory(p) {
    name := p.Length >= 2 ? p[2] : ""
    key := PeCategoryKey(name)
    if (key = "")
        return
    for id in PeStylesIn(name)
        IniRemoveKey(configPath, "PresetCategory", id)
    IniRemoveKey(configPath, "Categories", key)
    SendToast("Category removed. Its styles are under Mine")
    PeSendState()
}

; Show a saved style under another category, or under Mine only when the category is empty.
PeMove(p) {
    id := PeId(p, 2)
    if (id = "" || PresetIsBuiltin(id))
        return
    cat := p.Length >= 3 ? p[3] : ""
    if (cat = "")
        IniRemoveKey(configPath, "PresetCategory", id)
    else if PeIsCategory(cat)
        SetIniValue(configPath, "PresetCategory", id, cat)
    else
        return
    SendToast("Moved")
    PeSendState()
}

; Send the list of programs with a visible titled window to the page.
PeSendApps() {
    items := []
    for name in PeOpenApps()
        items.Push('"' AiJsonEscape(name) '"')
    SendJson('{"type":"apps","list":[' PeJoin(items, ",") ']}')
}

; The program names of visible windows that have a title, sorted, without duplicates and without Hollrback's own programs.
PeOpenApps() {
    seen := Map()
    out := []
    ownPid := DllCall("GetCurrentProcessId")
    ownName := StrLower(A_ScriptName)
    for hwnd in WinGetList() {
        ; Skip any window that cannot be read, such as one that closes while we look.
        try {
            if (Trim(WinGetTitle("ahk_id " hwnd)) = "")
                continue
            if (WinGetPID("ahk_id " hwnd) = ownPid)
                continue
            name := StrLower(WinGetProcessName("ahk_id " hwnd))
        } catch {
            continue
        }
        ; Leave out Hollrback itself, the script runner and the WebView2 host.
        if (name = "" || name = ownName || name = "hollrback.exe" || SubStr(name, 1, 10) = "autohotkey" || name = "msedgewebview2.exe")
            continue
        seen[name] := true
        if (seen.Count >= 80)
            break
    }
    ; A Map hands its names back in alphabetical order, each once.
    for name in seen
        out.Push(name)
    return out
}

; Put an older version back as the current text.
PeRestore(p) {
    id := PeId(p, 2)
    if (id = "")
        return
    ; The stamp must be 14 digits and the version file must exist.
    stamp := p.Length >= 3 ? Trim(p[3]) : ""
    path := appDir "\presets\versions\" id "\" stamp ".txt"
    if (!RegExMatch(stamp, "^\d{14}$") || !FileExist(path)) {
        SendToast("Unknown version")
        return
    }
    ; Read the version before a new version can push it out of the list.
    old := ReadUtf8(path)
    PeVersion(id, PresetText(appDir, id))
    PeWrite(id, old)
    SendToast("Restored")
    PeSendState()
}

; Run a preset over a sample dictation on a timer and answer the page.
PeTry(p, slot := "a") {
    id := PeId(p, 2)
    if (id = "")
        return
    ; Each request carries a number, so the page can ignore an answer that arrives late.
    seq := p.Length >= 3 && IsInteger(p[3]) ? p[3] : "0"
    text := p.Length >= 4 ? p[4] : ""
    if (StrLen(text) > 2000) {
        PeTryReply("0", "", "Sample is too long", slot, seq)
        return
    }
    ; Read the service settings for the current provider.
    ini := PeIni()
    prov := StrLower(PeGet(ini, "general", "provider", "google"))
    url := PeGet(ini, prov, "url", "")
    if (url = "") {
        PeTryReply("0", "", "No service is set up yet", slot, seq)
        return
    }
    model := PeGet(ini, prov, "model", "")
    off := PeGet(ini, prov, "disablethinking", "0") = "1"
    key := GetApiKey(appDir, prov, ini.Has(prov) ? ini[prov] : Map())
    ; Do the network call on a timer so the page stays responsive.
    SetTimer(PeFinish.Bind(id, PresetText(appDir, id), text, url, model, key, off, slot, seq), -1)
}

; Tidy the sample exactly as a dictation would be, and send the answer or a plain error.
PeFinish(style, promptText, spoken, url, model, key, off, slot, seq) {
    r := TidyAsk(appDir, style, promptText, spoken, url, model, key, off)
    ; Plain words only; never show a key or a server reply.
    if (!r.ok) {
        ; Only a failed connection means the service was not reached; other failures mean it answered badly.
        msg := InStr(r.error, "Request failed") = 1 ? "Could not reach the service" : "The service answered, but the answer could not be used. Try again."
        PeTryReply("0", "", msg, slot, seq)
        return
    }
    PeTryReply("1", r.text, "", slot, seq)
}

; Send one try result to the page.
PeTryReply(ok, text, error, slot, seq) {
    SendJson('{"type":"try","seq":"' seq '","slot":"' slot '","ok":"' ok '","text":"' AiJsonEscape(text) '","error":"' AiJsonEscape(error) '"}')
}

; Build the whole state object as JSON.
PeState() {
    ; Every style carries its category, star, text and version history.
    items := [], ini := PeIni(), own := []
    for name in PresetOwnCategories(appDir)
        own.Push('"' AiJsonEscape(name) '"')
    for p in PresetList(appDir) {
        vers := []
        for v in PeVersions(p.id)
            vers.Push('{"stamp":"' AiJsonEscape(v.stamp) '","when":"' AiJsonEscape(v.label) '"}')
        items.Push('{"cat":"' AiJsonEscape(p.cat) '","fav":"' (PeGet(ini, "favorites", p.id, "") = "1" ? "1" : "0")
            . '","id":"' AiJsonEscape(p.id) '","name":"' AiJsonEscape(p.name) '","emoji":"' AiJsonEscape(p.emoji)
            . '","desc":"' AiJsonEscape(p.desc) '","builtin":"' (p.builtin ? "1" : "0")
            . '","text":"' AiJsonEscape(PresetText(appDir, p.id)) '","versions":[' PeJoin(vers, ",") ']}')
    }
    ; The app bindings come straight from the config file.
    binds := []
    for exe, id in PeApps()
        binds.Push('{"exe":"' AiJsonEscape(exe) '","id":"' AiJsonEscape(id) '"}')
    return '{"type":"pe","current":"' AiJsonEscape(PeGet(PeIni(), "general", "style", "clean"))
        . '","cats":[' PeJoin(own, ",") '],"presets":[' PeJoin(items, ",") '],"apps":[' PeJoin(binds, ",") ']}'
}

; Send one JSON text to the page through the WebView2 core.
SendJson(json) {
    core.PostWebMessageAsJson(json)
}

; Read the config file as a map of sections.
PeIni() {
    return ReadIni(configPath)
}

; Get one value from a config map with a fallback.
PeGet(m, sec, key, def) {
    if (!m.Has(sec))
        return def
    sectionMap := m[sec]
    return sectionMap.Has(key) ? sectionMap[key] : def
}

; The app bindings from the config file, as a map of exe to preset id.
PeApps() {
    ini := PeIni()
    return ini.Has("apps") ? ini["apps"] : Map()
}

; Write the instruction file of a preset, making the presets folder first.
PeWrite(id, text) {
    DirCreate(appDir "\presets")
    SafeWriteUtf8(PresetPath(appDir, id), text)
}

; Delete a whole folder when it exists.
PeRemoveTree(path) {
    if (DirExist(path))
        DirDelete(path, true)
}

; Save one old version of a preset under the current time.
PeVersion(id, text) {
    if (text = "")
        return
    dir := appDir "\presets\versions\" id
    DirCreate(dir)
    ; Use the next free second so two saves in one second never overwrite a version.
    stamp := FormatTime(A_Now, "yyyyMMddHHmmss")
    while FileExist(dir "\" stamp ".txt")
        stamp := FormatTime(DateAdd(stamp, 1, "Seconds"), "yyyyMMddHHmmss")
    SafeWriteUtf8(dir "\" stamp ".txt", text)
    PeTrimVersions(id)
}

; The version file names of a preset, newest first.
PeFileList(id) {
    dir := appDir "\presets\versions\" id
    out := []
    if (!DirExist(dir))
        return out
    loop files dir "\*.txt", "F"
        out.Push(A_LoopFileName)
    ; Insertion sort on the names, so the largest (newest) timestamp comes first.
    loop out.Length {
        k := A_Index
        while (k > 1 && StrCompare(out[k - 1], out[k]) < 0) {
            tmp := out[k - 1]
            out[k - 1] := out[k]
            out[k] := tmp
            k -= 1
        }
    }
    return out
}

; Keep only the newest ten versions of a preset.
PeTrimVersions(id) {
    list := PeFileList(id)
    for i, name in list {
        if (i > 10)
            FileDelete(appDir "\presets\versions\" id "\" name)
    }
}

; The version history of a preset, newest first, with a readable date.
PeVersions(id) {
    out := []
    for name in PeFileList(id) {
        stamp := StrReplace(name, ".txt")
        if (!RegExMatch(stamp, "^\d{14}$"))
            continue
        out.Push({stamp: stamp, label: FormatTime(stamp, "yyyy-MM-dd HH:mm")})
    }
    return out
}

; Join a list of strings with a separator.
PeJoin(list, sep) {
    out := ""
    for item in list
        out .= (out = "" ? "" : sep) item
    return out
}
