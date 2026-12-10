# P8 - Contingencia: ISMAQ sigue operando si Vault se detiene.
# Requisitos: Vault desbloqueado e ISMAQ corriendo (dotnet run --launch-profile https).
# Uso (desde la carpeta issef-vault-devsecops):  powershell -ExecutionPolicy Bypass -File .\pruebas\p8-contingencia.ps1
param(
  [string]$Url = "https://localhost:7084/api/auth/login",
  [string]$Email = "admin@framework.local",
  [string]$Password = "GrupoTres2026Vault",
  [int]$Segundos = 40
)
Set-Location (Split-Path -Parent $PSScriptRoot)
$body = @{ email = $Email; password = $Password } | ConvertTo-Json
Write-Host "1) Se detiene Vault (simula caida del gestor de secretos)" -ForegroundColor Yellow
$t = Get-Date; docker compose stop vault | Out-Null
Write-Host ("   Vault detenido a las {0}" -f (Get-Date -Format HH:mm:ss))
Write-Host "2) ISMAQ sigue recibiendo peticiones durante $Segundos s con Vault caido" -ForegroundColor Yellow
$ok = 0; $fail = 0; $t0 = Get-Date
while (((Get-Date) - $t0).TotalSeconds -lt $Segundos) {
  try { Invoke-RestMethod -Uri $Url -Method Post -Body $body -ContentType "application/json" -TimeoutSec 5 | Out-Null; $ok++ }
  catch { $fail++; Write-Host ("   [{0}] FALLO: {1}" -f (Get-Date -Format HH:mm:ss), $_.Exception.Message) -ForegroundColor Red }
  Start-Sleep -Milliseconds 500
}
Write-Host ("   Peticiones con Vault caido -> OK: {0}  Fallidas: {1}" -f $ok, $fail)
Write-Host "3) Se recupera Vault: arranca SELLADO y se desbloquea con 2 de 3 llaves" -ForegroundColor Yellow
docker compose start vault | Out-Null
Start-Sleep -Seconds 3
docker compose exec -T vault vault status 2>$null | Select-String "Sealed"
$r0 = Get-Date
docker compose exec -T vault sh /scripts/00-init-unseal.sh
Write-Host ("   Vault operativo otra vez a las {0}; recuperacion en {1:N1} s" -f (Get-Date -Format HH:mm:ss), ((Get-Date) - $r0).TotalSeconds)
Write-Host "4) Verificacion final de ISMAQ" -ForegroundColor Yellow
try { Invoke-RestMethod -Uri $Url -Method Post -Body $body -ContentType "application/json" -TimeoutSec 5 | Out-Null; Write-Host "   ISMAQ responde correctamente" -ForegroundColor Green }
catch { Write-Host ("   FALLO: {0}" -f $_.Exception.Message) -ForegroundColor Red }
Write-Host "`n===== RESULTADO P8 =====" -ForegroundColor Green
Write-Host ("Vault caido {0} s | peticiones OK: {1} | fallidas: {2} | disponibilidad: {3:P2}" -f $Segundos, $ok, $fail, $(if ($ok + $fail) { $ok / ($ok + $fail) } else { 0 }))
