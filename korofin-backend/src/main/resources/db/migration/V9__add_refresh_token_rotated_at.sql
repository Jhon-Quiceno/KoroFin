-- Margen de gracia en la detección de reuso (ver RefreshTokenService): distingue un token revocado
-- por ROTACIÓN (rotated_at no nulo) de uno revocado por logout/cambio de contraseña/revocación de
-- familia. Migración aditiva y nullable: las filas existentes quedan con NULL, es decir sin margen
-- de gracia (comportamiento anterior: reuso => revocar la familia).

ALTER TABLE refresh_tokens ADD COLUMN rotated_at TIMESTAMPTZ;
