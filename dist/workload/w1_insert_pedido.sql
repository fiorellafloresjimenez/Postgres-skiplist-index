-- W1: nuevo pedido con 4 lineas (una transaccion)
\set id random(1000000000, 1000000000000)
\set r :id % 3
\set c 3 * random(0, :nh - 1) + :r
BEGIN;
INSERT INTO pedidos VALUES (:id, :c, :r, current_date, 'nuevo');
INSERT INTO detalle_pedido SELECT :id::bigint * 10 + k, :id::bigint, :r, 1 + ((:id::bigint + k * 7919) % :nprod)::int, 1 + k FROM generate_series(0, 3) k;
END;
