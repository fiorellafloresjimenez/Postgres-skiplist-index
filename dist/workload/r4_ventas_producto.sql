-- R4: agregado global por producto (atributo que no es clave de fragmentacion)
\set p random(1, :nprod)
SELECT sum(cantidad) FROM detalle_pedido WHERE producto_id = :p;
