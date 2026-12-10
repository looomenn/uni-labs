# HLS-Lab02: PostgreSQL Counter

This lab explores concurrent updates to a shared PostgreSQL counter, comparing different strategies for ensuring correctness and measuring their performance.

The Go implementation, SQL schema, benchmark scripts, and usage instructions are in [web-counter/](../web-counter/).

The experiment compares five update strategies: lost update, serializable transactions, in-place updates, row-level locking, and optimistic concurrency control. Additional tests investigate latency, PostgreSQL wait events, and the impact of counter sharding.

The second part extends the HTTP WebCounter with PostgreSQL storage and compares its throughput with in-memory and disk-backed implementations.
