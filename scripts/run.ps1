$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force -Path shots | Out-Null

function Shot($name) {
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  $b = [System.Windows.Forms.SystemInformation]::VirtualScreen
  $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $bmp.Save("$PWD\shots\$name.png", [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
  Write-Host "shot $name $($b.Width)x$($b.Height)"
}

# Find official download links on MA Lighting page
$page = Invoke-WebRequest -Uri 'https://www.malighting.com/downloads/products/grandma2/' -UseBasicParsing
$links = $page.Links | ForEach-Object { $_.href } | Where-Object { $_ }
Write-Host "total links: $($links.Count)"
$idx = $page.Content.IndexOf('MA 3D Software 3.9.63.11')
Write-Host "idx=$idx"
if ($idx -gt 0) { Write-Host $page.Content.Substring([Math]::Max(0,$idx-800), 1200) }

function Get-Installer($pattern, $out) {
  $html = $page.Content
  $plain = $pattern -replace '\\',''
  $idx = $html.IndexOf($plain)
  if ($idx -lt 0) { Write-Host "NO TEXT for $plain"; return $false }
  $before = $html.Substring(0, $idx)
  $m = [regex]::Matches($before, 'href="([^"]+)"')
  if ($m.Count -eq 0) { Write-Host "NO LINK for $plain"; return $false }
  $href = [System.Net.WebUtility]::HtmlDecode($m[$m.Count-1].Groups[1].Value)
  if ($href -notmatch '^https?://') { $href = 'https://www.malighting.com' + $href }
  # href is an EULA lightbox; the real file URL is base64 inside the download param
  $dm = [regex]::Match($href, 'download%5D=([^&]+)')
  if ($dm.Success) {
    $b64 = [System.Net.WebUtility]::UrlDecode($dm.Groups[1].Value)
    $decoded = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64))
    $um = [regex]::Match($decoded, 'https://[^"]+')
    if ($um.Success) { $href = $um.Value }
  }
  Write-Host "downloading $out"
  Invoke-WebRequest -Uri $href -OutFile $out -UseBasicParsing
  $f = Get-Item $out
  Write-Host "$out size $($f.Length)"
  return ($f.Length -gt 100MB)
}

$ok3d = Get-Installer 'MA 3D Software 3\.9\.63\.11' 'MA3D.exe'
$okpc = Get-Installer 'grandMA2 onPC Software 3\.9\.63\.11' 'onPC.exe'
if (-not $ok3d) { Write-Host 'MA3D download failed'; exit 1 }

Write-Host 'installing MA3D silent...'
$p = Start-Process .\MA3D.exe -ArgumentList '/S' -PassThru
if (-not $p.WaitForExit(300000)) { Write-Host 'MA3D install timeout, killing'; $p.Kill() }
Write-Host "MA3D install exit $($p.ExitCode)"
Shot 'after-install'

Get-ChildItem 'C:\Program Files (x86)\MALighting Technologies','C:\Program Files\MALighting Technologies','C:\ProgramData\MALighting Technologies' -Recurse -Filter 'MA3D.exe' -ErrorAction SilentlyContinue |
  ForEach-Object { Write-Host "FOUND $($_.FullName)" }
$ma3d = Get-ChildItem 'C:\Program Files (x86)','C:\Program Files' -Recurse -Filter 'MA3D.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $ma3d) { Write-Host 'MA3D.exe not found after install'; Shot 'no-ma3d'; exit 1 }

Write-Host "launching $($ma3d.FullName)"
Start-Process $ma3d.FullName
Start-Sleep -Seconds 45
Shot 'ma3d-launch'
Get-Process | Where-Object { $_.ProcessName -match 'MA3D|grandMA' } | ForEach-Object { Write-Host "PROC $($_.ProcessName) $($_.Id) title=$($_.MainWindowTitle)" }
Start-Sleep -Seconds 20
Shot 'ma3d-launch2'
