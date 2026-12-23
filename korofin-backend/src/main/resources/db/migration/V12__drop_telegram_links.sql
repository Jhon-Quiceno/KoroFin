-- Telegram se descartó como canal: ningún usuario llegó a vincular un chat (la tabla estaba vacía en
-- producción) y nada la referencia.
DROP TABLE IF EXISTS telegram_links;
