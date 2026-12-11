# Run all WebCounter benchmars on Windows (or at least attempt to do so)

param(
    [ValidateRange(1, 1000000)]
    [int]$RequestsPerClient = 10000,

    [ValidateRange(1024, 65535)]
    [int]$Port = 8080,

    [ValidateSet('memory', 'disk', 'postgres', 'hazelcast', 'mongo')]
    [string[]]$StorageModes = @(
        'memory',
        'disk',
        'postgres',
        'hazelcast',
        'mongo'
    ),

    [int[]]$ClientCounts = @(1, 2, 5, 10)
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command go -ErrorAction SilentlyContinue)) {
    throw 'Go is required: https://go.dev/dl/'
}

foreach ($clients in $ClientCounts) {
    if ($clients -le 0) { throw 'Client counts must be positive' }
}

$results = Join-Path $PSScriptRoot ('results/benchmarks/' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$csvPath = Join-Path $results 'results.csv'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('webcounter-' + [guid]::NewGuid().ToString('N'))
$serverExe = Join-Path $tmp 'server.exe'
$clientExe = Join-Path $tmp 'client.exe'
$diskFile = Join-Path $tmp 'counter.dat'
$server = $null
$previousDatabaseURL = $env:DATABASE_URL
$previousMongoURI = $env:MONGO_URI

New-Item -ItemType Directory -Force -Path $results, $tmp | Out-Null
Push-Location $PSScriptRoot

try {
    # Avoid accidentally benchmarking a previously running server.
    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
    try {
        $listener.Start()
    }
    catch {
        throw "HTTP port $Port is unavailable. Stop the existing server or pass -Port 18080."
    }
    finally {
        $listener.Stop()
    }

    go build -o $serverExe ./server
    if ($LASTEXITCODE -ne 0) { throw 'Server build failed' }

    go build -o $clientExe ./client
    if ($LASTEXITCODE -ne 0) { throw 'Client build failed' }

    Write-Host "Results: $results"

    foreach ($mode in $StorageModes) {

        # Start only the infrastructure needed for the current storage mode.
        if ($mode -eq 'hazelcast') {
            Write-Host 'Starting Hazelcast cluster...'
            docker compose -p hls-lab03 -f compose.hazelcast.yml up -d --wait
            if ($LASTEXITCODE -ne 0) {
                throw 'Failed to start Hazelcast cluster'
            }
        }

        if ($mode -eq 'mongo') {
            Write-Host 'Starting MongoDB replica set...'
            docker compose -p hls-lab04 -f compose.mongo.yml up -d --wait
            if ($LASTEXITCODE -ne 0) {
                throw 'Failed to start MongoDB replica set'
            }

            $env:MONGO_URI = 'mongodb://host.docker.internal:27117,host.docker.internal:27118,host.docker.internal:27119/?replicaSet=hls-rs'
        }
        else {
            $env:MONGO_URI = $null
        }

        if ($mode -eq 'postgres') {
            $envFile = Join-Path $PSScriptRoot '.env'
            if (-not (Test-Path $envFile)) {
                throw 'Missing .env. Copy .env.example to .env and configure the existing PostgreSQL credentials.'
            }

            $config = Get-Content -Raw $envFile | ConvertFrom-StringData
            foreach ($key in @('POSTGRES_USER', 'POSTGRES_PASSWORD', 'POSTGRES_DB', 'POSTGRES_PORT')) {
                if (-not $config[$key]) { throw "Missing $key in .env" }

                # Compose gives shell environment variables priority over .env.
                $override = [Environment]::GetEnvironmentVariable($key, 'Process')
                if ($null -ne $override -and $override -ne $config[$key]) {
                    throw "Environment variable $key conflicts with .env"
                }
            }

            $dbPort = 0
            if (-not [int]::TryParse($config['POSTGRES_PORT'], [ref]$dbPort) -or
                $dbPort -lt 1 -or $dbPort -gt 65535) {
                throw 'POSTGRES_PORT must be a valid TCP port'
            }

            Write-Host 'Starting PostgreSQL...'
            docker compose --env-file $envFile up -d --wait db
            if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL startup failed' }

            $username = [uri]::EscapeDataString($config['POSTGRES_USER'])
            $password = [uri]::EscapeDataString($config['POSTGRES_PASSWORD'])
            $dbName = [uri]::EscapeDataString($config['POSTGRES_DB'])
            $env:DATABASE_URL = "postgres://$($username):$($password)@127.0.0.1:$dbPort/$($dbName)?sslmode=disable"
        }
        else {
            # The non-PostgreSQL backends do not need database credentials.
            $env:DATABASE_URL = $null
        }

        $server = Start-Process -FilePath $serverExe -PassThru -NoNewWindow `
            -ArgumentList @("-storage=$mode", "-file=`"$diskFile`"", "-addr=127.0.0.1:$Port") `
            -RedirectStandardOutput (Join-Path $results "$mode-server.out.log") `
            -RedirectStandardError (Join-Path $results "$mode-server.err.log")

        try {
            # Wait for HTTP readiness instead of sleeping a fixed number of seconds.
            $ready = $false
            for ($attempt = 0; $attempt -lt 50; $attempt++) {
                if ($server.HasExited) { break }
                try {
                    $response = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/count" `
                        -TimeoutSec 1 -UseBasicParsing
                    if ($response.StatusCode -eq 200) {
                        $ready = $true
                        break
                    }
                }
                catch {
                    Start-Sleep -Milliseconds 200
                }
            }
            if (-not $ready) {
                throw "Server failed to become ready. Check $results/$mode-server.err.log"
            }

            foreach ($clients in $ClientCounts) {
                Write-Host "=== ${mode}: $clients client(s) x $RequestsPerClient requests ==="
                $clientLog = Join-Path $results "$mode-$clients.txt"
                # stream the client output while also capturing it for CSV.
                $clientOutput = @()

                & $clientExe "-clients=$clients" "-requests=$RequestsPerClient" `
                    "-url=http://127.0.0.1:$Port" 2>&1 |
                    Tee-Object -FilePath $clientLog |
                    Tee-Object -Variable clientOutput

                $clientExitCode = $LASTEXITCODE

                if ($clientExitCode -ne 0) {
                    throw "Benchmark failed: $mode / $clients clients (exit code $clientExitCode)"
                }

                $outputText = $clientOutput -join "`n"
                $successful = [regex]::Match($outputText, '(?m)^\s*successful:\s*(\d+)\s*$')
                $failed = [regex]::Match($outputText, '(?m)^\s*failed:\s*(\d+)\s*$')
                $elapsed = [regex]::Match($outputText, '(?m)^\s*(?:elapsed|elased):\s*([0-9]+(?:\.[0-9]+)?)\s*s\s*$')
                $rps = [regex]::Match($outputText, '(?m)^\s*rps:\s*([0-9]+(?:\.[0-9]+)?)\s*req/s\s*$')
                $counter = [regex]::Match($outputText, '(?m)^\s*counter value:\s*(\d+)\s*\(expected\s+(\d+)\)')

                if (-not ($successful.Success -and $failed.Success -and $elapsed.Success -and
                          $rps.Success -and $counter.Success)) {
                    throw "Unrecognized client output format: $mode / $clients clients. See $clientLog"
                }

                $expected = $clients * $RequestsPerClient
                $actual = [int]$counter.Groups[1].Value
                if ([int]$successful.Groups[1].Value -ne $expected -or
                    [int]$failed.Groups[1].Value -ne 0 -or
                    $actual -ne $expected -or
                    [int]$counter.Groups[2].Value -ne $expected) {
                    throw "Incorrect results: $mode / $clients clients. See $clientLog"
                }

                [pscustomobject][ordered]@{
                    backend = $mode
                    clients = $clients
                    requests_per_client = $RequestsPerClient
                    expected = $expected
                    actual = $actual
                    successful = [int]$successful.Groups[1].Value
                    failed = [int]$failed.Groups[1].Value
                    elapsed_seconds = $elapsed.Groups[1].Value
                    rps = $rps.Groups[1].Value
                } | Export-Csv -Path $csvPath -NoTypeInformation -Append -Encoding UTF8
            }
        }
        finally {
            if ($null -ne $server) {
                if (-not $server.HasExited) {
                    Stop-Process -Id $server.Id -Force
                    $server.WaitForExit()
                }
                $server.Dispose()
                $server = $null
            }
        }
    }

    Write-Host "Done. CSV: $csvPath"
}
finally {
    $env:DATABASE_URL = $previousDatabaseURL
    $env:MONGO_URI = $previousMongoURI
    if ($null -ne $server) {
        if (-not $server.HasExited) { Stop-Process -Id $server.Id -Force }
        $server.Dispose()
    }
    Pop-Location
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
