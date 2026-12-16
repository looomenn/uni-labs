#import "@local/uni:0.2.1": *

#let meta = toml("../meta.toml")

#show: project.with(
  work_type: "Лабораторний практикум",
  number: "5",
  discipline: "Проектування високонавантажених систем",
  topic: "Робота з базовими функціями БД типу column family на прикладі Cassandra",
  student_name: meta.student,
  teacher_name: meta.teacher,
  teacher_gender: "m",
  year: 2026,
)


#set text(lang: "uk")
#show table: set text(number-width: "tabular")
#show table.cell.where(y: 0): strong

#show heading.where(level: 1): it => {
  counter(math.equation).update(0)
  it
}

#set math.equation(
  numbering: equation_number => {
    let section_number = counter(heading).get().first()
    numbering("(1.1)", section_number, equation_number)
  },
)

#let unnumbered(body) = {
  set math.equation(numbering: none)
  body
}

#outline(
  title: [Зміст],
  depth: 2,
)

#heading(level: 1, numbering: none)[Вступ]

#heading(level: 2, numbering: none)[Мета]

Ознайомитися з моделюванням даних у Cassandra, дослідити роботу реплікації за різних RF та рівнів узгодженості, перевірити вирішення конфліктів після мережевого розділу та порівняти продуктивність Cassandra з попередніми реалізаціями WebCounter.

#heading(level: 2, numbering: none)[Завдання]

+ Створити таблиці `items` та `orders` і виконати запити з методички @task без `ALLOW FILTERING`.
+ Розгорнути кластер із трьох вузлів, перевірити розміщення реплік за RF = 1, 2, 3, доступність читання й запису після відмови вузла та вирішення конфлікту після мережевої ізоляції.
+ Додати Cassandra до WebCounter, виконати по 100 000 HTTP-інкрементів за `ONE` та `QUORUM` і порівняти результати з попередніми роботами.

= Теоретичні відомості

У Cassandra структура таблиці залежить від запитів, які плануємо виконувати. Partition key визначає партицію та розміщення її реплік, а clustering keys --- порядок рядків усередині партиції. Для додаткового пошуку можна використовувати індекси, зокрема Storage-Attached Index (SAI) у Cassandra 5.0 @ddl @sai.

Replication Factor (RF) визначає кількість реплік партиції, а Consistency Level (CL) --- скільки з них мають відповісти, щоб запит завершився успішно. Наприклад, за RF = 3 рівні `ONE` та `QUORUM` потребують відповідно однієї та двох відповідей. Це не означає, що за `ONE` запис надсилається тільки на одну репліку @dynamo.

У Cassandra немає постійного Primary: будь-який вузол може бути координатором запиту. Якщо зв'язок між вузлами переривається, за відповідного CL можна отримати різні версії одного значення. Для звичайної колонки перемагає версія з найбільшим timestamp (Last-Write-Wins) @dynamo.

= Підготовка середовища

Розгорнемо три вузли з Docker-образу `cassandra:5.0`. У нашому середовищі `cqlsh` показав Cassandra 5.0.9 та cqlsh 6.2.0. Усі вузли належать до кластера `hls-lab05`, datacenter `dc1`, rack `rack1`.

#figure(
  image("fig/01-cluster.png", width: 100%),
  caption: [Підключення до трьох вузлів Cassandra з Windows.],
) <fig-cluster>

З Windows можна підключитися до кожного вузла через окремий опублікований CQL-порт. Усередині Docker вузли обмінюються даними через спільну мережу. Перевіримо кластер за допомогою `nodetool status`: після запуску всі три вузли мають стан `UN` (Up/Normal).

Запуск та перевірка кластера в PowerShell:

#code_box(title: "Запуск і перевірка кластера", info: "PowerShell")[
```powershell
docker compose -p hls-lab05 -f compose.cassandra.yml up -d --wait
docker compose -p hls-lab05 -f compose.cassandra.yml ps
docker compose -p hls-lab05 -f compose.cassandra.yml exec cassandra1 nodetool status
```
]

