# Runs mongo-benchmark against the hls-rs replica set and fails the current
# Primary while the benchmark is running.
#
#   kill - SIGKILL: mongod dies instantly, no step-down (a crash)
#   stop - SIGTERM: graceful shutdown, the Primary steps down first
#   none - baseline run without a failure
#
# Output goes to mongo-benchmark/results/<timestamp>-<label>/:
#   benchmark.txt  - benchmark output
#   events.csv     - when the failure and the recovery happened
#   rollback.txt   - rollback lines from the failed node's log, if any
#
# Example:
#   .\mongo-benchmark\run-failover.ps1 -WriteConcern 1 -Failure kill

param(
    [ValidateSet('1', 'majority')]
    [string]$WriteConcern = 'majority',

    [ValidateSet('kill', 'stop', 'none')]
    [string]$Failure = 'kill',

    [ValidateRange(0, 600)]
    [double]$FailAfterSeconds = 5,

    [ValidateRange(1, 1000)]
    [int]$Clients = 10,

    [ValidateRange(1, 1000000)]
    [int]$Requests = 10000,

    [string]$Label
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$compose = @('compose', '-p', 'hls-lab04', '-f', (Join-Path $projectRoot 'compose.mongo.yml'))
$ports = [ordered]@{ mongo1 = 27117; mongo2 = 27118; mongo3 = 27119 }

function Invoke-Mongosh {
    # Runs a short mongosh expression on one node directly.
    # Returns $null when the node is down.
    param([string]$Service, [string]$Expression)

    # Windows PowerShell turns native stderr into errors when the
    # preference is Stop, so relax it for this call only.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & docker @compose exec -T $Service `
            mongosh --quiet --port $ports[$Service] --eval $Expression 2>$null
        if ($LASTEXITCODE -ne 0) { return $null }
        return ($output | Out-String).Trim()
    }
    finally {
        $ErrorActionPreference = $previous
    }
}

function Get-PrimaryService {
    # host.docker.internal:27118 -> mongo2
    foreach ($service in $ports.Keys) {
        $address = Invoke-Mongosh $service 'db.hello().primary'
        if (-not $address) { continue }

        $port = [int]($address.Split(':')[-1])
        foreach ($candidate in $ports.Keys) {
            if ($ports[$candidate] -eq $port) { return $candidate }
        }
    }
    return $null
}

function Wait-ReplicaSet {
    # Waits until every member is PRIMARY or SECONDARY.
    param([int]$TimeoutSeconds = 120)

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        foreach ($service in $ports.Keys) {
            $states = Invoke-Mongosh $service 'rs.status().members.map(m => m.stateStr).join()'
            if (-not $states) { continue }

            $list = $states.Split(',')
            $healthy = @($list | Where-Object { $_ -eq 'PRIMARY' -or $_ -eq 'SECONDARY' })
            if ($healthy.Count -eq $ports.Count -and $list -contains 'PRIMARY') { return }
            break
        }
        Start-Sleep -Seconds 1
    }
    throw "Replica set did not become healthy within $TimeoutSeconds s"
}

if (-not $Label) { $Label = "$Failure-w$WriteConcern" }

$results = Join-Path $PSScriptRoot ('results/' + (Get-Date -Format 'yyyyMMdd-HHmmss') + "-$Label")
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mongo-failover-' + [guid]::NewGuid().ToString('N'))
$benchmarkExe = Join-Path $tmp 'mongo-benchmark.exe'
$benchmarkOut = Join-Path $results 'benchmark.txt'
$benchmarkErr = Join-Path $results 'benchmark.err.txt'
$events = [System.Collections.Generic.List[object]]::new()

function Add-Event {
    param([string]$Name, [string]$Detail = '')
    $events.Add([pscustomobject][ordered]@{
        event    = $Name
        time_utc = [DateTime]::UtcNow.ToString('o')
        detail   = $Detail
    })
    Write-Host "[$((Get-Date).ToString('HH:mm:ss.fff'))] $Name $Detail"
}

New-Item -ItemType Directory -Force -Path $results, $tmp | Out-Null
Push-Location $projectRoot

try {
    Write-Host 'Starting the replica set...'
    & docker @compose up -d --wait
    if ($LASTEXITCODE -ne 0) { throw 'Failed to start the MongoDB containers' }
    Wait-ReplicaSet

    $primary = Get-PrimaryService
    if (-not $primary) { throw 'No primary found' }

    go build -o $benchmarkExe ./mongo-benchmark
    if ($LASTEXITCODE -ne 0) { throw 'Benchmark build failed' }

    $arguments = @(
        "-write-concern=$WriteConcern",
        "-clients=$Clients",
        "-requests=$Requests"
    )

    Add-Event 'benchmark-start' "primary=$primary"
    $benchmark = Start-Process -FilePath $benchmarkExe -ArgumentList $arguments `
        -PassThru -NoNewWindow `
        -RedirectStandardOutput $benchmarkOut `
        -RedirectStandardError $benchmarkErr

    $null = $benchmark.Handle

    $failureTime = $null
    if ($Failure -ne 'none') {
        Start-Sleep -Milliseconds ([int]($FailAfterSeconds * 1000))
        if ($benchmark.HasExited) {
            throw 'The benchmark finished before the failure. Increase -Requests or reduce -FailAfterSeconds.'
        }

        $failureTime = Get-Date
        Add-Event "primary-$Failure" $primary
        if ($Failure -eq 'kill') {
            & docker @compose kill -s SIGKILL $primary
        }
        else {
            & docker @compose stop $primary
        }
        Add-Event "primary-$Failure-done" $primary
    }

    $benchmark.WaitForExit()
    Add-Event 'benchmark-end' "exit=$($benchmark.ExitCode)"

    Get-Content $benchmarkOut
    if ($benchmark.ExitCode -ne 0) {
        Get-Content $benchmarkErr
        throw 'Benchmark failed'
    }

    if ($Failure -ne 'none') {
        # Bring the failed node back. If it had writes that never reached
        # a majority, it rolls them back while rejoining as a Secondary.
        & docker @compose start $primary
        Add-Event 'node-start' $primary
        Wait-ReplicaSet
        Add-Event 'replica-set-healthy' "primary=$(Get-PrimaryService)"

        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $since = $failureTime.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        $rollbackLines = & docker @compose logs --no-color --since $since $primary 2>$null |
            Select-String -Pattern 'rollback' |
            ForEach-Object { $_.Line }
        $ErrorActionPreference = $previous

        $rollbackLines | Set-Content -Path (Join-Path $results 'rollback.txt') -Encoding UTF8
        Write-Host "Rollback log lines on ${primary}: $(@($rollbackLines).Count)"
    }

    $events | Export-Csv -Path (Join-Path $results 'events.csv') -NoTypeInformation -Encoding UTF8
    Write-Host "Results: $results"
}
finally {
    Pop-Location
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
