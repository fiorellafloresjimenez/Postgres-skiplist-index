#!/usr/bin/env bash
# Corre toda la evaluacion de la Etapa II: D1, D2 y D3 con N = 100 000, 500 000 y 1 000 000.
# Uso: bench/run_all.sh [REPS=5] [DB=postgres]      (variable opcional NOIDX_KEYS, por defecto 1000)
set -euo pipefail
REPS=${1:-5}; DB=${2:-postgres}
cd "$(dirname "$0")/.."
mkdir -p results
for DS in d1 d2 d3; do
  for N in 100000 500000 1000000; do
    echo "=== $DS N=$N ($(date +%H:%M:%S)) ==="
    bench/run_experiment.sh "$DS" "$N" "$REPS" "$DB" | tee "results/resumen_${DS}_N${N}.txt"
  done
done
echo "Listo. Resultados en results/"
