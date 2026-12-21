<#
.SYNOPSIS
    Draws the TouchKeyboard app icon (Assets\AppIcon.ico) in the Windows 11 Fluent style.

.DESCRIPTION
    Renders every size (16 to 256 px) with GDI+ and packs them into AppIcon.ico,
    in the same layout as before: 32bpp DIB frames below 256 px and a PNG frame at 256 px.
    Sizes up to 32 px use a simplified drawing (three keys and the space bar) on whole
    pixels, so the keys stay crisp; larger sizes use the full drawing with depth and shadow.

    The task tray icon is drawn separately at run time from the Segoe Fluent Icons
    keyboard glyph (Views\TrayIcon.cs) and is not affected by this script.

    Output goes to -OutDir: AppIcon.ico, icon-<size>.png and preview.png.
    Check preview.png, then copy AppIcon.ico to src\TouchKeyboard\Assets\.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\make-app-icon.ps1 -OutDir $env:TEMP\tk-icon
#>
param(
    [Parameter(Mandatory)][string] $OutDir
)

# Draws the TouchKeyboard app icon in the Windows 11 Fluent style with GDI+,
# writes one PNG per size, a preview sheet, and AppIcon.ico.
# ASCII only: Windows PowerShell 5.1 reads BOM-less scripts as ANSI.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

New-Item -ItemType Directory -Force $OutDir | Out-Null

function C([string] $hex, [int] $a = 255) {
    $v = [Convert]::ToInt32($hex.TrimStart('#'), 16)
    [System.Drawing.Color]::FromArgb($a, ($v -shr 16) -band 255, ($v -shr 8) -band 255, $v -band 255)
}