Фрагмент результату `nodetool status` (залишено адреси та стан, інші колонки опущено):

#code_box(title: "Стан вузлів кластера", info: "nodetool status · фрагмент виводу")[
```text
UN  172.23.0.3
UN  172.23.0.4
UN  172.23.0.2
```
]

// Додати оригінальний скриншот запуску та nodetool status.

Усі контейнери працюють на одному фізичному комп'ютері, тому далі перевіряємо відмову окремого вузла Cassandra, а не цілого фізичного сервера.

= Частина I. Моделювання даних і запити CQL

== Структура таблиць

Створимо keyspace `hls_catalog` зі стратегією `SimpleStrategy` та RF = 1. Для товарів потрібно швидко шукати записи за категорією і сортувати їх за ціною. Тому в `items` використаємо `category` як partition key, а `price` та `item_id` як clustering keys. Останній дає змогу зберігати різні товари з однаковою ціною.

В `orders` зробимо partition key за покупцем, а замовлення всередині партиції впорядкуємо за часом.

#figure(
  table(
    columns: (1fr, 2.9fr),
    align: (left, left),
    table.header([*Таблиця*], [*Ключі та поля*]),
    [`items`], [`PRIMARY KEY ((category), price, item_id)`; `name`, `producer`, `properties map<text,text>`; ціна за зростанням],
    [`orders`], [`PRIMARY KEY ((customer), ordered_at, order_id)`; `item_ids`, `total`; час за спаданням],
  ),
  caption: [Структура таблиць каталогу та замовлень.],
) <tab-data-model>

Для характеристик, що відрізняються залежно від товару, використаємо `properties` типу `map`. Додамо SAI-індекси `items_name_idx`, `items_producer_idx` та `items_properties_idx` (на `ENTRIES(properties)`). Вони потрібні для запитів за назвою, виробником та окремими властивостями.

Наповнимо таблиці за допомогою Python-генератора: 60 товарів у шести категоріях, 90 замовлень та 10 покупців (`seed = 2026`). За описом генератора ID детерміновані, а суми замовлень розраховуються за цінами товарів.

Перевіримо структуру таблиць у `cqlsh`:

#code_box(title: "Перевірка структури таблиць", info: "CQL")[
```sql
DESCRIBE TABLE hls_catalog.items;
DESCRIBE TABLE hls_catalog.orders;
```
]

У виводі `DESCRIBE` бачимо такі ключі та порядок сортування (скорочені фрагменти):

#code_box(title: "Ключ таблиці items", info: "DESCRIBE · фрагмент виводу")[
```sql
PRIMARY KEY (category, price, item_id)
) WITH CLUSTERING ORDER BY (price ASC, item_id ASC)
```
]

#code_box(title: "Ключ таблиці orders", info: "DESCRIBE · фрагмент виводу")[
```sql
PRIMARY KEY (customer, ordered_at, order_id)
) WITH CLUSTERING ORDER BY (ordered_at DESC, order_id ASC)
```
]

У тому самому виводі є три індекси: `items_name_idx`, `items_producer_idx` і `items_properties_idx` із `USING 'StorageAttachedIndex'`.


== Запити до items та orders

Почнемо з вибірки ноутбуків. Оскільки ціна є першим clustering key, можемо відсортувати товари або задати діапазон цін у межах категорії. Для інших атрибутів скористаємося індексами.

Нижче наведемо приклади CQL-запитів за створеною схемою та отриманими результатами @dml:

#code_box(title: "Вибірки з каталогу товарів", info: "CQL · приклади запитів")[
```sql
SELECT * FROM hls_catalog.items
WHERE category = 'laptops' ORDER BY price ASC;

SELECT * FROM hls_catalog.items
WHERE category = 'laptops' AND properties['ram'] = '16GB';

SELECT * FROM hls_catalog.items
WHERE category = 'laptops'
  AND name = 'Dell Inspiron 15 16GB/512GB';

SELECT * FROM hls_catalog.items
WHERE category = 'laptops'
  AND price >= 26199 AND price <= 36199;

SELECT * FROM hls_catalog.items
WHERE category = 'laptops'
  AND price >= 26199 AND price <= 36199
  AND producer = 'Dell';

SELECT * FROM hls_catalog.items
WHERE category = 'smartphones' AND properties['os'] = 'Android';
```
]

