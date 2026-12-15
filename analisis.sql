-- =====================================================================
-- CAPSTONE POSTGRESQL · LEON MOTORS · analisis.sql
-- Análisis exploratorio de ventas 2025. Base: capstone_project.
-- Requisito: haber ejecutado estructura.sql.
--
-- Cómo ejecutarlo: psql -U postgres -d capstone_project -f analisis.sql
-- En DBeaver: Ctrl + Enter ejecuta una consulta; Alt + X, todo el script.
--
-- Convención: los comentarios explican el POR QUÉ de cada decisión de
-- negocio, no el qué hace el código. Los resultados interpretados están
-- en el README.md.
-- =====================================================================

-- #####################################################################
-- PARTE 1 · EXPLORACIÓN Y LIMPIEZA
-- #####################################################################

-- 1.1 Tamaño y rango temporal del dataset.
--     Antes de analizar hay que saber sobre cuánto período y cuántos
--     clientes estamos opinando; si no, las conclusiones no se pueden acotar.

SELECT COUNT(*)                     AS total_pedidos,
       COUNT(DISTINCT cliente_id)   AS clientes_que_compraron,
       MIN(fecha_pedido)            AS primer_pedido,
       MAX(fecha_pedido)            AS ultimo_pedido
FROM pedidos;

-- 1.2 Control anti "explosión de filas".
--     pedidos -> clientes y pedidos -> productos son relaciones N a 1,
--     así que unir las 3 tablas NO debería cambiar la cantidad de filas.
--     Si "filas_tras_join" difiere de "pedidos", hay un problema de llaves.

SELECT 'pedidos (sin join)' AS control, COUNT(*) AS filas FROM pedidos
UNION ALL
SELECT 'pedidos + clientes + productos', COUNT(*)
FROM pedidos p
JOIN clientes  c  ON c.cliente_id  = p.cliente_id
JOIN productos pr ON pr.producto_id = p.producto_id;

-- 1.3 Nulos en las columnas críticas (precio y fecha).
--     COUNT(*) FILTER cuenta cuántas filas cumplen una condición sin
--     necesidad de CASE; el porcentaje nos dice si el problema es
--     marginal o si compromete el análisis.

SELECT COUNT(*)                                             AS total_pedidos,
       COUNT(*) FILTER (WHERE precio_unitario IS NULL)      AS precio_nulo,
       ROUND(100.0 * COUNT(*) FILTER (WHERE precio_unitario IS NULL) / COUNT(*), 1) AS pct_precio_nulo,
       COUNT(*) FILTER (WHERE fecha_pedido IS NULL)         AS fecha_nula,
       ROUND(100.0 * COUNT(*) FILTER (WHERE fecha_pedido IS NULL) / COUNT(*), 1)    AS pct_fecha_nula
FROM pedidos;

-- 1.4 Nulos en una columna NO crítica (ciudad del cliente).
--     No frena ningún análisis, pero si en algún momento agrupamos por
--     ciudad, los NULL aparecerían como una fila "vacía" confusa.

SELECT COALESCE(ciudad, 'Sin dato') AS ciudad,
       COUNT(*)                     AS clientes
FROM clientes
GROUP BY COALESCE(ciudad, 'Sin dato')
ORDER BY clientes DESC;

-- 1.5 Verificación de tipos de datos.
--     Las fechas deben ser DATE y el dinero NUMERIC; si fueran TEXT o
--     FLOAT, los cálculos por mes o las sumas de dinero darían error o
--     errores de redondeo.

SELECT table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('clientes', 'productos', 'pedidos')
ORDER BY table_name, ordinal_position;

-- 1.6 ¿Cuánto sesgaría ignorar los nulos de precio?
--     SUM ignora los NULL: si no rescatamos el precio, esos pedidos
--     aportarían $0 a la facturación y subestimaríamos los ingresos.
--     Rescatamos el dato con el precio de lista del producto.

SELECT SUM(p.cantidad * p.precio_unitario)                          AS ingresos_ignorando_nulos,
       SUM(p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista)) AS ingresos_con_coalesce,
       SUM(p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista))
         - SUM(p.cantidad * p.precio_unitario)                      AS ingresos_subestimados
FROM pedidos p
JOIN productos pr ON pr.producto_id = p.producto_id
WHERE p.estado = 'entregado';

