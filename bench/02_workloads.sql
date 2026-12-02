-- Cargas de consulta (Etapa II), reproducibles con setseed(0.42).
-- Uso: psql -v n=100000 -v ds=d1|d2|d3 -f bench/02_workloads.sql   (despues de 01_generate_data.sql)
--   W1  10 000 claves existentes.            W2  10 000 claves ausentes.
--   W3  inserciones del 10 % de N.           W4  1 000 consultas de rango (selectividad ~0,1 % del dominio).
--   W1z 10 000 consultas con distribucion Zipf (s = 1) sobre las claves de D (solo se usa en D3).
\set ON_ERROR_STOP on
SELECT (:'ds' = 'd1') AS is_d1 \gset
SELECT setseed(0.42);

DROP TABLE IF EXISTS w1, w2, w3, w4, w1z;

CREATE TABLE w1 AS SELECT k FROM d ORDER BY random() LIMIT 10000;

\if :is_d1
-- D1: ausentes en (N, 2N]; inserciones ordenadas N+1..N+N/10; rangos de ancho N/1000.
CREATE TABLE w2 AS
SELECT k FROM (
    SELECT DISTINCT (:n + 1 + floor(random() * :n))::int4 AS k
    FROM generate_series(1, 20000)
) s
LIMIT 10000;

CREATE TABLE w3 AS SELECT (:n + g)::int4 AS k FROM generate_series(1, :n / 10) AS g;

CREATE TABLE w4 AS
SELECT lo, lo + (:n / 1000) AS hi
FROM (SELECT (1 + floor(random() * (:n - :n / 1000)))::int4 AS lo FROM generate_series(1, 1000)) s;
\else
-- D2/D3: ausentes e inserciones aleatorias en 1..10 000 000; rangos de ancho 10 000.
CREATE TABLE w2 AS
SELECT k FROM (
    SELECT DISTINCT (1 + floor(random() * 10000000))::int4 AS k
    FROM generate_series(1, 40000)
) s
WHERE NOT EXISTS (SELECT 1 FROM d WHERE d.k = s.k)
LIMIT 10000;

CREATE TABLE w3 AS
SELECT k FROM (
    SELECT DISTINCT (1 + floor(random() * 10000000))::int4 AS k
    FROM generate_series(1, (:n / 10) * 2)
) s
WHERE NOT EXISTS (SELECT 1 FROM d WHERE d.k = s.k)
LIMIT (:n / 10);

CREATE TABLE w4 AS
SELECT lo, lo + 10000 AS hi
FROM (SELECT (1 + floor(random() * (10000000 - 10000)))::int4 AS lo FROM generate_series(1, 1000)) s;
\endif

-- W1z: rango (rank) Zipf s = 1 por transformada inversa: rank = floor(N^u), u ~ U(0,1).
CREATE TEMP TABLE ranked AS SELECT k, row_number() OVER (ORDER BY random()) AS r FROM d;
CREATE TABLE w1z AS
SELECT r.k
FROM (SELECT LEAST(GREATEST(floor(exp(random() * ln(:n::float8)))::int, 1), :n) AS rk
      FROM generate_series(1, 10000)) z
JOIN ranked r ON r.r = z.rk
ORDER BY random();

ANALYZE w1; ANALYZE w2; ANALYZE w3; ANALYZE w4; ANALYZE w1z;
SELECT (SELECT count(*) FROM w1) AS w1, (SELECT count(*) FROM w2) AS w2, (SELECT count(*) FROM w3) AS w3,
       (SELECT count(*) FROM w4) AS w4, (SELECT count(*) FROM w1z) AS w1z, (SELECT count(DISTINCT k) FROM w1z) AS w1z_distintas;
