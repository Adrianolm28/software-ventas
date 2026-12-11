$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $root "src\main\resources\application.yaml"
$backupDir = Join-Path $root "backups"
$logPath = Join-Path $root "logs\backup.log"

function Log-Backup($level, $message) {
    $line = "$(Get-Date -Format o) [$level] $message"
    Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
    Write-Host $line
}

if (!(Test-Path $configPath)) {
    throw "No se encontró application.yaml."
}

$yaml = [IO.File]::ReadAllText($configPath)

$url = [regex]::Match(
    $yaml,
    '(?m)^\s*url:\s*jdbc:mysql://(?<host>[^:/?]+)(?::(?<port>\d+))?/(?<db>[^?''"\s]+)'
)

$user = [regex]::Match($yaml, '(?m)^\s*username:\s*(?<value>.+?)\s*$')
$pass = [regex]::Match($yaml, '(?m)^\s*password:\s*(?<value>.+?)\s*$')

if (!$url.Success -or !$user.Success -or !$pass.Success) {
    throw "No se pudo obtener la configuración MySQL de application.yaml."
}

function Unquote($value) {
    $value = $value.Trim()
    if ($value.Length -ge 2) {
        if (($value.StartsWith('"') -and $value.EndsWith('"')) -or
            ($value.StartsWith("'") -and $value.EndsWith("'"))) {
            $value = $value.Substring(1, $value.Length - 2)
        }
    }
    return $value
}

$hostName = $url.Groups["host"].Value
$port = if ($url.Groups["port"].Success) {
    $url.Groups["port"].Value
} else {
    "3306"
}
$database = $url.Groups["db"].Value
$username = Unquote $user.Groups["value"].Value
$password = Unquote $pass.Groups["value"].Value

if ($password -match '^\$\{.*\}$') {
    throw "La contraseña usa una variable de entorno. Configura las credenciales del backup."
}

# Buscar mysqldump en instalaciones comunes.
$dump = (Get-Command mysqldump.exe -ErrorAction SilentlyContinue).Source

if (!$dump) {
    $roots = @(
        "C:\laragon\bin\mysql",
        "C:\xampp\mysql",
        "C:\wamp64\bin\mysql",
        "C:\Program Files\MySQL",
        "C:\Program Files\MariaDB",
        "C:\Program Files (x86)\MySQL"
    )

    foreach ($directory in $roots) {
        if (Test-Path $directory) {
            $found = Get-ChildItem -Path $directory `
                -Filter "mysqldump.exe" -File -Recurse `
                -ErrorAction SilentlyContinue |
                Select-Object -First 1

            if ($found) {
                $dump = $found.FullName
                break
            }
        }
    }
}

if (!$dump) {
    throw "No se encontró mysqldump.exe. Instala o localiza el cliente MySQL."
}

New-Item -ItemType Directory -Force -Path $backupDir | Out-Null

$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$file = Join-Path $backupDir "bd_ventas-$timestamp.sql"
$tempConfig = Join-Path $env:TEMP "syc-mysql-$([guid]::NewGuid().ToString('N')).cnf"

try {
    $escapedPassword = $password.Replace('\', '\\').Replace('"', '\"')

    $optionContent = @"
[client]
host=$hostName
port=$port
user=$username
password="$escapedPassword"
"@

    [IO.File]::WriteAllText(
        $tempConfig,
        $optionContent,
        [Text.UTF8Encoding]::new($false)
    )

    # Restringir el archivo temporal al usuario actual.
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name

    & icacls.exe $tempConfig /inheritance:r /grant:r "$($identity):(F)" | Out-Null

    if ($LASTEXITCODE -ne 0) {
        throw "No se pudieron restringir los permisos del archivo temporal."
    }

    Log-Backup "INFO" "Inicio del backup de $database."

    & $dump "--defaults-extra-file=$tempConfig" `
        "--single-transaction" `
        "--routines" `
        "--triggers" `
        "--events" `
        "--default-character-set=utf8mb4" `
        "--result-file=$file" `
        "$database"

    if ($LASTEXITCODE -ne 0) {
        throw "mysqldump terminó con código $LASTEXITCODE."
    }

    if (!(Test-Path $file) -or (Get-Item $file).Length -eq 0) {
        throw "El archivo de backup está vacío o no se generó."
    }

    $hash = (Get-FileHash $file -Algorithm SHA256).Hash

    [PSCustomObject]@{
        database = $database
        host = $hostName
        port = $port
        createdAt = (Get-Date).ToString("o")
        file = (Split-Path $file -Leaf)
        sizeBytes = (Get-Item $file).Length
        sha256 = $hash
    } | ConvertTo-Json | Set-Content "$file.json" -Encoding UTF8

    # Retención de 14 días.
    Get-ChildItem $backupDir -Filter "bd_ventas-*.sql" -File |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-14) } |
        ForEach-Object {
            Remove-Item $_.FullName -Force
            Remove-Item "$($_.FullName).json" -Force -ErrorAction SilentlyContinue
        }

    Log-Backup "INFO" "Backup correcto: $(Split-Path $file -Leaf). SHA256: $hash"
}
catch {
    Log-Backup "ERROR" $_.Exception.Message
    if (Test-Path $file) {
        Remove-Item $file -Force
    }
    throw
}
finally {
    Remove-Item $tempConfig -Force -ErrorAction SilentlyContinue
}
