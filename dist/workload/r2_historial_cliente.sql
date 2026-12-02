-- R2: historial de un cliente (join de 4 relaciones). Con region conocida
\set q random(1, 100)
\if :q <= :hotpct
\set r :hot
\else
\set r random(0, 2)
\endif
\set c 3 * random(0, :nh - 1) + :r
SELECT p.id, p.fecha, c.nombre, sum(d.cantidad * pr.precio) AS total
FROM pedidos p
JOIN clientes c ON c.id = p.cliente_id AND c.region = p.region
JOIN detalle_pedido d ON d.pedido_id = p.id AND d.region = p.region
JOIN productos pr ON pr.id = d.producto_id
WHERE p.cliente_id = :c AND p.region = :r
GROUP BY p.id, p.fecha, c.nombre;