Перевіримо також пошук за назвою, діапазоном цін, виробником та властивостями інших товарів. Результати зведемо в таблицю.

#figure(
  table(
    columns: (3fr, 1fr),
    align: (left, right),
    table.header([*Запит*], [*Результат*]),
    [Ноутбуки, сортування за ціною], [14 рядків],
    [Ноутбук за назвою], [1 рядок],
    [Ноутбуки в діапазоні цін], [7 рядків],
    [Діапазон цін та виробник Dell], [2 рядки],
    [Властивість `properties['ram'] = '16GB'`], [4 рядки],
    [Смартфони Android за властивістю `map`], [9 рядків],
  ),
  caption: [Результати запитів до items.],
) <tab-cql-queries>

У вибірці `laptops` отримали 14 товарів із цінами від 22 999,00 до 42 999,00 грн. Наведені приклади запитів не використовують `ALLOW FILTERING`.

Наприклад, вибірка за виробником і діапазоном цін повернула два ноутбуки Dell (фрагмент виводу):

#code_box(title: "Ноутбуки Dell у заданому діапазоні цін", info: "cqlsh · фрагмент виводу")[
```text
 category | price    | name                        | producer
----------+----------+-----------------------------+----------
  laptops | 26599.00 |  Dell Inspiron 15 8GB/256GB |     Dell
  laptops | 31199.00 | Dell Inspiron 15 16GB/512GB |     Dell

(2 rows)
```
]

// Додати оригінальні скриншоти запитів до items з умовами та результатами.

Для замовлень перевіримо історію покупця `olena`, загальну суму та timestamp запису вартості:

#code_box(title: "Історія та сума замовлень", info: "CQL · приклади запитів")[
```sql
SELECT * FROM hls_catalog.orders
WHERE customer = 'olena' ORDER BY ordered_at DESC;

SELECT SUM(total) AS spent FROM hls_catalog.orders
WHERE customer = 'olena';

SELECT customer, ordered_at, order_id, total, WRITETIME(total)
FROM hls_catalog.orders
WHERE customer = 'olena';
```
]

Отримали дев'ять замовлень `olena` на загальну суму 196 882,00 грн. Для інших дев’яти покупців також отримали `SUM(total)`, але у виводі цих запитів імена не зазначені. Наприклад, `WRITETIME(total)` повернув `1797436188725108` мкс. Це timestamp версії колонки `total`, а не дата оформлення замовлення, яку зберігаємо в `ordered_at`.

Результат першого `SUM(total)`:

#code_box(title: "Загальна сума замовлень olena", info: "cqlsh · SUM(total)")[
```text
 spent
-----------
 196882.00

(1 rows)
```
]


= Частина II. Реплікація, відмови та мережевий розділ

== Розміщення реплік

Створимо три keyspace: `hls_rf1`, `hls_rf2` та `hls_rf3`. Для всіх використаємо `SimpleStrategy`, але з різними RF (1, 2 та 3). У кожному створимо таблицю `records` із ключем `id text` та значенням `value text`.

Після додавання даних перевіримо їх розподіл через `nodetool status` для кожного keyspace @nodetool. Для ключа `sample-1` окремо подивимося, які вузли відповідають за його репліки:

#code_box(title: "Перевірка розміщення реплік", info: "PowerShell")[
```powershell
foreach ($rf in 1..3) {
    docker compose -p hls-lab05 -f compose.cassandra.yml exec -T cassandra1 `
        nodetool status "hls_rf$rf"
    docker compose -p hls-lab05 -f compose.cassandra.yml exec -T cassandra1 `
        nodetool getendpoints "hls_rf$rf" records sample-1
}
```
]

