import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';
import 'nfc_service.dart';

class ThingsBoardService {
  bool _conectado = false;

  String? _operacionActualId;
  String? _vinculacionActualId;

  bool get conectado => _conectado;
  bool get isConnected => _conectado;

  String? get operacionActualId => _operacionActualId;

  String? get vinculacionActualId => _vinculacionActualId;

  // ====================================================
  // COMUNICACION SEGURA CON SUPABASE
  // ====================================================

  Future<Map<String, dynamic>> _ejecutar(
    String accion, {
    Map<String, dynamic> parametros = const {},
  }) async {
    final cliente = SupabaseService.client;

    final sesion = cliente.auth.currentSession;

    if (sesion == null) {
      throw Exception('Debes iniciar sesión.');
    }

    try {
      final respuesta = await cliente.functions
          .invoke(
            'biblioteca-iot',

            headers: {'Authorization': 'Bearer ${sesion.accessToken}'},

            body: {'accion': accion, 'params': parametros},
          )
          .timeout(const Duration(seconds: 90));

      final datos = respuesta.data;

      if (datos is! Map) {
        throw Exception('Respuesta inválida del servidor.');
      }

      return Map<String, dynamic>.from(datos);
    } on TimeoutException {
      throw Exception(
        'Tiempo de espera agotado. '
        'Consulta el estado antes de repetir '
        'la operación.',
      );
    } on FunctionException catch (e) {
      final detalles = e.details;

      if (detalles is Map && detalles['message'] != null) {
        throw Exception(detalles['message'].toString());
      }

      if (e.status == 401) {
        throw Exception(
          'Tu sesión expiró. '
          'Inicia sesión nuevamente.',
        );
      }

      throw Exception(
        'Error de comunicación con la biblioteca '
        '(${e.status}).',
      );
    }
  }

  // ====================================================
  // CONEXION AUTOMATICA
  // ====================================================

  Future<Map<String, dynamic>> conectar() async {
    try {
      final respuesta = await _ejecutar('conectar');

      if (respuesta['success'] != true) {
        _conectado = false;

        throw Exception(
          respuesta['message'] ?? 'No se pudo conectar con la biblioteca.',
        );
      }

      _conectado = true;

      return respuesta;
    } catch (_) {
      _conectado = false;

      rethrow;
    }
  }

  // Compatibilidad con versiones anteriores.

  Future<void> login(String correo, String contrasena) async {
    await conectar();
  }

  void cerrarSesion() {
    _conectado = false;

    _operacionActualId = null;
    _vinculacionActualId = null;
  }

  // ====================================================
  // CONSULTAR ESTADO DEL ESP32
  // ====================================================

  Future<Map<String, dynamic>> consultarEstado() async {
    return await _ejecutar('getStatus');
  }

  // ====================================================
  // CONSULTAR INVENTARIO
  // ====================================================

  Future<Map<String, dynamic>> consultarInventario() async {
    return await _ejecutar('getInventory');
  }

  // ====================================================
  // CONSULTAR SENSORES
  // ====================================================

  Future<Map<String, dynamic>> consultarSensores() async {
    return await _ejecutar('getSensorData');
  }

  // ====================================================
  // CONSULTAR PUERTA
  // ====================================================

  Future<Map<String, dynamic>> consultarPuerta() async {
    return await _ejecutar('getDoorStatus');
  }

  // ====================================================
  // CONSULTAR TELEMETRIA
  // ====================================================

  Future<Map<String, dynamic>> consultarTelemetria() async {
    return await _ejecutar('getTelemetry');
  }

  // ====================================================
  // INICIAR VINCULACION RFID
  // ====================================================

  Future<Map<String, dynamic>> iniciarVinculacionRFID() async {
    final respuesta = await _ejecutar('startRfidEnrollment');

    if (respuesta['success'] == true) {
      _vinculacionActualId = respuesta['enrollmentId']?.toString();
    }

    return respuesta;
  }

  // ====================================================
  // CONSULTAR VINCULACION RFID
  // ====================================================

  Future<Map<String, dynamic>> consultarVinculacionRFID({
    String? vinculacionId,
  }) async {
    final id = vinculacionId ?? _vinculacionActualId;

    if (id == null || id.isEmpty) {
      throw Exception('No existe una vinculación activa.');
    }

    final respuesta = await _ejecutar(
      'getRfidEnrollment',

      parametros: {'enrollmentId': id},
    );

    final estado = respuesta['estado']?.toString();

    if (['completada', 'cancelada', 'expirada', 'rechazada'].contains(estado)) {
      _vinculacionActualId = null;
    }

    return respuesta;
  }

