\set id random(0, :nu - 1)
SELECT skiplist_search(:id) FROM (SELECT sk_ensure('e2.pedidos_n0')) s;
