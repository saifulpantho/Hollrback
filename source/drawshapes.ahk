; Built by Saiful Pantho

; Fills a rounded rectangle path with a solid colour, falling back to a plain rectangle when the radius is zero or negative.
ShapeFillRound(g, x, y, w, h, r, argb) {
    ; Nothing to draw when the rectangle has no visible size.
    if (w <= 0 || h <= 0)
        return

    ; Clamp the corner radius so it can never exceed half of the shorter side.
    r := Min(r, Min(w, h) / 2)

    ; Draw a plain rectangle when no corner rounding is requested.
    if (r <= 0) {
        brush := 0
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &brush)
        DllCall("gdiplus\GdipFillRectangle", "Ptr", g, "Ptr", brush, "Float", x, "Float", y, "Float", w, "Float", h)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
        return
    }

    ; Build the rounded outline from four quarter arcs joined into one closed figure.
    path := 0
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path)
    d := r * 2
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y, "Float", d, "Float", d, "Float", 180, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y, "Float", d, "Float", d, "Float", 270, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y + h - d, "Float", d, "Float", d, "Float", 0, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y + h - d, "Float", d, "Float", d, "Float", 90, "Float", 90)
    DllCall("gdiplus\GdipClosePathFigure", "Ptr", path)

    ; Fill the closed outline and release every GDI+ object we created.
    brush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &brush)
    DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", brush, "Ptr", path)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

; Strokes a rounded rectangle outline with a solid colour, falling back to a plain rectangle when the radius is zero or negative.
ShapeStrokeRound(g, x, y, w, h, r, width, argb) {
    ; Nothing to draw when the rectangle has no visible size.
    if (w <= 0 || h <= 0)
        return

    ; Clamp the corner radius so it can never exceed half of the shorter side.
    r := Min(r, Min(w, h) / 2)

    ; Stroke a plain rectangle when no corner rounding is requested.
    if (r <= 0) {
        pen := 0
        DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen)
        DllCall("gdiplus\GdipDrawRectangle", "Ptr", g, "Ptr", pen, "Float", x, "Float", y, "Float", w, "Float", h)
        DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
        return
    }

    ; Build the rounded outline from four quarter arcs joined into one closed figure.
    path := 0
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path)
    d := r * 2
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y, "Float", d, "Float", d, "Float", 180, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y, "Float", d, "Float", d, "Float", 270, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y + h - d, "Float", d, "Float", d, "Float", 0, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y + h - d, "Float", d, "Float", d, "Float", 90, "Float", 90)
    DllCall("gdiplus\GdipClosePathFigure", "Ptr", path)

    ; Stroke the closed outline with a round capped pen and release every GDI+ object we created.
    pen := 0
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen)
    DllCall("gdiplus\GdipSetPenLineCap197819", "Ptr", pen, "Int", 2, "Int", 2, "Int", 2)
    DllCall("gdiplus\GdipSetPenLineJoin", "Ptr", pen, "Int", 2)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", path)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

; Fills an ellipse inside the given bounding box with a solid colour.
ShapeFillEllipse(g, x, y, w, h, argb) {
    ; Nothing to draw when the ellipse has no visible size.
    if (w <= 0 || h <= 0)
        return

    ; Fill the ellipse with a solid brush and release the brush we created.
    brush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &brush)
    DllCall("gdiplus\GdipFillEllipse", "Ptr", g, "Ptr", brush, "Float", x, "Float", y, "Float", w, "Float", h)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
}

; Strokes an ellipse outline inside the given bounding box with a solid colour.
ShapeStrokeEllipse(g, x, y, w, h, width, argb) {
    ; Nothing to draw when the ellipse has no visible size.
    if (w <= 0 || h <= 0)
        return

    ; Stroke the ellipse with a round capped pen and release the pen we created.
    pen := 0
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen)
    DllCall("gdiplus\GdipSetPenLineCap197819", "Ptr", pen, "Int", 2, "Int", 2, "Int", 2)
    DllCall("gdiplus\GdipSetPenLineJoin", "Ptr", pen, "Int", 2)
    DllCall("gdiplus\GdipDrawEllipse", "Ptr", g, "Ptr", pen, "Float", x, "Float", y, "Float", w, "Float", h)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
}

