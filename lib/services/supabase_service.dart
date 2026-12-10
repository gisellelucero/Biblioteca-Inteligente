import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseService {
  // ====================================================
  // CONFIGURACION
  // ====================================================

  static const String url = 'https://gxazyvctjlfmfgxhesvf.supabase.co';

  static const String publishableKey =
      'sb_publishable_3yAhkJicP-WWAVXQsOSBiA_k47LrelN';

  static SupabaseClient get client => Supabase.instance.client;

  static User? get usuarioActual => client.auth.currentUser;

  static Session? get sesionActual => client.auth.currentSession;

  static bool get sesionIniciada => sesionActual != null;

  // ====================================================
  // INICIALIZAR SUPABASE
  // ====================================================

  static Future<void> inicializar() async {
    await Supabase.initialize(url: url, publishableKey: publishableKey);
  }

  // ====================================================
  // REGISTRO DE USUARIO
  // ====================================================

  static Future<AuthResponse> registrar({
    required String correo,
    required String contrasena,
    required String nombre,
    required String apellidos,
    required String matricula,
    String carrera = '',
    String telefono = '',
  }) async {
    correo = correo.trim().toLowerCase();
    nombre = nombre.trim();
    apellidos = apellidos.trim();
    matricula = matricula.trim();

    if (nombre.isEmpty || apellidos.isEmpty || matricula.isEmpty) {
      throw Exception('Completa todos los campos obligatorios.');
    }

    if (contrasena.length < 6) {
      throw Exception('La contraseña debe tener al menos 6 caracteres.');
    }

    return await client.auth.signUp(
      email: correo,
      password: contrasena,

      data: {
        'nombre': nombre,
        'apellidos': apellidos,
        'matricula': matricula,
        'carrera': carrera.trim(),
        'telefono': telefono.trim(),
      },
    );
  }

  // ====================================================
  // INICIAR SESION
  // ====================================================

  static Future<AuthResponse> iniciarSesion({
    required String correo,
    required String contrasena,
  }) async {
    final respuesta = await client.auth.signInWithPassword(
      email: correo.trim().toLowerCase(),
      password: contrasena,
    );

    try {
      final perfil = await consultarPerfil();

      if (perfil['activo'] != true) {
        throw Exception('Tu cuenta no está activa.');
      }
    } catch (_) {
      await client.auth.signOut();
      rethrow;
    }

    return respuesta;
  }

  // ====================================================
  // CERRAR SESION
  // ====================================================

  static Future<void> cerrarSesion() async {
    await client.auth.signOut();
  }

  // ====================================================
  // RECUPERAR CONTRASENA
  // ====================================================

  static Future<void> recuperarContrasena(String correo) async {
    await client.auth.resetPasswordForEmail(correo.trim().toLowerCase());
  }

  // ====================================================
  // CAMBIAR CONTRASENA
  // ====================================================

  static Future<void> cambiarContrasena(String nuevaContrasena) async {
    if (nuevaContrasena.length < 6) {
      throw Exception('La contraseña debe tener al menos 6 caracteres.');
    }

    await client.auth.updateUser(UserAttributes(password: nuevaContrasena));
  }

  // ====================================================
  // VERIFICAR USUARIO ACTUAL
  // ====================================================

  static String _obtenerUsuarioId() {
    final usuario = usuarioActual;

    if (usuario == null) {
      throw Exception('Debes iniciar sesión.');
    }

    return usuario.id;
  }

  // ====================================================
  // CONSULTAR PERFIL
  // ====================================================

  static Future<Map<String, dynamic>> consultarPerfil() async {
    final usuario = usuarioActual;

    if (usuario == null) {
      throw Exception('Debes iniciar sesión.');
    }

    final datos = await client
        .from('perfiles')
        .select()
        .eq('id', usuario.id)
        .maybeSingle();

    if (datos == null) {
      throw Exception('No se encontró el perfil.');
    }

    return Map<String, dynamic>.from(datos);
  }

  // ====================================================
  // ACTUALIZAR PERFIL
  // ====================================================

  static Future<void> actualizarPerfil({
    required String nombre,
    required String apellidos,
    required String carrera,
    required String telefono,
  }) async {
    final usuarioId = _obtenerUsuarioId();

    if (nombre.trim().isEmpty || apellidos.trim().isEmpty) {
      throw Exception('El nombre y los apellidos son obligatorios.');
    }

    await client
        .from('perfiles')
        .update({
          'nombre': nombre.trim(),
          'apellidos': apellidos.trim(),
          'carrera': carrera.trim(),
          'telefono': telefono.trim(),
        })
        .eq('id', usuarioId);
  }

  // ====================================================
  // METODO DE IDENTIFICACION PREFERIDO
  // ====================================================

  static Future<void> actualizarMetodoPreferido(String metodo) async {
    final usuarioId = _obtenerUsuarioId();

    metodo = metodo.trim().toLowerCase();

    if (metodo != 'rfid' && metodo != 'nfc') {
      throw Exception('Método de identificación no válido.');
    }

    await client
        .from('perfiles')
        .update({'metodo_preferido': metodo})
        .eq('id', usuarioId);
  }

  static Future<String> consultarMetodoPreferido() async {
    final perfil = await consultarPerfil();

    final metodo = perfil['metodo_preferido']?.toString();

    return metodo == 'nfc' ? 'nfc' : 'rfid';
  }

  // ====================================================
  // CONSULTAR CREDENCIALES PERSONALES
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarCredenciales() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('credenciales')
        .select()
        .eq('usuario_id', usuarioId)
        .order('fecha_registro', ascending: false);

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR CREDENCIALES ACTIVAS Y VERIFICADAS
  // ====================================================

  static Future<List<Map<String, dynamic>>>
  consultarCredencialesActivas() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('credenciales')
        .select()
        .eq('usuario_id', usuarioId)
        .eq('activa', true)
        .eq('verificada', true)
        .order('fecha_registro', ascending: false);

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // COMPROBAR SI TIENE TARJETA RFID
  // ====================================================

  static Future<bool> tieneCredencialRFID() async {
    final credenciales = await consultarCredencialesActivas();

    return credenciales.isNotEmpty;
  }

  // ====================================================
  // CONSULTAR VINCULACIONES RFID
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarVinculaciones() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('vinculaciones_rfid')
        .select()
        .eq('usuario_id', usuarioId)
        .order('fecha_creacion', ascending: false);

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR BIBLIOTECAS
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarBibliotecas() async {
    final datos = await client
        .from('bibliotecas')
        .select()
        .eq('activa', true)
        .order('id');

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR CATALOGO DE LIBROS
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarLibros() async {
    final datos = await client
        .from('libros')
        .select()
        .eq('activo', true)
        .order('posicion');

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR LIBROS DISPONIBLES
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarLibrosDisponibles() async {
    final datos = await client
        .from('libros')
        .select()
        .eq('activo', true)
        .eq('disponible', true)
        .order('posicion');

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR LIBRO INDIVIDUAL
  // ====================================================

  static Future<Map<String, dynamic>?> consultarLibro(int libroId) async {
    final datos = await client
        .from('libros')
        .select()
        .eq('id', libroId)
        .eq('activo', true)
        .maybeSingle();

    if (datos == null) return null;

    return Map<String, dynamic>.from(datos);
  }

  // ====================================================
  // CONSULTAR TODOS MIS PRESTAMOS
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarPrestamos() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('prestamos')
        .select('*, libros(*)')
        .eq('usuario_id', usuarioId)
        .order('fecha_prestamo', ascending: false);

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR MIS PRESTAMOS ACTIVOS
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarPrestamosActivos() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('prestamos')
        .select('*, libros(*)')
        .eq('usuario_id', usuarioId)
        .inFilter('estado', ['activo', 'vencido'])
        .order('fecha_prestamo', ascending: false);

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR LIBROS DEVUELTOS
  // ====================================================

  static Future<List<Map<String, dynamic>>>
  consultarPrestamosDevueltos() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('prestamos')
        .select('*, libros(*)')
        .eq('usuario_id', usuarioId)
        .eq('estado', 'devuelto')
        .order('fecha_devolucion', ascending: false);

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // COMPROBAR SI UN LIBRO ME PERTENECE
  // COMO PRESTAMO ACTIVO
  // ====================================================

  static Future<bool> tieneLibroPrestado(int libroId) async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('prestamos')
        .select('id')
        .eq('usuario_id', usuarioId)
        .eq('libro_id', libroId)
        .inFilter('estado', ['activo', 'vencido'])
        .limit(1)
        .maybeSingle();

    return datos != null;
  }

  // ====================================================
  // CONSULTAR IDS DE MIS LIBROS PRESTADOS
  // ====================================================

  static Future<Set<int>> consultarIdsLibrosPrestados() async {
    final prestamos = await consultarPrestamosActivos();

    final resultado = <int>{};

    for (final prestamo in prestamos) {
      final id = prestamo['libro_id'];

      if (id is num) {
        resultado.add(id.toInt());
      } else {
        final convertido = int.tryParse(id.toString());

        if (convertido != null) {
          resultado.add(convertido);
        }
      }
    }

    return resultado;
  }

  // ====================================================
  // CONSULTAR HISTORIAL PERSONAL
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarHistorial() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('operaciones')
        .select('*, libros(*)')
        .eq('usuario_id', usuarioId)
        .order('fecha_creacion', ascending: false);

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR OPERACION ACTIVA
  // ====================================================

  static Future<Map<String, dynamic>?> consultarOperacionActiva() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('operaciones')
        .select('*, libros(*)')
        .eq('usuario_id', usuarioId)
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

    if (datos == null) return null;

    return Map<String, dynamic>.from(datos);
  }

  // ====================================================
  // CONSULTAR OPERACION INDIVIDUAL
  // ====================================================

  static Future<Map<String, dynamic>?> consultarOperacion(
    String operacionId,
  ) async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('operaciones')
        .select('*, libros(*)')
        .eq('usuario_id', usuarioId)
        .eq('id', operacionId)
        .maybeSingle();

    if (datos == null) return null;

    return Map<String, dynamic>.from(datos);
  }

  // ====================================================
  // CONSULTAR NOTIFICACIONES
  // ====================================================

  static Future<List<Map<String, dynamic>>> consultarNotificaciones() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('notificaciones')
        .select()
        .eq('usuario_id', usuarioId)
        .order('fecha', ascending: false);

    return List<Map<String, dynamic>>.from(datos);
  }

  // ====================================================
  // CONSULTAR NOTIFICACIONES NO LEIDAS
  // ====================================================

  static Future<int> contarNotificacionesNoLeidas() async {
    final usuarioId = _obtenerUsuarioId();

    final datos = await client
        .from('notificaciones')
        .select('id')
        .eq('usuario_id', usuarioId)
        .eq('leida', false);

    return datos.length;
  }

  // ====================================================
  // MARCAR NOTIFICACION COMO LEIDA
  // ====================================================

  static Future<void> marcarNotificacionLeida(String notificacionId) async {
    final usuarioId = _obtenerUsuarioId();

    await client
        .from('notificaciones')
        .update({'leida': true})
        .eq('id', notificacionId)
        .eq('usuario_id', usuarioId);
  }

  // ====================================================
  // MARCAR TODAS COMO LEIDAS
  // ====================================================

  static Future<void> marcarTodasNotificacionesLeidas() async {
    final usuarioId = _obtenerUsuarioId();

    await client
        .from('notificaciones')
        .update({'leida': true})
        .eq('usuario_id', usuarioId)
        .eq('leida', false);
  }

  // ====================================================
  // ESTADISTICAS PERSONALES
  // ====================================================

  static Future<Map<String, int>> consultarEstadisticas() async {
    final prestamos = await consultarPrestamos();

    final credenciales = await consultarCredencialesActivas();

    int activos = 0;
    int devueltos = 0;
    int vencidos = 0;

    final ahora = DateTime.now().toUtc();

    for (final prestamo in prestamos) {
      final estado = prestamo['estado']?.toString();

      final fechaLimite = DateTime.tryParse(
        prestamo['fecha_limite']?.toString() ?? '',
      );

      if (estado == 'devuelto') {
        devueltos++;
      } else if (estado == 'activo' || estado == 'vencido') {
        activos++;

        if (estado == 'vencido' ||
            (fechaLimite != null && fechaLimite.isBefore(ahora))) {
          vencidos++;
        }
      }
    }

    return {
      'total': prestamos.length,
      'activos': activos,
      'devueltos': devueltos,
      'vencidos': vencidos,
      'credenciales': credenciales.length,
    };
  }

  // ====================================================
  // FORMATEAR FECHAS
  // ====================================================

  static String formatearFecha(dynamic valor) {
    if (valor == null) return 'Sin fecha';

    final fecha = DateTime.tryParse(valor.toString());

    if (fecha == null) return 'Sin fecha';

    final local = fecha.toLocal();

    final dia = local.day.toString().padLeft(2, '0');

    final mes = local.month.toString().padLeft(2, '0');

    final hora = local.hour.toString().padLeft(2, '0');

    final minuto = local.minute.toString().padLeft(2, '0');

    return '$dia/$mes/${local.year} $hora:$minuto';
  }

  // ====================================================
  // CALCULAR DIAS RESTANTES DE UN PRESTAMO
  // ====================================================

  static int? diasRestantes(dynamic valor) {
    if (valor == null) return null;

    final fecha = DateTime.tryParse(valor.toString());

    if (fecha == null) return null;

    final diferencia = fecha.difference(DateTime.now());

    return (diferencia.inSeconds / 86400).ceil();
  }
}