#figure(
  table(
    columns: (2fr, 1fr, 1fr, 1fr),
    align: (left, left, left, left),
    table.header([*Вузол*], [*RF = 1*], [*RF = 2*], [*RF = 3*]),
    [`cassandra1` (.2)], [Так], [Так], [Так],
    [`cassandra2` (.3)], [---], [---], [Так],
    [`cassandra3` (.4)], [---], [Так], [Так],
  ),
  caption: [Розміщення реплік ключа sample-1 за даними getendpoints; скорочені IP-адреси відповідають @fig-cluster.],
) <tab-rf>

Для RF = 1 отримали одну репліку на `cassandra1`, для RF = 2 --- на `cassandra1` та `cassandra3`, для RF = 3 --- на всіх трьох вузлах. Це розміщення конкретного ключа, а не всіх записів у keyspace.

#figure(
  table(
    columns: (0.7fr, 1fr, 1fr, 1fr, 0.8fr),
    align: (right, right, right, right, right),
    table.header([*RF*], [*cassandra1*], [*cassandra2*], [*cassandra3*], [*Сума*]),
    [1], [32,7%], [31,6%], [35,7%], [100%],
    [2], [64,7%], [59,3%], [76,0%], [200%],
    [3], [100%], [100%], [100%], [300%],
  ),
  caption: [Ефективна частка токен-простору за даними nodetool status.],
) <tab-owns>

Зі збільшенням RF одні й ті самі ділянки токен-простору мають більше реплік. За RF = 3 кожен вузол відповідає за весь простір. `Owns (effective)` не показує, скільки байтів фактично займають дані на диску.

== Зупинка однієї ноди та рівні узгодженості

Зупинимо `cassandra1` --- саме вона є єдиною реплікою `sample-1` за RF = 1. Перевіримо стан із `cassandra2`: одна нода `DN`, дві інші --- `UN`.

Для кожного RF спробуємо виконати `SELECT` та `UPDATE` з усіма рівнями узгодженості, які вимагає методичка. Наприклад, за RF = 2 і CL = ONE виконали:

#code_box(title: "Читання та запис після відмови вузла", info: "CQL · RF = 2, CL = ONE")[
```sql
CONSISTENCY ONE;
SELECT value FROM hls_rf2.records WHERE id = 'sample-1';
UPDATE hls_rf2.records SET value = 'rf2-one' WHERE id = 'sample-1';
```
]

`SELECT` повернув `RF2`, а `UPDATE` завершився без повідомлення про помилку. При переході до `CONSISTENCY TWO` обидва запити повернули `Unavailable`.

#figure(
  table(
    columns: (0.6fr, 0.85fr, 1.6fr, 1fr, 1fr),
    align: (right, left, right, left, left),
    table.header([*RF*], [*CL*], [*Живих / потрібно*], [*SELECT*], [*UPDATE*]),
    [1], [`ONE`], [0 / 1], [Помилка], [Помилка],
    [2], [`ONE`], [1 / 1], [Успіх], [Успіх],
    [2], [`TWO`], [1 / 2], [Помилка], [Помилка],
    [3], [`ONE`], [2 / 1], [Успіх], [Успіх],
    [3], [`TWO`], [2 / 2], [Успіх], [Успіх],
    [3], [`THREE`], [2 / 3], [Помилка], [Помилка],
  ),
  caption: [Результати читання та запису ключа sample-1 після зупинки cassandra1.],
) <tab-failure>

Бачимо, що доступність залежить від кількості живих реплік саме цього ключа. За RF = 1 не можемо ні прочитати, ні оновити `sample-1`, хоча два вузли кластера працюють. За RF = 2 достатньо `ONE`, а за RF = 3 після відмови працюють і `ONE`, і `TWO`.

У випадках, коли реплік не вистачало, `cqlsh` повернув `NoHostAvailable` із серверною помилкою `Unavailable`. Для RF = 1 / ONE отримали `required_replicas = 1`, `alive_replicas = 0`; для RF = 2 / TWO --- 2 і 1; для RF = 3 / THREE --- 3 і 2.

Після повторного запуску `cassandra1` всі три вузли повернулися до `UN`. Після цього прочитали `RF1`, `rf2-one` та `rf3-two` у відповідних keyspace. Значення, записані під час відмови, залишилися доступними.


