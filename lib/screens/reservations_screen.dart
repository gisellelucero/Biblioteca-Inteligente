import 'package:flutter/material.dart';

import '../services/biblioteca_service.dart';

class ReservationsScreen extends StatefulWidget {
  const ReservationsScreen({super.key});
  @override
  State<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends State<ReservationsScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _future = BibliotecaService.consultarReservaciones();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final next = BibliotecaService.consultarReservaciones();
    setState(() => _future = next);
    try {
      await next;
    } catch (_) {
      /* FutureBuilder displays the error. */
    }
  }

  Future<void> _cancel(String id) async {
    if (_busy) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar reservación'),
        content: const Text('Perderás tu lugar en la lista de espera.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Conservar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancelar reservación'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await BibliotecaService.cancelarReservacion(id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Reservación cancelada')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  String _fecha(dynamic v) {
    final d = DateTime.tryParse(v?.toString() ?? '')?.toLocal();
    if (d == null) return '—';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _estado(String s) {
    switch (s) {
      case 'pendiente':
        return 'En lista de espera';
      case 'disponible':
        return 'Disponible para recoger';
      case 'completada':
        return 'Completada';
      case 'cancelada':
        return 'Cancelada';
      case 'expirada':
        return 'Expirada';
      default:
        return s;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mis reservaciones'),
      actions: [
        IconButton(
          onPressed: _busy ? null : _refresh,
          icon: const Icon(Icons.refresh),
          tooltip: 'Actualizar',
        ),
      ],
    ),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(snapshot.error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _refresh,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          );
        }
        final rows = snapshot.data ?? [];
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 80),
                  child: Center(
                    child: Text('Todavía no tienes reservaciones.'),
                  ),
                ),
              for (final r in rows) _card(r),
            ],
          ),
        );
      },
    ),
  );
  Widget _card(Map<String, dynamic> r) {
    final b = r['libros'] is Map
        ? Map<String, dynamic>.from(r['libros'] as Map)
        : <String, dynamic>{};
    final estado = r['estado']?.toString() ?? '';
    final url = b['imagen_url']?.toString() ?? '';
    final activa = estado == 'pendiente' || estado == 'disponible';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  height: 88,
                  child: url.startsWith('https://')
                      ? Image.network(
                          url,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.menu_book, size: 40),
                        )
                      : const Icon(Icons.menu_book, size: 40),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b['titulo']?.toString() ?? 'Libro ${r['libro_id']}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(b['autor']?.toString() ?? ''),
                      const SizedBox(height: 8),
                      Chip(label: Text(_estado(estado))),
                      Text('Registrada: ${_fecha(r['fecha_reservacion'])}'),
                      if (estado == 'disponible')
                        Text(
                          'Recoger antes de: ${_fecha(r['fecha_expiracion'])}',
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (activa)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : () => _cancel(r['id'].toString()),
                  child: const Text('Cancelar'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
