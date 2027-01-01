; Built by Saiful Pantho
; Windows mode: voice typing (Win+H) writes into our own unseen box, then the words are handed back.

; Open the box and start voice typing; onDone gets the words. False when already open.
WinModeStart(onDone) {
    global gWinMode
    if WinModeActive()
        return false
    gWinMode := {onDone: onDone, listening: true, sentAt: 0, stopAt: 0, last: "", changedAt: 0}
    ; Voice typing needs a focused text box, so there is one, but nobody sees it or clicks it.
    box := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x80020", "Hollrback")
    ; A rich text box keeps the words Windows is still guessing inside itself, not in a floating note.
    DllCall("LoadLibrary", "Str", "Msftedit.dll", "Ptr")
    gWinMode.edit := box.AddCustom("ClassRICHEDIT50W w420 h90 +0x10044")
    ; Turn on the Windows text services that voice typing writes through.
    SendMessage(0x4CC, 0x10000, 0x10000, gWinMode.edit)
    box.OnEvent("Close", (*) => SessionCancel())
    box.OnEvent("Escape", (*) => SessionCancel())
    gWinMode.box := box
    ; Make it fully see-through before it is shown, so it never flashes.
    WinSetTransparent(0, box.Hwnd)
    box.Show("Center")
    ; Voice typing writes where the focus is, so without the focus nothing is started.
    WinActivate(box)
    if !WinWaitActive(box, , 1) {
        WinModeClose()
        return false
    }
    gWinMode.edit.Focus()
    Send("#h")
    gWinMode.sentAt := A_TickCount
    ; Voice typing gives up when the user clicks away, so watch for that.
    gWinMode.away := 0
    SetTimer(WinModeWatch, 200)
    ; Stop by itself after five minutes.
    SetTimer(WinModeStop, -300000)
    return true
}

; True once the key is released and the last words are on their way.
WinModeFinishing() {
    global gWinMode
    return WinModeActive() && gWinMode.HasOwnProp("stopping")
}

; True while the box is open, listening or finishing.
WinModeActive() {
    global gWinMode
    return IsSet(gWinMode) && IsObject(gWinMode)
}

; Stop voice typing and wait for the last words to arrive.
WinModeStop() {
    global gWinMode
    if !WinModeActive() || !gWinMode.listening || gWinMode.HasOwnProp("stopping")
        return
    mine := gWinMode
    mine.stopping := true
    SetTimer(WinModeWatch, 0)
    ButtonSetState("writing")
    ; Keep listening 1 second after release, or the last words are lost; a timer leaves the talk key free.
    SetTimer(WinModeRelease.Bind(mine), -1000)
}

; Switch voice typing off and start waiting for the last words.
WinModeRelease(mine) {
    global gWinMode
    ; The box may have been cancelled, or a new one opened, during the wait.
    if (!WinModeActive() || gWinMode != mine)
        return
    mine.listening := false
    SetTimer(WinModeStop, 0)
    ; Win+H switches voice typing on and off, so only press it while our box still has the focus.
    if WinActive(gWinMode.box)
        Send("#h")
    gWinMode.stopAt := gWinMode.changedAt := A_TickCount
    gWinMode.last := ControlGetText(gWinMode.edit)
    SetTimer(WinModeTick, 200)
}

; End the dictation and keep the words once the box has lost the focus twice in a row.
WinModeWatch() {
    global gWinMode
    if !WinModeActive() {
        SetTimer(WinModeWatch, 0)
        return
    }
    gWinMode.away := WinActive(gWinMode.box) ? 0 : gWinMode.away + 1
    if (gWinMode.away >= 2)
        WinModeStop()
}

; Close the box and throw the words away.
WinModeCancel() {
    global gWinMode
    if !WinModeActive()
        return
    if (gWinMode.listening && WinActive(gWinMode.box))
        Send("#h")
    WinModeClose()
}

; Stop the timers, destroy the box and forget the state.
WinModeClose() {
    global gWinMode
    SetTimer(WinModeStop, 0)
    SetTimer(WinModeWatch, 0)
    SetTimer(WinModeTick, 0)
    gWinMode.box.Destroy()
    gWinMode := ""
}

; Finish once the words have stopped changing, or after five seconds.
WinModeTick() {
    global gWinMode
    if !WinModeActive() {
        SetTimer(WinModeTick, 0)
        return
    }
    words := ControlGetText(gWinMode.edit)
    if (words != gWinMode.last) {
        gWinMode.last := words
        gWinMode.changedAt := A_TickCount
    }
    waited := A_TickCount - gWinMode.stopAt
    settled := A_TickCount - gWinMode.changedAt >= 800 && waited >= 1500
    if (!settled && waited < 5000)
        return
    ; Keep the callback before the state is cleared.
    onDone := gWinMode.onDone
    WinModeClose()
    onDone.Call(Trim(words, " `t`r`n"))
}
