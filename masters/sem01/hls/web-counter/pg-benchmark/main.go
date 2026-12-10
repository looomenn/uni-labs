package main

import (
	"context"
	"database/sql"
	"encoding/csv"
	"errors"
	"flag"
	"fmt"
	"log"
	"math/rand"
	"os"
	"slices"
	"strconv"
	"sync"
	"sync/atomic"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	_ "github.com/jackc/pgx/v5/stdlib"
)


type BenchmarkMetrics struct {
    Retries atomic.Int64
}

type BenchmarkResult struct {
	Strategy string
	Clients int
	RequestsPerClient int
	Shards int
	Expected int
	Actual int
	Elapsed time.Duration
	Retries int
	P50 time.Duration
	P95 time.Duration
	P99 time.Duration
}


type IncrementFunc func(context.Context, *sql.DB, int) error


func withoutClientIndex(
    increment func(context.Context, *sql.DB) error,
) IncrementFunc {
    return func(ctx context.Context, database *sql.DB, _ int) error {
        return increment(ctx, database)
    }
}


func main() {
	strategy := flag.String(
		"strategy",
		"inplace",
		"Benchmark strategy: lost, serialisable, inplace, rowlock, optimistic",
	)

	clients := flag.Int("clients", 2, "Number of concurrent clients")
	requests := flag.Int("requests", 10, "Number of requests per client")

	output := flag.String("output", "", "Output file for benchmark results (optional)")

	shards := flag.Int("shards", 10, "Number of counter shards")

	flag.Parse()

	if *clients <= 0 || *requests <= 0 {
		log.Fatal("clients and requests must be positive integers")
	}

	databaseURL := os.Getenv("DATABASE_URL")
	if databaseURL == "" {
		log.Fatal("DATABASE_URL is not set")
	}

	database, err := sql.Open("pgx", databaseURL)
	if err != nil {
		log.Fatal(err)
	}
	defer database.Close()

	if err := database.PingContext(context.Background()); err != nil {
		log.Fatal(err)
	}

	log.Println("Connected to PostgreSQL")


	var increment IncrementFunc
	metrics := &BenchmarkMetrics{}

	switch *strategy {
	case "lost":
		increment = withoutClientIndex(incWithLostUpdate)

	case "serialisable":
		increment = withoutClientIndex(
			func(ctx context.Context, db *sql.DB) error {
				return incSerialisableWithRetry(ctx, db, metrics)
			},
		)

	case "inplace":
		increment = withoutClientIndex(incInPlace)

	case "rowlock":
		increment = withoutClientIndex(incWithRowLock)

	case "optimistic":
		increment = withoutClientIndex(
			func(ctx context.Context, db *sql.DB) error {
				return incOptimistic(ctx, db, metrics)
			},
		)

	case "sharded":
		if *shards < 1 || *shards > 10 {
			log.Fatal("shards must be between 1 and 10")
		}

		increment = func(ctx context.Context, db *sql.DB, clientIndex int) error {
			return incSharded(ctx, db, clientIndex, *shards)
		}

	default:
		log.Fatalf("unknown strategy: %s", *strategy)
	}

	fmt.Printf("Logic: %s\n", *strategy)
	fmt.Printf("Clients: %d\n", *clients)
	fmt.Printf("Requests per client: %d\n\n", *requests)

	result, err := runBenchmark(
		context.Background(),
		database,
		*strategy,
		increment,
		*clients,
		*requests,
	)
	if err != nil {
		log.Fatal(err)
	}
	result.Retries = int(metrics.Retries.Load())
	if *strategy == "sharded" {
		result.Shards = *shards
	}
	throughput := float64(result.Expected) / result.Elapsed.Seconds()

	if *output != "" {
		if err := writeBenchmarkCSV(*output, result); err != nil {
			log.Fatalf("write benchmark CSV: %v", err)
		}
	}

	fmt.Printf("Expected: %d\n", result.Expected)
	fmt.Printf("Actual: %d\n", result.Actual)
	fmt.Printf("Lost: %d\n", result.Expected-result.Actual)
	fmt.Printf("Elapsed: %.4f s\n", result.Elapsed.Seconds())
	fmt.Printf("Throughput: %.2f ops/s\n", throughput)
	fmt.Printf("Retries: %d\n", metrics.Retries.Load())
	fmt.Printf("p50: %.3f ms\n", result.P50.Seconds()*1000)
	fmt.Printf("p95: %.3f ms\n", result.P95.Seconds()*1000)
	fmt.Printf("p99: %.3f ms\n", result.P99.Seconds()*1000)

}


