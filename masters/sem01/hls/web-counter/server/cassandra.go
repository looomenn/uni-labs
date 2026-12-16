package main

import (
	"errors"
	"time"

	"github.com/gocql/gocql"
)

type CassandraCounter struct {
	session *gocql.Session
	writeCL gocql.Consistency
}

func NewCassandraCounter(
	address string,
	port int,
	writeCL gocql.Consistency,
) (*CassandraCounter, error) {
	cluster := gocql.NewCluster(address)
	cluster.Port = port
	cluster.ProtoVersion = 4
	cluster.Timeout = 30 * time.Second
	cluster.ConnectTimeout = 15 * time.Second

	// docker exposes Cassandra ports on localhost.
	// avoid discovering unreachable container IPs.
	cluster.DisableInitialHostLookup = true
	cluster.Events.DisableTopologyEvents = true

	// Counter increments are not idempotent.
	cluster.RetryPolicy = &gocql.SimpleRetryPolicy{
		NumRetries: 0,
	}

	session, err := cluster.CreateSession()
	if err != nil {
		return nil, err
	}

	return &CassandraCounter{
		session: session,
		writeCL: writeCL,
	}, nil
}

func (c *CassandraCounter) Inc() error {
	return c.session.Query(
		`UPDATE hls_counter.likes
		 SET value = value + 1
		 WHERE id = ?`,
		"web-counter",
	).Consistency(c.writeCL).Exec()
}

func (c *CassandraCounter) Get() (int64, error) {
	var value int64

	err := c.session.Query(
		`SELECT value FROM hls_counter.likes WHERE id = ?`,
		"web-counter",
	).Consistency(gocql.All).Scan(&value)

	if errors.Is(err, gocql.ErrNotFound) {
		return 0, nil
	}

	return value, err
}

func (c *CassandraCounter) Reset() error {
	return c.session.Query(
		"TRUNCATE hls_counter.likes",
	).Exec()
}

func (c *CassandraCounter) Close() {
	c.session.Close()
}
