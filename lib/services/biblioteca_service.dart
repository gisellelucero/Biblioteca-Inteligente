import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';

/// Complementa los servicios existentes sin modificar RFID, NFC ni sesiones.
class BibliotecaService {
  BibliotecaService._();
  static SupabaseClient get _client => SupabaseService.client;

  static Future<Map<String, dynamic>> ejecutar(
    String accion, [
    Map<String, dynamic> params = const {},
  ]) async {
    final session = _client.auth.currentSession;
    if (session == null) throw StateError('Inicia sesión nuevamente.');
    try {
      final respuesta = await _client.functions
          .invoke(
            'biblioteca-iot',
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
            body: {'accion': accion, 'params': params},
          )
          .timeout(const Duration(seconds: 90));
      final raw = respuesta.data;
      final data = raw is String ? jsonDecode(raw) : raw;
      if (data is! Map) throw StateError('Respuesta inválida del servidor.');
      final resultado = Map<String, dynamic>.from(data);
      if (respuesta.status < 200 ||
          respuesta.status >= 300 ||
          resultado['success'] != true) {
        throw StateError(
          (resultado['message'] ?? 'La operación no se confirmó.').toString(),
        );
      }
      return resultado;
    } on FunctionException catch (e) {
      final detalle = e.details;
      throw StateError(
        detalle is Map
            ? (detalle['message'] ?? 'Error del servidor (${e.status})')
                  .toString()
            : 'Error del servidor (${e.status})',
      );
    } on TimeoutException {
      throw StateError(
        'Sin confirmación del servidor. Consulta el estado antes de repetir la operación.',
      );
    }
  }

  static List<Map<String, dynamic>> filas(dynamic data) {
    if (data is! List) throw StateError('Lista inválida del servidor.');
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<List<Map<String, dynamic>>> consultarCatalogo() async => filas(
    await _client.from('vista_catalogo_usuario').select().order('estante'),
  );

  static Future<bool> esAdministrador() async {
    final perfil = await SupabaseService.consultarPerfil();
    return perfil['rol'] == 'administrador' && perfil['activo'] == true;
  }

  static Future<List<Map<String, dynamic>>> consultarReservaciones() async =>
      filas((await ejecutar('getReservations'))['reservaciones']);
  static Future<Map<String, dynamic>> reservar(int libroId) =>
      ejecutar('createReservation', {'bookId': libroId});
  static Future<Map<String, dynamic>> cancelarReservacion(String id) =>
      ejecutar('cancelReservation', {'reservationId': id});

  static Future<List<Map<String, dynamic>>> catalogoAdmin() async =>
      filas((await ejecutar('getAdminCatalog'))['libros']);
  static Future<Map<String, dynamic>> registrarLibro(
    Map<String, dynamic> datos,
  ) => ejecutar('registerBook', {'datos': datos});
  static Future<Map<String, dynamic>> editarLibro(
    int id,
    Map<String, dynamic> datos,
  ) => ejecutar('editBook', {'bookId': id, 'datos': datos});
  static Future<Map<String, dynamic>> subirPortada(
    int id,
    Uint8List bytes,
    String mime,
  ) {
    if (!['image/jpeg', 'image/png', 'image/webp'].contains(mime) ||
        bytes.isEmpty ||
        bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError('Selecciona JPG, PNG o WEBP de máximo 5 MB.');
    }
    return ejecutar('uploadCover', {
      'bookId': id,
      'mime': mime,
      'base64': base64Encode(bytes),
    });
  }

  static Future<Map<String, dynamic>> iniciarSustitucion(
    int anterior,
    int nuevo,
  ) =>
      ejecutar('startReplacement', {'oldBookId': anterior, 'newBookId': nuevo});
  static Future<Map<String, dynamic>> finalizarSustitucion(
    String id, {
    required bool confirmacionPresencial,
  }) => ejecutar('finishReplacement', {
    'replacementId': id,
    'localConfirmation': confirmacionPresencial,
  });
  static Future<List<Map<String, dynamic>>> consultarSustituciones() async =>
      filas((await ejecutar('getReplacements'))['sustituciones']);
  static Future<Map<String, dynamic>> diagnostico() =>
      ejecutar('getDiagnostics');
  static Future<Map<String, dynamic>> inventarioFisico() =>
      ejecutar('getPhysicalInventory');
  static Future<Map<String, dynamic>> calibracion() =>
      ejecutar('getCalibration');
  static Future<Map<String, dynamic>> contadores() => ejecutar('getCounters');
  static Future<Map<String, dynamic>> alarmasFirmware() =>
      ejecutar('getAlarms');
  static Future<Map<String, dynamic>> escanearInventario() =>
      ejecutar('scanInventory');
  static Future<Map<String, dynamic>> activarMantenimiento() =>
      ejecutar('setMaintenanceMode', {'enabled': true});
  static Future<Map<String, dynamic>> consultarMantenimiento() =>
      ejecutar('getMaintenanceMode');
  static Future<Map<String, dynamic>> configuracion() =>
      ejecutar('getLibraryConfig');
  static Future<Map<String, dynamic>> actualizarConfiguracion(
    Map<String, dynamic> cambios,
  ) => ejecutar('updateLibraryConfig', cambios);
  static Future<Map<String, dynamic>> estadisticas() =>
      ejecutar('getAdminStatistics');
  static Future<List<Map<String, dynamic>>> auditoria() async =>
      filas((await ejecutar('getAudit'))['auditoria']);
  static Future<List<Map<String, dynamic>>> operacionesAdmin() async =>
      filas((await ejecutar('getAdminOperations'))['operaciones']);
  static Future<List<Map<String, dynamic>>> alarmasGuardadas() async =>
      filas((await ejecutar('getStoredAlarms'))['alarmas']);
  static Future<Map<String, dynamic>> reconocerAlarma(String id) =>
      ejecutar('ackAlarm', {'alarmId': id});
  static Future<Map<String, dynamic>> resolverAlarma(String id) =>
      ejecutar('resolveAlarm', {'alarmId': id});
}
