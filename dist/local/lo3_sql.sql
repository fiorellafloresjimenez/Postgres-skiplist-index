\set a random(0, :nu - 500)
SELECT count(*) FROM e2.pedidos_n0 WHERE id BETWEEN :a AND :a + 499;
