-- ============================================================
--  Учебная БД SQLite3 «Магазин товаров»
--  Таблица orders: создание и заполнение 200 заказами
--  Распределение: 18–35 заказов на каждую из 8 категорий
--  Файл БД: sqlite3/shop.db
-- ============================================================

PRAGMA foreign_keys = ON;

DROP TABLE IF EXISTS orders;

CREATE TABLE orders (
    id            INTEGER PRIMARY KEY,
    order_number  TEXT    NOT NULL UNIQUE,
    product_id    INTEGER NOT NULL REFERENCES products(id),
    quantity      INTEGER NOT NULL CHECK (quantity > 0),
    customer_name TEXT    NOT NULL,
    status        TEXT    NOT NULL DEFAULT 'new'
                          CHECK (status IN ('new', 'paid', 'shipped', 'cancelled')),
    unit_price    REAL    NOT NULL CHECK (unit_price > 0),
    created_at    TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_orders_product_id ON orders(product_id);
CREATE INDEX idx_orders_created_at ON orders(created_at);
CREATE INDEX idx_orders_status     ON orders(status);

BEGIN;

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
    SELECT
        n.n,
        c.category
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
    order_number,
    product_id,
    quantity,
    customer_name,
    status,
    unit_price,
    created_at
)
SELECT
    'ORD-2026-' || printf('%04d', x.n) AS order_number,
    x.product_id,
    1 + abs(random() % 5) AS quantity,
    CASE abs(random() % 10)
        WHEN 0 THEN 'Анна Смирнова'
        WHEN 1 THEN 'Иван Петров'
        WHEN 2 THEN 'Мария Кузнецова'
        WHEN 3 THEN 'Алексей Соколов'
        WHEN 4 THEN 'Елена Попова'
        WHEN 5 THEN 'Дмитрий Лебедев'
        WHEN 6 THEN 'Ольга Новикова'
        WHEN 7 THEN 'Сергей Морозов'
        WHEN 8 THEN 'Татьяна Волкова'
        ELSE 'Павел Егоров'
    END AS customer_name,
    CASE abs(random() % 4)
        WHEN 0 THEN 'new'
        WHEN 1 THEN 'paid'
        WHEN 2 THEN 'shipped'
        ELSE 'cancelled'
    END AS status,
    p.price AS unit_price,
    datetime('now', '-' || abs(random() % 180) || ' days') AS created_at
FROM picked AS x
JOIN products AS p
    ON p.id = x.product_id
ORDER BY x.n;

COMMIT;

-- Проверка после заполнения:
-- SELECT COUNT(*) AS total_orders FROM orders;
-- SELECT p.category, COUNT(*) AS orders_count
-- FROM orders AS o
-- JOIN products AS p ON p.id = o.product_id
-- GROUP BY p.category
-- ORDER BY p.category;
