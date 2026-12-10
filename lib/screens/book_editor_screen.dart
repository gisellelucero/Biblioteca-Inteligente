import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/biblioteca_service.dart';
import 'book_detail_screen.dart';

class BookEditorScreen extends StatefulWidget {
  final Map<String, dynamic>? libro;

  const BookEditorScreen({super.key, this.libro});

  @override
  State<BookEditorScreen> createState() => _BookEditorScreenState();
}

class _BookEditorScreenState extends State<BookEditorScreen> {
  final formulario = GlobalKey<FormState>();

  final campos = <String, String>{
    'titulo': 'Título',
    'autor': 'Autor',
    'categoria': 'Categoría',
    'descripcion': 'Sinopsis',
    'isbn': 'ISBN',
    'editorial': 'Editorial',
    'anio_publicacion': 'Año de publicación',
    'paginas': 'Número de páginas',
    'idioma': 'Idioma',
    'edicion': 'Edición',
  };

  final controles = <String, TextEditingController>{};

  bool guardando = false;
  bool destacado = false;

  int? libroId;
  String? portada;

  @override
  void initState() {
    super.initState();

    libroId = widget.libro?['id'] as int?;
    portada = widget.libro?['imagen_url']?.toString();
    destacado = widget.libro?['destacado'] == true;

    for (final clave in campos.keys) {
      controles[clave] = TextEditingController(
        text:
            widget.libro?[clave]?.toString() ??
            (clave == 'idioma' ? 'Español' : ''),
      );
    }
  }

  @override
  void dispose() {
    for (final control in controles.values) {
      control.dispose();
    }

    super.dispose();
  }

  void mostrarMensaje(String texto) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> guardar() async {
    if (guardando || !formulario.currentState!.validate()) {
      return;
    }

    setState(() => guardando = true);

    try {
      final datos = <String, dynamic>{};

      for (final clave in campos.keys) {
        final valor = controles[clave]!.text.trim();

        if (['anio_publicacion', 'paginas'].contains(clave)) {
          if (valor.isNotEmpty) {
            datos[clave] = int.parse(valor);
          }
        } else {
          datos[clave] = valor;
        }
      }

      datos['destacado'] = destacado;

      final resultado = libroId == null
          ? await BibliotecaService.registrarLibro(datos)
          : await BibliotecaService.editarLibro(libroId!, datos);

      final nuevo = Map<String, dynamic>.from(resultado['libro'] as Map);

      if (!mounted) return;

      setState(() {
        libroId = nuevo['id'] as int;
        portada = nuevo['imagen_url']?.toString();
      });

      mostrarMensaje('Información guardada correctamente');
    } catch (e) {
      mostrarMensaje(e.toString());
    } finally {
      if (mounted) {
        setState(() => guardando = false);
      }
    }
  }

  Future<void> cambiarPortada() async {
    if (guardando) return;

    if (libroId == null) {
      mostrarMensaje('Primero guarda el libro');
      return;
    }

    setState(() => guardando = true);

    try {
      final archivo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 85,
      );

      if (archivo == null) return;

      final bytes = await archivo.readAsBytes();

      String mime;

      if (bytes.length >= 2 && bytes[0] == 255 && bytes[1] == 216) {
        mime = 'image/jpeg';
      } else if (bytes.length >= 4 &&
          bytes[0] == 137 &&
          bytes[1] == 80 &&
          bytes[2] == 78 &&
          bytes[3] == 71) {
        mime = 'image/png';
      } else if (bytes.length >= 12 &&
          String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
          String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
        mime = 'image/webp';
      } else {
        throw StateError('Selecciona una imagen JPG, PNG o WEBP');
      }

      final resultado = await BibliotecaService.subirPortada(
        libroId!,
        bytes,
        mime,
      );

      final actualizado = Map<String, dynamic>.from(resultado['libro'] as Map);

      if (!mounted) return;

      setState(() {
        portada = actualizado['imagen_url']?.toString();
      });

      mostrarMensaje('Portada actualizada');
    } catch (e) {
      mostrarMensaje(e.toString());
    } finally {
      if (mounted) {
        setState(() => guardando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(libroId == null ? 'Registrar libro' : 'Editar libro'),
      ),
      body: Form(
        key: formulario,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SizedBox(height: 200, child: PortadaLibro(url: portada)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: guardando || libroId == null ? null : cambiarPortada,
              icon: const Icon(Icons.image),
              label: const Text('Cambiar portada'),
            ),
            if (libroId == null)
              const Text(
                'Guarda primero la información del libro '
                'para poder cargar su portada.',
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 20),
            for (final entrada in campos.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextFormField(
                  controller: controles[entrada.key],
                  enabled: !guardando,
                  maxLines: entrada.key == 'descripcion' ? 6 : 1,
                  keyboardType:
                      ['anio_publicacion', 'paginas'].contains(entrada.key)
                      ? TextInputType.number
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: entrada.value,
                    border: const OutlineInputBorder(),
                  ),
                  validator: (valor) {
                    final texto = valor?.trim() ?? '';

                    if (['titulo', 'autor'].contains(entrada.key) &&
                        texto.isEmpty) {
                      return 'Campo obligatorio';
                    }

                    if (['anio_publicacion', 'paginas'].contains(entrada.key) &&
                        texto.isNotEmpty) {
                      final numero = int.tryParse(texto);

                      if (numero == null || numero < 1 || numero > 100000) {
                        return 'Número inválido';
                      }
                    }

                    return null;
                  },
                ),
              ),
            SwitchListTile(
              title: const Text('Libro destacado'),
              value: destacado,
              onChanged: guardando
                  ? null
                  : (v) {
                      setState(() => destacado = v);
                    },
            ),
            FilledButton.icon(
              onPressed: guardando ? null : guardar,
              icon: const Icon(Icons.save),
              label: const Text('Guardar información'),
            ),
            if (guardando)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}
