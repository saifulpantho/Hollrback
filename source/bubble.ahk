; Built by Saiful Pantho
; Bubble window: the three short message cards drawn with draw.ahk (HCanvas).

; Global state: callbacks, mode, window handle, canvas and geometry of the visible bubble.
BubbleInit(anchorFn, onTryAgain, onFix) {
    global BubbleAnchorFn := anchorFn
    global BubbleTryAgainFn := onTryAgain
    global BubbleFixFn := onFix
    global BubbleMode := "problems"
    global BubbleHwnd := 0
    global BubbleCanvas := ""
    global BubbleGui := ""
    global BubbleKind := ""
    global BubbleTickStart := 0
    global BubbleCardL := 0, BubbleCardT := 0, BubbleCardR := 0, BubbleCardB := 0
    global BubblePillL := 0, BubblePillR := 0, BubblePillT := 0, BubblePillB := 0
    global BubbleCloseL := 0, BubbleCloseR := 0, BubbleCloseT := 0, BubbleCloseB := 0
    global BubbleBandX := 0, BubbleBandY := 0, BubbleBandW := 0
    global BubbleScreenX := 0, BubbleScreenY := 0
    global BubbleOnMsgSet := false
    ; Fixed sizes: shadow margin and the small tail.
    global BubbleMargin := 14, BubbleTailSize := 12, BubbleTailOut := 6, BubbleTailBelow := true, BubbleTailX := 0
    global BubbleCardW := 0, BubbleCardH := 64, BubblePillW := 0, BubbleTitle := ""
    global BubblePad := 18, BubbleGap := 14, BubbleTile := 28, BubbleCloseW := 16, BubblePillH := 26
    global BubbleTextPx := 13, BubblePillPx := 12
}

; Which messages are allowed: "all", "problems" (default) or "off".
BubbleSetMode(mode) {
    global BubbleMode := mode
    if mode = "off"
        BubbleHide()
}

; Build and show one bubble; a new call replaces the old one.
BubbleShow(kind, isProblem := true, noteText := "") {
    global BubbleMode, BubbleKind, BubbleAnchorFn
    if BubbleMode = "off"
        return
    if BubbleMode = "problems" && !isProblem
        return
    ; Only the known kinds are drawn: retry is a note with a Try again button.
    if kind != "clipboard" && kind != "retry" && kind != "key" && kind != "nokey" && kind != "note"
        return
    BubbleHide()
    global BubbleKind := kind, BubbleNoteText := noteText
    ; Measure the card, choose the spot, then draw it.
    BubbleLayout()
    BubblePlace()
    global BubbleCanvas := HCanvas(BubbleWinW(), BubbleWinH())
    BubbleDraw()
    ; Layered window: no caption, no taskbar button, never takes focus.
    global BubbleGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08080000 -DPIScale", "HollrbackBubble")
    BubbleGui.Show("NoActivate x" BubbleScreenX " y" BubbleScreenY " w" BubbleCanvas.pw " h" BubbleCanvas.ph)
    global BubbleHwnd := BubbleGui.Hwnd
    BubbleCanvas.Present(BubbleHwnd, BubbleScreenX, BubbleScreenY)
    ; The clipboard bubble closes itself, so it gets the one shrinking-line timer.
    if kind = "clipboard" {
        global BubbleTickStart := A_TickCount
        SetTimer(BubbleTick, 50)
    } else {
        ; Other messages close by themselves too; ones with a button stay longer.
        SetTimer(BubbleHide, kind = "note" ? -12000 : -30000)
    }
    ; The mouse handler is registered once for the whole program.
    if !BubbleOnMsgSet {
        OnMessage(0x0202, BubbleOnMouse)
        global BubbleOnMsgSet := true
    }
}

; Close the bubble: kill the timer, destroy the window and free every GDI object.
BubbleHide() {
    global BubbleHwnd, BubbleGui, BubbleCanvas, BubbleKind
    SetTimer(BubbleTick, 0)
    SetTimer(BubbleHide, 0)
    if BubbleHwnd != 0 && IsObject(BubbleGui)
        BubbleGui.Destroy()
    global BubbleHwnd := 0, BubbleGui := ""
    if IsObject(BubbleCanvas)
        BubbleCanvas.Free()
    global BubbleCanvas := "", BubbleKind := ""
}

; Move a visible bubble back next to the anchor after the button moves or the DPI changes.
BubbleReposition() {
    global BubbleHwnd, BubbleCanvas
    if BubbleHwnd = 0 || !IsObject(BubbleCanvas)
        return
    BubblePlace()
    BubbleCanvas.Clear()
    BubbleDraw()
    BubbleCanvas.Present(BubbleHwnd, BubbleScreenX, BubbleScreenY)
}