; Fills a closed polygon from an array of [x, y] pairs with a solid colour.
ShapeFillPolygon(g, points, argb) {
    ; Nothing to draw when there are fewer than two points.
    if (!IsObject(points) || points.Length < 2)
        return

    ; Flatten the point pairs into one float buffer that GDI+ reads directly.
    count := points.Length
    buf := Buffer(count * 8, 0)
    i := 1
    while i <= count {
        pair := points[i]
        NumPut("Float", pair[1], buf, (i - 1) * 8)
        NumPut("Float", pair[2], buf, (i - 1) * 8 + 4)
        i += 1
    }

    ; Fill the polygon and release the brush we created.
    brush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &brush)
    DllCall("gdiplus\GdipFillPolygon", "Ptr", g, "Ptr", brush, "Ptr", buf.Ptr, "Int", count, "Int", 1)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
}

; Draws one straight segment with round start and end caps.
ShapeLine(g, x1, y1, x2, y2, width, argb) {
    ; Stroke the segment with a round capped pen and release the pen we created.
    pen := 0
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen)
    DllCall("gdiplus\GdipSetPenLineCap197819", "Ptr", pen, "Int", 2, "Int", 2, "Int", 2)
    DllCall("gdiplus\GdipDrawLine", "Ptr", g, "Ptr", pen, "Float", x1, "Float", y1, "Float", x2, "Float", y2)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
}

; Draws a connected polyline through an array of [x, y] pairs with round caps and round joins.
ShapePolyLine(g, points, width, argb) {
    ; Nothing to draw when there are fewer than two points.
    if (!IsObject(points) || points.Length < 2)
        return

    ; Flatten the point pairs into one float buffer that GDI+ reads directly.
    count := points.Length
    buf := Buffer(count * 8, 0)
    i := 1
    while i <= count {
        pair := points[i]
        NumPut("Float", pair[1], buf, (i - 1) * 8)
        NumPut("Float", pair[2], buf, (i - 1) * 8 + 4)
        i += 1
    }

    ; Add every point to one open path figure.
    path := 0
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path)
    DllCall("gdiplus\GdipAddPathLine2", "Ptr", path, "Ptr", buf.Ptr, "Int", count)

    ; Stroke the path with a round capped and round joined pen, then release every object we created.
    pen := 0
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen)
    DllCall("gdiplus\GdipSetPenLineCap197819", "Ptr", pen, "Int", 2, "Int", 2, "Int", 2)
    DllCall("gdiplus\GdipSetPenLineJoin", "Ptr", pen, "Int", 2)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", path)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

; Draws a cubic Bezier curve through an array of [c1x, c1y, c2x, c2y, x, y] segments starting at (x0, y0).
ShapeCurve(g, x0, y0, segments, width, argb) {
    ; Nothing to draw when there is no curve data.
    if (!IsObject(segments) || segments.Length < 1)
        return

    ; Add every cubic segment to one open path figure, each starting where the previous one ended.
    path := 0
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path)
    cx := x0
    cy := y0
    for seg in segments {
        DllCall("gdiplus\GdipAddPathBezier", "Ptr", path, "Float", cx, "Float", cy, "Float", seg[1], "Float", seg[2], "Float", seg[3], "Float", seg[4], "Float", seg[5], "Float", seg[6])
        cx := seg[5]
        cy := seg[6]
    }

    ; Stroke the path with a round capped and round joined pen, then release every object we created.
    pen := 0
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen)
    DllCall("gdiplus\GdipSetPenLineCap197819", "Ptr", pen, "Int", 2, "Int", 2, "Int", 2)
    DllCall("gdiplus\GdipSetPenLineJoin", "Ptr", pen, "Int", 2)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", path)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

; Draws an elliptical arc inside the given bounding box with round start and end caps.
ShapeArc(g, x, y, w, h, startDeg, sweepDeg, width, argb) {
    ; Nothing to draw when the arc has no visible size.
    if (w <= 0 || h <= 0)
        return

    ; Add the arc to one open path figure.
    path := 0
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y, "Float", w, "Float", h, "Float", startDeg, "Float", sweepDeg)

    ; Stroke the path with a round capped pen and release every object we created.
    pen := 0
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen)
    DllCall("gdiplus\GdipSetPenLineCap197819", "Ptr", pen, "Int", 2, "Int", 2, "Int", 2)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", path)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

