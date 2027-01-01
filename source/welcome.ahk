; Built by Saiful Pantho
; The welcome screen of the built app, in the dashboard's look: three switches, then Next (first run) or Finish (after an update).

; Marks this exact copy as welcomed: its folder and the time it was built.
WelcomeStamp() {
    return A_ScriptDir "*" FileGetTime(A_ScriptFullPath, "M")
}

; The copy that the safe one was made from starts the safe one instead of running itself.
HandOver() {
    general := ReadIni(ScriptPath("config.ini"))
    from := general.Has("general") ? GetIniValue(general["general"], "copiedfrom", "") : ""
    if (from != WelcomeStamp() || SameFolder(A_ScriptDir, HomeDir()) || !FileExist(HomeDir() "\Hollrback.exe"))
        return false
    try Run('"' HomeDir() '\Hollrback.exe"', HomeDir())
    catch
        return false
    return true
}

; True when the installed program is newer than this one: a higher version number or, for the same number, built later.
InstalledIsNewer(installed, mine) {
    try {
        order := VerCompare(FileGetVersion(installed), FileGetVersion(mine))
        if (order != 0)
            return order > 0
        ; The file time is the build time and survives zipping, but only to 2 seconds.
        return DateDiff(FileGetTime(installed, "M"), FileGetTime(mine, "M"), "Seconds") > 2
    } catch {
        ; Nothing is installed, or it cannot be read.
        return false
    }
}

; Show it on the first start, and again when a different copy is run while a permanent one exists.
WelcomeNeeded() {
    general := ReadIni(ScriptPath("config.ini"))
    seen := general.Has("general") ? GetIniValue(general["general"], "welcomed", "") : ""
    if (seen == "")
        return true
    return FileExist(HomeDir() "\Hollrback.exe") && !SameFolder(A_ScriptDir, HomeDir()) && seen != WelcomeStamp()
}

; Ask, set things up, and return true when the walkthrough should open once the app has started.
ShowWelcome() {
    ; A zip that was opened but not unpacked has the program without its other folders.
    if (!FileExist(A_ScriptDir "\dashboard\HollrbackDashboard.exe")) {
        MsgBox("Please unzip Hollrback first.`n`nRight-click the zip file, choose Extract All, then open Hollrback.exe from the new folder.", "Hollrback", "Icon!")
        ExitApp()
    }
    atHome := SameFolder(A_ScriptDir, HomeDir())
    ; An older download never replaces a newer installed copy; the installed one is opened instead.
    if (!atHome && FileExist(HomeDir() "\dashboard\HollrbackDashboard.exe") && InstalledIsNewer(HomeDir() "\Hollrback.exe", A_ScriptFullPath)) {
        MsgBox("A newer Hollrback is already installed, so that one will open.", "Hollrback", "Iconi T10")
        try {
            Run('"' HomeDir() '\Hollrback.exe"', HomeDir())
            ExitApp()
        }
        return false
    }
    again := WelcomedBefore()
    ; A first run starts with Start with Windows off and Keep safe on; an update keeps the saved choice.
    screen := WelcomeScreen(
        again && LoadAppConfig().startWithWindows,
        !again || FileExist(A_Desktop "\Hollrback.lnk") != "",
        !atHome, HomeDir(), !again)
    choice := screen.Ask()
    ; Closing the window changes nothing; it is offered again next time.
    if (choice == "") {
        ; A download opened while a safe copy exists hands back to it, so startup stays pointed there.
        if (!atHome && FileExist(HomeDir() "\Hollrback.exe")) {
            try {
                Run('"' HomeDir() '\Hollrback.exe"', HomeDir())
                ExitApp()
            }
        }
        return false
    }
    ApplyWelcome(screen.on["start"], screen.on["icons"], !atHome && screen.on["keep"], choice == "next", screen.folder)
    return choice == "next"
}

