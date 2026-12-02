#!/usr/bin/env bash
# Repite SOLO W4 (rango) con la skip list devolviendo filas (skiplist_range) y el B-tree, en las mismas condiciones.
# Uso: bench/run_w4_rows.sh [DS=d2] [N=1000000] [REPS=5] [DB=postgres]
# Salida: results/w4rows_${DS}_N${N}.csv  (VAC=1 por defecto: B-tree con VACUUM; VAC=0 sin el)  (variant,workload,rep,ms,ops)  y  results/w4rows_check_${DS}_N${N}.log
# Los datos se regeneran con la misma semilla (setseed 0.42), asi que son identicos a los de run_experiment.sh.
set -euo pipefail
DS=${1:-d2}; N=${2:-1000000}; REPS=${3:-5}; DB=${4:-postgres}; VAC=${VAC:-1}
cd "$(dirname "$0")/.."; OUT=results; mkdir -p "$OUT"
P="psql -X -q -At -F, -d $DB -v ON_ERROR_STOP=1 -v n=$N -v ds=$DS"
TAG="${DS}_N${N}"
$P -c "CREATE EXTENSION IF NOT EXISTS pg_skiplist; ALTER EXTENSION pg_skiplist UPDATE;" 2>/dev/null || true
$P -f bench/01_generate_data.sql >/dev/null
$P -f bench/02_workloads.sql >/dev/null
$P -c "DROP INDEX IF EXISTS d_btree_k_idx; CREATE UNIQUE INDEX d_btree_k_idx ON d_btree(k); ANALYZE d_btree;" >/dev/null
[ "$VAC" = 1 ] && $P -c "VACUUM (ANALYZE) d_btree;" >/dev/null
GUC="SET enable_hashjoin=off; SET enable_mergejoin=off; SET enable_material=off; SET enable_memoize=off; SET enable_seqscan=off;"
CSV="$OUT/w4rows_${TAG}.csv"; echo "variant,workload,rep,ms,ops" > "$CSV"
for ((r=0; r<=REPS; r++)); do
  ms=$(printf '%s\nEXPLAIN (ANALYZE, TIMING OFF) SELECT count(*) FROM w4 q, LATERAL (SELECT t.k FROM d_btree t WHERE t.k BETWEEN q.lo AND q.hi) s;\n' "$GUC" | $P -f - | grep -oP 'Execution Time: \K[0-9.]+')
  [ $r -gt 0 ] && echo "btree,W4,$r,$ms,1000" >> "$CSV"
  ms=$(printf 'SELECT skiplist_init();\nSELECT count(skiplist_insert(k,k)) FROM d;\nEXPLAIN (ANALYZE, TIMING OFF) SELECT count(*) FROM w4 q, LATERAL skiplist_range(q.lo, q.hi) s;\n' | $P -f - | grep -oP 'Execution Time: \K[0-9.]+')
  [ $r -gt 0 ] && echo "skiplist,W4,$r,$ms,1000" >> "$CSV"
done
$P <<SQL | tee "$OUT/w4rows_check_${TAG}.log"
SELECT skiplist_init();
SELECT count(skiplist_insert(k, k)) FROM d;
SELECT 'W4 filas (conteo) = B-tree' AS prueba,
  (SELECT count(*) FROM w4 q, LATERAL skiplist_range(q.lo,q.hi)) = (SELECT count(*) FROM w4 q JOIN d_btree t ON t.k BETWEEN q.lo AND q.hi) AS ok;
SELECT 'W4 filas (suma de claves) = B-tree' AS prueba,
  (SELECT coalesce(sum(s.key::bigint),0) FROM w4 q, LATERAL skiplist_range(q.lo,q.hi) s) = (SELECT coalesce(sum(t.k::bigint),0) FROM w4 q JOIN d_btree t ON t.k BETWEEN q.lo AND q.hi) AS ok;
SELECT 'filas devueltas' AS prueba, count(*) FROM w4 q, LATERAL skiplist_range(q.lo,q.hi);
SQL
echo "Listo: $CSV"
