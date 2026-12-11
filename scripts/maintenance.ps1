$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$backupDir = Join-Path $root "backups"
$logDir = Join-Path $root "logs"
$log = Join-Path $logDir "mantenimiento.log"

New-Item -ItemType Directory -Force -Path $backupDir,$logDir | Out-Null

function Log-Maintenance($level, $message) {
    Add-Content -LiteralPath $log `
        -Value "$(Get-Date -Format o) [$level] $message" -Encoding UTF8
}

# Eliminar respaldos vencidos y sus manifiestos.
$limit = (Get-Date).AddDays(-14)

Get-ChildItem $backupDir -Filter "bd_ventas-*.sql" -File |
    Where-Object { $_.LastWriteTime -lt $limit } |
    ForEach-Object {
        Remove-Item $_.FullName -Force
        Remove-Item "$($_.FullName).json" -Force -ErrorAction SilentlyContinue
        Log-Maintenance "INFO" "Respaldo vencido eliminado."
    }

# Eliminar únicamente logs archivados antiguos, no logs activos.
Get-ChildItem $logDir -Filter "*.log.*" -File -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } |
    Remove-Item -Force

$latest = Get-ChildItem $backupDir -Filter "bd_ventas-*.sql" -File |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if (!$latest) {
    Log-Maintenance "ERROR" "No existe ningún respaldo de base de datos."
    throw "No existe ningún backup disponible."
}

$age = (Get-Date) - $latest.LastWriteTime

if ($age.TotalHours -gt 26) {
    Log-Maintenance "ERROR" "El último backup supera las 26 horas."
    throw "El respaldo está desactualizado."
}

Log-Maintenance "INFO" "Mantenimiento correcto. Último backup: $($latest.Name)"
Write-Host "Mantenimiento ejecutado correctamente."
