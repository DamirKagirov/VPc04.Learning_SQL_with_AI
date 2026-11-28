-- ============================================================
--  Учебная база данных SQLite3 «Магазин товаров»
--  Файл БД: sqlite3/shop.db
--  Скрипт: создаёт таблицу products и вставляет 1000 строк
-- ============================================================

DROP TABLE IF EXISTS products;

CREATE TABLE products (
    id          INTEGER PRIMARY KEY,
    sku         TEXT    NOT NULL UNIQUE,
    name        TEXT    NOT NULL,
    category    TEXT    NOT NULL,
    description TEXT,
    price       REAL    NOT NULL CHECK (price > 0),
    stock       INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0),
    created_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

BEGIN;

WITH RECURSIVE
numbers(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1
    FROM numbers
    WHERE n < 1000
),
catalog(id, category, product) AS MATERIALIZED (
    VALUES
        ( 0, 'Электроника', 'Смартфон'),
        ( 1, 'Электроника', 'Ноутбук'),
        ( 2, 'Электроника', 'Наушники'),
        ( 3, 'Электроника', 'Планшет'),
        ( 4, 'Одежда',      'Футболка'),
        ( 5, 'Одежда',      'Куртка'),
        ( 6, 'Одежда',      'Джинсы'),
        ( 7, 'Одежда',      'Свитер'),
        ( 8, 'Дом и сад',   'Настольная лампа'),
        ( 9, 'Дом и сад',   'Кресло'),
        (10, 'Дом и сад',   'Чайник'),
        (11, 'Дом и сад',   'Цветочный горшок'),
        (12, 'Книги',       'Роман'),
        (13, 'Книги',       'Учебник'),
        (14, 'Книги',       'Сборник рассказов'),
        (15, 'Книги',       'Энциклопедия'),
        (16, 'Спорт',       'Гантель'),
        (17, 'Спорт',       'Коврик для йоги'),
        (18, 'Спорт',       'Скакалка'),
        (19, 'Спорт',       'Бутылка для воды'),
        (20, 'Красота',     'Крем для лица'),
        (21, 'Красота',     'Шампунь'),
        (22, 'Красота',     'Помада'),
        (23, 'Красота',     'Парфюм'),
        (24, 'Игрушки',     'Конструктор'),
        (25, 'Игрушки',     'Пазл'),
        (26, 'Игрушки',     'Мягкая игрушка'),
        (27, 'Игрушки',     'Настольная игра'),
        (28, 'Продукты',    'Чай'),
        (29, 'Продукты',    'Кофе'),
        (30, 'Продукты',    'Шоколад'),
        (31, 'Продукты',    'Мёд')
),
picked AS MATERIALIZED (
    SELECT
        n,
        abs(random() % 32) AS product_id
    FROM numbers
)
INSERT INTO products (sku, name, category, description, price, stock, created_at)
SELECT
    'SKU-' || printf('%05d', p.n) || '-' || upper(hex(randomblob(3))) AS sku,
    c.product || ' ' ||
        substr('ABCDEFGH', 1 + abs(random() % 8), 1) ||
        (10 + abs(random() % 90)) AS name,
    c.category AS category,
    'Товар «' || c.product || '» из категории «' || c.category || '». ' ||
    CASE abs(random() % 4)
        WHEN 0 THEN 'Практичный выбор для повседневного использования.'
        WHEN 1 THEN 'Хорошее сочетание цены и качества.'
        WHEN 2 THEN 'Популярная модель этого сезона.'
        ELSE 'Подходит для себя и в качестве подарка.'
    END ||
    ' Гарантия: ' || (6 + abs(random() % 19)) || ' мес.' AS description,
    round(99.99 + abs(random() % 990000) / 100.0, 2) AS price,
    abs(random() % 500) AS stock,
    datetime('now', '-' || abs(random() % 365) || ' days') AS created_at
FROM picked AS p
JOIN catalog AS c
    ON c.id = p.product_id
ORDER BY p.n;

COMMIT;
