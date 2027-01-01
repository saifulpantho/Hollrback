; Built by Saiful Pantho
; The weekly look for a newer version, its notice, and installing it when the user presses Update now.

; Look a minute after start, then every few hours whether a week has passed.
UpdateInit() {
    ; Clear away downloads left by an earlier update.
    Loop Files, A_Temp "\Hollrback-update-*", "D"
        try DirDelete(A_LoopFileFullPath, true)
    SetTimer(UpdateTick, -60000)
}

; Check GitHub when the setting is on and the last answer is a week old.
UpdateTick() {
    global sessionPhase
    SetTimer(UpdateTick, -21600000)
    if (!LoadAppConfig().checkUpdates)
        return
    state := ScriptPath("data\update.ini")
    last := IniRead(state, "update", "checked", "")
    try {
        if (last != "" && DateDiff(A_Now, last, "Days") < 7)
            return
    }
    ; Never interrupt a dictation; look again soon.
    if (sessionPhase != "idle") {
        SetTimer(UpdateTick, -600000)
        return
    }
    release := LatestRelease()
    ; No answer: try again at the next tick.
    if (release.status != 200 && release.status != 404)
        return
    try {
        DirCreate(ScriptPath("data"))
        IniWrite(A_Now, state, "update", "checked")
        ; Each newer version is announced only once.
        if (release.version == "" || VerCompare(release.version, AppVersionText()) <= 0)
            return
        if (IniRead(state, "update", "told", "") == release.version)
            return
        IniWrite(release.version, state, "update", "told")
    } catch {
        return
    }
    UpdateNotice(release)
}

; A small window in the corner that does not take the keyboard away; startNow begins the download at once.
UpdateNotice(release, startNow := false) {
    static window := ""
    ; An update already under way keeps its own window.
    if (UpdateBusy()) {
        try window.Show("NoActivate")
        return
    }
    if IsObject(window)
        window.Destroy()
    window := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", "Hollrback update")
    ; A name Windows does not have is ignored, so Windows 10 keeps Segoe UI.
    window.MarginX := 28, window.MarginY := 24
    window.SetFont("s10", "Segoe UI")
    window.SetFont(, "Segoe UI Variable Text")
    window.AddText("w340", "Hollrback " release.version " is ready.`nYour settings stay as they are.")
    ; Only the built app can replace itself, and only with a download that can be checked.
    canInstall := ReleaseInstallable(release)
    ; Say how to get the new version, naming Update now only when that button is shown.
    status := window.AddText("w340 r2", canInstall ? "Nothing is downloaded until you press Update now." : "To get it, press What's new and download it from that page.")
    if (canInstall) {
        update := window.AddButton("w140 h30 Default", "Update now")
        update.OnEvent("Click", (*) => UpdateStart(release, status, update))
        news := window.AddButton("x+20 w140 h30", "What's new")
    } else {
        news := window.AddButton("w140 h30 Default", "What's new")
    }
    news.OnEvent("Click", (*) => Run("https://github.com/" AppRepo() "/releases/latest"))
    window.Show("Hide AutoSize")
    ; Measure in real screen pixels, so the notice stays on screen when Windows display scaling is above 100%.
    WinGetPos(, , &width, &height, window.Hwnd)
    MonitorGetWorkArea(MonitorGetPrimary(), , , &right, &bottom)
    window.Show("NoActivate x" (right - width - 16) " y" (bottom - height - 16))
    ; Update now was already pressed in the dashboard, so no second press is asked for.
    if (startNow && canInstall)
        UpdateStart(release, status, update)
}

; True while a download or install is under way, so a second press does not restart it.
UpdateBusy(change := "") {
    static busy := false
    if (change != "")
        busy := change
    return busy
}

; Begin the download; the notice's button and the dashboard's Update now both come here.
UpdateStart(release, status, button) {
    UpdateBusy(true)
    button.Enabled := false
    status.Value := "Downloading..."
    SetTimer(() => UpdateNow(release, status, button), -50)
}

