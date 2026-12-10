import 'dart:async';

import 'package:flutter/material.dart';

import '../services/supabase_service.dart';
import '../services/thingsboard_service.dart';
import '../services/nfc_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ThingsBoardService _iot = ThingsBoardService();

  static const Color _fondo = Color(0xFF0F172A);
  static const Color _tarjeta = Color(0xFF1E293B);
  static const Color _morado = Color(0xFF6366F1);
  static const Color _verde = Color(0xFF10B981);

  Map<String, dynamic> _perfil = {};

  Map<String, int> _estadisticas = {};

  List<Map<String, dynamic>> _credenciales = [];

  bool _cargando = true;
  bool _guardando = false;
  bool _vinculando = false;
  bool _consultando = false;
  bool _cancelando = false;
  bool _cerrandoSesion = false;

  bool _nfcDisponible = false;

  String _metodoPreferido = 'rfid';

  String? _error;
  String? _vinculacionId;

  String _mensajeVinculacion = '';

  DateTime? _expiracionVinculacion;

  int _segundosRestantes = 60;

  Timer? _timer;

  // ====================================================
  // INICIALIZACION
  // ====================================================

  @override
  void initState() {
    super.initState();

    _inicializar();
  }

  Future<void> _inicializar() async {
    await _cargarDatos();

    if (!mounted) return;

    await _recuperarVinculacion();
  }

  // ====================================================
  // CARGAR DATOS PERSONALES
  // ====================================================

  Future<void> _cargarDatos() async {
    if (!mounted) return;

    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final perfil = await SupabaseService.consultarPerfil();

      final credenciales = await SupabaseService.consultarCredenciales();

      final estadisticas = await SupabaseService.consultarEstadisticas();

      bool nfc = false;

      try {
        nfc = await NfcService.disponible();
      } catch (_) {
        nfc = false;
      }

      if (!mounted) return;

      setState(() {
        _perfil = perfil;

        _credenciales = credenciales;

        _estadisticas = estadisticas;

        _nfcDisponible = nfc;

        _metodoPreferido = perfil['metodo_preferido'] == 'nfc' ? 'nfc' : 'rfid';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
        });
      }
    }
  }

  // ====================================================
  // MENSAJES
  // ====================================================

  void _mostrarMensaje(String mensaje, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(mensaje),
          backgroundColor: error ? Colors.red.shade700 : _verde,
        ),
      );
  }

  // ====================================================
  // RECUPERAR VINCULACION PENDIENTE
  // ====================================================

  Future<void> _recuperarVinculacion() async {
    try {
      final datos = await _iot.recuperarVinculacionActiva();

      if (datos == null || !mounted) return;

      final expiracion = DateTime.tryParse(
        datos['fecha_expiracion']?.toString() ?? '',
      );

      setState(() {
        _vinculacionId = datos['id'].toString();

        _vinculando = true;

        _expiracionVinculacion =
            expiracion ?? DateTime.now().add(const Duration(seconds: 60));

        _mensajeVinculacion = 'Acerca tu tarjeta al lector RC522.';
      });

      _iniciarMonitoreo();
    } catch (e) {
      _mostrarMensaje('No se pudo recuperar la vinculación: $e', error: true);
    }
  }

  // ====================================================
  // INICIAR VINCULACION RFID
  // ====================================================

  Future<void> _vincularTarjeta() async {
    if (_vinculando || _guardando) return;

    setState(() {
      _vinculando = true;

      _vinculacionId = null;

      _segundosRestantes = 60;

      _mensajeVinculacion = 'Conectando con el lector RFID...';
    });

    try {
      final respuesta = await _iot.iniciarVinculacionRFID();

      if (!mounted) return;

      if (respuesta['success'] != true) {
        throw Exception(
          respuesta['message'] ?? 'No se pudo iniciar la vinculación.',
        );
      }

      final id = respuesta['enrollmentId']?.toString();

      if (id == null || id.isEmpty) {
        throw Exception('El servidor no devolvió un identificador.');
      }

      final duracion = (respuesta['expiresIn'] as num?)?.toInt() ?? 60;

      setState(() {
        _vinculacionId = id;

        _segundosRestantes = duracion;

        _expiracionVinculacion = DateTime.now().add(
          Duration(seconds: duracion),
        );

        _mensajeVinculacion = 'Acerca tu tarjeta al lector RC522.';
      });

      _iniciarMonitoreo();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _vinculando = false;
      });

      _mostrarMensaje('No se pudo vincular la tarjeta: $e', error: true);

      await _recuperarVinculacion();
    }
  }

  // ====================================================
  // MONITOREAR VINCULACION
  // ====================================================

  void _iniciarMonitoreo() {
    _timer?.cancel();

    _actualizarContador();

    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || !_vinculando) {
        _timer?.cancel();
        return;
      }

      _actualizarContador();

      if (!_consultando && !_cancelando) {
        unawaited(_consultarVinculacion());
      }
    });

    unawaited(_consultarVinculacion());
  }

  void _actualizarContador() {
    final expiracion = _expiracionVinculacion;

    if (!mounted || expiracion == null) {
      return;
    }

    final segundos = expiracion.difference(DateTime.now()).inSeconds;

    setState(() {
      _segundosRestantes = segundos.clamp(0, 120).toInt();
    });
  }

  Future<void> _consultarVinculacion() async {
    final id = _vinculacionId;

    if (id == null || _consultando || _cancelando || !_vinculando) {
      return;
    }

    _consultando = true;

    try {
      final respuesta = await _iot.consultarVinculacionRFID(vinculacionId: id);

      if (!mounted || !_vinculando || _vinculacionId != id) {
        return;
      }

      final estado = respuesta['estado']?.toString();

      if (estado == 'completada') {
        _finalizarVinculacionLocal();

        _mostrarMensaje('¡Tarjeta vinculada correctamente!');

        await _cargarDatos();

        return;
      }

      if (['rechazada', 'expirada', 'cancelada'].contains(estado)) {
        _finalizarVinculacionLocal();

        _mostrarMensaje(
          respuesta['message']?.toString() ?? 'La vinculación terminó: $estado',
          error: estado != 'cancelada',
        );

        return;
      }

      setState(() {
        _mensajeVinculacion =
            respuesta['message']?.toString() ?? 'Esperando lectura RFID...';
      });
    } catch (_) {
      if (!mounted || !_vinculando) return;

      setState(() {
        _mensajeVinculacion = 'Comprobando conexión con la biblioteca...';
      });
    } finally {
      _consultando = false;
    }
  }

  // ====================================================
  // FINALIZAR VINCULACION LOCAL
  // ====================================================

  void _finalizarVinculacionLocal() {
    _timer?.cancel();

    if (!mounted) return;

    setState(() {
      _vinculando = false;

      _vinculacionId = null;

      _expiracionVinculacion = null;

      _mensajeVinculacion = '';

      _segundosRestantes = 60;
    });
  }

  // ====================================================
  // CANCELAR VINCULACION
  // ====================================================

  Future<void> _cancelarVinculacion() async {
    final id = _vinculacionId;

    if (id == null || _cancelando || _consultando) {
      return;
    }

    setState(() {
      _cancelando = true;
    });

    try {
      final respuesta = await _iot.cancelarVinculacionRFID(vinculacionId: id);

      if (!mounted) return;

      final estado = respuesta['estado']?.toString();

      if (respuesta['success'] == true ||
          [
            'completada',
            'cancelada',
            'expirada',
            'rechazada',
          ].contains(estado)) {
        _finalizarVinculacionLocal();

        await _cargarDatos();

        _mostrarMensaje(
          estado == 'completada'
              ? 'La tarjeta ya fue vinculada.'
              : 'Vinculación finalizada.',
        );
      } else {
        _mostrarMensaje(
          respuesta['message']?.toString() ?? 'No se pudo cancelar.',
          error: true,
        );
      }
    } catch (e) {
      _mostrarMensaje('Error al cancelar: $e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _cancelando = false;
        });
      }
    }
  }

  // ====================================================
  // METODO PREFERIDO
  // ====================================================

  Future<void> _cambiarMetodo(String? metodo) async {
    if (metodo == null || _guardando || _vinculando) {
      return;
    }

    if (metodo == 'nfc') {
      bool disponible = false;

      try {
        disponible = await NfcService.disponible();
      } catch (_) {
        disponible = false;
      }

      if (!mounted) return;

      if (!disponible) {
        _mostrarMensaje(
          'Activa el NFC o utiliza un teléfono compatible. '
          'Desde Chrome no se puede escanear NFC.',
          error: true,
        );

        return;
      }
    }

    setState(() {
      _guardando = true;
    });

    try {
      await SupabaseService.actualizarMetodoPreferido(metodo);

      if (!mounted) return;

      setState(() {
        _metodoPreferido = metodo;
      });

      _mostrarMensaje('Método de identificación actualizado.');
    } catch (e) {
      _mostrarMensaje('No se pudo actualizar: $e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
        });
      }
    }
  }

  // ====================================================
  // PROBAR LECTURA NFC
  // ====================================================

  Future<void> _probarNFC() async {
    if (_guardando || _vinculando) return;

    setState(() {
      _guardando = true;
    });

    try {
      if (!await NfcService.disponible()) {
        throw Exception('El NFC no está disponible en este dispositivo.');
      }

      _mostrarMensaje('Acerca el teléfono a una etiqueta NFC.');

      final uid = await NfcService.leerEtiqueta();

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (ctx) {
          return AlertDialog(
            backgroundColor: _tarjeta,

            title: const Text('Etiqueta detectada'),

            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle, color: _verde, size: 54),

                const SizedBox(height: 16),

                const Text(
                  'La lectura NFC funciona correctamente.',
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 16),

                const Text('UID detectado:'),

                SelectableText(
                  uid,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                  ),
                ),

                const SizedBox(height: 12),

                const Text(
                  'Esta prueba no autoriza préstamos '
                  'ni activa el mecanismo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),

            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                },
                child: const Text('Aceptar'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      _mostrarMensaje(e.toString(), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
        });
      }
    }
  }

  // ====================================================
  // EDITAR PERFIL
  // ====================================================

  Future<void> _editarPerfil() async {
    final nombre = TextEditingController(
      text: _perfil['nombre']?.toString() ?? '',
    );

    final apellidos = TextEditingController(
      text: _perfil['apellidos']?.toString() ?? '',
    );

    final carrera = TextEditingController(
      text: _perfil['carrera']?.toString() ?? '',
    );

    final telefono = TextEditingController(
      text: _perfil['telefono']?.toString() ?? '',
    );

    final formulario = GlobalKey<FormState>();

    try {
      final aceptar = await showDialog<bool>(
        context: context,

        builder: (ctx) {
          return AlertDialog(
            backgroundColor: _tarjeta,

            title: const Text('Editar perfil'),

            content: SingleChildScrollView(
              child: Form(
                key: formulario,

                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  children: [
                    TextFormField(
                      controller: nombre,
                      decoration: const InputDecoration(labelText: 'Nombre'),

                      validator: (valor) {
                        if (valor == null || valor.trim().isEmpty) {
                          return 'Campo obligatorio';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 12),

                    TextFormField(
                      controller: apellidos,
                      decoration: const InputDecoration(labelText: 'Apellidos'),

                      validator: (valor) {
                        if (valor == null || valor.trim().isEmpty) {
                          return 'Campo obligatorio';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 12),

                    TextFormField(
                      controller: carrera,
                      decoration: const InputDecoration(labelText: 'Carrera'),
                    ),

                    const SizedBox(height: 12),

                    TextFormField(
                      controller: telefono,
                      keyboardType: TextInputType.phone,

                      decoration: const InputDecoration(labelText: 'Teléfono'),
                    ),
                  ],
                ),
              ),
            ),

            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx, false);
                },
                child: const Text('Cancelar'),
              ),

              ElevatedButton(
                onPressed: () {
                  if (formulario.currentState!.validate()) {
                    Navigator.pop(ctx, true);
                  }
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      );

      if (aceptar != true || !mounted) return;

      setState(() {
        _guardando = true;
      });

      await SupabaseService.actualizarPerfil(
        nombre: nombre.text,

        apellidos: apellidos.text,

        carrera: carrera.text,

        telefono: telefono.text,
      );

      await _cargarDatos();

      _mostrarMensaje('Perfil actualizado correctamente.');
    } catch (e) {
      _mostrarMensaje('Error al actualizar: $e', error: true);
    } finally {
      nombre.dispose();
      apellidos.dispose();
      carrera.dispose();
      telefono.dispose();

      if (mounted) {
        setState(() {
          _guardando = false;
        });
      }
    }
  }

  // ====================================================
  // NOTIFICACIONES
  // ====================================================

  Future<void> _mostrarNotificaciones() async {
    await Navigator.push(
      context,

      MaterialPageRoute(builder: (_) => const _NotificacionesScreen()),
    );
  }

  // ====================================================
  // HISTORIAL
  // ====================================================

  Future<void> _mostrarHistorial() async {
    await Navigator.push(
      context,

      MaterialPageRoute(builder: (_) => const _HistorialScreen()),
    );
  }

  // ====================================================
  // PRESTAMOS PERSONALES
  // ====================================================

  Future<void> _mostrarPrestamos() async {
    await Navigator.push(
      context,

      MaterialPageRoute(builder: (_) => const _PrestamosScreen()),
    );

    if (mounted) {
      await _cargarDatos();
    }
  }

  // ====================================================
  // CERRAR SESION
  // ====================================================

  Future<void> _cerrarSesion() async {
    if (_cerrandoSesion || _guardando || _vinculando) {
      return;
    }

    final aceptar = await showDialog<bool>(
      context: context,

      builder: (ctx) {
        return AlertDialog(
          backgroundColor: _tarjeta,

          title: const Text('Cerrar sesión'),

          content: const Text('¿Deseas salir de tu cuenta?'),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx, false);
              },
              child: const Text('Cancelar'),
            ),

            TextButton(
              onPressed: () {
                Navigator.pop(ctx, true);
              },

              child: const Text(
                'Cerrar sesión',

                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          ],
        );
      },
    );

    if (aceptar != true || !mounted) return;

    setState(() {
      _cerrandoSesion = true;
    });

    try {
      final navegador = Navigator.of(context);

      await SupabaseService.cerrarSesion();

      if (!mounted) return;

      navegador.popUntil((ruta) => ruta.isFirst);
    } catch (e) {
      _mostrarMensaje('Error al cerrar sesión: $e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _cerrandoSesion = false;
        });
      }
    }
  }

  // ====================================================
  // COMPONENTES VISUALES
  // ====================================================

  Widget _contenedor({required Widget child}) {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(16),

      decoration: BoxDecoration(
        color: _tarjeta,

        borderRadius: BorderRadius.circular(18),
      ),

      child: child,
    );
  }

  Widget _tituloSeccion(String titulo) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 12),

      child: Text(
        titulo,

        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
      ),
    );
  }

  Widget _datoPersonal(IconData icono, String etiqueta, String valor) {
    return ListTile(
      contentPadding: EdgeInsets.zero,

      leading: Icon(icono, color: _morado),

      title: Text(
        etiqueta,

        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),

      subtitle: Text(
        valor.trim().isEmpty ? 'Sin registrar' : valor,

        style: const TextStyle(color: Colors.white, fontSize: 15),
      ),
    );
  }

  Widget _estadistica(String titulo, int cantidad, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 18),

        decoration: BoxDecoration(
          color: _tarjeta,

          borderRadius: BorderRadius.circular(15),
        ),

        child: Column(
          children: [
            Text(
              cantidad.toString(),

              style: TextStyle(
                fontSize: 27,
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              titulo,

              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  // ====================================================
  // ENCABEZADO DEL PERFIL
  // ====================================================

  Widget _encabezado() {
    final nombre = _perfil['nombre']?.toString() ?? '';

    final apellidos = _perfil['apellidos']?.toString() ?? '';

    final correo = SupabaseService.usuarioActual?.email ?? '';

    final inicial = nombre.isEmpty ? 'U' : nombre[0].toUpperCase();

    return Column(
      children: [
        CircleAvatar(
          radius: 45,

          backgroundColor: _morado.withValues(alpha: 0.20),

          child: Text(
            inicial,

            style: const TextStyle(
              fontSize: 36,
              color: _morado,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        const SizedBox(height: 15),

        Text(
          '$nombre $apellidos'.trim(),

          textAlign: TextAlign.center,

          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 5),

        Text(
          correo,

          textAlign: TextAlign.center,

          style: const TextStyle(color: Colors.white54),
        ),

        const SizedBox(height: 10),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),

          decoration: BoxDecoration(
            color: _verde.withValues(alpha: 0.12),

            borderRadius: BorderRadius.circular(30),
          ),

          child: const Text(
            'Cuenta personal',

            style: TextStyle(color: _verde, fontSize: 12),
          ),
        ),

        const SizedBox(height: 25),

        Row(
          children: [
            _estadistica('Activos', _estadisticas['activos'] ?? 0, _morado),

            const SizedBox(width: 8),

            _estadistica('Devueltos', _estadisticas['devueltos'] ?? 0, _verde),

            const SizedBox(width: 8),

            _estadistica(
              'Vencidos',
              _estadisticas['vencidos'] ?? 0,
              Colors.orangeAccent,
            ),
          ],
        ),
      ],
    );
  }

  // ====================================================
  // INFORMACION PERSONAL
  // ====================================================

  Widget _informacionPersonal() {
    return _contenedor(
      child: Column(
        children: [
          _datoPersonal(
            Icons.badge_outlined,
            'Matrícula',
            _perfil['matricula']?.toString() ?? '',
          ),

          const Divider(),

          _datoPersonal(
            Icons.school_outlined,
            'Carrera',
            _perfil['carrera']?.toString() ?? '',
          ),

          const Divider(),

          _datoPersonal(
            Icons.phone_outlined,
            'Teléfono',
            _perfil['telefono']?.toString() ?? '',
          ),

          const SizedBox(height: 10),

          SizedBox(
            width: double.infinity,

            child: OutlinedButton.icon(
              onPressed: _guardando || _vinculando ? null : _editarPerfil,

              icon: const Icon(Icons.edit_outlined),

              label: const Text('Editar información'),
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================
  // TARJETAS RFID
  // ====================================================

  Widget _tarjetaCredencial(Map<String, dynamic> credencial) {
    final activa = credencial['activa'] == true;

    final verificada = credencial['verificada'] == true;

    final disponible = activa && verificada;

    final uid = credencial['uid']?.toString() ?? '';

    final uidVisible = uid.length > 4
        ? '•••• ${uid.substring(uid.length - 4)}'
        : 'Credencial RFID';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),

      decoration: BoxDecoration(
        color: _fondo,

        borderRadius: BorderRadius.circular(12),
      ),

      child: ListTile(
        leading: Icon(
          Icons.credit_card,

          color: disponible ? _verde : Colors.orangeAccent,
        ),

        title: Text(credencial['nombre']?.toString() ?? 'Mi tarjeta RFID'),

        subtitle: Text(
          '$uidVisible\n'
          '${disponible ? 'Verificada y activa' : 'No disponible'}',

          style: TextStyle(
            fontSize: 12,

            color: disponible ? _verde : Colors.orangeAccent,
          ),
        ),

        trailing: Icon(
          disponible ? Icons.verified : Icons.info_outline,

          color: disponible ? _verde : Colors.orangeAccent,
        ),
      ),
    );
  }

  Widget _seccionRFID() {
    return _contenedor(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Row(
            children: [
              Icon(Icons.credit_card, color: _morado, size: 26),

              SizedBox(width: 12),

              Expanded(
                child: Text(
                  'Tarjetas RFID personales',

                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),

          const SizedBox(height: 15),

          if (_credenciales.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),

              child: Text(
                'Todavía no tienes tarjetas vinculadas. '
                'Puedes registrar una o utilizar NFC.',
                style: TextStyle(color: Colors.white54),
              ),
            ),

          ..._credenciales.map(_tarjetaCredencial),

          if (!_vinculando)
            SizedBox(
              width: double.infinity,

              child: ElevatedButton.icon(
                onPressed: _guardando ? null : _vincularTarjeta,

                style: ElevatedButton.styleFrom(
                  backgroundColor: _morado,
                  foregroundColor: Colors.white,

                  padding: const EdgeInsets.all(14),
                ),

                icon: const Icon(Icons.add),

                label: const Text('Vincular tarjeta RFID'),
              ),
            ),

          if (_vinculando) _panelVinculacion(),
        ],
      ),
    );
  }

  // ====================================================
  // PANEL DE VINCULACION
  // ====================================================

  Widget _panelVinculacion() {
    final minutos = (_segundosRestantes ~/ 60).toString().padLeft(2, '0');

    final segundos = (_segundosRestantes % 60).toString().padLeft(2, '0');

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(18),

      decoration: BoxDecoration(
        color: _fondo,

        borderRadius: BorderRadius.circular(15),

        border: Border.all(color: _morado),
      ),

      child: Column(
        children: [
          const Icon(Icons.contactless, size: 75, color: _morado),

          const SizedBox(height: 15),

          const Text(
            'Vincular tarjeta',

            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 10),

          Text(
            _mensajeVinculacion,

            textAlign: TextAlign.center,

            style: const TextStyle(color: Colors.white70),
          ),

          const SizedBox(height: 20),

          if (_vinculacionId != null)
            Text(
              '$minutos:$segundos',

              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.bold,
                color: _morado,
              ),
            ),

          const SizedBox(height: 15),

          LinearProgressIndicator(
            value: _vinculacionId == null
                ? null
                : (_segundosRestantes / 60).clamp(0.0, 1.0).toDouble(),

            color: _morado,

            backgroundColor: Colors.white12,
          ),

          const SizedBox(height: 18),

          const Text(
            'No necesitas escribir el UID. '
            'El lector detectará tu tarjeta automáticamente.',

            textAlign: TextAlign.center,

            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),

          const SizedBox(height: 12),

          OutlinedButton(
            onPressed: _cancelando || _consultando || _vinculacionId == null
                ? null
                : _cancelarVinculacion,

            child: Text(_cancelando ? 'Cancelando...' : 'Cancelar vinculación'),
          ),
        ],
      ),
    );
  }

  // ====================================================
  // SECCION NFC
  // ====================================================

  Widget _seccionNFC() {
    return _contenedor(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              const Icon(Icons.nfc, color: _morado, size: 28),

              const SizedBox(width: 12),

              const Expanded(
                child: Text(
                  'NFC del teléfono',

                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),

              Icon(
                _nfcDisponible ? Icons.check_circle : Icons.info_outline,

                color: _nfcDisponible ? _verde : Colors.orangeAccent,
              ),
            ],
          ),

          const SizedBox(height: 14),

          Text(
            _nfcDisponible
                ? 'NFC disponible en este dispositivo.'
                : 'NFC desactivado o no compatible '
                      'con este dispositivo.',

            style: TextStyle(
              color: _nfcDisponible ? _verde : Colors.orangeAccent,

              fontSize: 13,
            ),
          ),

          const SizedBox(height: 10),

          const Text(
            'Utiliza el teléfono para escanear la '
            'etiqueta NFC instalada en la biblioteca. '
            'No necesitas una tarjeta personal.',

            style: TextStyle(color: Colors.white54),
          ),

          const SizedBox(height: 15),

          SizedBox(
            width: double.infinity,

            child: OutlinedButton.icon(
              onPressed: _guardando || _vinculando ? null : _probarNFC,

              icon: const Icon(Icons.nfc),

              label: const Text('Probar lectura NFC'),
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================
  // METODO PREFERIDO
  // ====================================================

  Widget _seccionPreferencias() {
    return _contenedor(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Text(
            'Método de identificación preferido',

            style: TextStyle(fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 12),

          DropdownButtonFormField<String>(
            initialValue: _metodoPreferido,

            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.verified_user_outlined),

              filled: true,

              fillColor: _fondo,

              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),

                borderSide: BorderSide.none,
              ),
            ),

            items: const [
              DropdownMenuItem(value: 'rfid', child: Text('Tarjeta RFID')),

              DropdownMenuItem(value: 'nfc', child: Text('NFC del teléfono')),
            ],

            onChanged: _guardando || _vinculando ? null : _cambiarMetodo,
          ),

          const SizedBox(height: 12),

          const Text(
            'Podrás elegir cualquiera de los dos '
            'métodos al solicitar o devolver un libro.',

            style: TextStyle(fontSize: 12, color: Colors.white54),
          ),
        ],
      ),
    );
  }

  // ====================================================
  // OPCIONES
  // ====================================================

  Widget _opcion(
    IconData icono,
    String titulo,
    String descripcion,
    VoidCallback accion,
  ) {
    return ListTile(
      contentPadding: EdgeInsets.zero,

      leading: Icon(icono, color: _morado),

      title: Text(titulo),

      subtitle: Text(
        descripcion,

        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),

      trailing: const Icon(Icons.chevron_right),

      onTap: _vinculando || _guardando ? null : accion,
    );
  }

  Widget _seccionOpciones() {
    return _contenedor(
      child: Column(
        children: [
          _opcion(
            Icons.menu_book_outlined,

            'Mis préstamos',

            'Consulta tus libros y fechas de entrega',

            _mostrarPrestamos,
          ),

          const Divider(),

          _opcion(
            Icons.history,

            'Mi historial',

            'Préstamos y devoluciones realizadas',

            _mostrarHistorial,
          ),

          const Divider(),

          _opcion(
            Icons.notifications_none,

            'Notificaciones',

            'Avisos relacionados con tu cuenta',

            _mostrarNotificaciones,
          ),
        ],
      ),
    );
  }

  // ====================================================
  // INTERFAZ PRINCIPAL
  // ====================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fondo,

      appBar: AppBar(
        backgroundColor: _tarjeta,

        title: const Text(
          'Mi perfil',

          style: TextStyle(fontWeight: FontWeight.bold),
        ),

        actions: [
          IconButton(
            tooltip: 'Actualizar perfil',

            onPressed: _cargando || _guardando || _vinculando
                ? null
                : _cargarDatos,

            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: _cargando
          ? const Center(child: CircularProgressIndicator(color: _morado))
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(25),

                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Colors.redAccent,
                      size: 45,
                    ),

                    const SizedBox(height: 15),

                    Text(_error!, textAlign: TextAlign.center),

                    const SizedBox(height: 15),

                    ElevatedButton(
                      onPressed: _cargarDatos,

                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: () async {
                if (!_vinculando && !_guardando) {
                  await _cargarDatos();
                }
              },

              child: ListView(
                padding: const EdgeInsets.all(18),

                children: [
                  const SizedBox(height: 10),

                  _encabezado(),

                  _tituloSeccion('Información personal'),

                  _informacionPersonal(),

                  _tituloSeccion('Mis credenciales'),

                  _seccionRFID(),

                  const SizedBox(height: 15),

                  _seccionNFC(),

                  _tituloSeccion('Preferencias'),

                  _seccionPreferencias(),

                  _tituloSeccion('Actividad personal'),

                  _seccionOpciones(),

                  const SizedBox(height: 25),

                  OutlinedButton.icon(
                    onPressed: _cerrandoSesion || _guardando || _vinculando
                        ? null
                        : _cerrarSesion,

                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,

                      side: const BorderSide(color: Colors.redAccent),

                      padding: const EdgeInsets.all(16),
                    ),

                    icon: const Icon(Icons.logout),

                    label: Text(
                      _cerrandoSesion ? 'Cerrando sesión...' : 'Cerrar sesión',
                    ),
                  ),

                  const SizedBox(height: 15),

                  const Text(
                    'Smart Library IoT',

                    textAlign: TextAlign.center,

                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();

    super.dispose();
  }
}

// ======================================================
// PANTALLA DE PRESTAMOS PERSONALES
// ======================================================

class _PrestamosScreen extends StatefulWidget {
  const _PrestamosScreen();

  @override
  State<_PrestamosScreen> createState() => _PrestamosScreenState();
}

class _PrestamosScreenState extends State<_PrestamosScreen> {
  late Future<List<Map<String, dynamic>>> _datos;

  @override
  void initState() {
    super.initState();

    _datos = SupabaseService.consultarPrestamos();
  }

  Future<void> _actualizar() async {
    setState(() {
      _datos = SupabaseService.consultarPrestamos();
    });

    await _datos;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mis préstamos')),

      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _datos,

        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: ElevatedButton(
                onPressed: _actualizar,

                child: const Text('Error al cargar. Reintentar'),
              ),
            );
          }

          final prestamos = snapshot.data ?? [];

          if (prestamos.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  Icon(
                    Icons.menu_book_outlined,
                    size: 65,
                    color: Colors.white38,
                  ),

                  SizedBox(height: 15),

                  Text('Todavía no tienes préstamos.'),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _actualizar,

            child: ListView.builder(
              padding: const EdgeInsets.all(16),

              itemCount: prestamos.length,

              itemBuilder: (context, index) {
                final prestamo = prestamos[index];

                final libro = prestamo['libros'];

                final titulo = libro is Map
                    ? libro['titulo']?.toString() ?? 'Libro'
                    : 'Libro';

                final estado = prestamo['estado']?.toString() ?? '';

                final dias = SupabaseService.diasRestantes(
                  prestamo['fecha_limite'],
                );

                final vencido =
                    estado == 'vencido' ||
                    (estado == 'activo' &&
                        dias != null &&
                        dias <= 0 &&
                        (DateTime.tryParse(
                              prestamo['fecha_limite']?.toString() ?? '',
                            )?.isBefore(DateTime.now()) ??
                            false));

                final devuelto = estado == 'devuelto';

                final color = devuelto
                    ? Colors.greenAccent
                    : vencido
                    ? Colors.redAccent
                    : Colors.indigoAccent;

                return Card(
                  color: const Color(0xFF1E293B),

                  margin: const EdgeInsets.only(bottom: 12),

                  child: Padding(
                    padding: const EdgeInsets.all(16),

                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,

                      children: [
                        Text(
                          titulo,

                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 8),

                        Text(
                          devuelto
                              ? 'Devuelto'
                              : vencido
                              ? 'Vencido'
                              : 'Préstamo activo',

                          style: TextStyle(color: color),
                        ),

                        const SizedBox(height: 12),

                        Text(
                          'Préstamo: '
                          '${SupabaseService.formatearFecha(prestamo['fecha_prestamo'])}',
                        ),

                        const SizedBox(height: 5),

                        Text(
                          'Fecha límite: '
                          '${SupabaseService.formatearFecha(prestamo['fecha_limite'])}',
                        ),

                        if (devuelto)
                          Text(
                            'Devuelto: '
                            '${SupabaseService.formatearFecha(prestamo['fecha_devolucion'])}',
                          ),

                        if (!devuelto)
                          const Padding(
                            padding: EdgeInsets.only(top: 12),

                            child: Text(
                              'Utiliza la sección Devolver '
                              'para regresar este libro.',

                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ======================================================
// PANTALLA DE HISTORIAL
// ======================================================

class _HistorialScreen extends StatefulWidget {
  const _HistorialScreen();

  @override
  State<_HistorialScreen> createState() => _HistorialScreenState();
}

class _HistorialScreenState extends State<_HistorialScreen> {
  late Future<List<Map<String, dynamic>>> _datos;

  @override
  void initState() {
    super.initState();

    _datos = SupabaseService.consultarHistorial();
  }

  Future<void> _actualizar() async {
    setState(() {
      _datos = SupabaseService.consultarHistorial();
    });

    await _datos;
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'completada':
        return Colors.greenAccent;

      case 'cancelada':
        return Colors.white54;

      case 'error':
      case 'requiere_revision':
        return Colors.redAccent;

      default:
        return Colors.orangeAccent;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mi historial')),

      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _datos,

        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: ElevatedButton(
                onPressed: _actualizar,

                child: const Text('Error al cargar. Reintentar'),
              ),
            );
          }

          final operaciones = snapshot.data ?? [];

          if (operaciones.isEmpty) {
            return const Center(child: Text('Todavía no tienes operaciones.'));
          }

          return RefreshIndicator(
            onRefresh: _actualizar,

            child: ListView.builder(
              padding: const EdgeInsets.all(16),

              itemCount: operaciones.length,

              itemBuilder: (context, index) {
                final operacion = operaciones[index];

                final libro = operacion['libros'];

                final titulo = libro is Map
                    ? libro['titulo']?.toString() ?? 'Libro'
                    : 'Libro';

                final estado = operacion['estado']?.toString() ?? '';

                final devolucion = operacion['tipo'] == 'devolucion';

                final metodo =
                    operacion['metodo_autenticacion']
                        ?.toString()
                        .toUpperCase() ??
                    '';

                return Card(
                  color: const Color(0xFF1E293B),

                  child: ListTile(
                    leading: Icon(
                      devolucion ? Icons.assignment_return : Icons.menu_book,

                      color: _colorEstado(estado),
                    ),

                    title: Text(titulo),

                    subtitle: Text(
                      '${devolucion ? 'Devolución' : 'Préstamo'}'
                      ' · $metodo\n'
                      '${SupabaseService.formatearFecha(operacion['fecha_creacion'])}\n'
                      '${estado.replaceAll('_', ' ')}',
                    ),

                    isThreeLine: true,

                    trailing: Icon(
                      estado == 'completada'
                          ? Icons.check_circle
                          : Icons.info_outline,

                      color: _colorEstado(estado),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ======================================================
// PANTALLA DE NOTIFICACIONES
// ======================================================

class _NotificacionesScreen extends StatefulWidget {
  const _NotificacionesScreen();

  @override
  State<_NotificacionesScreen> createState() => _NotificacionesScreenState();
}

class _NotificacionesScreenState extends State<_NotificacionesScreen> {
  late Future<List<Map<String, dynamic>>> _datos;

  @override
  void initState() {
    super.initState();

    _datos = SupabaseService.consultarNotificaciones();
  }

  Future<void> _actualizar() async {
    setState(() {
      _datos = SupabaseService.consultarNotificaciones();
    });

    await _datos;
  }

  Future<void> _marcarLeida(String id) async {
    try {
      await SupabaseService.marcarNotificacionLeida(id);

      if (mounted) {
        await _actualizar();
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _marcarTodas() async {
    try {
      await SupabaseService.marcarTodasNotificacionesLeidas();

      if (mounted) {
        await _actualizar();
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones'),

        actions: [
          IconButton(
            tooltip: 'Marcar todas como leídas',

            onPressed: _marcarTodas,

            icon: const Icon(Icons.done_all),
          ),
        ],
      ),

      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _datos,

        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: ElevatedButton(
                onPressed: _actualizar,

                child: const Text('Error al cargar. Reintentar'),
              ),
            );
          }

          final notificaciones = snapshot.data ?? [];

          if (notificaciones.isEmpty) {
            return const Center(child: Text('No tienes notificaciones.'));
          }

          return RefreshIndicator(
            onRefresh: _actualizar,

            child: ListView.builder(
              padding: const EdgeInsets.all(16),

              itemCount: notificaciones.length,

              itemBuilder: (context, index) {
                final notificacion = notificaciones[index];

                final leida = notificacion['leida'] == true;

                return Card(
                  color: const Color(0xFF1E293B),

                  child: ListTile(
                    leading: Icon(
                      leida
                          ? Icons.notifications_none
                          : Icons.notifications_active,

                      color: leida ? Colors.white54 : Colors.indigoAccent,
                    ),

                    title: Text(
                      notificacion['titulo']?.toString() ?? 'Notificación',

                      style: TextStyle(
                        fontWeight: leida ? FontWeight.normal : FontWeight.bold,
                      ),
                    ),

                    subtitle: Text(
                      '${notificacion['mensaje'] ?? ''}\n\n'
                      '${SupabaseService.formatearFecha(notificacion['fecha'])}',
                    ),

                    isThreeLine: true,

                    onTap: leida
                        ? null
                        : () => _marcarLeida(notificacion['id'].toString()),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
