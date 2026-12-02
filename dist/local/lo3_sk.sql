\set a random(0, :nu - 500)
SELECT count(*) FROM (SELECT sk_ensure('e2.pedidos_n0') AS e) s, LATERAL skiplist_range(:a + 0 * s.e, :a + 499) r;
