"""
Демонстрация SQL-инъекции и безопасной параметризации для sqlite3.

Запуск:
    python sqlite3/security_demo.py

База открывается только для чтения (mode=ro), чтобы пример был безопасным.
"""

import sqlite3
from pathlib import Path

DB = Path(__file__).resolve().parent / "shop.db"

# Вредоносная строка, которую как будто ввёл пользователь в поле «Артикул».
user_input = "' OR '1'='1"

conn = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
cur = conn.cursor()

print("=" * 70)
print("1. НЕБЕЗОПАСНО: строка склеена с SQL через f-string")
print("=" * 70)

unsafe_sql = f"SELECT COUNT(*) FROM products WHERE sku = '{user_input}'"
print("SQL:", unsafe_sql)
print("Найдено строк:", cur.execute(unsafe_sql).fetchone()[0])
print("Риск: условие превратилось в sku = '' OR '1'='1' — вернулись ВСЕ товары.")

print()
print("=" * 70)
print("2. БЕЗОПАСНО: параметризованный запрос с placeholder ?")
print("=" * 70)

safe_sql = "SELECT COUNT(*) FROM products WHERE sku = ?"
print("SQL:", safe_sql)
print("Параметр:", (user_input,))
print("Найдено строк:", cur.execute(safe_sql, (user_input,)).fetchone()[0])
print("Риск: значение передано отдельно от SQL и воспринимается как строка, а не как код.")

conn.close()
