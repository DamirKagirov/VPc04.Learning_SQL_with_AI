# Таблица `orders`: 200 заказов и обучающие SQL-запросы

Продолжение учебной базы `sqlite3/shop.db`. В базе уже была таблица `products` на 1000 товаров; теперь добавлена таблица `orders` на 200 заказов.

| Файл | Назначение |
|---|---|
| `sqlite3/shop.db` | База данных SQLite3 |
| `sqlite3/orders_seed.sql` | Создание и заполнение `orders` |
| `sqlite3/orders_training.sql` | Обучающие `INSERT` / `UPDATE` / `DELETE` / `SELECT` |
| `sqlite3/security_demo.py` | Демонстрация SQL-инъекции и параметризации |
| `ORDERS_TRAINING.md` | Этот документ |

---

## 1. Что создано

### Схема таблицы `orders`

| Колонка | Тип | Ограничения | Назначение |
|---|---|---|---|
| `id` | INTEGER | PRIMARY KEY | Номер заказа в базе |
| `order_number` | TEXT | NOT NULL, UNIQUE | Номер заказа, например `ORD-2026-0001` |
| `product_id` | INTEGER | NOT NULL, REFERENCES products(id) | Ссылка на товар |
| `quantity` | INTEGER | NOT NULL, CHECK (quantity > 0) | Количество единиц товара |
| `customer_name` | TEXT | NOT NULL | Имя клиента |
| `status` | TEXT | NOT NULL, DEFAULT 'new', CHECK (...) | Статус заказа |
| `unit_price` | REAL | NOT NULL, CHECK (unit_price > 0) | Цена товара **на момент заказа** |
| `created_at` | TEXT | NOT NULL, DEFAULT CURRENT_TIMESTAMP | Дата и время заказа |

Допустимые статусы: `new`, `paid`, `shipped`, `cancelled`.

Поле `unit_price` хранит историческую цену. Если потом изменить цену товара в `products`, сумма уже созданного заказа не изменится — это правильное поведение для реальных заказов.

### Распределение 200 заказов по категориям

| Категория | Заказов | Диапазон номеров |
|---|---:|---|
| Электроника | 35 | 1–35 |
| Одежда | 30 | 36–65 |
| Дом и сад | 25 | 66–90 |
| Книги | 22 | 91–112 |
| Спорт | 28 | 113–140 |
| Красота | 18 | 141–158 |
| Игрушки | 24 | 159–182 |
| Продукты | 18 | 183–200 |
| **Итого** | **200** | |

Условие «по 10–50 заказов из каждой категории» выполнено: минимум 18, максимум 35.

Фактическая проверка на момент создания:

```text
total = 200
min_count_per_category = 18
max_count_per_category = 35
unique_order_numbers = 200
quantity: 1..5
```

### Индексы

```sql
CREATE INDEX idx_orders_product_id ON orders(product_id);
CREATE INDEX idx_orders_created_at ON orders(created_at);
CREATE INDEX idx_orders_status     ON orders(status);
```

- индекс по `product_id` ускоряет `JOIN` с `products`;
- индекс по `created_at` — фильтры и сортировку по дате;
- индекс по `status` — выборки по статусу.

Индексы занимают место и немного замедляют вставку, но ускоряют чтение. Для 200 строк это не критично, зато наглядно.

---

## 2. Как заполнялись заказы

Полный скрипт: `sqlite3/orders_seed.sql`.

Идея:

1. Рекурсивный CTE `numbers` создаёт числа `1…200`.
2. CTE `categories` задаёт количество заказов и стартовый номер для каждой категории.
3. CTE `slots` сопоставляет каждому номеру `1…200` категорию.
4. CTE `picked` выбирает случайный товар **из нужной категории**.
5. `INSERT ... SELECT` вставляет 200 строк.

Ключевой фрагмент:

