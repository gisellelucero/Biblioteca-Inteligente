import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/biblioteca_service.dart';
import '../config/library_config.dart';

class IoTScreen extends StatefulWidget {
  const IoTScreen({super.key});

  @override
  State<IoTScreen> createState() => _IoTScreenState();
}

class _IoTScreenState extends State<IoTScreen> {
  Timer? timer;

  Map<String, dynamic> datos = {};

  bool consultando = false;
  bool conectado = false;

  String? error;

  DateTime? ultimaLectura;

  @override
  void initState() {
    super.initState();

    actualizar();

    timer = Timer.periodic(const Duration(seconds: 5), (_) => actualizar());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  // ==========================================
  // CONSULTAR ESTADO DEL ESP32
  // ==========================================

  Future<void> actualizar() async {
    if (!mounted || consultando) return;

    setState(() {
      consultando = true;
    });

    try {
      final resultado = await BibliotecaService.ejecutar('getStatus');

      if (!mounted) return;

      if (resultado['success'] == false) {
        throw Exception(
          resultado['message'] ?? 'El ESP32 no respondió correctamente',
        );
      }

      setState(() {
        datos = resultado;
        conectado = true;
        error = null;
        ultimaLectura = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        conectado = false;
        error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          consultando = false;
        });
      }
    }
  }

  // ==========================================
  // CONVERSION SEGURA DE DATOS
  // ==========================================

  int? convertirEntero(dynamic valor) {
    if (valor is int) return valor;

    if (valor is num && valor.isFinite && valor == valor.roundToDouble()) {
      return valor.toInt();
    }

    if (valor is String) {
      return int.tryParse(valor);
    }

    return null;
  }

  double? convertirDecimal(dynamic valor) {
    if (valor is num && valor.isFinite) {
      return valor.toDouble();
    }

    if (valor is String) {
      final numero = double.tryParse(valor);

      if (numero != null && numero.isFinite) {
        return numero;
      }
    }

    return null;
  }

  // ==========================================
  // TRADUCCION DE ESTADOS
  // ==========================================

  String traducirEstado(dynamic estado) {
    const estados = <String, String>{
      'READY': 'Disponible',
      'INITIALIZING': 'Inicializando',
      'MAINTENANCE': 'Mantenimiento',
      'ENROLLING_RFID': 'Vinculando tarjeta RFID',
      'WAITING_RFID': 'Esperando tarjeta RFID',
      'ROTATING': 'Girando carrusel',
      'OPENING': 'Abriendo puerta',
      'WAITING_BOOK': 'Esperando libro',
      'WAITING_REMOVAL': 'Esperando retiro del libro',
      'WAITING_INSERTION': 'Esperando devolución',
      'WAITING_CLEAR': 'Esperando zona despejada',
      'CLOSING': 'Cerrando puerta',
      'ERROR': 'Requiere revisión',
      'MOTOR_TEST': 'Prueba del motor',
      'MAINT_MOVING': 'Movimiento de mantenimiento',
      'MAINT_SETTLING': 'Estabilizando lectura',
      'SCANNING': 'Escaneando inventario',
    };

    return estados[estado] ?? estado?.toString() ?? 'Desconocido';
  }

  // ==========================================
  // INTERFAZ PRINCIPAL
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final posicion = convertirEntero(datos['position']);

    final cantidadReportada = convertirEntero(datos['shelfCount']);

    final cantidadCompatible =
        cantidadReportada == null ||
        cantidadReportada == LibraryConfig.numeroEstantes;

    final lecturaReciente =
        ultimaLectura != null &&
        DateTime.now().difference(ultimaLectura!).inSeconds <= 30;

    final enLinea = conectado && lecturaReciente;

    final datosValidos = enLinea && cantidadCompatible;

    final estado = datos['status']?.toString() ?? 'UNKNOWN';

    final motorGirando =
        datosValidos &&
        ['ROTATING', 'MOTOR_TEST', 'MAINT_MOVING', 'SCANNING'].contains(estado);

