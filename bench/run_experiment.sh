#!/usr/bin/env bash
# Uso: bench/run_experiment.sh [DS=d2] [N=100000] [REPS=5] [DB=postgres]
#   DS = d1 (secuencial) | d2 (aleatorio) | d3 (aleatorio con consultas Zipf)
# Variable opcional: NOIDX_KEYS (por defecto 1000) = claves de W1/W2/W1z que se miden SIN indice
# (subconjunto de las mismas 10 000, porque cada clave exige un escaneo completo de la tabla).
# Instrumento de busqueda/insercion/rango: EXPLAIN (ANALYZE, TIMING OFF) -> "Execution Time".
# Instrumento de construccion: clock_timestamp() alrededor de CREATE INDEX / carga de la skip list.
# Repeticion 0 = calentamiento (se descarta).
# VAC=1 (por defecto): tras crear el indice B-tree se ejecuta VACUUM (ANALYZE), como haria autovacuum en una tabla real.
#   Sin VACUUM no existe el mapa de visibilidad y los Index Only Scan hacen una lectura de heap por fila (Heap Fetches),
#   lo que penaliza al B-tree frente a una estructura en memoria que no comprueba visibilidad. VAC=0 reproduce ese estado.
set -euo pipefail
DS=${1:-d2}; N=${2:-100000}; REPS=${3:-5}; DB=${4:-postgres}
NOIDX_KEYS=${NOIDX_KEYS:-1000}
VAC=${VAC:-1}
cd "$(dirname "$0")/.."
OUT=results; mkdir -p "$OUT"
P="psql -X -q -At -F, -d $DB -v ON_ERROR_STOP=1 -v n=$N -v ds=$DS"
TAG="${DS}_N${N}"

$P -c "CREATE EXTENSION IF NOT EXISTS pg_skiplist;"
$P -f bench/01_generate_data.sql >/dev/null
$P -f bench/02_workloads.sql >/dev/null

# ---------- 1) Construccion y tamano ----------
MET="$OUT/metrics_${TAG}.csv"; echo "variant,metric,rep,value" > "$MET"
build_sql() {
  echo "\\set ON_ERROR_STOP on"
  for ((r=0; r<=REPS; r++)); do
    echo "DROP INDEX IF EXISTS d_btree_k_idx;"
    echo "SELECT clock_timestamp() AS t0 \\gset"
    echo "CREATE UNIQUE INDEX d_btree_k_idx ON d_btree (k);"
    echo "SELECT 'btree','build_ms',$r, round((extract(epoch FROM clock_timestamp() - :'t0') * 1000)::numeric, 3);"
  done
  if [ "$VAC" = 1 ]; then
    echo "SELECT clock_timestamp() AS t0 \\gset"
    echo "VACUUM (ANALYZE) d_btree;"
    echo "SELECT 'btree','vacuum_ms',0, round((extract(epoch FROM clock_timestamp() - :'t0') * 1000)::numeric, 3);"
  fi
  echo "SELECT 'btree','index_bytes',0, pg_relation_size('d_btree_k_idx');"
  echo "SELECT 'table','heap_bytes',0, pg_relation_size('d_btree');"
  for ((r=0; r<=REPS; r++)); do
    echo "SELECT skiplist_init();" 
    echo "SELECT clock_timestamp() AS t0 \\gset"
    echo "SELECT count(skiplist_insert(k, k)) FROM d_btree;"
    echo "SELECT 'skiplist','build_ms',$r, round((extract(epoch FROM clock_timestamp() - :'t0') * 1000)::numeric, 3);"
  done
  echo "SELECT 'skiplist','index_bytes',0, skiplist_bytes();"
  echo "ANALYZE d_btree;"
}
build_sql | $P -f - | grep -E '^(btree|table|skiplist),(build_ms|vacuum_ms|index_bytes|heap_bytes)' >> "$MET"

# ---------- 2) Busqueda, rango e insercion ----------
GUC="SET enable_hashjoin=off; SET enable_mergejoin=off; SET enable_material=off; SET enable_memoize=off;"
QS() { echo "EXPLAIN (ANALYZE, TIMING OFF) SELECT count(*) FROM (SELECT k FROM $1 LIMIT $3) q, LATERAL (SELECT 1 FROM $2 t WHERE t.k = q.k) s;"; }
Q4() { echo "EXPLAIN (ANALYZE, TIMING OFF) SELECT count(*) FROM w4 q, LATERAL (SELECT 1 FROM $1 t WHERE t.k BETWEEN q.lo AND q.hi) s;"; }
Q3() { echo "BEGIN; EXPLAIN (ANALYZE, TIMING OFF) INSERT INTO $1 SELECT k FROM w3; ROLLBACK;"; }

if [ "$DS" = d3 ]; then WL=(W1z); else WL=(W1 W2 W4 W3); fi
KEYS=10000
declare -A OPS=( [W1]=$KEYS [W2]=$KEYS [W1z]=$KEYS [W4]=1000 [W3]=$((N/10)) )

