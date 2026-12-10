# Add to Collider: drop wallpapers, videos and songs (files or folders, from
# anywhere) and they are published into the Collider app's theme list.
# Originals are only READ and COPIED; they are never moved or changed, and
# nothing is re-encoded. Uses git with the GitHub sign-in already on this PC.
# Nothing to install. Windows PowerShell 5.1+.

$ErrorActionPreference = 'Stop'
$Repo     = $(if ($env:COLLIDER_REPO) { $env:COLLIDER_REPO } else { 'https://github.com/Davidebri1/collider-media.git' })
$WorkDir  = $(if ($env:COLLIDER_WORKDIR) { $env:COLLIDER_WORKDIR } else { Join-Path $env:LOCALAPPDATA 'Collider\collider-media' })
$MaxBytes = 95MB   # GitHub refuses files over 100 MB

$VideoExt = '.mp4','.m4v','.mov','.webm'
$ImageExt = '.jpg','.jpeg','.png','.webp','.gif','.bmp'
$AudioExt = '.mp3','.m4a','.aac','.wav','.ogg','.flac','.opus'

function Get-MediaKind([string]$path) {
  $e = [IO.Path]::GetExtension($path).ToLowerInvariant()
  if ($VideoExt -contains $e) { return 'video' }
  if ($ImageExt -contains $e) { return 'image' }
  if ($AudioExt -contains $e) { return 'audio' }
  return $null
}

function Get-NiceName([string]$path) {
  $b = [IO.Path]::GetFileNameWithoutExtension($path) -replace '[_\-\.]+', ' '
  $b = ($b -replace '\s+', ' ').Trim()
  if (-not $b) { return [IO.Path]::GetFileName($path) }
  $ti = (Get-Culture).TextInfo
  return $ti.ToTitleCase($b.ToLowerInvariant())
}

function New-Slug([string]$path) {
  $b = [IO.Path]::GetFileNameWithoutExtension($path).ToLowerInvariant() -replace '[^a-z0-9]+', '-'
  $b = $b.Trim('-'); if ($b.Length -gt 48) { $b = $b.Substring(0, 48).Trim('-') }
  if (-not $b) { $b = 'theme' }
  $chars = 'abcdefghijklmnopqrstuvwxyz'
  $r = -join (1..6 | ForEach-Object { $chars[(Get-Random -Maximum 26)] })
  return "$b-$r"
}

# Files and folders (recursively) -> distinct media files.
function Expand-Inputs([string[]]$paths) {
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($p in $paths) {
    if (-not $p) { continue }
    if (Test-Path -LiteralPath $p -PathType Container) {
      Get-ChildItem -LiteralPath $p -Recurse -File | ForEach-Object { if (Get-MediaKind $_.FullName) { $out.Add($_.FullName) } }
    } elseif ((Test-Path -LiteralPath $p -PathType Leaf) -and (Get-MediaKind $p)) { $out.Add((Resolve-Path -LiteralPath $p).Path) }
  }
  return @($out | Select-Object -Unique)
}

