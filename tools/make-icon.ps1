# Built by Saiful Pantho

# Hollrback logo icon builder - Windows PowerShell 5.1, System.Drawing only.

[CmdletBinding()]
param(
    # Optional path where a 256 x 256 preview PNG is written.
    [string]$Preview = ''
)

# Stops on the first error so nothing half written is reported as success.
$ErrorActionPreference = 'Stop'

# Loads System.Drawing, the only image code this script is allowed to use.
try {
    Add-Type -AssemblyName System.Drawing
}
catch {
    Write-Error $_
    exit 1
}

# Draws the logo on a 64 x 64 grid and returns the image bytes for one icon size.
function New-LogoPngBytes {
    param([int]$Size)

    # Creates a 32 bpp ARGB bitmap so the rounded corners stay fully transparent.
    $bitmap = New-Object -TypeName System.Drawing.Bitmap -ArgumentList @($Size, $Size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb))
    $graphics = $null
    $background = $null
    $legPen = $null
    $wavePen = $null
    $wavePath = $null
    $stream = $null
    try {
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $graphics.ScaleTransform([single]($Size / 64.0), [single]($Size / 64.0))

        # Rounded square background covering the whole 0..64 grid with radius 18.
        $diameter = 36
        $background = New-Object -TypeName System.Drawing.Drawing2D.GraphicsPath
        $background.AddArc(0, 0, $diameter, $diameter, 180, 90)
        $background.AddArc((64 - $diameter), 0, $diameter, $diameter, 270, 90)
        $background.AddArc((64 - $diameter), (64 - $diameter), $diameter, $diameter, 0, 90)
        $background.AddArc(0, (64 - $diameter), $diameter, $diameter, 90, 90)
        $background.CloseFigure()
        $backgroundBrush = New-Object -TypeName System.Drawing.SolidBrush -ArgumentList @([System.Drawing.Color]::FromArgb(255, 255, 138, 0))
        $graphics.FillPath($backgroundBrush, $background)
        $backgroundBrush.Dispose()

        # Two white vertical legs with round caps, thicker on the 16 and 20 sizes.
        $legWidth = 6
        $waveWidth = 4.5
        $halfWidth = 6.5
        $waveLift = 5.3
        $halfCount = 4
        if ($Size -le 20) {
            $legWidth = 8
            $waveWidth = 6.5
            $halfWidth = 13
            $waveLift = 7
            $halfCount = 2
        }
        $legPen = New-Object -TypeName System.Drawing.Pen -ArgumentList @([System.Drawing.Color]::White, [single]$legWidth)
        $legPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $legPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
        $graphics.DrawLine($legPen, 19, 16, 19, 48)
        $graphics.DrawLine($legPen, 45, 16, 45, 48)

        # One wave path made of smooth half waves, stroked once with a single pen.
        $wavePath = New-Object -TypeName System.Drawing.Drawing2D.GraphicsPath
        $controlOne = [single]($halfWidth / 3.0)
        $controlTwo = [single](($halfWidth * 2.0) / 3.0)
        $x = [single]19.0
        for ($i = 0; $i -lt $halfCount; $i++) {
            $direction = -1
            if (($i % 2) -eq 1) { $direction = 1 }
            $controlY = [single](32.0 + ($direction * $waveLift))
            $wavePath.AddBezier($x, [single]32.0, ($x + $controlOne), $controlY, ($x + $controlTwo), $controlY, ($x + $halfWidth), [single]32.0)
            $x = [single]($x + $halfWidth)
        }
        $wavePen = New-Object -TypeName System.Drawing.Pen -ArgumentList @([System.Drawing.Color]::FromArgb(255, 20, 48, 46), [single]$waveWidth)
        $wavePen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $wavePen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
        $graphics.DrawPath($wavePen, $wavePath)

        # The 256 size is stored as PNG bytes; smaller sizes use the classic bitmap form every program can read.
        $stream = New-Object -TypeName System.IO.MemoryStream
        if ($Size -ge 256) {
            $bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
        }
        else {
            # Writes the bitmap header; the height is doubled because a mask follows the pixels.
            $writer = New-Object -TypeName System.IO.BinaryWriter -ArgumentList $stream
            foreach ($value in @(40, $Size, ($Size * 2))) { $writer.Write([int]$value) }
            $writer.Write([int16]1)
            $writer.Write([int16]32)
            foreach ($value in @(0, 0, 0, 0, 0, 0)) { $writer.Write([int]$value) }
            # Writes the pixels bottom row first as blue, green, red, alpha.
            for ($y = $Size - 1; $y -ge 0; $y--) {
                for ($x = 0; $x -lt $Size; $x++) { $writer.Write([int]$bitmap.GetPixel($x, $y).ToArgb()) }
            }
            # Writes an empty one-bit mask, padded to four bytes per row.
            $maskBytes = [int]([math]::Floor(($Size + 31) / 32) * 4 * $Size)
            $writer.Write((New-Object -TypeName byte[] -ArgumentList $maskBytes))
            $writer.Flush()
        }
        return , $stream.ToArray()
    }
    finally {
        if ($wavePen) { $wavePen.Dispose() }
        if ($wavePath) { $wavePath.Dispose() }
        if ($legPen) { $legPen.Dispose() }
        if ($background) { $background.Dispose() }
        if ($graphics) { $graphics.Dispose() }
        if ($stream) { $stream.Dispose() }
        $bitmap.Dispose()
    }
}

