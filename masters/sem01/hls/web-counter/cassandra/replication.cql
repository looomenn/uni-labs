
CREATE KEYSPACE IF NOT EXISTS hls_rf1
WITH replication = {
    'class': 'SimpleStrategy',
    'replication_factor': 1
};

CREATE KEYSPACE IF NOT EXISTS hls_rf2
WITH replication = {
    'class': 'SimpleStrategy',
    'replication_factor': 2
};

CREATE KEYSPACE IF NOT EXISTS hls_rf3
WITH replication = {
    'class': 'SimpleStrategy',
    'replication_factor': 3
};

CREATE TABLE IF NOT EXISTS hls_rf1.records (
    id text PRIMARY KEY,
    value text
);

CREATE TABLE IF NOT EXISTS hls_rf2.records (
    id text PRIMARY KEY,
    value text
);

CREATE TABLE IF NOT EXISTS hls_rf3.records (
    id text PRIMARY KEY,
    value text
);

INSERT INTO hls_rf1.records (id, value)
VALUES ('sample-1', 'RF1');

INSERT INTO hls_rf2.records (id, value)
VALUES ('sample-1', 'RF2');

INSERT INTO hls_rf3.records (id, value)
VALUES ('sample-1', 'RF3');