function RoundRect([single] $x, [single] $y, [single] $w, [single] $h, [single] $r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = [Math]::Min($r * 2, [Math]::Min($w, $h))
    if ($d -le 0) { $p.AddRectangle((New-Object System.Drawing.RectangleF($x, $y, $w, $h))); return $p }
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function FillGradient($g, $path, [single] $top, [single] $bottom, $c1, $c2) {
    $rect = New-Object System.Drawing.RectangleF(0, ($top - 1), 1, ($bottom - $top + 2))
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $c1, $c2, [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
    $g.FillPath($brush, $path)
    $brush.Dispose()
}

# Design, after Microsoft's Windows 11 app icon guidance and the inbox Calculator icon
# (the closest metaphor: a device with a grid of keys, seen straight on):
#   - one literal metaphor, flat, straight-on; no text, no decoration
#   - subtle gradients only, lit by ambient light from the top left
#   - depth from flat stacked layers; a small shadow only to separate a layer
#   - a neutral grey body and light grey keys, with one accent taken from Calculator:
#     the dark blue of its "=" key, here the space bar
# Colours were sampled from Calculator's 256 px asset.
$bodyLight = C '#858E97'
$bodyDark  = C '#636E78'
$keyTop    = C '#D3DAE0'
$keyBottom = C '#C6CED5'
$blueLight = C '#1B4F93'
$blueDark  = C '#113A70'

# Subtle diagonal gradient, lighter at the top left.
function FillDiagonal($g, $path, [single] $x, [single] $y, [single] $w, [single] $h, $c1, $c2) {
    $rect = New-Object System.Drawing.RectangleF($x, $y, $w, $h)
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $c1, $c2, [single] 50, $true)
    $g.FillPath($brush, $path)
    $brush.Dispose()
}

# Small shadow under a layer: a few translucent copies, spread a little and moved down.
function ShadowRoundRect($g, [single] $x, [single] $y, [single] $w, [single] $h, [single] $r, [single] $dy, [int] $steps, [int] $alpha) {
    for ($k = $steps; $k -ge 1; $k--) {
        $p = RoundRect ($x - $k * 0.5) ($y + $dy - $k * 0.5) ($w + $k) ($h + $k) ($r + $k * 0.5)
        $b = New-Object System.Drawing.SolidBrush((C '#000000' $alpha))
        $g.FillPath($b, $p); $b.Dispose(); $p.Dispose()
    }
}

# Key layout: the arrangement of Windows' own keyboard symbol (Segoe Fluent Icons E765, the
# glyph the task tray icon is drawn from): four keys, three keys shifted half a key to the
# right, and a space bar under the second row. Few, large keys keep it recognisable at
# taskbar sizes; many small keys turned into a blur of dots at 24 and 32 px, and a short,
# wide body left so much empty canvas that the icon looked small next to other apps.

function GreyKey($g, [single] $x, [single] $y, [single] $w, [single] $h, [single] $r) {
    $key = RoundRect $x $y $w $h $r
    FillGradient $g $key $y ($y + $h) $keyTop $keyBottom
    $key.Dispose()
}

function SpaceBar($g, [single] $x, [single] $y, [single] $w, [single] $h, [single] $r) {
    $space = RoundRect $x $y $w $h $r
    FillDiagonal $g $space $x $y $w $h $blueLight $blueDark
    $space.Dispose()
}

# Full design (64 px and up) on a 256 grid. $s scales it to the target size.
function DrawFull($g, [single] $s) {
    $g.ScaleTransform($s, $s)

    # Body: full width and 200 of the 256 px height, so the icon fills its square.
    $body = RoundRect 0 28 256 200 16
    FillDiagonal $g $body 0 28 256 200 $bodyLight $bodyDark
    $body.Dispose()

    # Keys 44 x 44 on a 56 px pitch, 22 px inside the body.
    $kw = 44; $kh = 44; $pitch = 56; $left = 22; $r = 7
    $rows = 50, 106, 162

    # Row 1: four keys. Row 2: three keys, shifted half a key to the right.
    for ($i = 0; $i -lt 4; $i++) { GreyKey $g ($left + $i * $pitch) $rows[0] $kw $kh $r }
    $x2 = $left + $pitch / 2
    for ($i = 0; $i -lt 3; $i++) { GreyKey $g ($x2 + $i * $pitch) $rows[1] $kw $kh $r }

    # Space bar in dark blue (Calculator's "=" key) under row 2, with a small shadow
    # to lift it off the body.
    $sw = 2 * $pitch + $kw
    ShadowRoundRect $g $x2 $rows[2] $sw $kh $r 3 4 18
    SpaceBar $g $x2 $rows[2] $sw $kh $r

    $g.ResetTransform()
}

# Small sizes (16-48 px). Like Calculator, each size is laid out on its own pixel grid
# instead of scaling one drawing: every key has the same whole-pixel width, every gap is
# a whole pixel, and keys keep square corners (a rounded corner at this size is only a
# blurred pixel). Scaling one layout gave keys of uneven width at 20 and 24 px.
#
# Per size: key width and height, gap between keys in a row (Gap) and between rows
# (VGap), padding inside the body (x, y), and the body's corner radius. Row 2 shifts by
# half the key pitch (KW + Gap), rounded down to a whole pixel. Keys are square, with at
# least two pixels between them and the body edge (one pixel looked cramped).
$SmallLayouts = @{
    16 = @{ KW = 2; KH = 2; Gap = 2; VGap = 1; PadX = 1; PadY = 2; Radius = 1.0 }
    20 = @{ KW = 3; KH = 3; Gap = 1; VGap = 1; PadX = 2; PadY = 2; Radius = 1.0 }
    24 = @{ KW = 4; KH = 4; Gap = 1; VGap = 1; PadX = 2; PadY = 3; Radius = 1.5 }
    32 = @{ KW = 5; KH = 5; Gap = 2; VGap = 2; PadX = 3; PadY = 4; Radius = 2.0 }
    40 = @{ KW = 7; KH = 7; Gap = 2; VGap = 2; PadX = 3; PadY = 4; Radius = 2.5 }
    48 = @{ KW = 8; KH = 8; Gap = 3; VGap = 3; PadX = 3; PadY = 5; Radius = 3.0 }
}

function PixelRect($g, [int] $x, [int] $y, [int] $w, [int] $h, $c1, $c2, [bool] $diagonal) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddRectangle((New-Object System.Drawing.RectangleF($x, $y, $w, $h)))
    if ($diagonal) { FillDiagonal $g $p $x $y $w $h $c1 $c2 } else { FillGradient $g $p $y ($y + $h) $c1 $c2 }
    $p.Dispose()
}

function DrawSmall($g, [int] $size) {
    $L = $SmallLayouts[$size]
    $pitch = $L.KW + $L.Gap
    $shift = [Math]::Floor($pitch / 2)
    $keysW = 4 * $L.KW + 3 * $L.Gap
    $bodyW = $keysW + 2 * $L.PadX
    $bodyH = 3 * $L.KH + 2 * $L.VGap + 2 * $L.PadY

    # Centre the body on whole pixels.
    $bx = [Math]::Floor(($size - $bodyW) / 2)
    $by = [Math]::Floor(($size - $bodyH) / 2)

    $body = RoundRect $bx $by $bodyW $bodyH $L.Radius
    FillDiagonal $g $body $bx $by $bodyW $bodyH $bodyLight $bodyDark
    $body.Dispose()

    $kx = $bx + $L.PadX
    $ky = $by + $L.PadY
    $rowPitch = $L.KH + $L.VGap

    for ($i = 0; $i -lt 4; $i++) { PixelRect $g ($kx + $i * $pitch) $ky $L.KW $L.KH $keyTop $keyBottom $false }
    for ($i = 0; $i -lt 3; $i++) { PixelRect $g ($kx + $shift + $i * $pitch) ($ky + $rowPitch) $L.KW $L.KH $keyTop $keyBottom $false }

    # Space bar under row 2.
    PixelRect $g ($kx + $shift) ($ky + 2 * $rowPitch) (2 * $pitch + $L.KW) $L.KH $blueLight $blueDark $true
}

