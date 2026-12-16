# Web Counter

A small Go HTTP server and load-testing client for comparing in-memory, disk-backed, PostgreSQL, Hazelcast CP, MongoDB replica set, and Cassandra counters under concurrent requests. The project also includes direct PostgreSQL, Hazelcast, and MongoDB benchmarks for investigating concurrent update strategies, contention, counter sharding, write concerns, and failover, as well as Cassandra data modeling, replication, and consistency experiments.

## Requirements

- [Go](https://go.dev/dl/) installed and available on `PATH` (use a version supported by `go.mod`)
- [Docker](https://docs.docker.com/get-docker/) with Docker Compose, for PostgreSQL, Hazelcast, MongoDB, and Cassandra
- Windows: PowerShell 5.1 or later, for the benchmark and development scripts
- macOS / Linux: Bash, for the HTTP benchmarks of memory and disk storage
- PostgreSQL access configured through `DATABASE_URL` for direct SQL benchmarks
- Hazelcast 5.4.0, MongoDB 7.0, and Apache Cassandra 5.0 (provided by Docker Compose; Cassandra tested with 5.0.9)
- Python 3.10+ for the Cassandra catalog and query generator

The Go module uses `github.com/jackc/pgx/v5` for PostgreSQL access through `database/sql`, `github.com/hazelcast/hazelcast-go-client` for Hazelcast, `go.mongodb.org/mongo-driver/v2` for MongoDB, and `github.com/gocql/gocql` for Cassandra. Dependencies are managed by `go.mod` and `go.sum`.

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
│   ├── mongo.go
│   ├── cassandra.go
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
├── mongo-benchmark/
│   ├── main.go
│   ├── run-failover.ps1
│   └── results/                  # Generated failover runs
├── mongo/
│   └── init.js
├── cassandra/
│   ├── generate.py
│   ├── schema.cql
│   ├── seed.cql                    # Generated catalog and orders
│   ├── queries.cql                 # Generated CQL queries
│   ├── replication.cql
│   └── counter.cql
├── sql/
│   └── init.sql
├── scripts/
│   └── dev-server.ps1
├── compose.yaml
├── compose.hazelcast.yml
├── compose.mongo.yml
├── compose.cassandra.yml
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

Six storage modes are available:

- **Memory:** stores the counter in process memory with synchronization for concurrent access.
- **Disk:** stores the value in a file, serializes updates with a mutex, and calls `Sync()` after writing.
- **PostgreSQL:** stores the value in a database and increments it using an atomic `UPDATE counter = counter + 1` statement.
- **Hazelcast:** stores the value in the CP Subsystem using `IAtomicLong.IncrementAndGet()` for atomic, replicated updates.
- **MongoDB:** stores the value in a three-member replica set and increments it with `findOneAndUpdate()` and `$inc`, acknowledged with `writeConcern: majority`.
- **Cassandra:** stores the value in a native CQL `counter` column with replication factor 3. Increments use `ONE` or `QUORUM` write consistency; reads use `ALL`.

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

### Hazelcast setup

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

### MongoDB setup

The replica set `hls-rs` runs **three members** (`mongo1`, `mongo2`, `mongo3`) of MongoDB 7.0 in Docker, published on ports 27117, 27118, and 27119. The Compose file is `compose.mongo.yml`; each member has its own data volume.

Start the containers from `web-counter/`:

```powershell
docker compose -p hls-lab04 -f compose.mongo.yml up -d --wait
```

Initiate the replica set once, after the first start (the configuration is stored in the data volumes):

```powershell
docker compose -p hls-lab04 -f compose.mongo.yml cp mongo/init.js mongo1:/tmp/init.js
docker compose -p hls-lab04 -f compose.mongo.yml exec mongo1 mongosh --port 27117 /tmp/init.js
```

Check that there is one `PRIMARY` and two `SECONDARY` members:

```powershell
docker compose -p hls-lab04 -f compose.mongo.yml exec mongo1 mongosh --port 27117 --eval "rs.status().members.map(m => m.name + ' ' + m.stateStr)"
```

Members are addressed as `host.docker.internal:<port>`, so the containers and the Go clients on the host use the same addresses. The client connection string lists all three members, otherwise the driver may not find the primary:

```text
mongodb://host.docker.internal:27117,host.docker.internal:27118,host.docker.internal:27119/?replicaSet=hls-rs
```

This is the default for both the server and `mongo-benchmark`; override it with `MONGO_URI` for the server or `-uri` for the benchmark. If `host.docker.internal` does not resolve to an address where the published ports are reachable (seen on Windows), map it to `127.0.0.1` in the hosts file.

Run the MongoDB-backed HTTP server:

```powershell
go run ./server -storage=mongo -addr=127.0.0.1:8080
```

To stop the replica set without removing volumes:

```powershell
docker compose -p hls-lab04 -f compose.mongo.yml down
```

### Cassandra setup

The Cassandra cluster `hls-lab05` runs **three nodes** in Docker using `compose.cassandra.yml`. All nodes belong to `dc1` and `rack1` and have separate data volumes. `cassandra1` is the seed node; there is no fixed primary.

| Node         | Host endpoint     | Container endpoint |
| ------------ | ----------------- | ------------------ |
| `cassandra1` | `127.0.0.1:19042` | `cassandra1:9042`  |
| `cassandra2` | `127.0.0.1:19043` | `cassandra2:9042`  |
| `cassandra3` | `127.0.0.1:19044` | `cassandra3:9042`  |

Start the cluster from `web-counter/`:

```powershell
docker compose -p hls-lab05 -f compose.cassandra.yml up -d --wait
docker compose -p hls-lab05 -f compose.cassandra.yml ps
docker compose -p hls-lab05 -f compose.cassandra.yml exec cassandra1 nodetool status
```

Wait until all three nodes are `UN` (Up/Normal). Apply the counter schema before starting the HTTP server:

```powershell
Get-Content -Raw ./cassandra/counter.cql |
    docker compose -p hls-lab05 -f compose.cassandra.yml exec -T cassandra1 cqlsh
```

The adapter uses the `hls_counter.likes` table with RF = 3 and increments the `value` column for the key `web-counter`. It uses `TRUNCATE` to reset the test table. Automatic retries through the driver's retry policy are disabled because counter increments are not idempotent. Initial host discovery and topology events are disabled to avoid connections to internal Docker addresses from the host.

Run the Cassandra-backed HTTP server with write consistency `ONE`:

```powershell
$env:CASSANDRA_CONSISTENCY = "ONE"
go run ./server -storage=cassandra -addr="127.0.0.1:8080"
```

For `QUORUM`, stop the server and restart it with `CASSANDRA_CONSISTENCY` set to `QUORUM` in the server terminal. The read consistency remains `ALL` in both modes. With RF = 3, `ONE` requires one replica acknowledgement and `QUORUM` requires two.

To stop the cluster without removing volumes:

```powershell
docker compose -p hls-lab05 -f compose.cassandra.yml down
```

## Client

In another terminal, run:

```bash
go run ./client -clients=10 -requests=10000 -url=http://127.0.0.1:8080
```

The client resets the counter before the run, sends the specified number of requests per client, measures elapsed time, calculates RPS, and checks the final counter value. The `-requests` value is **per client**, not the total.

## HTTP benchmarks

The PowerShell benchmark builds the server and client, starts the server for each selected storage mode, and runs the configured client counts. PostgreSQL mode uses `.env` and Docker Compose; Hazelcast and MongoDB use their dedicated Compose clusters. Select the backends explicitly so the run includes only the intended laboratory scenarios. The Cassandra `ONE` and `QUORUM` scenarios below use manual server and client runs.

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

For the Lab 04 MongoDB comparison (`writeConcern: majority`):

```powershell
.\run-http-benchmarks.ps1 -StorageModes mongo -ClientCounts 10 -RequestsPerClient 10000 -Port 18080
```

For the Lab 05 Cassandra comparison, start the server with `ONE` as described in the Cassandra setup section. In another terminal, run:

```powershell
go run ./client -clients=10 -requests=10000 -url="http://127.0.0.1:8080"
```

Stop the server, set `$env:CASSANDRA_CONSISTENCY = "QUORUM"` in the server terminal, restart the server and repeat the client command. The client resets the counter before each run. Only write consistency changes between the two Cassandra scenarios.

### Recorded results

Each scenario uses 10 clients × 10,000 HTTP requests (100,000 requests in total).

| Storage            |  Time, s | Throughput, req/s | Final count | Errors | Lab |
| ------------------ | -------: | ----------------: | ----------: | -----: | --: |
| Memory             |   1.3157 |         76,007.32 |     100,000 |      0 |  03 |
| Disk               | 443.5133 |            225.47 |     100,000 |      0 |  03 |
| PostgreSQL         | 242.7494 |            411.95 |     100,000 |      0 |  03 |
| Hazelcast          |  12.6195 |          7,924.22 |     100,000 |      0 |  03 |
| MongoDB            | 172.2484 |            580.56 |     100,000 |      0 |  04 |
| Cassandra `ONE`    |  21.1162 |          4,735.69 |     100,000 |      0 |  05 |
| Cassandra `QUORUM` |  21.5435 |          4,641.76 |     100,000 |      0 |  05 |

Both Cassandra runs retained all increments without HTTP errors. The recorded `QUORUM` throughput was approximately 2% lower than `ONE`. The table combines individual measurements from Labs 03–05, not a single benchmark session; the results characterize the specific WebCounter implementations and local test environment.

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

**Note:** The Bash script currently benchmarks **memory and disk only**; use the PowerShell script for PostgreSQL, Hazelcast, and MongoDB, and the manual procedure above for Cassandra.

Scripted HTTP benchmark runs produce per-scenario logs and a summary CSV in a timestamped directory under `results/benchmarks/`. Do not leave another server running on the selected HTTP port. Disk and PostgreSQL benchmarks can take substantially longer than memory benchmarks because their write paths involve persistent storage. Hazelcast CP operations require coordination across the cluster.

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

## Hazelcast concurrency benchmarks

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

## MongoDB benchmarks

The standalone `mongo-benchmark/` program increments one document directly in the replica set, without HTTP. All clients start together and run `findOneAndUpdate()` with `$inc` sequentially:

```powershell
go run ./mongo-benchmark -write-concern=1 -clients=10 -requests=10000
go run ./mongo-benchmark -write-concern=majority -clients=10 -requests=10000
```

Besides time and throughput, it reports:

| Metric          | Meaning                                                                             |
| --------------- | ----------------------------------------------------------------------------------- |
| `Primary`       | Primary before and after the run; differs when a failover happened                  |
| `Acknowledged`  | Increments confirmed to the client                                                  |
| `Lost acked`    | Acknowledged increments missing from the final value                                |
| `p50/p95/p99`   | Latency of acknowledged increments                                                  |
| `Longest stall` | Longest interval without a single acknowledged increment, i.e. write unavailability |

`mongo-benchmark/run-failover.ps1` runs the benchmark and fails the current primary while it is running. It finds the primary, waits `-FailAfterSeconds` (5 by default), applies the failure, brings the node back after the run, and stores the output in `mongo-benchmark/results/<timestamp>-<label>/`:

| `-Failure` | Command                          | Models                                                           |
| ---------- | -------------------------------- | ---------------------------------------------------------------- |
| `kill`     | `docker compose kill -s SIGKILL` | A crash: no step-down, secondaries wait for the election timeout |
| `stop`     | `docker compose stop`            | Graceful shutdown: the primary hands over before stopping        |
| `none`     | -                                | Baseline run without a failure                                   |

```powershell
.\mongo-benchmark\run-failover.ps1 -WriteConcern 1 -Failure none
.\mongo-benchmark\run-failover.ps1 -WriteConcern majority -Failure kill
```

Each run directory contains `benchmark.txt` (benchmark output), `events.csv` (failure and recovery timestamps), and `rollback.txt` (log lines of the failed node that mention rollback).

The recorded results for 10 clients × 10,000 increments, all in one session, were:

| Write concern | Failure | Time, s | Throughput, ops/s | Longest stall, s | Errors | Lost acked |
| ------------- | ------- | ------: | ----------------: | ---------------: | -----: | ---------: |
| `1`           | -       |   20.81 |          4,806.32 |            0.050 |      0 |          0 |
| `1`           | `kill`  |   30.07 |          3,325.72 |           10.139 |      0 |          0 |
| `1`           | `stop`  |   22.39 |          4,466.87 |            0.054 |      0 |          0 |
| `majority`    | -       |  191.99 |            520.86 |            0.685 |      0 |          0 |
| `majority`    | `kill`  |  175.06 |            571.23 |           11.004 |      0 |          0 |

A crash makes writes unavailable for about 10 s, the default `electionTimeoutMillis`; a graceful stop is almost invisible to clients. No errors appear because the driver retries a write once after a failover (retryable writes). No acknowledged `w: 1` writes were lost: on a single host the secondaries are only milliseconds behind, so nothing had to be rolled back.

## Cassandra data modeling and replication experiments

The `cassandra/` directory contains the CQL schemas and a Python generator for the Lab 05 experiments. The generator produces 60 catalog items across six categories and 90 orders from ten customers by default. With the same seed and parameters, item and order UUIDs and data are reproducible.

With the cluster running, generate the catalog and query files and execute them:

```powershell
python ./cassandra/generate.py --seed 2026 --items 60 --orders 90
foreach ($file in @('schema.cql', 'seed.cql', 'queries.cql')) {
    Get-Content -Raw "./cassandra/$file" |
        docker compose -p hls-lab05 -f compose.cassandra.yml exec -T cassandra1 cqlsh
    if ($LASTEXITCODE -ne 0) { throw "Failed: $file" }
}
```

The catalog uses partition and clustering keys and Storage-Attached Indexes (SAI) to support queries without `ALLOW FILTERING`. To initialize the separate replication experiment:

```powershell
Get-Content -Raw ./cassandra/replication.cql |
    docker compose -p hls-lab05 -f compose.cassandra.yml exec -T cassandra1 cqlsh

foreach ($rf in 1..3) {
    docker compose -p hls-lab05 -f compose.cassandra.yml exec -T cassandra1 `
        nodetool status "hls_rf$rf"
    docker compose -p hls-lab05 -f compose.cassandra.yml exec -T cassandra1 `
        nodetool getendpoints "hls_rf$rf" records sample-1
}
```

The experiments compare availability with RF = 1, 2, and 3 after stopping a replica, and demonstrate timestamp-based Last-Write-Wins conflict resolution after isolating and reconnecting the three nodes. The Lab 05 report and `../lab05/README.md` contain the detailed procedures and results.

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
