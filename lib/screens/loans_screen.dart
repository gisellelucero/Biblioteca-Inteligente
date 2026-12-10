import 'package:flutter/material.dart';

import '../services/supabase_service.dart';
import 'book_detail_screen.dart';

class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});

  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  List<Map<String, dynamic>> prestamos = [];
  List<Map<String, dynamic>> operaciones = [];

  bool cargando = true;
  String? error;

  @override
  void initState() {
    super.initState();
    cargar();
  }

  Future<void> cargar() async {
    if (!mounted) return;

    setState(() {
      cargando = true;
      error = null;
    });

    try {
      final client = SupabaseService.client;
      final uid = client.auth.currentUser!.id;

      final datosPrestamos = await client
          .from('prestamos')
          .select('*, libros(*)')
          .eq('usuario_id', uid)
          .order('fecha_prestamo', ascending: false);

      final datosOperaciones = await client
          .from('operaciones')
          .select()
          .eq('usuario_id', uid)
          .order('fecha_creacion', ascending: false)
          .limit(100);

      if (!mounted) return;

      setState(() {
        prestamos = List<Map<String, dynamic>>.from(datosPrestamos);

        operaciones = List<Map<String, dynamic>>.from(datosOperaciones);

        cargando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString();
        cargando = false;
      });
    }
  }

  String fecha(dynamic valor) {
    final d = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();

    if (d == null) return '—';

    return '${d.day}/${d.month}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Activos'),
              Tab(text: 'Historial'),
              Tab(text: 'Operaciones'),
            ],
          ),
          Expanded(
            child: cargando
                ? const Center(child: CircularProgressIndicator())
                : error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(error!),
                        FilledButton(
                          onPressed: cargar,
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  )
                : TabBarView(
                    children: [
                      listaPrestamos(
                        prestamos.where((p) {
                          return ['activo', 'vencido'].contains(p['estado']);
                        }).toList(),
                        true,
                      ),
                      listaPrestamos(
                        prestamos.where((p) {
                          return p['estado'] == 'devuelto';
                        }).toList(),
                        false,
                      ),
                      listaOperaciones(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget listaPrestamos(
    List<Map<String, dynamic>> lista,
    bool permitirDevolucion,
  ) {
    return RefreshIndicator(
      onRefresh: cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (lista.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('No hay préstamos registrados'),
              ),
            ),
          for (final prestamo in lista)
            tarjetaPrestamo(prestamo, permitirDevolucion),
        ],
      ),
    );
  }

  Widget tarjetaPrestamo(
    Map<String, dynamic> prestamo,
    bool permitirDevolucion,
  ) {
    final raw = prestamo['libros'];

    final libro = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{'id': prestamo['libro_id']};

    final vencido = prestamo['estado'] == 'vencido';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 75,
                  height: 105,
                  child: PortadaLibro(url: libro['imagen_url']?.toString()),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        libro['titulo']?.toString() ??
                            'Libro ${prestamo['libro_id']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      Text('${libro['autor'] ?? ''}'),
                      const SizedBox(height: 8),
                      Text(
                        vencido
                            ? 'PRÉSTAMO VENCIDO'
                            : '${prestamo['estado']}'.toUpperCase(),
                        style: TextStyle(
                          color: vencido
                              ? Colors.redAccent
                              : Colors.greenAccent,
                        ),
                      ),
                      Text(
                        'Préstamo: '
                        '${fecha(prestamo['fecha_prestamo'])}',
                      ),
                      Text(
                        'Fecha límite: '
                        '${fecha(prestamo['fecha_limite'])}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (permitirDevolucion)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  icon: const Icon(Icons.assignment_return),
                  label: const Text('Devolver'),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            BookDetailScreen(libro: libro, devolucion: true),
                      ),
                    );

                    if (mounted) await cargar();
                  },
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Devuelto: '
                  '${fecha(prestamo['fecha_devolucion'])}',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget listaOperaciones() {
    return RefreshIndicator(
      onRefresh: cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (operaciones.isEmpty)
            const Center(child: Text('No hay operaciones registradas')),
          for (final operacion in operaciones)
            Card(
              child: ListTile(
                leading: const Icon(Icons.sync),
                title: Text(
                  '${operacion['tipo']} — '
                  'Libro ${operacion['libro_id']}',
                ),
                subtitle: Text(
                  '${operacion['estado']}\n'
                  '${operacion['mensaje'] ?? ''}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => OperationScreen(
                        operacionId: operacion['id'].toString(),
                      ),
                    ),
                  );

                  if (mounted) await cargar();
                },
              ),
            ),
        ],
      ),
    );
  }
}
