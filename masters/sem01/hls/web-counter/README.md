# Web Counter

A small Go HTTP server and load-testing client for comparing in-memory, disk-backed, PostgreSQL, and Hazelcast CP counters under concurrent requests. The project also includes direct PostgreSQL and Hazelcast benchmarks for investigating concurrent update strategies, contention, and counter sharding.

## Requirements

- [Go](https://go.dev/dl/) installed and available on `PATH` (use a version supported by `go.mod`)
- [Docker](https://docs.docker.com/get-docker/) with Docker Compose, for PostgreSQL and Hazelcast
- Windows: PowerShell 5.1 or later, for the benchmark and development scripts
- macOS / Linux: Bash, for the HTTP benchmarks of memory and disk storage
- PostgreSQL access configured through `DATABASE_URL` for direct SQL benchmarks
- Hazelcast 5.4.0 (provided by Docker Compose)

The Go module uses `github.com/jackc/pgx/v5` for PostgreSQL access through `database/sql` and `github.com/hazelcast/hazelcast-go-client` for Hazelcast. Dependencies are managed by `go.mod` and `go.sum`.

Check the Go installation with `go version`.

## Project structure

```text
web-counter/
├── go.mod
├── go.sum
├── server/
│   ├── main.go
│   ├── memory.go
│   ├── disk.go
│   ├── postgres.go
│   ├── hazelcast.go
│   └── *_test.go
├── client/
│   └── main.go
├── pg-benchmark/
│   ├── main.go
│   ├── run-benchmarks.ps1
│   └── results/                  # Generated SQL benchmark results
├── hazelcast-benchmark/
│   └── main.go
├── hazelcast/
│   └── hazelcast.yaml
├── sql/
│   └── init.sql
├── scripts/
│   └── dev-server.ps1
├── compose.yaml
├── compose.hazelcast.yml
├── .env.example
├── run-http-benchmarks.ps1
├── run-http-benchmarks.sh
└── results/
    ├── benchmarks/              # Generated HTTP benchmark results
    └── profiles/                # Optional pprof files
```

## Server

The server exposes the following GET endpoints:

| Endpoint | Action                    |
| -------- | ------------------------- |
| `/inc`   | Increment the counter     |
| `/count` | Read the current value    |
| `/reset` | Reset the counter to zero |

Four storage modes are available:

- **Memory:** stores the counter in process memory with synchronization for concurrent access.
- **Disk:** stores the value in a file, serializes updates with a mutex, and calls `Sync()` after writing.
- **PostgreSQL:** stores the value in a database and increments it using an atomic `UPDATE counter = counter + 1` statement.
- **Hazelcast:** stores the value in the CP Subsystem using `IAtomicLong.IncrementAndGet()` for atomic, replicated updates.

Run the server from the `web-counter/` directory:

```bash
go run ./server -storage=memory -addr=127.0.0.1:8080
```

Or enable disk storage:

```bash
go run ./server -storage=disk -addr=127.0.0.1:8080 -file=counter.dat
```

### PostgreSQL setup

Create a local configuration file from `.env.example`, then set your own PostgreSQL credentials and an available host port. Do not commit `.env`.

```powershell
Copy-Item .env.example .env
```

Start the database:

```powershell
docker compose --env-file .env up -d --wait db
```

The database runs in a Docker container with a persistent volume. Apply the schema from `sql/init.sql` after the first start (and again when the schema changes):

```powershell
$config = Get-Content -Raw .env | ConvertFrom-StringData
Get-Content -Raw .\sql\init.sql | docker compose exec -T db psql -v ON_ERROR_STOP=1 -U $config.POSTGRES_USER -d $config.POSTGRES_DB
```

PostgreSQL does not reapply this file automatically on subsequent starts. The SQL script is designed to create its tables and initial rows if they do not exist.

On Windows, the development helper starts PostgreSQL and runs the HTTP server with `DATABASE_URL` loaded from `.env`:

```powershell
.\scripts\dev-server.ps1
```

Alternatively, provide `DATABASE_URL` in your environment and start the server manually:

```bash
go run ./server -storage=postgres -addr=127.0.0.1:8080
```

### Hazelcast setup (Lab 03)

The Hazelcast cluster runs **three nodes** (`hz1`, `hz2`, `hz3`) in Docker, using Hazelcast 5.4.0 and a three-member CP Subsystem. The configuration lives in `hazelcast/hazelcast.yaml`; the Compose file is `compose.hazelcast.yml`.

Start the cluster from `web-counter/`:

```powershell
docker compose -p hls-lab03 -f compose.hazelcast.yml up -d --wait
docker compose -p hls-lab03 -f compose.hazelcast.yml ps
```

Check that the logs report three members and `CP Subsystem is initialized`:

```powershell
docker compose -p hls-lab03 -f compose.hazelcast.yml logs --tail 150
```

The Go client uses `127.0.0.1:15701` in `Unisocket` mode. Run the Hazelcast-backed HTTP server:

```powershell
go run ./server -storage=hazelcast -addr=127.0.0.1:8080
```

To stop the cluster without removing volumes:

```powershell
docker compose -p hls-lab03 -f compose.hazelcast.yml down
```

## Client

In another terminal, run:

```bash
go run ./client -clients=10 -requests=10000 -url=http://127.0.0.1:8080
```

The client resets the counter before the run, sends the specified number of requests per client, measures elapsed time, calculates RPS, and checks the final counter value. The `-requests` value is **per client**, not the total.

## HTTP benchmarks

The PowerShell benchmark builds the server and client, starts the server for each selected storage mode, and runs the configured client counts. For the **Lab 03 comparison**, use **memory, disk, PostgreSQL, and Hazelcast** with 10 clients × 10,000 requests each. PostgreSQL mode uses `.env` and Docker Compose; Hazelcast uses its dedicated Compose cluster. Select the backends explicitly so the run includes only the intended laboratory scenarios.

**Windows (PowerShell):**

```powershell
.\run-http-benchmarks.ps1
```

To change the workload or select backends:

```powershell
.\run-http-benchmarks.ps1 -ClientCounts 10 -RequestsPerClient 1000 -StorageModes memory,postgres,hazelcast
```

For the full Lab 03 HTTP comparison:

```powershell
.\run-http-benchmarks.ps1 -StorageModes memory,disk,postgres,hazelcast -ClientCounts 10 -RequestsPerClient 10000 -Port 18080
```

The recorded Lab 03 results for 100,000 HTTP requests per backend were:

| Storage    |  Time, s | Throughput, req/s | Final count | Errors |
| ---------- | -------: | ----------------: | ----------: | -----: |
| Memory     |   1.3157 |         76,007.32 |     100,000 |      0 |
| Disk       | 443.5133 |            225.47 |     100,000 |      0 |
| PostgreSQL | 242.7494 |            411.95 |     100,000 |      0 |
| Hazelcast  |  12.6195 |          7,924.22 |     100,000 |      0 |

If script execution is blocked by PowerShell policy, use:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\run-http-benchmarks.ps1
```

**macOS / Linux (Bash):**

```bash
bash ./run-http-benchmarks.sh
```

Optional overrides:

```bash
PORT=8081 REQUESTS_PER_CLIENT=100 bash ./run-http-benchmarks.sh
```

**Note:** The Bash script currently benchmarks **memory and disk only**; use the PowerShell script for PostgreSQL and Hazelcast.

HTTP benchmark runs produce per-scenario logs and a summary CSV in a timestamped directory under `results/benchmarks/`. Do not leave another server running on the selected HTTP port. Disk and PostgreSQL benchmarks can take substantially longer than memory benchmarks because their write paths involve persistent storage. Hazelcast CP operations require coordination across the cluster.

## PostgreSQL concurrency benchmarks

The standalone `pg-benchmark/` program tests updates directly against PostgreSQL, without HTTP. It supports six strategies:

| Strategy       | Principle                                                                                              |
| -------------- | ------------------------------------------------------------------------------------------------------ |
| `lost`         | Read the counter, increment in Go, and write it back without conflict protection; updates may be lost. |
| `serialisable` | Use a `SERIALIZABLE` transaction and retry the entire transaction after a serialization failure.       |
| `inplace`      | Increment atomically with a single SQL `UPDATE`.                                                       |
| `rowlock`      | Lock the row with `SELECT ... FOR UPDATE` before updating it in the same transaction.                  |
| `optimistic`   | Check the row version during `UPDATE` and retry after conflicts.                                       |
| `sharded`      | Distribute increments among multiple rows to reduce contention for a single row.                       |

Start PostgreSQL, ensure the schema from `sql/init.sql` has been applied, and set `DATABASE_URL` in the terminal running the benchmark. On Windows, load it from the local `.env` file:

```powershell
$config = Get-Content -Raw .env | ConvertFrom-StringData
$user = [uri]::EscapeDataString($config.POSTGRES_USER)
$password = [uri]::EscapeDataString($config.POSTGRES_PASSWORD)
$dbName = [uri]::EscapeDataString($config.POSTGRES_DB)
$env:DATABASE_URL = "postgres://$($user):$($password)@127.0.0.1:$($config.POSTGRES_PORT)/$($dbName)?sslmode=disable"
```

The connection details must match the database configured in `.env`. Do not commit passwords or real connection strings.

Run a single strategy from `web-counter/`:

```powershell
go run ./pg-benchmark -strategy=inplace -clients=10 -requests=1000
```

For sharding, use `-shards` to choose the number of rows used by the benchmark (currently 1 to 10):

```powershell
go run ./pg-benchmark -strategy=sharded -clients=10 -requests=1000 -shards=10
```

The benchmark resets the relevant counter before each run, verifies the final count, and reports elapsed time, throughput, retry count, and latency percentiles (`p50`, `p95`, and `p99`). A sharded counter is read as the sum of its shard values. The `-requests` value is **per client** here as well.

Use the existing PowerShell runner to compare strategies and client counts:

```powershell
.\pg-benchmark\run-benchmarks.ps1
```

For a specific workload:

```powershell
.\pg-benchmark\run-benchmarks.ps1 -ClientCounts 10 -TotalOperations 10000
```

Results are written to CSV files under `pg-benchmark/results/`. The sharded strategy records the number of shards in its `shards` column; that column is empty for strategies that do not use sharding. A high retry count can substantially reduce throughput even when all logical increments succeed.

## Hazelcast concurrency benchmarks (Lab 03)

The standalone `hazelcast-benchmark/` program compares four strategies for concurrent increments of one counter:

| Strategy      | Operation                             | Concurrency behavior                                |
| ------------- | ------------------------------------- | --------------------------------------------------- |
| `lost`        | `IMap.Get()` followed by `IMap.Set()` | Unprotected read–modify–write; updates can be lost. |
| `pessimistic` | `IMap.Lock()` / `Unlock()`            | Serializes updates using a key lock.                |
| `optimistic`  | `IMap.ReplaceIfSame()`                | Retries when another client changes the value.      |
| `atomic`      | CP `IAtomicLong.IncrementAndGet()`    | Atomic operation coordinated by the CP Subsystem.   |

With the Hazelcast cluster running, execute the four scenarios from `web-counter/`:

```powershell
go run ./hazelcast-benchmark -strategy=lost -clients=10 -requests=10000
go run ./hazelcast-benchmark -strategy=pessimistic -clients=10 -requests=10000
go run ./hazelcast-benchmark -strategy=optimistic -clients=10 -requests=10000
go run ./hazelcast-benchmark -strategy=atomic -clients=10 -requests=10000
```

The recorded results were:

| Strategy      | Expected |  Actual |  Time, s | Throughput, ops/s | Retries |
| ------------- | -------: | ------: | -------: | ----------------: | ------: |
| `lost`        |  100,000 |  17,259 |  15.5313 |          6,438.60 |       0 |
| `pessimistic` |  100,000 | 100,000 | 212.5777 |            470.42 |       0 |
| `optimistic`  |  100,000 | 100,000 |  79.5615 |          1,256.89 | 413,830 |
| `atomic`      |  100,000 | 100,000 |  10.3175 |          9,692.30 |       0 |

The `lost` throughput counts **attempted** operations, not retained increments. `atomic` reports no application-level retries, but this does not measure internal CP/Raft processing.

A separate scaling experiment kept the total at 100,000 `IAtomicLong` increments while increasing concurrency from 1 to 160 goroutines. Throughput rose from **1,412.21** to **66,998.62 ops/s**, with diminishing gains beyond 80 goroutines. A one-node failure check also confirmed continued HTTP reads and increments with two of three CP members available; this does not prove behavior after loss of quorum.

## Tests

Run the Go tests:

```bash
go test ./server
```

Optionally use the race detector:

```bash
go test -race ./server
```

The race detector requires a supported C compiler on some platforms, including Windows.

## CPU profiling

The server exposes Go's pprof endpoints under `/debug/pprof/`. With the server running, capture a 10-second CPU profile:

```bash
curl -o memory.pprof 'http://127.0.0.1:8080/debug/pprof/profile?seconds=10'
go tool pprof -http=127.0.0.1:9090 memory.pprof
```

Run the client while the profile is being collected. The memory-mode workload may need more requests to keep the server busy throughout sampling. Open **View → Flame Graph** in the pprof UI. On Windows, use `curl.exe` rather than the PowerShell `curl` alias if applicable.

## Laboratory reports

The shared implementation is used by three laboratory works:

- [Lab 01](../lab01/) — concurrent HTTP requests, memory and disk storage, throughput, and CPU profiling.
- [Lab 02](../lab02/) — PostgreSQL concurrency strategies, HTTP storage comparison, latency, and sharded counters.
- [Lab 03](../lab03/) — Hazelcast `IMap` synchronization strategies, CP `IAtomicLong`, HTTP integration, and scaling.
