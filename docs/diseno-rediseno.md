# Rediseño de la app móvil — "Premium Fintech OS"

Fuente: proyecto de Stitch **Smart Finance Platform** (sistema de diseño
"Premium Fintech OS" y 4 pantallas: Dashboard Principal, Deudas y Servicios,
Módulo IA & Insights, Módulo de Gastos). La app debe verse así **en modo oscuro
y en modo claro**, en **todas** las pantallas, no solo en las 4 diseñadas.

## Dirección visual

Interfaz fintech técnica y de lujo discreto: **modo oscuro premium con
glassmorphism**. Fondo casi negro, capas de vidrio translúcido, cifras grandes y
nítidas, color solo donde hay significado. Sensación de instrumento: metal frío,
vidrio pulido, luz reactiva. Sin sombras de elevación clásicas: la profundidad
se logra con capas translúcidas y bordes de luz.

El modo claro es la inversión "plata y obsidiana": fondo plata, tarjetas blancas
con borde fino, acento obsidiana. Misma estructura, mismas formas.

## Tokens (ya implementados en `lib/theme/`)

Nunca escribir colores a mano: usar `context.koroColors` (`KoroFinColors`).

| Token | Oscuro | Claro | Uso |
| --- | --- | --- | --- |
| `background` | `#0A0A0A` | `#F4F5F7` | Fondo de pantalla (nivel 0) |
| `surface` | `#121212` | `#FFFFFF` | Contenedores sólidos |
| `surfaceElevated` | `#201F1F` | `#EBEDF0` | Campos, chips, burbujas |
| `surfaceHighest` | `#353535` | `#CBD1D9` | Pistas de progreso, divisores fuertes |
| `foreground` | `#E5E2E1` | `#0F172A` | Texto principal |
| `mutedForeground` | `#94A3B8` | `#64748B` | Texto secundario y etiquetas |
| `border` / `borderStrong` | `#2B2B2B` / `#444749` | `#E2E5EA` / `#CBD1D9` | Bordes |
| `accent` + `onAccent` | `#F8FAFC` + `#0A0A0A` | `#0F172A` + `#FFFFFF` | Acción principal (botón, selección). **El texto/ícono sobre `accent` va en `onAccent`, nunca `Colors.white`.** |
| `secondary` | `#94A3B8` | `#475569` | Línea de inputs, enlaces suaves |
| `success` | `#34D399` | `#059669` | Ingresos, crecimiento, éxito |
| `danger` | `#F87171` | `#DC2626` | Gastos, deuda, error |
| `warning` | `#FBBF24` | `#D97706` | Alertas, topes de presupuesto |
| `info` | `#93C5FD` | `#2563EB` | Información |
| `glassFill` / `glassFillStrong` | blanco 4 % / 8 % | blanco 70 % / 90 % | Relleno de tarjetas nivel 1 / 2 |

Clases: `AppSpacing` (ritmo de 4 px; margen lateral móvil 16; entre secciones
grandes 32-48; dentro de una sección 16) y `AppRadii` (`sm` 8, `md` 16 botones e
inputs, `lg` 24 tarjetas, `xl` 32 paneles grandes, `pill` 999). **Radio
anidado:** un elemento dentro de una tarjeta usa un radio menor que ella
(radio externo − padding).

## Tipografía (`AppTextStyles`, fuentes empaquetadas)

- Titulares, etiquetas y cifras: **Geist**; cuerpo: **Hanken Grotesk**.
- `displayLarge` 36/700, `headlineLarge` 32/600, `headlineMedium` 24/600,
  `titleLarge` 20/600, `titleMedium` 16/600, `bodyLarge` 16, `bodyMedium` 14,
  `labelMedium` 14/500, `labelSmall` 12, `caption` 11.
- **Todo monto de dinero usa estilos numéricos** (números tabulares, columnas
  alineadas): `numericLarge` (saldo, total protagonista), `numericData` (cifra de
  tarjeta), `numericSmall` (monto en fila de lista).
- Las etiquetas de sección van en mayúsculas pequeñas (`caption`/`labelSmall`
  con `mutedForeground`), por ejemplo "BALANCE ACTUAL", "SALUD FINANCIERA".

## Componentes

- **Tarjeta de vidrio:** `GlassCard` (`lib/widgets/cards/glass_card.dart`).
  Relleno translúcido + borde de 1 px con degradado vertical. Parámetros:
  `strong` (nivel 2), `accentColor` (barra de 4 px a la izquierda, para deuda
  pendiente / proyección / aviso), `onTap`, `radius`. Es el contenedor por
  defecto de cualquier bloque; no usar `Card` ni `Container` con bordes a mano.
  Fondos con desenfoque (`blur: true`) solo en barras flotantes y paneles, no en
  listas largas.
