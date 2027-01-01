; Built by Saiful Pantho

; Returns the screen scale factor as DPI divided by 96.
DrawScale() {
    ; Converts the current Windows DPI setting into a 96-based scale factor.
    return A_ScreenDPI / 96
}

; Dark unless the Light button on the dashboard was picked.
DrawIsDark() {
    settings := ReadIni(ScriptPath("config.ini"))
    return !(settings.Has("general") && GetIniValue(settings["general"], "theme", "") = "light")
}

; Holds the GDI+ module handle, startup token and reference count for the whole process.
class GdiRef {
    ; Keeps one shared set of GDI+ state so DrawStart and DrawStop can both reach it.
    static mod := 0
    static tok := 0
    static cnt := 0
}

; Starts GDI+ on first use and bumps the reference count for every caller.
DrawStart() {
    ; Loads gdiplus.dll and runs GdiplusStartup only while the count is zero.
    if (GdiRef.cnt = 0) {
        ; Grabs a module handle so the library stays resident in memory.
        GdiRef.mod := DllCall("LoadLibrary", "Str", "gdiplus.dll", "Ptr")
        if !GdiRef.mod
            throw Error("Could not load gdiplus.dll")
        ; Builds the startup input block: version 1, no debug callback, no extra options.
        si := Buffer(2 * A_PtrSize + 8, 0)
        NumPut("UInt", 1, si, 0)
        ; Asks GDI+ to initialise itself and store its token.
        status := DllCall("gdiplus\GdiplusStartup", "Ptr*", &tok := 0, "Ptr", si, "Ptr", 0)
        if status {
            ; Releases the module again if the startup call was refused.
            DllCall("FreeLibrary", "Ptr", GdiRef.mod)
            GdiRef.mod := 0
            throw Error("GdiplusStartup failed with status " status)
        }
        ; Remembers the token so shutdown can find the same session later.
        GdiRef.tok := tok
    }
    ; Counts this caller as an active GDI+ user.
    GdiRef.cnt++
}

; Stops GDI+ for one caller and shuts the library down when the count reaches zero.
DrawStop() {
    ; Lowers the reference count and only tears GDI+ down on the last user.
    if (GdiRef.cnt > 0) {
        ; Drops this caller from the count.
        GdiRef.cnt--
        if (GdiRef.cnt = 0) {
            ; Ends the GDI+ session with the token we stored at startup.
            DllCall("gdiplus\GdiplusShutdown", "Ptr", GdiRef.tok)
            ; Unloads the library so no GDI+ code stays mapped.
            DllCall("FreeLibrary", "Ptr", GdiRef.mod)
            ; Clears the stored handles so a later start begins clean.
            GdiRef.tok := 0
            GdiRef.mod := 0
        }
    }
}

