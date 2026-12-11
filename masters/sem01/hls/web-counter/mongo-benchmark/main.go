package main

import (
	"context"
	"flag"
	"fmt"
	"log"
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

	start := time.Now()

	for i := 0; i < *clients; i++ {
		wg.Add(1)

		go func() {
			defer wg.Done()

			for j := 0; j < *requests; j++ {
				err := collection.FindOneAndUpdate(
					ctx,
					filter,
					update,
					updateOptions,
				).Err()

				if err != nil {
					failed.Add(1)
				}
			}
		}()
	}

	wg.Wait()
	elapsed := time.Since(start)

	var result Counter
	err = resetCollection.FindOne(ctx, filter).Decode(&result)
	if err != nil {
		log.Fatal(err)
	}

	expected := int64(*clients) * int64(*requests)

	fmt.Printf("WriteConcern: %s\n", *concern)
	fmt.Printf("Expected:     %d\n", expected)
	fmt.Printf("Actual:       %d\n", result.Value)
	fmt.Printf("Difference:   %d\n", expected-result.Value)
	fmt.Printf("Errors:       %d\n", failed.Load())
	fmt.Printf("Elapsed:      %.4f s\n", elapsed.Seconds())
	fmt.Printf("Throughput:   %.2f ops/s\n",
		float64(expected)/elapsed.Seconds())
}
