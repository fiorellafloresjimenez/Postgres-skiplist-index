#!/usr/bin/env bash
# Repeticiones finales de la Etapa II: operaciones locales (rango con filas), cambio de carga con 5 repeticiones y caida de nodo x5.
# Uso: caffeinate -dimsu ./run_reps_extra.sh [dir_salida=results_reps] < /dev/null     (reanudable: si se corta, se vuelve a lanzar igual)
cd "$(dirname "$0")"; source ./lib.sh; source ./runwl.sh
OUT=${1:-results_reps}; REPS=${REPS:-5}; mkdir -p "$OUT"
echo "== 0. nodos y latencias =="; [ "$MODE" = docker ] && docker start nodea nodeb nodec >/dev/null 2>&1; sleep 3; ./latency.sh apply; ./verify_dist.sh "$OUT/verificacion"
echo "== A. operaciones locales y remotas (rango con filas) =="
[ -f "$OUT/local/local_ops.csv" ] && [ "$(wc -l < "$OUT/local/local_ops.csv")" -ge 49 ] || ./local_ops.sh "$OUT/local" 10 5
./variant.sh btree >/dev/null
echo "== B. cambio de carga ($REPS repeticiones) =="; ./shift_test.sh "$OUT/cambio" 20 $REPS
echo "== C. caida de nodo ($REPS repeticiones) =="
for ((r=1; r<=REPS; r++)); do
  for s in e1 e2; do
    ./failure_test.sh $s btree 0 2 "$OUT/caida_r$r" 60 20 40; sleep 20
    ./failure_test.sh $s btree 1 0 "$OUT/caida_r$r" 60 20 40; sleep 20
  done
  echo "  caida: repeticion $r de $REPS lista"
done
echo "== listo: $OUT =="
