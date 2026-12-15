CREATE KEYSPACE IF NOT EXISTS hls_catalog
WITH replication = {
    'class': 'SimpleStrategy',
    'replication_factor': 1
};

CREATE TABLE IF NOT EXISTS hls_catalog.items (
    category text,
    price decimal,
    item_id uuid,
    name text,
    producer text,
    properties map<text, text>,
    PRIMARY KEY ((category), price, item_id)
) WITH CLUSTERING ORDER BY (price ASC, item_id ASC);

CREATE CUSTOM INDEX IF NOT EXISTS items_name_idx
ON hls_catalog.items (name)
USING 'StorageAttachedIndex';

CREATE CUSTOM INDEX IF NOT EXISTS items_producer_idx
ON hls_catalog.items (producer)
USING 'StorageAttachedIndex';

CREATE CUSTOM INDEX IF NOT EXISTS items_properties_idx
ON hls_catalog.items (ENTRIES(properties))
USING 'StorageAttachedIndex';


CREATE TABLE IF NOT EXISTS hls_catalog.orders (
    customer text,
    ordered_at timestamp,
    order_id uuid,
    item_ids list<uuid>,
    total decimal,
    PRIMARY KEY ((customer), ordered_at, order_id)
) WITH CLUSTERING ORDER BY (
    ordered_at DESC,
    order_id ASC
);
