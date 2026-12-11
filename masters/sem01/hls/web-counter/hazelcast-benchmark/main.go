package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log"
	"sync"
	"sync/atomic"
	"time"

	"github.com/hazelcast/hazelcast-go-client"
)

const counterKey = "counter"

func main() {
	clients := flag.Int("clients", 10, "Number of concurrent clients")
	requests := flag.Int("requests", 100, "Increments per client")
	strategy := flag.String(
		"strategy",
		"lost",
		"Increment strategy: lost, pessimistic, optimistic, atomic",
	)

	flag.Parse()

	if *clients < 1 || *requests < 1 {
		log.Fatal("clients and requests must be positive")
	}

	ctx := context.Background()

	config := hazelcast.Config{}
	config.Cluster.Name = "hls-lab03"
	config.Cluster.Network.SetAddresses("127.0.0.1:15701")
	config.Cluster.Unisocket = true

	client, err := hazelcast.StartNewClientWithConfig(ctx, config)
	if err != nil {
		log.Fatal(err)
	}
	defer client.Shutdown(ctx)

	var retries atomic.Int64

	var increment func(context.Context) error
	var readCounter func(context.Context) (int64, error)

	if *strategy == "atomic" {
		counter, err := client.CPSubsystem().GetAtomicLong(
			ctx,
			"hls-counter-atomic",
		)
		if err != nil {
			log.Fatal(err)
		}

		if err := counter.Set(ctx, 0); err != nil {
			log.Fatal(err)
		}

		increment = func(ctx context.Context) error {
			_, err := counter.IncrementAndGet(ctx)
			return err
		}

		readCounter = counter.Get
	} else {
		counterMap, err := client.GetMap(ctx, "hls-counter-benchmark")
		if err != nil {
			log.Fatal(err)
		}

		if err := counterMap.Set(ctx, counterKey, int64(0)); err != nil {
			log.Fatal(err)
		}

		readCounter = func(ctx context.Context) (int64, error) {
			value, err := counterMap.Get(ctx, counterKey)
			if err != nil {
				return 0, err
			}

			counter, ok := value.(int64)
			if !ok {
				return 0, fmt.Errorf("unexpected counter type: %T", value)
			}

			return counter, nil
		}

		switch *strategy {
		case "lost":
			increment = func(ctx context.Context) error {
				return incWithoutLock(ctx, counterMap)
			}

		case "pessimistic":
			increment = func(ctx context.Context) error {
				return incWithPessimisticLock(ctx, counterMap)
			}

		case "optimistic":
			increment = func(ctx context.Context) error {
				return incWithOptimisticLock(ctx, counterMap, &retries)
			}

		default:
			log.Fatalf("unknown strategy: %s", *strategy)
		}
	}

	var wg sync.WaitGroup

	start := make(chan struct{})
	errors := make(chan error, *clients)

	for range *clients {
		wg.Add(1)

		go func() {
			defer wg.Done()
			<-start

			for range *requests {
				if err := increment(ctx); err != nil {
					errors <- err
					return
				}
			}
		}()
	}

	startTime := time.Now()
	close(start)

	wg.Wait()
	elapsed := time.Since(startTime)
	close(errors)

	for err := range errors {
		log.Fatal(err)
	}

	actual, err := readCounter(ctx)
	if err != nil {
		log.Fatal(err)
	}

	expected := int64(*clients) * int64(*requests)
	throughput := float64(expected) / elapsed.Seconds()

	fmt.Printf("Strategy:   %s\n", *strategy)
	fmt.Printf("Expected:   %d\n", expected)
	fmt.Printf("Actual:     %d\n", actual)
	fmt.Printf("Lost:       %d\n", expected-actual)
	fmt.Printf("Elapsed:    %.4f s\n", elapsed.Seconds())
	fmt.Printf("Throughput: %.2f ops/s\n", throughput)
	fmt.Printf("Retries:    %d\n", retries.Load())
}

func incWithoutLock(
	ctx context.Context,
	counterMap *hazelcast.Map,
) error {
	value, err := counterMap.Get(ctx, counterKey)
	if err != nil {
		return fmt.Errorf("read counter: %w", err)
	}

	counter, ok := value.(int64)
	if !ok {
		return fmt.Errorf("unexpected counter type: %T", value)
	}

	return counterMap.Set(ctx, counterKey, counter+1)
}

func incWithPessimisticLock(
	ctx context.Context,
	counterMap *hazelcast.Map,
) (err error) {
	lockCtx := hazelcast.NewLockContext(ctx)

	if err := counterMap.Lock(lockCtx, counterKey); err != nil {
		return fmt.Errorf("lock counter: %w", err)
	}

	defer func() {
		if unlockErr := counterMap.Unlock(lockCtx, counterKey); unlockErr != nil {
			err = errors.Join(err, fmt.Errorf("unlock counter: %w", unlockErr))
		}
	}()

	value, err := counterMap.Get(lockCtx, counterKey)
	if err != nil {
		return fmt.Errorf("read counter: %w", err)
	}

	counter, ok := value.(int64)
	if !ok {
		return fmt.Errorf("unexpected counter type: %T", value)
	}

	if err := counterMap.Set(lockCtx, counterKey, counter+1); err != nil {
		return fmt.Errorf("update counter: %w", err)
	}

	return nil
}

func incWithOptimisticLock(
	ctx context.Context,
	counterMap *hazelcast.Map,
	retries *atomic.Int64,
) error {
	for {
		value, err := counterMap.Get(ctx, counterKey)
		if err != nil {
			return fmt.Errorf("read counter: %w", err)
		}

		counter, ok := value.(int64)
		if !ok {
			return fmt.Errorf("unexpected counter type: %T", value)
		}

		replaced, err := counterMap.ReplaceIfSame(
			ctx,
			counterKey,
			counter,
			counter+1,
		)
		if err != nil {
			return fmt.Errorf("replace counter: %w", err)
		}

		if replaced {
			return nil
		}

		retries.Add(1)

		if err := ctx.Err(); err != nil {
			return err
		}
	}
}