```sql
WITH RECURSIVE
numbers(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1
    FROM numbers
    WHERE n < 200
),
categories(category, cnt, start_n) AS MATERIALIZED (
    VALUES
        ('Электроника', 35,   1),
        ('Одежда',      30,  36),
        ('Дом и сад',   25,  66),
        ('Книги',       22,  91),
        ('Спорт',       28, 113),
        ('Красота',     18, 141),
        ('Игрушки',     24, 159),
        ('Продукты',    18, 183)
),
slots AS MATERIALIZED (
    SELECT n.n, c.category
    FROM numbers AS n
    JOIN categories AS c
        ON n.n >= c.start_n
       AND n.n <  c.start_n + c.cnt
),
picked AS MATERIALIZED (
    SELECT
        s.n,
        s.category,
        (
            SELECT p.id
            FROM products AS p
            WHERE p.category = s.category
            ORDER BY random()
            LIMIT 1
        ) AS product_id
    FROM slots AS s
)
INSERT INTO orders (
    order_number, product_id, quantity, customer_name,
    status, unit_price, created_at
)
SELECT
    'ORD-2026-' || printf('%04d', x.n),
    x.product_id,
    1 + abs(random() % 5),
    CASE abs(random() % 10)
        WHEN 0 THEN 'Анна Смирнова'
        WHEN 1 THEN 'Иван Петров'
        -- ...
        ELSE 'Павел Егоров'
    END,
    CASE abs(random() % 4)
        WHEN 0 THEN 'new'
        WHEN 1 THEN 'paid'
        WHEN 2 THEN 'shipped'
        ELSE 'cancelled'
    END,
    p.price,
    datetime('now', '-' || abs(random() % 180) || ' days')
FROM picked AS x
JOIN products AS p
    ON p.id = x.product_id
ORDER BY x.n;
```

Что важно понять:

- `slots` гарантирует ровно заданное число заказов на категорию.
- Подзапрос с `ORDER BY random() LIMIT 1` выбирает случайный товар внутри категории.
- `unit_price` берётся из `products` в момент вставки.
- `picked` и `categories` помечены `MATERIALIZED`, чтобы случайный выбор не пересчитывался повторно.
- `INSERT ... SELECT` вставляет все 200 строк одной командой.

---

## 3. Обучающий скрипт

Полный скрипт: `sqlite3/orders_training.sql`.

Все изменяющие операции находятся внутри транзакции:

```sql
BEGIN;
-- INSERT / UPDATE / DELETE
ROLLBACK;
```

В конце стоит `ROLLBACK`, поэтому после запуска база остаётся в исходном состоянии: 200 заказов и прежние цены. Если нужно сохранить изменения, замените `ROLLBACK` на `COMMIT`.

> В DBeaver включите Auto-commit или убедитесь, что нет открытой транзакции. Иначе `BEGIN` может выдать `cannot start a transaction within a transaction`. В этом случае выполните `ROLLBACK;` и запустите скрипт снова.

---

## 4. Базовые операции

### 4.1. Три ручных `INSERT`

Ручная вставка — это `INSERT ... VALUES`, где значения перечислены явно.

```sql
-- №1
INSERT INTO orders (
    order_number, product_id, quantity, customer_name,
    status, unit_price, created_at
)
VALUES (
    'TEST-001',
    7,
    1,
    'Тестовый клиент 1',
    'new',
    (SELECT price FROM products WHERE id = 7),
    datetime('now', '-1 day')
);
```

```sql
-- №2
INSERT INTO orders (
    order_number, product_id, quantity, customer_name,
    status, unit_price, created_at
)
VALUES (
    'TEST-002',
    100,
    2,
    'Тестовый клиент 2',
    'paid',
    (SELECT price FROM products WHERE id = 100),
    datetime('now', '-2 days')
);
```

```sql
-- №3
INSERT INTO orders (
    order_number, product_id, quantity, customer_name,
    status, unit_price, created_at
)
VALUES (
    'TEST-003',
    250,
    3,
    'Тестовый клиент 3',
    'shipped',
    (SELECT price FROM products WHERE id = 250),
    datetime('now', '-3 days')
);
```

Разбор:

- Список колонок после `INSERT INTO orders (...)` задаёт, что именно заполняем.
- `VALUES (...)` — одна строка значений в том же порядке.
- Скалярный подзапрос `(SELECT price FROM products WHERE id = 7)` возвращает одно значение — цену товара. Это лучше, чем вручную копировать число: цена всегда актуальна на момент вставки.
- Строковые значения заключаются в одинарные кавычки.
- `datetime('now', '-1 day')` возвращает вчерашнюю дату.
- `id` не указываем: `INTEGER PRIMARY KEY` назначит его автоматически.
- `changes()` после каждого `INSERT` возвращает `1` — вставлена одна строка.

### 4.2. Массовая вставка `INSERT ... SELECT`

