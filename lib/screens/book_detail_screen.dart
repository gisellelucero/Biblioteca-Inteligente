import 'dart:async';

import 'package:flutter/material.dart';

import '../services/biblioteca_service.dart';
import '../services/supabase_service.dart';
import '../services/thingsboard_service.dart';

class PortadaLibro extends StatelessWidget {
  final String? url;

  const PortadaLibro({super.key, this.url});

  @override
  Widget build(BuildContext context) {
    final imagen = Uri.tryParse(url ?? '');

    if (imagen == null || imagen.scheme != 'https') {
      return const Icon(Icons.menu_book, size: 80, color: Colors.white38);
    }

    return Image.network(
      imagen.toString(),
      fit: BoxFit.contain,
      errorBuilder: (_, error, stackTrace) {
        return const Icon(Icons.menu_book, size: 80);
      },
    );
  }
}

class BookDetailScreen extends StatefulWidget {
  final Map<String, dynamic> libro;
  final bool devolucion;

  const BookDetailScreen({
    super.key,
    required this.libro,
    this.devolucion = false,
  });

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  final ThingsBoardService tb = ThingsBoardService();

  bool ocupado = false;

  int get libroId => widget.libro['id'] as int;

  void mensaje(String texto) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> reservar() async {
    if (ocupado) return;

    setState(() => ocupado = true);

    try {
      await BibliotecaService.reservar(libroId);
      mensaje('Reservación registrada correctamente');

      if (mounted) Navigator.pop(context);
    } catch (e) {
      mensaje(e.toString());
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  Future<void> operar() async {
    if (ocupado) return;

    setState(() => ocupado = true);

    bool solicitudEnviada = false;

    try {
      final metodo = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Método de autenticación'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'rfid'),
              child: const ListTile(
                leading: Icon(Icons.credit_card),
                title: Text('Tarjeta RFID'),
                subtitle: Text('Utilizar una credencial vinculada'),
              ),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'nfc'),
              child: const ListTile(
                leading: Icon(Icons.nfc),
                title: Text('NFC'),
                subtitle: Text('Escanear etiqueta de la biblioteca'),
              ),
            ),
          ],
        ),
      );

      if (metodo == null || !mounted) return;

      final params = <String, dynamic>{'bookId': libroId, 'authMethod': metodo};

      if (metodo == 'rfid') {
        final credenciales =
            await SupabaseService.consultarCredencialesActivas();

        final validas = credenciales.where((c) {
          return c['activa'] == true && c['verificada'] == true;
        }).toList();

        if (validas.isEmpty) {
          throw StateError('Primero vincula una tarjeta RFID desde tu perfil.');
        }

        if (!mounted) return;

        final seleccion = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Selecciona tu credencial'),
            children: [
              for (final credencial in validas)
                SimpleDialogOption(
                  onPressed: () =>
                      Navigator.pop(ctx, credencial['id'].toString()),
                  child: ListTile(
                    leading: const Icon(Icons.credit_card),
                    title: Text(
                      credencial['nombre']?.toString() ?? 'Mi credencial',
                    ),
                  ),
                ),
            ],
          ),
        );

        if (seleccion == null) return;

        params['credentialId'] = seleccion;
      } else {
        if (!await tb.nfcDisponible()) {
          throw StateError('NFC no disponible en este teléfono');
        }

        mensaje('Acerca el teléfono a la etiqueta NFC');

        final uid = await tb.escanearEtiquetaNFC();

        if (uid.toString().isEmpty) {
          throw StateError('No se leyó ninguna etiqueta NFC');
        }

        params['tagUid'] = uid;
      }

      if (!mounted) return;

      solicitudEnviada = true;

      final resultado = await BibliotecaService.ejecutar(
        widget.devolucion ? 'returnBook' : 'requestBook',
        params,
      );

      final operacionId = resultado['operationId']?.toString() ?? '';

      if (operacionId.isEmpty) {
        throw StateError('No se recibió el ID de operación');
      }

      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OperationScreen(operacionId: operacionId),
        ),
      );

      if (mounted) Navigator.pop(context);
    } catch (e) {
      mensaje(
        solicitudEnviada
            ? '$e. Revisa Mis préstamos y Operaciones antes de repetir.'
            : e.toString(),
      );
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final libro = widget.libro;
    final disponible = libro['disponible'] == true;
    final reservado = libro['reservado'] == true;
    final mio = libro['reservado_por_mi'] == true;

    final puedeSolicitar = disponible && (!reservado || mio);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.devolucion ? 'Devolver libro' : 'Detalles del libro',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SizedBox(
            height: 240,
            child: PortadaLibro(url: libro['imagen_url']?.toString()),
          ),
          const SizedBox(height: 20),
          Text(
            libro['titulo']?.toString() ?? '',
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          Text(
            libro['autor']?.toString() ?? '',
            style: const TextStyle(fontSize: 17, color: Colors.white60),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              Chip(label: Text('${libro['categoria'] ?? 'Libro'}')),
              Chip(label: Text('${libro['estante'] ?? '-'} · Estante')),
              if (libro['anio_publicacion'] != null)
                Chip(label: Text('${libro['anio_publicacion']}')),
            ],
          ),
          const Divider(),
          const Text(
            'Sinopsis',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Text(
            libro['descripcion']?.toString() ??
                'Sinopsis pendiente de registrar.',
          ),
          const Divider(),
          detalle('ISBN', libro['isbn']),
          detalle('Editorial', libro['editorial']),
          detalle('Páginas', libro['paginas']),
          detalle('Idioma', libro['idioma']),
          detalle('Edición', libro['edicion']),
          const SizedBox(height: 24),
          if (widget.devolucion)
            FilledButton.icon(
              onPressed: ocupado ? null : operar,
              icon: const Icon(Icons.assignment_return),
              label: const Text('Devolver libro'),
            )
          else ...[
            if (puedeSolicitar)
              FilledButton.icon(
                onPressed: ocupado ? null : operar,
                icon: const Icon(Icons.menu_book),
                label: const Text('Solicitar libro'),
              ),
            if (!mio && (!disponible || reservado))
              OutlinedButton.icon(
                onPressed: ocupado ? null : reservar,
                icon: const Icon(Icons.bookmark_add),
                label: const Text('Reservar libro'),
              ),
            if (mio)
              const Text(
                'Tienes una reservación. '
                'El servidor comprobará tu turno.',
              ),
          ],
          if (ocupado)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget detalle(String nombre, dynamic valor) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(nombre),
      trailing: FlexibleText(valor?.toString() ?? 'Sin información'),
    );
  }
}

