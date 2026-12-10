CREATE TABLE IF NOT EXISTS user_counter (
    user_id INT PRIMARY KEY,
    counter INT NOT NULL DEFAULT 0,
    version INT NOT NULL DEFAULT 0
);

INSERT INTO user_counter (user_id, counter, version)
VALUES (1, 0, 0)
ON CONFLICT (user_id) DO NOTHING;

CREATE TABLE IF NOT EXISTS user_counter_shards (
    user_id INTEGER NOT NULL,
    shard_id INTEGER NOT NULL,
    counter BIGINT NOT NULL DEFAULT 0,

    PRIMARY KEY (user_id, shard_id)
);

INSERT INTO user_counter_shards (user_id, shard_id, counter)
SELECT 1, shard_id, 0
FROM generate_series(0, 9) AS shard_id
ON CONFLICT (user_id, shard_id) DO NOTHING;