- **Botón primario:** píldora sólida `accent`/`onAccent` (ya en el tema).
  Secundario: contorno píldora. Texto: sin fondo.
- **Inputs de precisión:** sin relleno; línea inferior de 2 px; al enfocar pasa
  a contorno píldora (ya en el tema). No agregar `filled: true`.
- **Chips y badges:** píldora; el badge semántico usa el color semántico al 15 %
  de opacidad de fondo y 100 % en el texto.
- **Barras de progreso:** pista `foreground` al 10 %; relleno con degradado de 2
  paradas del color semántico (p. ej. esmeralda → verde bosque); altura 6-8 px,
  extremos redondeados.
- **Íconos:** estilo contorno ("Outline"), trazo ligero. Íconos de dinero o
  crecimiento con el color semántico.
- **Avisos (toasts):** flotantes arriba al centro, vidrio con desenfoque y barra
  izquierda de 4 px del color semántico (rojo error, verde éxito).
- **Barra inferior:** vidrio con desenfoque, ítem activo con indicador píldora;
  5 destinos: Dashboard, Gastos, Ingresos, Deudas, IA.
- **Foco:** los elementos "brillan" (halo suave del color de acento), no se
  elevan.

## Recetas de las 4 pantallas diseñadas

**Dashboard Principal.** Cabecera con avatar y acciones. Tarjeta héroe de
vidrio **BALANCE ACTUAL**: etiqueta, monto enorme (`numericLarge`), "Actualizado
hace N min" y un badge de variación (+4,4 %, `success`). Tarjeta **AI INSIGHT**
de vidrio: ícono, mensaje corto y enlace "Ver plan sugerido →". Sección **Flujo
de Caja** con selector "Mensual" y dos barras de progreso: Ingresos
(esmeralda) y Gastos (rojo) con sus montos. Tarjetas de alerta con barra
izquierda: **DEUDA PENDIENTE** (`danger`, monto a la derecha) y **SERVICIOS POR
VENCER** (con acción "Pagar").

**Deudas y Servicios.** Título + subtítulo. **Deudas Activas** con acción
"+ Nueva": cada deuda es una tarjeta con barra de acento izquierda
(`danger`/`warning` según urgencia), nombre, monto a la derecha, "Vence en N
días", "% TNA", "Pagado / Pendiente" y barra de progreso. **Suscripciones** con
total mensual: filas con ícono de color, nombre, "Vence hoy / En N días" y
monto; botón de contorno "Vincular nuevo servicio".

**Módulo IA & Insights.** Tarjeta **SALUD FINANCIERA** con anillo de puntaje
(p. ej. 78 / 100) y texto debajo. Tarjeta **Proyección Positiva** con barra
izquierda `success`. Conversación en burbujas (la IA en vidrio, el usuario en
`accent`) y campo "Preguntar a la IA sobre mis finanzas" con botón de envío.

**Módulo de Gastos.** Título "Gastos" y total del mes en rojo (`numericLarge`).
Tarjeta de **Categorías** con gráfica de dona y leyenda (punto de color,
nombre, porcentaje). Comparativa "vs mes anterior". Lista de **Transacciones**
con filtros ("Fecha", "Categoría"): ícono en círculo, comercio, fecha y medio de
pago, monto en rojo/verde. FAB circular "+" de acento.

## Reglas para quien implemente

1. **Solo presentación.** No cambiar lógica, controladores, modelos,
   repositorios, rutas ni textos funcionales. Mantener `Key`s y la semántica
   que usen los tests.
2. **Ambos modos.** Todo se lee de `context.koroColors` y `Theme`; probar mental
   y visualmente en claro y oscuro. Cero `Color(0x…)` ni `Colors.white/black`
   sueltos, salvo transparencias sobre un color semántico.
3. Reutilizar `GlassCard` y los widgets de `lib/widgets/`; si falta una variante,
   agregarla al widget compartido con parámetro opcional, sin romper su firma.
4. Contraste legible (AA) y áreas táctiles de 48 dp.
5. Sin dependencias nuevas. Comentarios y textos de UI en español; identificadores
   en inglés.
6. Todas las pantallas deben quedar coherentes entre sí, incluidas las que no
   están en el diseño de Stitch (auth, ajustes, reportes, importar extracto,
   escanear recibo, captura de Nequi, categorías): mismas tarjetas de vidrio,
   mismos radios, misma tipografía y los mismos botones.
