$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $RepoRoot

try {
    $Luac = "C:\Program Files (x86)\Lua\5.1\luac.exe"
    $Lua  = "C:\Program Files (x86)\Lua\5.1\lua.exe"

    if (-not (Test-Path $Luac)) {
        throw "luac.exe not found at $Luac"
    }
    if (-not (Test-Path $Lua)) {
        throw "lua.exe not found at $Lua"
    }

    Write-Host "=== 1. UTF-8 BOM Check (.lua & .toc) ==="
    $AllSource = Get-ChildItem -Path @("ShinyNoMore", "tests") -Recurse -Include *.lua, *.toc
    $BomErrors = 0
    foreach ($File in $AllSource) {
        $Bytes = [System.IO.File]::ReadAllBytes($File.FullName)
        if ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) {
            Write-Host "  [BOM] $($File.FullName)" -ForegroundColor Red
            $BomErrors++
        }
    }
    if ($BomErrors -gt 0) {
        throw "Found $BomErrors file(s) with UTF-8 BOM."
    }
    Write-Host "  OK: $($AllSource.Count) files without BOM." -ForegroundColor Green

    Write-Host "`n=== 2. TOC Coverage Check ==="
    $TocPath = Join-Path $RepoRoot "ShinyNoMore\ShinyNoMore.toc"
    $TocEntries = Get-Content $TocPath | Where-Object { $_ -and -not $_.StartsWith("#") } | ForEach-Object { $_.Trim() }
    $AddonLuaFiles = Get-ChildItem -Path "ShinyNoMore" -Recurse -Filter *.lua | ForEach-Object {
        $_.FullName.Substring((Join-Path $RepoRoot "ShinyNoMore\").Length)
    }

    foreach ($Entry in $TocEntries) {
        $Full = Join-Path $RepoRoot "ShinyNoMore\$Entry"
        if (-not (Test-Path -Path $Full)) {
            throw "TOC entry missing on disk: $Entry"
        }
    }
    foreach ($Rel in $AddonLuaFiles) {
        if ($TocEntries -cnotcontains $Rel) {
            throw "Lua file missing (or case mismatch) in ShinyNoMore.toc: $Rel"
        }
    }
    Write-Host "  OK: $($TocEntries.Count) TOC entries match disk with exact casing." -ForegroundColor Green

    Write-Host "`n=== 3. Lua 5.1 Syntax Check (luac -p) ==="
    $LuaFiles = Get-ChildItem -Path @("ShinyNoMore", "tests") -Recurse -Filter *.lua
    foreach ($File in $LuaFiles) {
        & $Luac -p $File.FullName
        if ($LASTEXITCODE -ne 0) {
            throw "luac -p failed for $($File.FullName)"
        }
    }
    Write-Host "  OK: $($LuaFiles.Count) Lua files compiled cleanly under Lua 5.1." -ForegroundColor Green

    Write-Host "`n=== 4. TGA Media Asset Check ==="
    $RequiredTgas = @(
        "obsidian_tile.tga",
        "bar_gloss.tga",
        "ghost_stripes.tga",
        "corner_filigree.tga",
        "crest_emblem.tga",
        "icon_frame.tga",
        "glow_radial.tga",
        "divider_ornate.tga",
        "shadow_edge.tga"
    )
    function Test-PowerOfTwo([int]$n) {
        return ($n -gt 0) -and (($n -band ($n - 1)) -eq 0)
    }
    foreach ($Name in $RequiredTgas) {
        $Full = Join-Path $RepoRoot "ShinyNoMore\Media\$Name"
        if (-not (Test-Path $Full)) {
            throw "Missing TGA media asset: $Name"
        }
        $Bytes = [System.IO.File]::ReadAllBytes($Full)
        if ($Bytes.Length -lt 18) {
            throw "Invalid TGA (too short): $Name"
        }
        $ImgType = $Bytes[2]
        $W = [BitConverter]::ToUInt16($Bytes, 12)
        $H = [BitConverter]::ToUInt16($Bytes, 14)
        $Bpp = $Bytes[16]
        if ($ImgType -ne 2 -or $Bpp -ne 32 -or -not (Test-PowerOfTwo $W) -or -not (Test-PowerOfTwo $H)) {
            throw "Invalid TGA header for $Name (type=$ImgType bpp=$Bpp size=${W}x${H})"
        }
    }
    Write-Host "  OK: $($RequiredTgas.Count) valid 32-bit power-of-two TGA assets verified." -ForegroundColor Green

    Write-Host "`n=== 5. Unit Tests (Lua 5.1) ==="
    & $Lua "tests\test_runner.lua"
    if ($LASTEXITCODE -ne 0) {
        throw "Lua unit test suite failed."
    }
}
finally {
    Pop-Location
}