func runBenchmark(
	ctx context.Context,
	database *sql.DB,
	strategy string,
	increment IncrementFunc,
	clients int,
	requestsPerClient int,
) (BenchmarkResult, error) {

	// reset the counter before benchmarking
	resetQuery := "UPDATE user_counter SET counter = 0, version = 0 WHERE user_id = 1"

	if strategy == "sharded" {
		resetQuery = "UPDATE user_counter_shards SET counter = 0 WHERE user_id = 1"
	}

	_, err := database.ExecContext(ctx, resetQuery)
	if err != nil {
		return BenchmarkResult{}, fmt.Errorf("reset counter: %w", err)
	}

	var waitGroup sync.WaitGroup
	start := make(chan struct{})
	errors := make(chan error, clients)
	latencies := make([][]time.Duration, clients)

	for clientIndex := 0; clientIndex < clients; clientIndex++ {
		waitGroup.Add(1)

		latencies[clientIndex] = make([]time.Duration, requestsPerClient)

		go func(clientIndex int){
			defer waitGroup.Done()
			<-start

			for requestIndex := 0; requestIndex < requestsPerClient; requestIndex++ {
				operationStart := time.Now()

				if err := increment(ctx, database, clientIndex); err != nil {
					errors <- fmt.Errorf(
						"client %dm request %d: %w",
						clientIndex, requestIndex, err,
					)
					return
				}

				latencies[clientIndex][requestIndex] = time.Since(operationStart)
			}
		}(clientIndex)
	}

	startTime := time.Now()
	close(start)
	waitGroup.Wait()
	elapsed := time.Since(startTime)

	allLatencies := make([]time.Duration, 0, clients*requestsPerClient)
	for _, clientLatencies := range latencies {
		allLatencies = append(allLatencies, clientLatencies...)
	}
	slices.Sort(allLatencies)

	close(errors)
	for err := range errors {
		return BenchmarkResult{}, err
	}

	countQuery := "SELECT counter FROM user_counter WHERE user_id = 1"

	if strategy == "sharded" {
		countQuery = `
			SELECT COALESCE(SUM(counter), 0)
			FROM user_counter_shards
			WHERE user_id = 1
		`
	}

	var actualCounter int

	err = database.QueryRowContext(ctx, countQuery).Scan(&actualCounter)
	if err != nil {
		return BenchmarkResult{}, fmt.Errorf("read final counter: %w", err)
	}

	return BenchmarkResult{
		Strategy: strategy,
		Clients: clients,
		RequestsPerClient: requestsPerClient,
		Expected: clients * requestsPerClient,
		Actual: actualCounter,
		Elapsed: elapsed,
		P50: percentile(allLatencies, 50),
		P95: percentile(allLatencies, 95),
		P99: percentile(allLatencies, 99),
	}, nil
}

func incWithLostUpdate(ctx context.Context, database *sql.DB) error {
	var counterValue int

	err := database.QueryRowContext(
		ctx,
		"SELECT counter FROM user_counter WHERE user_id = $1",
		1,
	).Scan(&counterValue)
	if err != nil {
		return fmt.Errorf("read counter: %w", err)
	}

	_, err = database.ExecContext(
		ctx,
		"UPDATE user_counter SET counter = $1 WHERE user_id = $2",
		counterValue + 1,
		1,
	)
	if err != nil {
		return fmt.Errorf("update counter: %w", err)
	}

	return nil
}

func incSerialisableWithRetry(
	ctx context.Context,
	database *sql.DB,
	metrics *BenchmarkMetrics,
) error {
	for {
		err := incSerialisable(ctx, database)
		if err == nil {
			return nil
		}

		var postgresError *pgconn.PgError

		if errors.As(err, &postgresError) && postgresError.Code == "40001" {
			metrics.Retries.Add(1)
			time.Sleep(time.Duration(5+rand.Intn(20)) * time.Millisecond)
			continue
		}

		return err
	}
}

func incSerialisable(ctx context.Context, database *sql.DB) error {
	transaction, err := database.BeginTx(
		ctx,
		&sql.TxOptions{Isolation: sql.LevelSerializable},
	)
	if err != nil {
		return fmt.Errorf("begin transaction: %w", err)
	}
	defer transaction.Rollback()

	var counterValue int

	err = transaction.QueryRowContext(
		ctx,
		"SELECT counter FROM user_counter WHERE user_id = $1",
		1,
	).Scan(&counterValue)
	if err != nil {
		return fmt.Errorf("read counter: %w", err)
	}

	_, err = transaction.ExecContext(ctx,
		"UPDATE user_counter SET counter = $1 WHERE user_id = $2",
		counterValue + 1,
		1,
	)
	if err != nil {
		return fmt.Errorf("update counter: %w", err)
	}

	if err := transaction.Commit(); err != nil {
		return fmt.Errorf("commit transaction: %w", err)
	}

	return nil
}


func incInPlace(ctx context.Context, database *sql.DB) error {

	_, err := database.ExecContext(
		ctx,
		"UPDATE user_counter SET counter = counter + 1 WHERE user_id = $1",
		1,
	)

	if err != nil {
		return fmt.Errorf("update counter: %w", err)
	}

	return nil

}


