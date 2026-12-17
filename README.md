# Análisis exploratorio de ventas de Leon Motors con PostgreSQL

Proyecto final (Capstone) del curso de SQL con PostgreSQL. Se analiza un año de ventas de un e-commerce ficticio para responder qué clientes sostienen el negocio, cómo evolucionan las ventas, qué productos no rotan y dónde están los pedidos de mayor valor.

> **Aclaración:** los datos son **sintéticos**, generados con `generate_series` dentro de `estructura.sql`. Sirven para demostrar la técnica; los hallazgos no corresponden a ningún negocio real.

## 1. Problema de negocio.

La dirección de Leon Motors cierra 2025 y necesita decidir dónde poner esfuerzo comercial en 2026. Las preguntas que guían el análisis son:

1. ¿Quiénes son los clientes que más facturan y cuánto depende el negocio de ellos?
2. ¿Cómo evolucionaron las ventas mes a mes?
3. ¿Qué productos casi no se venden?
4. ¿Cuáles son los pedidos de mayor valor en cada categoría?
5. ¿Qué categorías explican la facturación?
6. ¿Cómo fue el avance acumulado del año y qué meses cayeron respecto del anterior?

## 2. Dataset

Tres tablas relacionadas. Cada pedido contiene un único producto (simplificación para trabajar con las 3 tablas de la consigna; en un sistema real habría una tabla de detalle de pedido).

Contenido:

60 Clientes de 6 ciudades; algunos sin ciudad cargada.
5 productos en cada una de 4 categorías: Suspensión, Motor, Frenos y Accesorios.
500 Pedidos de todo 2025, con estados entregado y cancelado

## 3. Estructura del repositorio.

Qué contiene:
"estructura.sql" > Creación de tablas con tipos y restricciones, índices sobre claves foráneas y carga de datos.

"analisis.sql" > Diagnóstico y limpieza, las preguntas de negocio y dos análisis complementarios, todo comentado.

"README.md" > Este documento

## 4. Cómo ejecutar.

Requisitos: PostgreSQL 14 o superior (probado en PostgreSQL 16) y psql o DBeaver.

Con psql:
psql -U postgres -c "CREATE DATABASE capstone_project;"
psql -U postgres -d capstone_project -f estructura.sql
psql -U postgres -d capstone_project -f analisis.sql

La última sentencia de estructura.sql muestra el control de carga: 60 clientes, 20 productos y 500 pedidos.

Con DBeaver:
Conectarse a la base postgres y ejecutar CREATE DATABASE capstone_project;.
Editar la conexión y cambiar la base a capstone_project.
Abrir estructura.sql y ejecutarlo como script (Alt + X).
Abrir analisis.sql y ejecutar cada consulta con Ctrl + Enter (o todo con Alt + X: cada resultado se abre en su pestaña).

## 5. Limpieza de datos. 

Antes de analizar se revisaron nulos en las columnas críticas, el control de JOIN y los tipos de datos (consultas 1.1 a 1.6 de analisis.sql).

Problema detectado      |      Cantidad     |                       Tratamiento                       | Por qué 
precio_unitario nulo    | 29 pedidos (5,8%) | Se completa con COALESCE(precio_unitario, precio_lista) | SUM ignora los nulos: sin este                            |                   |                                                         | paso la facturación se subestima                          |                   |                                                         | en $ 5.632.500 (7,9%)
fecha_pedido nula       | 10 pedidos (2,0%) | Se excluyen del análisis mensual y se informan aparte   | Sin fecha no se pueden ubicar en                          |                   | ($ 445.500, 0,6% de la facturación)                     | un mes, y no conviene inventarla                          |                   |                                                         |
Pedidos cancelados      | 38 pedidos (7,6%) | Se excluyen de todas las métricas de ventas             | No son ingreso real
ciudad nula en clientes |    6 clientes     | Se muestra como Sin dato con COALESCE                   | Evita una fila vacía al agrupar                           |                   |                                                         | por ciudad

Otros controles: 
Tipos de datos: las fechas son DATE y los importes NUMERIC(20,2). NUMERIC evita los errores de redondeo de FLOAT en dinero.
Explosión de filas: unir pedidos, clientes y productos devuelve las mismas 500 filas que pedidos solo, así que no hay duplicados por problemas de llaves.
Cobertura: los pedidos van del 2025-01-01 al 2025-12-27 y 42 de los 60 clientes (70%) compraron al menos una vez.
La venta "limpia" se define igual en todas las consultas: pedidos entregado, con monto = cantidad × COALESCE(precio_unitario, precio_lista). 
La facturación total resultante es de $ 70.968.330.

## 6. Hallazgos

# 6.1 Dos clientes concentran casi la mitad de la facturación (consultas 2.1 y 2.1b)

Puesto  |           Cliente          |    Ciudad    | Pedidos | Gasto total
1       | Mateo Sánchez (id 1)       | Luis Guillón |    77   | $ 16.171.840
2       | Valentina Martínez (id 4)  | Buenos Aires |    77   | $ 14.787.110
3       | Valentina Gómez (id 54)    | Sin dato     |    8    | $ 2.694.650
4       | Valentina González (id 24) | Monte Grande |    7    | $ 2.446.650 
5       | Sofía Gómez (id 42)        | Monte Grande |    8    | $ 2.183.360

Los 5 clientes suman $ 38.283.610, el 53,9% de la facturación. 
Pero la concentración está en los dos primeros: 43,6% entre los dos, con 77 pedidos cada uno, mientras que el resto del top 5 compró entre 7 y 8 veces. 

