# P7 - Disponibilidad de ISMAQ durante la rotacion de la contrasena de la BD.
# Requisitos: Vault desbloqueado e ISMAQ corriendo (dotnet run --launch-profile https).
# Uso (desde la carpeta issef-vault-devsecops):  powershell -ExecutionPolicy Bypass -File .\pruebas\p7-disponibilidad.ps1
param(
  [string]$Url = "https://localhost:7084/api/auth/login",
  [string]$Email = "admin@framework.local",
  [string]$Password = "GrupoTres2026Vault",
  [int]$Segundos = 60,
  [int]$RotarEn = 15
)
$repo = Split-Path -Parent $PSScriptRoot
$body = @{ email = $Email; password = $Password } | ConvertTo-Json
$ok = 0; $fail = 0; $lat = @(); $t0 = Get-Date; $rotada = $false
Write-Host "Consultando ISMAQ cada 0,5 s durante $Segundos s; la contrasena se rota a los $RotarEn s..." -ForegroundColor Cyan
while (((Get-Date) - $t0).TotalSeconds -lt $Segundos) {
  if (-not $rotada -and ((Get-Date) - $t0).TotalSeconds -ge $RotarEn) {
    $rotada = $true
    $job = Start-Job -ScriptBlock { param($r) Set-Location $r; docker compose exec -T vault sh /scripts/demo-2-rotacion-bd.sh } -ArgumentList $repo
    Write-Host ("[{0}] ROTACION lanzada (demo-2)" -f (Get-Date -Format HH:mm:ss)) -ForegroundColor Yellow
  }
  $s = Get-Date
  try {
    Invoke-RestMethod -Uri $Url -Method Post -Body $body -ContentType "application/json" -TimeoutSec 5 | Out-Null
    $ok++; $lat += ((Get-Date) - $s).TotalMilliseconds
  } catch {
    $fail++; Write-Host ("[{0}] FALLO: {1}" -f (Get-Date -Format HH:mm:ss), $_.Exception.Message) -ForegroundColor Red
  }
  Start-Sleep -Milliseconds 500
}
if ($job) { Write-Host "`n--- Salida de la rotacion ---"; Receive-Job $job -Wait | Select-Object -Last 6 }
$total = $ok + $fail
$prom = if ($lat.Count) { [math]::Round(($lat | Measure-Object -Average).Average, 1) } else { 0 }
$max = if ($lat.Count) { [math]::Round(($lat | Measure-Object -Maximum).Maximum, 1) } else { 0 }
Write-Host "`n===== RESULTADO P7 =====" -ForegroundColor Green
Write-Host ("Peticiones: {0}   OK: {1}   Fallidas: {2}" -f $total, $ok, $fail)
Write-Host ("Disponibilidad: {0:P2}" -f ($(if ($total) { $ok / $total } else { 0 })))
Write-Host ("Latencia media: {0} ms   Latencia maxima: {1} ms" -f $prom, $max)
