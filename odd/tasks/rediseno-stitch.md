# Rediseño de la app móvil (Stitch "Smart Finance Platform")
Rama: feat/rediseno-stitch · Entrega: PR a develop, luego main (dispara Mobile Distribute) · Test: flutter analyze + flutter test + capturas visuales (test/visual)

## Specs
- S1: "ambos modos" (claro y oscuro) con el diseño de Stitch.
- S2: "deben cambiar todas las pantallas, si no que hay solo se hicieron esas, implementalas".
- S3: "solamente me avisas cuando todo lo hayas terminado y este en produccion".
- S4: pruebas visuales antes de producción sin que el usuario corra el proyecto (usar mobile-agent-testers si sirve, o alternativa que genere video/capturas).
- Especificación de diseño: docs/diseno-rediseno.md

## Tasks
- T1 Tema base (colores, tipografías empaquetadas, radios, ThemeData, GlassCard) — inline
- T2 Widgets compartidos (lib/widgets/**, shell, splash) — delegada
- T3 Dashboard + notificaciones — delegada
- T4 Movimientos + quick add + categorías — delegada
- T5 Deudas (debts_hub) — delegada
- T6 Asistente IA + reportes — delegada
- T7 Auth + ajustes + importar + recibo + Nequi — delegada
- T8 Harness de capturas visuales (claro/oscuro) — inline
- T9 Integración, análisis, tests, revisión visual, PR, producción

## Log
L1 (2026-12-21, usuario): ambos modos, ojo, deben cambiar todas las pantallas, si no que hay solo se hicieron esas, implementalas, si necesitas algo me dices, solamente me avisas cuando todo lo hayas terminado y este en produccion, ahí lo voy a revisar ya que no tengo para realizar pruebas.
Ruta declarada: T2-T7 delegadas (6 unidades independientes con superficies de edición disjuntas, varios cientos de líneas cada una).