; The welcome window, drawn with the same colours, logo, cards and switches as the dashboard.
class WelcomeScreen {
    ; Build the screen; firstRun shows Next and the welcome words, otherwise only Finish.
    __New(start, icons, keep, folder, firstRun) {
        this.folder := folder, this.keepOffered := keep, this.firstRun := firstRun
        this.on := Map("start", start ? 1 : 0, "icons", icons ? 1 : 0, "keep", keep ? 1 : 0)
        ; The switches, from the top; the safe copy is not offered when already running from it.
        this.rows := [["start", "Start when I turn on the computer", "Hollrback is ready as soon as you sign in"],
            ["icons", "Put icons on the desktop", "Also adds it to the Start menu"]]
        if (keep)
            this.rows.Push(["keep", "Keep Hollrback safe", "Copies it out of Downloads, so tidying up is fine"])
        ; The focus order: the switches, Browse when offered, then the one button.
        this.order := []
        for row in this.rows
            this.order.Push(row[1])
        if (keep)
            this.order.Push("browse")
        this.button := firstRun ? "next" : "finish"
        this.order.Push(this.button)
        this.focus := this.order.Length, this.ring := false, this.choice := ""
        ; Sizes in points of 1/96 inch; the card grows with the number of switches.
        this.width := 520, this.cardTop := 112, this.rowTop := this.cardTop + 86
        ; The line under the switches shows where Hollrback lives.
        this.cardHeight := 86 + this.rows.Length * 74 + 8 + 48
        this.buttonTop := this.cardTop + this.cardHeight + 30
        this.height := this.buttonTop + 72
        ; The dashboard's colours, light or dark as Windows is set.
        this.dark := DrawIsDark()
        this.bg := this.dark ? 0xFF0F1B1A : 0xFFFFF8EC
        this.card := this.dark ? 0xFF172726 : 0xFFFFFFFF
        this.text := this.dark ? 0xFFF4ECDC : 0xFF14302E
        this.muted := this.dark ? 0xFFA9BDB9 : 0xFF4F6360
        this.line := this.dark ? 0x26F4ECDC : 0x1F14302E
        this.edge := this.dark ? 0xFFF4ECDC : 0xFF14302E
    }

    ; Show the window and wait; returns "next", "finish", or "" when it was closed.
    Ask() {
        this.window := Gui("-MinimizeBox -MaximizeBox -DPIScale", "Welcome to Hollrback")
        this.window.OnEvent("Close", (*) => this.window.Hide())
        this.canvas := HCanvas(this.width, this.height)
        this.picture := this.window.AddPicture("x0 y0 w" this.canvas.pw " h" this.canvas.ph)
        ; Title bar in the page colour, as the dashboard does (Windows 11).
        for pair in [[20, this.dark ? 1 : 0], [35, this.dark ? 0x1A1B0F : 0xECF8FF], [36, this.dark ? 0xDCECF4 : 0x2E3014]]
            try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", this.window.Hwnd, "int", pair[1], "int*", pair[2], "int", 4)
        this.Draw()
        clickHandler := ObjBindMethod(this, "OnClick"), keyHandler := ObjBindMethod(this, "OnKey")
        OnMessage(0x202, clickHandler)
        OnMessage(0x100, keyHandler)
        this.window.Show("w" this.canvas.pw " h" this.canvas.ph " Center")
        WinWaitClose("ahk_id " this.window.Hwnd)
        OnMessage(0x202, clickHandler, 0)
        OnMessage(0x100, keyHandler, 0)
        this.window.Destroy()
        this.canvas.Free()
        return this.choice
    }

