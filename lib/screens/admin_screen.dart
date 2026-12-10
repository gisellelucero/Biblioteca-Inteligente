import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../config/library_config.dart';
import '../services/biblioteca_service.dart';

// ======================================================
// PANEL ADMINISTRATIVO - BIBLIOTECA INTELIGENTE
// VERSION PARA OCHO ESTANTES
// ======================================================

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool cargando = true;
  bool ocupado = false;
  bool autorizado = false;

  String? error;

  DateTime? ultimaConsulta;

  List<Map<String, dynamic>> libros = [];
  List<Map<String, dynamic>> sustituciones = [];
  List<Map<String, dynamic>> alarmas = [];
  List<Map<String, dynamic>> auditoria = [];
  List<Map<String, dynamic>> operaciones = [];

  Map<String, dynamic> diagnostico = {};
  Map<String, dynamic> inventario = {};
  Map<String, dynamic> configuracion = {};
  Map<String, dynamic> estadisticas = {};
  Map<String, dynamic> calibracion = {};
  Map<String, dynamic> contadores = {};

  final Map<String, String> errores = {};

  @override
  void initState() {
    super.initState();
    cargar();
  }

  // ====================================================
  // CONVERSIONES SEGURAS
  // ====================================================

  int? entero(dynamic valor) {
    if (valor is int) {
      return valor;
    }

    if (valor is num && valor.isFinite && valor == valor.roundToDouble()) {
      return valor.toInt();
    }

    return int.tryParse(valor?.toString() ?? '');
  }

  String texto(dynamic valor) {
    if (valor == null) {
      return 'Sin información';
    }

    if (valor is bool) {
      return valor ? 'Sí' : 'No';
    }

    return valor.toString();
  }

  List<Map<String, dynamic>> lista(dynamic valor) {
    if (valor is! List) {
      return [];
    }

    return valor
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Map<String, dynamic> mapa(dynamic valor) {
    if (valor is! Map) {
      return {};
    }

    return Map<String, dynamic>.from(valor);
  }

  String jsonLegible(dynamic valor) {
    try {
      return const JsonEncoder.withIndent('  ').convert(valor);
    } catch (e) {
      return texto(valor);
    }
  }

  bool estadoTerminal(dynamic estado) {
    final valor = estado?.toString() ?? '';

    return valor == 'completada' ||
        valor == 'cancelada' ||
        valor == 'finalizada' ||
        valor == 'resuelta';
  }

  // ====================================================
  // CONSULTAS
  // ====================================================

  Future<void> consultar(String nombre, Future<void> Function() tarea) async {
    try {
      await tarea();
    } catch (e) {
      errores[nombre] = e.toString();
    }
  }

  Future<void> cargar() async {
    if (!mounted || ocupado) {
      return;
    }

    setState(() {
      cargando = true;
      ocupado = true;
      error = null;
      errores.clear();
    });

    try {
      autorizado = await BibliotecaService.esAdministrador();

      if (!mounted) {
        return;
      }

      if (!autorizado) {
        throw StateError(
          'Esta sección es exclusiva de administradores activos.',
        );
      }

      libros = [];
      sustituciones = [];
      alarmas = [];
      auditoria = [];
      operaciones = [];

      diagnostico = {};
      inventario = {};
      configuracion = {};
      estadisticas = {};
      calibracion = {};
      contadores = {};

      await consultar('Catálogo', () async {
        libros = await BibliotecaService.catalogoAdmin();
      });

      await consultar('Sustituciones', () async {
        sustituciones = await BibliotecaService.consultarSustituciones();
      });

      await consultar('Diagnóstico', () async {
        diagnostico = await BibliotecaService.diagnostico();
      });

      await consultar('Inventario', () async {
        inventario = await BibliotecaService.inventarioFisico();
      });

      await consultar('Configuración', () async {
        configuracion = await BibliotecaService.configuracion();
      });

      await consultar('Alarmas', () async {
        alarmas = await BibliotecaService.alarmasGuardadas();
      });

      await consultar('Estadísticas', () async {
        estadisticas = await BibliotecaService.estadisticas();
      });

      await consultar('Auditoría', () async {
        auditoria = await BibliotecaService.auditoria();
      });

      await consultar('Operaciones', () async {
        operaciones = await BibliotecaService.operacionesAdmin();
      });

      await consultar('Calibración', () async {
        calibracion = await BibliotecaService.calibracion();
      });

      await consultar('Contadores', () async {
        contadores = await BibliotecaService.contadores();
      });

      ultimaConsulta = DateTime.now();
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) {
        setState(() {
          cargando = false;
          ocupado = false;
        });
      }
    }
  }

  // ====================================================
  // MENSAJES Y EJECUCION DE ACCIONES
  // ====================================================

  void mostrarMensaje(String mensaje, {bool esError = false}) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? Colors.red.shade800 : null,
      ),
    );
  }

  Future<void> ejecutar(
    Future<dynamic> Function() accion, {
    String mensaje = 'Operación confirmada',
    bool recargar = true,
  }) async {
    if (!mounted || ocupado || !autorizado) {
      return;
    }

    setState(() {
      ocupado = true;
    });

    bool exito = false;

    try {
      final resultado = await accion();

      if (!mounted) {
        return;
      }

      if (resultado is Map && resultado['success'] == false) {
        throw StateError(
          resultado['message']?.toString() ??
              'La operación no pudo completarse.',
        );
      }

      final detalle = resultado is Map
          ? resultado['message']?.toString()
          : null;

      mostrarMensaje(detalle ?? mensaje);

      exito = true;
    } catch (e) {
      if (!mounted) {
        return;
      }

      mostrarMensaje(e.toString(), esError: true);
    } finally {
      if (mounted) {
        setState(() {
          ocupado = false;
        });
      }
    }

    if (mounted && exito && recargar) {
      await cargar();
    }
  }

  Future<bool> confirmar(String titulo, String mensaje) async {
    if (!mounted) {
      return false;
    }

    final respuesta = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(titulo),
          content: Text(mensaje),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Confirmar'),
            ),
          ],
        );
      },
    );

    return respuesta == true;
  }

  // ====================================================
  // COMPONENTES DE INTERFAZ
  // ====================================================

  Widget encabezado(String titulo, IconData icono) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Row(
        children: [
          Icon(icono, color: Colors.lightBlueAccent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              titulo,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget indicador(
    String titulo,
    String valor, {
    IconData icono = Icons.info_outline,
    Color? color,
  }) {
    return Card(
      child: ListTile(
        leading: Icon(icono, color: color ?? Colors.lightBlueAccent),
        title: Text(titulo),
        subtitle: Text(valor),
      ),
    );
  }

  Widget aviso(String mensaje) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.warning_amber, color: Colors.orangeAccent),
        title: Text(mensaje),
      ),
    );
  }

  Widget registro(
    Map<String, dynamic> datos, {
    required String titulo,
    required String subtitulo,
  }) {
    return Card(
      child: ExpansionTile(
        title: Text(titulo),
        subtitle: Text(subtitulo),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SelectableText(jsonLegible(datos)),
            ),
          ),
        ],
      ),
    );
  }

  Widget resumen(String titulo, String valor, IconData icono, Color color) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 5),
        child: Column(
          children: [
            Icon(icono, color: color, size: 26),
            const SizedBox(height: 8),
            Text(
              valor,
              style: TextStyle(
                color: color,
                fontSize: 25,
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

  // ====================================================
  // REGISTRAR Y EDITAR LIBROS
  // ====================================================

  Future<void> editarLibro([Map<String, dynamic>? libro]) async {
    if (!mounted || ocupado) {
      return;
    }

    final resultado = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        return _FormularioLibro(libro: libro);
      },
    );

    if (!mounted || resultado == null) {
      return;
    }

    final id = entero(libro?['id']);

    await ejecutar(
      () {
        if (id == null) {
          return BibliotecaService.registrarLibro(resultado);
        }

        return BibliotecaService.editarLibro(id, resultado);
      },
      mensaje: id == null
          ? 'Libro registrado correctamente'
          : 'Libro actualizado correctamente',
    );
  }

  // ====================================================
  // ACTUALIZAR PORTADAS
  // ====================================================

  Future<void> cambiarPortada(int id) async {
    if (!mounted || ocupado) {
      return;
    }

    await ejecutar(() async {
      final imagen = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1600,
        imageQuality: 90,
      );

      if (imagen == null) {
        return {'success': true, 'message': 'Selección cancelada'};
      }

      final bytes = await imagen.readAsBytes();

      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        throw StateError('La imagen debe pesar como máximo 5 MB.');
      }

      String? mime;

      if (bytes.length >= 3 &&
          bytes[0] == 0xFF &&
          bytes[1] == 0xD8 &&
          bytes[2] == 0xFF) {
        mime = 'image/jpeg';
      } else if (bytes.length >= 8 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E &&
          bytes[3] == 0x47 &&
          bytes[4] == 0x0D &&
          bytes[5] == 0x0A &&
          bytes[6] == 0x1A &&
          bytes[7] == 0x0A) {
        mime = 'image/png';
      } else if (bytes.length >= 12 &&
          String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
          String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
        mime = 'image/webp';
      }

      if (mime == null) {
        throw StateError('Selecciona una imagen JPG, PNG o WEBP.');
      }

      return BibliotecaService.subirPortada(id, bytes, mime);
    }, mensaje: 'Portada actualizada');
  }

  // ====================================================
  // TARJETAS DEL CATALOGO
  // ====================================================

  Widget tarjetaLibro(Map<String, dynamic> libro) {
    final id = entero(libro['id']);

    final posicion = entero(libro['posicion']);

    final asignado = posicion != null && LibraryConfig.posicionValida(posicion);
    final numeroEstante = asignado ? posicion + 1 : null;

    final activo = libro['activo'] == true;

    final disponible = libro['disponible'] == true;

    final url = libro['imagen_url']?.toString() ?? '';

    final uri = Uri.tryParse(url);

    final imagenValida = uri != null && uri.scheme == 'https';

    final String disponibilidad;

    if (!activo) {
      disponibilidad = 'Inactivo';
    } else if (libro['disponible'] == null) {
      disponibilidad = 'Sin confirmar';
    } else if (disponible) {
      disponibilidad = 'Disponible';
    } else {
      disponibilidad = 'No disponible';
    }

    final color = !activo
        ? Colors.grey
        : disponible
        ? Colors.greenAccent
        : Colors.orangeAccent;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 65,
                    height: 90,
                    color: Colors.blueGrey.shade900,
                    child: imagenValida
                        ? Image.network(
                            url,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) {
                              return const Icon(Icons.menu_book, size: 40);
                            },
                          )
                        : const Icon(Icons.menu_book, size: 40),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        texto(libro['titulo']),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(texto(libro['autor'])),
                      Text(
                        texto(libro['categoria']),
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        numeroEstante == null
                            ? 'Sin posición asignada'
                            : 'Estante $numeroEstante',
                      ),
                      const SizedBox(height: 5),
                      Text(
                        disponibilidad,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: ocupado ? null : () => editarLibro(libro),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar'),
                ),
                OutlinedButton.icon(
                  onPressed: ocupado || id == null
                      ? null
                      : () => cambiarPortada(id),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Portada'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ====================================================
  // SUSTITUCIONES DE LIBROS
  // ====================================================

  Future<void> iniciarSustitucion() async {
    if (!mounted || ocupado) {
      return;
    }

    final activos = libros.where((libro) {
      final posicion = entero(libro['posicion']);

      return libro['activo'] == true &&
          libro['disponible'] == true &&
          posicion != null &&
          LibraryConfig.posicionValida(posicion) &&
          entero(libro['id']) != null;
    }).toList();

    final nuevos = libros.where((libro) {
      return libro['activo'] == false &&
          libro['posicion'] == null &&
          entero(libro['id']) != null;
    }).toList();

    if (activos.isEmpty || nuevos.isEmpty) {
      mostrarMensaje(
        'Necesitas un libro disponible y uno nuevo sin asignar.',
        esError: true,
      );

      return;
    }

    int anterior = entero(activos.first['id'])!;
    int nuevo = entero(nuevos.first['id'])!;

    final seleccion = await showDialog<List<int>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (builderContext, cambiar) {
            return AlertDialog(
              title: const Text('Sustituir libro'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Libro que será retirado'),
                    DropdownButton<int>(
                      value: anterior,
                      isExpanded: true,
                      items: activos.map((libro) {
                        return DropdownMenuItem<int>(
                          value: entero(libro['id']),
                          child: Text(
                            texto(libro['titulo']),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (valor) {
                        if (valor != null) {
                          cambiar(() {
                            anterior = valor;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    const Text('Libro que será colocado'),
                    DropdownButton<int>(
                      value: nuevo,
                      isExpanded: true,
                      items: nuevos.map((libro) {
                        return DropdownMenuItem<int>(
                          value: entero(libro['id']),
                          child: Text(
                            texto(libro['titulo']),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (valor) {
                        if (valor != null) {
                          cambiar(() {
                            nuevo = valor;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'La sustitución requiere revisión '
                      'presencial y modo mantenimiento.',
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, [anterior, nuevo]);
                  },
                  child: const Text('Iniciar'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted || seleccion == null) {
      return;
    }

    await ejecutar(
      () => BibliotecaService.iniciarSustitucion(seleccion[0], seleccion[1]),
      mensaje: 'Sustitución iniciada',
    );
  }

  Future<void> finalizarSustitucion(Map<String, dynamic> sustitucion) async {
    final id = sustitucion['id']?.toString();

    if (id == null || ocupado) {
      return;
    }

    final aceptado = await confirmar(
      'Confirmar sustitución',
      'Confirma únicamente si estás frente a la biblioteca, '
          'el libro nuevo está colocado correctamente, '
          'la asignación del ESP32 fue actualizada y '
          'se realizó la inspección física correspondiente.',
    );

    if (!mounted || !aceptado) {
      return;
    }

    await ejecutar(
      () => BibliotecaService.finalizarSustitucion(
        id,
        confirmacionPresencial: true,
      ),
      mensaje: 'Sustitución confirmada',
    );
  }

  Widget tarjetaSustitucion(Map<String, dynamic> item) {
    final terminal = estadoTerminal(item['estado']);

    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.swap_horiz),
        title: Text('Sustitución ${texto(item['id'])}'),
        subtitle: Text(texto(item['estado'])),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SelectableText(jsonLegible(item)),
          ),
          if (terminal == false)
            Padding(
              padding: const EdgeInsets.all(10),
              child: OutlinedButton(
                onPressed: ocupado ? null : () => finalizarSustitucion(item),
                child: const Text('Confirmar sustitución presencial'),
              ),
            ),
        ],
      ),
    );
  }

  // ====================================================
  // INVENTARIO FISICO DE OCHO ESTANTES
  // ====================================================

  Widget tarjetaEstante(int posicion) {
    final estantes = lista(inventario['shelves']);

    Map<String, dynamic>? estante;

    for (final item in estantes) {
      if (entero(item['position']) == posicion) {
        estante = item;
        break;
      }
    }

    final edad = entero(estante?['ageMs']);

    final tiempoAdicional = ultimaConsulta == null
        ? 0
        : DateTime.now().difference(ultimaConsulta!).inMilliseconds;

    final edadTotal = edad == null ? null : edad + tiempoAdicional;

    final valida =
        errores['Inventario'] == null &&
        estante?['valid'] == true &&
        estante?['detected'] is bool &&
        edadTotal != null &&
        edadTotal >= 0 &&
        edadTotal <= 600000;

    bool? presente;

    if (valida) {
      presente = estante?['detected'] == true;
    }

    final esperado = estante?['expected'];

    final discrepancia = valida && esperado is bool && presente != esperado;

    Color color;
    String estado;
    IconData icono;

    if (discrepancia) {
      color = Colors.redAccent;
      estado = 'Discrepancia';
      icono = Icons.warning_amber;
    } else if (presente == true) {
      color = Colors.greenAccent;
      estado = 'Hay libro';
      icono = Icons.menu_book;
    } else if (presente == false) {
      color = Colors.orangeAccent;
      estado = 'Estante vacío';
      icono = Icons.inventory_2_outlined;
    } else {
      color = Colors.grey;
      estado = 'Sin lectura válida';
      icono = Icons.help_outline;
    }

    final String edadTexto;

    if (edadTotal == null || edadTotal < 0) {
      edadTexto = 'Sin registro';
    } else {
      edadTexto = '${edadTotal ~/ 1000} s';
    }

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color, width: discrepancia ? 2 : 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icono, color: color, size: 32),
              const SizedBox(height: 6),
              Text(
                'Estante ${posicion + 1}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                estado,
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontSize: 12),
              ),
              Text(
                'Libro ID: ${texto(estante?['bookId'])}',
                style: const TextStyle(fontSize: 11),
              ),
              Text(
                'Pasos: ${texto(estante?['steps'])}',
                style: const TextStyle(fontSize: 11),
              ),
              Text(
                'Lectura: $edadTexto',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> escanear() async {
    final aceptado = await confirmar(
      'Escanear inventario',
      'Comprueba presencialmente que el mecanismo esté '
          'despejado, que la puerta esté cerrada y que '
          'el mantenimiento esté activo.\n\n'
          'Autoriza primero el escaneo remoto desde '
          'el monitor serial mediante el comando '
          'AUTORIZAR_ESCANEO_REMOTO.',
    );

    if (!mounted || !aceptado) {
      return;
    }

    await ejecutar(
      BibliotecaService.escanearInventario,
      mensaje: 'Solicitud de escaneo enviada',
    );
  }

  // ====================================================
  // CONFIGURACION DE LA BIBLIOTECA
  // ====================================================

  Future<void> editarConfiguracion() async {
    if (!mounted || ocupado) {
      return;
    }

    if (errores['Configuración'] != null || configuracion.isEmpty) {
      mostrarMensaje('No se pudo consultar la configuración.', esError: true);

      return;
    }

    final actual = mapa(configuracion['configuracion'] ?? configuracion);

    final cambios = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        return _FormularioConfiguracion(configuracion: actual);
      },
    );

    if (!mounted || cambios == null) {
      return;
    }

    await ejecutar(
      () => BibliotecaService.actualizarConfiguracion(cambios),
      mensaje: 'Configuración actualizada',
    );
  }

  Future<void> mantenimiento() async {
    final aceptado = await confirmar(
      'Activar mantenimiento',
      'Se restringirán las operaciones normales '
          'de la biblioteca para realizar inspecciones '
          'y ajustes.',
    );

    if (!mounted || !aceptado) {
      return;
    }

    await ejecutar(
      BibliotecaService.activarMantenimiento,
      mensaje: 'Mantenimiento solicitado',
    );
  }

  // ====================================================
  // ALARMAS
  // ====================================================

  Future<void> reconocerAlarma(String id) async {
    await ejecutar(
      () => BibliotecaService.reconocerAlarma(id),
      mensaje: 'Alarma reconocida',
    );
  }

  Future<void> resolverAlarma(String id) async {
    final confirmado = await confirmar(
      'Resolver alarma',
      'Comprueba que la causa de la alarma '
          'haya sido atendida antes de resolverla.',
    );

    if (!mounted || !confirmado) {
      return;
    }

    await ejecutar(
      () => BibliotecaService.resolverAlarma(id),
      mensaje: 'Alarma resuelta',
    );
  }

  Widget tarjetaAlarma(Map<String, dynamic> alarma) {
    final id = alarma['id']?.toString();

    final estado = alarma['estado']?.toString() ?? '';

    final critica = alarma['severidad'] == 'critica';

    final activa = estado == 'activa';

    final reconocida = estado == 'reconocida';

    return Card(
      child: ExpansionTile(
        leading: Icon(
          Icons.warning_amber,
          color: critica ? Colors.redAccent : Colors.orangeAccent,
        ),
        title: Text(texto(alarma['titulo'] ?? alarma['tipo'])),
        subtitle: Text(texto(estado)),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text(texto(alarma['mensaje'])),
                const SizedBox(height: 8),
                Text(
                  'Fecha: '
                  '${texto(alarma['fecha_creacion'])}',
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (activa)
                      OutlinedButton(
                        onPressed: ocupado || id == null
                            ? null
                            : () => reconocerAlarma(id),
                        child: const Text('Reconocer'),
                      ),
                    if (reconocida)
                      OutlinedButton(
                        onPressed: ocupado || id == null
                            ? null
                            : () => resolverAlarma(id),
                        child: const Text('Resolver'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================
  // ESTADISTICAS
  // ====================================================

  Widget graficaPopulares() {
    final populares = lista(estadisticas['populares']);

    if (populares.isEmpty) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.bar_chart),
          title: Text('Todavía no hay estadísticas de préstamos.'),
        ),
      );
    }

    int maximo = 1;

    for (final libro in populares) {
      final cantidad = entero(libro['total_prestamos']) ?? 0;

      if (cantidad > maximo) {
        maximo = cantidad;
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Libros más solicitados',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 14),
            for (final libro in populares)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(texto(libro['titulo']))),
                        Text('${entero(libro['total_prestamos']) ?? 0}'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: ((entero(libro['total_prestamos']) ?? 0) / maximo)
                          .clamp(0.0, 1.0)
                          .toDouble(),
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(6),
                      color: Colors.lightBlueAccent,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ====================================================
  // INTERFAZ PRINCIPAL
  // ====================================================

  @override
  Widget build(BuildContext context) {
    if (cargando && !autorizado) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!autorizado) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.admin_panel_settings, size: 50),
              const SizedBox(height: 10),
              Text(
                error ?? 'Acceso administrativo restringido.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: ocupado ? null : cargar,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    final config = mapa(configuracion['configuracion'] ?? configuracion);

    final asignados = libros.where((libro) {
      final posicion = entero(libro['posicion']);

      return libro['activo'] == true &&
          posicion != null &&
          LibraryConfig.posicionValida(posicion);
    }).length;

    final disponibles = libros.where((libro) {
      final posicion = entero(libro['posicion']);

      return libro['activo'] == true &&
          libro['disponible'] == true &&
          posicion != null &&
          LibraryConfig.posicionValida(posicion);
    }).length;

    final alarmasActivas = alarmas.where((alarma) {
      return alarma['estado'] == 'activa';
    }).length;

    final capacidadReportada = entero(diagnostico['shelfCount']);

    final firmwareCompatible =
        capacidadReportada == LibraryConfig.numeroEstantes;

    final mantenimientoActivo = config['modo_mantenimiento'] == true;

    final servicioHabilitado = config['operaciones_habilitadas'] == true;

    return RefreshIndicator(
      onRefresh: cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          // ==========================================
          // ENCABEZADO
          // ==========================================

          encabezado(
            'Administración de la biblioteca',
            Icons.admin_panel_settings_outlined,
          ),

          if (ocupado) const LinearProgressIndicator(),

          if (error != null) aviso(error!),

          for (final entrada in errores.entries)
            aviso('${entrada.key}: ${entrada.value}'),

          if (mantenimientoActivo)
            const Card(
              child: ListTile(
                leading: Icon(Icons.construction, color: Colors.orangeAccent),
                title: Text('Modo mantenimiento activo'),
                subtitle: Text('Las operaciones normales están restringidas.'),
              ),
            ),

          if (!servicioHabilitado)
            const Card(
              child: ListTile(
                leading: Icon(Icons.lock_outline, color: Colors.orangeAccent),
                title: Text('Operaciones deshabilitadas'),
                subtitle: Text('El servicio todavía no está habilitado.'),
              ),
            ),

          if (capacidadReportada != null && !firmwareCompatible)
            aviso(
              'El firmware reporta una capacidad '
              'distinta a ocho estantes.',
            ),

          // ==========================================
          // RESUMEN
          // ==========================================
          Row(
            children: [
              Expanded(
                child: resumen(
                  'Capacidad',
                  '${LibraryConfig.numeroEstantes}',
                  Icons.library_books,
                  Colors.lightBlueAccent,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: resumen(
                  'Disponibles',
                  '$disponibles',
                  Icons.menu_book,
                  Colors.greenAccent,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: resumen(
                  'Alarmas',
                  '$alarmasActivas',
                  Icons.warning_amber,
                  Colors.orangeAccent,
                ),
              ),
            ],
          ),

          indicador(
            'Libros asignados',
            '$asignados / '
                '${LibraryConfig.numeroEstantes}',
            icono: Icons.inventory_2_outlined,
          ),

          // ==========================================
          // CATALOGO
          // ==========================================
          encabezado('Catálogo de libros', Icons.menu_book),

          FilledButton.icon(
            onPressed: ocupado ? null : () => editarLibro(),
            icon: const Icon(Icons.add),
            label: const Text('Registrar libro'),
          ),

          if (libros.isEmpty) const Text('Sin libros para mostrar.'),

          for (final libro in libros) tarjetaLibro(libro),

          // ==========================================
          // SUSTITUCIONES
          // ==========================================
          encabezado('Sustitución de libros', Icons.swap_horiz),

          OutlinedButton.icon(
            onPressed: ocupado ? null : iniciarSustitucion,
            icon: const Icon(Icons.swap_horiz),
            label: const Text('Iniciar sustitución'),
          ),

          if (sustituciones.isEmpty)
            const Text('Sin sustituciones registradas.'),

          for (final item in sustituciones) tarjetaSustitucion(item),

          // ==========================================
          // INVENTARIO FISICO
          // ==========================================
          encabezado('Inventario físico', Icons.inventory_2),

          const Text(
            'Inspecciones individuales de los seis '
            'estantes mediante el sensor infrarrojo.',
          ),

          const SizedBox(height: 10),

          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: LibraryConfig.numeroEstantes,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              mainAxisExtent: 155,
            ),
            itemBuilder: (context, index) {
              return tarjetaEstante(index);
            },
          ),

          const SizedBox(height: 10),

          OutlinedButton.icon(
            onPressed: ocupado ? null : escanear,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Escanear inventario'),
          ),

          const Text(
            'Las lecturas físicas se realizan '
            'secuencialmente, no al mismo tiempo.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),

          // ==========================================
          // DIAGNOSTICO
          // ==========================================
          encabezado('Diagnóstico del ESP32', Icons.memory),

          indicador(
            'Firmware',
            texto(diagnostico['firmwareVersion']),
            icono: Icons.developer_board,
          ),

          indicador(
            'Capacidad reportada',
            capacidadReportada == null
                ? 'Sin confirmar'
                : '$capacidadReportada estantes',
            icono: Icons.library_books,
            color: firmwareCompatible
                ? Colors.greenAccent
                : Colors.orangeAccent,
          ),

          indicador('Estado del sistema', texto(diagnostico['status'])),

          indicador(
            'Señal Wi-Fi',
            diagnostico['wifiRssi'] == null
                ? 'Sin información'
                : '${diagnostico['wifiRssi']} dBm',
            icono: Icons.wifi,
          ),

          indicador(
            'Dirección IP',
            texto(diagnostico['ipAddress']),
            icono: Icons.lan_outlined,
          ),

          indicador(
            'Posición conocida',
            texto(diagnostico['positionKnown']),
            icono: Icons.location_searching,
          ),

          indicador(
            'Sensor ultrasónico válido',
            texto(diagnostico['sensorValid']),
            icono: Icons.straighten,
            color: diagnostico['sensorValid'] == true
                ? Colors.greenAccent
                : Colors.orangeAccent,
          ),

          indicador(
            'Sensor infrarrojo válido',
            texto(diagnostico['irDetectionValid']),
            icono: Icons.sensors,
          ),

          indicador(
            'Cierre lógico de puerta',
            texto(diagnostico['doorClosedLogical']),
            icono: Icons.door_front_door,
          ),

          indicador(
            'Lector RFID',
            diagnostico['rfidReady'] == true
                ? 'Operativo'
                : diagnostico['rfidReady'] == false
                ? 'Sin respuesta'
                : 'Sin información',
            icono: Icons.credit_card,
            color: diagnostico['rfidReady'] == true
                ? Colors.greenAccent
                : Colors.orangeAccent,
          ),

          registro(
            diagnostico,
            titulo: 'Diagnóstico completo',
            subtitulo: 'Consultar todas las variables',
          ),

          // ==========================================
          // CALIBRACION
          // ==========================================
          encabezado('Calibración del carrusel', Icons.rotate_right),

          registro(
            calibracion,
            titulo: 'Posiciones calibradas',
            subtitulo: 'Configuración almacenada en el ESP32',
          ),

          const Text(
            'La calibración física debe realizarse '
            'presencialmente mediante el monitor serial.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),

          // ==========================================
          // CONTADORES
          // ==========================================
          encabezado('Contadores del dispositivo', Icons.analytics_outlined),

          indicador(
            'Movimientos del motor',
            texto(contadores['motorCycles']),
            icono: Icons.rotate_right,
          ),

          indicador(
            'Movimientos del servo',
            texto(contadores['servoCycles']),
            icono: Icons.settings,
          ),

          indicador(
            'Obstrucciones detectadas',
            texto(contadores['obstructionCount']),
            icono: Icons.warning_amber,
          ),

          indicador(
            'Reconexiones Wi-Fi',
            texto(contadores['wifiReconnections']),
            icono: Icons.wifi,
          ),

          indicador(
            'Reconexiones MQTT',
            texto(contadores['mqttReconnections']),
            icono: Icons.cloud_outlined,
          ),

          // ==========================================
          // CONFIGURACION
          // ==========================================
          encabezado('Configuración', Icons.settings),

          indicador('Modo mantenimiento', texto(config['modo_mantenimiento'])),

          indicador(
            'Operaciones habilitadas',
            texto(config['operaciones_habilitadas']),
          ),

          indicador(
            'Préstamos habilitados',
            texto(config['prestamos_habilitados']),
          ),

          indicador(
            'Devoluciones habilitadas',
            texto(config['devoluciones_habilitadas']),
          ),

          indicador(
            'Reservaciones habilitadas',
            texto(config['reservaciones_habilitadas']),
          ),

          indicador('Días de préstamo', texto(config['dias_prestamo'])),

          indicador('Horas de reservación', texto(config['horas_reservacion'])),

          indicador(
            'Máximo de préstamos por usuario',
            texto(config['max_prestamos_usuario']),
          ),

          indicador(
            'Máximo de reservaciones por usuario',
            texto(config['max_reservaciones_usuario']),
          ),

          OutlinedButton.icon(
            onPressed: ocupado ? null : editarConfiguracion,
            icon: const Icon(Icons.edit),
            label: const Text('Editar configuración'),
          ),

          OutlinedButton.icon(
            onPressed: ocupado ? null : mantenimiento,
            icon: const Icon(Icons.construction),
            label: const Text('Activar mantenimiento'),
          ),

          const Text(
            'La salida de mantenimiento debe '
            'confirmarse presencialmente desde '
            'el ESP32.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),

          // ==========================================
          // ALARMAS
          // ==========================================
          encabezado('Alarmas del sistema', Icons.notifications_active),

          if (alarmas.isEmpty)
            const Text('Sin alarmas registradas para mostrar.'),

          for (final alarma in alarmas) tarjetaAlarma(alarma),

          // ==========================================
          // ESTADISTICAS
          // ==========================================
          encabezado('Estadísticas', Icons.bar_chart),

          graficaPopulares(),

          registro(
            mapa(estadisticas['estadisticas']),
            titulo: 'Estadísticas generales',
            subtitulo: 'Resumen de actividad de la biblioteca',
          ),

          for (final item in lista(estadisticas['diarios']))
            registro(
              item,
              titulo: texto(item['fecha']),
              subtitulo: 'Actividad diaria',
            ),

          // ==========================================
          // HISTORIAL DE OPERACIONES
          // ==========================================
          encabezado('Historial de operaciones', Icons.receipt_long),

          if (operaciones.isEmpty) const Text('Sin operaciones registradas.'),

          for (final item in operaciones)
            registro(
              item,
              titulo: texto(item['tipo']),
              subtitulo: texto(item['estado']),
            ),

          // ==========================================
          // AUDITORIA
          // ==========================================
          encabezado('Auditoría administrativa', Icons.history),

          if (auditoria.isEmpty) const Text('Sin registros de auditoría.'),

          for (final item in auditoria)
            registro(
              item,
              titulo: texto(item['accion']),
              subtitulo: texto(item['fecha']),
            ),

          // ==========================================
          // ACTUALIZACION
          // ==========================================
          const SizedBox(height: 18),

          if (ultimaConsulta != null)
            Text(
              'Última consulta: '
              '${ultimaConsulta!.toLocal()}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey, fontSize: 11),
            ),

          const SizedBox(height: 12),

          OutlinedButton.icon(
            onPressed: ocupado ? null : cargar,
            icon: const Icon(Icons.refresh),
            label: Text(ocupado ? 'Consultando...' : 'Actualizar panel'),
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// ======================================================
// FORMULARIO DE REGISTRO Y EDICION DE LIBROS
// ======================================================

class _FormularioLibro extends StatefulWidget {
  final Map<String, dynamic>? libro;

  const _FormularioLibro({this.libro});

  @override
  State<_FormularioLibro> createState() => _FormularioLibroState();
}

class _FormularioLibroState extends State<_FormularioLibro> {
  final formKey = GlobalKey<FormState>();

  final campos = <String, TextEditingController>{};

  static const etiquetas = <String, String>{
    'titulo': 'Título',
    'autor': 'Autor',
    'categoria': 'Categoría',
    'descripcion': 'Descripción',
    'isbn': 'ISBN',
    'editorial': 'Editorial',
    'idioma': 'Idioma',
    'edicion': 'Edición',
    'anio_publicacion': 'Año de publicación',
    'paginas': 'Número de páginas',
  };

  static const camposNumericos = <String>{'anio_publicacion', 'paginas'};

  static const camposObligatorios = <String>{'titulo', 'autor', 'categoria'};

  bool destacado = false;

  @override
  void initState() {
    super.initState();

    for (final clave in etiquetas.keys) {
      campos[clave] = TextEditingController(
        text: widget.libro?[clave]?.toString() ?? '',
      );
    }

    destacado = widget.libro?['destacado'] == true;
  }

  @override
  void dispose() {
    for (final controller in campos.values) {
      controller.dispose();
    }

    super.dispose();
  }

  void guardar() {
    final formulario = formKey.currentState;

    if (formulario == null || !formulario.validate()) {
      return;
    }

    final datos = <String, dynamic>{};

    for (final entrada in campos.entries) {
      final valor = entrada.value.text.trim();

      if (camposNumericos.contains(entrada.key)) {
        if (valor.isNotEmpty) {
          final numero = int.tryParse(valor);

          if (numero != null) {
            datos[entrada.key] = numero;
          }
        }
      } else {
        datos[entrada.key] = valor;
      }
    }

    datos['destacado'] = destacado;

    Navigator.pop(context, datos);
  }

  String? validarCampo(String clave, String? valor) {
    final v = valor?.trim() ?? '';

    if (camposObligatorios.contains(clave) && v.isEmpty) {
      return 'Campo obligatorio';
    }

    if (camposNumericos.contains(clave) && v.isNotEmpty) {
      final numero = int.tryParse(v);

      if (numero == null || numero < 1 || numero > 100000) {
        return 'Número inválido';
      }
    }

    if (clave == 'anio_publicacion' && v.isNotEmpty) {
      final anio = int.tryParse(v);

      if (anio == null || anio > DateTime.now().year + 1) {
        return 'Año de publicación inválido';
      }
    }

    if (clave == 'descripcion' && v.length > 12000) {
      return 'Descripción demasiado extensa';
    }

    if (clave != 'descripcion' && v.length > 500) {
      return 'Texto demasiado extenso';
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.libro == null ? 'Registrar libro' : 'Editar libro'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final campo in etiquetas.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: campos[campo.key],
                      decoration: InputDecoration(
                        labelText: campo.value,
                        border: const OutlineInputBorder(),
                      ),
                      maxLines: campo.key == 'descripcion' ? 3 : 1,
                      keyboardType: camposNumericos.contains(campo.key)
                          ? TextInputType.number
                          : TextInputType.text,
                      validator: (valor) {
                        return validarCampo(campo.key, valor);
                      },
                    ),
                  ),

                SwitchListTile(
                  title: const Text('Libro destacado'),
                  value: destacado,
                  onChanged: (valor) {
                    setState(() {
                      destacado = valor;
                    });
                  },
                ),

                if (widget.libro == null)
                  const Text(
                    'El nuevo libro se registra '
                    'sin posición física asignada. '
                    'Posteriormente puede utilizarse '
                    'en una sustitución.',
                    style: TextStyle(fontSize: 12),
                  ),
              ],
            ),
          ),
        ),
      ),

      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text('Cancelar'),
        ),

        FilledButton(onPressed: guardar, child: const Text('Guardar')),
      ],
    );
  }
}

// ======================================================
// FORMULARIO DE CONFIGURACION
// ======================================================

class _FormularioConfiguracion extends StatefulWidget {
  final Map<String, dynamic> configuracion;

  const _FormularioConfiguracion({required this.configuracion});

  @override
  State<_FormularioConfiguracion> createState() =>
      _FormularioConfiguracionState();
}

class _FormularioConfiguracionState extends State<_FormularioConfiguracion> {
  final formKey = GlobalKey<FormState>();

  final controladores = <String, TextEditingController>{};

  final interruptores = <String, bool>{};

  static const campos = <String, String>{
    'dias_prestamo': 'Días de préstamo',
    'horas_reservacion': 'Horas de reservación',
    'max_prestamos_usuario': 'Máximo de préstamos',
    'max_reservaciones_usuario': 'Máximo de reservaciones',
  };

  static const opciones = <String, String>{
    'prestamos_habilitados': 'Permitir préstamos',
    'devoluciones_habilitadas': 'Permitir devoluciones',
    'reservaciones_habilitadas': 'Permitir reservaciones',
  };

  @override
  void initState() {
    super.initState();

    for (final clave in campos.keys) {
      controladores[clave] = TextEditingController(
        text: widget.configuracion[clave]?.toString() ?? '',
      );
    }

    for (final clave in opciones.keys) {
      interruptores[clave] = widget.configuracion[clave] == true;
    }
  }

  @override
  void dispose() {
    for (final controller in controladores.values) {
      controller.dispose();
    }

    super.dispose();
  }

  void guardar() {
    final formulario = formKey.currentState;

    if (formulario == null || !formulario.validate()) {
      return;
    }

    final datos = <String, dynamic>{};

    for (final campo in controladores.entries) {
      final numero = int.tryParse(campo.value.text.trim());

      if (numero == null) {
        return;
      }

      datos[campo.key] = numero;
    }

    datos.addAll(interruptores);

    Navigator.pop(context, datos);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Configuración de biblioteca'),

      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final campo in campos.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: controladores[campo.key],
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: campo.value,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (valor) {
                        final numero = int.tryParse(valor?.trim() ?? '');

                        if (numero == null || numero < 1) {
                          return 'Ingresa un entero positivo';
                        }

                        return null;
                      },
                    ),
                  ),

                for (final opcion in opciones.entries)
                  SwitchListTile(
                    title: Text(opcion.value),
                    value: interruptores[opcion.key] ?? false,
                    onChanged: (valor) {
                      setState(() {
                        interruptores[opcion.key] = valor;
                      });
                    },
                  ),

                const Text(
                  'Esta configuración no elimina las '
                  'protecciones del firmware ni el '
                  'bloqueo general de operaciones.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),

      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text('Cancelar'),
        ),

        FilledButton(onPressed: guardar, child: const Text('Guardar')),
      ],
    );
  }
}
