#!/usr/bin/env python3
import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from pathlib import Path
import random
import uuid


@dataclass(frozen=True)
class Item:
    category: str
    item_id: uuid.UUID
    name: str
    producer: str
    price: Decimal
    properties: dict[str, str]


@dataclass(frozen=True)
class Order:
    customer: str
    order_id: uuid.UUID
    ordered_at: datetime
    item_ids: tuple[uuid.UUID, ...]
    total: Decimal


LAPTOPS = [
    ("Lenovo ThinkPad E16", "Lenovo", 33500, "16"),
    ("ASUS VivoBook 15", "ASUS", 26500, "15.6"),
    ("Acer Aspire 5", "Acer", 23900, "15.6"),
    ("HP Pavilion 15", "HP", 28900, "15.6"),
    ("Dell Inspiron 15", "Dell", 30500, "15.6"),
    ("Lenovo IdeaPad Slim 5", "Lenovo", 32000, "14"),
]

PHONES = [
    ("Samsung Galaxy A55", "Samsung", 16900, "Android", "50MP"),
    ("Google Pixel 8a", "Google", 21900, "Android", "64MP"),
    ("Apple iPhone 15", "Apple", 37900, "iOS", "48MP"),
    ("Xiaomi Redmi Note 13 Pro", "Xiaomi", 14900, "Android", "200MP"),
    ("Nothing Phone (2a)", "Nothing", 17900, "Android", "50MP"),
    ("Motorola Edge 50 Fusion", "Motorola", 16400, "Android", "50MP"),
]

HEADPHONES = [
    ("Sony WH-1000XM5", "Sony", 13900, "yes", "over-ear"),
    ("JBL Tune 770NC", "JBL", 3900, "yes", "over-ear"),
    ("Anker Soundcore Space One", "Anker", 4300, "yes", "over-ear"),
    ("Sennheiser Accentum", "Sennheiser", 6900, "yes", "over-ear"),
    ("Marshall Major IV", "Marshall", 5100, "no", "on-ear"),
    ("Bose QuietComfort", "Bose", 11900, "yes", "over-ear"),
]

MONITORS = [
    ("Dell P2422H", "Dell", 7400, "24", "1920x1080", "60Hz"),
    ("LG 27UP850K", "LG", 15900, "27", "3840x2160", "60Hz"),
    ("Samsung Odyssey G5", "Samsung", 11500, "27", "2560x1440", "144Hz"),
    ("AOC 24G2", "AOC", 6500, "24", "1920x1080", "144Hz"),
    ("ASUS ProArt PA279CV", "ASUS", 17500, "27", "3840x2160", "60Hz"),
    ("MSI G274QPF", "MSI", 12900, "27", "2560x1440", "170Hz"),
]

KEYBOARDS = [
    ("Keychron K8 Pro", "Keychron", 4900, "mechanical", "Bluetooth"),
    ("Logitech MX Keys S", "Logitech", 4800, "membrane", "Bluetooth"),
    ("Redragon Kumara K552", "Redragon", 1600, "mechanical", "USB"),
    ("HyperX Alloy Origins", "HyperX", 3900, "mechanical", "USB"),
    ("Royal Kludge RK84", "Royal Kludge", 2700, "mechanical", "Bluetooth"),
    ("Logitech K380", "Logitech", 1800, "membrane", "Bluetooth"),
]

MICE = [
    ("Logitech MX Master 3S", "Logitech", 4500, "Bluetooth", "office"),
    ("Logitech G305", "Logitech", 1900, "2.4GHz", "gaming"),
    ("Razer DeathAdder V3", "Razer", 3200, "USB", "gaming"),
    ("SteelSeries Rival 3", "SteelSeries", 1500, "USB", "gaming"),
    ("HyperX Pulsefire Haste 2", "HyperX", 2600, "USB", "gaming"),
    ("Razer Basilisk V3", "Razer", 2900, "USB", "gaming"),
]

