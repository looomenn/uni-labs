-- dataset seed: 2026; 60 items; 90 orders
-- No ALLOW FILTERING; WHERE clauses match partition/clustering keys or SAI indexes.
-- run schema.cql and seed.cql before this file.

DESCRIBE TABLE hls_catalog.items;
DESCRIBE TABLE hls_catalog.orders;

-- all laptops, sorted by clustering key price
SELECT category, price, item_id, name, producer FROM hls_catalog.items WHERE category = 'laptops' ORDER BY price ASC;

-- search by indexed name; target: Dell Inspiron 15 16GB/512GB
SELECT category, price, name, producer FROM hls_catalog.items WHERE category = 'laptops' AND name = 'Dell Inspiron 15 16GB/512GB';

-- clustering price range containing target (UAH 31199.00)
SELECT category, price, name, producer FROM hls_catalog.items WHERE category = 'laptops' AND price >= 26199 AND price <= 36199;

-- price range plus indexed producer; target itself matches both predicates
SELECT category, price, name, producer FROM hls_catalog.items WHERE category = 'laptops' AND price >= 26199 AND price <= 36199 AND producer = 'Dell';

-- indexed map entries, category-specific attributes
SELECT category, price, name, properties FROM hls_catalog.items WHERE category = 'laptops' AND properties['ram'] = '16GB';
SELECT category, price, name, properties FROM hls_catalog.items WHERE category = 'smartphones' AND properties['os'] = 'Android';

-- orders for a customer, newest first (clustering order)
SELECT customer, ordered_at, order_id, item_ids, total FROM hls_catalog.orders WHERE customer = 'olena' ORDER BY ordered_at DESC;

-- Sum of orders per customer. aggregation is partition-local, not SQL GROUP BY.
-- olena: 9 orders, expected total 196882.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'olena';
-- andrii: 11 orders, expected total 330077.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'andrii';
-- maria: 4 orders, expected total 115893.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'maria';
-- bohdan: 11 orders, expected total 324776.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'bohdan';
-- daria: 6 orders, expected total 169789.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'daria';
-- maksym: 13 orders, expected total 210276.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'maksym';
-- sofia: 7 orders, expected total 324484.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'sofia';
-- taras: 11 orders, expected total 233081.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'taras';
-- kateryna: 8 orders, expected total 248683.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'kateryna';
-- ivan: 10 orders, expected total 413977.00 UAH
SELECT SUM(total) AS spent FROM hls_catalog.orders WHERE customer = 'ivan';

-- Cassandra cell write timestamp (microseconds since Unix epoch).
-- WRITETIME(total) is NOT the ordered_at business timestamp.
SELECT customer, ordered_at, order_id, total, WRITETIME(total) FROM hls_catalog.orders WHERE customer = 'olena';
