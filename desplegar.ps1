# Despliega Grafana en minikube, ejecuta todas las pruebas de la tarea
# y guarda automaticamente las capturas de pantalla en la carpeta "capturas".
$ErrorActionPreference = "Continue"
Set-Location -Path $PSScriptRoot
$NS  = "grafana"
$CAP = Join-Path $PSScriptRoot "capturas"
New-Item -ItemType Directory -Force -Path $CAP | Out-Null
Start-Transcript -Path (Join-Path $CAP "log.txt") -Force | Out-Null

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public class W {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
"@
[W]::SetProcessDPIAware() | Out-Null
$hwnd = [W]::GetConsoleWindow()

if (-not (Get-Command kubectl -ErrorAction SilentlyContinue)) {
    function kubectl { minikube kubectl -- @args }
}

function AlFrente { [W]::ShowWindow($hwnd, 6) | Out-Null; Start-Sleep -Milliseconds 400; [W]::ShowWindow($hwnd, 3) | Out-Null; [W]::SetForegroundWindow($hwnd) | Out-Null; Start-Sleep -Milliseconds 800 }
function Captura($nombre) {
    Start-Sleep -Seconds 1
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $bmp.Save((Join-Path $CAP "$nombre.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    Write-Host "   [captura guardada: $nombre.png]" -ForegroundColor DarkGray
}
function Paso($titulo) { Clear-Host; AlFrente; Write-Host "=== $titulo ===" -ForegroundColor Cyan; Write-Host "" }
function Run($cmd) { Write-Host "PS> $cmd" -ForegroundColor Green; Invoke-Expression $cmd; Write-Host "" }

AlFrente
Write-Host "Esperando a Docker Desktop..." -ForegroundColor Yellow
for ($i = 0; $i -lt 60; $i++) { docker info *> $null; if ($LASTEXITCODE -eq 0) { break }; Start-Sleep 5 }
if ($LASTEXITCODE -ne 0) { Write-Host "Docker Desktop no esta abierto." -ForegroundColor Red; "ERROR: docker" | Out-File (Join-Path $CAP "LISTO.txt"); Stop-Transcript; Start-Sleep 30; exit 1 }

Paso "1. Iniciar el cluster minikube"
Run "minikube start --driver=docker"
Captura "02-minikube-start"

Paso "2. Crear los objetos de Kubernetes"
Run "kubectl apply -f k8s/00-namespace.yaml"
Run "kubectl apply -f k8s/01-secret.yaml -f k8s/02-configmap.yaml -f k8s/03-deployment.yaml -f k8s/04-service.yaml"
Captura "03-kubectl-apply"

Write-Host "Esperando que los pods esten listos..." -ForegroundColor Yellow
kubectl rollout status deployment/grafana -n $NS --timeout=400s
Paso "3. Deployment, ReplicaSet y Pods"
Run "kubectl get deployment,rs,pods -n grafana -o wide"
Captura "04-deployment-replicaset-pods"

Paso "4. Exposicion de Grafana con Service NodePort"
$out = Join-Path $env:TEMP "mk-service.txt"; Remove-Item $out -ErrorAction SilentlyContinue
Start-Process -FilePath "minikube" -ArgumentList "service","grafana","-n","grafana","--url" -RedirectStandardOutput $out -RedirectStandardError "$out.err" -WindowStyle Hidden
$url = $null
for ($i = 0; $i -lt 60 -and -not $url; $i++) { Start-Sleep 1; if (Test-Path $out) { $m = Select-String -Path $out -Pattern "http://[^\s]+" | Select-Object -First 1; if ($m) { $url = $m.Matches[0].Value } } }
if (-not $url) {
    Start-Process -FilePath "kubectl" -ArgumentList "port-forward","svc/grafana","3000:80","-n","grafana" -WindowStyle Hidden
    Start-Sleep 5; $url = "http://127.0.0.1:3000"
}
Run "kubectl get svc -n grafana -o wide"
Write-Host "PS> minikube service grafana -n grafana --url" -ForegroundColor Green
Write-Host $url
Captura "05-service-nodeport"

Start-Process "$url/login"
Start-Sleep -Seconds 12
Captura "06-grafana-login"
$panes = '{"a":{"datasource":"testdata","queries":[{"refId":"A","datasource":{"type":"grafana-testdata-datasource","uid":"testdata"},"scenarioId":"random_walk","seriesCount":3}],"range":{"from":"now-1h","to":"now"}}}'
Start-Process "$url/explore?schemaVersion=1&orgId=1&panes=$([uri]::EscapeDataString($panes))"
Start-Sleep -Seconds 12
Captura "07-grafana-explore"

Paso "5. Autorreparacion: el ReplicaSet reemplaza un pod eliminado"
$pod = kubectl get pods -n $NS -l app=grafana -o jsonpath="{.items[0].metadata.name}"
Run "kubectl delete pod $pod -n grafana --wait=false"
Start-Sleep -Seconds 3
Run "kubectl get pods -n grafana -l app=grafana"
Captura "08-autorreparacion"

Paso "6. Escalado del Deployment a 5 replicas"
Run "kubectl scale deployment grafana --replicas=5 -n grafana"
kubectl rollout status deployment/grafana -n $NS --timeout=400s | Out-Null
Run "kubectl get rs,pods -n grafana -l app=grafana"
Captura "09-escalado"
kubectl scale deployment grafana --replicas=3 -n $NS | Out-Null
kubectl rollout status deployment/grafana -n $NS --timeout=400s | Out-Null

Paso "7. Rolling update a grafana 11.4.0"
kubectl annotate deployment/grafana kubernetes.io/change-cause="Version inicial grafana 11.3.0" -n $NS --overwrite | Out-Null
Run "kubectl set image deployment/grafana grafana=grafana/grafana:11.4.0 -n grafana"
kubectl annotate deployment/grafana kubernetes.io/change-cause="Actualizacion a grafana 11.4.0" -n $NS --overwrite | Out-Null
Run "kubectl rollout status deployment/grafana -n grafana --timeout=400s"
Run "kubectl get rs -n grafana -o wide"
Captura "10-rolling-update"

Paso "8. Historial de versiones y rollback"
Run "kubectl rollout history deployment/grafana -n grafana"
Run "kubectl rollout undo deployment/grafana -n grafana"
Run "kubectl rollout status deployment/grafana -n grafana --timeout=400s"
Run "kubectl get rs -n grafana -o wide"
Captura "11-rollback"

Paso "9. ReplicaSet independiente"
Run "kubectl apply -f k8s/demo-replicaset.yaml"
kubectl wait --for=condition=Ready pod -l app=grafana-rs -n $NS --timeout=300s | Out-Null
Run "kubectl get rs grafana-rs -n grafana -o wide"
Run "kubectl get pods -n grafana -l app=grafana-rs"
Captura "12-replicaset-independiente"

Paso "LISTO"
Write-Host "Capturas guardadas en: $CAP" -ForegroundColor Green
Write-Host "Grafana: $url"
"OK $url" | Out-File (Join-Path $CAP "LISTO.txt")
Stop-Transcript | Out-Null
Start-Sleep -Seconds 600
