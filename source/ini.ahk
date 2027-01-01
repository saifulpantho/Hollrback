; Built by Saiful Pantho
; Files, the user folder and config.ini, shared by the app and the dashboard.

; The folder that holds the user's own files: %APPDATA%\Hollrback when built, the program folder when run from source.
UserDir(programDir) {
    return A_IsCompiled ? A_AppData "\Hollrback" : programDir
}

; Where one file lives: history and recordings stay on this PC only (%LOCALAPPDATA%), the rest with the settings.
DataPath(userDir, relative) {
    if (A_IsCompiled && RegExMatch(relative, "i)^data\\(history\.jsonl|tally\.json|fixes\.jsonl|[^\\]*\.(wav|flac))$"))
        return EnvGet("LOCALAPPDATA") "\Hollrback\" relative
    return userDir "\" relative
}

; Carry history that an older version left in the roaming profile over to this PC's own folder.
MoveHistoryHere(home) {
    for name in ["data\history.jsonl", "data\fixes.jsonl", "data\failed.wav"] {
        old := home "\" name, new := DataPath(home, name)
        if (old = new || !FileExist(old))
            continue
        try FileLock(MoveOneFile.Bind(old, new))
    }
}

; Move one file; when both exist, the older lines go in front of the newer ones.
MoveOneFile(old, new) {
    SplitPath(new, , &folder)
    DirCreate(folder)
    if !FileExist(new)
        FileMove(old, new)
    else if (SubStr(new, -6) = ".jsonl") {
        SwapUtf8(new, RTrim(ReadUtf8(old), "`r`n") "`r`n" ReadUtf8(new))
        FileDelete(old)
    } else
        FileDelete(old)
}

