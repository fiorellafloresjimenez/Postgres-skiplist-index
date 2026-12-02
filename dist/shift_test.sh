#!/usr/bin/env bash
# Cambio de carga. Uso: ./shift_test.sh <dir_salida> [seg=20] [reps=3]
# F0: uniforme 70/30 | F1: region 0 caliente (90 %) | F2: la region caliente pasa a 2 | F3: igual que F2 pero 30/70 (mas escrituras)
cd "$(dirname "$0")"; source ./lib.sh; source ./runwl.sh
out=$1; T=${2:-20}; R=${3:-3}
for s in e1 e2; do for ph in "70_30 0 0 F0" "70_30 0 90 F1" "70_30 2 90 F2" "30_70 2 90 F3"; do set -- $ph
  for ((r=0; r<=R; r++)); do run_wl $s btree 0 $1 $T $r $2 $3 "$out/fase_$4"; done; done; done