    final posicionEnTransicion = [
      'ROTATING',
      'MOTOR_TEST',
      'MAINT_MOVING',
      'MAINT_SETTLING',
      'SCANNING',
      'INITIALIZING',
      'ERROR',
    ].contains(estado);

    final servoMoviendo =
        datosValidos && ['OPENING', 'CLOSING'].contains(estado);

    final conocida =
        datosValidos &&
        datos['positionKnown'] == true &&
        posicion != null &&
        LibraryConfig.posicionValida(posicion) &&
        !posicionEnTransicion;

    final distancia = convertirDecimal(datos['distanceCm']);

    final ultraValido =
        datosValidos &&
        datos['sensorValid'] == true &&
        distancia != null &&
        distancia >= 2 &&
        distancia <= 400;

    final irValido =
        datosValidos &&
        conocida &&
        datos['irDetectionValid'] == true &&
        datos['bookPresent'] is bool;

    final mantenimiento = datosValidos && datos['maintenanceMode'] == true;

    final escaneando = datosValidos && datos['inventoryScanActive'] == true;

    final puertaCerrada = datosValidos && datos['doorClosedLogical'] == true;

    final requiereRevision =
        datosValidos && datos['inventoryNeedsReview'] == true;

    final mascaraRecibida = convertirEntero(datos['inventoryMask']);

    final mascara =
        datosValidos &&
            mascaraRecibida != null &&
            LibraryConfig.mascaraValida(mascaraRecibida)
        ? mascaraRecibida
        : null;

    int? disponibles;

    if (mascara != null) {
      int contador = 0;

      for (int i = 0; i < LibraryConfig.numeroEstantes; i++) {
        if (LibraryConfig.libroDisponible(mascara, i)) {
          contador++;
        }
      }

      disponibles = contador;
    }

    final noDisponibles = disponibles == null
        ? null
        : LibraryConfig.numeroEstantes - disponibles;

    return RefreshIndicator(
      onRefresh: actualizar,

      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),

        padding: const EdgeInsets.all(16),