```sql
WITH RECURSIVE numbers(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1
    FROM numbers
    WHERE n < 5
)
INSERT INTO orders (
    order_number, product_id, quantity, customer_name,
    status, unit_price, created_at
)
SELECT
    'TEST-BULK-' || printf('%02d', n.n),
    p.id,
    1 + (n.n % 3),
    'Тестовый клиент ' || n.n,
    'new',
    p.price,
    datetime('now', '-' || n.n || ' days')
FROM numbers AS n
JOIN products AS p
    ON p.id = 100 + n.n;
```

- CTE `numbers` создаёт `1…5`.
- `JOIN products ON p.id = 100 + n.n` берёт товары с `id` 101–105.
- `SELECT` возвращает 5 строк, и все они вставляются одним `INSERT`.
- `changes()` вернёт `5`.

Этот приём используется, когда данные нужно получить из другой таблицы или сгенерировать, а не перечислять вручную.

### 4.3. Три `UPDATE` с обязательным `WHERE`

`UPDATE` без `WHERE` изменит **все** строки таблицы. Поэтому `WHERE` здесь не формальность, а защита от массовой ошибки.

#### UPDATE №1 — скидка на категорию

```sql
UPDATE products
SET price = ROUND(price * 0.90, 2)
WHERE category = 'Электроника'
  AND price > 1000;
```

- `SET price = ...` — новое значение цены.
- `ROUND(price * 0.90, 2)` — минус 10%, округление до копеек.
- `WHERE category = 'Электроника'` ограничивает категорией.
- `AND price > 1000` не даёт применить скидку к дешёвым товарам.

В текущей базе изменяется около 118 строк (точное число зависит от случайных цен). `SELECT changes();` покажет фактическое количество.

#### UPDATE №2 — изменение цены по артикулу

```sql
UPDATE products
SET price = ROUND(price * 1.05, 2)
WHERE sku LIKE 'SKU-00007-%';
```

- `WHERE sku LIKE ...` выбирает конкретный товар по артикулу.
- `LIKE` с `%` допускает любые символы после указанного префикса.
- Так как `sku` уникален, изменится одна строка.
- `changes()` вернёт `1`.

#### UPDATE №3 — изменение статуса заказа

```sql
UPDATE orders
SET status = 'shipped',
    customer_name = 'Тестовый клиент 1 (обновлён)'
WHERE order_number = 'TEST-001'
  AND status = 'new';
```

- Можно менять несколько колонок через запятую.
- `WHERE order_number = ...` точно указывает заказ.
- `AND status = 'new'` делает операцию идемпотентной: повторный запуск не изменит уже отправленный заказ.
- `changes()` вернёт `1`.

### 4.4. Один `DELETE` с безопасным `WHERE`

```sql
DELETE FROM orders
WHERE order_number LIKE 'TEST-%';
```

- Удаляются только тестовые записи: `TEST-001`, `TEST-002`, `TEST-003` и `TEST-BULK-01 … TEST-BULK-05`.
- Остальные 200 заказов не затрагиваются.
- `changes()` вернёт `8`.

Почему не `DELETE FROM orders;`? Такая команда удалила бы **все** заказы. В учебных примерах всегда сначала проверяйте условие через `SELECT`:

```sql
SELECT * FROM orders WHERE order_number LIKE 'TEST-%';
```

Убедились, что там только тестовые строки, — тогда удаляйте.

---

## 5. Чтение и анализ

### 5.1. `WHERE` + `ORDER BY` + `LIMIT`: топ-10 по цене

```sql
SELECT
    id,
    sku,
    name,
    category,
    price
FROM products
WHERE price > 1000
ORDER BY price DESC
LIMIT 10;
```

- `WHERE price > 1000` оставляет только товары дороже 1000.
- `ORDER BY price DESC` сортирует по убыванию цены.
- `LIMIT 10` берёт первые 10 строк.

Порядок выполнения логически такой: `FROM` → `WHERE` → `SELECT` → `ORDER BY` → `LIMIT`.

### 5.2. Топ-10 заказов по сумме

```sql
SELECT
    o.order_number,
    p.name AS product_name,
    o.quantity,
    o.unit_price,
    ROUND(o.quantity * o.unit_price, 2) AS order_total
FROM orders AS o
JOIN products AS p
    ON p.id = o.product_id
WHERE o.status <> 'cancelled'
ORDER BY order_total DESC
LIMIT 10;
```

