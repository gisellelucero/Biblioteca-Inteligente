import 'package:flutter/material.dart';

import '../services/biblioteca_service.dart';
import 'book_detail_screen.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  List<Map<String, dynamic>> libros = [];
  bool cargando = true;
  String? error;
  String busqueda = '';
  String categoria = 'Todas';
  bool soloDisponibles = false;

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
      final datos = await BibliotecaService.consultarCatalogo();

      if (!mounted) return;

      setState(() {
        libros = datos;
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

  List<String> get categorias {
    final valores =
        libros
            .map((l) => l['categoria']?.toString() ?? '')
            .where((c) => c.isNotEmpty && c != 'Todas')
            .toSet()
            .toList()
          ..sort();

    return ['Todas', ...valores];
  }

  List<Map<String, dynamic>> get filtrados {
    return libros.where((libro) {
      final texto = [
        libro['titulo'],
        libro['autor'],
        libro['categoria'],
      ].join(' ').toLowerCase();

      return texto.contains(busqueda.toLowerCase()) &&
          (categoria == 'Todas' || libro['categoria'] == categoria) &&
          (!soloDisponibles ||
              (libro['disponible'] == true && libro['reservado'] != true));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error!, textAlign: TextAlign.center),
            FilledButton(onPressed: cargar, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    final resultados = filtrados;

    return RefreshIndicator(
      onRefresh: cargar,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Encuentra tu próxima lectura',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    onChanged: (value) {
                      setState(() => busqueda = value);
                    },
                    decoration: const InputDecoration(
                      hintText: 'Buscar libro o autor...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: categorias.contains(categoria)
                        ? categoria
                        : 'Todas',
                    decoration: const InputDecoration(
                      labelText: 'Categoría',
                      border: OutlineInputBorder(),
                    ),
                    items: categorias.map((c) {
                      return DropdownMenuItem(value: c, child: Text(c));
                    }).toList(),
                    onChanged: (value) {
                      setState(() => categoria = value ?? 'Todas');
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Solo disponibles'),
                    value: soloDisponibles,
                    onChanged: (value) {
                      setState(() => soloDisponibles = value);
                    },
                  ),
                  Text('${resultados.length} libros encontrados'),
                ],
              ),
            ),
          ),
          if (resultados.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('No se encontraron libros')),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.all(12),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 230,
                mainAxisExtent: 325,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => tarjeta(resultados[index]),
                childCount: resultados.length,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget tarjeta(Map<String, dynamic> libro) {
    final disponible = libro['disponible'] == true;
    final reservado = libro['reservado'] == true;
    final mio = libro['reservado_por_mi'] == true;

    String estado;

    if (!disponible) {
      estado = 'Prestado';
    } else if (reservado) {
      estado = mio ? 'Tienes reservación' : 'Reservado';
    } else {
      estado = 'Disponible';
    }

    final color = disponible && !reservado
        ? Colors.greenAccent
        : Colors.orangeAccent;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => BookDetailScreen(libro: libro)),
          );

          if (mounted) await cargar();
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: PortadaLibro(url: libro['imagen_url']?.toString()),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                libro['titulo']?.toString() ?? 'Sin título',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              Text(
                libro['autor']?.toString() ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 8),
              Text(estado, style: TextStyle(color: color, fontSize: 12)),
              const SizedBox(height: 4),
              Text(
                'Estante ${libro['estante']}',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('Ver detalles'),
                  Icon(Icons.chevron_right, size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
