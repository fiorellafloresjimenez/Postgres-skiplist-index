#!/usr/bin/env bash
# Comprobaciones previas: conteos por nodo, latencias y planes de cada operacion en cada estrategia. Uso: ./verify_dist.sh <dir_salida>
cd "$(dirname "$0")"; source ./lib.sh
out=$1; mkdir -p "$out"; : > "$out/conteos.txt"; : > "$out/planes.txt"
for i in 0 1 2; do echo "== nodo $i ==" >> "$out/conteos.txt"
  PSQLC $i -F' ' -c "SELECT 'e1', (SELECT count(*) FROM e1.pedidos_f$i), (SELECT count(*) FROM e1.detalle_pedido_f$i), (SELECT count(*) FROM e1.clientes_f$i), (SELECT count(*) FROM e1.productos)" >> "$out/conteos.txt"
  PSQLC $i -F' ' -c "SELECT 'e2', (SELECT count(*) FROM e2.pedidos_n$i), (SELECT count(*) FROM e2.detalle_pedido_n$i)" >> "$out/conteos.txt"; done
PSQLC 0 -F' ' -c "SELECT 'total e1', (SELECT count(*) FROM e1.pedidos), (SELECT count(*) FROM e1.detalle_pedido), (SELECT count(*) FROM e1.clientes), 'total e2', (SELECT count(*) FROM e2.pedidos), (SELECT count(*) FROM e2.detalle_pedido), (SELECT count(*) FROM e2.clientes)" >> "$out/conteos.txt"
for s in e1 e2; do echo "######## $s (coordinador nodo A) ########" >> "$out/planes.txt"
  PSQLC 0 -c "SET search_path=$s,public; SET enable_partitionwise_join=on; SET enable_partitionwise_aggregate=on;
   EXPLAIN (COSTS OFF) SELECT id,cliente_id,estado FROM pedidos WHERE id=120001;
   EXPLAIN (COSTS OFF) SELECT p.id,p.fecha,c.nombre,sum(d.cantidad*pr.precio) FROM pedidos p JOIN clientes c ON c.id=p.cliente_id AND c.region=p.region JOIN detalle_pedido d ON d.pedido_id=p.id AND d.region=p.region JOIN productos pr ON pr.id=d.producto_id WHERE p.cliente_id=3001 AND p.region=2 GROUP BY 1,2,3;
   EXPLAIN (COSTS OFF) SELECT count(*) FROM pedidos WHERE id BETWEEN 1000 AND 1499;
   EXPLAIN (COSTS OFF) SELECT sum(cantidad) FROM detalle_pedido WHERE producto_id=77;" >> "$out/planes.txt"
done
[ "$MODE" = docker ] && ./latency.sh show > "$out/latencias.txt" 2>&1
echo "verificacion guardada en $out"
