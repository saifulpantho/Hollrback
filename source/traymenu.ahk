; Built by Saiful Pantho
; Hollrback tray menu: window creation, row layout and input only (no drawing here).

; Callbacks supplied by the host app, window handle, canvas and menu state
global gGetState := ""
global gOnAction := ""
global gHwnd := 0
global gGui := ""
global gCanvas := ""
global gRows := []
global gHover := 0
global gPendingAction := ""
global gPendingValue := ""
global gRowY := 0
global gExpanded := ""
global gBottom := 0
global gRight := 0
global gMsgHooked := false

; Stores the host callbacks and hooks the window messages exactly once
TrayMenuInit(getState, onAction) {
    global gGetState, gOnAction, gMsgHooked
    gGetState := getState
    gOnAction := onAction
    if !gMsgHooked {
        gMsgHooked := true
        OnMessage(0x0200, TrayOnMouseMove)
        OnMessage(0x02A3, TrayOnMouseLeave)
        OnMessage(0x0202, TrayOnMouseUp)
        OnMessage(0x0006, TrayOnActivate)
        OnMessage(0x0100, TrayOnKeyDown)
    }
}

; Creates the menu window, lays out the rows and shows it at the mouse
TrayMenuShow() {
    global gGetState, gRows, gCanvas, gHwnd, gGui, gHover, gExpanded, gBottom, gRight
    if (gHwnd)
        TrayMenuClose()
    gHover := 0
    gExpanded := ""
    state := gGetState.Call()
    gRows := TrayBuildRows(state)
    gCanvas := HCanvas(344, TrayCanvasHeight(gRows))
    TrayDraw(gCanvas, gRows, gHover, state, DrawIsDark())
    ; Remember the mouse position so later redraws keep the same bottom edge
    CoordMode "Mouse", "Screen"
    MouseGetPos &mx, &my
    gRight := mx
    gBottom := my
    TrayPlaceWindow()
}

; Destroys the window and releases every resource; safe to call twice
TrayMenuClose() {
    global gHwnd, gGui, gCanvas, gHover, gExpanded, gRows
    if (gGui != "") {
        try gGui.Destroy()
    }
    gGui := ""
    gHwnd := 0
    if (gCanvas != "")
        gCanvas.Free()
    gCanvas := ""
    gRows := []
    gHover := 0
    gExpanded := ""
}

; Rebuilds the rows from fresh state, redraws and keeps the same bottom edge
TrayRedraw() {
    global gGetState, gRows, gCanvas, gHwnd, gHover, gBottom, gRight
    if (!gHwnd || gCanvas == "")
        return
    state := gGetState.Call()
    gRows := TrayBuildRows(state)
    old := gCanvas
    gCanvas := HCanvas(344, TrayCanvasHeight(gRows))
    TrayDraw(gCanvas, gRows, gHover, state, DrawIsDark())
    old.Free()
    TrayPlaceWindow()
}

; Places the window so its right edge and bottom edge sit at the anchor point
TrayPlaceWindow() {
    global gCanvas, gHwnd, gGui, gBottom, gRight
    if (gCanvas == "")
        return
    pw := gCanvas.pw
    ph := gCanvas.ph
    x := gRight - pw
    y := gBottom - ph
    TrayClampIntoWorkArea(&x, &y, pw, ph)
    gBottom := y + ph
    gRight := x + pw
    ; The first placement creates the window, later ones only move and resize it
    if (!gHwnd) {
        gGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x00080000 -DPIScale")
        gGui.Show("x" x " y" y " w" pw " h" ph)
        gHwnd := gGui.Hwnd
        WinActivate("ahk_id " gHwnd)
    } else
        gGui.Show("NoActivate x" x " y" y " w" pw " h" ph)
    gCanvas.Present(gHwnd, x, y, 255)
}
; Keeps the window fully inside the work area of the monitor under the anchor point
TrayClampIntoWorkArea(&x, &y, w, h) {
    global gRight, gBottom
    TrayWorkAreaAt(gRight, gBottom, &l, &t, &r, &b)
    x := Max(l, Min(x, r - w))
    y := Max(t, Min(y, b - h))
}

; Work area of the monitor containing the given physical point, else the primary monitor
TrayWorkAreaAt(px, py, &l, &t, &r, &b) {
    Loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
        ; The taskbar lies outside the work area, so only the horizontal and upper edges decide
        MonitorGet(A_Index, &ml, &mt, &mr, &mb)
        if (px >= ml && px <= mr && py >= mt && py <= mb)
            return
    }
    MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
}

