import 'package:flutter/material.dart';

import '../services/supabase_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nombre = TextEditingController();
  final _apellidos = TextEditingController();
  final _matricula = TextEditingController();
  final _carrera = TextEditingController();
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  final _confirmar = TextEditingController();

  bool _cargando = false;
  bool _ocultar = true;

  Future<void> _registrar() async {
    if (_cargando) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _cargando = true;
    });

    try {
      final respuesta = await SupabaseService.registrar(
        nombre: _nombre.text,
        apellidos: _apellidos.text,
        matricula: _matricula.text,
        carrera: _carrera.text,
        correo: _correo.text,
        contrasena: _contrasena.text,
      );

      if (!mounted) return;

      final requiereConfirmacion = respuesta.session == null;

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Registro realizado'),
          content: Text(
            requiereConfirmacion
                ? 'Revisa tu correo electrónico para '
                      'confirmar tu cuenta antes de iniciar sesión.'
                : 'Tu cuenta fue creada correctamente.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
              },
              child: const Text('Aceptar'),
            ),
          ],
        ),
      );

      if (!mounted) return;

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo registrar: $e'),
          backgroundColor: Colors.red.shade800,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
        });
      }
    }
  }

  Widget _campo({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboard,
    bool password = false,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboard,
        obscureText: password && _ocultar,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          filled: true,
          fillColor: const Color(0xFF1E293B),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          suffixIcon: password
              ? IconButton(
                  onPressed: () {
                    setState(() {
                      _ocultar = !_ocultar;
                    });
                  },
                  icon: Icon(
                    _ocultar ? Icons.visibility_off : Icons.visibility,
                  ),
                )
              : null,
        ),
        validator:
            validator ??
            (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Completa este campo';
              }

              return null;
            },
      ),
    );
  }

  @override
  void dispose() {
    _nombre.dispose();
    _apellidos.dispose();
    _matricula.dispose();
    _carrera.dispose();
    _correo.dispose();
    _contrasena.dispose();
    _confirmar.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crear cuenta'),
        backgroundColor: const Color(0xFF1E293B),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    const Icon(
                      Icons.person_add_alt_1,
                      size: 65,
                      color: Color(0xFF818CF8),
                    ),

                    const SizedBox(height: 16),

                    const Text(
                      'Únete a Smart Library',
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'Completa tus datos para crear '
                      'una cuenta personal.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54),
                    ),

                    const SizedBox(height: 28),

                    _campo(
                      controller: _nombre,
                      label: 'Nombre',
                      icon: Icons.person,
                    ),

                    _campo(
                      controller: _apellidos,
                      label: 'Apellidos',
                      icon: Icons.person_outline,
                    ),

                    _campo(
                      controller: _matricula,
                      label: 'Matrícula',
                      icon: Icons.badge,
                    ),

                    _campo(
                      controller: _carrera,
                      label: 'Carrera',
                      icon: Icons.school,
                    ),

                    _campo(
                      controller: _correo,
                      label: 'Correo electrónico',
                      icon: Icons.email,
                      keyboard: TextInputType.emailAddress,
                      validator: (value) {
                        if (value == null || !value.contains('@')) {
                          return 'Correo inválido';
                        }

                        return null;
                      },
                    ),

                    _campo(
                      controller: _contrasena,
                      label: 'Contraseña',
                      icon: Icons.lock,
                      password: true,
                      validator: (value) {
                        if (value == null || value.length < 8) {
                          return 'Mínimo 8 caracteres';
                        }

                        return null;
                      },
                    ),

                    _campo(
                      controller: _confirmar,
                      label: 'Confirmar contraseña',
                      icon: Icons.lock_outline,
                      password: true,
                      validator: (value) {
                        if (value != _contrasena.text) {
                          return 'Las contraseñas no coinciden';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 10),

                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _cargando ? null : _registrar,
                        child: _cargando
                            ? const SizedBox(
                                width: 23,
                                height: 23,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Crear cuenta',
                                style: TextStyle(fontSize: 16),
                              ),
                      ),
                    ),

                    const SizedBox(height: 15),

                    TextButton(
                      onPressed: _cargando
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Ya tengo una cuenta'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
