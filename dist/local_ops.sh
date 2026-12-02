#!/usr/bin/env bash
# Operaciones locales vs remotas sobre un fragmento (nodo A): sin indice, B-tree y skip list; y el mismo acceso a traves de la red.
# Uso: ./local_ops.sh <dir_salida> [seg=10] [reps=5]
cd "$(dirname "$0")"; source ./lib.sh
out=$1; T=${2:-10}; R=${3:-5}; mkdir -p "$out"; CSV="$out/local_ops.csv"; echo "op,variante,rep,lat_ms,tps" > "$CSV"
D=$RDIST/local; [ "$MODE" = docker ] || D="$(pwd)/local"
run() { # op variante archivo
  for ((r=0; r<=R; r++)); do
    res=$(PGOPTIONS="-c search_path=e2,public" PGBENCH 0 -c 1 -j 1 -T "$T" -D nu=$NU -f "$D/$3" 2>&1)
    lat=$(echo "$res" | awk '/latency average/{print $4}'); tps=$(echo "$res" | awk '/^tps = /{print $3}')
    echo "$1,$2,$r,$lat,$tps" >> "$CSV"
  done; echo "  $1 $2 listo"; }
./variant.sh none >/dev/null
run lo1_id sin_indice lo1_sql.sql; run lo3_rango sin_indice lo3_sql.sql
./variant.sh btree >/dev/null
[ "${VAC:-1}" = 1 ] && PSQLC 0 -c "VACUUM (ANALYZE) e2.pedidos_n0;" >/dev/null   # mapa de visibilidad: sin el, los Index Only Scan leen el heap
run lo1_id btree lo1_sql.sql; run lo3_rango btree lo3_sql.sql
run lo1_id skiplist lo1_sk.sql; run lo3_rango skiplist lo3_sk.sql
run lo1_id remoto_btree lo1_remote.sql; run lo3_rango remoto_btree lo3_remote.sql
