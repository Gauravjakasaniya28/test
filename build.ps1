# Builds web-sized copies of every photo in ..\o-pic and writes photos.js
# Run again whenever you add/remove photos:  powershell -ExecutionPolicy Bypass -File build.ps1
param(
  [string]$Source = (Join-Path $PSScriptRoot "..\o-pic"),
  [int]$FullSize = 1600,
  [int]$ThumbSize = 600
)
Add-Type -AssemblyName System.Drawing

$out = $PSScriptRoot
$fullDir = Join-Path $out "p"
$thumbDir = Join-Path $out "t"
New-Item -ItemType Directory -Force $fullDir, $thumbDir | Out-Null

$jpeg = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" }

function Save-Resized($img, [int]$max, [string]$path, [long]$quality) {
  $scale = [Math]::Min(1.0, $max / [Math]::Max($img.Width, $img.Height))
  $w = [int]($img.Width * $scale); $h = [int]($img.Height * $scale)
  $bmp = New-Object System.Drawing.Bitmap $w, $h
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.Clear([System.Drawing.Color]::White)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.DrawImage($img, 0, 0, $w, $h)
  $p = New-Object System.Drawing.Imaging.EncoderParameters 1
  $p.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality, $quality)
  $bmp.Save($path, $jpeg, $p)
  $g.Dispose(); $bmp.Dispose()
  return @($w, $h)
}

$ellipsis = [string][char]0x2026
$entries = @()
$used = @{}
$files = Get-ChildItem $Source -File | Where-Object { $_.Extension -match '^\.(png|jpe?g|webp|bmp)$' } | Sort-Object Name
$i = 0
foreach ($f in $files) {
  $i++
  $base = [IO.Path]::GetFileNameWithoutExtension($f.Name)
  # Title: drop trailing _hash, ".png" leftovers, ellipsis, underscores
  $title = $base -replace '_[0-9a-f]{8}$', '' -replace '\.png$', ''
  $title = $title.Replace($ellipsis, '').Replace('_', ' ').Trim()
  # Safe file name
  $safe = ($base.Replace($ellipsis, '') -replace '[^A-Za-z0-9\-]+', '-').Trim('-').ToLower()
  if ($used.ContainsKey($safe)) { $safe = "$safe-$i" }
  $used[$safe] = $true
  # File name = the 8-char code at the end of the original name (used in share links)
  $key = if ($safe -match '([0-9a-f]{8})$') { $Matches[1] } else { $safe }
  $name = "$key.jpg"
  $fullPath = Join-Path $fullDir $name
  $thumbPath = Join-Path $thumbDir $name

  $img = [System.Drawing.Image]::FromFile($f.FullName)
  try {
    if (-not (Test-Path $fullPath)) { $null = Save-Resized $img $FullSize $fullPath 82 }
    # (no separate thumbnails: the hosted page uses p/ for both grid and full view)
    $w = $img.Width; $h = $img.Height
  } finally { $img.Dispose() }

  $entries += [pscustomobject]@{ id = $safe; title = $title; file = $name; w = $w; h = $h }
  Write-Host "[$i/$($files.Count)] $name"
}

$json = $entries | ConvertTo-Json -Compress
if ($entries.Count -eq 1) { $json = "[$json]" }
[IO.File]::WriteAllText((Join-Path $out "photos.js"), "window.PHOTOS = $json;", (New-Object System.Text.UTF8Encoding $false))
Write-Host "Done: $($entries.Count) photos"