CUSTOMERS = (
    "olena", "andrii", "maria", "bohdan", "daria",
    "maksym", "sofia", "taras", "kateryna", "ivan",
)


def cql_text(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def cql_map(values: dict[str, str]) -> str:
    return "{" + ", ".join(
        f"{cql_text(key)}: {cql_text(value)}" for key, value in sorted(values.items())
    ) + "}"


def cql_decimal(value: Decimal) -> str:
    return f"{value:.2f}"


def item_pool(rng: random.Random, seed: int) -> dict[str, list[Item]]:
    pool: dict[str, list[Item]] = defaultdict(list)

    def add(category: str, name: str, producer: str, base: int,
            variant_cost: int, properties: dict[str, str]) -> None:

        variability = rng.choice((-500, -200, 0, 300, 700))
        price = Decimal(max(399, base + variant_cost + variability - 1)).quantize(Decimal("0.01"))
        item_id = uuid.uuid5(uuid.NAMESPACE_URL, f"hls-lab05:{seed}:item:{category}:{name}")
        pool[category].append(Item(category, item_id, name, producer, price, properties))

    for model, brand, base, screen in LAPTOPS:
        for ram, storage, adjustment in (
            ("8GB", "256GB", -4200),
            ("16GB", "512GB", 0),
            ("32GB", "1TB", 8800),
        ):
            add("laptops", f"{model} {ram}/{storage}", brand, base, adjustment,
                {"ram": ram, "storage": storage, "screen": screen, "os": "Windows"})

    for model, brand, base, os_name, camera in PHONES:
        for storage, adjustment in (("128GB", 0), ("256GB", 3000)):
            add("smartphones", f"{model} {storage}", brand, base, adjustment,
                {"storage": storage, "camera": camera, "os": os_name,
                 "color": rng.choice(("black", "blue", "silver"))})

    for model, brand, base, anc, form in HEADPHONES:
        for color in ("Black", "Cream"):
            add("headphones", f"{model} {color}", brand, base, 0,
                {"color": color.lower(), "anc": anc, "form": form, "connection": "Bluetooth"})

    for model, brand, base, size, resolution, refresh in MONITORS:
        for bundle, adjustment in (("standard", 0), ("HDMI kit", 400)):
            add("monitors", f"{model} ({bundle})", brand, base, adjustment,
                {"screen": size, "resolution": resolution, "refresh": refresh,
                 "bundle": bundle})

    for model, brand, base, switch_type, connection in KEYBOARDS:
        for layout in ("UA", "EN"):
            add("keyboards", f"{model} {layout}", brand, base, 0,
                {"layout": layout, "switch": switch_type, "connection": connection})

    for model, brand, base, connection, purpose in MICE:
        for color in ("Black", "White"):
            add("mice", f"{model} {color}", brand, base, 0,
                {"color": color.lower(), "connection": connection, "purpose": purpose})

    return pool


def generate_items(rng: random.Random, seed: int, requested: int) -> list[Item]:
    pool = item_pool(rng, seed)
    categories = sorted(pool)
    minimum = 3 * len(categories)
    capacity = sum(len(group) for group in pool.values())
    if not (minimum <= requested <= capacity):
        raise ValueError(f"--items must be between {minimum} and {capacity}")

    selected: list[Item] = []
    for category in categories:
        selected.extend(rng.sample(pool[category], 3))
    remaining = [item for category in categories for item in pool[category]
                 if item not in selected]
    selected.extend(rng.sample(remaining, requested - len(selected)))
    return sorted(selected, key=lambda i: (i.category, i.price, i.name))


def generate_orders(rng: random.Random, seed: int, items: list[Item], requested: int) -> list[Order]:
    if requested < 2 * len(CUSTOMERS):
        raise ValueError(f"--orders must be >= {2 * len(CUSTOMERS)} to cover all customers")

    customer_names = [name for name in CUSTOMERS for _ in range(2)]
    customer_names.extend(rng.choices(CUSTOMERS, k=requested - len(customer_names)))
    rng.shuffle(customer_names)
    since = datetime(2026, 11, 1, tzinfo=timezone.utc)
    orders: list[Order] = []
    used_dates: set[tuple[str, datetime]] = set()

    for number, customer in enumerate(customer_names):
        selection = rng.sample(items, k=rng.choices((1, 2, 3), (20, 55, 25))[0])
        # Date represents customer's purchase date, not the Cassandra cell writetime.
        when = since + timedelta(days=rng.randrange(44), seconds=rng.randrange(86400))
        while (customer, when) in used_dates:
            when += timedelta(seconds=1)
        used_dates.add((customer, when))
        order_id = uuid.uuid5(uuid.NAMESPACE_URL, f"hls-lab05:{seed}:order:{number}")
        total = sum((item.price for item in selection), Decimal("0.00"))
        orders.append(Order(customer, order_id, when,
                            tuple(item.item_id for item in selection), total))

    return sorted(orders, key=lambda order: (order.customer, order.ordered_at))


def render_seed(seed: int, items: list[Item], orders: list[Order], truncate: bool) -> str:
    lines = [
        f"--generator: generate.py --seed {seed} --items {len(items)} --orders {len(orders)}",
        "-- synthetic prices (UAH)",
        "-- requires schema.cql (hls_catalog.items, hls_catalog.orders).",
        "-- UUIDs are deterministic for the selected seed; repeated runs upsert rows.",
        "",
    ]
    if truncate:
        lines.extend((
            "-- explicitly requested reset. drops existing table data",
            "TRUNCATE hls_catalog.orders;",
            "TRUNCATE hls_catalog.items;",
            "",
        ))

    lines.append(f"-- ITEMS ({len(items)})")
    previous_category = None
    for item in items:
        if item.category != previous_category:
            lines.append("")
            lines.append(f"-- {item.category}")
            previous_category = item.category
        lines.append(
            "INSERT INTO hls_catalog.items (category, price, item_id, name, producer, properties) "
            f"VALUES ({cql_text(item.category)}, {cql_decimal(item.price)}, {item.item_id}, "
            f"{cql_text(item.name)}, {cql_text(item.producer)}, {cql_map(item.properties)});"
        )
    lines.extend(("", f"-- ORDERS ({len(orders)}): totals derived from item prices"))
    previous_customer = None
    for order in orders:
        if order.customer != previous_customer:
            lines.extend(("", f"-- {order.customer}"))
            previous_customer = order.customer
        item_ids = ", ".join(str(item_id) for item_id in order.item_ids)
        date = order.ordered_at.strftime("%Y-%m-%d %H:%M:%S+0000")
        lines.append(
            "INSERT INTO hls_catalog.orders (customer, ordered_at, order_id, item_ids, total) "
            f"VALUES ({cql_text(order.customer)}, {cql_text(date)}, {order.order_id}, "
            f"[{item_ids}], {cql_decimal(order.total)});"
        )
    return "\n".join(lines) + "\n"


def render_queries(seed: int, items: list[Item], orders: list[Order]) -> str:
    laptops = sorted((item for item in items if item.category == "laptops"), key=lambda i: i.price)
    phones = [item for item in items if item.category == "smartphones"]
    target = laptops[len(laptops) // 2]
    phone = next((item for item in phones if item.properties.get("os") == "Android"), phones[0])
    lo = max(0, int(target.price) - 5000)
    hi = int(target.price) + 5000
    totals = defaultdict(lambda: Decimal("0.00"))
    counts = Counter()
    for order in orders:
        totals[order.customer] += order.total
        counts[order.customer] += 1

    lines = [
        f"-- dataset seed: {seed}; {len(items)} items; {len(orders)} orders",
        "-- No ALLOW FILTERING; WHERE clauses match partition/clustering keys or SAI indexes.",
        "-- run schema.cql and seed.cql before this file.",
        "",
        "DESCRIBE TABLE hls_catalog.items;",
        "DESCRIBE TABLE hls_catalog.orders;",
        "",
        "-- all laptops, sorted by clustering key price",
        "SELECT category, price, item_id, name, producer FROM hls_catalog.items "
        "WHERE category = 'laptops' ORDER BY price ASC;",
        "",
        f"-- search by indexed name; target: {target.name}",
        "SELECT category, price, name, producer FROM hls_catalog.items "
        f"WHERE category = 'laptops' AND name = {cql_text(target.name)};",
        "",
        f"-- clustering price range containing target (UAH {cql_decimal(target.price)})",
        "SELECT category, price, name, producer FROM hls_catalog.items "
        f"WHERE category = 'laptops' AND price >= {lo} AND price <= {hi};",
        "",
        "-- price range plus indexed producer; target itself matches both predicates",
        "SELECT category, price, name, producer FROM hls_catalog.items "
        f"WHERE category = 'laptops' AND price >= {lo} AND price <= {hi} "
        f"AND producer = {cql_text(target.producer)};",
        "",
        "-- indexed map entries, category-specific attributes",
        "SELECT category, price, name, properties FROM hls_catalog.items "
        f"WHERE category = 'laptops' AND properties['ram'] = {cql_text(target.properties['ram'])};",
        "SELECT category, price, name, properties FROM hls_catalog.items "
        f"WHERE category = 'smartphones' AND properties['os'] = {cql_text(phone.properties['os'])};",
        "",
        "-- orders for a customer, newest first (clustering order)",
        "SELECT customer, ordered_at, order_id, item_ids, total "
        "FROM hls_catalog.orders WHERE customer = 'olena' ORDER BY ordered_at DESC;",
        "",
        "-- Sum of orders per customer. aggregation is partition-local, not SQL GROUP BY.",
    ]
    for customer in CUSTOMERS:
        lines.append(f"-- {customer}: {counts[customer]} orders, expected total {cql_decimal(totals[customer])} UAH")
        lines.append("SELECT SUM(total) AS spent FROM hls_catalog.orders "
                     f"WHERE customer = {cql_text(customer)};")
    lines.extend((
        "",
        "-- Cassandra cell write timestamp (microseconds since Unix epoch).",
        "-- WRITETIME(total) is NOT the ordered_at business timestamp.",
        "SELECT customer, ordered_at, order_id, total, WRITETIME(total) "
        "FROM hls_catalog.orders WHERE customer = 'olena';",
    ))
    return "\n".join(lines) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=int, default=2026,
                        help="reproducible random seed (default: 2026)")
    parser.add_argument("--items", type=int, default=60,
                        help="number of catalog items (default: 60)")
    parser.add_argument("--orders", type=int, default=90,
                        help="number of orders (default: 90)")
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parent,
                        help="directory for seed.cql and queries.cql")
    parser.add_argument("--truncate", action="store_true",
                        help="begin seed.cql with TRUNCATE (destructive!)")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    try:
        items = generate_items(rng, args.seed, args.items)
        orders = generate_orders(rng, args.seed, items, args.orders)
    except ValueError as error:
        parser.error(str(error))

    out = args.out.expanduser().resolve()
    out.mkdir(parents=True, exist_ok=True)
    seed_file = out / "seed.cql"
    queries_file = out / "queries.cql"
    seed_file.write_text(render_seed(args.seed, items, orders, args.truncate), encoding="utf-8")
    queries_file.write_text(render_queries(args.seed, items, orders), encoding="utf-8")

    item_ids = {item.item_id for item in items}
    assert len(item_ids) == len(items)
    assert all(len(order.item_ids) == len(set(order.item_ids)) and
               all(item_id in item_ids for item_id in order.item_ids) for order in orders)

    print(f"generated: {seed_file}")
    print(f"generated: {queries_file}")
    print(f"items: {len(items)} ({dict(sorted(Counter(i.category for i in items).items()))})")
    print(f"orders: {len(orders)}; customers: {len(set(o.customer for o in orders))}")
    print(f"total order value: {cql_decimal(sum((o.total for o in orders), Decimal('0.00')))} UAH")

if __name__ == "__main__":
    main()