; Work out the card width: padding, icon, gaps, title, optional pill button and close glyph.
BubbleLayout() {
    global BubbleCardW, BubblePillW, BubbleTitle
    BubbleTitle := BubbleTitleOf(BubbleKind)
    BubblePillW := 0
    if (BubbleKind = "retry")
        BubblePillW := BubbleTextWidth("Try again", BubblePillPx) + 24
    else if (BubbleKind = "key")
        BubblePillW := BubbleTextWidth("Fix it", BubblePillPx) + 24
    else if (BubbleKind = "nokey")
        BubblePillW := BubbleTextWidth("Add key", BubblePillPx) + 24
    BubbleCardW := BubblePad + BubbleTile + BubbleGap + BubbleTextWidth(BubbleTitle, BubbleTextPx) + (BubblePillW ? BubbleGap + BubblePillW : 0) + BubbleGap + BubbleCloseW + BubblePad
}
; Title text for each kind, matching the mockup wording.
BubbleTitleOf(kind) {
    if kind = "clipboard"
        return "On your clipboard. Press Ctrl+V"
    if kind = "note" || kind = "retry"
        return BubbleNoteText
    if kind = "nokey"
        return "Add your AI key to start talking"
    return "That key didn't work"
}

; Measure a bold string with a tiny throwaway canvas.
BubbleTextWidth(str, px) {
    cv := HCanvas(8, 8)
    width := cv.TextWidth(str, px, true)
    cv.Free()
    return width
}
; Total window width in logical pixels: card plus the transparent shadow margin.
BubbleWinW() {
    global BubbleCardW, BubbleMargin
    return BubbleCardW + 2 * BubbleMargin
}

; Total window height in logical pixels: card, margins and the tail.
BubbleWinH() {
    global BubbleCardH, BubbleMargin, BubbleTailOut
    return BubbleCardH + 2 * BubbleMargin + BubbleTailOut
}

; Draw the shadow, tail, card, icon, title, pill button, close glyph and timer line.
BubbleDraw(lineLeft := 1) {
    global BubbleCanvas, BubbleMargin, BubbleCardW, BubbleCardH, BubbleCardL, BubbleCardT
    global BubbleCardR, BubbleCardB, BubbleTile, BubbleGap, BubblePad, BubblePillW, BubblePillH
    global BubbleCloseW, BubbleTailSize, BubbleTailOut, BubbleTailBelow, BubbleTailX
    global BubbleCardCol, BubbleTextCol, BubbleTileCol, BubblePillBg, BubblePillText, BubbleCloseCol
    global BubbleTitle, BubblePillPx, BubbleTextPx, BubbleBandX, BubbleBandY, BubbleBandW
    BubbleColours()
    global BubbleCardL := BubbleMargin, BubbleCardT := BubbleMargin
    global BubbleCardR := BubbleMargin + BubbleCardW, BubbleCardB := BubbleMargin + BubbleCardH
    ; Three very transparent rounded rectangles stacked to make a soft shadow.
    BubbleCanvas.FillRound(BubbleCardL - 3, BubbleCardT + 2, BubbleCardW + 6, BubbleCardH + 6, 18, 0x12000000)
    BubbleCanvas.FillRound(BubbleCardL - 6, BubbleCardT + 4, BubbleCardW + 12, BubbleCardH + 8, 20, 0x0e000000)
    BubbleCanvas.FillRound(BubbleCardL - 9, BubbleCardT + 6, BubbleCardW + 18, BubbleCardH + 12, 22, 0x0a000000)
    ; Tail: a small diamond pointing at the floating button, below or above the card.
    if BubbleTailBelow
        BubbleCanvas.FillPolygon([[BubbleTailX - BubbleTailSize / 2, BubbleCardB - 4], [BubbleTailX + BubbleTailSize / 2, BubbleCardB - 4], [BubbleTailX, BubbleCardB + BubbleTailOut]], BubbleCardCol)
    else
        BubbleCanvas.FillPolygon([[BubbleTailX - BubbleTailSize / 2, BubbleCardT + 4], [BubbleTailX + BubbleTailSize / 2, BubbleCardT + 4], [BubbleTailX, BubbleCardT - BubbleTailOut]], BubbleCardCol)
    ; Card body.
    BubbleCanvas.FillRound(BubbleCardL, BubbleCardT, BubbleCardW, BubbleCardH, 16, BubbleCardCol)
    ; Coloured tile with the kind icon, 28x28 with radius 9.
    tileX := BubbleCardL + BubblePad, tileY := BubbleCardT + 10
    BubbleCanvas.FillRound(tileX, tileY, BubbleTile, BubbleTile, 9, BubbleTileCol)
    if BubbleKind = "clipboard"
        BubbleIconClipboardShape(tileX, tileY)
    else if BubbleKind = "retry" || BubbleKind = "note"
        BubbleIconEarShape(tileX, tileY)
    else
        BubbleIconKeyShape(tileX, tileY)
    ; Title text, one line, vertically centred, left aligned.
    textX := tileX + BubbleTile + BubbleGap
    BubbleCanvas.Text(BubbleTitle, textX, tileY, BubbleCardR - BubblePad - BubbleCloseW - BubbleGap - textX, BubbleTile, BubbleTextPx, true, BubbleTextCol, 0)
    ; Optional pill button.
    if BubblePillW {
        pillR := BubbleCardR - BubblePad - BubbleCloseW - BubbleGap
        pillL := pillR - BubblePillW
        pillT := tileY + (BubbleTile - BubblePillH) / 2
        BubbleCanvas.FillRound(pillL, pillT, BubblePillW, BubblePillH, BubblePillH / 2, BubblePillBg)
        label := BubbleKind = "retry" ? "Try again" : BubbleKind = "nokey" ? "Add key" : "Fix it"
        BubbleCanvas.Text(label, pillL, pillT, BubblePillW, BubblePillH, BubblePillPx, true, BubblePillText, 1)
        global BubblePillL := pillL, BubblePillR := pillR, BubblePillT := pillT, BubblePillB := pillT + BubblePillH
    }
    ; Close glyph: two thin strokes forming an x.
    closeX := BubbleCardR - BubblePad - BubbleCloseW / 2
    closeY := tileY + BubbleTile / 2
    BubbleCanvas.Line(closeX - 4, closeY - 4, closeX + 4, closeY + 4, 1.6, BubbleCloseCol)
    BubbleCanvas.Line(closeX - 4, closeY + 4, closeX + 4, closeY - 4, 1.6, BubbleCloseCol)
    global BubbleCloseL := closeX - 6, BubbleCloseR := closeX + 6, BubbleCloseT := closeY - 6, BubbleCloseB := closeY + 6
    ; Shrinking timer line only on the self closing clipboard bubble.
    if BubbleKind = "clipboard" {
        global BubbleBandX := BubbleCardL + 14, BubbleBandY := BubbleCardB - 6
        global BubbleBandW := BubbleCardW - 28
        BubbleCanvas.FillRound(BubbleBandX, BubbleBandY, BubbleBandW, 2, 1, BubbleCardCol)
        BubbleCanvas.FillRound(BubbleBandX, BubbleBandY, BubbleBandW * lineLeft, 2, 1, 0x801E9486)
    }
}

