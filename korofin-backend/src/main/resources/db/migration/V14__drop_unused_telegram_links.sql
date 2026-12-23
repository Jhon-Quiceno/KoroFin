-- La V12 ya borraba esta tabla, pero en producción hubo que recrearla vacía a mano durante ese
-- despliegue para que la versión anterior pudiera arrancar. Ninguna versión publicada la usa ya.
DROP TABLE IF EXISTS telegram_links;
