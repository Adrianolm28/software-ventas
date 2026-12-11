param(
    [Parameter(Mandatory = $true)]
    [string]$BackupFile
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$BackupFile = (Resolve-Path $BackupFile).Path

if (!(Test-Path $BackupFile)) {
    throw "No existe el respaldo indicado."
}

Write-Host "ATENCION: esta operacion reemplazara datos de la base de datos."
$confirmacion = Read-Host "Escribe RESTAURAR para confirmar"

if ($confirmacion -cne "RESTAURAR") {
    throw "Restauracion cancelada."
}

$config = Get-Content (Join-Path $root "src\main\resources\application.yaml") -Raw

$url = [regex]::Match($config, 'url:\s*jdbc:mysql://(?<host>[^:/\s]+):(?<port>\d+)/(?<db>[^?\s]+)')
$user = [regex]::Match($config, '(?m)^\s*username:\s*(?<value>[^\r\n#]+)')
$pass = [regex]::Match($config, '(?m)^\s*password:\s*(?<value>[^\r\n#]+)')

if (!$url.Success -or !$user.Success -or !$pass.Success) {
    throw "No se pudo leer la conexion."
}

$port = $url.Groups["port"].Value
$database = $url.Groups["db"].Value
$username = $user.Groups["value"].Value.Trim()
$password = $pass.Groups["value"].Value.Trim().Trim('"').Trim("'")

if ($password -match '^\$\{(?<name>[^}:]+)(?::(?<default>[^}]*))?\}$') {
    $password = [Environment]::GetEnvironmentVariable($Matches["name"])
    if ([string]::IsNullOrEmpty($password)) {
        $password = $Matches["default"]
    }
}

$env:MYSQL_PWD = $password

try {
    $mysql = Get-Command mysql.exe -ErrorAction SilentlyContinue
    $mysqlPath = if ($mysql) { $mysql.Source } else { $null }

    if (!$mysqlPath) {
        foreach ($carpeta in @(
            "C:\xampp\mysql\bin",
            "C:\laragon\bin\mysql",
            "$env:ProgramFiles\MySQL"
        )) {
            if (Test-Path $carpeta) {
                $encontrado = Get-ChildItem $carpeta -Filter mysql.exe -File -Recurse -ErrorAction SilentlyContinue |
                    Select-Object -First 1
                if ($encontrado) {
                    $mysqlPath = $encontrado.FullName
                    break
                }
            }
        }
    }

    if ($mysqlPath) {
        $comando = "`"$mysqlPath`" --host=localhost --port=$port --user=$username $database < `"$BackupFile`""
        & $env:ComSpec /d /c $comando
    }
    else {
        $folder = Split-Path $BackupFile -Parent
        $name = Split-Path $BackupFile -Leaf
        $mount = "${folder}:/backup:ro"
        $sqlCommand = "mysql --host=host.docker.internal --port=$port --user=$username $database < /backup/$name"

        & docker run --rm -i --add-host host.docker.internal:host-gateway `
            --env MYSQL_PWD --volume $mount mysql:8.0 sh -c $sqlCommand
    }

    if ($LASTEXITCODE -ne 0) {
        throw "La restauracion termino con errores."
    }

    Write-Host "Restauracion finalizada." -ForegroundColor Green
}
finally {
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
}