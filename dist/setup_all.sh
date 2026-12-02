#!/usr/bin/env bash
# Crea esquemas y carga datos en los tres nodos (en paralelo) y recolecta estadisticas.
cd "$(dirname "$0")"; source ./lib.sh
for i in 0 1 2; do ./setup_node.sh $i & done; wait
./variant.sh none >/dev/null
echo "Datos cargados: pedidos=$NP, detalle_pedido=$((4*NP)), clientes=$NCLI, productos=$NPROD"
