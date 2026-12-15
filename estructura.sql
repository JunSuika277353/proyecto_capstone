-- =====================================================================
-- CAPSTONE POSTGRESQL · LEON MOTORS · estructura.sql
-- Crea las tablas clientes, productos y pedidos y carga los datos.
-- Los datos son SINTÉTICOS y se generan con generate_series: no hace
-- falta descargar ningún archivo y el resultado es siempre el mismo.
--
-- CÓMO EJECUTARLO
--   1) Crear la base (conectado a "postgres", fuera de este script):
--        CREATE DATABASE capstone_project;
--   2) Conectarse a capstone_project y ejecutar este archivo completo:
--        psql -U postgres -d capstone_project -f estructura.sql
--      En DBeaver: abrir el archivo con la conexión a capstone_project
--      y ejecutarlo como script con Alt + X.
--
-- Es re-ejecutable: borra y recrea las tablas cada vez.
-- =====================================================================
-- ---------------------------------------------------------------------
-- 0. Limpieza previa (el orden importa: primero la tabla que tiene las FK).
-- ---------------------------------------------------------------------

DROP TABLE IF EXISTS pedidos;
DROP TABLE IF EXISTS productos;
DROP TABLE IF EXISTS clientes;

-- ---------------------------------------------------------------------
-- 1. Estructura: tipos de datos pensados para el análisis.
--    DATE para fechas (permite DATE_TRUNC / agrupar por mes).
--    NUMERIC(20,2) para dinero (FLOAT causa errores de redondeo).
-- ---------------------------------------------------------------------

CREATE TABLE clientes (
    cliente_id     	SERIAL       	PRIMARY KEY,
    nombre         	VARCHAR(100) 	NOT NULL,
    email          	VARCHAR(150) 	NOT NULL UNIQUE,
    ciudad         	VARCHAR(60), 	-- nullable a propósito: puede haber clientes sin ciudad cargada.
    fecha_registro 	DATE         	NOT NULL
);

CREATE TABLE productos (
    producto_id  	SERIAL        	PRIMARY KEY,
    nombre       	VARCHAR(100)  	NOT NULL,
    categoria    	VARCHAR(50)   	NOT NULL,
    precio_lista 	NUMERIC(20,2) 	NOT NULL CHECK (precio_lista >= 0)
);

CREATE TABLE pedidos (
    pedido_id       SERIAL        	PRIMARY KEY,
    cliente_id      INT           	NOT NULL REFERENCES clientes(cliente_id),
    producto_id     INT           	NOT NULL REFERENCES productos(producto_id),
    fecha_pedido    DATE,         	-- nullable a propósito: dato "sucio" para la etapa de limpieza.
    cantidad        INT           	NOT NULL CHECK (cantidad > 0),
    precio_unitario NUMERIC(10,2),	-- nullable a propósito: dato "sucio" para la etapa de limpieza.
    estado          VARCHAR(20)   	NOT NULL DEFAULT 'pendiente'
);

-- ---------------------------------------------------------------------
-- 1b. Índices sobre las claves foráneas de pedidos
--     Se indexan solo las columnas que se usan en los JOIN del análisis.
--     Con 500 filas no hay diferencia medible, pero en un dataset real
--     (miles o millones de pedidos) evitan recorrer la tabla completa.
-- ---------------------------------------------------------------------

CREATE INDEX idx_pedidos_cliente  ON pedidos (cliente_id);
CREATE INDEX idx_pedidos_producto ON pedidos (producto_id);

-- ---------------------------------------------------------------------
-- 2. Datos: productos (20 productos, 5 por categoría)
--    Los productos 19 y 20 NO tendrán pedidos (sirven para ver la
--    diferencia entre INNER JOIN y LEFT JOIN en "menos vendidos").
-- ---------------------------------------------------------------------

INSERT INTO productos (nombre, categoria, precio_lista) VALUES
    ('Amortiguador',     'Suspensión', 145000.00),
    ('Espiral',        'Suspensión', 88000.00),
    ('Parrilla',         'Suspensión', 62000.00),
    ('Barra de torsión',         'Suspensión', 22000.00),
    ('Cazoleta',            'Suspensión', 18000.00),
    ('Junta de tapa de cilindros',        'Motor',       54000.00),
    ('Válvula de admisión', 'Motor',       11000.00),
    ('Múltiple de escape',    'Motor',       63000.00),
    ('Kit de bujías',  'Motor',       30000.00),
    ('Kit de distribución',            'Motor',       178000.00),
    ('Juego de discos',       'Frenos',    125000.00),
    ('Kit de pastillas',      'Frenos',    31000.00),
    ('Juego de tambores',        'Frenos',    89000.00),
    ('Cáliper',          'Frenos',     78500.00),
    ('Líquido de frenos',   'Frenos',    12000.00),
    ('Juego de escobillas',           'Accesorios',      10500.00),
    ('Lámpara H7',             'Accesorios',      8000.00),
    ('Pinito aromatizante',           'Accesorios',      3000.00),
    ('Microfibra húmeda',     'Accesorios',      5000.00),
    ('Caja de fusibles',  'Accesorios',      2000.00);

