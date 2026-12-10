class LibraryConfig {
  LibraryConfig._();

  static const int bibliotecaId = 1;

  static const int numeroEstantes = 8;

  static const int posicionInicial = 0;

  static const int posicionFinal = numeroEstantes - 1;

  static const int pasosVuelta = 4096;

  static const int mascaraCompleta = (1 << numeroEstantes) - 1;

  static const double anguloPorEstante = 360.0 / numeroEstantes;

  static bool posicionValida(int posicion) {
    return posicion >= posicionInicial && posicion <= posicionFinal;
  }

  static int numeroEstante(int posicion) {
    if (!posicionValida(posicion)) {
      throw ArgumentError('Posición de estante inválida');
    }

    return posicion + 1;
  }

  static int pasosNominales(int posicion) {
    if (!posicionValida(posicion)) {
      throw ArgumentError('Posición de estante inválida');
    }

    return (posicion * pasosVuelta / numeroEstantes).round();
  }

  static bool libroDisponible(int mascara, int posicion) {
    if (!posicionValida(posicion)) {
      return false;
    }

    return (mascara & (1 << posicion)) != 0;
  }

  static bool mascaraValida(int mascara) {
    return mascara >= 0 && mascara <= mascaraCompleta;
  }
}
