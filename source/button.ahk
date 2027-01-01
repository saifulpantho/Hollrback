; Built by Saiful Pantho
; Create the floating dictation button window and keep its position.

; Create the layered button window once and hand it to the drawing library.
ButtonInit(onClick, contextMenu) {
    global btnGui, btnCallback, btnState, btnSizePx, btnOpacity
    global btnPillX, btnPillY, btnPillPx, btnShown, btnDragging, btnDragMoved
    global btnDragStartCursorX, btnDragStartCursorY, btnDragOffsetX, btnDragOffsetY

    ; Reuse the window and the new callback when the button already exists.
    if (IsObject(btnGui)) {
        btnCallback := onClick
        return
    }

    ; The contextMenu argument is ignored on purpose; right clicks open the tray menu.
    ; Store the click callback and start from the ready look.
    btnCallback := onClick
    btnState := "ready"
    btnSizePx := 36
    btnOpacity := 100
    ; The saved position is the top left of the square pill in physical pixels.
    btnPillX := 0
    btnPillY := 0
    btnPillPx := btn_Px(btnSizePx)
    btnShown := false
    btnDragging := false
    btnDragMoved := false
    btnDragStartCursorX := 0
    btnDragStartCursorY := 0
    btnDragOffsetX := 0
    btnDragOffsetY := 0

    ; Create the layered, no-activate tool window that never takes focus.
    btnGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08080000 -DPIScale", "Dictation Button")
    btnGui.MarginX := 0
    btnGui.MarginY := 0

    ; Load the saved position, or use the bottom right corner, and keep it on screen.
    if (!btn_LoadPosition(&btnPillX, &btnPillY))
        btn_DefaultPosition(btnPillPx, btnPillPx, &btnPillX, &btnPillY)
    btn_ClampPosition(btnPillX, btnPillY, btnPillPx, btnPillPx, &btnPillX, &btnPillY)
    ; Connect the mouse to the button.
    OnMessage(0x0200, btn_OnMouseMove)
    OnMessage(0x0201, btn_OnLButtonDown)
    OnMessage(0x0202, btn_OnLButtonUp)
    OnMessage(0x0204, btn_OnRButtonDown)
    OnMessage(0x0205, btn_OnRButtonUp)
    ; A monitor being unplugged or resized must not strand the button off screen.
    OnMessage(0x007E, (*) => SetTimer(btn_Rehome, -1500))

    ; Show the window at the stored corner before anything is drawn into it.
    btn_Show()

    ; Give the window to the drawing library and paint the first frame.
    ArtInit(btnGui.Hwnd)
    ArtSetStyle(btnSizePx / 46, btnOpacity)
    btn_ApplyPosition()
    ArtSetState(btnState)
}

; Change the button state and let the drawing library repaint it.
ButtonSetState(state) {
    global btnState

    ; Ignore state updates before the window exists.
    if (!IsObject(btnGui))
        return
    ; Accept only the five known names and fall back to ready.
    newState := "ready"
    if (state = "listening" || state = "writing" || state = "done" || state = "error")
        newState := state
    ; Store the name and hand it to the drawing library.
    btnState := newState
    ArtSetState(newState)
    ; The check mark and the red problem look go back to the white logo by themselves.
    SetTimer(btn_BackToReady, newState = "done" ? -1000 : newState = "error" ? -2000 : 0)
}

; Return the button to the white ready logo after a done or problem look.
btn_BackToReady() {
    ButtonSetState("ready")
}

; Apply the saved visibility, size and opacity from the application settings.
ButtonApply(show, size, opacity) {
    global btnGui, btnSizePx, btnOpacity, btnPillPx, btnShown

    ; Do nothing until the button window exists.
    if (!IsObject(btnGui))
        return
    ; Map the size name to its logical pixel width.
    requestedSize := "medium"
    if (size = "small" || size = "large")
        requestedSize := size
    btnSizePx := btn_GetSizePx(requestedSize)
    ; Keep the physical pill size in step with the DPI.
    btnPillPx := btn_Px(btnSizePx)
    ; Clamp opacity into the promised thirty to one hundred percent range.
    newOpacity := Round(opacity + 0)
    if (newOpacity < 30)
        newOpacity := 30
    if (newOpacity > 100)
        newOpacity := 100
    btnOpacity := newOpacity
    ; Push the new size and opacity into the drawing library.
    ArtSetStyle(btnSizePx / 46, btnOpacity)
    ; Re-centre the pill so it stays where the user left it.
    btn_ApplyPosition()
    ; Hide the button when visibility zero is requested.
    if (show = 0) {
        btnGui.Hide()
        btnShown := false
        BubbleReposition()
        return
    }
    ; Show the window without activation and paint it again.
    btn_Show()
    btn_ApplyPosition()
}

