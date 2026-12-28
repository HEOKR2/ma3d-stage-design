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

$ok3d = (Test-Path MA3D.exe) -and ((Get-Item MA3D.exe).Length -gt 100MB)
if (-not $ok3d) { $ok3d = Get-Installer 'MA 3D Software 3\.9\.63\.11' 'MA3D.exe' }
$okpc = (Test-Path onPC.exe) -and ((Get-Item onPC.exe).Length -gt 100MB)
if (-not $okpc) { $okpc = Get-Installer 'grandMA2 onPC Software 3\.9\.63\.11' 'onPC.exe' }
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
Start-Sleep -Seconds 30
Shot 'ma3d-launch'
Get-Process | Where-Object { $_.ProcessName -match 'MA3D|grandMA' } | ForEach-Object { Write-Host "PROC $($_.ProcessName) $($_.Id) title=$($_.MainWindowTitle)" }
Start-Sleep -Seconds 5
Shot 'ma3d-launch2'

# --- GUI automation helpers ---
Add-Type @"
using System; using System.Runtime.InteropServices;
public class Mouse {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint x,uint y,uint d,IntPtr e);
  public static void Click(int x,int y){ SetCursorPos(x,y); System.Threading.Thread.Sleep(250);
    mouse_event(0x0002,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(120);
    mouse_event(0x0004,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(400); }
  public static void DblClick(int x,int y){ Click(x,y); Click(x,y); }
  public static void Drag(int x1,int y1,int x2,int y2){ SetCursorPos(x1,y1); System.Threading.Thread.Sleep(300);
    mouse_event(0x0002,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(300);
    for(int i=1;i<=20;i++){ SetCursorPos(x1+(x2-x1)*i/20, y1+(y2-y1)*i/20); System.Threading.Thread.Sleep(60); }
    System.Threading.Thread.Sleep(300); mouse_event(0x0004,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(600); }
}
"@
function Click($x,$y){ [Mouse]::Click($x,$y) }
function DblClick($x,$y){ [Mouse]::DblClick($x,$y) }
function Drag($x1,$y1,$x2,$y2){ [Mouse]::Drag($x1,$y1,$x2,$y2) }

# bring MA3D to front via taskbar, then maximize it
Add-Type @"
using System; using System.Runtime.InteropServices;
public class Win {
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int n);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
"@
$proc = Get-Process MA3D | Select-Object -First 1
[Win]::ShowWindow($proc.MainWindowHandle, 3) | Out-Null
[Win]::SetForegroundWindow($proc.MainWindowHandle) | Out-Null
Start-Sleep -Seconds 3
Shot 'maximized'

# expand Assets > 3D Objects
# click Assets > 3D Objects expander (right panel)
Click 22 34
Start-Sleep -Seconds 2
[Mouse]::SetCursorPos(60,178)
Start-Sleep -Seconds 2
Click 255 202
Start-Sleep -Seconds 3
Shot 'importdlg'
Click 305 224
Start-Sleep -Seconds 3
Shot 'filedlg'
Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.SendKeys]::SendWait("$PWD\stage-design.3ds")
Start-Sleep -Seconds 1
[System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
Start-Sleep -Seconds 5
Shot 'afterimport'
Start-Sleep -Seconds 5
Shot 'afterimport2'