-- Se filtra estado = 'entregado' porque un pedido cancelado no es un
-- ingreso real; incluirlo inflaría las ventas.

-- #####################################################################
-- PARTE 2 · PREGUNTAS DE NEGOCIO
-- Todas las consultas parten de la misma lógica de "venta limpia":
--   · solo pedidos entregados (los cancelados no generan ingreso)
--   · monto = cantidad x COALESCE(precio_unitario, precio_lista)
-- #####################################################################

-- ---------------------------------------------------------------------
-- 2.1 TOP 5 CLIENTES POR GASTO TOTAL  (GROUP BY + SUM)
--     Pregunta de negocio: ¿quiénes son los clientes que más facturan?
--     Sirve para definir un programa de fidelización o atención prioritaria.
-- ---------------------------------------------------------------------

WITH ventas AS (
    SELECT p.cliente_id,
           p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista) AS monto
    FROM pedidos p
    JOIN productos pr ON pr.producto_id = p.producto_id
    WHERE p.estado = 'entregado'
)
SELECT c.cliente_id,
       c.nombre,
       COALESCE(c.ciudad, 'Sin dato') AS ciudad,
       COUNT(*)                       AS pedidos,
       SUM(v.monto)                   AS gasto_total
FROM ventas v
JOIN clientes c ON c.cliente_id = v.cliente_id
GROUP BY c.cliente_id, c.nombre, c.ciudad
ORDER BY gasto_total DESC, c.cliente_id      -- cliente_id desempata para que el resultado sea estable
LIMIT 5;

-- 2.1b ¿Cuánto pesan esos 5 clientes sobre el total?
--      Un top 5 solo cobra sentido de negocio si sabemos qué porcentaje de
--      la facturación concentra (riesgo de depender de pocos clientes).

WITH ventas AS (
    SELECT p.cliente_id,
           p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista) AS monto
    FROM pedidos p
    JOIN productos pr ON pr.producto_id = p.producto_id
    WHERE p.estado = 'entregado'
),
gasto_por_cliente AS (
    SELECT cliente_id, SUM(monto) AS gasto_total
    FROM ventas
    GROUP BY cliente_id
),
top5 AS (
    SELECT gasto_total
    FROM gasto_por_cliente
    ORDER BY gasto_total DESC
    LIMIT 5
)
SELECT (SELECT SUM(gasto_total) FROM top5)               AS facturacion_top5,
       (SELECT SUM(gasto_total) FROM gasto_por_cliente)  AS facturacion_total,
       ROUND(100.0 * (SELECT SUM(gasto_total) FROM top5)
                   / (SELECT SUM(gasto_total) FROM gasto_por_cliente), 1) AS pct_del_total;

-- ---------------------------------------------------------------------
-- 2.2 VENTAS TOTALES POR MES  (funciones de fecha)
--     Pregunta de negocio: ¿hay estacionalidad? ¿en qué meses conviene
--     reforzar stock y campañas?
-- ---------------------------------------------------------------------

WITH ventas AS (
    SELECT p.fecha_pedido,
           p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista) AS monto
    FROM pedidos p
    JOIN productos pr ON pr.producto_id = p.producto_id
    WHERE p.estado = 'entregado'
      AND p.fecha_pedido IS NOT NULL   -- sin fecha no se puede ubicar el pedido en un mes; se informa aparte (2.2b)
)
SELECT DATE_TRUNC('month', fecha_pedido)::DATE AS mes,     -- DATE_TRUNC deja el mes ordenable cronológicamente
       COUNT(*)                                AS pedidos,
       SUM(monto)                              AS ventas_totales
FROM ventas
GROUP BY DATE_TRUNC('month', fecha_pedido)
ORDER BY mes;

-- 2.2b Ventas que quedaron fuera del análisis mensual por no tener fecha.
--      Hay que cuantificar lo que excluimos para poder decir cuánto
--      confiar en el análisis mensual.

SELECT COUNT(*)                                                    AS pedidos_sin_fecha,
       SUM(p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista)) AS monto_sin_fecha
FROM pedidos p
JOIN productos pr ON pr.producto_id = p.producto_id
WHERE p.estado = 'entregado'
  AND p.fecha_pedido IS NULL;

