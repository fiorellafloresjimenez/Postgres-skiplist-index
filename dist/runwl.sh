# Funcion run_wl (se usa con: source runwl.sh).
# run_wl <estrategia e1|e2> <variante> <coord 0|1|2> <mezcla 70_30|30_70> <seg> <rep> <hot> <hotpct> <dir_salida> [clientes=4] [extra...]
# Guarda el log por transaccion (cliente, n, latencia_us, script, epoch, us) y agrega una fila a <dir>/meta.csv
run_wl() {
  local s=$1 v=$2 c=$3 mix=$4 secs=$5 rep=$6 hot=$7 hp=$8 out=$9 cl=${10:-4}; shift 10 2>/dev/null || shift 9
  mkdir -p "$out/logs"
  # Reanudable: si esta combinacion ya esta en meta.csv, se omite (RESUME=0 para forzar)
  if [ "${RESUME:-1}" = 1 ] && [ -f "$out/meta.csv" ] && grep -q ",$s,$v,$c,$mix,$hot,$hp,$rep," "$out/meta.csv"; then echo "  (ya existe) $s $v c$c $mix h${hot}p${hp} r$rep"; return 0; fi
  local tag="${s}_${v}_c${c}_${mix}_h${hot}p${hp}_r${rep}_$RANDOM$RANDOM"
  local args=() w
  while read -r line; do args+=(-f "$RDIST/workload/${line}"); done < "$(dirname "${BASH_SOURCE[0]}")/workload/mix_${mix}.txt"
  [ "$MODE" = docker ] || { args=(); while read -r line; do args+=(-f "$(dirname "${BASH_SOURCE[0]}")/workload/${line}"); done < "$(dirname "${BASH_SOURCE[0]}")/workload/mix_${mix}.txt"; }
  local pgo="-c search_path=$s,public -c enable_partitionwise_join=on -c enable_partitionwise_aggregate=on"
  local res
  res=$(PGOPTIONS="$pgo" PGBENCH "$c" -c "$cl" -j 2 -T "$secs" -l --log-prefix="/tmp/pgb_$tag" \
        -D np=$NP -D nu=$NU -D nh=$NH -D nprod=$NPROD -D hot=$hot -D hotpct=$hp "${args[@]}" "$@" 2>&1 || true)
  dexec "$c" bash -c "cat /tmp/pgb_$tag* 2>/dev/null; rm -f /tmp/pgb_$tag*" > "$out/logs/$tag.log"
  local tps fail
  tps=$(echo "$res" | awk '/^tps = /{print $3}' | head -1); fail=$(echo "$res" | awk '/number of failed transactions/{print $5}' | head -1)
  [ -f "$out/meta.csv" ] || echo "tag,estrategia,variante,coord,mezcla,hot,hotpct,rep,segundos,clientes,tps,fallidas" > "$out/meta.csv"
  echo "$tag,$s,$v,$c,$mix,$hot,$hp,$rep,$secs,$cl,${tps:-NA},${fail:-0}" >> "$out/meta.csv"
  echo "$res" > "$out/logs/$tag.out"
  echo "  $tag tps=${tps:-NA} fallidas=${fail:-0}"
}
