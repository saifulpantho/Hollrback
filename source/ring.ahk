; Built by Saiful Pantho
; Two rings that spread from the floating button, so it is easy to find.

; Start the two rings around the button; the drawing window exists only while they move.
RingPulse() {
    global ringGui, ringCanvas, ringStart, ringX, ringY
    anchor := ButtonAnchor()
    if !IsObject(anchor)
        return
    RingStop()
    size := 140
    ringCanvas := HCanvas(size, size)
    ringX := anchor.x + anchor.w // 2 - ringCanvas.pw // 2
    ringY := anchor.y + anchor.h // 2 - Round(size * A_ScreenDPI / 96) // 2
    ; Clicks pass through the rings and they never take the keyboard.
    ringGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x080800A0 -DPIScale", "HollrbackRing")
    ringGui.Show("NoActivate x" ringX " y" ringY " w" ringCanvas.pw " h" ringCanvas.pw)
    ringStart := A_TickCount
    SetTimer(RingTick, 30)
    RingTick()
}

; Draw one frame: each ring grows and fades, the second after the first.
RingTick() {
    global ringGui, ringCanvas, ringStart, ringX, ringY
    if !IsSet(ringCanvas) || !IsObject(ringCanvas) {
        SetTimer(RingTick, 0)
        return
    }
    elapsed := A_TickCount - ringStart
    if (elapsed >= 1400) {
        RingStop()
        return
    }
    ringCanvas.Clear()
    progress := Mod(elapsed, 700) / 700
    width := 36 + 96 * progress
    alpha := Round(255 * (1 - progress)) << 24
    ; A dark edge under the orange keeps the ring visible on light and dark screens.
    ringCanvas.StrokeEllipse(70 - width / 2, 70 - width / 2, width, width, 7, (alpha >> 1 & 0xFF000000) | 0x14302E)
    ringCanvas.StrokeEllipse(70 - width / 2, 70 - width / 2, width, width, 4, alpha | 0xFF8A00)
    ringCanvas.Present(ringGui.Hwnd, ringX, ringY)
}

; Remove the rings and free their memory.
RingStop() {
    global ringGui, ringCanvas
    SetTimer(RingTick, 0)
    if IsSet(ringGui) && IsObject(ringGui)
        ringGui.Destroy()
    ringGui := ""
    if IsSet(ringCanvas) && IsObject(ringCanvas)
        ringCanvas.Free()
    ringCanvas := ""
}
