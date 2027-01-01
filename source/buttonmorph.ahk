; Built by Saiful Pantho

; The floating button's pictures and how one turns into the next.
; Every picture is the same five strokes (left leg, three middle pieces, right leg),
; so each stroke can move, turn and reshape into its next place.
; All measures are logical pixels from the pill centre.

; One stroke: its 25 points, pen width, colour and opacity.
MorphStroke(pts, w, col, a := 1) {
    return {pts: pts, w: w, r: col[1], g: col[2], b: col[3], a: a}
}

; 25 points spread evenly along a path of straight pieces, between two fractions of its length.
MorphAlong(path, from, to) {
    lens := [0]
    loop path.Length - 1
        lens.Push(lens[A_Index] + Sqrt((path[A_Index + 1][1] - path[A_Index][1]) ** 2 + (path[A_Index + 1][2] - path[A_Index][2]) ** 2))
    total := lens[lens.Length]
    out := []
    i := 2
    loop 25 {
        d := total * (from + (to - from) * (A_Index - 1) / 24)
        while (i < path.Length && lens[i] < d)
            i++
        t := (lens[i] = lens[i - 1]) ? 0 : (d - lens[i - 1]) / (lens[i] - lens[i - 1])
        out.Push([path[i - 1][1] + (path[i][1] - path[i - 1][1]) * t, path[i - 1][2] + (path[i][2] - path[i - 1][2]) * t])
    }
    return out
}

; An upright sound bar (or H leg) of a given full height, round ends included.
MorphBar(x, h, w) {
    half := Max(0.01, h - w) / 2
    return MorphAlong([[x, -half], [x, half]], 0, 1)
}

; A flat writing line of a given full length on one row.
MorphRow(y, len) {
    return MorphAlong([[-10.5, y], [-13.5 + Max(3.01, len), y]], 0, 1)
}

; One third of the H wave, using the app icon's proportions.
MorphWave(part) {
    static parts := []
    if !parts.Length {
        left := -9.34375, half := 4.671875, lift := 3.80859
        pts := []
        ; Samples the four half waves finely, up first and then alternating.
        loop 4 {
            x := left + (A_Index - 1) * half
            dy := Mod(A_Index, 2) ? -lift : lift
            loop 13 {
                t := (A_Index - 1) / 12, u := 1 - t
                pts.Push([u ** 3 * x + 3 * u * u * t * (x + half / 3) + 3 * u * t * t * (x + half * 2 / 3) + t ** 3 * (x + half)
                    , (3 * u * u * t + 3 * u * t * t) * dy])
            }
        }
        loop 3
            parts.Push(MorphAlong(pts, (A_Index - 1) / 3, A_Index / 3))
    }
    return parts[part]
}

; The picture of one state, t milliseconds after it started (listening and writing keep moving).
MorphShape(state, t) {
    static cache := Map()
    static white := [255, 255, 255], mango := [255, 138, 0], ink := [0x14, 0x30, 0x2E]
    if (state = "listening") {
        heights := [16, 26, 32, 26, 16], waits := [300, 380, 460, 540, 620]
        strokes := []
        ; Five white sound bars that shrink and fade in turn.
        loop 5 {
            u := t - waits[A_Index]
            wave := (u < 0) ? 0 : 0.5 * (1 - Cos(2 * 3.14159265 * Mod(u, 700) / 700))
            h := Max(3.01, heights[A_Index] * (1 - 0.4 * wave))
            strokes.Push(MorphStroke(MorphBar(-36 + A_Index * 12, h, 3), 3, white, 1 - 0.5 * wave))
        }
        return {pw: 100, pr: 255, pg: 138, pb: 0, shakeX: 0, ringP: (t >= 250) ? Mod(t - 250, 1200) / 1200 : -1, s: strokes}
    }
    if (state = "writing") {
        full := [24, 19.2, 13.9], waits := [120, 200, 280], lens := []
        ; Each line grows from the left, one after the other, over and over.
        loop 3 {
            u := t - waits[A_Index]
            r := (u < 0) ? 0 : Mod(u, 700) / 700
            lens.Push(full[A_Index] * ((u < 0) ? 0.6 : (r < 0.6) ? 0.15 + 0.85 * r / 0.6 : 1))
        }
        strokes := []
        ; The five strokes pair up to make three lines.
        for line in [1, 1, 2, 3, 3]
            strokes.Push(MorphStroke(MorphRow(-13 + line * 6.5, lens[line]), 3, mango))
        return {pw: 64, pr: 255, pg: 255, pb: 255, shakeX: 0, ringP: -1, s: strokes}
    }
    ; The remaining pictures never move by themselves, so each is built once.
    if cache.Has(state)
        return cache[state]
    if (state = "done") {
        check := [[-7, 0.5], [-2.5, 5], [7, -4.5]]
        strokes := []
        ; The check mark is cut into five pieces, one per stroke.
        loop 5
            strokes.Push(MorphStroke(MorphAlong(check, (A_Index - 1) / 5, A_Index / 5), 2.8, white))
        shape := {pw: 46, pr: 30, pg: 146, pb: 134, shakeX: 0, ringP: -1, s: strokes}
    } else if (state = "error") {
        stem := MorphAlong([[0, -6], [0, 2]], 0, 1)
        dot := MorphAlong([[0, 6], [0, 6.01]], 0, 1)
        ; The two legs form the stem and the three middle pieces form the dot.
        strokes := [MorphStroke(stem, 2.8, white)]
        loop 3
            strokes.Push(MorphStroke(dot, 2.8, white))
        strokes.Push(MorphStroke(stem, 2.8, white))
        shape := {pw: 46, pr: 212, pg: 58, pb: 74, shakeX: 0, ringP: -1, s: strokes}
    } else {
        ; Ready: the H, with mango legs and the ink wave, like the app icon reversed on white.
        strokes := [MorphStroke(MorphBar(-9.34375, 27.3125, 4.3125), 4.3125, mango)]
        loop 3
            strokes.Push(MorphStroke(MorphWave(A_Index), 3.234375, ink))
        strokes.Push(MorphStroke(MorphBar(9.34375, 27.3125, 4.3125), 4.3125, mango))
        shape := {pw: 46, pr: 255, pg: 255, pb: 255, shakeX: 0, ringP: -1, s: strokes}
    }
    cache[state] := shape
    return shape
}

