#!/usr/bin/env bash
# Orquestador completo de la parte distribuida.  Uso: ./run_all_dist.sh [dir_salida=results_dist]
# Variables: SECS (30) duracion de cada corrida, REPS (5), QUICK=1 para una prueba corta (NO usar para resultados).
cd "$(dirname "$0")"; source ./lib.sh; source ./runwl.sh
OUT=${1:-results_dist}; mkdir -p "$OUT"
SECS=${SECS:-20}; REPS=${REPS:-5}; [ "${QUICK:-0}" = 1 ] && { SECS=3; REPS=1; }
echo "== 1/6 latencias =="; [ "$MODE" = docker ] && docker start nodea nodeb nodec >/dev/null 2>&1; sleep 3; ./latency.sh apply; ./verify_dist.sh "$OUT/verificacion"
echo "== 2/6 carga base 70/30 (estrategia x variante x coordinador) =="; [ -f "$OUT/index_build.csv" ] || : > "$OUT/index_build.csv"
for v in btree none; do ./variant.sh $v "$OUT/index_build.csv"
  for s in e1 e2; do for c in 0 1 2; do for ((r=0; r<=REPS; r++)); do run_wl $s $v $c 70_30 $SECS $r 0 0 "$OUT/base"; done; done; done; done
echo "== 3/6 cambio de carga (REPS repeticiones) =="; ./variant.sh btree >/dev/null; ./shift_test.sh "$OUT/cambio" $SECS $REPS
echo "== 4/6 caida de nodo (REPS pruebas independientes por escenario) =="
for ((k=1; k<=REPS; k++)); do
  for s in e1 e2; do
    ./failure_test.sh $s btree 0 2 "$OUT/caida_r$k" $((SECS*3)) $SECS $((SECS*2)); sleep 20
    ./failure_test.sh $s btree 1 0 "$OUT/caida_r$k" $((SECS*3)) $SECS $((SECS*2)); sleep 20
  done
done
echo "== 5/6 operaciones locales y remotas (con VACUUM del fragmento local) =="; ./local_ops.sh "$OUT/local" $((SECS/2)) $REPS
echo "== 6/6 listo: $OUT =="