session_sql() {  # $1 = variante
  local v=$1 k=$KEYS
  [ "$v" = noidx ] && k=$NOIDX_KEYS
  case "$v" in
    noidx|btree)
      local t=d_$v
      echo "$GUC"
      if [ "$v" = noidx ]; then echo "SET enable_indexscan=off; SET enable_bitmapscan=off;"
      else echo "SET enable_seqscan=off;"; fi
      if [ "$DS" = d3 ]; then QS w1z $t $k
      else QS w1 $t $k; QS w2 $t $k; Q4 $t; Q3 $t; fi ;;
    skiplist)  # el estado vive en el backend: init + carga + cargas en UNA sesion
      echo "SELECT skiplist_init();"
      echo "SELECT count(skiplist_insert(k, k)) FROM d;"
      if [ "$DS" = d3 ]; then
        echo "EXPLAIN (ANALYZE, TIMING OFF) SELECT count(skiplist_search(k)) FROM w1z;"
      else
        echo "EXPLAIN (ANALYZE, TIMING OFF) SELECT count(skiplist_search(k)) FROM w1;"
        echo "EXPLAIN (ANALYZE, TIMING OFF) SELECT count(skiplist_search(k)) FROM w2;"
        echo "EXPLAIN (ANALYZE, TIMING OFF) SELECT count(*) FROM w4 q, LATERAL skiplist_range(q.lo, q.hi) s;"
        echo "EXPLAIN (ANALYZE, TIMING OFF) SELECT count(skiplist_insert(k, k)) FROM w3;"
      fi ;;
  esac
}

CSV="$OUT/results_${TAG}.csv"; echo "variant,workload,rep,ms,ops" > "$CSV"
for V in noidx btree skiplist; do
  for ((r=0; r<=REPS; r++)); do
    session_sql "$V" | $P -f - | grep -oP 'Execution Time: \K[0-9.]+' > "$OUT/.tmp"
    i=0
    while read -r ms; do
      w=${WL[$i]}; ops=${OPS[$w]}
      if [ "$V" = noidx ] && [ "$w" != W4 ] && [ "$w" != W3 ]; then ops=$NOIDX_KEYS; fi
      [ "$r" -gt 0 ] && echo "$V,$w,$r,$ms,$ops" >> "$CSV"
      i=$((i+1))
    done < "$OUT/.tmp"
  done
done
rm -f "$OUT/.tmp"

# ---------- 3) Validacion de correctitud de la skip list (misma sesion) ----------
$P <<SQL | tee "$OUT/check_${TAG}.log"
SELECT skiplist_init();
SELECT count(skiplist_insert(k, k)) FROM d;
SELECT 'count=N'      AS prueba, skiplist_count() = $N                          AS ok;
SELECT 'invariantes'  AS prueba, skiplist_check()                               AS ok;
SELECT 'W1 todas'     AS prueba, count(skiplist_search(k)) = count(*)          AS ok FROM w1;
SELECT 'W2 ninguna'   AS prueba, count(skiplist_search(k)) = 0                  AS ok FROM w2;
SELECT 'W1z todas'    AS prueba, count(skiplist_search(k)) = count(*)          AS ok FROM w1z;
SELECT 'W4 = B-tree'  AS prueba,
       (SELECT count(*) FROM w4 q, LATERAL skiplist_range(q.lo, q.hi)) =
       (SELECT count(*) FROM w4 q JOIN d_btree t ON t.k BETWEEN q.lo AND q.hi) AS ok;
SELECT 'W4 filas = B-tree' AS prueba,
       (SELECT coalesce(sum(s.key::bigint),0) FROM w4 q, LATERAL skiplist_range(q.lo, q.hi) s) =
       (SELECT coalesce(sum(t.k::bigint),0) FROM w4 q JOIN d_btree t ON t.k BETWEEN q.lo AND q.hi) AS ok;
SELECT 'vs B-tree'    AS prueba,
       (SELECT count(*) FROM w1 JOIN d_btree b USING (k)) = (SELECT count(*) FROM w1) AS ok;
SQL

# ---------- 4) Resumen ----------
$P -F '|' <<SQL
CREATE TEMP TABLE r(variant text, workload text, rep int, ms numeric, ops int);
\copy r FROM '$CSV' CSV HEADER
CREATE TEMP TABLE m(variant text, metric text, rep int, value numeric);
\copy m FROM '$MET' CSV HEADER
\pset format aligned
\pset tuples_only off
SELECT '$DS N=$N' AS experimento;
SELECT variant, workload, count(*) AS reps,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY ms)::numeric, 3) AS mediana_ms,
       round(min(ms), 3) AS min_ms, round(max(ms), 3) AS max_ms,
       round((percentile_cont(0.5) WITHIN GROUP (ORDER BY ms) * 1000 / max(ops))::numeric, 3) AS us_por_operacion
FROM r GROUP BY 1, 2 ORDER BY 2, 1;
SELECT variant, metric,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY value)::numeric, 3) AS mediana,
       round(min(value), 3) AS min, round(max(value), 3) AS max
FROM m WHERE metric = 'build_ms' AND rep > 0 GROUP BY 1, 2
UNION ALL
SELECT variant, metric, value, value, value FROM m WHERE metric <> 'build_ms' ORDER BY 2, 1;
SQL
