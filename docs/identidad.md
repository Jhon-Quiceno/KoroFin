# Identidad de KoroFin

## Concepto

Una **K** de trazo grueso y puntas redondas, con una **moneda** que se separa arriba a la derecha: el valor que crece desde lo que ordenas. Geometría simple (tres trazos y un círculo), sin degradados, legible a 16 px y en un solo color. Reemplaza a la "moneda repartida por una K" (archivada como `*-v1.svg`).

## Colores

| Nombre | HEX | Uso |
|---|---|---|
| Obsidiana | `#0A0A0A` | Fondo del ícono y la app; tinta sobre claro |
| Plata | `#F5F5F5` | La K sobre fondos oscuros |
| Menta | `#6EE7B7` | Moneda sobre oscuro (`AppColors.brandMint`) |
| Esmeralda | `#059669` | Moneda sobre claro (`AppColors.brandEmerald`) |

El verde es el único acento: nunca colorees la K.

## Tipografía

Nombre `KoroFin` en **Geist** semibold (600), convertido a trazos en los lockups (`make_lockup.py`). En la app se escribe con el tema.

## Zona de seguridad y tamaños

- Espacio libre mínimo alrededor: el ancho de la moneda (52 u de 256, ~20 % del alto del símbolo).
- Mínimo: 16 px el símbolo; 80 px de ancho el lockup. Por debajo, usa la versión monocroma.
- Ícono de Android: símbolo al 48 % del lienzo adaptativo, dentro del círculo seguro de 66/108 dp.

## Usos correctos

- Símbolo a color sobre `#0A0A0A` o sobre blanco (maestro / reversed).
- Monocromo (`-black` / `-white`) sobre fotos o fondos que no sean sólidos del sistema.
- Íconos temáticos de Android 13+: variante monocroma incluida.

## Usos incorrectos

- Rotarlo, estirarlo o inclinarlo; colorear la K; poner la moneda de otro color.
- Sombras, degradados, contornos o efectos de vidrio sobre el símbolo.
- Fondos que no contrasten o sobre fotos sin base sólida.
- Reescribir el nombre con otra fuente.

## Archivos y regeneración

Fuentes en `design/identidad/`; en la app `KoroMark` (`korofin_mobile/lib/widgets/brand/koro_mark.dart`) dibuja la misma geometría. Íconos: `python tool/brand/make_icons.py` (Pillow). Lockups: `python tool/brand/make_lockup.py` (fonttools).