  // ====================================================
  // CANCELAR VINCULACION RFID
  // ====================================================

  Future<Map<String, dynamic>> cancelarVinculacionRFID({
    String? vinculacionId,
  }) async {
    final id = vinculacionId ?? _vinculacionActualId;

    if (id == null || id.isEmpty) {
      throw Exception('No existe una vinculación activa.');
    }

    final respuesta = await _ejecutar(
      'cancelRfidEnrollment',

      parametros: {'enrollmentId': id},
    );

    if (respuesta['success'] == true) {
      _vinculacionActualId = null;
    }

    return respuesta;
  }

  // ====================================================
  // COMPROBAR NFC DEL TELEFONO
  // ====================================================

  Future<bool> nfcDisponible() async {
    return await NfcService.disponible();
  }

  // ====================================================
  // ESCANEAR ETIQUETA NFC
  // ====================================================

  Future<String> escanearEtiquetaNFC() async {
    if (!await nfcDisponible()) {
      throw Exception(
        'Tu teléfono no tiene NFC disponible. '
        'Puedes utilizar una tarjeta RFID.',
      );
    }

    return await NfcService.leerEtiqueta();
  }

  // ====================================================
  // SOLICITAR LIBRO
  // ====================================================

  Future<Map<String, dynamic>> solicitarLibro({
    required int libro,

    int? posicion,

    String? uid,

    String metodo = 'rfid',

    String? credencialId,

    String? etiquetaNfcUid,
  }) async {
    return await _crearOperacion(
      libro: libro,

      metodo: metodo,

      credencialId: credencialId,

      etiquetaNfcUid: etiquetaNfcUid,

      esDevolucion: false,
    );
  }

  // ====================================================
  // DEVOLVER LIBRO
  // ====================================================

  Future<Map<String, dynamic>> devolverLibro({
    required int libro,

    int? posicion,

    String? uid,

    String metodo = 'rfid',

    String? credencialId,

    String? etiquetaNfcUid,
  }) async {
    return await _crearOperacion(
      libro: libro,

      metodo: metodo,

      credencialId: credencialId,

      etiquetaNfcUid: etiquetaNfcUid,

      esDevolucion: true,
    );
  }

  // ====================================================
  // CREAR OPERACION PERSONAL
  // ====================================================

  Future<Map<String, dynamic>> _crearOperacion({
    required int libro,

    required String metodo,

    required bool esDevolucion,

    String? credencialId,

    String? etiquetaNfcUid,
  }) async {
    if (libro < 1 || libro > 4) {
      throw Exception('El libro seleccionado no es válido.');
    }

    metodo = metodo.toLowerCase().trim();

    if (metodo != 'rfid' && metodo != 'nfc') {
      throw Exception('Método de identificación no válido.');
    }

    final parametros = <String, dynamic>{'bookId': libro, 'authMethod': metodo};

    // RFID:
    // Supabase obtiene el UID de la credencial
    // registrada en la cuenta del usuario.

    if (metodo == 'rfid') {
      if (credencialId != null && credencialId.isNotEmpty) {
        parametros['credentialId'] = credencialId;
      }
    }

    // NFC:
    // Escanear la etiqueta fija de la biblioteca.

    if (metodo == 'nfc') {
      String uid = etiquetaNfcUid ?? '';

      if (uid.isEmpty) {
        uid = await escanearEtiquetaNFC();
      }

      uid = NfcService.normalizarUid(uid);

      if (!RegExp(r'^([0-9A-F]{8}|[0-9A-F]{14}|[0-9A-F]{20})$').hasMatch(uid)) {
        throw Exception('La etiqueta NFC no es válida.');
      }

      parametros['tagUid'] = uid;
    }

    final respuesta = await _ejecutar(
      esDevolucion ? 'returnBook' : 'requestBook',

      parametros: parametros,
    );

    if (respuesta['success'] == true) {
      _operacionActualId = respuesta['operationId']?.toString();
    }

    return respuesta;
  }

  // ====================================================
  // SOLICITAR LIBRO MEDIANTE RFID
  // ====================================================