# Adds catalog entries for $items (objects with Kind, Name, Slug, Ext, Width,
# Height, Fps, Source, HasPoster). Existing entries are never touched.
function Add-CatalogEntries($catalog, $items) {
  $themes = [System.Collections.ArrayList]@($catalog.themes)
  $tracks = [System.Collections.ArrayList]@($catalog.ambientTracks)
  foreach ($it in $items) {
    if ($it.Kind -eq 'audio') {
      [void]$tracks.Add([ordered]@{ title = $it.Name; audio = "tracks/$($it.Slug)$($it.Ext)"; art = '' })
      continue
    }
    $dir = "themes/$($it.Slug)"
    $e = [ordered]@{
      slug = $it.Slug; name = $it.Name; collection = 'Collider Themes'; creator = 'David Ebri'
      tier = $(if ($it.Kind -eq 'video') { 'Free Live Loop' } else { 'Free Still' })
      premium = $false; price = $null; productId = $null
      poster = $(if ($it.Kind -eq 'image') { "$dir/original$($it.Ext)" } elseif ($it.HasPoster) { "$dir/poster.jpg" } else { $null })
    }
    if ($it.Kind -eq 'video') { $e.video = "$dir/original$($it.Ext)" } else { $e.still = "$dir/original$($it.Ext)" }
    $e.tracks = @(); if ($it.Width) { $e.width = $it.Width }; if ($it.Height) { $e.height = $it.Height }
    if ($it.Fps) { $e.fps = $it.Fps }; $e.source = $it.Source
    [void]$themes.Add($e)
  }
  $catalog.themes = $themes.ToArray()
  if ($catalog.PSObject.Properties['ambientTracks']) { $catalog.ambientTracks = $tracks.ToArray() } else { $catalog | Add-Member ambientTracks $tracks.ToArray() }
  $catalog.updated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  return $catalog
}

function Write-Utf8([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding $false)) }

function Invoke-Git { $a = @($args | ForEach-Object { $_ })   # flattens array arguments
  $o = & git -C $WorkDir @a 2>&1; if ($LASTEXITCODE -ne 0) { throw "git $($a -join ' ') failed:`n$o" }; return $o }

# Copies originals (byte for byte) into the repo, updates themes.json, pushes.
function Publish-Items($items, [scriptblock]$say) {
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'Git is not installed on this PC (https://git-scm.com).' }
  if (-not (Test-Path (Join-Path $WorkDir '.git'))) {
    & $say 'Connecting to collider-media (first run)...'
    New-Item -ItemType Directory -Force -Path (Split-Path $WorkDir) | Out-Null
    & git clone --filter=blob:none --sparse --depth 1 $Repo $WorkDir 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not reach github.com/Davidebri1/collider-media with this PC''s GitHub sign-in.' }
  }
  & $say 'Getting the latest theme list...'
  Invoke-Git sparse-checkout set --no-cone '/themes.json' | Out-Null
  Invoke-Git fetch --depth 1 origin main | Out-Null
  Invoke-Git reset --hard FETCH_HEAD | Out-Null
  $catPath = Join-Path $WorkDir 'themes.json'
  $catalog = Get-Content -LiteralPath $catPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $added = @(); $rels = @('themes.json')
  foreach ($it in $items) {
    $rel = $(if ($it.Kind -eq 'audio') { "tracks/$($it.Slug)$($it.Ext)" } else { "themes/$($it.Slug)/original$($it.Ext)" })
    $dst = Join-Path $WorkDir ($rel -replace '/', '\')
    New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
    & $say "Copying $($it.Name)..."
    Copy-Item -LiteralPath $it.Path -Destination $dst   # copy only; the original stays where it is
    if ($it.PosterBitmap) { $it.PosterBitmap.Save((Join-Path (Split-Path $dst) 'poster.jpg'), (('System.Drawing.Imaging.ImageFormat' -as [type])::Jpeg)); $it.HasPoster = $true }
    $rels += $rel; if ($it.HasPoster) { $rels += ($rel -replace '[^/]+$', 'poster.jpg') }
    $added += $it
  }
  $catalog = Add-CatalogEntries $catalog $added
  Write-Utf8 $catPath ($catalog | ConvertTo-Json -Depth 30)
  & $say 'Publishing...'
  Invoke-Git add --sparse -- $rels | Out-Null
  if (-not (& git -C $WorkDir config user.name)) { Invoke-Git config user.name 'David Ebri' | Out-Null; Invoke-Git config user.email 'Davidebri1@users.noreply.github.com' | Out-Null }
  Invoke-Git commit -q -m "Add $($added.Count) item(s) via Add to Collider" | Out-Null
  Invoke-Git push origin HEAD:main | Out-Null
  return $added.Count
}

