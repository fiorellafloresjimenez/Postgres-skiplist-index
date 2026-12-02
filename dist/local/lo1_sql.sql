\set id random(0, :nu - 1)
SELECT estado FROM e2.pedidos_n0 WHERE id = :id;
