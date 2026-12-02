-- R1: consulta puntual por id de pedido (sin region: obliga a E1 a consultar los 3 fragmentos)
\set q random(1, 100)
\if :q <= :hotpct
\set r :hot
\else
\set r random(0, 2)
\endif
\set u random(0, :nu - 1)
\set id 3 * :u + :r
SELECT id, cliente_id, estado FROM pedidos WHERE id = :id;
