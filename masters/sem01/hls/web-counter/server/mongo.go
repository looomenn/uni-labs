package main

import (
	"context"
	"fmt"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
	"go.mongodb.org/mongo-driver/v2/mongo/writeconcern"
)

type MongoCounter struct {
	collection *mongo.Collection
}

type mongoCounterDocument struct {
	Value int64 `bson:"value"`
}

var _ Counter = (*MongoCounter)(nil)

func mongoCounterFilter() bson.M {
	return bson.M{"_id": "web-counter"}
}

func NewMongoCounter(
	ctx context.Context,
	client *mongo.Client,
) (*MongoCounter, error) {
	collection := client.Database("hls").Collection(
		"web_counter",
		options.Collection().SetWriteConcern(writeconcern.Majority()),
	)

	// Create the counter if it does not exist.
	// Do not reset an existing value on server startup.
	_, err := collection.UpdateOne(
		ctx,
		mongoCounterFilter(),
		bson.M{
			"$setOnInsert": bson.M{"value": int64(0)},
		},
		options.UpdateOne().SetUpsert(true),
	)
	if err != nil {
		return nil, fmt.Errorf("initialize MongoDB counter: %w", err)
	}

	return &MongoCounter{collection: collection}, nil
}

func (c *MongoCounter) Inc() error {
	return c.collection.FindOneAndUpdate(
		context.Background(),
		mongoCounterFilter(),
		bson.M{"$inc": bson.M{"value": int64(1)}},
	).Err()
}

func (c *MongoCounter) Get() (int64, error) {
	var document mongoCounterDocument

	err := c.collection.FindOne(
		context.Background(),
		mongoCounterFilter(),
	).Decode(&document)
	if err != nil {
		return 0, fmt.Errorf("read MongoDB counter: %w", err)
	}

	return document.Value, nil
}

func (c *MongoCounter) Reset() error {
	_, err := c.collection.UpdateOne(
		context.Background(),
		mongoCounterFilter(),
		bson.M{"$set": bson.M{"value": int64(0)}},
	)
	if err != nil {
		return fmt.Errorf("reset MongoDB counter: %w", err)
	}

	return nil
}
