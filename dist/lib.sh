# Configuracion comun y funciones auxiliares. Se usa con:  source lib.sh
# MODE=docker (por defecto): tres contenedores nodea/nodeb/nodec.  MODE=local: tres instancias locales (solo pruebas).
export MODE=${MODE:-docker}
export PGPASSWORD=${PGPASSWORD:-pw}
export NP=${NP:-250000}                 # pedidos (detalle_pedido = 4 x NP filas)
export NPROD=${NPROD:-10000}            # productos
export NCLI=${NCLI:-$((NP*2/5))}        # clientes
export NH=$((NCLI/3)); export NU=$((NP/3))
if [ "$MODE" = docker ]; then
  HOSTS=(172.28.0.11 172.28.0.12 172.28.0.13); PORTS=(5432 5432 5432)
else
  HOSTS=(127.0.0.1 127.0.0.1 127.0.0.1); PORTS=(5441 5442 5443)
fi
NAMES=(nodea nodeb nodec)
PSQLC() { local i=$1; shift
  if [ "$MODE" = docker ]; then docker exec -i -e PGPASSWORD="$PGPASSWORD" -e PGOPTIONS="-c client_min_messages=warning" "${NAMES[$i]}" psql -X -q -At -v ON_ERROR_STOP=1 -U postgres -d bd2 -h "${HOSTS[$i]}" "$@"
  else PGOPTIONS="-c client_min_messages=warning" psql -X -q -At -v ON_ERROR_STOP=1 -U postgres -d bd2 -h "${HOSTS[$i]}" -p "${PORTS[$i]}" "$@"; fi; }
# Ejecuta un comando "en" el nodo i (dentro del contenedor, o directo en modo local)
dexec() { local i=$1; shift; if [ "$MODE" = docker ]; then docker exec -e PGPASSWORD="$PGPASSWORD" -e PGOPTIONS="${PGOPTIONS:-}" "${NAMES[$i]}" "$@"; else env PGOPTIONS="${PGOPTIONS:-}" "$@"; fi; }
PGBENCH() { local i=$1; shift; dexec "$i" pgbench -n -U postgres -h "${HOSTS[$i]}" -p "${PORTS[$i]}" "$@" bd2; }
node_stop()  { if [ "$MODE" = docker ]; then docker stop -t 1 "${NAMES[$1]}" >/dev/null; else pg_ctl -D "${LOCALDIR:-/tmp/pgd}/n$1" stop -m immediate >/dev/null; fi; }
node_start() { if [ "$MODE" = docker ]; then docker start "${NAMES[$1]}" >/dev/null; until docker exec "${NAMES[$1]}" pg_isready -q -U postgres -d bd2; do sleep 1; done; "$(dirname "${BASH_SOURCE[0]}")/latency.sh" apply >/dev/null
                else pg_ctl -D "${LOCALDIR:-/tmp/pgd}/n$1" -o "-p ${PORTS[$1]} -c unix_socket_directories=/tmp -c listen_addresses=127.0.0.1" -l "${LOCALDIR:-/tmp/pgd}/n$1.log" start >/dev/null; fi; }
export -f PSQLC dexec PGBENCH 2>/dev/null || true

# Los archivos de carga (workload/, local/, transfer/) se copian a cada contenedor en cada ejecucion, para que los
# scripts usen SIEMPRE los de la carpeta desde la que se lanzan (y no los de la carpeta donde se levanto docker compose).
RDIST=/tmp/distsync
sync_dist() { [ "$MODE" = docker ] || return 0
  local d here n; here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  for n in "${NAMES[@]}"; do
    docker exec "$n" bash -c "rm -rf $RDIST && mkdir -p $RDIST" >/dev/null 2>&1 || continue
    for d in workload local transfer; do [ -d "$here/$d" ] && docker cp "$here/$d" "$n:$RDIST/$d" >/dev/null 2>&1; done
  done; }
if [ "$MODE" = docker ] && [ -z "$DIST_SYNCED" ]; then sync_dist; export DIST_SYNCED=1; fi