; Draws one line of text inside a box, horizontally aligned and vertically centred, with ellipsis trimming.
ShapeText(g, str, x, y, w, h, px, bold, argb, align) {
    ; Nothing to draw when the box or the text has no visible size.
    if (w <= 0 || h <= 0 || str == "")
        return

    ; Create the chosen face at the drawn size and the style reported by the family lookup.
    style := 0
    family := ShapeFontFamily(px, bold, &style)
    size := ShapeSize(px, bold)
    font := 0
    DllCall("gdiplus\GdipCreateFont", "Ptr", family, "Float", size, "Int", style, "Int", 2, "Ptr*", &font)

    ; Build a single line, vertically centred format with the requested horizontal alignment.
    format := ShapeTextFormat()
    DllCall("gdiplus\GdipSetStringFormatFlags", "Ptr", format, "Int", 0x1000)
    DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", format, "Int", 1)
    DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", format, "Int", align)
    ; Cut text that is too long with three dots.
    DllCall("gdiplus\GdipSetStringFormatTrimming", "Ptr", format, "Int", 3)
    ; The box the text is drawn inside.
    box := Buffer(16, 0)
    NumPut("Float", x, "Float", y, "Float", w, "Float", h, box)

    ; Paint the text with a solid brush and release every GDI+ object we created.
    brush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &brush)
    DllCall("gdiplus\GdipDrawString", "Ptr", g, "WStr", str, "Int", -1, "Ptr", font, "Ptr", box, "Ptr", format, "Ptr", brush)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
    DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", format)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", font)
    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", family)
}

; Measures the logical width of one line of text at the requested pixel size, rounded up plus two.
ShapeTextWidth(g, str, px, bold) {
    ; Nothing to measure when the text is empty.
    if (str == "")
        return 0

    ; Create the chosen face at the drawn size and the style reported by the family lookup.
    style := 0
    family := ShapeFontFamily(px, bold, &style)
    size := ShapeSize(px, bold)
    font := 0
    DllCall("gdiplus\GdipCreateFont", "Ptr", family, "Float", size, "Int", style, "Int", 2, "Ptr*", &font)

    ; Build a generic typographic-like, no-wrap measuring format.
    format := ShapeTextFormat()

    ; Measure into a rectangle of four floats, then release every object we created.
    layout := Buffer(16, 0)
    NumPut("Float", 0, "Float", 0, "Float", 100000, "Float", 1000, layout)
    bounds := Buffer(16, 0)
    DllCall("gdiplus\GdipMeasureString", "Ptr", g, "WStr", str, "Int", -1, "Ptr", font, "Ptr", layout, "Ptr", format, "Ptr", bounds, "Ptr", 0, "Ptr", 0)
    DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", format)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", font)
    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", family)

    ; Report the measured width rounded up with a two pixel safety margin.
    return Ceil(NumGet(bounds, 8, "Float")) + 2
}

; Returns the size really drawn: small text is at least 13 to 14, headings a little smaller than asked.
ShapeSize(px, bold) {
    ; Headings shrink, but never below the body text.
    if (bold && px >= 15)
        return Max(14, Round(px * 0.86 * 2) / 2)
    ; Small text goes up: 11 becomes 13, anything from 12 to 14 becomes 14.
    if (px <= 11)
        return px + 2
    return px < 15 ? 14 : px
}

; Returns a GDI+ font family for this size and weight, and reports the GDI+ style to use with it.
ShapeFontFamily(px, bold, &style) {
    ; Each choice is [name, style]: Windows 11 faces first, then the Segoe UI that Windows 10 has.
    if (bold && px >= 15)
        choices := [["Segoe UI Variable Display Semib", 0], ["Segoe UI Variable Display", 1], ["Segoe UI Semibold", 0]]
    else if (bold)
        choices := [["Segoe UI Variable Text Semibold", 0], ["Segoe UI Variable Text", 1], ["Segoe UI Semibold", 0]]
    else
        choices := [["Segoe UI Variable Text", 0], ["Segoe UI", 0]]
    ; Take the first one this PC has.
    family := 0
    for choice in choices {
        DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", choice[1], "Ptr", 0, "Ptr*", &family)
        if family {
            style := choice[2]
            return family
        }
    }
    ; Last resort: plain Segoe UI, faking bold when asked.
    DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", "Segoe UI", "Ptr", 0, "Ptr*", &family)
    style := bold ? 1 : 0
    return family
}

; Make a single-line text format without extra side padding, shared by drawing and measuring.
ShapeTextFormat() {
    generic := 0
    DllCall("gdiplus\GdipStringFormatGetGenericTypographic", "Ptr*", &generic)
    format := 0
    DllCall("gdiplus\GdipCloneStringFormat", "Ptr", generic, "Ptr*", &format)
    DllCall("gdiplus\GdipSetStringFormatFlags", "Ptr", format, "Int", 0x1000)
    return format
}
