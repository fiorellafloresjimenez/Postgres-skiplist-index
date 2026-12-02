#!/usr/bin/env bash
# Aplica (apply), muestra (show) o quita (clear) las latencias entre nodos con tc netem.
# Retardo por sentido (ms). Valores de la rubrica: A-B 20, A-C 40, B-C 25. El ping muestra el doble (ida y vuelta).
# Para interpretar los valores como ida y vuelta, use LAT_SCALE=0.5.
cd "$(dirname "$0")"; source ./lib.sh
[ "$MODE" = docker ] || { echo "latency.sh solo aplica en MODE=docker"; exit 0; }
S=${LAT_SCALE:-1}
d() { awk -v a="$1" -v s="$S" 'BEGIN{printf "%gms", a*s}'; }
AB=$(d ${LAT_AB:-20}); AC=$(d ${LAT_AC:-40}); BC=$(d ${LAT_BC:-25})
ipof() { echo "${HOSTS[$1]}"; }
setup_node() {  # $1 = nodo, $2 $3 = pares (nodo:retardo)
  local n=$1; shift
  docker exec -u root "${NAMES[$n]}" bash -c "tc qdisc del dev eth0 root 2>/dev/null; tc qdisc add dev eth0 root handle 1: prio bands 3 priomap 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2"
  local band=1
  for p in "$@"; do
    local peer=${p%%:*} dl=${p##*:}
    docker exec -u root "${NAMES[$n]}" bash -c "tc qdisc add dev eth0 parent 1:$band handle ${band}0: netem delay $dl && tc filter add dev eth0 protocol ip parent 1:0 prio 1 u32 match ip dst $(ipof $peer)/32 flowid 1:$band"
    band=$((band+1))
  done
}
case "${1:-apply}" in
  apply) for n in 0 1 2; do docker ps -q -f name="${NAMES[$n]}" | grep -q . || continue; done
         setup_node 0 1:$AB 2:$AC; setup_node 1 0:$AB 2:$BC; setup_node 2 0:$AC 1:$BC
         echo "Latencias aplicadas (por sentido): A-B $AB, A-C $AC, B-C $BC" ;;
  clear) for n in 0 1 2; do docker exec -u root "${NAMES[$n]}" tc qdisc del dev eth0 root 2>/dev/null || true; done ;;
  show)  for pair in "0 1" "0 2" "1 2"; do set -- $pair
           echo -n "${NAMES[$1]} -> ${NAMES[$2]}: "; docker exec "${NAMES[$1]}" ping -c 5 -q "$(ipof $2)" | awk -F/ '/rtt|round-trip/{print "RTT medio " $5 " ms"}'; done ;;
esac