class FlexibleText extends StatelessWidget {
  final String texto;

  const FlexibleText(this.texto, {super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      child: Text(
        texto,
        textAlign: TextAlign.end,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class OperationScreen extends StatefulWidget {
  final String operacionId;

  const OperationScreen({super.key, required this.operacionId});

  @override
  State<OperationScreen> createState() => _OperationScreenState();
}

class _OperationScreenState extends State<OperationScreen> {
  Timer? timer;

  bool consultando = false;
  bool cancelando = false;
  bool sincronizada = false;

  String estado = 'pendiente';
  String mensaje = 'Consultando operación...';

  @override
  void initState() {
    super.initState();
    consultar();

    timer = Timer.periodic(const Duration(seconds: 4), (_) => consultar());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  bool get terminal => ['completada', 'cancelada', 'error'].contains(estado);

  Future<void> consultar() async {
    if (!mounted || consultando || cancelando) return;

    consultando = true;

    try {
      final datos = await BibliotecaService.ejecutar('getOperationResult', {
        'operationId': widget.operacionId,
      });

      if (!mounted) return;

      setState(() {
        estado = datos['estado']?.toString() ?? estado;
        mensaje = datos['message']?.toString() ?? estado;
        sincronizada = datos['sincronizada'] == true;
      });

      if (terminal && sincronizada) timer?.cancel();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        mensaje = 'Sin confirmación. No repitas la solicitud. $e';
      });
    } finally {
      consultando = false;
    }
  }

  Future<void> cancelar() async {
    if (cancelando || consultando) return;

    setState(() => cancelando = true);

    try {
      await BibliotecaService.ejecutar('cancelRequest', {
        'operationId': widget.operacionId,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) {
        setState(() => cancelando = false);
        await consultar();
      }
    }
  }

  String get instrucciones {
    switch (estado) {
      case 'esperando_validacion':
        return 'Acerca tu tarjeta RFID al lector.';
      case 'autorizada':
      case 'en_proceso':
        return 'Sigue las instrucciones de la biblioteca. '
            'No fuerces el carrusel ni la puerta.';
      case 'completada':
        return 'El préstamo o devolución quedó registrado.';
      case 'requiere_revision':
        return 'Contacta al administrador.';
      case 'cancelada':
        return 'La solicitud fue cancelada.';
      default:
        return 'Consulta el estado antes de iniciar otra solicitud.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Estado de operación')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!terminal && estado != 'requiere_revision')
              const CircularProgressIndicator()
            else
              Icon(
                estado == 'completada'
                    ? Icons.check_circle
                    : Icons.info_outline,
                size: 80,
                color: estado == 'completada'
                    ? Colors.greenAccent
                    : Colors.orangeAccent,
              ),
            const SizedBox(height: 24),
            Text(
              estado.replaceAll('_', ' ').toUpperCase(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(mensaje, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(instrucciones, textAlign: TextAlign.center),
            if (terminal && !sincronizada)
              const Text('Confirmación del dispositivo pendiente'),
            const SizedBox(height: 24),
            if (estado == 'esperando_validacion')
              OutlinedButton(
                onPressed: cancelando ? null : cancelar,
                child: const Text('Cancelar solicitud'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Volver'),
            ),
          ],
        ),
      ),
    );
  }
}