if ($env:COLLIDER_TEST) { return }   # tests dot-source the functions above

# ---------------------------------------------------------------- Windows UI
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Runtime.InteropServices;
public static class ShellThumb {
  [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IShellItemImageFactory { void GetImage(SIZE size, int flags, out IntPtr phbm); }
  [StructLayout(LayoutKind.Sequential)] struct SIZE { public int cx, cy; public SIZE(int x, int y) { cx = x; cy = y; } }
  [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
  static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, [MarshalAs(UnmanagedType.LPStruct)] Guid riid, [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory f);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
  public static Bitmap Get(string path, int size) {
    IShellItemImageFactory f; SHCreateItemFromParsingName(path, IntPtr.Zero, typeof(IShellItemImageFactory).GUID, out f);
    IntPtr h; f.GetImage(new SIZE(size, size), 0x0, out h);   // SIIGBF_RESIZETOFIT
    try { var b = Image.FromHbitmap(h); return b; } finally { DeleteObject(h); }
  }
}
'@

$shell = New-Object -ComObject Shell.Application
function Get-Info([string]$path) {
  $kind = Get-MediaKind $path
  $it = [pscustomobject]@{ Path = $path; Kind = $kind; Name = (Get-NiceName $path); Slug = (New-Slug $path)
    Ext = [IO.Path]::GetExtension($path).ToLowerInvariant(); Source = [IO.Path]::GetFileName($path)
    Width = $null; Height = $null; Fps = $null; Length = ''; Bytes = (Get-Item -LiteralPath $path).Length
    Thumb = $null; PosterBitmap = $null; HasPoster = $false }
  try {
    $f = $shell.Namespace((Split-Path $path)).ParseName((Split-Path $path -Leaf))
    if ($kind -eq 'image') { $it.Width = $f.ExtendedProperty('System.Image.HorizontalSize'); $it.Height = $f.ExtendedProperty('System.Image.VerticalSize') }
    if ($kind -eq 'video') {
      $it.Width = $f.ExtendedProperty('System.Video.FrameWidth'); $it.Height = $f.ExtendedProperty('System.Video.FrameHeight')
      $fr = $f.ExtendedProperty('System.Video.FrameRate'); if ($fr) { $it.Fps = [math]::Round($fr / 1000.0, 3) } }
    $d = $f.ExtendedProperty('System.Media.Duration')
    if ($d) { $ts = [TimeSpan]::FromTicks([long]$d); $it.Length = '{0}:{1:00}' -f [int][math]::Floor($ts.TotalMinutes), $ts.Seconds }
  } catch {}
  try { $it.Thumb = [ShellThumb]::Get($path, 256) } catch {}
  if ($kind -eq 'video') { try { $it.PosterBitmap = [ShellThumb]::Get($path, 1280) } catch {} }
  return $it
}

[System.Windows.Forms.Application]::EnableVisualStyles()
$form = New-Object Windows.Forms.Form -Property @{ Text = 'Add to Collider'; Width = 980; Height = 700; StartPosition = 'CenterScreen'; AllowDrop = $true; BackColor = [Drawing.Color]::FromArgb(24,24,28); ForeColor = 'White' }
$hint = New-Object Windows.Forms.Label -Property @{ Text = 'Drop wallpapers, videos, songs or folders here. Untick anything you do not want, then press Add. Your original files are not moved or changed.'; Dock = 'Top'; Height = 40; Padding = '12,12,12,0' }
$list = New-Object Windows.Forms.ListView -Property @{ View = 'LargeIcon'; CheckBoxes = $true; Dock = 'Fill'; AllowDrop = $true; BackColor = [Drawing.Color]::FromArgb(32,32,38); ForeColor = 'White'; BorderStyle = 'None' }
$imgs = New-Object Windows.Forms.ImageList -Property @{ ImageSize = New-Object Drawing.Size 192, 108; ColorDepth = 'Depth32Bit' }
$list.LargeImageList = $imgs
$bar = New-Object Windows.Forms.Panel -Property @{ Dock = 'Bottom'; Height = 56 }
$status = New-Object Windows.Forms.Label -Property @{ Left = 12; Top = 18; Width = 700; Text = '' }
$add = New-Object Windows.Forms.Button -Property @{ Text = 'Add'; Width = 120; Height = 34; Top = 11; Anchor = 'Right,Top'; FlatStyle = 'Flat'; BackColor = 'White'; ForeColor = 'Black' }
$add.Left = $form.ClientSize.Width - 136
$bar.Controls.AddRange(@($status, $add)); $form.Controls.AddRange(@($list, $hint, $bar))
$items = @{}

function Add-Paths([string[]]$paths) {
  foreach ($p in (Expand-Inputs $paths)) {
    if ($items.ContainsKey($p)) { continue }
    $status.Text = "Reading $(Split-Path $p -Leaf)..."; [Windows.Forms.Application]::DoEvents()
    $it = Get-Info $p; $items[$p] = $it
    $key = [string]$items.Count
    $thumb = New-Object Drawing.Bitmap 192, 108
    $g = [Drawing.Graphics]::FromImage($thumb); $g.Clear([Drawing.Color]::FromArgb(48,48,56))
    if ($it.Thumb) { $s = [math]::Min(192 / $it.Thumb.Width, 108 / $it.Thumb.Height); $w = $it.Thumb.Width * $s; $h = $it.Thumb.Height * $s; $g.DrawImage($it.Thumb, (192 - $w) / 2, (108 - $h) / 2, $w, $h) }
    $g.Dispose(); $imgs.Images.Add($key, $thumb)
    $meta = @($(if ($it.Width) { "$($it.Width)x$($it.Height)" }), $it.Length, $it.Kind) | Where-Object { $_ }
    $lv = New-Object Windows.Forms.ListViewItem -Property @{ Text = "$($it.Name)`n$($meta -join ' · ')"; ImageKey = $key; Checked = $true; Tag = $p }
    if ($it.Bytes -gt $MaxBytes) { $lv.Checked = $false; $lv.Text += "`nover 95 MB (GitHub limit)"; $lv.ForeColor = 'Gray' }
    [void]$list.Items.Add($lv)
  }
  $status.Text = "$($list.CheckedItems.Count) of $($list.Items.Count) selected"
}

$onEnter = { param($s, $e) if ($e.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) { $e.Effect = 'Copy' } }
$onDrop  = { param($s, $e) Add-Paths ([string[]]$e.Data.GetData([Windows.Forms.DataFormats]::FileDrop)) }
foreach ($c in @($form, $list)) { $c.Add_DragEnter($onEnter); $c.Add_DragDrop($onDrop) }
$list.Add_ItemChecked({ $status.Text = "$($list.CheckedItems.Count) of $($list.Items.Count) selected" })
$add.Add_Click({
  $sel = @($list.CheckedItems | ForEach-Object { $items[$_.Tag] } | Where-Object { $_.Bytes -le $MaxBytes })
  if (-not $sel.Count) { $status.Text = 'Nothing selected.'; return }
  $add.Enabled = $false
  try {
    $n = Publish-Items $sel { param($m) $status.Text = $m; [Windows.Forms.Application]::DoEvents() }
    $status.Text = "Done. $n item(s) added; they appear in Collider within a couple of minutes."
    [Windows.Forms.MessageBox]::Show("Done. $n item(s) added to Collider.", 'Add to Collider') | Out-Null
    $list.Items.Clear(); $items.Clear(); $imgs.Images.Clear()
  } catch { $status.Text = 'Not added.'; [Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Add to Collider') | Out-Null }
  finally { $add.Enabled = $true }
})
$form.Add_Shown({ if ($script:startPaths) { Add-Paths $script:startPaths } })
$script:startPaths = [string[]]$args
[void]$form.ShowDialog()
