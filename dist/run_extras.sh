#!/usr/bin/env bash
# Mediciones adicionales de la Etapa II: condiciones del entorno, transferencia de datos y microbenchmark de cache.
# Uso (con los 3 nodos arriba y latencias aplicadas): ./run_extras.sh results_extras
cd "$(dirname "$0")"; source ./lib.sh
out=${1:-results_extras}; mkdir -p "$out"
./latency.sh show > "$out/latencias.txt" 2>&1
./collect_env.sh "$out"                    < /dev/null
[ "$SKIP_TRANSFER" = 1 ] || ./transfer_test.sh "$out" 5 11 < /dev/null
# Microbenchmark de cache: se compila y ejecuta dentro del contenedor del nodo A (arm64 en Mac con Apple Silicon)
# con los otros nodos en reposo (sin carga). Solo mide memoria, no usa la red.
docker cp "$(pwd)/microbench/skiplist_cache.c" nodea:/tmp/skiplist_cache.c
docker exec nodea bash -c "gcc -O2 -o /tmp/skiplist_cache /tmp/skiplist_cache.c && /tmp/skiplist_cache" > "$out/cache_microbench.csv" < /dev/null
echo "Listo: $out"