; Download the new zip, check it, unpack it and hand over to the new program.
UpdateNow(release, status, button) {
    folder := A_Temp "\Hollrback-update-" A_TickCount
    try {
        ; Only a file from this project's own releases is accepted.
        if (InStr(release.zipUrl, "https://github.com/" AppRepo() "/releases/download/") != 1)
            throw Error("The download address is not this project's.")
        DirCreate(folder "\app")
        zip := folder "\new.zip"
        Download(release.zipUrl, zip)
        ; The file must be exactly the one GitHub describes; with no exact size (0), the fingerprint alone decides.
        if ((release.size && FileGetSize(zip) != release.size) || "sha256:" FileSha256(zip) != StrLower(release.digest))
            throw Error("The download did not match, so it was thrown away.")
        status.Value := "Installing..."
        if (RunWait('"' A_WinDir '\System32\tar.exe" -xf "' zip '" -C "' folder '\app"', folder, "Hide") != 0)
            throw Error("The download could not be unpacked.")
        program := folder "\app\Hollrback.exe"
        if (!FileExist(program) || !FileExist(folder "\app\dashboard\HollrbackDashboard.exe"))
            throw Error("The download does not hold the program.")
        UpdateHandOver(folder, program, status, button)
    } catch as err {
        try DirDelete(folder, true)
        LogErrorLine("Update failed: " err.Message)
        UpdateFailed(status, button)
    }
}

; Start the new program and close this one, but never in the middle of a dictation.
UpdateHandOver(folder, program, status, button) {
    global sessionPhase
    if (sessionPhase != "idle") {
        try status.Value := "Waiting for your dictation to finish..."
        SetTimer(UpdateHandOver.Bind(folder, program, status, button), -500)
        return
    }
    try {
        Run('"' program '" --update "' A_ScriptDir '"', folder "\app")
        ExitApp()
    } catch as err {
        LogErrorLine("Update failed: " err.Message)
        UpdateFailed(status, button)
    }
}

; Show that the update failed, even if the notice was closed, and let Update now be pressed again.
UpdateFailed(status, button) {
    UpdateBusy(false)
    try {
        status.Value := "The update did not work. Nothing was changed."
        button.Enabled := true
        status.Gui.Show("NoActivate")
    }
}

; The newer version already announced, or "" when there is none.
UpdateWaiting() {
    version := IniRead(ScriptPath("data\update.ini"), "update", "told", "")
    return version != "" && VerCompare(version, AppVersionText()) > 0 ? version : ""
}

; Update now from the dashboard; a named function, so repeats of its message reset one timer instead of adding more.
UpdateFromDashboard() {
    UpdateOffer(true)
}

; Bring the update notice back from the tray menu, or install at once for the dashboard's Update now.
UpdateOffer(startNow := false) {
    release := LatestRelease()
    if (release.version != "" && VerCompare(release.version, AppVersionText()) > 0)
        UpdateNotice(release, startNow)
    ; The dashboard promised a window, and message bubbles may be off. 0x40000 keeps it on top.
    else if (startNow)
        MsgBox("Could not check for the update. Try again.", "Hollrback", "Icon! 0x40000")
    else
        BubbleShow("note", true, "Could not check for the update. Try again")
}

; Run by the new program from its temporary folder: copy itself over the old one and start that.
FinishUpdate(target) {
    try {
        if (!FileExist(target "\Hollrback.exe"))
            throw Error("The old program was not found.")
        StopOtherCopies()
        CopyToHome(A_ScriptDir, target)
        ; Mark the new copy as already welcomed, so no welcome screen appears.
        SetIniValue(ScriptPath("config.ini"), "General", "Welcomed", target "*" FileGetTime(target "\Hollrback.exe", "M"))
    } catch as err {
        LogErrorLine("Update could not be installed: " err.Message)
        MsgBox("The update could not be installed. Download it from GitHub and run it instead.", "Hollrback", "Icon!")
    }
    if FileExist(target "\Hollrback.exe")
        try Run('"' target '\Hollrback.exe"', target)
    ExitApp()
}

; The SHA-256 fingerprint of a file, in small letters.
FileSha256(path) {
    data := FileRead(path, "RAW")
    hash := Buffer(32)
    ; 0x41 is the built-in handle for SHA-256.
    if (DllCall("bcrypt\BCryptHash", "Ptr", 0x41, "Ptr", 0, "UInt", 0, "Ptr", data, "UInt", data.Size, "Ptr", hash, "UInt", 32, "UInt") != 0)
        throw Error("Could not check the download.")
    text := ""
    Loop 32
        text .= Format("{:02x}", NumGet(hash, A_Index - 1, "UChar"))
    return text
}
