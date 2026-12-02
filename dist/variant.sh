#!/usr/bin/env bash
# Uso: ./variant.sh btree|none [archivo_csv]
# btree: crea indices B-tree en los fragmentos locales de cada nodo. none: los elimina. Mide tiempo y tamano.
cd "$(dirname "$0")"; source ./lib.sh
V=${1:-btree}; CSV=${2:-/dev/null}
idx_ddl() { local i=$1
  local t=( "e1.pedidos_f$i:id" "e1.pedidos_f$i:cliente_id" "e1.detalle_pedido_f$i:pedido_id" "e1.detalle_pedido_f$i:producto_id" "e1.clientes_f$i:id" "e1.productos:id"
            "e2.pedidos_n$i:id" "e2.pedidos_n$i:cliente_id" "e2.detalle_pedido_n$i:pedido_id" "e2.detalle_pedido_n$i:producto_id" )
  [ "$i" = 0 ] && t+=( "e2.clientes:id" "e2.productos:id" )
  for x in "${t[@]}"; do local tab=${x%%:*} col=${x##*:}; local nm="ix_${tab//./_}_$col"
    if [ "$V" = btree ]; then echo "CREATE INDEX IF NOT EXISTS $nm ON $tab ($col);"; else echo "DROP INDEX IF EXISTS e1.${nm}; DROP INDEX IF EXISTS e2.${nm}; DROP INDEX IF EXISTS public.${nm};"; fi
  done; }
one() { local i=$1 ms by
  if [ "$V" = btree ]; then
    ms=$( { echo "SELECT clock_timestamp() AS t0 \\gset"; idx_ddl $i; echo "SELECT round(extract(epoch FROM clock_timestamp() - :'t0') * 1000);"; } | PSQLC $i -f - | tail -1 )
  else # los indices viven en el esquema de su tabla: se eliminan por catalogo
    ms=$( { echo "SELECT clock_timestamp() AS t0 \\gset"; echo "DO \$\$ DECLARE r record; BEGIN FOR r IN SELECT schemaname, indexname FROM pg_indexes WHERE schemaname IN ('e1','e2') LOOP EXECUTE format('DROP INDEX %I.%I', r.schemaname, r.indexname); END LOOP; END \$\$;"; echo "SELECT round(extract(epoch FROM clock_timestamp() - :'t0') * 1000);"; } | PSQLC $i -f - | tail -1 )
  fi
  PSQLC $i -c "ANALYZE e1.clientes; ANALYZE e1.pedidos; ANALYZE e1.detalle_pedido; ANALYZE e1.productos; ANALYZE e2.pedidos; ANALYZE e2.detalle_pedido; ANALYZE e2.clientes; ANALYZE e2.productos;" >/dev/null
  by=$(PSQLC $i -c "SELECT coalesce(sum(pg_relation_size(indexrelid)),0) FROM pg_index i JOIN pg_class c ON c.oid=i.indrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('e1','e2')")
  echo "$V,node$i,$ms,$by" >> "$CSV"; }
for i in 0 1 2; do one $i & done; wait