; Number of the row under the client point, or 0 on a divider or outside
TrayRowAt(lx, ly) {
    global gRows
    for index, row in gRows {
        if (row.kind == "divider")
            continue
        if (lx >= row.x && lx <= row.x + row.w && ly >= row.y && ly <= row.y + row.h)
            return index
    }
    return 0
}

; Asks Windows to send one message when the pointer leaves the menu window
TrayTrackLeave(hwnd) {
    size := A_PtrSize = 8 ? 24 : 16
    track := Buffer(size, 0)
    NumPut("UInt", size, track, 0)
    NumPut("UInt", 0x2, track, 4)
    NumPut("Ptr", hwnd, track, 8)
    DllCall("TrackMouseEvent", "Ptr", track)
}
; Client point in logical pixels from a WM_MOUSEMOVE or WM_LBUTTONUP lParam
TrayClientPoint(lParam) {
    px := ((lParam & 0xFFFF) ^ 0x8000) - 0x8000
    py := (((lParam >> 16) & 0xFFFF) ^ 0x8000) - 0x8000
    s := DrawScale()
    if (s <= 0)
        s := 1
    return [(px / s), (py / s)]
}

; Total card height: last row bottom plus 6, minus the 14 top offset
TrayCardHeight(rows) {
    bottom := 0
    for row in rows
        bottom := row.y + row.h
    return bottom + 6 - 14
}

; Full canvas height: card height plus the 28 outer margin
TrayCanvasHeight(rows) {
    return TrayCardHeight(rows) + 28
}

; Adds one row object to the list
TrayAddRow(rows, kind, action, value, label, right, icon, on) {
    global gRowY
    rows.Push({kind: kind, action: action, value: value, label: label, right: right, icon: icon, on: on, x: 22, y: gRowY, w: 300, h: 40})
    gRowY += 40
}

; Builds every visible row from the current state, in display order
TrayBuildRows(state) {
    global gRowY, gExpanded
    gRowY := 98
    rows := []
    ; While recording the row says Stop dictation, never Start.
    TrayAddRow(rows, "item", "toggle", "", state.status = "Listening" ? "Stop dictation" : "Start dictation", state.talkKey, "mic", false)
    TrayAddRow(rows, "item", "copy", "", "Copy last dictation", "", "copy", false)
    TrayAddRow(rows, "item", "retry", "", "Try again (last recording)", "", "retry", false)
    if (state.update != "")
        TrayAddRow(rows, "item", "update", "", "Get version " state.update, "", "retry", false)
    gRowY += 10
    rows.Push({kind: "divider", action: "", value: "", label: "", right: "", icon: "", on: false, x: 14, y: gRowY, w: 316, h: 1})
    gRowY += 11
    TrayAddRow(rows, "expand", "", "dictation", "Listen with", TrayEngineRight(state, "dictation"), "ear", false)
    if (gExpanded == "dictation") {
        TrayAddRow(rows, "choice", "dictation", "cloud", "Cloud", "", "", state.dictation == "cloud")
        TrayAddRow(rows, "choice", "dictation", "windows", "Windows", "", "", state.dictation == "windows")
    }
    TrayAddRow(rows, "expand", "", "provider", "Tidy with", TrayEngineRight(state, "provider"), "spark", false)
    if (gExpanded == "provider") {
        for p in state.providers
            TrayAddRow(rows, "choice", "provider", p.id, p.name, "", "", p.id == state.provider)
    }
    TrayAddRow(rows, "expand", "", "style", "Writing style", TrayEngineRight(state, "style"), "star", false)
    if (gExpanded == "style") {
        for s in state.styles
            TrayAddRow(rows, "choice", "style", s.id, s.name, "", "", s.id == state.style)
        ; With nothing starred, say how to get more styles into this list.
        if (state.styles.Length < 2)
            TrayAddRow(rows, "item", "dashboard", "", "Star styles to list them here", "", "", false)
    }
    TrayAddRow(rows, "switch", "private", "", "Private mode", "", "lock", state.privateMode)
    gRowY += 10
    rows.Push({kind: "divider", action: "", value: "", label: "", right: "", icon: "", on: false, x: 14, y: gRowY, w: 316, h: 1})
    gRowY += 11
    TrayAddRow(rows, "item", "dashboard", "", "Open dashboard", "", "home", false)
    TrayAddRow(rows, "switch", "startup", "", "Start with Windows", "", "power", state.startWithWindows)
    TrayAddRow(rows, "exit", "exit", "", "Exit", "", "exit", false)
    return rows
}