    ; Paint the whole screen.
    Draw() {
        c := this.canvas
        c.FillRound(0, 0, this.width, this.height, 0, this.bg)
        ; The marker logo, as in the dashboard's side bar.
        MarkerDraw(c, "logo", 34, 28, 60, this.dark, 3)
        c.Text("Hollrback", 108, 32, 300, 28, 22, true, this.text)
        c.Text("You holler, it writes back", 108, 64, 300, 20, 13, false, this.muted)
        ; The card with the switches.
        c.FillRound(25, this.cardTop + 6, this.width - 40, this.cardHeight, 22, this.line)
        c.FillRound(20, this.cardTop, this.width - 40, this.cardHeight, 22, this.card)
        c.StrokeRound(20, this.cardTop, this.width - 40, this.cardHeight, 22, 3, this.edge)
        c.Text(this.firstRun ? "Welcome to Hollrback" : "Welcome! Let's set it up", 48, this.cardTop + 24, 420, 22, 16, true, this.text)
        c.Text(this.firstRun ? "A few short steps, then you can talk instead of type." : "To talk: " TalkHint(LoadAppConfig()) ".", 48, this.cardTop + 54, 420, 20, 13, false, this.muted)
        for index, row in this.rows {
            top := this.rowTop + (index - 1) * 74
            c.Line(48, top, this.width - 48, top, 1, this.line)
            c.Text(row[2], 48, top + 15, 360, 20, 14, true, this.text)
            c.Text(row[3], 48, top + 43, 380, 20, 12.5, false, this.muted)
            on := this.on[row[1]]
            c.FillRound(this.width - 90, top + 25, 42, 24, 12, on ? 0xFFD96F00 : 0xFF7A8A87)
            c.FillEllipse(this.width - 87 + (on ? 18 : 0), top + 28, 18, 18, 0xFFFFFFFF)
            if (this.ring && this.order[this.focus] == row[1])
                c.StrokeRound(this.width - 93, top + 22, 48, 30, 15, 2, 0xFFD96F00)
        }
        if (this.keepOffered) {
            top := this.rowTop + this.rows.Length * 74 - 2
            c.Text(this.ShortPath(this.folder, 320), 48, top + 6, 320, 20, 12.5, false, this.text)
            c.StrokeRound(this.width - 132, top, 84, 32, 16, 2, this.edge)
            c.Text("Browse", this.width - 132, top, 84, 32, 13, true, this.text, 1)
            if (this.ring && this.order[this.focus] == "browse")
                c.StrokeRound(this.width - 135, top - 3, 90, 38, 19, 2, 0xFFD96F00)
        } else {
            ; Already running from its own folder, so say where that is.
            top := this.rowTop + this.rows.Length * 74 - 2
            c.Line(48, top, this.width - 48, top, 1, this.line)
            c.Text("Installed in: " this.ShortPath(A_ScriptDir, 320), 48, top + 14, 424, 20, 12.5, false, this.muted)
        }
        ; The one centred orange button: Next on the first run, Finish after an update.
        c.FillRound(197, this.buttonTop + 3, 132, 40, 20, this.line)
        c.FillRound(194, this.buttonTop, 132, 40, 20, 0xFFFF8A00)
        c.StrokeRound(194, this.buttonTop, 132, 40, 20, 2.5, this.edge)
        c.Text(this.firstRun ? "Next" : "Finish", 194, this.buttonTop, 132, 40, 14, true, 0xFF14302E, 1)
        if (this.ring && this.order[this.focus] == this.button)
            c.StrokeRound(190, this.buttonTop - 4, 140, 48, 24, 2, 0xFFD96F00)
        DllCall("gdiplus\GdipFlush", "Ptr", c.g, "Int", 1)
        this.picture.Value := "HBITMAP:*" c.hbm
    }

