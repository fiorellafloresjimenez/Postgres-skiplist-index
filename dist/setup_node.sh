#!/usr/bin/env bash
# Uso: ./setup_node.sh <nodo 0|1|2>   (desde el anfitrion; se conecta por TCP al nodo)
# Crea extensiones, servidores foraneos y los esquemas e1 y e2 con su fragmento local + particiones foraneas, y carga los datos.
cd "$(dirname "$0")"; source ./lib.sh
me=$1
P() { PSQLC "$me" "$@"; }
{
echo "CREATE EXTENSION IF NOT EXISTS postgres_fdw; CREATE EXTENSION IF NOT EXISTS pg_skiplist;"
echo "DROP SCHEMA IF EXISTS e1 CASCADE; DROP SCHEMA IF EXISTS e2 CASCADE; CREATE SCHEMA e1; CREATE SCHEMA e2;"
for k in 0 1 2; do [ "$k" = "$me" ] && continue
  echo "DROP SERVER IF EXISTS srv$k CASCADE;"
  echo "CREATE SERVER srv$k FOREIGN DATA WRAPPER postgres_fdw OPTIONS (host '${HOSTS[$k]}', port '${PORTS[$k]}', dbname 'bd2', connect_timeout '2', use_remote_estimate 'false', fetch_size '10000', async_capable 'true');"
  echo "CREATE USER MAPPING FOR postgres SERVER srv$k OPTIONS (user 'postgres', password '$PGPASSWORD');"
done
# ---------------- Estrategia 1: fragmentacion por region (id mod 3), productos replicado en los 3 nodos ----------------
cat <<SQL
CREATE TABLE e1.clientes (id int, nombre text, region int NOT NULL) PARTITION BY LIST (region);
CREATE TABLE e1.pedidos (id bigint, cliente_id int, region int NOT NULL, fecha date, estado text) PARTITION BY LIST (region);
CREATE TABLE e1.detalle_pedido (id bigint, pedido_id bigint, region int NOT NULL, producto_id int, cantidad int) PARTITION BY LIST (region);
CREATE TABLE e1.productos (id int, nombre text, categoria int, precio numeric(10,2));
SQL
for k in 0 1 2; do
  for t in clientes pedidos detalle_pedido; do
    if [ "$k" = "$me" ]; then echo "CREATE TABLE e1.${t}_f$k PARTITION OF e1.$t FOR VALUES IN ($k);"
    else echo "CREATE FOREIGN TABLE e1.${t}_f$k PARTITION OF e1.$t FOR VALUES IN ($k) SERVER srv$k OPTIONS (schema_name 'e1', table_name '${t}_f$k');"; fi
  done
  [ "$k" != "$me" ] && echo "CREATE FOREIGN TABLE e1.productos_n$k (id int, nombre text, categoria int, precio numeric(10,2)) SERVER srv$k OPTIONS (schema_name 'e1', table_name 'productos');"
done
cat <<SQL
INSERT INTO e1.clientes_f$me SELECT g, 'cliente '||g, g%3 FROM generate_series(0,$NCLI-1) g WHERE g%3=$me;
INSERT INTO e1.pedidos_f$me SELECT g, 3*((g*7919)%$NH)+g%3, g%3, DATE '2025-01-01'+(g%365)::int, (ARRAY['nuevo','pagado','enviado','entregado'])[1+g%4]
  FROM generate_series(0::bigint,$NP-1) g WHERE g%3=$me;
INSERT INTO e1.detalle_pedido_f$me SELECT g*10+k, g, g%3, (1+((g*10+k)*104729)%$NPROD)::int, (1+(g+k)%5)::int
  FROM generate_series(0::bigint,$NP-1) g, generate_series(0,3) k WHERE g%3=$me;
INSERT INTO e1.productos SELECT g, 'producto '||g, g%50, round((1+(g*37)%9900)/100.0,2) FROM generate_series(1,$NPROD) g;
CREATE FUNCTION e1.upd_precio(p int) RETURNS void LANGUAGE plpgsql AS \$f\$ BEGIN
  UPDATE e1.productos SET precio = precio*1.01 WHERE id = p;
SQL
for k in 0 1 2; do [ "$k" != "$me" ] && echo "  UPDATE e1.productos_n$k SET precio = precio*1.01 WHERE id = p;"; done
echo "END \$f\$;"
# ---------------- Estrategia 2: fragmentacion por rango de id de pedido, clientes y productos centralizados en A ----------------
cat <<SQL
CREATE TABLE e2.pedidos (id bigint, cliente_id int, region int NOT NULL, fecha date, estado text) PARTITION BY RANGE (id);
CREATE TABLE e2.detalle_pedido (id bigint, pedido_id bigint, region int NOT NULL, producto_id int, cantidad int) PARTITION BY RANGE (pedido_id);
SQL
B1=$((NP/3)); B2=$((2*NP/3))
rng=("FROM (MINVALUE) TO ($B1)" "FROM ($B1) TO ($B2)" "FROM ($B2) TO (MAXVALUE)")
lo=(0 $B1 $B2); hi=($B1 $B2 $NP)
for k in 0 1 2; do
  for t in pedidos detalle_pedido; do
    if [ "$k" = "$me" ]; then echo "CREATE TABLE e2.${t}_n$k PARTITION OF e2.$t FOR VALUES ${rng[$k]};"
    else echo "CREATE FOREIGN TABLE e2.${t}_n$k PARTITION OF e2.$t FOR VALUES ${rng[$k]} SERVER srv$k OPTIONS (schema_name 'e2', table_name '${t}_n$k');"; fi
  done
done
if [ "$me" = 0 ]; then
  echo "CREATE TABLE e2.clientes (id int, nombre text, region int NOT NULL); CREATE TABLE e2.productos (id int, nombre text, categoria int, precio numeric(10,2));"
  echo "INSERT INTO e2.clientes SELECT g,'cliente '||g,g%3 FROM generate_series(0,$NCLI-1) g;"
  echo "INSERT INTO e2.productos SELECT g,'producto '||g,g%50,round((1+(g*37)%9900)/100.0,2) FROM generate_series(1,$NPROD) g;"
else
  echo "CREATE FOREIGN TABLE e2.clientes (id int, nombre text, region int NOT NULL) SERVER srv0 OPTIONS (schema_name 'e2', table_name 'clientes');"
  echo "CREATE FOREIGN TABLE e2.productos (id int, nombre text, categoria int, precio numeric(10,2)) SERVER srv0 OPTIONS (schema_name 'e2', table_name 'productos');"
fi
cat <<SQL
INSERT INTO e2.pedidos_n$me SELECT g, 3*((g*7919)%$NH)+g%3, g%3, DATE '2025-01-01'+(g%365)::int, (ARRAY['nuevo','pagado','enviado','entregado'])[1+g%4]
  FROM generate_series(${lo[$me]}::bigint, ${hi[$me]}-1) g;
INSERT INTO e2.detalle_pedido_n$me SELECT g*10+k, g, g%3, (1+((g*10+k)*104729)%$NPROD)::int, (1+(g+k)%5)::int
  FROM generate_series(${lo[$me]}::bigint, ${hi[$me]}-1) g, generate_series(0,3) k;
CREATE FUNCTION e2.upd_precio(p int) RETURNS void LANGUAGE sql AS \$f\$ UPDATE e2.productos SET precio = precio*1.01 WHERE id = p \$f\$;
SQL
# ---------------- Funcion auxiliar de la skip list (solo para la prueba de operaciones locales) ----------------
cat <<SQL
CREATE OR REPLACE FUNCTION public.sk_ensure(frag regclass) RETURNS int LANGUAGE plpgsql AS \$f\$ BEGIN
  IF current_setting('sk.loaded', true) IS DISTINCT FROM '1' THEN
    PERFORM skiplist_init();
    EXECUTE format('SELECT count(skiplist_insert(id::int, (id %% 4)::int)) FROM %s', frag);
    PERFORM set_config('sk.loaded','1',false);
  END IF; RETURN 1; END \$f\$;
SQL
cat <<SQL
CREATE TABLE IF NOT EXISTS public.fallos (ts timestamptz DEFAULT clock_timestamp(), op text, msg text);
CREATE OR REPLACE FUNCTION public.try_q(op text, q text) RETURNS int LANGUAGE plpgsql AS \$f\$ BEGIN
  EXECUTE q; RETURN 0;
EXCEPTION WHEN OTHERS THEN
  INSERT INTO public.fallos(op, msg) VALUES (op, left(SQLERRM, 200)); RETURN -1;
END \$f\$;
SQL
} | P -f - >/dev/null
echo "nodo $me listo"