== Мережева ізоляція

Тепер залишимо всі три процеси Cassandra запущеними, але заблокуємо обмін між ними. У мережевому просторі кожного контейнера додамо правило `iptables`, яке блокує вихідний трафік у `172.23.0.0/16`. Для цього використовуємо `nicolaka/netshoot`:

#code_box(title: "Мережева ізоляція вузлів", info: "PowerShell · iptables")[
```powershell
$subnet = (docker network inspect `
    -f '{{(index .IPAM.Config 0).Subnet}}' `
    hls-lab05_default).Trim()

foreach ($i in 1..3) {
    $container = "hls-lab05-cassandra${i}-1"
    docker run --rm `
        --network "container:$container" `
        --cap-add NET_ADMIN `
        --entrypoint iptables `
        nicolaka/netshoot `
        -I OUTPUT -d $subnet -j DROP
}
```
]

Після ізоляції лічильники DROP показали 195, 198 та 200 пакетів відповідно на `cassandra1`, `cassandra2` і `cassandra3`. Спроба підключитися з першого вузла до `172.23.0.3:7000` завершилася таймаутом. Пізніше `nodetool status` на `cassandra1` показав `UN` для самого вузла та `DN` для обох сусідів.

Збережений результат TCP-проби:

#code_box(title: "Перевірка мережевого з’єднання", info: "nc · результат")[
```text
nc: connect to 172.23.0.3 port 7000 (tcp) timed out: Operation in progress
```
]

== Конфлікт записів

Використаємо `hls_rf3` та `CONSISTENCY ONE`, щоб кожен ізольований вузол міг підтвердити локальний запис. На всіх трьох вузлах запишемо різні значення під ключем `split-lab05-01`. Через `USING TIMESTAMP` задамо першому запису найбільшу часову позначку, а останньому --- найменшу. На `cassandra2`, наприклад, виконали:

#code_box(title: "Запис на ізольованому вузлі", info: "CQL · cassandra2")[
```sql
CONSISTENCY ONE;
INSERT INTO hls_rf3.records (id, value)
VALUES ('split-lab05-01', 'node-2')
USING TIMESTAMP 1790000002000000;
SELECT value, WRITETIME(value) FROM hls_rf3.records
WHERE id = 'split-lab05-01';
```
]

Фрагмент результату:

#code_box(title: "Локальне значення на cassandra2", info: "cqlsh · WRITETIME(value)")[
```text
 value  | writetime(value)
--------+------------------
 node-2 | 1790000002000000

(1 rows)
```
]


#figure(
  table(
    columns: (0.65fr, 1.1fr, 1fr, 2.1fr),
    align: (right, left, left, right),
    table.header([*Порядок*], [*Вузол*], [*Value*], [*Timestamp, мкс*]),
    [1], [`cassandra1`], [`node-1`], [`1790000003000000`],
    [2], [`cassandra2`], [`node-2`], [`1790000002000000`],
    [3], [`cassandra3`], [`node-3`], [`1790000001000000`],
  ),
  caption: [Значення одного ключа під час мережевої ізоляції.],
) <tab-conflict>

// Додати скриншоти запису та локального читання з WRITETIME(value) на кожному вузлі.

Видалимо правила `iptables` та дочекаємося, поки всі три вузли повернуться до `UN`. Після цього виконаємо читання ключа з `CONSISTENCY ALL`:

#code_box(title: "Читання після відновлення зв’язку", info: "CQL · CL = ALL")[
```sql
CONSISTENCY ALL;
SELECT value, WRITETIME(value) FROM hls_rf3.records
WHERE id = 'split-lab05-01';
```
]

Отримали `node-1` із timestamp `1790000003000000`:

#code_box(title: "Результат вирішення конфлікту", info: "cqlsh · WRITETIME(value)")[
```text
 value  | writetime(value)
--------+------------------
 node-1 | 1790000003000000