-- ---------------------------------------------------------------------
-- 3. Datos: clientes (60 clientes generados de forma determinística:
--    cada vez que ejecutes el script obtenés EXACTAMENTE los mismos datos).
-- ---------------------------------------------------------------------

INSERT INTO clientes (nombre, email, ciudad, fecha_registro)
SELECT
    (ARRAY['Lucía','Mateo','Sofía','Joaquín','Valentina','Benjamín','Camila','Santiago','Martina','Tomás'])[1 + (i % 10)]
        || ' ' ||
    (ARRAY['González','Rodríguez','Fernández','López','Martínez','Pérez','Gómez','Sánchez','Díaz','Romero','Torres','Álvarez'])[1 + ((i * 7) % 12)],
    'cliente' || LPAD(i::TEXT, 3, '0') || '@leonmotors.com',
    -- cada 9no cliente queda sin ciudad (NULL) para practicar COALESCE
    CASE WHEN i % 9 = 0 THEN NULL
         ELSE (ARRAY['Monte Grande','Luis Guillón','Llavallol','Lomas de Zamora','Buenos Aires','Ezeiza'])[1 + (i % 6)]
    END,
    DATE '2024-01-01' + ((i * 13) % 300)
FROM generate_series(1, 60) AS i;

-- ---------------------------------------------------------------------
-- 4. Datos: pedidos (500 pedidos durante todo 2025)
--    Reglas de generación (para que sepas qué "defectos" tiene el dataset):
--      · ~6%  de pedidos con precio_unitario NULL  -> se rescata con precio_lista
--      · ~2%  de pedidos con fecha_pedido  NULL    -> no se pueden ubicar en un mes
--      · ~8%  de pedidos 'cancelado'               -> no son ingreso real
--      · Los clientes 1 y 4 compran mucho más que el resto (los "leales")
--      · Los productos 19 y 20 nunca se piden
-- ---------------------------------------------------------------------

INSERT INTO pedidos (cliente_id, producto_id, fecha_pedido, cantidad, precio_unitario, estado)
SELECT
    -- 1 de cada 3 pedidos se concentra en los clientes 1 y 4 ("leales"); el resto se reparte entre los 60
    CASE WHEN i % 3 = 0 THEN 1 + (i % 6)
         ELSE 1 + ((i * 37) % 60)
    END                                                       AS cliente_id,
    -- solo productos 1..18 (los 19 y 20 quedan sin ventas); algunos con más rotación
    CASE WHEN i % 5 = 0 THEN 1 + ((i * 3) % 7)
         ELSE 1 + ((i * 11) % 18)
    END                                                       AS producto_id,
    CASE WHEN i % 50 = 0 THEN NULL
         ELSE DATE '2025-01-01' + ((i * 5) % 365)
    END                                                       AS fecha_pedido,
    1 + (i % 5)                                               AS cantidad,
    NULL                                                      AS precio_unitario,   -- se completa abajo
    CASE WHEN i % 13 = 0 THEN 'cancelado' ELSE 'entregado' END AS estado
FROM generate_series(1, 500) AS i;

-- precio_unitario = precio de lista con un descuento variable de 0% a 20%;
-- cada 17mo pedido queda con NULL (dato faltante simulado)
UPDATE pedidos p
SET precio_unitario = CASE WHEN p.pedido_id % 17 = 0 THEN NULL
                           ELSE ROUND(pr.precio_lista * (1 - ((p.pedido_id * 7) % 11) * 0.02), 2)
                      END
FROM productos pr
WHERE pr.producto_id = p.producto_id;

-- ---------------------------------------------------------------------
-- 5. Verificación rápida de la carga (deberías ver 60 / 20 / 500)
-- ---------------------------------------------------------------------

SELECT 'clientes'  AS tabla, COUNT(*) AS filas FROM clientes
UNION ALL
SELECT 'productos',          COUNT(*)          FROM productos
UNION ALL
SELECT 'pedidos',            COUNT(*)          FROM pedidos;

