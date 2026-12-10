param(
    [string[]]$Strategies = @(
        "inplace",
        "rowlock",
        "serialisable",
        "optimistic",
        "sharded",
    ),
    [int[]]$ClientCounts = @(1, 2, 5, 10),
    [int]$TotalOperations = 1000
)

$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
$resultsDir = Join-Path $PSScriptRoot "results"

New-Item -ItemType Directory -Force -Path $resultsDir | Out-Null

$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$outputPath = Join-Path $resultsDir "benchmark-$timestamp.csv"

Push-Location $projectRoot

try {
    foreach ($strategy in $strategies) {
        foreach ($clientCount in $clientCounts) {
            $requests = [int]($totalOperations / $clientCount)

            Write-Host "`n===== $strategy | $clientCount clients ====="

            go run ./pg-benchmark `
                "-strategy=$strategy" `
                "-clients=$clientCount" `
                "-requests=$requests" `
                "-output=$outputPath"

            if ($LASTEXITCODE -ne 0) {
                throw "Benchmark failed: $strategy, $clientCount clients"
            }
        }
    }

    Write-Host "`nAll benchmarks completed."
    Write-Host "Results: $outputPath"
}
finally {
    Pop-Location
}
