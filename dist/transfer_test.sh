#!/usr/bin/env bash
# Medicion de la transferencia de datos entre nodos (coordinador = nodo A).
# Uso: ./transfer_test.sh <dir_salida> [reps=5] [k=11]
# Bytes: contadores rx/tx de eth0 del nodo A (/proc/net/dev), incluyen cabeceras TCP/IP y ACK.
#   Una sesion de pgbench ejecuta la consulta 1 vez y otra k veces; bytes por consulta = (B_k - B_1)/(k-1),
#   asi se descuenta el costo de abrir las conexiones FDW. B_1 - bytes_por_consulta = costo de conexion.
# Filas: EXPLAIN (ANALYZE) -> suma de filas devueltas por los nodos "Foreign Scan".
# Salida: transfer_bytes.csv, transfer_filas.csv, planes/*.txt. Requiere MODE=docker (eth0 real).
cd "$(dirname "$0")"; source ./lib.sh
out=${1:?directorio de salida}; R=${2:-5}; K=${3:-11}; mkdir -p "$out/planes"
D=/tmp/transfer; [ "$MODE" = docker ] || D="$(pwd)/transfer"
# Los archivos se copian al contenedor (no dependemos de donde se levanto docker compose)
[ "$MODE" = docker ] && { docker exec nodea rm -rf /tmp/transfer; docker cp "$(pwd)/transfer" nodea:/tmp/transfer; }
B="$out/transfer_bytes.csv"; F="$out/transfer_filas.csv"
echo "estrategia,consulta,rep,bytes_rx_1,bytes_tx_1,bytes_rx_k,bytes_tx_k,k" > "$B"; echo "estrategia,consulta,filas_foreign,nodos_foreign" > "$F"
netb() { dexec 0 awk '/eth0:/{sub(":"," "); print $2, $10}' /proc/net/dev; }   # rx tx
runq() { # estrategia archivo n   -> deja "rx tx" en la variable RES (sin subshell, para que exit funcione)
  local before after
  before=$(netb)
  PGOPTIONS="-c search_path=$1,public -c enable_partitionwise_join=on -c enable_partitionwise_aggregate=on" PGBENCH 0 -c 1 -j 1 -t "$3" -f "$D/$2" > /tmp/pgb_last.txt 2>&1
  grep -q "number of transactions actually processed: $3/$3" /tmp/pgb_last.txt || { echo "ERROR: pgbench no proceso $3 transacciones ($2):"; cat /tmp/pgb_last.txt; exit 1; }
  after=$(netb)
  RES="$(( $(echo $after | cut -d' ' -f1) - $(echo $before | cut -d' ' -f1) )) $(( $(echo $after | cut -d' ' -f2) - $(echo $before | cut -d' ' -f2) ))"; }
for s in e1 e2; do
  for q in r1 r2 r3 r4 x1 x2; do
    # filas desde cada nodo remoto (plan una vez)
    sql=$(cat "$(dirname "$0")/transfer/t_$q.sql" | tr -d '\n')
    PSQLC 0 -c "SET search_path=$s,public; SET enable_partitionwise_join=on; SET enable_partitionwise_aggregate=on; EXPLAIN (ANALYZE, TIMING OFF, COSTS OFF, VERBOSE OFF) ${sql%;}" > "$out/planes/${s}_${q}.txt"
    awk -v s=$s -v q=$q '/Foreign Scan/&&/actual rows=/{match($0,/actual rows=[0-9.]+/); r=substr($0,RSTART+12,RLENGTH-12); l=1; if (match($0,/loops=[0-9]+/)) l=substr($0,RSTART+6,RLENGTH-6); tot+=r*l; n++}
         END{printf "%s,%s,%d,%d\n", s,q,tot,n}' "$out/planes/${s}_${q}.txt" >> "$F"
    for ((r=1; r<=R; r++)); do
      runq $s t_$q.sql 1; a=$RES; runq $s t_$q.sql $K; b=$RES
      echo "$s,$q,$r,${a// /,},${b// /,},$K" >> "$B"
    done
    echo "  $s $q listo"
  done
done
# Ruido de fondo: bytes en 10 s sin consultas
n0=$(netb); sleep 10; n1=$(netb); echo "reposo_10s,$n0,$n1" > "$out/transfer_reposo.txt"
echo "Listo: $B"
