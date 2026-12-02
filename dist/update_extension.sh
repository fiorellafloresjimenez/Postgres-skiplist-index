#!/usr/bin/env bash
# Actualiza pg_skiplist de 1.1 a 1.2 (agrega skiplist_range) en los tres nodos que ya estan corriendo.
# Compila dentro de cada contenedor (la imagen ya trae el compilador y los paquetes de desarrollo) y ejecuta ALTER EXTENSION UPDATE.
# Uso: ./update_extension.sh        (desde dist/, con los 3 nodos arriba)
cd "$(dirname "$0")"; source ./lib.sh
SRC=$(cd .. && pwd)
for i in 0 1 2; do
  n=${NAMES[$i]}
  docker exec -u root "$n" rm -rf /tmp/skl
  docker exec -u root "$n" mkdir -p /tmp/skl
  for f in pg_skiplist.c Makefile pg_skiplist.control pg_skiplist--1.2.sql pg_skiplist--1.1--1.2.sql; do docker cp "$SRC/$f" "$n:/tmp/skl/$f"; done
  docker exec -u root "$n" bash -c "cd /tmp/skl && make >/tmp/skl/make.log 2>&1 && make install >>/tmp/skl/make.log 2>&1 || { cat /tmp/skl/make.log; exit 1; }"
  PSQLC $i -c "ALTER EXTENSION pg_skiplist UPDATE;" >/dev/null
  echo "$n: pg_skiplist $(PSQLC $i -c "select extversion from pg_extension where extname='pg_skiplist'") ; skiplist_range: $(PSQLC $i -c "select count(*) from pg_proc where proname='skiplist_range'") funcion"
done