- `o` и `p` — псевдонимы таблиц.
- `o.quantity * o.unit_price` — сумма заказа.
- `AS order_total` — псевдоним вычисляемой колонки, по нему можно сортировать.
- `WHERE o.status <> 'cancelled'` исключает отменённые заказы.
- `ORDER BY order_total DESC` — от большей суммы к меньшей.

### 5.3. Агрегация с `GROUP BY` и `HAVING`

```sql
SELECT
    category,
    COUNT(*)             AS products_count,
    ROUND(AVG(price), 2) AS avg_price
FROM products
GROUP BY category
HAVING COUNT(*) > 5
ORDER BY avg_price DESC;
```

- `GROUP BY category` собирает товары в группы по категориям.
- `COUNT(*)` считает количество товаров в каждой группе.
- `AVG(price)` считает среднюю цену внутри группы.
- `HAVING COUNT(*) > 5` фильтрует **группы** после агрегации.
- `ORDER BY avg_price DESC` сортирует группы по средней цене.

Разница `WHERE` и `HAVING`:

| Оператор | Когда применяется | Что фильтрует |
|---|---|---|
| `WHERE` | до `GROUP BY` | отдельные строки |
| `HAVING` | после `GROUP BY` | готовые группы |

В текущей базе во всех 8 категориях больше 5 товаров, поэтому `HAVING` оставит все 8 строк. Чтобы увидеть эффект, можно заменить условие на `HAVING COUNT(*) > 120` — останутся только крупные категории.

### 5.4. `LIKE` и `UPPER`: поиск по шаблону

```sql
SELECT
    id,
    sku,
    name,
    category
FROM products
WHERE UPPER(sku) LIKE 'SKU-0000%'
ORDER BY sku
LIMIT 15;
```

- `UPPER(sku)` приводит артикул к верхнему регистру.
- `LIKE 'SKU-0000%'` ищет строки, начинающиеся с `SKU-0000`.
- `%` — любое количество любых символов.
- `_` — ровно один любой символ.

Пример вернёт артикулы `SKU-00001…SKU-00009` (9 строк).

Важное ограничение SQLite: встроенная функция `UPPER()` работает только с латиницей. Для кириллицы она не изменит регистр. Поэтому пример построен на `sku`, где только латинские буквы и цифры. Для регистронезависимого поиска по русским названиям нужен ICU, расширение или отдельное нормализованное поле.

### 5.5. `JOIN`: заказы с названием товара

```sql
SELECT
    o.order_number,
    o.created_at,
    p.name     AS product_name,
    p.category,
    o.quantity,
    o.unit_price,
    ROUND(o.quantity * o.unit_price, 2) AS order_total,
    o.status
FROM orders AS o
JOIN products AS p
    ON p.id = o.product_id
WHERE o.status IN ('paid', 'shipped')
ORDER BY o.created_at DESC
LIMIT 20;
```

- `JOIN` соединяет заказ с товаром по `product_id`.
- `ON p.id = o.product_id` — условие соединения.
- `IN ('paid', 'shipped')` — один из вариантов вместо цепочки `OR`.
- В результате у каждого заказа есть название товара и категория, которых нет в самой таблице `orders`.

### 5.6. `JOIN` + `GROUP BY`: сводка по категориям

```sql
SELECT
    p.category,
    COUNT(*)                                 AS orders_count,
    SUM(o.quantity)                          AS items_count,
    ROUND(SUM(o.quantity * o.unit_price), 2) AS revenue
FROM orders AS o
JOIN products AS p
    ON p.id = o.product_id
GROUP BY p.category
ORDER BY revenue DESC;
```

- `COUNT(*)` — количество заказов в категории.
- `SUM(o.quantity)` — сколько всего единиц товара заказано.
- `SUM(o.quantity * o.unit_price)` — выручка по категории.
- `GROUP BY p.category` группирует уже соединённые строки.
- `ORDER BY revenue DESC` показывает самые доходные категории сверху.

Это и есть «сводная выборка заказов с названием товара и суммой по категориям»: детализация — в запросе 5.5, итоги — здесь.

### 5.7. Проверка распределения заказов

```sql
SELECT
    p.category,
    COUNT(*) AS orders_count,
    MIN(o.created_at) AS first_order,
    MAX(o.created_at) AS last_order
FROM orders AS o
JOIN products AS p
    ON p.id = o.product_id
GROUP BY p.category
ORDER BY orders_count DESC;
```

