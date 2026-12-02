-- Datos comunes (Etapa II). Uso: psql -v n=100000 -v ds=d1|d2|d3 -f bench/01_generate_data.sql
--   D1: enteros secuenciales 1..N (claves unicas).
--   D2: enteros unicos aleatorios en 1..10 000 000, semilla setseed(0.42).
--   D3: mismos datos que D2 (la diferencia es la carga de consultas, ver 02_workloads.sql).
\set ON_ERROR_STOP on
SELECT (:'ds' = 'd1') AS is_d1 \gset
SELECT setseed(0.42);

DROP TABLE IF EXISTS d, d_noidx, d_btree;

\if :is_d1
CREATE TABLE d AS SELECT g::int4 AS k FROM generate_series(1, :n) AS g;
\else
-- Muestra sin reemplazo => claves unicas.
CREATE TABLE d AS
SELECT k::int4 AS k
FROM generate_series(1, 10000000) AS k
ORDER BY random()
LIMIT :n;
\endif

-- Variante 1: sin indice. Variante 2: B-tree (el indice se crea y mide en run_experiment.sh).
-- Variante 3: skip list (se carga en la sesion que la usa).
CREATE TABLE d_noidx AS SELECT k FROM d;
CREATE TABLE d_btree AS SELECT k FROM d;
ANALYZE d; ANALYZE d_noidx; ANALYZE d_btree;
