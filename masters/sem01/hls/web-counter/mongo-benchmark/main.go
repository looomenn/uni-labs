package main

import (
	"context"
	"flag"
	"fmt"
	"log"
	"slices"
	"sync"
	"sync/atomic"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
	"go.mongodb.org/mongo-driver/v2/mongo/writeconcern"
)

type Counter struct {
	Value int64 `bson:"value"`
}

func main() {
	uri := flag.String(
		"uri",
		"mongodb://host.docker.internal:27117,host.docker.internal:27118,host.docker.internal:27119/?replicaSet=hls-rs",
		"MongoDB connection string",
	)
	clients := flag.Int("clients", 10, "Number of goroutines")
	requests := flag.Int("requests", 10000, "Increments per goroutine")
	concern := flag.String("write-concern", "majority", "1 or majority")
	flag.Parse()

	if *clients <= 0 || *requests <= 0 {
		log.Fatal("clients and requests must be positive")
	}

	var wc *writeconcern.WriteConcern
	switch *concern {
	case "1":
		wc = writeconcern.W1()
	case "majority":
		wc = writeconcern.Majority()
	default:
		log.Fatal("write-concern must be 1 or majority")
	}

	ctx := context.Background()

	client, err := mongo.Connect(
		options.Client().ApplyURI(*uri),
	)
	if err != nil {
		log.Fatal(err)
	}
	defer client.Disconnect(ctx)

	if err := client.Ping(ctx, nil); err != nil {
		log.Fatal(err)
	}

	primaryBefore := currentPrimary(ctx, client)

	db := client.Database("hls")
	filter := bson.M{"_id": "likes-counter"}

	// Reset with majority acknowledgement.
	resetCollection := db.Collection(
		"likes",
		options.Collection().SetWriteConcern(writeconcern.Majority()),
	)

	_, err = resetCollection.ReplaceOne(
		ctx,
		filter,
		bson.M{"_id": "likes-counter", "value": int64(0)},
		options.Replace().SetUpsert(true),
	)
	if err != nil {
		log.Fatal(err)
	}

	collection := db.Collection(
		"likes",
		options.Collection().SetWriteConcern(wc),
	)

	update := bson.M{"$inc": bson.M{"value": 1}}
	updateOptions := options.FindOneAndUpdate()

	var failed atomic.Int64
	var wg sync.WaitGroup

	latencies := make([][]time.Duration, *clients)
	finishedAt := make([][]time.Duration, *clients)

	startSignal := make(chan struct{})
	var start time.Time

	for i := 0; i < *clients; i++ {
		wg.Add(1)

		go func(clientIndex int) {
			defer wg.Done()
			<-startSignal

			for j := 0; j < *requests; j++ {
				operationStart := time.Now()

				err := collection.FindOneAndUpdate(
					ctx,
					filter,
					update,
					updateOptions,
				).Err()

				if err != nil {
					failed.Add(1)
					continue
				}

				latencies[clientIndex] = append(
					latencies[clientIndex], time.Since(operationStart),
				)
				finishedAt[clientIndex] = append(
					finishedAt[clientIndex], time.Since(start),
				)
			}
		}(i)
	}

	start = time.Now()
	close(startSignal)

	wg.Wait()
	elapsed := time.Since(start)

	var result Counter
	err = resetCollection.FindOne(ctx, filter).Decode(&result)
	if err != nil {
		log.Fatal(err)
	}

	allLatencies := slices.Concat(latencies...)
	slices.Sort(allLatencies)

	allFinished := slices.Concat(finishedAt...)
	slices.Sort(allFinished)

	var longestStall, stallFrom, previous time.Duration
	for _, at := range allFinished {
		if gap := at - previous; gap > longestStall {
			longestStall, stallFrom = gap, previous
		}
		previous = at
	}

	acknowledged := int64(len(allLatencies))
	primaryAfter := currentPrimary(ctx, client)
	
	expected := int64(*clients) * int64(*requests)

	fmt.Printf("WriteConcern: %s\n", *concern)
	fmt.Printf("Primary:      %s -> %s\n", primaryBefore, primaryAfter)
	fmt.Printf("Expected:     %d\n", expected)
	fmt.Printf("Actual:       %d\n", result.Value)
	fmt.Printf("Difference:   %d\n", expected-result.Value)
	fmt.Printf("Errors:       %d\n", failed.Load())
	fmt.Printf("Acknowledged: %d\n", acknowledged)
	fmt.Printf("Lost acked:   %d\n", max(acknowledged-result.Value, 0))
	fmt.Printf("Elapsed:      %.4f s\n", elapsed.Seconds())
	fmt.Printf("Throughput:   %.2f ops/s\n",
		float64(expected)/elapsed.Seconds())
	fmt.Printf(
		"p50/p95/p99:  %.3f / %.3f / %.3f  ms\n",
		ms(percentile(allLatencies, 50)),
		ms(percentile(allLatencies, 95)),
		ms(percentile(allLatencies, 99)),
	)
	fmt.Printf(
		"Longest stall: %.3f s (from %.3f s )\n",
		longestStall.Seconds(), stallFrom.Seconds(),
	)
}


func currentPrimary(ctx context.Context, client *mongo.Client) string {

	ctx, cancel := context.WithTimeout(ctx, 60*time.Second)
	defer cancel()

	var reply struct {
		Primary string `bson:"primary"`
	}

	err := client.Database("admin").RunCommand(
		ctx,
		bson.D{{Key: "hello", Value: 1}},
	).Decode(&reply)
	if err != nil {
		return "unknown"
	}
	
	return reply.Primary
}

func percentile(sorted []time.Duration, p int) time.Duration {
	
	if len(sorted) == 0 {
		return 0
	}

	index := (p*len(sorted)+99)/100 - 1
	
	return sorted[index]
}

func ms(d time.Duration) float64 {
	return d.Seconds() * 1000
}