(1 rows)
```
]


#figure(
  image("fig/03-network-conflict.png", width: 100%),
  caption: [Версії значення під час ізоляції та результат читання після відновлення зв'язку.],
) <fig-conflict>

Переміг перший за порядком введення запис, а не останній. Це відповідає Last-Write-Wins: Cassandra вибирає значення за найбільшим timestamp. Читання з `ALL` показало, яке значення повертає кластер для цього ключа. Стан інших записів цим запитом не перевіряли. Cassandra також може виправляти розбіжності під час читання (read repair) @read-repair.

// Додати скриншоти відновлення UN та фактичного результату CONSISTENCY ALL.

= Частина III. Cassandra у HTTP WebCounter

== Реалізація лічильника

Повернемося до Go WebCounter із попередніх лабораторних. Створимо keyspace `hls_counter` з RF = 3 та таблицю `likes` з первинним ключем `id` і колонкою `value counter`.

Для збільшення значення використовуємо CQL-запит:

#code_box(title: "Інкремент лічильника", info: "CQL")[
```sql
UPDATE hls_counter.likes
SET value = value + 1
WHERE id = 'web-counter';
```
]

Тип `counter` дозволяє виконати інкремент без окремого читання поточного значення @types. Повторний інкремент не є ідемпотентним, тому автоматичні повтори такого запиту можуть збільшити лічильник зайвий раз.

У режимі `-storage=cassandra` рівень узгодженості запису задаємо через змінну `CASSANDRA_CONSISTENCY` (`ONE` або `QUORUM`). За описом реалізації використовуємо `gocql` @gocql, а `Reset()` очищає таблицю через `TRUNCATE`. Налаштування читання та повторних запитів окремо не перевіряли.

// Звірити опис адаптера з актуальним server/cassandra.go; цей файл не був наданий.

== Перевірка та вимірювання

Спочатку перевірили роботу лічильника з десятьма клієнтами по 100 запитів: отримали 1 000 успішних інкрементів за 0,6042 с (1 655,02 RPS), без помилок.

Тепер запустимо десять клієнтів по 10 000 HTTP-запитів до `/inc`. Клієнт скидає лічильник перед навантаженням і перевіряє значення після нього.

У терміналі сервера задаємо режим і запускаємо WebCounter:

#code_box(title: "Запуск WebCounter", info: "PowerShell · CL = ONE")[
```powershell
$env:CASSANDRA_CONSISTENCY = "ONE"
go run ./server -storage=cassandra -addr="127.0.0.1:8080"
```
]

В іншому терміналі запускаємо клієнт:

#code_box(title: "Запуск клієнтів WebCounter", info: "PowerShell · 10 × 10 000 запитів")[
```powershell
go run ./client -clients=10 -requests=10000 -url="http://127.0.0.1:8080"
```
]

Для другого прогону перезапускаємо сервер із `CASSANDRA_CONSISTENCY = "QUORUM"` та повторюємо той самий запуск клієнта. Пропускну здатність розрахуємо як відношення кількості запитів до часу виконання:

$ "RPS" = N / t, $

де $N = 100000$, а $t$ --- час у секундах. Для обох прогонів RF залишається рівним 3, змінюємо тільки рівень узгодженості запису.

#figure(
  table(
    columns: (1fr, 1fr, 1.1fr, 0.9fr, 0.75fr),
    align: (left, right, right, right, right),
    table.header([*CL запису*], [*Час, с*], [*RPS*], [*Лічильник*], [*Помилок*]),
    [`ONE`], [21,1162], [4 735,69], [100 000], [0],
    [`QUORUM`], [21,5435], [4 641,76], [100 000], [0],
  ),
  caption: [Результати WebCounter із Cassandra, RF = 3.],
) <tab-cassandra-http>

В обох прогонах отримали очікувані 100 000 інкрементів без HTTP-помилок. З `QUORUM` тест тривав на 0,4273 с довше, а throughput зменшився приблизно на 2%. Для `QUORUM` за RF = 3 потрібно підтвердження від двох реплік замість однієї. Різниця невелика, а повторних вимірювань немає, тому порівнюємо лише ці два прогони.

Під час перемикання режимів сервер двічі не запустився через некоректно переданий параметр `-addr` (`missing port in address`). Клієнт отримав `connection refused` на `/reset`. Після запуску сервера з адресою в лапках тест пройшов успішно. Ці спроби не входять до завершених вимірювань у таблиці.

Фрагменти виводу клієнта для `ONE` та `QUORUM` відповідно:

#code_box(title: "Результат тесту Cassandra ONE", info: "WebCounter · вивід клієнта")[
```text
clients: 10
requests: 100000
        successful: 100000
        failed: 0
