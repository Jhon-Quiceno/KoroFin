/// Escala de espaciado (ritmo de 4 px) y radios del rediseño "Premium Fintech
/// OS". Todo espaciado es múltiplo de 4; entre secciones grandes se usa `xxxl`
/// (aire) y dentro de una sección `lg` (16 px).
class AppSpacing {
  AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16; // margen lateral en móvil
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double section = 48; // separación entre secciones grandes
}

/// Lenguaje de formas ultra redondeado. Un elemento interno debe tener un radio
/// algo menor que su contenedor (radio anidado = radio externo − padding).
class AppRadii {
  AppRadii._();

  static const double sm = 8;
  static const double md = 16; // botones e inputs
  static const double lg = 24; // tarjetas
  static const double xl = 32; // tarjetas grandes y paneles
  static const double pill = 999;
}