; Pick the colours for the current theme and kind.
BubbleColours() {
    global BubbleCardCol, BubbleTextCol, BubbleTileCol, BubblePillBg, BubblePillText, BubbleCloseCol
    if DrawIsDark() {
        global BubbleCardCol := 0xFF2E3137, BubbleTextCol := 0xFFF2F2F2
        global BubblePillBg := 0xFF4A3A22, BubblePillText := 0xFFFFB45C
    } else {
        global BubbleCardCol := 0xFFFFFFFF, BubbleTextCol := 0xFF14302E
        global BubblePillBg := 0xFFFFE9CC, BubblePillText := 0xFF8A4600
    }
    global BubbleTileCol := BubbleKind = "clipboard" ? 0xFF1E9486 : 0xFFD43A4A
    ; Close glyph at about 55 percent of the text colour.
    global BubbleCloseCol := (BubbleTextCol & 0xFF000000) | (((BubbleTextCol >> 16 & 0xFF) * 140 // 255 << 16) | ((BubbleTextCol >> 8 & 0xFF) * 140 // 255 << 8) | (BubbleTextCol & 0xFF) * 140 // 255)
}

; Shrink the 24 unit mockup coordinates into the 28 pixel tile.
BubbleK(v) {
    return v * 28 / 24
}

; Clipboard icon: back corner plus a rounded front sheet.
BubbleIconClipboardShape(tx, ty) {
    global BubbleCanvas
    BubbleCanvas.PolyLine([[tx + BubbleK(18.7), ty + BubbleK(9.3)], [tx + BubbleK(18.7), ty + BubbleK(5.8)], [tx + BubbleK(4.7), ty + BubbleK(5.8)], [tx + BubbleK(4.7), ty + BubbleK(18.7)], [tx + BubbleK(9.3), ty + BubbleK(18.7)]], 1.8, 0xFFFFFFFF)
    BubbleCanvas.StrokeRound(tx + BubbleK(9.3), ty + BubbleK(9.3), BubbleK(12), BubbleK(12), 2, 1.8, 0xFFFFFFFF)
}

; Ear icon: big arc, hook curve and small semicircle, from the mockup path.
BubbleIconEarShape(tx, ty) {
    global BubbleCanvas
    BubbleCanvas.Arc(tx + BubbleK(6), ty + BubbleK(2.5), BubbleK(12), BubbleK(12), 180, 240, 1.8, 0xFFFFFFFF)
    BubbleCanvas.Curve(tx + BubbleK(15), ty + BubbleK(13.7), [[tx + BubbleK(13.6), ty + BubbleK(14.5), tx + BubbleK(13), ty + BubbleK(15.4), tx + BubbleK(13), ty + BubbleK(17)]], 1.8, 0xFFFFFFFF)
    BubbleCanvas.Arc(tx + BubbleK(7), ty + BubbleK(14), BubbleK(6), BubbleK(6), 0, 180, 1.8, 0xFFFFFFFF)
}

; Key icon: ring, diagonal shaft and one tooth.
BubbleIconKeyShape(tx, ty) {
    global BubbleCanvas
    BubbleCanvas.StrokeEllipse(tx + BubbleK(3), ty + BubbleK(11), BubbleK(8), BubbleK(8), 1.8, 0xFFFFFFFF)
    BubbleCanvas.Line(tx + BubbleK(11), ty + BubbleK(12), tx + BubbleK(20), ty + BubbleK(3), 1.8, 0xFFFFFFFF)
    BubbleCanvas.Line(tx + BubbleK(17), ty + BubbleK(6), tx + BubbleK(20), ty + BubbleK(9), 1.8, 0xFFFFFFFF)
}

; Choose where the bubble window goes: above the button when there is room, else below, else bottom right.
BubblePlace() {
    global BubbleTailBelow, BubbleTailX, BubbleScreenX, BubbleScreenY
    scale := A_ScreenDPI / 96
    anchor := IsObject(BubbleAnchorFn) ? BubbleAnchorFn() : ""
    winW := Ceil(BubbleWinW() * scale), winH := Ceil(BubbleWinH() * scale)
    margin := Round(BubbleMargin * scale)
    BubbleTailBelow := true
    if IsObject(anchor) {
        ; Work in physical pixels, on the monitor that holds the button.
        centre := anchor.x + anchor.w // 2
        BubbleWorkArea(centre, anchor.y + anchor.h // 2, &left, &top, &right, &bottom)
        BubbleScreenX := Max(left, Min(centre - winW // 2, right - winW))
        BubbleScreenY := anchor.y - winH + margin - Round(2 * scale)
        if (BubbleScreenY + margin < top) {
            BubbleTailBelow := false
            BubbleScreenY := anchor.y + anchor.h - margin + Round(2 * scale)
        }
        ; Keep the tail under the middle of the button as far as the card corners allow.
        BubbleTailX := Max(BubbleMargin + 22, Min((centre - BubbleScreenX) / scale, BubbleMargin + BubbleCardW - 22))
    } else {
        MonitorGetWorkArea(MonitorGetPrimary(), &left, &top, &right, &bottom)
        BubbleScreenX := right - winW
        BubbleScreenY := bottom - winH
        BubbleTailX := BubbleMargin + BubbleCardW / 2
    }
}

; Find the work area of the monitor under a screen point.
BubbleWorkArea(px, py, &left, &top, &right, &bottom) {
    MonitorGetWorkArea(MonitorGetPrimary(), &left, &top, &right, &bottom)
    Loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if (px >= l && px < r && py >= t && py < b) {
            MonitorGetWorkArea(A_Index, &left, &top, &right, &bottom)
            return
        }
    }
}

; Redraw the clipboard bubble's shrinking line and close the bubble after six seconds.
BubbleTick() {
    left := 1 - (A_TickCount - BubbleTickStart) / 6000
    if (left <= 0 || !IsObject(BubbleCanvas)) {
        BubbleHide()
        return
    }
    BubbleCanvas.Clear()
    BubbleDraw(left)
    BubbleCanvas.Present(BubbleHwnd, BubbleScreenX, BubbleScreenY)
}

; Handle a click on the bubble: close mark, pill button, or anywhere on the clipboard note.
BubbleOnMouse(wParam, lParam, msg, hwnd) {
    if (!IsSet(BubbleHwnd) || !BubbleHwnd || hwnd != BubbleHwnd)
        return
    scale := A_ScreenDPI / 96
    x := (lParam & 0xFFFF) / scale, y := ((lParam >> 16) & 0xFFFF) / scale
    if (x >= BubbleCloseL - 4 && x <= BubbleCloseR + 4 && y >= BubbleCloseT - 4 && y <= BubbleCloseB + 4) {
        BubbleHide()
    } else if (BubblePillW && x >= BubblePillL && x <= BubblePillR && y >= BubblePillT && y <= BubblePillB) {
        action := BubbleKind = "retry" ? BubbleTryAgainFn : BubbleFixFn
        BubbleHide()
        SetTimer(() => action(), -10)
    } else if (BubbleKind = "clipboard") {
        BubbleHide()
    }
    return 0
}