; A separate copy of a picture, so later colour changes never touch the stored one.
MorphCopy(shape) {
    strokes := []
    for s in shape.s
        strokes.Push({pts: s.pts, w: s.w, r: s.r, g: s.g, b: s.b, a: s.a})
    return {pw: shape.pw, pr: shape.pr, pg: shape.pg, pb: shape.pb, shakeX: shape.shakeX, ringP: shape.ringP, s: strokes}
}

; Turns one stroke's points into another by moving the centre, turning and reshaping.
MorphPoints(from, to, p) {
    ia := MorphMeasure(from), ib := MorphMeasure(to)
    ; A dot has no direction, so it borrows the other stroke's.
    angA := (ia.len < 0.1) ? ib.ang : ia.ang
    angB := (ib.len < 0.1) ? angA : ib.ang
    turn := angB - angA
    while (turn > 3.14159265)
        turn -= 6.2831853
    while (turn < -3.14159265)
        turn += 6.2831853
    ang := angA + turn * p
    cx := ia.x + (ib.x - ia.x) * p, cy := ia.y + (ib.y - ia.y) * p
    cosA := Cos(angA), sinA := Sin(angA), cosB := Cos(angB), sinB := Sin(angB), cosN := Cos(ang), sinN := Sin(ang)
    out := []
    ; Blends each point as seen along its own stroke, then turns it to the in-between angle.
    for k, pt in from {
        ux := (pt[1] - ia.x) * cosA + (pt[2] - ia.y) * sinA
        uy := (pt[2] - ia.y) * cosA - (pt[1] - ia.x) * sinA
        x := ux + ((to[k][1] - ib.x) * cosB + (to[k][2] - ib.y) * sinB - ux) * p
        y := uy + ((to[k][2] - ib.y) * cosB - (to[k][1] - ib.x) * sinB - uy) * p
        out.Push([cx + x * cosN - y * sinN, cy + x * sinN + y * cosN])
    }
    return out
}

; The centre, end to end length and direction of one stroke.
MorphMeasure(pts) {
    x := 0, y := 0
    for pt in pts
        x += pt[1], y += pt[2]
    dx := pts[pts.Length][1] - pts[1][1], dy := pts[pts.Length][2] - pts[1][2]
    return {x: x / pts.Length, y: y / pts.Length, len: Sqrt(dx * dx + dy * dy)
        , ang: DllCall("msvcrt\atan2", "Double", dy, "Double", dx, "Cdecl Double")}
}

; The picture part way between two pictures, ms milliseconds after the change.
MorphBlend(from, to, ms) {
    static ink := [0x14, 0x30, 0x2E], delays := [0, 20, 40, 20, 0]
    q := ms / 280
    if (q >= 1)
        return MorphCopy(to)
    p := ArtEase(q)
    samePill := Round(from.pr) = to.pr && Round(from.pg) = to.pg && Round(from.pb) = to.pb
    strokes := []
    for i, s in from.s {
        goal := to.s[i]
        moved := ArtEase((ms - delays[i]) / 240)
        ; On a changing background the colour passes through dark ink, so strokes never vanish into it.
        if samePill
            r := s.r + (goal.r - s.r) * q, g := s.g + (goal.g - s.g) * q, b := s.b + (goal.b - s.b) * q
        else if (q < 0.5) {
            k := ArtEase(q * 2.6)
            r := s.r + (ink[1] - s.r) * k, g := s.g + (ink[2] - s.g) * k, b := s.b + (ink[3] - s.b) * k
        } else {
            k := ArtEase((q - 0.62) * 2.6)
            r := ink[1] + (goal.r - ink[1]) * k, g := ink[2] + (goal.g - ink[2]) * k, b := ink[3] + (goal.b - ink[3]) * k
        }
        strokes.Push({pts: MorphPoints(s.pts, goal.pts, moved), w: s.w + (goal.w - s.w) * moved, r: r, g: g, b: b, a: s.a + (goal.a - s.a) * moved})
    }
    ; A pulse ring that is on screen shrinks away instead of vanishing at once.
    ring := (to.ringP >= 0 || from.ringP < 0) ? to.ringP : from.ringP + (-1 - from.ringP) * p
    return {pw: from.pw + (to.pw - from.pw) * p, pr: from.pr + (to.pr - from.pr) * p, pg: from.pg + (to.pg - from.pg) * p
        , pb: from.pb + (to.pb - from.pb) * p, shakeX: from.shakeX * (1 - p), ringP: ring, s: strokes}
}
