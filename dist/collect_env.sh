#!/usr/bin/env bash
# Recolecta las condiciones del experimento distribuido -> <dir>/entorno.txt
# Uso: ./collect_env.sh <dir_salida>   (con los 3 nodos arriba)
cd "$(dirname "$0")"; source ./lib.sh
out=${1:?directorio}; mkdir -p "$out"; f="$out/entorno.txt"; : > "$f"
say() { echo "$*" >> "$f"; }
say "fecha: $(date -u +%FT%TZ)"
say "docker_version: $(docker version --format '{{.Server.Version}}' 2>/dev/null)"
say "docker_cpus_memoria: $(docker info --format '{{.NCPU}} CPU, {{.MemTotal}} bytes' 2>/dev/null)"
say "host: $(uname -srm)"
say "version_pg_nodo_A: $(PSQLC 0 -c 'select version()')"
say "version_pg_nodo_B: $(PSQLC 1 -c 'show server_version')"
say "version_pg_nodo_C: $(PSQLC 2 -c 'show server_version')"
say "extension_pg_skiplist: $(PSQLC 0 -c "select extversion from pg_extension where extname='pg_skiplist'")"
for p in shared_buffers work_mem effective_cache_size max_connections max_parallel_workers_per_gather synchronous_commit fsync wal_level random_page_cost jit; do
  say "$p: $(PSQLC 0 -c "show $p")"; done
say "limite_memoria_contenedor_A: $(docker inspect nodea --format '{{.HostConfig.Memory}} (0 = sin limite)' 2>/dev/null)"
say "cpus_contenedor_A: $(docker inspect nodea --format '{{.HostConfig.NanoCpus}} (0 = sin limite)' 2>/dev/null)"
say "fdw_opciones_servidor_srv1: $(PSQLC 0 -c "select srvoptions from pg_foreign_server where srvname='srv1'")"
say "pgbench: $(dexec 0 pgbench --version)"
say "datos: NP=$NP pedidos, detalle=$((4*NP)), clientes=$NCLI, productos=$NPROD"
say "clientes_pgbench: 4 (-c 4 -j 2), duracion 20 s, repeticion 0 = calentamiento"
say "latencias_tc_netem_ms(por sentido): A-B ${LAT_AB:-20}, A-C ${LAT_AC:-40}, B-C ${LAT_BC:-25}"
for i in 0 1 2; do say "tc_nodo_${NAMES[$i]}: $(docker exec -u root ${NAMES[$i]} tc qdisc show dev eth0 | tr '\n' ';')"; done
say "rtt_medido_A->B: $(dexec 0 ping -c 5 -q ${HOSTS[1]} | awk -F/ '/rtt/{print $5" ms"}')"
say "rtt_medido_A->C: $(dexec 0 ping -c 5 -q ${HOSTS[2]} | awk -F/ '/rtt/{print $5" ms"}')"
say "rtt_medido_B->C: $(dexec 1 ping -c 5 -q ${HOSTS[2]} | awk -F/ '/rtt/{print $5" ms"}')"
cat "$f"
