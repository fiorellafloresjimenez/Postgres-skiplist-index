CREATE EXTENSION pg_skiplist;

SELECT skiplist_init();
SELECT skiplist_count();

SELECT skiplist_insert(5, 50);
SELECT skiplist_insert(1, 10);
SELECT skiplist_insert(9, 90);
SELECT skiplist_insert(5, 55);   -- duplicada: reemplaza el valor

SELECT skiplist_search(5);       -- 55
SELECT skiplist_search(1);       -- 10
SELECT skiplist_search(7);       -- NULL (ausente)
SELECT skiplist_count();         -- 3
SELECT skiplist_check();

SELECT count(skiplist_insert(g, g * 2)) FROM generate_series(100, 2099) g;
SELECT skiplist_count();         -- 2003
SELECT skiplist_check();
SELECT skiplist_search(2099);

SELECT skiplist_init();          -- reinicializa sin fugas
SELECT skiplist_count();         -- 0
SELECT skiplist_search(5);       -- NULL

-- Etapa II: rango y memoria
SELECT skiplist_init();
SELECT count(skiplist_insert(g, g)) FROM generate_series(10, 1000, 10) g;   -- 100 claves: 10,20,...,1000
SELECT skiplist_range_count(10, 1000);    -- 100
SELECT skiplist_range_count(15, 45);      -- 20,30,40 -> 3
SELECT skiplist_range_count(11, 19);      -- 0 (entre claves)
SELECT skiplist_range_count(-5, 5);       -- 0 (antes de la primera)
SELECT skiplist_range_count(2000, 3000);  -- 0 (despues de la ultima)
SELECT skiplist_range_count(100, 10);     -- 0 (lo > hi)
SELECT skiplist_range_count(10, 10);      -- 1 (rango de un punto)
SELECT skiplist_bytes() > 0;
SELECT skiplist_check();

-- Etapa II: rango que devuelve filas
SELECT * FROM skiplist_range(15, 45);                 -- (20,20) (30,30) (40,40)
SELECT count(*) FROM skiplist_range(10, 1000);        -- 100
SELECT count(*) FROM skiplist_range(11, 19);          -- 0
SELECT count(*) FROM skiplist_range(100, 10);         -- 0 (lo > hi)
SELECT count(*) FROM skiplist_range(2000, 3000);      -- 0
SELECT * FROM skiplist_range(10, 10);                 -- (10,10)
SELECT sum(r.n) = skiplist_range_count(100, 500) AS coincide_con_conteo
FROM (SELECT count(*) AS n FROM skiplist_range(100, 500)) r;
SELECT count(*) FROM generate_series(1, 3) q, LATERAL skiplist_range(q * 100, q * 100 + 99);   -- 3 llamadas con 10 filas cada una
