package main

import "context"

type atomicLong interface {
	IncrementAndGet(context.Context) (int64, error)
	Get(context.Context) (int64, error)
	Set(context.Context, int64) error
}

type HazelcastCounter struct {
	counter atomicLong
}

var _ Counter = (*HazelcastCounter)(nil)

func NewHazelcastCounter(counter atomicLong) *HazelcastCounter {
	return &HazelcastCounter{counter: counter}
}

func (c *HazelcastCounter) Inc() error {
	_, err := c.counter.IncrementAndGet(context.Background())
	return err
}

func (c *HazelcastCounter) Get() (int64, error) {
	return c.counter.Get(context.Background())
}

func (c *HazelcastCounter) Reset() error {
	return c.counter.Set(context.Background(), 0)
}
