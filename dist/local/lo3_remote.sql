\set a :nu + random(0, :nu - 500)
SELECT count(*) FROM e2.pedidos_n1 WHERE id BETWEEN :a AND :a + 499;