El negocio depende de dos cuentas muy intensivas, y perder a cualquiera de ellas se notaría de inmediato.

# 6.2 Ventas por mes: sin estacionalidad clara y con un cierre de año débil (consulta 2.2)

Mes | Pedidos |    Ventas   | Mes | Pedidos |   Ventas
Ene |    44   | $ 6.610.360 | Jul |    39   | $ 6.451.670
Feb |    32   | $ 5.219.330 | Ago |    39   | $ 5.019.460
Mar |    37   | $ 4.629.330 | Sep |    36   | $ 5.840.580
Abr |    39   | $ 6.492.810 | Oct |    38   | $ 6.436.430
May |    44   | $ 7.830.130 | Nov |    34   | $ 5.114.720
Jun |    37   | $ 5.839.030 | Dic |    33   | $ 5.038.980

Las ventas con fecha del año suman $ 70.522.830, con un promedio de $ 5,88 millones por mes. 
Mayo fue el mejor mes y vendió cerca de un 70 % más que marzo, el más bajo. 
Los tres peores meses fueron marzo, agosto y diciembre: para un e-commerce, un cierre de año flojo merece revisarse (campañas, stock o competencia). 
Con datos de un solo año todavía no se puede confirmar estacionalidad.

# 6.3 Dos accesorios no vendieron ninguna unidad (consulta 2.3)

Producto           | Categoría  | Unidades vendidas
Microfibra húmeda  | Accesorios | 0
Caja de fusibles   | Accesorios | 0
Múltiple de escape | Motor      | 66

Los dos productos sin ventas son de la misma categoría y representan el 40% de sus artículos. 
Aparecen únicamente porque la consulta parte de productos con LEFT JOIN: con un INNER JOIN desde pedidos habrían desaparecido del resultado. 
El tercer producto menos vendido (66 unidades) ya tiene rotación, así que el problema real son los dos accesorios sin ventas.

# 6.4 Los pedidos más grandes son compras de volumen del producto más caro (consulta 2.4)

Los 3 pedidos de mayor valor de cada categoría, rankeados con RANK() OVER (PARTITION BY categoria ORDER BY monto DESC):

Categoría  |                1.º              |    2.º    |    3.º
Motor      | $ 890.000 (Kit de distribución) | $ 890.000 | $ 836.600
Suspensión | $ 696.000 (Amortiguador)        | $ 667.000 | $ 652.500
Frenos     | $ 625.000 (Juego de discos)     | $ 587.500 | $ 562.500
Accesorios | $ 51.450 (Juego de escobillas)  | $ 50.400  | $ 48.300

En cada categoría el podio lo ocupa el producto de mayor precio de lista, comprado en cantidades altas. 
No lo explican los descuentos fuertes sino el volumen, lo que sugiere que las ofertas por cantidad pueden funcionar en esos productos.

# 6.5 Suspensión, Motor y Frenos explican el 98% de las ventas (consulta 3.1)

Categoría  |    Ventas    | % del total
Suspensión | $ 25.160.680 | 35,5%
Motor      | $ 22.447.100 | 31,6%
Frenos     | $ 21.940.320 | 30,9%
Accesorios | $ 1.420.230  | 2,0%

Cada categoría tiene 5 productos (25% del catálogo), pero Suspensión factura el 35,5% y Accesorios solo el 2,0%. 
Accesorios es la categoría de menor peso y además tiene los dos productos sin ventas.

# 6.6 Evolución mensual y caídas (consulta 3.2)

El acumulado llega a $ 70.522.830 en diciembre. 
Las variaciones contra el mes anterior son volátiles, con cuatro caídas superiores al 20%: febrero (-21,0%), junio (-25,4%), agosto (-22,2%) y noviembre (-20,5%), y una suba de 40,3% en abril seguida de 20,6% en mayo. 
Los meses con caídas fuertes pueden ser un buen punto de partida para revisar acciones comerciales.

## 7. Conclusiones y recomendaciones

Reducir la dependencia de dos clientes. 
Los clientes 1 y 4 aportan el 43,6% de las ventas. 
Conviene entender si son compradores mayoristas o recurrentes, atenderlos de forma diferenciada y, a la vez, activar a los 18 clientes registrados que nunca compraron.

Revisar los dos accesorios sin ventas antes de discontinuarlos. 
Hay que confirmar que estén publicados y visibles en el sitio: un producto sin ventas puede ser un problema de catálogo y no de demanda.

Investigar el cierre de año. 
Agosto y diciembre están entre los tres meses más bajos del año (con noviembre muy cerca en cuarto lugar); habría que revisar si hubo campañas y stock disponible en esos meses.

Probar ofertas por cantidad en los productos de mayor precio de cada categoría, donde ya se concentran las compras más grandes.

## 8. Limitaciones

Los datos son sintéticos y cubren un solo año, así que las tendencias no se pueden generalizar.
Cada pedido tiene un solo producto; en un caso real habría que modelar un detalle de pedido.
Los precios faltantes se completaron con el precio de lista; si hubo descuentos, la facturación real puede ser algo menor.
No hay costos ni devoluciones, por lo que el análisis habla de facturación y no de rentabilidad.

## 9. Herramientas

PostgreSQL 16 · DBeaver · SQL: GROUP BY, LEFT JOIN, CTE (WITH), COALESCE, DATE_TRUNC, funciones de ventana (RANK, SUM OVER, LAG).
