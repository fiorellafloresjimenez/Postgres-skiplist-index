#!/usr/bin/env bash
# Prueba de caida de nodo.  Uso: ./failure_test.sh <e1|e2> <variante> <coordinador> <nodo_que_cae> <dir_salida> [seg_total=60] [cae_en=20] [vuelve_en=40]
# Las operaciones se envuelven en try_q() (PL/pgSQL con EXCEPTION) para que un fallo cuente como fallido y el cliente siga.
cd "$(dirname "$0")"; source ./lib.sh; source ./runwl.sh
s=$1; v=$2; c=$3; f=$4; out=$5; T=${6:-60}; t1=${7:-20}; t2=${8:-40}
mkdir -p "$out"
EV0="$out/eventos_${s}_c${c}_cae${f}.csv"
if [ "${RESUME:-1}" = 1 ] && [ -f "$EV0" ] && grep -q ready "$EV0"; then echo "  (ya existe) caida $s c$c cae$f"; exit 0; fi
if [ -f "$out/meta.csv" ]; then grep -v ",$s,$v,$c,fail_70_30," "$out/meta.csv" > "$out/meta.tmp" || true; mv "$out/meta.tmp" "$out/meta.csv"; fi
rm -f "$out/logs/${s}_${v}_c${c}_fail_70_30_"* 2>/dev/null
wdir=workload/fail; mkdir -p $wdir; rm -f $wdir/*
for f_ in workload/[rw]*.sql; do b=$(basename $f_ .sql)
  awk -v op="${b%%_*}" '/^\\/ {print; next} /^--/ {next} /^(BEGIN|END);/ {next} NF {q = q $0 "\n"} END {printf "SELECT try_q(\047%s\047, $q$%s$q$);\n", op, q}' "$f_" > "$wdir/$b.sql"
done
for m in 70_30; do sed 's#^#fail/#' workload/mix_$m.txt > workload/mix_fail_$m.txt; done
sync_dist   # copia workload/fail a los contenedores
PSQLC $c -c "TRUNCATE public.fallos" >/dev/null
EV="$out/eventos_${s}_c${c}_cae${f}.csv"; : > "$EV"
( sleep "$t1"; echo "$(date +%s),stop,$f" >> "$EV"; node_stop "$f"
  sleep $((t2-t1)); echo "$(date +%s),start,$f" >> "$EV"; node_start "$f"; echo "$(date +%s),ready,$f" >> "$EV" ) &
EVP=$!
# Ventanas cortas: si un cliente aborta justo en el instante de la caida, la ventana siguiente lo reinicia.
W=${WINDOW:-5}; n=$(( (T + W - 1) / W ))
for ((w=1; w<=n; w++)); do run_wl "$s" "$v" "$c" fail_70_30 "$W" "$w" 0 0 "$out"; done
wait $EVP
PSQLC $c -F, -c "SELECT extract(epoch FROM ts)::bigint, op, replace(msg, ',', ' ') FROM public.fallos ORDER BY ts" > "$out/fallos_${s}_c${c}_cae${f}.csv"