func incWithRowLock(ctx context.Context, database *sql.DB) error {
	transaction, err := database.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("begin transaction: %w", err)
	}
	defer transaction.Rollback()

	var counterValue int

	err = transaction.QueryRowContext(
		ctx,
		"SELECT counter FROM user_counter WHERE user_id = $1 FOR UPDATE",
		1,
	).Scan(&counterValue)
	if err != nil {
		return fmt.Errorf("read counter: %w", err)
	}

	_, err = transaction.ExecContext(ctx,
		"UPDATE user_counter SET counter = $1 WHERE user_id = $2",
		counterValue+1,
		1,
	)
	if err != nil {
		return fmt.Errorf("update counter: %w", err)
	}

	if err := transaction.Commit(); err != nil {
		return fmt.Errorf("commit transaction: %w", err)
	}

	return nil
}


func incOptimistic(
	ctx context.Context,
	database *sql.DB,
	metrics *BenchmarkMetrics,
) error {
	for {
		var counterValue int
		var version int

		err := database.QueryRowContext(
			ctx,
			"SELECT counter, version FROM user_counter WHERE user_id = $1",
			1,
		).Scan(&counterValue, &version)
		if err != nil {
			return fmt.Errorf("read counter: %w", err)
		}

		result, err := database.ExecContext(
			ctx,
			"UPDATE user_counter SET counter = $1, version = version + 1 WHERE user_id = $2 AND version = $3",
			counterValue+1,
			1,
			version,
		)

		if err != nil {
			return fmt.Errorf("update counter: %w", err)
		}

		affectedRows, err := result.RowsAffected()
		if err != nil {
			return fmt.Errorf("rows affected: %w", err)
		}

		if affectedRows == 0 {
			metrics.Retries.Add(1)
			continue
		}

		return nil
	}
}


func writeBenchmarkCSV(path string, result BenchmarkResult) error {
    file, err := os.OpenFile(path, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0644)
    if err != nil {
        return fmt.Errorf("open file: %w", err)
    }
    defer file.Close()

    info, err := file.Stat()
    if err != nil {
        return fmt.Errorf("stat file: %w", err)
    }

    writer := csv.NewWriter(file)

    headers := []string{
        "strategy",
        "clients",
        "requests_per_client",
		"shards",
        "expected",
        "actual",
        "elapsed_seconds",
        "throughput",
        "retries",
		"p50_ms",
		"p95_ms",
		"p99_ms",
    }

    if info.Size() == 0 {
        if err := writer.Write(headers); err != nil {
            return fmt.Errorf("write headers: %w", err)
        }
    }

    elapsedSeconds := result.Elapsed.Seconds()
    throughput := float64(result.Expected) / elapsedSeconds

	shardsValue := ""

	if result.Strategy == "sharded" {
		shardsValue = strconv.Itoa(result.Shards)
	}

    row := []string{
        result.Strategy,
        strconv.Itoa(result.Clients),
        strconv.Itoa(result.RequestsPerClient),
		shardsValue,
        strconv.Itoa(result.Expected),
        strconv.Itoa(result.Actual),
        strconv.FormatFloat(elapsedSeconds, 'f', 4, 64),
        strconv.FormatFloat(throughput, 'f', 2, 64),
        strconv.Itoa(result.Retries),
		strconv.FormatFloat(result.P50.Seconds()*1000, 'f', 3, 64),
		strconv.FormatFloat(result.P95.Seconds()*1000, 'f', 3, 64),
		strconv.FormatFloat(result.P99.Seconds()*1000, 'f', 3, 64),
		
    }

    if err := writer.Write(row); err != nil {
        return fmt.Errorf("write row: %w", err)
    }

    writer.Flush()
    if err := writer.Error(); err != nil {
        return fmt.Errorf("flush CSV: %w", err)
    }

    return nil
}


func percentile(sorted []time.Duration, p int) time.Duration {
    if len(sorted) == 0 {
        return 0
    }

    index := (p*len(sorted)+99)/100 - 1
    return sorted[index]
}


func incSharded(
	ctx context.Context,
	database *sql.DB,
	clientIndex int,
	shardCount int,
) error {
    shardID := clientIndex % shardCount

    result, err := database.ExecContext(
        ctx,
        `UPDATE user_counter_shards
         SET counter = counter + 1
         WHERE user_id = $1 AND shard_id = $2`,
        1,
        shardID,
    )
    if err != nil {
        return fmt.Errorf("increment shard %d: %w", shardID, err)
    }

    affectedRows, err := result.RowsAffected()
    if err != nil {
        return fmt.Errorf("check affected rows: %w", err)
    }

    if affectedRows != 1 {
        return fmt.Errorf("shard %d: expected 1 updated row, got %d",
            shardID, affectedRows)
    }

    return nil
}