; Bring the button on screen, in front, and pulse two rings so the user can find it.
ButtonFlash() {
    global btnGui, btnPillX, btnPillY, btnPillPx

    ; Do nothing until the button window exists.
    if (!IsObject(btnGui))
        return
    ; Move the pill to the default corner only when no monitor shows it.
    if (!btn_IsOnScreen()) {
        btn_DefaultPosition(btnPillPx, btnPillPx, &btnPillX, &btnPillY)
        btn_ClampPosition(btnPillX, btnPillY, btnPillPx, btnPillPx, &btnPillX, &btnPillY)
        btn_SavePosition()
    }
    ; Show the pill even when the settings had hidden it, above other windows.
    btn_Show()
    btn_ApplyPosition()
    try WinSetAlwaysOnTop(true, btnGui.Hwnd)
    try WinMoveTop(btnGui.Hwnd)
    RingPulse()
    ; A button the user keeps hidden goes away again shortly after.
    SetTimer(btn_HideAgain, -6000)
    ; Keep the message bubble beside the pill.
    BubbleReposition()
}

; Hide the button again when the settings say it should not be showing.
btn_HideAgain() {
    global btnGui, btnShown, sessionPhase
    if (LoadAppConfig().showButton != 0)
        return
    ; Wait while a dictation is using the button to show what is happening.
    if (sessionPhase != "idle") {
        SetTimer(btn_HideAgain, -3000)
        return
    }
    btnGui.Hide()
    btnShown := false
    BubbleReposition()
}

; Return the pill rectangle in physical screen pixels, or "" when it is not shown.
ButtonAnchor() {
    global btnGui, btnShown, btnPillX, btnPillY, btnPillPx

    ; Report nothing until the window exists and is shown.
    if (!IsObject(btnGui) || !btnShown)
        return ""
    ; Describe the idle square pill at its saved top left corner.
    return {x: btnPillX, y: btnPillY, w: btnPillPx, h: btnPillPx}
}

; Convert a logical pixel size into physical pixels using the system DPI.
btn_Px(logicalPx) {
    return Round(logicalPx * A_ScreenDPI / 96)
}

; Turn a size name into the pill size: small 28, medium 36, large 46.
btn_GetSizePx(sizeName) {
    return sizeName = "small" ? 28 : sizeName = "large" ? 46 : 36
}

; Read the mouse position in screen pixels.
btn_GetCursorPos(&cursorX, &cursorY) {
    point := Buffer(8)
    DllCall("GetCursorPos", "Ptr", point)
    cursorX := NumGet(point, 0, "Int")
    cursorY := NumGet(point, 4, "Int")
}

; Pull the button back onto a visible screen after the monitors change.
btn_Rehome() {
    global btnPillX, btnPillY, btnPillPx, btnShown
    if (!IsObject(btnGui))
        return
    btn_ClampPosition(btnPillX, btnPillY, btnPillPx, btnPillPx, &btnPillX, &btnPillY)
    if (btnShown) {
        btn_Show()
        btn_ApplyPosition()
    }
    BubbleReposition()
}

; Show the window at the stored pill position without taking activation.
btn_Show() {
    global btnGui, btnPillX, btnPillY, btnPillPx, btnShown
    btnGui.Show("NoActivate x" . btnPillX . " y" . btnPillY . " w" . btnPillPx . " h" . btnPillPx)
    btnShown := true
}

; Move the drawing surface so the pill centre matches the stored pill position.
btn_ApplyPosition() {
    global btnPillX, btnPillY, btnPillPx
    half := btnPillPx // 2
    ArtPlace(btnPillX + half, btnPillY + half)
}

; Tell the drawing surface whether any monitor currently shows the pill.
btn_IsOnScreen() {
    global btnPillX, btnPillY, btnPillPx
    Loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &left, &top, &right, &bottom)
        if (btnPillX < right && btnPillX + btnPillPx > left && btnPillY < bottom && btnPillY + btnPillPx > top)
            return true
    }
    return false
}

