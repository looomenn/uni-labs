
$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $projectRoot ".env"

if (-not (Test-Path $envFile)) {
    throw "Missing .env file. Copy .env.example to .env first."
}

$config = Get-Content -Raw $envFile | ConvertFrom-StringData

foreach ($key in @("POSTGRES_USER", "POSTGRES_PASSWORD", "POSTGRES_DB")) {
    if (-not $config[$key]) {
        throw "Missing configuration: $key"
    }
}

$username = [uri]::EscapeDataString($config["POSTGRES_USER"])
$password = [uri]::EscapeDataString($config["POSTGRES_PASSWORD"])
$databaseName = [uri]::EscapeDataString($config["POSTGRES_DB"])

$databasePort = $config["POSTGRES_PORT"]
if (-not $databasePort) {
    throw "Missing configuration: POSTGRES_PORT"
}

$databaseURL = "postgres://$($username):$($password)@127.0.0.1:$databasePort/$($databaseName)?sslmode=disable"
$previousDatabaseURL = $env:DATABASE_URL

Push-Location $projectRoot

try {
    Write-Host "Starting PostgreSQL..."

    docker compose --env-file $envFile up -d --wait db

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to start PostgreSQL"
    }

    Write-Host "Starting WebCounter..."

    $env:DATABASE_URL = $databaseURL

    go run ./server -storage=postgres

    if ($LASTEXITCODE -ne 0) {
        throw "WebCounter exited with an error"
    }
}
finally {
    $env:DATABASE_URL = $previousDatabaseURL
    Pop-Location
}
