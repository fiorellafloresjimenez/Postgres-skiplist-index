\set id :nu + random(0, :nu - 1)
SELECT estado FROM e2.pedidos_n1 WHERE id = :id;