; Choose the monitor with the largest overlap or the nearest centre.
btn_FindMonitor(x, y, w, h) {
    monitorCount := MonitorGetCount()
    centerX := x + w // 2
    centerY := y + h // 2
    bestIndex := 1
    bestOverlap := -1
    bestDistance := -1

    ; Check every visible monitor's work area.
    Loop monitorCount {
        MonitorGetWorkArea(A_Index, &left, &top, &right, &bottom)
        ; Calculate the overlap area between the rectangle and this work area.
        overlapX := Min(x + w, right) - Max(x, left)
        overlapY := Min(y + h, bottom) - Max(y, top)
        ; Remove negative overlap values from rectangles outside this monitor.
        if (overlapX < 0)
            overlapX := 0
        ; Remove negative vertical overlap values from outside rectangles.
        if (overlapY < 0)
            overlapY := 0
        overlapArea := overlapX * overlapY
        ; Calculate how far the rectangle centre is from this monitor centre.
        monitorCenterX := left + (right - left) // 2
        monitorCenterY := top + (bottom - top) // 2
        distanceX := centerX - monitorCenterX
        distanceY := centerY - monitorCenterY
        distance := distanceX * distanceX + distanceY * distanceY
        ; Prefer more overlap, then the nearest monitor when there is no overlap.
        if (overlapArea > bestOverlap || (overlapArea = bestOverlap && overlapArea = 0 && (bestDistance < 0 || distance < bestDistance))) {
            bestOverlap := overlapArea
            bestDistance := distance
            bestIndex := A_Index
        }
    }
    return bestIndex
}

; Clamp a rectangle fully into the work area of its best visible monitor.
btn_ClampPosition(x, y, w, h, &clampedX, &clampedY) {
    monitorIndex := btn_FindMonitor(x, y, w, h)
    MonitorGetWorkArea(monitorIndex, &left, &top, &right, &bottom)
    maxX := right - w
    maxY := bottom - h

    ; Handle a work area narrower than the rectangle without pushing it off screen.
    if (maxX < left)
        maxX := left
    ; Handle a work area shorter than the rectangle without pushing it off screen.
    if (maxY < top)
        maxY := top
    clampedX := x
    clampedY := y
    ; Apply the left limit to the horizontal coordinate.
    if (clampedX < left)
        clampedX := left
    ; Apply the right limit to the horizontal coordinate.
    if (clampedX > maxX)
        clampedX := maxX
    ; Apply the top limit to the vertical coordinate.
    if (clampedY < top)
        clampedY := top
    ; Apply the bottom limit to the vertical coordinate.
    if (clampedY > maxY)
        clampedY := maxY
}

; Calculate the default bottom-right position above the taskbar.
btn_DefaultPosition(w, h, &x, &y) {
    MonitorGetWorkArea(1, &left, &top, &right, &bottom)
    margin := btn_Px(16)
    x := right - w - margin
    y := bottom - h - margin
    ; Clamp in case the primary work area is smaller than expected.
    btn_ClampPosition(x, y, w, h, &clampedX, &clampedY)
    x := clampedX
    y := clampedY
}

; Read a saved pill position and reject missing or non-numeric values.
btn_LoadPosition(&x, &y) {
    iniPath := ScriptPath("data\button.ini")
    ; Refuse to load when the settings file does not exist.
    if (!FileExist(iniPath))
        return false
    ; Read both coordinates from the button section.
    xText := IniRead(iniPath, "button", "x", "")
    yText := IniRead(iniPath, "button", "y", "")
    ; Only accept whole numbers for both saved coordinates.
    if (!RegExMatch(xText, "^-?[0-9]+$") || !RegExMatch(yText, "^-?[0-9]+$"))
        return false
    x := xText + 0
    y := yText + 0
    return true
}

; Save the current pill position into the script data folder.
btn_SavePosition() {
    dataDir := ScriptPath("data")
    DirCreate(dataDir)
    iniPath := dataDir . "\button.ini"
    ; Write both coordinates while ignoring an unexpected disk error.
    try {
        IniWrite(Round(btnPillX), iniPath, "button", "x")
        IniWrite(Round(btnPillY), iniPath, "button", "y")
    } catch {
        ; A failed position save only affects the next launch.
    }
}