        children: [
          // ==================================
          // CONEXION
          // ==================================

          Card(
            color: datosValidos
                ? const Color(0xFF064E3B)
                : const Color(0xFF7F1D1D),

            child: ListTile(
              leading: Icon(
                datosValidos ? Icons.wifi : Icons.wifi_off,

                color: Colors.white,
              ),

              title: Text(
                datosValidos
                    ? 'ESP32 conectado'
                    : enLinea
                    ? 'Firmware incompatible'
                    : 'Sin respuesta del ESP32',

                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),

              subtitle: Text(
                datosValidos
                    ? traducirEstado(estado)
                    : enLinea && !cantidadCompatible
                    ? 'La capacidad del ESP32 no coincide con la aplicación.'
                    : error ?? 'Esperando comunicación...',

                style: const TextStyle(color: Colors.white70),
              ),

              trailing: consultando
                  ? const SizedBox(
                      width: 20,
                      height: 20,

                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : null,
            ),
          ),

          // ==================================
          // AVISOS
          // ==================================
          if (mantenimiento)
            const Card(
              child: ListTile(
                leading: Icon(Icons.construction, color: Colors.orangeAccent),

                title: Text('Modo mantenimiento'),

                subtitle: Text('Las operaciones físicas están restringidas.'),
              ),
            ),

          if (requiereRevision)
            const Card(
              child: ListTile(
                leading: Icon(Icons.warning_amber, color: Colors.redAccent),

                title: Text('Inventario requiere revisión'),

                subtitle: Text(
                  'Es necesario comprobar el inventario físico y lógico.',
                ),
              ),
            ),

          if (escaneando)
            const Card(
              child: ListTile(
                leading: Icon(Icons.sync, color: Colors.lightBlueAccent),

                title: Text('Escaneo de inventario'),

                subtitle: Text(
                  'El carrusel está inspeccionando sus posiciones.',
                ),
              ),
            ),

          const SizedBox(height: 18),

          // ==================================
          // RESUMEN
          // ==================================
          tituloSeccion('Resumen de la biblioteca', Icons.library_books),

          const SizedBox(height: 8),

          Row(
            children: [
              Expanded(
                child: tarjetaResumen(
                  'Capacidad',
                  '${LibraryConfig.numeroEstantes}',
                  Icons.shelves,
                  Colors.lightBlueAccent,
                ),
              ),

              const SizedBox(width: 6),

              Expanded(
                child: tarjetaResumen(
                  'Disponibles',
                  disponibles?.toString() ?? '—',
                  Icons.menu_book,
                  Colors.greenAccent,
                ),
              ),

              const SizedBox(width: 6),

              Expanded(
                child: tarjetaResumen(
                  'No disponibles',
                  noDisponibles?.toString() ?? '—',
                  Icons.bookmark_remove_outlined,
                  Colors.orangeAccent,
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          // ==================================
          // CARRUSEL DE OCHO ESTANTES
          // ==================================
          tituloSeccion('Carrusel inteligente', Icons.rotate_right),

          const SizedBox(height: 10),

          const Center(
            child: Column(
              children: [
                Icon(
                  Icons.door_front_door,
                  color: Colors.lightBlueAccent,
                  size: 30,
                ),

                SizedBox(height: 4),

                Text(
                  'PUERTA DE ENTREGA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),

                Icon(Icons.arrow_downward, color: Colors.lightBlueAccent),
              ],
            ),
          ),

          Center(
            child: SizedBox(
              width: 280,
              height: 280,

              child: CustomPaint(
                painter: CarouselPainter(
                  posicion: conocida ? posicion : -1,

                  mascara: mascara,
                ),
              ),
            ),
          ),

          Center(
            child: Text(
              conocida
                  ? 'Estante ${posicion + 1}'
                  : motorGirando
                  ? 'Carrusel en movimiento'
                  : 'Posición desconocida',

              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),

          const SizedBox(height: 6),

          Center(
            child: Text(
              conocida
                  ? 'Posición lógica $posicion'
                  : 'Sin referencia confirmada',

              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),

          const SizedBox(height: 14),

          const Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 8,

            children: [
              LeyendaCarrusel(color: Color(0xFF065F46), texto: 'Disponible'),

              LeyendaCarrusel(color: Color(0xFF92400E), texto: 'No disponible'),

              LeyendaCarrusel(
                color: Color(0xFF6366F1),
                texto: 'Posición actual',
              ),

              LeyendaCarrusel(color: Color(0xFF334155), texto: 'Desconocido'),
            ],
          ),

          const SizedBox(height: 24),

          // ==================================
          // INVENTARIO LOGICO
          // ==================================
          tituloSeccion('Inventario de estantes', Icons.inventory_2_outlined),

          const SizedBox(height: 10),

          GridView.builder(
            shrinkWrap: true,

            physics: const NeverScrollableScrollPhysics(),

            itemCount: LibraryConfig.numeroEstantes,

            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.22,
            ),

            itemBuilder: (context, index) {
              final disponible = mascara == null
                  ? null
                  : LibraryConfig.libroDisponible(mascara, index);

              final actual = conocida && posicion == index;

              return tarjetaEstante(
                numero: index + 1,
                disponible: disponible,
                actual: actual,
              );
            },
          ),

          const SizedBox(height: 8),

          const Text(
            'La disponibilidad mostrada corresponde al '
            'inventario lógico del ESP32. No representa '
            'seis lecturas físicas simultáneas.',

            textAlign: TextAlign.center,

            style: TextStyle(color: Colors.grey, fontSize: 11),
          ),

          const SizedBox(height: 22),

          // ==================================
          // SENSORES Y ACTUADORES
          // ==================================
          tituloSeccion('Sensores y actuadores', Icons.sensors),

          indicador(
            Icons.straighten,

            'Sensor ultrasónico HC-SR04',

            ultraValido
                ? '${distancia.toStringAsFixed(1)} cm'
                : 'Lectura no válida',

            ultraValido,
          ),

          indicador(
            Icons.sensors,

            'Sensor infrarrojo FC-51',

            irValido
                ? datos['bookPresent'] == true
                      ? 'HAY LIBRO'
                      : 'NO HAY LIBRO'
                : 'Lectura no validada',

            irValido,
          ),

          indicador(
            Icons.rotate_right,

            'Motor paso a paso',

            !datosValidos
                ? 'Desconocido'
                : estado == 'ERROR'
                ? 'Requiere revisión'
                : motorGirando
                ? 'En movimiento'
                : 'Sin giro reportado',

            datosValidos && !motorGirando && estado != 'ERROR',
          ),

          indicador(
            Icons.settings,

            'Servomotor SG90',

            !datosValidos
                ? 'Desconocido'
                : estado == 'ERROR'
                ? 'Requiere revisión'
                : servoMoviendo
                ? 'En movimiento'
                : puertaCerrada
                ? 'Cierre lógico'
                : 'Sin cierre confirmado',

            puertaCerrada && !servoMoviendo && estado != 'ERROR',
          ),

          indicador(
            Icons.door_front_door,

            'Estado lógico de puerta',

            !datosValidos
                ? 'Desconocido'
                : datos['doorClosedLogical'] == true
                ? 'Cerrada lógicamente'
                : 'Cierre no confirmado',

            puertaCerrada,
          ),

          indicador(
            Icons.warning_amber,

            'Seguridad de la puerta',

            !ultraValido
                ? 'Lectura no válida'
                : datos['doorBlocked'] == true
                ? 'Bloqueada'
                : datos['doorBlocked'] == false
                ? 'Zona despejada'
                : 'Sin confirmar',

            ultraValido && datos['doorBlocked'] == false,
          ),

          indicador(
            Icons.credit_card,

            'Lector RFID RC522',

            !datosValidos
                ? 'Desconocido'
                : datos['rfidReady'] == true
                ? 'Operativo'
                : datos['rfidReady'] == false
                ? 'Sin respuesta'
                : 'Sin confirmar',

            datosValidos && datos['rfidReady'] == true,
          ),

          const SizedBox(height: 18),

          // ==================================
          // DIAGNOSTICO
          // ==================================
          tituloSeccion(
            'Diagnóstico del sistema',
            Icons.monitor_heart_outlined,
          ),

          indicador(
            Icons.memory,

            'Inventario permanente',

            !datosValidos
                ? 'Desconocido'
                : requiereRevision
                ? 'Requiere revisión'
                : datos['inventoryReady'] == true
                ? 'Operativo'
                : 'No disponible',

            datosValidos &&
                datos['inventoryReady'] == true &&
                datos['inventoryNeedsReview'] == false,
          ),

          indicador(
            Icons.numbers,

            'Máscara de inventario',

            mascara == null
                ? 'Sin información'
                : '$mascara / '
                      '${LibraryConfig.mascaraCompleta}',

            mascara != null,
          ),

          indicador(
            Icons.location_searching,

            'Referencia del carrusel',

            conocida ? 'Posición confirmada' : 'Posición sin confirmar',

            conocida,
          ),

          indicador(
            Icons.construction,

            'Modo mantenimiento',

            !datosValidos
                ? 'Desconocido'
                : datos['maintenanceMode'] == true
                ? 'Activo'
                : datos['maintenanceMode'] == false
                ? 'Inactivo'
                : 'Sin confirmar',

            datosValidos && datos['maintenanceMode'] == false,
          ),

          indicador(
            Icons.sync,

            'Escaneo de inventario',

            !datosValidos
                ? 'Desconocido'
                : datos['inventoryScanActive'] == true
                ? 'En proceso'
                : datos['inventoryScanActive'] == false
                ? 'Inactivo'
                : 'Sin información',

            datosValidos && datos['inventoryScanActive'] == false,
          ),

          indicador(
            Icons.receipt_long,

            'Confirmación de operaciones',

            !datosValidos
                ? 'Desconocido'
                : datos['operationAwaitingAck'] == true
                ? 'Resultado pendiente'
                : datos['operationAwaitingAck'] == false
                ? 'Sin resultados pendientes'
                : 'Sin información',

            datosValidos && datos['operationAwaitingAck'] == false,
          ),

          if (datosValidos && datos['firmwareVersion'] != null)
            indicador(
              Icons.developer_board,

              'Firmware',

              datos['firmwareVersion'].toString(),

              true,
            ),

          const SizedBox(height: 16),

          // ==================================
          // ULTIMA COMUNICACION
          // ==================================
          if (ultimaLectura != null)
            Text(
              'Última comunicación: '
              '${ultimaLectura!.day.toString().padLeft(2, '0')}/'
              '${ultimaLectura!.month.toString().padLeft(2, '0')}/'
              '${ultimaLectura!.year} '
              '${ultimaLectura!.hour.toString().padLeft(2, '0')}:'
              '${ultimaLectura!.minute.toString().padLeft(2, '0')}:'
              '${ultimaLectura!.second.toString().padLeft(2, '0')}',

              textAlign: TextAlign.center,

              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),

          const SizedBox(height: 5),

          const Text(
            'Actualización automática cada 5 segundos',

            textAlign: TextAlign.center,

            style: TextStyle(color: Colors.grey, fontSize: 11),
          ),

          const SizedBox(height: 14),

          OutlinedButton.icon(
            onPressed: consultando ? null : actualizar,

            icon: const Icon(Icons.refresh),

            label: Text(consultando ? 'Consultando...' : 'Actualizar sensores'),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // ==========================================
  // TITULOS DE SECCION
  // ==========================================

  Widget tituloSeccion(String titulo, IconData icono) {
    return Row(
      children: [
        Icon(icono, color: Colors.lightBlueAccent),

        const SizedBox(width: 10),

        Expanded(
          child: Text(
            titulo,

            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // TARJETAS DE RESUMEN
  // ==========================================

  Widget tarjetaResumen(
    String titulo,
    String valor,
    IconData icono,
    Color color,
  ) {
    return Card(
      margin: EdgeInsets.zero,

      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),

        child: Column(
          children: [
            Icon(icono, color: color, size: 26),

            const SizedBox(height: 8),

            Text(
              valor,

              style: TextStyle(
                color: color,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 4),

            Text(
              titulo,

              textAlign: TextAlign.center,

              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TARJETAS DE LOS OCHO ESTANTES
  // ==========================================

  Widget tarjetaEstante({
    required int numero,
    required bool? disponible,
    required bool actual,
  }) {
    final Color color = disponible == null
        ? Colors.grey
        : disponible
        ? Colors.greenAccent
        : Colors.orangeAccent;

    return Card(
      margin: EdgeInsets.zero,

      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),

        side: BorderSide(
          color: actual
              ? Colors.lightBlueAccent
              : color.withValues(alpha: 0.35),

          width: actual ? 2 : 1,
        ),
      ),

      child: Padding(
        padding: const EdgeInsets.all(8),

        child: FittedBox(
          fit: BoxFit.scaleDown,

          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,

            children: [
              Icon(
                disponible == null
                    ? Icons.help_outline
                    : disponible
                    ? Icons.menu_book
                    : Icons.bookmark_remove_outlined,

                color: color,
                size: 34,
              ),

              const SizedBox(height: 8),

              Text(
                'Estante $numero',

                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                disponible == null
                    ? 'Desconocido'
                    : disponible
                    ? 'Disponible'
                    : 'No disponible',

                style: TextStyle(color: color, fontSize: 12),
              ),

              if (actual) ...[
                const SizedBox(height: 6),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),

                  decoration: BoxDecoration(
                    color: Colors.lightBlueAccent.withValues(alpha: 0.15),

                    borderRadius: BorderRadius.circular(8),
                  ),

                  child: const Text(
                    'Frente a la puerta',

                    style: TextStyle(
                      color: Colors.lightBlueAccent,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // INDICADORES
  // ==========================================

  Widget indicador(IconData icono, String titulo, String valor, bool correcto) {
    return Card(
      child: ListTile(
        leading: Icon(
          icono,

          color: correcto ? Colors.greenAccent : Colors.orangeAccent,
        ),

        title: Text(titulo),

        subtitle: Text(valor),

        trailing: Icon(
          correcto ? Icons.check_circle_outline : Icons.info_outline,

          color: correcto ? Colors.greenAccent : Colors.orangeAccent,

          size: 20,
        ),
      ),
    );
  }
}

// ============================================
// LEYENDA DEL CARRUSEL
// ============================================

class LeyendaCarrusel extends StatelessWidget {
  final Color color;
  final String texto;

  const LeyendaCarrusel({super.key, required this.color, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,

      children: [
        Container(
          width: 12,
          height: 12,

          decoration: BoxDecoration(
            color: color,

            borderRadius: BorderRadius.circular(3),
          ),
        ),

        const SizedBox(width: 5),

        Text(texto, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

// ============================================
// REPRESENTACION GRAFICA DEL CARRUSEL
// ============================================

class CarouselPainter extends CustomPainter {
  final int posicion;
  final int? mascara;

  CarouselPainter({required this.posicion, required this.mascara});

  @override
  void paint(Canvas canvas, Size size) {
    final centro = Offset(size.width / 2, size.height / 2);

    final radio = size.shortestSide * 0.43;

    const numeroEstantes = LibraryConfig.numeroEstantes;

    const anguloPorEstante = 2 * math.pi / numeroEstantes;

    final posicionValida = LibraryConfig.posicionValida(posicion);

    final fondo = Paint()..color = const Color(0xFF1E293B);

    final borde = Paint()
      ..color = Colors.white38
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawCircle(centro, radio, fondo);

    final rect = Rect.fromCircle(center: centro, radius: radio);

    // Dibujar los seis sectores.
    // El estante actual queda frente a la puerta.

    for (int i = 0; i < numeroEstantes; i++) {
      final desplazamiento = posicionValida ? posicion : 0;

      final anguloCentro =
          -math.pi / 2 + (i - desplazamiento) * anguloPorEstante;

      final inicio = anguloCentro - anguloPorEstante / 2;

      final disponible = mascara == null
          ? null
          : LibraryConfig.libroDisponible(mascara!, i);

      final actual = posicionValida && i == posicion;

      final Color colorSector;

      if (disponible == null) {
        colorSector = const Color(0xFF334155);
      } else if (disponible) {
        colorSector = const Color(0xFF065F46);
      } else {
        colorSector = const Color(0xFF92400E);
      }

      final relleno = Paint()..color = colorSector;

      canvas.drawArc(rect, inicio, anguloPorEstante, true, relleno);

      canvas.drawArc(rect, inicio, anguloPorEstante, true, borde);

      if (actual) {
        final bordeActual = Paint()
          ..color = const Color(0xFF6366F1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4;

        canvas.drawArc(rect, inicio, anguloPorEstante, true, bordeActual);
      }

      // Numero de estante.

      final distanciaTexto = radio * 0.65;

      final puntoTexto = Offset(
        centro.dx + math.cos(anguloCentro) * distanciaTexto,

        centro.dy + math.sin(anguloCentro) * distanciaTexto,
      );

      final textoEstante = TextPainter(
        text: TextSpan(
          text: 'E${i + 1}',

          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),

        textDirection: TextDirection.ltr,
      )..layout();

      textoEstante.paint(
        canvas,

        Offset(
          puntoTexto.dx - textoEstante.width / 2,

          puntoTexto.dy - textoEstante.height / 2,
        ),
      );
    }

    // Borde exterior.

    canvas.drawCircle(centro, radio, borde);

    // Centro del carrusel.

    canvas.drawCircle(
      centro,
      radio * 0.24,

      Paint()..color = const Color(0xFF0F172A),
    );

    final textoCentral = TextPainter(
      text: TextSpan(
        text: posicionValida ? '${posicion + 1}' : '?',

        style: const TextStyle(
          color: Colors.white,
          fontSize: 25,
          fontWeight: FontWeight.bold,
        ),
      ),

      textDirection: TextDirection.ltr,
    )..layout();

    textoCentral.paint(
      canvas,

      Offset(
        centro.dx - textoCentral.width / 2,

        centro.dy - textoCentral.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant CarouselPainter oldDelegate) {
    return oldDelegate.posicion != posicion || oldDelegate.mascara != mascara;
  }
}