; Right-hand caption of an expand row: current value plus an arrow that flips when open
TrayEngineRight(state, which) {
    if (which == "dictation")
        name := (state.dictation == "windows") ? "Windows" : "Cloud"
    else if (which == "style") {
        name := ""
        for s in state.styles
            if (s.id == state.style)
                name := s.name
        name := StrLen(name) > 18 ? SubStr(name, 1, 17) "…" : name
    } else
        name := TrayProviderName(state)
    return name (gExpanded == which ? " ▾" : " ▸")
}

; Display name of the currently selected provider
TrayProviderName(state) {
    for p in state.providers {
        if (p.id == state.provider)
            return p.name
    }
    return ""
}

; Mouse move handler: tracks the pointer and redraws only when the hovered row changes
TrayOnMouseMove(wParam, lParam, msg, hwnd) {
    global gHwnd, gHover, gCanvas
    if (!gHwnd || hwnd != gHwnd || gCanvas == "")
        return
    pt := TrayClientPoint(lParam)
    index := TrayRowAt(pt[1], pt[2])
    ; Every movement re-arms the leave notice, but only a new row repaints
    TrayTrackLeave(hwnd)
    if (index != gHover) {
        gHover := index
        TrayRedraw()
    }
}

; Pointer left the window: clear the hover and repaint
TrayOnMouseLeave(wParam, lParam, msg, hwnd) {
    global gHwnd, gHover, gCanvas
    if (!gHwnd || hwnd != gHwnd || gCanvas == "" || !gHover)
        return
    gHover := 0
    TrayRedraw()
}

; Left button release: act on the hit row, closing the menu first when needed
TrayOnMouseUp(wParam, lParam, msg, hwnd) {
    global gHwnd, gCanvas, gExpanded, gOnAction, gRows
    if (!gHwnd || hwnd != gHwnd || gCanvas == "")
        return
    pt := TrayClientPoint(lParam)
    TrayActivateRow(TrayRowAt(pt[1], pt[2]))
}

; Carry out the row that was clicked or chosen with the keyboard.
TrayActivateRow(index) {
    global gExpanded, gOnAction, gRows
    if (!index || index > gRows.Length)
        return
    row := gRows[index]
    if (row.kind == "expand") {
        gExpanded := (gExpanded == row.value) ? "" : row.value
        TrayRedraw()
        return
    }
    if (row.kind == "switch") {
        gOnAction.Call(row.action, "")
        TrayRedraw()
        return
    }
    if (row.kind == "choice") {
        TrayMenuClose()
        TrayArmAction(row.action, row.value)
        return
    }
    TrayMenuClose()
    TrayArmAction(row.action, "")
}

; Window losing activation closes the menu
TrayOnActivate(wParam, lParam, msg, hwnd) {
    global gHwnd
    if (!gHwnd || hwnd != gHwnd)
        return
    if (wParam & 0xFFFF)
        return
    SetTimer TrayMenuClose, -10
}

; The keyboard: arrows move, Enter or Space chooses, Escape closes.
TrayOnKeyDown(wParam, lParam, msg, hwnd) {
    global gHwnd, gHover, gRows
    if (!gHwnd || hwnd != gHwnd)
        return
    if (wParam == 27)
        TrayMenuClose()
    else if (wParam == 38 || wParam == 40) {
        ; Step to the next row that can be chosen, going round at the ends.
        step := wParam == 40 ? 1 : gRows.Length - 1
        index := gHover ? gHover : (wParam == 40 ? gRows.Length : 1)
        Loop gRows.Length {
            index := Mod(index - 1 + step, gRows.Length) + 1
            if (gRows[index].kind != "divider")
                break
        }
        gHover := index
        TrayRedraw()
    } else if (wParam == 13 || wParam == 32)
        TrayActivateRow(gHover)
}

; Queues the action to run once the menu window is gone
TrayArmAction(action, value) {
    global gPendingAction, gPendingValue
    gPendingAction := action
    gPendingValue := value
    SetTimer TrayFireAction, -10
}

; One-shot timer body that calls the host action and clears the queue
TrayFireAction() {
    global gOnAction, gPendingAction, gPendingValue
    fn := gOnAction
    act := gPendingAction
    val := gPendingValue
    gPendingAction := ""
    gPendingValue := ""
    if (fn != "")
        fn.Call(act, val)
}
