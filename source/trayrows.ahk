; Built by Saiful Pantho
; Tray menu card drawing for Hollrback (option B, the branded .hmenu).
; Library file: functions only, no auto-execute section.

; Draws the whole tray menu card: shadow, card, mango header and every row.
TrayDraw(c, rows, hover, state, dark) {
    ; Work out the card box and the colour set for this theme.
    cardX := 14, cardW := 316, cardY := 14, cardH := c.h - 28
    headH := 74, headY := cardY
    if dark
        colCard := 0xFF172726, colText := 0xFFF4ECDC, colDim := 0xFFA9BDB9, colIcon := 0xFFF4ECDC, colDiv := 0x26F4ECDC, colHover := 0x2EFF8A00, colEdge := 0xFFF4ECDC
    else
        colCard := 0xFFFFFFFF, colText := 0xFF14302E, colDim := 0xFF3F504D, colIcon := 0xFF14302E, colDiv := 0x26000000, colHover := 0x18FF8A00, colEdge := 0xFF14302E
    colExit := dark ? 0xFFFF7783 : 0xFFC22F3E

    ; A flat shadow to the lower right, then the card on top.
    c.Clear()
    c.FillRound(cardX + 5, cardY + 6, cardW, cardH, 18, 0x40000000)
    c.FillRound(cardX, cardY, cardW, cardH, 16, colCard)

    ; Mango header: rounded rectangle, then a plain rectangle over its lower half.
    c.FillRound(cardX, headY, cardW, headH, 16, 0xFFFF8A00)
    c.FillRound(cardX, headY + headH // 2, cardW, headH // 2, 0, 0xFFFF8A00)

    ; The marker logo on a white patch.
    c.FillRound(30, 33, 40, 36, 11, 0xFFFFFFFF)
    c.StrokeRound(30, 33, 40, 36, 11, 2, 0xFF14302E)
    MarkerDraw(c, "logo", 33, 34, 34, false, 2.2)

    ; Title and hint, then the status pill on the right.
    c.Text("Hollrback", 84, 30, 150, 20, 15, true, 0xFF14302E, 0)
    c.Text(StrUpper(SubStr(state.hint, 1, 1)) SubStr(state.hint, 2), 84, 54, 200, 18, 12, false, 0xFF14302E, 0)
    TrayDrawStatus(c, state, 312, 41, dark)

    ; One row at a time: hover wash, divider, icon or check, label, right text, switch.
    rowCount := rows.Length
    loop rowCount {
        i := A_Index
        row := rows[i]
        if (row.kind = "divider") {
            c.Line(cardX, row.y + row.h // 2, cardX + cardW, row.y + row.h // 2, 1, colDiv)
            continue
        }
        if (hover = i)
            c.FillRound(row.x, row.y, row.w, row.h, 10, colHover)
        iconCol := (row.kind = "exit") ? colExit : colIcon
        textCol := (row.kind = "exit") ? colExit : colText
        if (row.kind = "choice") {
            if row.on
                c.PolyLine([[row.x + 14, row.y + row.h // 2], [row.x + 17, row.y + row.h // 2 + 3], [row.x + 23, row.y + row.h // 2 - 4]], 2, 0xFFFF8A00)
        } else if (MarkerShapes().Has(row.icon))
            MarkerDraw(c, row.icon, row.x + 6, row.y + (row.h - 24) // 2, 24, dark, 1.7)
        else if (row.icon != "")
            TrayIcon(c, row.icon, row.x + 10, row.y + (row.h - 16) // 2, iconCol)
        c.Text(row.label, row.x + 42, row.y, row.w - 52, row.h, 14, false, textCol, 0)
        if (row.right != "" && row.kind != "switch") {
            c.Text(row.right, row.x + 10, row.y, row.w - 20, row.h, 12, false, colDim, 2)
        }
        if (row.kind = "switch")
            TrayDrawSwitch(c, row, dark)
    }
    ; The thick hand-drawn edge round the whole card.
    c.StrokeRound(cardX, cardY, cardW, cardH, 16, 2.5, colEdge)
}

; Draws the status pill: translucent track, white dot and the status text.
TrayDrawStatus(c, state, rightX, midY, dark) {
    status := state.status
    textW := c.TextWidth(status, 11, false)
    pillW := 8 + 6 + 5 + textW + 9
    pillX := rightX - pillW
    c.FillRound(pillX, midY - 10, pillW, 20, 10, 0x66FFFFFF)
    c.FillEllipse(pillX + 8, midY - 3, 6, 6, 0xFF14302E)
    c.Text(status, pillX + 19, midY - 10, textW + 2, 20, 11, false, 0xFF14302E, 0)
}

; Draws one 30x18 switch: mango track with knob right when on, grey track with knob left when off.
TrayDrawSwitch(c, row, dark) {
    swX := row.x + row.w - 10 - 30, swY := row.y + (row.h - 18) // 2
    track := row.on ? 0xFFFF8A00 : (dark ? 0xFF55595F : 0xFFC9CED0)
    c.FillRound(swX, swY, 30, 18, 9, track)
    knobX := row.on ? swX + 14 : swX + 2
    c.FillEllipse(knobX, swY + 2, 14, 14, 0xFFFFFFFF)
}

; Draws one named icon inside a 16x16 box at (x, y) using canvas primitives only.
TrayIcon(c, name, x, y, argb) {
    ; Power: broken ring with a vertical bar through the top gap.
    if (name = "power") {
        c.Arc(x + 3, y + 3, 10, 10, 310, 280, 1.6, argb)
        c.Line(x + 8, y + 1.5, x + 8, y + 8, 1.6, argb)
    ; Exit: door bracket with an arrow leaving it.
    } else if (name = "exit") {
        c.PolyLine([[x + 9, y + 2], [x + 3, y + 2], [x + 3, y + 14], [x + 9, y + 14]], 1.6, argb)
        c.Line(x + 6.5, y + 8, x + 14.5, y + 8, 1.6, argb)
        c.PolyLine([[x + 11.8, y + 5.3], [x + 14.5, y + 8], [x + 11.8, y + 10.7]], 1.6, argb)
    }
}
