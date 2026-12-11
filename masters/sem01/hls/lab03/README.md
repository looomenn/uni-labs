# Lab 03: Hazelcast Counter

Goal of this lab is to compare concurrent counter update strategies in Hazelcast and integrate a CP `IAtomicLong` counter into the HTTP WebCounter.

The implementation lives in `../web-counter/`. Run the commands below from the `web-counter/` directory.

## Requirements

- Go (version supported by `web-counter/go.mod`)
- Docker Desktop with Docker Compose
- PowerShell for the Windows HTTP benchmark script
- Hazelcast 5.4.0 (provided by Docker Compose)

## Architecture

A three-node Hazelcast cluster (`hz1`, `hz2`, `hz3`) is started from `compose.hazelcast.yml` using the configuration in `hazelcast/hazelcast.yaml`. The cluster name is `hls-lab03`; the CP subsystem has three CP members.

| Node  | Host endpoint     | Container endpoint |
| ----- | ----------------- | ------------------ |
| `hz1` | `127.0.0.1:15701` | `hz1:5701`         |
| `hz2` | `127.0.0.1:15702` | `hz2:5701`         |
| `hz3` | `127.0.0.1:15703` | `hz3:5701`         |

The Go Hazelcast client connects via `127.0.0.1:15701` with `Unisocket` enabled. This setup is intended for local experiments.

## Start the cluster

```powershell
docker compose -p hls-lab03 -f compose.hazelcast.yml up -d --wait
docker compose -p hls-lab03 -f compose.hazelcast.yml ps
```

Check cluster and CP subsystem initialization logs:

```powershell
docker compose -p hls-lab03 -f compose.hazelcast.yml logs --tail 150
```

The logs should show three cluster members and an initialized CP subsystem before CP `IAtomicLong` benchmarks are run.

Stop the cluster without deleting its volumes:

```powershell
docker compose -p hls-lab03 -f compose.hazelcast.yml down
```

## Part I — Concurrent increment strategies

Run the benchmark with ten goroutines, each performing 10,000 increments:

```powershell
go run ./hazelcast-benchmark -strategy=lost -clients=10 -requests=10000
go run ./hazelcast-benchmark -strategy=pessimistic -clients=10 -requests=10000
go run ./hazelcast-benchmark -strategy=optimistic -clients=10 -requests=10000
go run ./hazelcast-benchmark -strategy=atomic -clients=10 -requests=10000
```

| Strategy      | Implementation                       | Expected |  Actual |  Time, s | Throughput, ops/s | Retries |
| ------------- | ------------------------------------ | -------: | ------: | -------: | ----------------: | ------: |
| `lost`        | `IMap` read–modify–write, no locking |  100,000 |  17,259 |  15.5313 |          6,438.60 |       0 |
| `pessimistic` | `IMap` key lock                      |  100,000 | 100,000 | 212.5777 |            470.42 |       0 |
| `optimistic`  | `IMap.ReplaceIfSame()` with retry    |  100,000 | 100,000 |  79.5615 |          1,256.89 | 413,830 |
| `atomic`      | CP `IAtomicLong.IncrementAndGet()`   |  100,000 | 100,000 |  10.3175 |          9,692.30 |       0 |

The `lost` throughput is the rate of **attempted** increments, not the rate of updates retained in the counter. The absence of application-level retries in the `atomic` row does not describe internal Raft processing.

The unprotected `IMap` implementation lost 82,741 increments (82.741%). All three protected variants retained 100,000 increments. In this setup, CP `IAtomicLong` had the highest throughput among correct implementations.

## Part II — HTTP WebCounter

The HTTP server supports `-storage=hazelcast`, alongside `memory`, `disk`, and `postgres`. The existing routes are unchanged:

| Route        | Purpose                 |
| ------------ | ----------------------- |
| `GET /inc`   | Increment the counter   |
| `GET /count` | Read the counter        |
| `GET /reset` | Set the counter to zero |

Start the server:

```powershell
go run ./server -storage=hazelcast -addr=127.0.0.1:8080
```

In another terminal, run the HTTP client:

```powershell
go run ./client -clients=10 -requests=10000 -url=http://127.0.0.1:8080
```

The client resets the counter before the test, verifies HTTP responses, and checks the final value.

For the automated comparison, use the existing script:

```powershell
.\run-http-benchmarks.ps1 -StorageModes memory,disk,postgres,hazelcast -ClientCounts 10 -RequestsPerClient 10000
```

The script writes logs and a summary CSV under `results/benchmarks/`. PostgreSQL requires its existing `.env` configuration. The performance values below come from the recorded Lab03 experiment (10 × 10,000 HTTP calls for each backend):

| Storage    | Elapsed, s | Throughput, req/s | Final value | Errors |
| ---------- | ---------: | ----------------: | ----------: | -----: |
| Memory     |     1.3157 |         76,007.32 |     100,000 |      0 |
| Disk       |   443.5133 |            225.47 |     100,000 |      0 |
| PostgreSQL |   242.7494 |            411.95 |     100,000 |      0 |
| Hazelcast  |    12.6195 |          7,924.22 |     100,000 |      0 |

These results characterize the specific implementations and local test environment; they are not universal database benchmarks.

## Additional experiment — CP node failure

With the Hazelcast-backed HTTP server running, the recorded test was:

```powershell
Invoke-RestMethod http://127.0.0.1:8080/count
docker compose -p hls-lab03 -f compose.hazelcast.yml stop hz3
Invoke-RestMethod http://127.0.0.1:8080/count
Invoke-RestMethod http://127.0.0.1:8080/inc
docker compose -p hls-lab03 -f compose.hazelcast.yml start hz3
Invoke-RestMethod http://127.0.0.1:8080/count
```

The counter returned `100000` before and during the single-node outage and `100001` after the increment. This verified availability **for the tested one-node failure**, with two of three CP members still running. It does not establish behavior during loss of quorum or full CP-member recovery after restart.

## Additional experiment — Concurrency scaling

The workload was fixed at 100,000 CP `IAtomicLong` increments. The number of goroutines was varied; the requests-per-goroutine count was adjusted accordingly.

```powershell
foreach ($clients in @(1, 2, 5, 10, 20, 40, 80, 160)) {
    $requests = [int](100000 / $clients)
    go run ./hazelcast-benchmark -strategy=atomic "-clients=$clients" "-requests=$requests"
    if ($LASTEXITCODE -ne 0) { throw "Failed: $clients clients" }
}
```

| Goroutines | Elapsed, s | Throughput, ops/s |
| ---------: | ---------: | ----------------: |
|          1 |    70.8109 |          1,412.21 |
|          2 |    39.7960 |          2,512.81 |
|          5 |    18.5436 |          5,392.69 |
|         10 |    10.0267 |          9,973.34 |
|         20 |     5.3091 |         18,835.74 |
|         40 |     2.9573 |         33,814.87 |
|         80 |     1.7386 |         57,519.02 |
|        160 |     1.4926 |         66,998.62 |

All runs returned exactly 100,000 increments. Doubling concurrency from 80 to 160 increased throughput by only 16.5%, indicating diminishing gains in the tested range. Each configuration was measured once; very short runs are sensitive to measurement variability.

## Report

The Lab03 report contains the test methodology, full measurements, comparison charts, a CP failure check, and a scalability analysis. Keep the report and its editable Typst source under the `lab03/` folder according to the repository layout.
