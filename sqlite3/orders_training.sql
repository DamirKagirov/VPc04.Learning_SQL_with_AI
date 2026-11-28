-- ============================================================
--  Обучающий скрипт: таблица orders
--  База: sqlite3/shop.db
--  Перед запуском должны существовать products и orders
--  (orders создаётся скриптом orders_seed.sql)
--
--  ВАЖНО:
--  Все изменяющие операции (INSERT/UPDATE/DELETE) выполняются
--  внутри транзакции и в конце откатываются командой ROLLBACK.
--  Так учебная база остаётся в исходном состоянии: 200 заказов.
-- ============================================================

PRAGMA foreign_keys = ON;

BEGIN;

-- ============================================================
--  ЧАСТЬ 1. INSERT
-- ============================================================

-- 1.1. Ручная вставка №1: один заказ на товар с id = 7.
-- Цена берётся из products подзапросом, чтобы не вводить её вручную.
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
SELECT changes() AS inserted_manual_1;   -- 1

-- 1.2. Ручная вставка №2.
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
SELECT changes() AS inserted_manual_2;   -- 1

-- 1.3. Ручная вставка №3.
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
SELECT changes() AS inserted_manual_3;   -- 1

-- 1.4. Массовая вставка: 5 заказов одним INSERT ... SELECT.
-- Рекурсивный CTE создаёт числа 1..5, JOIN выбирает товары 101..105.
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
SELECT changes() AS inserted_bulk;       -- 5

-- ============================================================
--  ЧАСТЬ 2. UPDATE (во всех запросах есть WHERE)
-- ============================================================

-- 2.1. Скидка 10% на всю категорию «Электроника»,
-- но только для товаров дороже 1000.
UPDATE products
SET price = ROUND(price * 0.90, 2)
WHERE category = 'Электроника'
  AND price > 1000;
SELECT changes() AS updated_electronics;

-- 2.2. Изменение цены конкретного товара по артикулу.
UPDATE products
SET price = ROUND(price * 1.05, 2)
WHERE sku LIKE 'SKU-00007-%';
SELECT changes() AS updated_by_sku;      -- 1

-- 2.3. Изменение статуса конкретного тестового заказа.
UPDATE orders
SET status = 'shipped',
    customer_name = 'Тестовый клиент 1 (обновлён)'
WHERE order_number = 'TEST-001'
  AND status = 'new';
SELECT changes() AS updated_test_order;  -- 1

-- ============================================================
--  ЧАСТЬ 3. DELETE (безопасный WHERE)
-- ============================================================

-- Удаляем только тестовые записи: TEST-001, TEST-002, TEST-003
-- и TEST-BULK-01 ... TEST-BULK-05. Остальные 200 заказов не трогаем.
DELETE FROM orders
WHERE order_number LIKE 'TEST-%';
SELECT changes() AS deleted_test_orders; -- 8

-- Проверка после удаления:
SELECT COUNT(*) AS total_orders_after_cleanup FROM orders;  -- 200
SELECT COUNT(*) AS test_orders_left
FROM orders
WHERE order_number LIKE 'TEST-%';                           -- 0

-- ============================================================
--  ОТКАТ: возвращаем базу к состоянию до начала скрипта
--  (200 заказов, исходные цены товаров).
--  Если хотите сохранить изменения, замените ROLLBACK на COMMIT.
-- ============================================================
ROLLBACK;

-- ============================================================
--  ЧАСТЬ 4. ЧТЕНИЕ И АНАЛИЗ (только SELECT)
-- ============================================================

-- 4.1. WHERE + ORDER BY + LIMIT: топ-10 товаров по цене.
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

-- 4.2. Топ-10 заказов по сумме (JOIN + вычисляемое поле).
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

-- 4.3. Агрегация: количество и средняя цена товаров по категориям.
SELECT
    category,
    COUNT(*)             AS products_count,
    ROUND(AVG(price), 2) AS avg_price
FROM products
GROUP BY category
HAVING COUNT(*) > 5
ORDER BY avg_price DESC;

-- 4.4. LIKE + UPPER: поиск по шаблону без учёта регистра.
-- SKU состоит из латинских букв и цифр, поэтому UPPER() работает.
SELECT
    id,
    sku,
    name,
    category
FROM products
WHERE UPPER(sku) LIKE 'SKU-0000%'
ORDER BY sku
LIMIT 15;

-- 4.5. JOIN: подробная выборка заказов с названием товара.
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

-- 4.6. JOIN + GROUP BY: сводка по категориям.
SELECT
    p.category,
    COUNT(*)                                  AS orders_count,
    SUM(o.quantity)                           AS items_count,
    ROUND(SUM(o.quantity * o.unit_price), 2)  AS revenue
FROM orders AS o
JOIN products AS p
    ON p.id = o.product_id
GROUP BY p.category
ORDER BY revenue DESC;

-- 4.7. Проверка распределения заказов по категориям (10–50).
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
