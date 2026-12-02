-- R3: rango de 500 pedidos consecutivos (conteo)
\set a random(0, :np - 500)
SELECT count(*), min(fecha), max(fecha) FROM pedidos WHERE id BETWEEN :a AND :a + 499;