elased: 21.1162 s
rps: 4735.69 req/s
counter value: 100000 (expected 100000)
```
]

#code_box(title: "Результат тесту Cassandra QUORUM", info: "WebCounter · вивід клієнта")[
```text
clients: 10
requests: 100000
        successful: 100000
        failed: 0
elased: 21.5435 s
rps: 4641.76 req/s
counter value: 100000 (expected 100000)
```
]

// Додати оригінальні скриншоти повних прогонів ONE та QUORUM.

== Порівняння з попередніми реалізаціями

Зведемо результати попередніх лабораторних і два нові прогони Cassandra в одну таблицю. Для всіх сценаріїв наведено результати навантаження 10 × 10 000 HTTP-запитів.

#figure(
  table(
    columns: (1.6fr, 1fr, 1.15fr, 0.75fr, 0.85fr),
    align: (left, right, right, right, left),
    table.header([*Сховище*], [*Час, с*], [*RPS*], [*Помилок*], [*Джерело*]),
    [In-memory], [1,3157], [76 007,32], [0], [ЛР3],
    [Disk], [443,5133], [225,47], [0], [ЛР3],
    [PostgreSQL], [242,7494], [411,95], [0], [ЛР3],
    [Hazelcast], [12,6195], [7 924,22], [0], [ЛР3],
    [MongoDB], [172,2484], [580,56], [0], [ЛР4],
    [Cassandra ONE], [21,1162], [4 735,69], [0], [ЛР5],
    [Cassandra QUORUM], [21,5435], [4 641,76], [0], [ЛР5],
  ),
  caption: [Порівняння семи сценаріїв WebCounter.],
) <tab-http-comparison>

#figure(
  image("fig/04-http-throughput.png", width: 100%),
  caption: [Throughput за результатами ЛР3–ЛР5; логарифмічна шкала.],
) <fig-http-comparison>

Cassandra в обох режимах опинилася між Hazelcast та MongoDB. З `ONE` отримали приблизно у 8,2 раза більше HTTP-запитів за секунду, ніж у попередньому тесті MongoDB з `writeConcern: majority`. In-memory залишається найшвидшим із перевірених варіантів.

Результати інших сховищ беремо з ЛР3 та ЛР4. Повторного спільного тесту всіх семи режимів не було. Крім того, механізми підтвердження й збереження записів відрізняються, тому порівнюємо саме реалізації WebCounter.

#heading(numbering: none)[Висновки]

Створили таблиці `items` та `orders` і отримали результати вибірок за категорією, ціною, додатковими властивостями товарів та покупцем. Для пошуку використали ключі таблиць і SAI-індекси.

На кластері з трьох вузлів перевірили розміщення реплік за RF = 1, 2, 3. Після зупинки одного вузла запити працювали лише тоді, коли живих реплік конкретного ключа вистачало для обраного CL. Під час мережевої ізоляції записали три різні значення одного ключа. Після відновлення зв'язку читання з `ALL` повернуло `node-1` --- версію з найбільшим timestamp.

У WebCounter обидва режими Cassandra завершили 100 000 інкрементів без помилок. З `ONE` отримали 4 735,69 RPS, з `QUORUM` --- 4 641,76 RPS. Cassandra показала вищий throughput за MongoDB, PostgreSQL і Disk у наших вимірюваннях, але поступилася Hazelcast та In-memory. Коректне значення лічильника в цих двох прогонах не гарантує exactly-once за мережевих збоїв.

#bibliography(
  "ref.yml",
  style: "../../style.csl",
  title: "Джерела",
)
