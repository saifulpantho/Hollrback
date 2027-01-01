; Built by Saiful Pantho

; Sets up every global the pill animation needs and creates the first canvas
ArtInit(hwnd) {
    global ArtHwnd := hwnd
    global ArtScale := 1.0
    global ArtAlpha := 255
    global ArtCx := 0
    global ArtCy := 0
    global ArtState := "ready"
    global ArtCanvas := ""
    global ArtT0 := 0
    global ArtTickOn := false
    global ArtPeriod := 15
    ; The picture on screen and the one the current change started from.
    global ArtCur := MorphCopy(MorphShape("ready", 0))
    global ArtFrom := ArtCur
    ArtEnsureCanvas()
    ArtDraw()
}

; Starts a new state, easing from whatever is on screen right now
ArtSetState(state) {
    global ArtState, ArtT0, ArtCanvas, ArtTickOn, ArtCur, ArtFrom
    ; Only the five known states are accepted
    if (state != "ready" && state != "listening" && state != "writing" && state != "done" && state != "error")
        return
    global btnShown
    ; A hidden button is not animated; only the picture it will show later is kept.
    if (IsSet(btnShown) && !btnShown) {
        ArtState := state
        ArtT0 := A_TickCount - 1000
        ArtCur := MorphCopy(MorphShape(state, 1000))
        ArtTickOn := false
        SetTimer(ArtTick, 0)
        ArtRelease()
        return
    }
    ArtEnsureCanvas()
    ; The change starts from whatever is on screen right now.
    ArtFrom := ArtCur
    ArtState := state
    ArtT0 := A_TickCount
    ArtTickOn := true
    ArtSetPeriod(15)
}

; Sets how often a frame is drawn: 15 ms while changing state, 30 ms for steady loops
ArtSetPeriod(ms) {
    global ArtPeriod := ms
    SetTimer(ArtTick, ms)
}

; Moves the pill to new screen pixels and redraws at once
ArtPlace(centerX, centerY) {
    global ArtCx := centerX
    global ArtCy := centerY
    ArtEnsureCanvas()
    ArtDraw()
    ArtRelease()
}

; Frees the drawing surface while nothing moves; the window keeps its last picture
ArtRelease() {
    global ArtCanvas, ArtTickOn
    if (!ArtTickOn)
        ArtCanvas := ""
}

; Sets the size factor and window alpha (alpha is a percent 30..100)
ArtSetStyle(sizeFactor, alpha) {
    global ArtScale, ArtAlpha, ArtCanvas
    ; The animation timer must not draw while the surface is being swapped.
    wasCritical := A_IsCritical
    Critical("On")
    ArtScale := sizeFactor
    ArtAlpha := Round(alpha * 255 / 100)
    ArtCanvas := ""
    ArtDraw()
    ArtRelease()
    Critical(wasCritical)
}

; Creates the canvas only when one is needed
ArtEnsureCanvas() {
    global ArtCanvas, ArtScale
    if !IsObject(ArtCanvas)
        ArtCanvas := HCanvas(140 * ArtScale, 80 * ArtScale)
}

; Draws the current picture and shows it
ArtDraw() {
    global ArtCanvas, ArtScale, ArtHwnd, ArtCx, ArtCy, ArtAlpha, ArtCur
    ; Keep our own hold on the surface in case a timer releases it part way through.
    ArtEnsureCanvas()
    canvas := ArtCanvas
    ButtonDrawFrame(canvas, ArtCur, ArtScale)
    canvas.Present(ArtHwnd, ArtCx - canvas.pw // 2, ArtCy - canvas.ph // 2, ArtAlpha)
}

; Advances the animation one step and stops the timer when nothing moves
ArtTick() {
    global ArtState, ArtT0, ArtCur, ArtFrom
    global ArtCanvas, ArtTickOn, ArtPeriod
    t := A_TickCount - ArtT0
    ; The picture is part way from the old one to the new one.
    ArtCur := MorphBlend(ArtFrom, MorphShape(ArtState, t), t)
    if (ArtState = "error" && t < 500)
        ArtCur.shakeX := ArtShake(t / 500)
    moving := (t < 280) || (ArtState = "listening") || (ArtState = "writing") || (ArtState = "error" && t < 500)
    ArtDraw()
    ; Once the change has settled, the looping animations need fewer frames
    if (t >= 500 && ArtPeriod != 30)
        ArtSetPeriod(30)
    ; Nothing left to move: stop the timer and free the drawing surface
    if !moving {
        ArtTickOn := false
        SetTimer(ArtTick, 0)
        ArtRelease()
    }
}

; Cubic ease in out used for every state transition
ArtEase(p) {
    if (p <= 0)
        return 0
    if (p >= 1)
        return 1
    return (p < 0.5) ? 4 * p * p * p : 1 - ((-2 * p + 2) ** 3) / 2
}

; Two shake cycles of the error pill, offsets 0 -5 +5 -5 +5 0
ArtShake(p) {
    static off := [0, -5, 5, -5, 5, 0]
    i := Min(4, Integer(p * 5))
    f := p * 5 - i
    return off[i + 1] + (off[i + 2] - off[i + 1]) * f
}