; Fill the user folder with whatever is missing, without ever overwriting or deleting anything.
SeedUserData(programDir) {
    if (!A_IsCompiled)
        return
    home := UserDir(programDir)
    try {
        ; On the first run, bring over what an older version kept beside the program.
        firstRun := !FileExist(home "\config.ini")
        DirCreate(home "\data")
        if (firstRun) {
            for name in ["config.ini", "words.txt", "prompt.txt", "prompt-better.txt", "data\history.jsonl", "data\fixes.jsonl", "data\button.ini"]
                SeedFile(programDir "\" name, home "\" name)
            if (DirExist(programDir "\presets") && !DirExist(home "\presets"))
                DirCopy(programDir "\presets", home "\presets")
        }
        ; Anything still missing comes from the defaults shipped with the program.
        for name in ["config.ini", "words.txt", "prompt.txt", "prompt-better.txt"]
            SeedFile(programDir "\defaults\" name, home "\" name)
        MoveHistoryHere(home)
    }
}

; Copy one file only when it exists and the target does not.
SeedFile(source, target) {
    ; A file a crash left empty counts as missing.
    if (FileExist(source) && (!FileExist(target) || FileGetSize(target) = 0))
        try FileCopy(source, target, true)
}

; Run a piece of file work while holding the lock that the app and the dashboard share.
FileLock(work) {
    static mutex := DllCall("CreateMutexW", "Ptr", 0, "Int", 0, "Str", "Local\HollrbackFiles", "Ptr")
    ; Timers must not cut in while the lock is held.
    wasCritical := A_IsCritical
    Critical("On")
    state := DllCall("WaitForSingleObject", "Ptr", mutex, "UInt", 3000, "UInt")
    held := state = 0 || state = 0x80
    try {
        if (!held)
            throw Error("The file is busy. Try again.")
        return work()
    } finally {
        if (held)
            DllCall("ReleaseMutex", "Ptr", mutex)
        Critical(wasCritical)
    }
}

; If a write was interrupted and the file is gone, take the finished temporary copy.
RecoverTemp(path) {
    if (!FileExist(path) && FileExist(path ".tmp"))
        try FileMove(path ".tmp", path)
}

; Read a whole file as UTF-8 and remove any leading byte order mark.
ReadUtf8(path) {
    RecoverTemp(path)
    ; Refuse to continue when the file does not exist.
    if (!FileExist(path))
        throw Error("File not found: " path)
    text := FileRead(path, "UTF-8")
    if (SubStr(text, 1, 1) == Chr(0xFEFF))
        text := SubStr(text, 2)
    return text
}

; Write text as UTF-8 without a byte order mark, replacing the whole file in one step.
SafeWriteUtf8(path, text) {
    FileLock(SwapUtf8.Bind(path, text))
}

; Write a temporary file beside the target, then let Windows swap it in; the old file is never removed first.
SwapUtf8(path, text) {
    temp := path ".tmp"
    handle := FileOpen(temp, "w", "UTF-8-RAW")
    try {
        handle.Write(text)
        ; Force it onto the disk, so a power cut cannot leave an empty file behind.
        DllCall("FlushFileBuffers", "Ptr", handle.Handle)
        ; A full disk can save fewer bytes than asked; then the good file must stay.
        if (handle.Length != StrPut(text, "UTF-8") - 1)
            throw Error("The save was cut short; the old file was kept.")
    } catch as err {
        ; Remove the partial copy and leave the original untouched.
        handle.Close()
        try FileDelete(temp)
        throw err
    }
    handle.Close()
    ; A reader may hold the file for a moment, so try a few times.
    Loop 10 {
        if (DllCall("MoveFileExW", "Str", temp, "Str", path, "UInt", 0x9))
            return
        Sleep(30)
    }
    try FileDelete(temp)
    throw Error("Could not save " path)
}

; A short text that changes whenever the file does: last write time and size; "" when there is no file.
FileStamp(path) {
    info := Buffer(36, 0)
    if !DllCall("GetFileAttributesExW", "Str", path, "Int", 0, "Ptr", info)
        return ""
    return NumGet(info, 20, "Int64") ":" NumGet(info, 32, "UInt")
}

; The settings, parsed again only when the file has changed; callers get their own copy.
ReadIni(path) {
    static cache := Map()
    RecoverTemp(path)
    stamp := FileStamp(path)
    if (stamp = "" || !cache.Has(path) || cache[path].stamp != stamp) {
        parsed := ParseIni(path)
        ; A file that could not be read is tried again next time.
        if (stamp = "" || !parsed.Count)
            return parsed
        cache[path] := {stamp: stamp, sections: parsed}
    }
    copy := Map()
    for name, section in cache[path].sections
        copy[name] := section.Clone()
    return copy
}

; Parse config.ini as UTF-8 into lower-case section and key maps.
ParseIni(path) {
    ; Start with no settings when config.ini does not exist.
    sections := Map()
    RecoverTemp(path)
    if (!FileExist(path))
        return sections
    ; Ignore an unreadable file and let the caller use its defaults.
    try {
        text := ReadUtf8(path)
    } catch {
        return sections
    }
    currentSection := ""
    ; Read the file one line at a time.
    for line in IniLines(text) {
        line := Trim(line, " `t")
        ; Skip blank lines and comment lines.
        if (line == "" || SubStr(line, 1, 1) == ";" || SubStr(line, 1, 1) == "#")
            continue
        ; Start a new section when a bracketed header is found.
        if (IniHeader(line, &name)) {
            currentSection := name
            if (!sections.Has(currentSection))
                sections[currentSection] := Map()
            continue
        }
        ; Ignore any key line before the first section header, or without an equals sign.
        pos := InStr(line, "=")
        if (currentSection == "" || !pos)
            continue
        key := StrLower(Trim(SubStr(line, 1, pos - 1), " `t"))
        value := Trim(SubStr(line, pos + 1), " `t")
        ; Remove matching quotes from a quoted value.
        if (StrLen(value) >= 2) {
            first := SubStr(value, 1, 1)
            last := SubStr(value, -1)
            if ((first == '"' && last == '"') || (first == "'" && last == "'"))
                value := SubStr(value, 2, StrLen(value) - 2)
        }
        sections[currentSection][key] := value
    }
    return sections
}

; Split file text into lines, whatever the line endings, without the empty item after the last one.
IniLines(text) {
    text := StrReplace(StrReplace(text, "`r`n", "`n"), "`r", "`n")
    lines := text == "" ? [] : StrSplit(text, "`n")
    if (lines.Length > 0 && lines[lines.Length] == "")
        lines.Pop()
    return lines
}

; True for a [Section] line; name receives the section in lower case.
IniHeader(line, &name) {
    line := Trim(line, " `t")
    if (StrLen(line) < 2 || SubStr(line, 1, 1) != "[" || SubStr(line, -1) != "]")
        return false
    name := StrLower(Trim(SubStr(line, 2, StrLen(line) - 2), " `t"))
    return true
}

; True when a config line sets this key.
IniLineHasKey(line, key) {
    line := Trim(line, " `t")
    if (line == "" || SubStr(line, 1, 1) == ";" || SubStr(line, 1, 1) == "#")
        return false
    pos := InStr(line, "=")
    return pos && StrLower(Trim(SubStr(line, 1, pos - 1), " `t")) == StrLower(key)
}

; Read a value from a section map, using a default when missing or empty.
GetIniValue(sectionMap, key, defaultValue := "") {
    if (sectionMap.Has(key) && Trim(sectionMap[key], " `t") != "")
        return sectionMap[key]
    return defaultValue
}

; Change config.ini under the shared lock; change receives the lines and returns false to leave the file alone.
IniEdit(path, change) {
    FileLock(IniEditLocked.Bind(path, change))
}

; The body of IniEdit: read, change, write back with Windows line endings, then tell the app.
IniEditLocked(path, change) {
    text := ""
    RecoverTemp(path)
    if (FileExist(path)) {
        text := ReadUtf8(path)
        ; Never overwrite a settings file that only came back empty; one a crash left blank may be rewritten.
        if (Trim(text, " `t`r`n") == "" && !IniIsBlankOnDisk(path))
            throw Error("The settings file was read as empty, so it was not changed.")
    }
    lines := IniLines(text)
    if (!change(lines))
        return
    output := ""
    for line in lines
        output .= line "`r`n"
    SwapUtf8(path, output)
    NotifyApp(0)
}

; True when a file holds nothing at all: no bytes, or only the zeros a crash can leave.
IniIsBlankOnDisk(path) {
    try {
        data := FileRead(path, "RAW")
        Loop data.Size
            if (NumGet(data, A_Index - 1, "UChar") != 0)
                return false
        return true
    }
    return false
}

; The keys that can be chosen for talking, with the words shown for each; "" for an unknown one.
TalkKeyName(key) {
    static names := Map("rctrl", "Right Ctrl", "ralt", "Right Alt", "f8", "F8", "f9", "F9", "pause", "Pause", "scrolllock", "Scroll Lock", "capslock", "Caps Lock", "appskey", "Menu key")
    key := StrLower(key)
    if names.Has(key)
        return names[key]
    ; A key of the user's own: only keys nobody types with, because the talk key is kept from other programs.
    if RegExMatch(key, "^(f([1-9]|1\d|2[0-4])|insert|home|end|pgup|pgdn|printscreen|numlock|media_\w+|browser_\w+|launch_\w+)$")
        return GetKeyName(key)
    return ""
}

; Update or add one key and keep all other lines and sections.
SetIniValue(path, section, key, value) {
    IniEdit(path, IniSetLines.Bind(IniClean(section), IniClean(key), IniClean(value)))
}

; Drop control characters, which could break a line or cut the settings file short.
IniClean(value) {
    return RegExReplace(value, "[\x00-\x1F\x7F]")
}

; Line change for SetIniValue.
IniSetLines(section, key, value, lines) {
    start := 0
    for index, line in lines {
        if (IniHeader(line, &name)) {
            ; Stop at the next header once inside the wanted section.
            if (start)
                break
            if (name == StrLower(section))
                start := index
        } else if (start && IniLineHasKey(line, key)) {
            lines[index] := key "=" value
            return true
        }
    }
    ; The key was not there: add it under its header, or add the section at the end.
    if (start) {
        lines.InsertAt(start + 1, key "=" value)
    } else {
        if (lines.Length > 0 && lines[lines.Length] != "")
            lines.Push("")
        lines.Push("[" section "]")
        lines.Push(key "=" value)
    }
    return true
}

; Remove one key from a section, keeping every other line and comment.
IniRemoveKey(path, section, key) {
    if (FileExist(path))
        IniEdit(path, IniDropLines.Bind(section, key))
}

; Remove a section's header and key lines; comments and other sections stay.
IniRemoveSection(path, section) {
    IniEdit(path, IniDropLines.Bind(section, ""))
}

; Line change for both removals; an empty key means the whole section.
IniDropLines(section, key, lines) {
    inside := false, changed := false, index := 1
    while (index <= lines.Length) {
        line := lines[index], trimmed := Trim(line, " `t"), drop := false
        if (IniHeader(line, &name)) {
            inside := name == StrLower(section)
            drop := inside && key == ""
        } else if (inside) {
            drop := key == "" ? InStr(trimmed, "=") && SubStr(trimmed, 1, 1) != ";" && SubStr(trimmed, 1, 1) != "#" : IniLineHasKey(line, key)
        }
        if (drop)
            lines.RemoveAt(index), changed := true
        else
            index += 1
    }
    return changed
}

; Tell the running app something changed or is wanted: 0 = settings, 1 = flash the floating button, 4 = update now.
NotifyApp(what) {
    DllCall("PostMessageW", "Ptr", 0xFFFF, "UInt", AppMessage(), "Ptr", what, "Ptr", 0)
}

; The window message number that the app and the dashboard agree on.
AppMessage() {
    static number := DllCall("RegisterWindowMessageW", "Str", "HollrbackSettings", "UInt")
    return number
}

; True when a service can turn speech into text: marked so by the user, or a known provider.
CanListen(id, section) {
    if (id == "google")
        return true
    mark := Trim(GetIniValue(section, "canlisten", ""))
    if (mark != "")
        return mark == "1"
    return RegExMatch(GetIniValue(section, "url", ""), "i)^https://(api\.openai\.com|api\.groq\.com|api\.mistral\.ai)/") > 0
}

; True when an address points at this computer.
IsLocalUrl(url) {
    return RegExMatch(url, "i)^http://(127\.0\.0\.1|localhost)(:\d+)?(/|$)") > 0
}
