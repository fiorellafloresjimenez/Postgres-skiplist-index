-- W2: actualizar el estado de un pedido existente (por id)
\set q random(1, 100)
\if :q <= :hotpct
\set r :hot
\else
\set r random(0, 2)
\endif
\set u random(0, :nu - 1)
\set id 3 * :u + :r
UPDATE pedidos SET estado = 'pagado' WHERE id = :id;
