; Built by Saiful Pantho
ButtonDrawFrame(c, v, f) {
    ; Clears the canvas so nothing from the previous frame shows through.
    c.Clear()
    ; Pill centre in logical pixels, shifted sideways by the shake offset.
    cx := (70 + v.shakeX) * f
    cy := 40 * f
    ; Pill box: v.pw wide, 46 tall, fully rounded ends.
    pw := v.pw * f
    ph := 46 * f
    px := cx - pw / 2
    py := cy - ph / 2
    rad := ph / 2
    ; Three soft shadow layers, widest and faintest first, each pushed down.
    ShadowLayer(c, px, py, pw, ph, rad, 6 * f, 6 * f, 0x08)
    ShadowLayer(c, px, py, pw, ph, rad, 4 * f, 4 * f, 0x0E)
    ShadowLayer(c, px, py, pw, ph, rad, 2 * f, 2 * f, 0x14)
    ; Pulse ring outside the pill, only when one is asked for.
    if (v.ringP >= 0)
        DrawRing(c, px, py, pw, ph, rad, f, v.ringP)
    ; Pill body in its own colour.
    c.FillRound(px, py, pw, ph, rad, PackCol(255, v.pr, v.pg, v.pb))
    ; One pixel inner outline so the white pill reads on a light desktop.
    c.StrokeRound(px, py, pw, ph, rad, 1 * f, 0x10000000)
    ; The five strokes of the picture on top.
    DrawStrokes(c, v, cx, cy, f)
}
; Packs an alpha and three colour bytes into one 0xAARRGGBB integer.
PackCol(a, r, g, b) {
    ; Animated values arrive with fractions, and bit shifts need whole numbers
    a := Round(a), r := Round(r), g := Round(g), b := Round(b)
    ; Keeps the alpha inside the 0 to 255 range.
    if (a < 0)
        a := 0
    if (a > 255)
        a := 255
    ; Keeps the colour bytes inside the 0 to 255 range.
    if (r < 0)
        r := 0
    if (r > 255)
        r := 255
    if (g < 0)
        g := 0
    if (g > 255)
        g := 255
    if (b < 0)
        b := 0
    if (b > 255)
        b := 255
    ; Shifts each part into its place in the integer.
    return (a << 24) | (r << 16) | (g << 8) | b
}

; Draws the soft shadow under the pill as three larger rounded rectangles.
ShadowLayer(c, x, y, w, h, r, grow, drop, alpha) {
    ; One wider, lower rectangle with only its alpha set, black.
    c.FillRound(x - grow, y - grow + drop, w + grow * 2, h + grow * 2, r + grow, alpha << 24)
}

; Draws the mango pulse ring that grows outward from the pill edge.
DrawRing(c, x, y, w, h, r, f, ringP) {
    ; How far the ring has moved out in logical pixels.
    grow := 14 * f * ringP
    ; Alpha fades from 0x70 at the start to nothing at the end.
    a := Round(0x70 * (1 - ringP))
    ; Two pixel wide mango outline around the grown pill box.
    c.StrokeRound(x - grow, y - grow, w + grow * 2, h + grow * 2, r + grow, 2 * f * c.scale, PackCol(a, 0xFF, 0x8A, 0x00))
}

; Draws the five strokes, legs first so the wave sits on top of them as in the app icon.
DrawStrokes(c, v, cx, cy, f) {
    for i in [1, 5, 2, 3, 4] {
        s := v.s[i]
        ; Skips a stroke that is faded out.
        if (s.a < 0.01)
            continue
        col := PackCol(s.a * 255, s.r, s.g, s.b)
        first := s.pts[1], mid := s.pts[13], last := s.pts[s.pts.Length]
        ; A stroke with no length is a dot, which a pen would not draw.
        if (Abs(first[1] - last[1]) < 0.3 && Abs(first[2] - last[2]) < 0.3 && Abs(first[1] - mid[1]) < 0.3 && Abs(first[2] - mid[2]) < 0.3) {
            r := s.w * f / 2
            c.FillEllipse(cx + first[1] * f - r, cy + first[2] * f - r, r * 2, r * 2, col)
            continue
        }
        points := []
        for pt in s.pts
            points.Push([cx + pt[1] * f, cy + pt[2] * f])
        ; Pen widths are in screen pixels, so the display scale is applied here by hand.
        c.PolyLine(points, s.w * f * c.scale, col)
    }
}