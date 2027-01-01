; Built by Saiful Pantho
; The permanent home, the shortcuts and removing it all, shared by the app and the dashboard.

; Where the permanent copy lives unless the user picks another place: no admin rights are needed here.
DefaultHome() {
    return EnvGet("LOCALAPPDATA") "\Programs\Hollrback"
}

; The chosen place for the permanent copy, as saved in the settings.
HomeDir(config := A_AppData "\Hollrback\config.ini") {
    settings := ReadIni(config)
    saved := settings.Has("general") ? GetIniValue(settings["general"], "home", "") : ""
    return saved != "" ? saved : DefaultHome()
}

; The folder to use when the user browses to one: a Hollrback folder inside it.
HomeFromPick(picked) {
    picked := RTrim(picked, "\")
    SplitPath(picked, &leaf)
    ; A folder already called Hollrback is used as it is, but only when it holds nothing else.
    if (leaf = "Hollrback" && IsFreeForApp(picked))
        return picked
    return picked "\Hollrback"
}

; True when the folder is missing, empty, or already a copy of the app.
IsFreeForApp(folder) {
    attributes := FileExist(folder)
    if (attributes == "")
        return true
    if (!InStr(attributes, "D"))
        return false
    if (FileExist(folder "\hollrback-files.txt") || (FileExist(folder "\Hollrback.exe") && FileExist(folder "\dashboard\HollrbackDashboard.exe")))
        return true
    Loop Files, folder "\*", "FD"
        return false
    return true
}

; Say in plain words why a folder cannot be used, or nothing when it can.
HomeProblem(folder, from) {
    if (SameFolder(folder, from))
        return "Hollrback is already running from that folder. Choose another one, or switch Keep Hollrback safe off."
    for private in [A_AppData "\Hollrback", EnvGet("LOCALAPPDATA") "\Hollrback"]
        if (InStr(FullPath(folder) "\", private "\") == 1)
            return "Hollrback keeps your settings there. Please choose another folder."
    if (!IsFreeForApp(folder))
        return "That folder already has other things in it. Please choose another one."
    existed := DirExist(folder) != ""
    probe := folder "\hollrback-test.tmp"
    try {
        DirCreate(folder)
        FileAppend("test", probe)
        FileDelete(probe)
        if (!existed)
            DirDelete(folder)
    } catch {
        return "Windows only lets an administrator put files there. Please choose another folder."
    }
    return ""
}
; True when two paths name the same folder.
SameFolder(one, two) {
    return StrLower(FullPath(one)) == StrLower(FullPath(two))
}

; A path written out in full, without ".." steps or short names.
FullPath(path) {
    result := path
    Loop Files, path, "D"
        result := A_LoopFileFullPath
    return RTrim(result, "\")
}

; Every shortcut Hollrback can make, including the one left by its old name.
ShortcutPaths() {
    return [A_Startup "\Hollrback.lnk", A_Desktop "\Hollrback.lnk", A_Programs "\Hollrback.lnk", A_Startup "\Polish Dictation.lnk"]
}

; Close the app and any open dashboard, wherever started from, so no program file is left in use.
StopOtherCopies() {
    own := ProcessExist()
    try for process in ComObjGet("winmgmts:").ExecQuery("SELECT ProcessId, Name FROM Win32_Process WHERE Name='Hollrback.exe' OR Name='HollrbackDashboard.exe'")
        if (process.ProcessId != own) {
            ; A dashboard window is asked to close first, so it can tidy up after itself.
            if (process.Name = "HollrbackDashboard.exe") {
                try WinClose("Hollrback Dashboard ahk_pid " process.ProcessId)
                ProcessWaitClose(process.ProcessId, 3)
            }
            ProcessClose(process.ProcessId)
            ProcessWaitClose(process.ProcessId, 3)
        }
}

; Move one file, trying again for about 5 seconds in case something is holding it; an existing target is never overwritten.
MoveWithRetry(from, to) {
    code := 0
    Loop 20 {
        ; Windows' own move is used, because AutoHotkey's FileMove failed on the installed program where this worked.
        if DllCall("MoveFileW", "Str", from, "Str", to, "Int")
            return
        ; Keep Windows' error code before anything else changes it.
        code := A_LastError
        if (A_Index < 20)
            Sleep(250)
    }
    ; Hand the code to the caller, which writes it to errors.log.
    A_LastError := code
    throw OSError(code)
}

; Copy one file to its real name and check it arrived whole, trying again for about 5 seconds.
CopyWithRetry(from, to, &step) {
    Loop 20 {
        try {
            step := "copying the new file"
            FileCopy(from, to, true)
            step := "checking the size of the copy"
            if (FileGetSize(to) != FileGetSize(from))
                throw Error("The copy is not the same size.")
            return
        } catch as err {
            if (A_Index = 20)
                throw err
            Sleep(250)
        }
    }
}

; Delete one file if it is there, trying again for about 5 seconds.
DeleteWithRetry(path) {
    Loop 20 {
        try FileDelete(path)
        if !FileExist(path)
            return
        Sleep(250)
    }
}

; Name any other Hollrback processes still running, for the error log.
OtherCopiesRunning() {
    found := ""
    try for process in ComObjGet("winmgmts:").ExecQuery("SELECT ProcessId, Name FROM Win32_Process WHERE Name='Hollrback.exe' OR Name='HollrbackDashboard.exe'")
        if (process.ProcessId != ProcessExist())
            found .= " " process.Name " " process.ProcessId
    return found == "" ? "none" : Trim(found)
}

; Copy the program into its permanent home; only its own files, and write down which ones.
CopyToHome(from, home) {
    from := FullPath(from)
    files := []
    for name in ["Hollrback.exe", "hollrback.ico", "LICENSE", "NOTICE.md", "THIRD-PARTY-NOTICES.txt"]
        files.Push(name)
    for part in ["defaults", "dashboard"]
        Loop Files, from "\" part "\*", "FR"
            files.Push(SubStr(A_LoopFileFullPath, StrLen(from) + 2))
    list := ""
    ; Each file being replaced or added, and whether an older one was set aside for it.
    changed := []
    newHome := !DirExist(home)
    ; The file being worked on and where it was going, kept for the error log.
    current := "", destination := ""
    ; The step under way, when it began and whether the file was already there, also for the error log.
    step := "starting", stepStart := A_TickCount, existed := false
    try {
        ; Copy straight to the real names, because Windows can hold a just-written program and refuse to rename it.
        for name in files {
            current := name, destination := home "\" name
            existed := FileExist(destination) != ""
            step := "creating the folder", stepStart := A_TickCount
            SplitPath(destination, , &parent)
            DirCreate(parent)
            older := false
            if existed {
                ; An older copy is moved out of the way first, so it can be put back if anything fails.
                try FileDelete(destination ".old")
                step := "moving the old file aside", stepStart := A_TickCount
                MoveWithRetry(destination, destination ".old")
                older := true
            }
            changed.Push({name: name, older: older})
            stepStart := A_TickCount
            CopyWithRetry(from "\" name, destination, &step)
            list .= name "`n"
        }
    } catch as err {
        ; Add the Windows error code and the file to the message that goes in errors.log; read the code before the clean-up changes it.
        code := A_LastError
        seconds := Round((A_TickCount - stepStart) / 1000, 1)
        err.Message .= " (failed at: " step "; Windows error " code "; path: " destination "; already there: " (existed ? "yes" : "no")
        err.Message .= "; after " seconds " s; copying from: " from "\" current "; other Hollrback processes: " OtherCopiesRunning() ")"
        ; Undo: take away what was copied and put the older files back, noting any file that could not be restored.
        for item in changed {
            target := home "\" item.name
            DeleteWithRetry(target)
            if (item.older) {
                try MoveWithRetry(target ".old", target)
                catch
                    err.Message .= " (failed at: restoring the old file; Windows error " A_LastError "; path: " target ")"
            } else if FileExist(target) {
                err.Message .= " (failed at: removing the new file; path: " target ")"
            }
        }
        ; A failed first copy leaves no empty folders; DirDelete never removes a folder that has something in it.
        for part in ["dashboard\web", "dashboard", "defaults"]
            try DirDelete(home "\" part)
        if (newHome)
            try DirDelete(home)
        throw err
    }
    ; The older files are not needed once every new one is in place.
    for name in files
        try FileDelete(home "\" name ".old")
    ; The list is what Remove Hollrback is allowed to delete.
    try FileDelete(home "\hollrback-files.txt")
    try FileAppend(list, home "\hollrback-files.txt", "UTF-8")
    catch as err {
        err.Message .= " (failed at: writing the file list; Windows error " A_LastError "; path: " home "\hollrback-files.txt)"
        throw err
    }
}

; The Windows command that deletes a copy: the listed files, then folders only if they are empty.
RemovalCommand(home) {
    list := home "\hollrback-files.txt"
    ; A % in the folder name could be read as a variable by the Windows command, so nothing is deleted then.
    if (!FileExist(list) || InStr(home, "%"))
        return ""
    files := "", folders := Map()
    Loop Parse, FileRead(list, "UTF-8"), "`n", "`r" {
        name := A_LoopField
        ; Only plain names inside the folder are accepted.
        if (name == "" || InStr(name, "..") || InStr(name, ":") || InStr(name, '"') || InStr(name, "*") || InStr(name, "?") || InStr(name, "%") || SubStr(name, 1, 1) == "\")
            continue
        files .= ' "' name '"'
        SplitPath(name, , &parent)
        while (parent != "") {
            folders[parent] := StrLen(parent)
            SplitPath(parent, , &parent)
        }
    }
    command := 'cd /d "' home '" && (del /f /q' files ' "hollrback-files.txt"'
    ; Deepest folders first.
    while (folders.Count) {
        longest := ""
        for name, length in folders
            if (longest == "" || length > folders[longest])
                longest := name
        command .= ' & rmdir "' longest '"'
        folders.Delete(longest)
    }
    return command ' & cd /d "' A_Temp '" & rmdir "' home '")'
}
; The short names of every saved key, without the Hollrback/ in front.
SavedKeyNames() {
    names := []
    count := 0, list := 0
    if (!DllCall("Advapi32\CredEnumerateW", "Str", KeyPrefix() "*", "UInt", 0, "UInt*", &count, "Ptr*", &list))
        return names
    Loop count {
        entry := NumGet(list, (A_Index - 1) * A_PtrSize, "Ptr")
        names.Push(SubStr(StrGet(NumGet(entry, 8, "Ptr"), "UTF-16"), StrLen(KeyPrefix()) + 1))
    }
    DllCall("Advapi32\CredFree", "Ptr", list)
    return names
}

; Delete every saved key and report whether none is left.
DeleteSavedKeys() {
    for name in SavedKeyNames()
        CredDelete(name)
    return SavedKeyNames().Length = 0
}

; Undo the set-up: close the app, remove the shortcuts and, when asked, everything the user saved.
RemoveHollrback(deleteData) {
    ; Read where the copy is before the settings change.
    home := HomeDir()
    StopOtherCopies()
    for path in ShortcutPaths()
        try FileDelete(path)
    ; The app was closed from outside, so any recording it was holding is removed here.
    for folder in [UserDir(A_ScriptDir "\..") "\data", EnvGet("LOCALAPPDATA") "\Hollrback\data"]
        for pattern in ["\*.wav", "\*.flac"]
            try FileDelete(folder pattern)
    keysGone := true
    if (deleteData) {
        keysGone := DeleteSavedKeys()
    } else {
        ; Stop the next start from putting the startup shortcut back, and offer the welcome screen again.
        config := UserDir(A_ScriptDir "\..") "\config.ini"
        try SetIniValue(config, "General", "StartWithWindows", "0")
        try IniRemoveKey(config, "General", "Welcomed")
    }
    ; A running program cannot delete itself, so the deleting is started only as this one closes.
    parts := []
    removal := RemovalCommand(home)
    if (removal != "")
        parts.Push(removal)
    if (deleteData)
        for folder in [A_AppData "\Hollrback", EnvGet("LOCALAPPDATA") "\Hollrback"]
            parts.Push('rmdir /s /q "' folder '"')
    if (!parts.Length)
        return keysGone
    wait := "ping -n 4 127.0.0.1 >nul"
    command := wait
    Loop 2 {
        for part in parts
            command .= " & " part
        command .= " & " wait
    }
    ; The "removed" message may stay open for a long time, so nothing is deleted until the dashboard exits.
    OnExit((*) => (Run(A_ComSpec ' /d /c ' command, A_Temp, "Hide"), 0))
    return keysGone
}
