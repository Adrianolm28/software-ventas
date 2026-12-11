$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $root "src\main\resources\application.yaml"
$config = Get-Content -LiteralPath $configPath -Raw

$url = [regex]::Match($config, 'url:\s*jdbc:mysql://(?<host>[^:/\s]+):(?<port>\d+)/(?<db>[^?\s]+)')
$user = [regex]::Match($config, '(?m)^\s*username:\s*(?<value>[^\r\n#]+)')
$pass = [regex]::Match($config, '(?m)^\s*password:\s*(?<value>[^\r\n#]+)')

if (!$url.Success -or !$user.Success -or !$pass.Success) {
    throw "No se pudo leer la conexión de la base de datos."
}

$hostName = $url.Groups["host"].Value
$port = $url.Groups["port"].Value
$database = $url.Groups["db"].Value
$username = $user.Groups["value"].Value.Trim()
$password = $pass.Groups["value"].Value.Trim().Trim('"').Trim("'")

if ($password -match '^\$\{(?<name>[^}:]+)(?::(?<default>[^}]*))?\}$') {
    $variable = $password
    $password = [Environment]::GetEnvironmentVariable($Matches["name"])
    if ([string]::IsNullOrEmpty($password)) {
        $password = $Matches["default"]
    }
}

if ([string]::IsNullOrEmpty($password)) {
    throw "No se encontró la contraseña de la conexión."
}

$backupDir = Join-Path $root "backups\db"
$logDir = Join-Path $root "logs"

New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
New-Item -ItemType Directory -Path $logDir -Force | Out-Null

$log = Join-Path $logDir "backup.log"
$fileName = "bd_ventas_{0}.sql" -f (Get-Date -Format "yyyyMMdd_HHmmss")
$partialName = "$fileName.partial"
$partialPath = Join-Path $backupDir $partialName
$finalPath = Join-Path $backupDir $fileName

function Registrar-Backup {
    param([string]$Mensaje)
    Add-Content -LiteralPath $log -Value "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Mensaje"
}

$env:MYSQL_PWD = $password

try {
    $dump = Get-Command mysqldump.exe -ErrorAction SilentlyContinue
    $dumpPath = if ($dump) { $dump.Source } else { $null }

    if (!$dumpPath) {
        foreach ($carpeta in @(
            "C:\xampp\mysql\bin",
            "C:\laragon\bin\mysql",
            "$env:ProgramFiles\MySQL"
        )) {
            if (Test-Path $carpeta) {
                $encontrado = Get-ChildItem $carpeta -Filter mysqldump.exe -File -Recurse -ErrorAction SilentlyContinue |
                    Select-Object -First 1

                if ($encontrado) {
                    $dumpPath = $encontrado.FullName
                    break
                }
            }
        }
    }

    if ($dumpPath) {
        & $dumpPath "--host=$hostName" "--port=$port" "--user=$username" `
            --single-transaction --routines --triggers --events `
            "--result-file=$partialPath" $database

        if ($LASTEXITCODE -ne 0) {
            throw "mysqldump terminó con error."
        }
    }
    else {
        if (!(Get-Command docker.exe -ErrorAction SilentlyContinue)) {
            throw "No hay mysqldump ni Docker disponible para generar el respaldo."
        }

        $mount = "${backupDir}:/backups"

        $argumentos = @(
            "run", "--rm",
            "--add-host", "host.docker.internal:host-gateway",
            "--env", "MYSQL_PWD",
            "--volume", $mount,
            "mysql:8.0", "mysqldump",
            "--host=host.docker.internal",
            "--port=$port",
            "--user=$username",
            "--single-transaction",
            "--routines",
            "--triggers",
            "--events",
            "--result-file=/backups/$partialName",
            $database
        )

        & docker @argumentos

        if ($LASTEXITCODE -ne 0) {
            throw "Docker no pudo ejecutar el respaldo."
        }
    }

    if (!(Test-Path $partialPath) -or (Get-Item $partialPath).Length -lt 100) {
        throw "El archivo de respaldo está vacío o incompleto."
    }

    Move-Item -LiteralPath $partialPath -Destination $finalPath -Force

    Get-ChildItem $backupDir -Filter "bd_ventas_*.sql" |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-14) } |
        Remove-Item -Force

    Registrar-Backup "RESPALDO CORRECTO: $fileName"
    Write-Host "Respaldo creado: $finalPath" -ForegroundColor Green
}
catch {
    Registrar-Backup "ERROR: $($_.Exception.Message)"
    throw
}
finally {
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
}