; Start a drag when the left button is pressed on the button window.
btn_OnLButtonDown(wParam, lParam, msg, hwnd) {
    global btnShown, btnGui, btnDragging, btnDragMoved
    global btnDragStartCursorX, btnDragStartCursorY, btnDragOffsetX, btnDragOffsetY

    ; Ignore presses when the button is not shown.
    if (!btnShown)
        return
    ; Ignore presses that are not on the button window.
    if (hwnd != btnGui.Hwnd)
        return

    ; Start tracking a possible drag when the button was pressed.
    btnDragging := true
    btnDragMoved := false
    ; Read the cursor and the pill position to calculate the grab offset.
    btn_GetCursorPos(&cursorX, &cursorY)
    btnDragStartCursorX := cursorX
    btnDragStartCursorY := cursorY
    btnDragOffsetX := cursorX - btnPillX
    btnDragOffsetY := cursorY - btnPillY
    ; Capture the mouse so movement outside the window still arrives.
    DllCall("SetCapture", "Ptr", hwnd)
    return 0
}

; Move the pill while the left button is held and dragging.
btn_OnMouseMove(wParam, lParam, msg, hwnd) {
    global btnShown, btnDragging, btnDragMoved, btnPillX, btnPillY, btnPillPx
    global btnDragOffsetX, btnDragOffsetY

    ; Ignore mouse moves when no button drag is active.
    if (!btnShown || !btnDragging)
        return
    ; Stop the drag when the left button is no longer physically down.
    if ((wParam & 1) = 0) {
        btnDragging := false
        DllCall("ReleaseCapture")
        ; Save a moved pill if the release message was lost.
        if (btnDragMoved) {
            btn_SavePosition()
            btnDragMoved := false
            ; Bring the message bubble back beside the moved pill.
            BubbleReposition()
        }
        return 0
    }
    ; Read the cursor and start dragging after a tiny movement threshold.
    btn_GetCursorPos(&cursorX, &cursorY)
    ; Check whether the pointer moved far enough to count as a drag.
    if (!btnDragMoved) {
        deltaX := cursorX - btnDragStartCursorX
        deltaY := cursorY - btnDragStartCursorY
        ; Treat movement beyond three pixels as a drag instead of a click.
        if (Abs(deltaX) > 3 || Abs(deltaY) > 3)
            btnDragMoved := true
    }
    ; Move the pill only after the drag threshold has been crossed.
    if (btnDragMoved) {
        newX := cursorX - btnDragOffsetX
        newY := cursorY - btnDragOffsetY
        ; Keep the pill inside a visible monitor work area.
        btn_ClampPosition(newX, newY, btnPillPx, btnPillPx, &newX, &newY)
        btnPillX := newX
        btnPillY := newY
        ; Redraw the pill at its new screen position.
        btn_ApplyPosition()
    }
    return 0
}

; Finish a drag or run the callback when the left button is released.
btn_OnLButtonUp(wParam, lParam, msg, hwnd) {
    global btnShown, btnGui, btnDragging, btnDragMoved, btnCallback

    ; Ignore releases when the button is not shown.
    if (!btnShown)
        return
    ; Ignore releases that are not finishing a button press.
    if (!btnDragging)
        return
    ; Release mouse capture and end the drag state.
    DllCall("ReleaseCapture")
    btnDragging := false
    ; Save the moved position after a drag.
    if (btnDragMoved) {
        btn_SavePosition()
        btnDragMoved := false
        ; Bring the message bubble back beside the moved pill.
        BubbleReposition()
        return 0
    }
    ; A click without dragging invokes the supplied callback.
    if (IsObject(btnCallback))
        btnCallback.Call()
    return 0
}

; Suppress the default right-button press on the button window.
btn_OnRButtonDown(wParam, lParam, msg, hwnd) {
    global btnShown, btnGui

    ; Ignore presses when the button is not shown.
    if (!btnShown)
        return
    ; Swallow right-button presses on the button window.
    if (hwnd = btnGui.Hwnd)
        return 0
}

; Show the tray menu after a right click on the button window.
btn_OnRButtonUp(wParam, lParam, msg, hwnd) {
    global btnShown, btnGui

    ; Ignore releases when the button is not shown.
    if (!btnShown)
        return
    ; Show the menu only for the button window.
    if (hwnd = btnGui.Hwnd) {
        TrayMenuShow()
        return 0
    }
}
