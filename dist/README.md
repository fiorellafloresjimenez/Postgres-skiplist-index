# Parte distribuida (Etapa II)

Tres nodos PostgreSQL (A, B, C) en Docker, con latencias simuladas con `tc netem` (A-B 20 ms, A-C 40 ms, B-C 25 ms por sentido)
y consultas entre nodos mediante `postgres_fdw` y particionamiento declarativo con particiones foraneas.

Esquema (4 relaciones): `clientes`, `productos`, `pedidos`, `detalle_pedido` (1 000 000 de filas con NP = 250 000).

| Estrategia | Fragmentacion | Asignacion | Replicacion |
|---|---|---|---|
| E1 (esquema `e1`) | horizontal por region (`id mod 3`) de clientes, pedidos y detalle | region r en el nodo r | `productos` completo en los tres nodos |
| E2 (esquema `e2`) | horizontal por rango de id de pedido (pedidos y detalle) | rangos consecutivos A, B, C (el ultimo abierto) | ninguna. `clientes` y `productos` solo en A |

Orden: `docker compose up -d --build`, `./latency.sh apply`, `./setup_all.sh`, `./run_all_dist.sh results_dist`.
`MODE=local` permite probar la logica con tres instancias locales sin Docker (sin latencias). Ver la guia en PDF.

## Mediciones adicionales (Etapa II)

- `collect_env.sh <dir>`: guarda en `entorno.txt` las versiones (PostgreSQL, Docker, extension), parametros de memoria, opciones del FDW, clientes y latencias.
- `transfer_test.sh <dir> [reps] [k]`: bytes por consulta entre nodos (contadores de `eth0` del nodo coordinador) y filas que devuelve cada `Foreign Scan`.
- `microbench/skiplist_cache.c`: microbenchmark en C de la skip list fuera de PostgreSQL (orden de insercion secuencial vs aleatorio) y latencia de memoria por tamano de zona de trabajo.
- `run_extras.sh <dir>`: ejecuta los tres anteriores.
- En la raiz del repositorio, `bench/run_w4_rows.sh` repite W4 con la skip list devolviendo filas (`skiplist_range`).
