-- W3: actualizar el precio de un producto (replicado en E1, centralizado en E2)
\set p random(1, :nprod)
SELECT upd_precio(:p);