# Writes one unsigned 16 bit value in little endian order into the byte list.
function Add-UInt16 {
    param([System.Collections.Generic.List[byte]]$List, [int]$Value)
    $List.Add([byte]($Value -band 0xFF))
    $List.Add([byte](($Value -shr 8) -band 0xFF))
}

# Writes one unsigned 32 bit value in little endian order into the byte list.
function Add-UInt32 {
    param([System.Collections.Generic.List[byte]]$List, [int]$Value)
    $List.Add([byte]($Value -band 0xFF))
    $List.Add([byte](($Value -shr 8) -band 0xFF))
    $List.Add([byte](($Value -shr 16) -band 0xFF))
    $List.Add([byte](($Value -shr 24) -band 0xFF))
}

# Builds the ICO container bytes from the already rendered PNG images.
function New-IcoBytes {
    param([int[]]$Sizes, [byte[][]]$Pngs)

    # Starts the ICONDIR header: reserved 0, type 1, image count.
    $bytes = New-Object -TypeName System.Collections.Generic.List[byte]
    Add-UInt16 -List $bytes -Value 0
    Add-UInt16 -List $bytes -Value 1
    Add-UInt16 -List $bytes -Value $Sizes.Count

    # Writes one 16 byte ICONDIRENTRY per image in order; a width of 256 is stored as byte 0.
    $offset = 6 + (16 * $Sizes.Count)
    for ($i = 0; $i -lt $Sizes.Count; $i++) {
        $dimension = $Sizes[$i]
        if ($dimension -ge 256) { $dimension = 0 }
        foreach ($value in @($dimension, $dimension, 0, 0)) { $bytes.Add([byte]$value) }
        Add-UInt16 -List $bytes -Value 1
        Add-UInt16 -List $bytes -Value 32
        Add-UInt32 -List $bytes -Value $Pngs[$i].Length
        Add-UInt32 -List $bytes -Value $offset
        $offset = $offset + $Pngs[$i].Length
    }

    # Appends every image payload after the directory.
    for ($i = 0; $i -lt $Pngs.Count; $i++) {
        foreach ($b in $Pngs[$i]) { $bytes.Add([byte]$b) }
    }
    return , $bytes.ToArray()
}

# Renders every requested size, writes the ICO file and optionally a preview PNG.
function Write-IconFiles {
    param([string]$IcoPath, [string]$PreviewPath)

    # The icon sizes required by the task, small to large.
    $sizes = @(16, 20, 24, 32, 48, 256)

    # Renders each size once and keeps the image bytes in memory.
    $pngs = New-Object -TypeName System.Collections.Generic.List[byte[]]
    foreach ($size in $sizes) {
        $pngs.Add((New-LogoPngBytes -Size $size))
    }

    # Writes the multi size ICO container to the source folder.
    [System.IO.File]::WriteAllBytes($IcoPath, (New-IcoBytes -Sizes $sizes -Pngs $pngs.ToArray()))

    # Writes the 256 size preview when the caller asked for one.
    if ($PreviewPath) {
        [System.IO.File]::WriteAllBytes($PreviewPath, $pngs[$pngs.Count - 1])
    }

    # Reports the single output line with path and byte size.
    $written = (New-Object -TypeName System.IO.FileInfo $IcoPath).Length
    Write-Output ("{0} {1} bytes" -f $IcoPath, $written)
}

try {
    # Resolves the ICO target next to the source folder of this script.
    $icoPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\source\hollrback.ico'))
    $previewPath = ''
    if ($Preview) {
        $previewPath = [System.IO.Path]::GetFullPath($Preview)
    }

    # Makes sure the target folder exists before writing.
    $folder = [System.IO.Path]::GetDirectoryName($icoPath)
    if (-not [System.IO.Directory]::Exists($folder)) {
        [System.IO.Directory]::CreateDirectory($folder) | Out-Null
    }

    # Does all the drawing and file writing in one place.
    Write-IconFiles -IcoPath $icoPath -PreviewPath $previewPath
}
catch {
    # Any failure exits with code 1 and prints the error.
    Write-Error $_
    exit 1
}
