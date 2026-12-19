# Toma las capturas de Grafana en el navegador (con la consola minimizada).
Set-Location -Path $PSScriptRoot
$CAP = Join-Path $PSScriptRoot "capturas"
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public class W2 {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
}
"@
[W2]::SetProcessDPIAware() | Out-Null
function Captura($nombre) {
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $bmp.Save((Join-Path $CAP "$nombre.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
}
$url = ((Get-Content (Join-Path $CAP "LISTO.txt")) -replace "^OK\s+","").Trim()
try { Invoke-WebRequest "$url/api/health" -UseBasicParsing -TimeoutSec 5 | Out-Null } catch {
    $out = Join-Path $env:TEMP "mk-service2.txt"; Remove-Item $out -ErrorAction SilentlyContinue
    Start-Process -FilePath "minikube" -ArgumentList "service","grafana","-n","grafana","--url" -RedirectStandardOutput $out -RedirectStandardError "$out.err" -WindowStyle Hidden
    for ($i = 0; $i -lt 60; $i++) { Start-Sleep 1; $m = Select-String -Path $out -Pattern "http://[^\s]+" -ErrorAction SilentlyContinue | Select-Object -First 1; if ($m) { $url = $m.Matches[0].Value; break } }
}
function Navegador {
    $prog = (Get-ItemProperty "HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\http\UserChoice" -ErrorAction SilentlyContinue).ProgId
    $nombre = if ($prog -like "Firefox*") { "firefox" } elseif ($prog -like "Chrome*") { "chrome" } else { "msedge" }
    foreach ($n in @($nombre, "firefox", "chrome", "msedge")) {
        $p = Get-Process $n -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
        if ($p) { Write-Host "Navegador: $n"; return $p }
    }
}
$shell = New-Object -ComObject Shell.Application
function AlFrenteNavegador {
    $shell.MinimizeAll(); Start-Sleep -Seconds 2
    $nav = Navegador
    if ($nav) { [W2]::ShowWindow($nav.MainWindowHandle, 3) | Out-Null }
    Start-Sleep -Seconds 3
}
Start-Process "$url/login"
Start-Sleep -Seconds 8
AlFrenteNavegador
Captura "06-grafana-login"
$panes = '{"a":{"datasource":"testdata","queries":[{"refId":"A","datasource":{"type":"grafana-testdata-datasource","uid":"testdata"},"scenarioId":"random_walk","seriesCount":3}],"range":{"from":"now-1h","to":"now"}}}'
Start-Process "$url/explore?schemaVersion=1&orgId=1&panes=$([uri]::EscapeDataString($panes))"
Start-Sleep -Seconds 10
AlFrenteNavegador
Start-Sleep -Seconds 3
Captura "07-grafana-explore"
$shell.UndoMinimizeALL()
"OK" | Out-File (Join-Path $CAP "GRAFANA-LISTO.txt")