Запрос показывает, что в каждой категории от 18 до 35 заказов, то есть требование «10–50» выполнено.

---

## 6. Безопасность: SQL-инъекция и параметризация

### 6.1. Небезопасный вариант

```python
import sqlite3

user_input = "' OR '1'='1"

# ПЛОХО: значение склеено с SQL-кодом
sql = f"SELECT COUNT(*) FROM products WHERE sku = '{user_input}'"
cursor.execute(sql)
```

При таком коде в базу уходит:

```sql
SELECT COUNT(*) FROM products WHERE sku = '' OR '1'='1'
```

Условие `OR '1'='1'` всегда истинно, поэтому запрос вернёт **все 1000 товаров** вместо одного. Это утечка данных.

Риск гораздо шире:

- можно обойти условие авторизации;
- можно прочитать чужие данные;
- в зависимости от прав и способа выполнения — изменить или удалить данные;
- `executescript()` с пользовательским вводом особенно опасен, потому что позволяет выполнить несколько инструкций.

### 6.2. Правильный параметризованный вариант

```python
import sqlite3

user_input = "' OR '1'='1"

# ХОРОШО: значение передаётся отдельно, через placeholder ?
sql = "SELECT COUNT(*) FROM products WHERE sku = ?"
cursor.execute(sql, (user_input,))
```

Что изменилось:

- В SQL остаётся только `?` — место для значения.
- Значение передаётся вторым аргументом — кортежем.
- Драйвер сам экранирует и подставляет значение как **данные**, а не как часть SQL-кода.
- Для двух параметров: `WHERE status = ? AND product_id = ?`, кортеж `(status, product_id)`.
- Для именованных параметров: `WHERE status = :status`, словарь `{"status": status}`.

Результат: небезопасный запрос вернул 1000 строк, безопасный — 0 строк, потому что артикула с таким именем нет. Инъекция не сработала.

Запустить демонстрацию:

```bash
python sqlite3/security_demo.py
```

Ожидаемый вывод:

```text
1. НЕБЕЗОПАСНО ...
Найдено строк: 1000

2. БЕЗОПАСНО ...
Найдено строк: 0
```

> Параметризовать можно только **значения**. Имена таблиц и колонок через `?` не передаются. Если имя таблицы или колонки приходит от пользователя, его нужно сверять с белым списком допустимых значений.

---

## 7. Итоговая проверка

```sql
-- 1. Всего заказов
SELECT COUNT(*) AS total_orders FROM orders;
-- 200

-- 2. Заказов по категориям (все значения должны быть 10–50)
SELECT p.category, COUNT(*) AS orders_count
FROM orders AS o
JOIN products AS p ON p.id = o.product_id
GROUP BY p.category
ORDER BY p.category;

-- 3. Нет ли заказов без товара
SELECT COUNT(*) AS orphans
FROM orders AS o
LEFT JOIN products AS p ON p.id = o.product_id
WHERE p.id IS NULL;
-- 0

-- 4. Целостность базы
PRAGMA integrity_check;
-- ok

-- 5. Внешние ключи
PRAGMA foreign_key_check;
-- пусто
```

---

## 8. Полезные замечания

1. **`unit_price` — снимок цены.** Изменение `products.price` не меняет уже созданные заказы. Для истории продаж это правильно.
2. **`PRAGMA foreign_keys = ON` действует на соединение.** В SQLite внешние ключи по умолчанию выключены; включайте их в каждом подключении, где нужна проверка ссылок.
3. **`UPDATE`/`DELETE` без `WHERE`.** Главная ошибка новичка. Сначала выполните такой же `SELECT` с тем же `WHERE`, посмотрите на строки, затем меняйте данные.
4. **Транзакция.** `BEGIN` + `ROLLBACK` позволяют безопасно экспериментировать. `COMMIT` сохраняет изменения.
5. **`LIKE` и регистр.** Для ASCII `LIKE` обычно регистронезависим, для кириллицы — нет. `UPPER()` в SQLite тоже работает только с ASCII.
6. **Индексы.** Они ускоряют чтение, но не бесплатны: занимают диск и замедляют вставку.
7. **Повторный запуск.** `orders_seed.sql` удаляет и заново создаёт только `orders`; таблица `products` не затрагивается. Все 200 заказов будут сгенерированы заново с другими случайными данными.