function Render([int] $size) {
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    if ($SmallLayouts.ContainsKey($size)) {
        # Whole-pixel coordinates are pixel boundaries only with the half-pixel offset on.
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
        DrawSmall $g $size
    } else {
        DrawFull $g ($size / 256.0)
    }

    $g.Dispose()
    return $bmp
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 96, 128, 256
$frames = @()

foreach ($size in $sizes) {
    $bmp = Render $size
    $png = Join-Path $OutDir ("icon-{0}.png" -f $size)
    $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png)

    if ($size -eq 256) {
        $data = [IO.File]::ReadAllBytes($png)
    } else {
        # 32bpp DIB: BITMAPINFOHEADER (height doubled), bottom-up BGRA rows, then a zero AND mask.
        $ms = New-Object IO.MemoryStream
        $w = New-Object IO.BinaryWriter($ms)
        $w.Write([int]40); $w.Write([int]$size); $w.Write([int]($size * 2))
        $w.Write([int16]1); $w.Write([int16]32); $w.Write([int]0)
        $w.Write([int]($size * $size * 4)); $w.Write([int]0); $w.Write([int]0); $w.Write([int]0); $w.Write([int]0)
        for ($y = $size - 1; $y -ge 0; $y--) {
            for ($x = 0; $x -lt $size; $x++) {
                $c = $bmp.GetPixel($x, $y)
                $w.Write([byte]$c.B); $w.Write([byte]$c.G); $w.Write([byte]$c.R); $w.Write([byte]$c.A)
            }
        }
        $maskRow = [int]([Math]::Ceiling($size / 32.0) * 4)
        $w.Write((New-Object byte[] ($maskRow * $size)))
        $w.Flush()
        $data = $ms.ToArray()
    }

    $frames += , @{ Size = $size; Data = $data }
    $bmp.Dispose()
}

# ICO container.
$ico = New-Object IO.MemoryStream
$w = New-Object IO.BinaryWriter($ico)
$w.Write([int16]0); $w.Write([int16]1); $w.Write([int16]$frames.Count)
$offset = 6 + 16 * $frames.Count
foreach ($f in $frames) {
    $dim = if ($f.Size -ge 256) { 0 } else { $f.Size }
    $w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([int16]1); $w.Write([int16]32); $w.Write([int]$f.Data.Length); $w.Write([int]$offset)
    $offset += $f.Data.Length
}
foreach ($f in $frames) { $w.Write($f.Data) }
$w.Flush()
[IO.File]::WriteAllBytes((Join-Path $OutDir 'AppIcon.ico'), $ico.ToArray())

# Preview sheet: every size at 1:1 on light and dark backgrounds, plus 256 enlarged view of 32 and 16.
$sheet = New-Object System.Drawing.Bitmap(900, 620)
$g = [System.Drawing.Graphics]::FromImage($sheet)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$g.Clear((C '#F3F3F3'))
$dark = New-Object System.Drawing.SolidBrush((C '#202020'))
$g.FillRectangle($dark, 0, 310, 900, 310); $dark.Dispose()
foreach ($band in 0, 1) {
    $x = 20
    foreach ($size in $sizes) {
        $img = [System.Drawing.Image]::FromFile((Join-Path $OutDir ("icon-{0}.png" -f $size)))
        $y = 20 + $band * 310
        $g.DrawImage($img, $x, $y, $size, $size)
        $x += $size + 16
        $img.Dispose()
    }
    $big32 = [System.Drawing.Image]::FromFile((Join-Path $OutDir 'icon-32.png'))
    $big16 = [System.Drawing.Image]::FromFile((Join-Path $OutDir 'icon-16.png'))
    $g.DrawImage($big32, 20, 20 + $band * 310 + 150, 128, 128)
    $g.DrawImage($big16, 170, 20 + $band * 310 + 150, 128, 128)
    $big32.Dispose(); $big16.Dispose()
}
$g.Dispose()
$sheet.Save((Join-Path $OutDir 'preview.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$sheet.Dispose()

'done: ' + (Join-Path $OutDir 'AppIcon.ico')