-- ---------------------------------------------------------------------
-- 2.3 LOS 3 PRODUCTOS MENOS VENDIDOS
--     Pregunta de negocio: ¿qué productos conviene liquidar, rediseñar
--     o discontinuar?
-- ---------------------------------------------------------------------
-- Usamos LEFT JOIN desde productos: con INNER JOIN, los productos que
-- nunca se vendieron desaparecerían y justamente ESOS son los menos
-- vendidos (la "pérdida silenciosa" de datos).

SELECT pr.producto_id,
       pr.nombre,
       pr.categoria,
       COALESCE(SUM(p.cantidad), 0) AS unidades_vendidas   -- COALESCE: sin ventas el SUM da NULL y queremos ver 0
FROM productos pr
LEFT JOIN pedidos p
       ON p.producto_id = pr.producto_id
      AND p.estado = 'entregado'   -- el filtro va en el ON (no en el WHERE) para NO descartar los productos sin pedidos
GROUP BY pr.producto_id, pr.nombre, pr.categoria
ORDER BY unidades_vendidas ASC, pr.producto_id   -- desempate por id para que el resultado sea estable
LIMIT 3;

-- ---------------------------------------------------------------------
-- 2.4 RANKING DE PEDIDOS POR CATEGORÍA  (Window Function: RANK)
--     Pregunta de negocio: ¿cuáles son los 3 pedidos de mayor valor en
--     cada categoría? Sirve para detectar compras corporativas o mayoristas.
-- ---------------------------------------------------------------------
-- PARTITION BY categoria reinicia el ranking en cada categoría;
-- RANK() (y no ROW_NUMBER) respeta los empates: dos pedidos del mismo
-- monto comparten posición.

WITH ventas AS (
    SELECT p.pedido_id,
           pr.categoria,
           pr.nombre AS producto,
           p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista) AS monto
    FROM pedidos p
    JOIN productos pr ON pr.producto_id = p.producto_id
    WHERE p.estado = 'entregado'
),
ranking AS (
    SELECT categoria, pedido_id, producto, monto,
           RANK() OVER (PARTITION BY categoria ORDER BY monto DESC) AS posicion
    FROM ventas
)
SELECT categoria, posicion, pedido_id, producto, monto
FROM ranking
WHERE posicion <= 3        -- el filtro por ranking debe ir fuera de la CTE: no se puede usar RANK() en el WHERE directo
ORDER BY categoria, posicion, pedido_id;

-- #####################################################################
-- PARTE 3 · ANÁLISIS COMPLEMENTARIOS
-- #####################################################################

-- 3.1 Participación de cada categoría en la facturación.
--     SUM(...) OVER () calcula el total general sin colapsar las filas,
--     así obtenemos el porcentaje en la misma consulta.

WITH ventas AS (
    SELECT pr.categoria,
           p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista) AS monto
    FROM pedidos p
    JOIN productos pr ON pr.producto_id = p.producto_id
    WHERE p.estado = 'entregado'
),
por_categoria AS (
    SELECT categoria, SUM(monto) AS ventas
    FROM ventas
    GROUP BY categoria
)
SELECT categoria,
       ventas,
       ROUND(100.0 * ventas / SUM(ventas) OVER (), 1) AS pct_del_total
FROM por_categoria
ORDER BY ventas DESC;

-- 3.2 Evolución mensual con total acumulado y variación vs. mes anterior.
--     El acumulado muestra el avance hacia la meta anual; LAG compara cada
--     mes con el anterior para detectar caídas (alertas comerciales).

WITH ventas_mensuales AS (
    SELECT DATE_TRUNC('month', p.fecha_pedido)::DATE AS mes,
           SUM(p.cantidad * COALESCE(p.precio_unitario, pr.precio_lista)) AS ventas
    FROM pedidos p
    JOIN productos pr ON pr.producto_id = p.producto_id
    WHERE p.estado = 'entregado'
      AND p.fecha_pedido IS NOT NULL
    GROUP BY DATE_TRUNC('month', p.fecha_pedido)
)
SELECT mes,
       ventas,
       SUM(ventas) OVER (ORDER BY mes)                                   AS ventas_acumuladas,
       ROUND(100.0 * (ventas - LAG(ventas) OVER (ORDER BY mes))
                   / LAG(ventas) OVER (ORDER BY mes), 1)                 AS variacion_pct_vs_mes_anterior
FROM ventas_mensuales
ORDER BY mes;

