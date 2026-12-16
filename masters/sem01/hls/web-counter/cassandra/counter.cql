CREATE KEYSPACE IF NOT EXISTS hls_counter
WITH replication = {
    'class': 'SimpleStrategy',
    'replication_factor': 3
};

CREATE TABLE IF NOT EXISTS hls_counter.likes (
    id text PRIMARY KEY,
    value counter
);
