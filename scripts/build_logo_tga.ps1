param(
    [string]$SourcePath = "assets\logo-icon.jpg",
    [string]$OutputPath = "ShinyNoMore\Media\crest_emblem.tga",
    [string]$ScratchDir = $env:TEMP,
    [string]$PreviewPngPath = ""
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $RepoRoot

try {
    Add-Type -AssemblyName System.Drawing

    $SrcFull = [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $SourcePath))
    $OutFull = [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $OutputPath))
    if (-not (Test-Path $SrcFull)) {
        throw "Source image not found: $SrcFull"
    }

    if (-not (Test-Path $ScratchDir)) {
        New-Item -ItemType Directory -Force -Path $ScratchDir | Out-Null
    }
    $RawInput = Join-Path $ScratchDir "sno_logo_1024_bgra.raw"
    $RawPreview = Join-Path $ScratchDir "sno_logo_256_preview_bgra.raw"

    $srcImg = [System.Drawing.Image]::FromFile($SrcFull)
    $bmp = New-Object System.Drawing.Bitmap(1024, 1024, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        try {
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
            $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $g.DrawImage($srcImg, 0, 0, 1024, 1024)
        }
        finally {
            $g.Dispose()
        }

        $rect = New-Object System.Drawing.Rectangle(0, 0, 1024, 1024)
        $bmpData = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $byteCount = [Math]::Abs($bmpData.Stride) * 1024
            $bytes = New-Object byte[] $byteCount
            [System.Runtime.InteropServices.Marshal]::Copy($bmpData.Scan0, $bytes, 0, $byteCount)
            [System.IO.File]::WriteAllBytes($RawInput, $bytes)
        }
        finally {
            $bmp.UnlockBits($bmpData)
        }
    }
    finally {
        $bmp.Dispose()
        $srcImg.Dispose()
    }

    $NodeArgs = @("scripts\build_logo_tga.js", $RawInput, $OutFull)
    if ($PreviewPngPath) {
        $NodeArgs += $RawPreview
    }
    & node @NodeArgs
    if ($LASTEXITCODE -ne 0) {
        throw "build_logo_tga.js failed with exit code $LASTEXITCODE"
    }

    if ($PreviewPngPath) {
        $prevBytes = [System.IO.File]::ReadAllBytes($RawPreview)
        $prevBmp = New-Object System.Drawing.Bitmap(256, 256, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $pRect = New-Object System.Drawing.Rectangle(0, 0, 256, 256)
            $pData = $prevBmp.LockBits($pRect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            try {
                [System.Runtime.InteropServices.Marshal]::Copy($prevBytes, 0, $pData.Scan0, $prevBytes.Length)
            }
            finally {
                $prevBmp.UnlockBits($pData)
            }
            $prevParent = Split-Path -Parent $PreviewPngPath
            if ($prevParent -and -not (Test-Path $prevParent)) {
                New-Item -ItemType Directory -Force -Path $prevParent | Out-Null
            }
            $prevBmp.Save($PreviewPngPath, [System.Drawing.Imaging.ImageFormat]::Png)
            Write-Host "Saved preview PNG: $PreviewPngPath"
        }
        finally {
            $prevBmp.Dispose()
        }
    }
}
finally {
    Pop-Location
}