    ; A long folder name with its middle cut out, so both ends stay readable.
    ShortPath(path, room) {
        shown := path, keep := StrLen(path)
        while (keep > 12 && this.canvas.TextWidth(shown, 12.5, false) > room) {
            keep -= 2
            shown := SubStr(path, 1, keep // 3) "..." SubStr(path, -(keep - keep // 3))
        }
        return shown
    }

    ; Let the user pick where the safe copy goes.
    Browse() {
        this.window.Opt("+OwnDialogs")
        picked := DirSelect("*" EnvGet("LOCALAPPDATA") "\Programs", 3, "Choose where Hollrback should live. A Hollrback folder is made inside your choice.")
        if (picked == "")
            return
        folder := HomeFromPick(picked)
        problem := HomeProblem(folder, A_ScriptDir)
        if (problem != "") {
            MsgBox(problem, "Hollrback", "Icon! Owner" this.window.Hwnd)
            return
        }
        this.folder := folder
        this.on["keep"] := 1
        this.Draw()
    }

    ; What sits under a point of the window.
    At(x, y) {
        if (this.keepOffered) {
            top := this.rowTop + this.rows.Length * 74 - 2
            if (x >= this.width - 132 && x <= this.width - 48 && y >= top && y <= top + 32)
                return "browse"
        }
        for index, row in this.rows {
            top := this.rowTop + (index - 1) * 74
            if (x >= 20 && x <= this.width - 20 && y >= top && y < top + 74)
                return row[1]
        }
        if (y >= this.buttonTop && y <= this.buttonTop + 40)
            return x >= 194 && x <= 326 ? this.button : ""
        return ""
    }

    ; Flip a switch, or finish with the button.
    Press(name) {
        if (name == "browse") {
            this.Browse()
        } else if (name == "next" || name == "finish") {
            this.choice := name
            this.window.Hide()
        } else if (this.on.Has(name)) {
            this.on[name] := !this.on[name]
            this.Draw()
        }
    }

    ; A mouse click anywhere in the window.
    OnClick(wParam, lParam, msg, hwnd) {
        if (hwnd != this.window.Hwnd && hwnd != this.picture.Hwnd)
            return
        scale := this.canvas.scale
        this.Press(this.At((lParam & 0xFFFF) / scale, ((lParam >> 16) & 0xFFFF) / scale))
    }

    ; The keyboard: Tab moves, Space or Enter presses, Esc closes.
    OnKey(wParam, lParam, msg, hwnd) {
        if (hwnd != this.window.Hwnd && hwnd != this.picture.Hwnd)
            return
        if (wParam == 27)
            this.window.Hide()
        else if (wParam == 9) {
            step := GetKeyState("Shift") ? this.order.Length - 1 : 1
            this.focus := this.ring ? Mod(this.focus - 1 + step, this.order.Length) + 1 : this.focus
            this.ring := true
            this.Draw()
        } else if (wParam == 32 || wParam == 13)
            this.Press(this.order[this.focus])
        return 0
    }
}
; True when this user has finished the welcome screen at some time.
WelcomedBefore() {
    all := ReadIni(ScriptPath("config.ini"))
    return all.Has("general") && GetIniValue(all["general"], "welcomed", "") != ""
}

; Carry out the choices; when a copy was made, start it and leave.
ApplyWelcome(start, icons, keep, openSetup, chosen) {
    StopOtherCopies()
    target := A_ScriptFullPath
    folder := A_ScriptDir
    if (keep) {
        old := HomeDir()
        try {
            CopyToHome(A_ScriptDir, chosen)
            SetIniValue(ScriptPath("config.ini"), "General", "Home", chosen)
            folder := chosen
            target := folder "\Hollrback.exe"
            ; A safe copy left in the earlier place would be forgotten, so its own files go now.
            if (!SameFolder(old, chosen) && !SameFolder(old, A_ScriptDir)) {
                removal := RemovalCommand(old)
                if (removal != "")
                    RunWait(A_ComSpec ' /d /c ' removal, A_Temp, "Hide")
            }
        } catch as err {
            LogErrorLine("Could not copy the program: " err.Message)
            MsgBox("Hollrback could not make its safe copy, so it will run from where it is now.", "Hollrback", "Icon!")
        }
    }
    try {
        SetIniValue(ScriptPath("config.ini"), "General", "StartWithWindows", start ? "1" : "0")
        SetIniValue(ScriptPath("config.ini"), "General", "Welcomed", WelcomeStamp())
        SetIniValue(ScriptPath("config.ini"), "General", "CopiedFrom", target != A_ScriptFullPath ? WelcomeStamp() : "")
    } catch as err {
        LogErrorLine(err.Message)
    }
    for path in [A_Desktop "\Hollrback.lnk", A_Programs "\Hollrback.lnk"] {
        try {
            if (icons)
                FileCreateShortcut(target, path, folder)
            else if (FileExist(path))
                FileDelete(path)
        } catch as err {
            LogErrorLine("Could not change a shortcut: " err.Message)
        }
    }
    ; A copy that was made starts itself and opens the walkthrough from its own arguments.
    if (target != A_ScriptFullPath) {
        Run('"' target '"' (openSetup ? " --setup" : ""), folder)
        ExitApp()
    }
}