; A top-down 32bpp DIB section wrapped in a GDI+ graphics context for layered-window drawing.
class HCanvas {
    ; Creates the DIB, the GDI+ bitmap and the graphics context at the given logical size.
    __New(logicalW, logicalH) {
        ; Starts GDI+ and works out the physical pixel size from the logical size.
        DrawStart()
        ; Remembers the logical and physical sizes for later use.
        this.w := logicalW
        this.h := logicalH
        this.scale := DrawScale()
        this.pw := Integer(Ceil(logicalW * this.scale))
        this.ph := Integer(Ceil(logicalH * this.scale))
        ; Marks the object as not yet fully built so Free can bail out safely.
        this.live := false
        ; Clears every handle field before any allocation can fail.
        this.hdc := 0
        this.hbm := 0
        this.old := 0
        this.bits := 0
        this.bmp := 0
        this.g := 0
        ; Writes the 40 byte BITMAPINFOHEADER for a top-down 32bpp DIB.
        this.bmi := Buffer(40, 0)
        NumPut("UInt", 40, this.bmi, 0)
        NumPut("Int", this.pw, this.bmi, 4)
        NumPut("Int", -this.ph, this.bmi, 8)
        NumPut("UShort", 1, this.bmi, 12)
        NumPut("UShort", 32, this.bmi, 14)
        NumPut("UInt", 0, this.bmi, 16)
        NumPut("UInt", this.pw * this.ph * 4, this.bmi, 20)
        ; Creates a memory device context to host the DIB section.
        this.hdc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        if !this.hdc {
            DrawStop()
            throw Error("CreateCompatibleDC failed")
        }
        ; Creates the DIB and keeps the pointer to its pixel buffer.
        bits := 0
        this.hbm := DllCall("CreateDIBSection", "Ptr", this.hdc, "Ptr", this.bmi, "UInt", 0, "Ptr*", &bits, "Ptr", 0, "UInt", 0, "Ptr")
        if !this.hbm {
            ; Puts the device context back before reporting the failure.
            DllCall("DeleteDC", "Ptr", this.hdc)
            this.hdc := 0
            DrawStop()
            throw Error("CreateDIBSection failed")
        }
        ; Stores the pixel pointer and selects the new bitmap into the context.
        this.bits := bits
        this.old := DllCall("SelectObject", "Ptr", this.hdc, "Ptr", this.hbm, "Ptr")
        ; Wraps the same pixel buffer as a GDI+ 32bpp premultiplied bitmap.
        status := DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", this.pw, "Int", this.ph, "Int", this.pw * 4, "UInt", 0x000E200B, "Ptr", bits, "Ptr*", &bmp := 0)
        if status || !bmp {
            ; Releases the GDI side of the canvas before reporting the failure.
            DllCall("SelectObject", "Ptr", this.hdc, "Ptr", this.old)
            DllCall("DeleteObject", "Ptr", this.hbm)
            DllCall("DeleteDC", "Ptr", this.hdc)
            this.hbm := 0
            this.old := 0
            this.hdc := 0
            DrawStop()
            throw Error("GdipCreateBitmapFromScan0 failed with status " status)
        }
        ; Remembers the bitmap so Free can dispose of it later.
        this.bmp := bmp
        ; Asks the bitmap for its graphics context.
        status := DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &g := 0)
        if status || !g {
            ; Drops the bitmap and the GDI handles before reporting the failure.
            DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
            DllCall("SelectObject", "Ptr", this.hdc, "Ptr", this.old)
            DllCall("DeleteObject", "Ptr", this.hbm)
            DllCall("DeleteDC", "Ptr", this.hdc)
            this.bmp := 0
            this.hbm := 0
            this.old := 0
            this.hdc := 0
            DrawStop()
            throw Error("GdipGetImageGraphicsContext failed with status " status)
        }
        ; Remembers the graphics context for drawing and presenting.
        this.g := g
        ; Turns on smooth edges, half-pixel offsets and sharp ClearType text (text always sits on a solid colour).
        DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)
        DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", g, "Int", 2)
        DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", g, "Int", 5)
        ; Scales the world transform so callers can draw in logical units.
        DllCall("gdiplus\GdipScaleWorldTransform", "Ptr", g, "Float", this.scale, "Float", this.scale, "Int", 0)
        ; Marks the canvas as fully built.
        this.live := true
    }

    ; Wipes every pixel back to fully transparent.
    Clear() {
        ; Clears the graphics context with an fully transparent colour.
        if (this.g)
            DllCall("gdiplus\GdipGraphicsClear", "Ptr", this.g, "UInt", 0)
    }

    ; Copies the finished canvas onto the screen at the given position.
    Present(hwnd, screenX, screenY, alpha := 255) {
        ; Flush pending GDI+ work so the bitmap is complete before it is shown.
        DllCall("gdiplus\GdipFlush", "Ptr", this.g, "Int", 1)
        ; Builds the destination point in screen coordinates.
        ptDst := Buffer(8, 0)
        NumPut("Int", screenX, ptDst, 0)
        NumPut("Int", screenY, ptDst, 4)
        ; Builds the destination size from the physical pixel size.
        sz := Buffer(8, 0)
        NumPut("Int", this.pw, sz, 0)
        NumPut("Int", this.ph, sz, 4)
        ; Builds the source point at the top-left of the bitmap.
        ptSrc := Buffer(8, 0)
        ; Builds the blend function: AC_SRC_OVER, no per-pixel format, constant alpha, alpha flags.
        bf := Buffer(4, 0)
        NumPut("UChar", 0, bf, 0)
        NumPut("UChar", 0, bf, 1)
        NumPut("UChar", alpha, bf, 2)
        NumPut("UChar", 1, bf, 3)
        ; Push the layered-window update with alpha blending enabled.
        return DllCall("UpdateLayeredWindow", "Ptr", hwnd, "Ptr", 0, "Ptr", ptDst, "Ptr", sz, "Ptr", this.hdc, "Ptr", ptSrc, "UInt", 0, "Ptr", bf, "UInt", 2)
    }

    ; Releases every GDI and GDI+ object and is safe to call more than once.
    Free() {
        ; Does nothing on a second call because the canvas is already torn down.
        if !this.live
            return
        ; Marks the canvas dead first so a re-entrant call cannot repeat the work.
        this.live := false
        ; Deletes the graphics context while the image is still alive.
        if (this.g) {
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", this.g)
            this.g := 0
        }
        ; Disposes the GDI+ bitmap that wraps the pixel buffer.
        if (this.bmp) {
            DllCall("gdiplus\GdipDisposeImage", "Ptr", this.bmp)
            this.bmp := 0
        }
        ; Puts the old bitmap back and deletes the DIB section and the memory context.
        if (this.hdc) {
            if (this.hbm)
                DllCall("SelectObject", "Ptr", this.hdc, "Ptr", this.old)
            DllCall("DeleteDC", "Ptr", this.hdc)
            this.hdc := 0
        }
        if (this.hbm) {
            DllCall("DeleteObject", "Ptr", this.hbm)
            this.hbm := 0
        }
        ; Clears the remaining bookkeeping fields.
        this.old := 0
        this.bits := 0
        ; Ends this caller's reference on the shared GDI+ session.
        DrawStop()
    }

    ; Frees the canvas automatically when the object goes out of scope.
    __Delete() {
        ; Runs the same teardown as Free so no handles are leaked.
        this.Free()
    }

    ; Fills a rounded rectangle with one ARGB colour.
    FillRound(x, y, w, h, r, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeFillRound(this.g, x, y, w, h, r, argb)
    }

    ; Draws the outline of a rounded rectangle with one ARGB colour.
    StrokeRound(x, y, w, h, r, width, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeStrokeRound(this.g, x, y, w, h, r, width, argb)
    }

    ; Fills an ellipse with one ARGB colour.
    FillEllipse(x, y, w, h, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeFillEllipse(this.g, x, y, w, h, argb)
    }

    ; Draws the outline of an ellipse with one ARGB colour.
    StrokeEllipse(x, y, w, h, width, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeStrokeEllipse(this.g, x, y, w, h, width, argb)
    }

    ; Fills a closed polygon with one ARGB colour.
    FillPolygon(points, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeFillPolygon(this.g, points, argb)
    }

    ; Draws one straight line with a width and one ARGB colour.
    Line(x1, y1, x2, y2, width, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeLine(this.g, x1, y1, x2, y2, width, argb)
    }

    ; Draws an open polyline with a width and one ARGB colour.
    PolyLine(points, width, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapePolyLine(this.g, points, width, argb)
    }

    ; Draws a smooth curve starting at a point through a list of segments.
    Curve(x0, y0, segments, width, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeCurve(this.g, x0, y0, segments, width, argb)
    }

    ; Draws an elliptical arc with a start angle and a sweep angle.
    Arc(x, y, w, h, startDeg, sweepDeg, width, argb) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeArc(this.g, x, y, w, h, startDeg, sweepDeg, width, argb)
    }

    ; Draws one string inside a box with a pixel size, weight and alignment.
    Text(str, x, y, w, h, px, bold, argb, align := 0) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeText(this.g, str, x, y, w, h, px, bold, argb, align)
    }

    ; Measures the width of a string in pixels for the given size and weight.
    TextWidth(str, px, bold) {
        ; Hands the call to the shape file with this canvas graphics context.
        return ShapeTextWidth(this.g, str, px, bold)
    }
}