  Future<Map<String, dynamic>> solicitarLibroRFID({
    required int libro,
    String? credencialId,
  }) async {
    return await solicitarLibro(
      libro: libro,

      metodo: 'rfid',

      credencialId: credencialId,
    );
  }

  // ====================================================
  // SOLICITAR LIBRO MEDIANTE NFC
  // ====================================================

  Future<Map<String, dynamic>> solicitarLibroNFC({required int libro}) async {
    return await solicitarLibro(libro: libro, metodo: 'nfc');
  }

  // ====================================================
  // DEVOLVER LIBRO MEDIANTE RFID
  // ====================================================

  Future<Map<String, dynamic>> devolverLibroRFID({
    required int libro,
    String? credencialId,
  }) async {
    return await devolverLibro(
      libro: libro,

      metodo: 'rfid',

      credencialId: credencialId,
    );
  }

  // ====================================================
  // DEVOLVER LIBRO MEDIANTE NFC
  // ====================================================

  Future<Map<String, dynamic>> devolverLibroNFC({required int libro}) async {
    return await devolverLibro(libro: libro, metodo: 'nfc');
  }

  // ====================================================
  // CONSULTAR RESULTADO DE OPERACION
  // ====================================================

  Future<Map<String, dynamic>> consultarOperacion({String? operacionId}) async {
    final id = operacionId ?? _operacionActualId;

    if (id == null || id.isEmpty) {
      throw Exception('No existe una operación para consultar.');
    }

    final respuesta = await _ejecutar(
      'getOperationResult',

      parametros: {'operationId': id},
    );

    final estado = respuesta['estado']?.toString();

    if (['completada', 'cancelada', 'error'].contains(estado)) {
      if (_operacionActualId == id) {
        _operacionActualId = null;
      }
    }

    return respuesta;
  }

  // ====================================================
  // CANCELAR SOLICITUD
  // ====================================================

  Future<Map<String, dynamic>> cancelarSolicitud({String? operacionId}) async {
    final id = operacionId ?? _operacionActualId;

    if (id == null || id.isEmpty) {
      throw Exception('No existe una operación activa.');
    }

    final respuesta = await _ejecutar(
      'cancelRequest',

      parametros: {'operationId': id},
    );

    if (respuesta['success'] == true && respuesta['estado'] == 'cancelada') {
      _operacionActualId = null;
    }

    return respuesta;
  }

  // ====================================================
  // SINCRONIZAR OPERACIONES PENDIENTES
  // ====================================================

  Future<Map<String, dynamic>> sincronizarOperaciones() async {
    return await _ejecutar('syncOperations');
  }

  // ====================================================
  // RECUPERAR OPERACION ACTIVA DEL USUARIO
  // ====================================================

  Future<Map<String, dynamic>?> recuperarOperacionActiva() async {
    final cliente = SupabaseService.client;

    final usuario = cliente.auth.currentUser;

    if (usuario == null) {
      return null;
    }

    final datos = await cliente
        .from('operaciones')
        .select()
        .eq('usuario_id', usuario.id)
        .inFilter('estado', [
          'pendiente',
          'esperando_validacion',
          'autorizada',
          'en_proceso',
          'requiere_revision',
        ])
        .order('fecha_creacion', ascending: false)
        .limit(1)
        .maybeSingle();

    if (datos == null) {
      _operacionActualId = null;

      return null;
    }

    _operacionActualId = datos['id'].toString();

    return Map<String, dynamic>.from(datos);
  }

  // ====================================================
  // RECUPERAR VINCULACION ACTIVA
  // ====================================================

  Future<Map<String, dynamic>?> recuperarVinculacionActiva() async {
    final cliente = SupabaseService.client;

    final usuario = cliente.auth.currentUser;

    if (usuario == null) {
      return null;
    }

    final datos = await cliente
        .from('vinculaciones_rfid')
        .select()
        .eq('usuario_id', usuario.id)
        .eq('estado', 'pendiente')
        .gt('fecha_expiracion', DateTime.now().toUtc().toIso8601String())
        .order('fecha_creacion', ascending: false)
        .limit(1)
        .maybeSingle();

    if (datos == null) {
      _vinculacionActualId = null;

      return null;
    }

    _vinculacionActualId = datos['id'].toString();

    return Map<String, dynamic>.from(datos);
  }
}
