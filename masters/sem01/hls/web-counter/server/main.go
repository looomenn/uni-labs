package main

import (
	"context"
	"database/sql"
	"flag"
	"fmt"
	"log"
	"net/http"
	_ "net/http/pprof"
	"os"
	"time"

	"github.com/gocql/gocql"
	"github.com/hazelcast/hazelcast-go-client"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
	"go.mongodb.org/mongo-driver/v2/mongo/readpref"
)

// fmt: for formatiing strings and printing to the console
// log: for logging errors and messages
// net/http: for creating the HTTP server and handling requests

type Counter interface {
	Inc() error
	Get() (int64, error)
	Reset() error
}

// var counter Counter: declares a variable with type interface
// declared the variable without assigning a specific implementation to it.
// starting value = nil
var counter Counter

func main() {
	// cli arguments format: <cli-flag>, <default-value>, <help-text>

	// flag.String() returns *string(), not the value itself
	addr := flag.String("addr", ":8080", "HTTP Server address")
	storage := flag.String("storage", "memory", "Counter storage type")
	filePath := flag.String("file", "counter.dat", "Counter storage file path")
	
	flag.Parse()

	cassandraCL := os.Getenv("CASSANDRA_CONSISTENCY")
	if cassandraCL == "" {
		cassandraCL = "ONE"
	}

	switch *storage {
	case "memory":
		counter = &MemoryCounter{}

	case "disk":
		diskCounter, err := NewDiskCounter(*filePath)
		if err != nil {
			log.Fatalf("Failed to init disk counter: %v", err)
		}

		counter = diskCounter

	case "postgres":
		databaseURL := os.Getenv("DATABASE_URL")
		if databaseURL == "" {
			log.Fatal("DATABASE_URL environment variable is not set")
		}

		database, err := sql.Open("pgx", databaseURL)
		if err != nil {
			log.Fatalf("Failed to connect to database: %v", err)
		}

		defer database.Close()

		if err := database.PingContext(context.Background()); err != nil {
			log.Fatal(err)
		}

		counter = NewPostgresCounter(database)

	case "hazelcast":
		ctx := context.Background()

		config := hazelcast.Config{}
		config.Cluster.Name = "hls-lab03"
		config.Cluster.Network.SetAddresses("127.0.0.1:15701")
		config.Cluster.Unisocket = true

		hazelcastClient, err := hazelcast.StartNewClientWithConfig(ctx, config)
		if err != nil {
			log.Fatal(err)
		}
		defer hazelcastClient.Shutdown(ctx)

		atomicCounter, err := hazelcastClient.CPSubsystem().GetAtomicLong(
			ctx,
			"web-counter",
		)
		if err != nil {
			log.Fatal(err)
		}

		counter = NewHazelcastCounter(atomicCounter)

	case "mongo":
		mongoURI := os.Getenv("MONGO_URI")
		if mongoURI == "" {
			mongoURI = "mongodb://" +
				"host.docker.internal:27117," +
				"host.docker.internal:27118," +
				"host.docker.internal:27119/" +
				"?replicaSet=hls-rs"
		}

		mongoClient, err := mongo.Connect(
			options.Client().ApplyURI(mongoURI),
		)
		if err != nil {
			log.Fatalf("Failed to create MongoDB client: %v", err)
		}
		defer mongoClient.Disconnect(context.Background())

		ctx, cancel := context.WithTimeout(
			context.Background(),
			30*time.Second,
		)
		defer cancel()

		if err := mongoClient.Ping(ctx, readpref.Primary()); err != nil {
			log.Fatalf("Failed to connect to MongoDB: %v", err)
		}

		mongoCounter, err := NewMongoCounter(ctx, mongoClient)
		if err != nil {
			log.Fatalf("Failed to initialize MongoDB counter: %v", err)
		}

		counter = mongoCounter

	case "cassandra":
		var consistency gocql.Consistency

		switch cassandraCL {
		case "ONE":
			consistency = gocql.One
		case "QUORUM":
			consistency = gocql.Quorum
		default:
			log.Fatalf("Invalid Cassandra consistency: %s", cassandraCL)
		}

		cassandraCounter, err := NewCassandraCounter(
			"127.0.0.1",
			19042,
			consistency,
		)
		if err != nil {
			log.Fatalf("Failed to connect to Cassandra: %v", err)
		}

		defer cassandraCounter.Close()
		counter = cassandraCounter

		log.Printf("Cassandra write consistency: %s", cassandraCL)

	default:
		log.Fatalf("Uknown storage type: %s", *storage)
	}

	// register the handler function for the /count endpoint
	http.HandleFunc("GET /count", countHandler)
	http.HandleFunc("GET /inc", incHandler)
	http.HandleFunc("GET /reset", resetHandler)

	log.Printf("Server started on %s", *addr)

	// nil: use the default ServeMux to handle requests
	log.Fatal(http.ListenAndServe(*addr, nil))
}

// w http.ResponseWriter:
//   - used to form the HTTP response to send back to the client
// r *http.Request:
//   - pointer to the struct that contains all the info about the request
//   made by the client
func countHandler(w http.ResponseWriter, r *http.Request) {
	value, err := counter.Get()

	if err != nil {
		http.Error(w, "Failed to get counter", http.StatusInternalServerError)
		return
	}

	fmt.Fprintln(w, value)
}

func incHandler(w http.ResponseWriter, r *http.Request) {
	if err := counter.Inc(); err != nil {
		http.Error(w, "Failed to increment counter", http.StatusInternalServerError)
		return
	}

	fmt.Fprintln(w, "ok")
}

func resetHandler(w http.ResponseWriter, r *http.Request) {
	if err := counter.Reset(); err != nil {
		http.Error(w, "Failed to reset counte", http.StatusInternalServerError)
		return
	}

	fmt.Fprintln(w, "ok")
}
