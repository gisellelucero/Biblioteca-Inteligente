import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'services/supabase_service.dart';

import 'screens/login_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/catalog_screen.dart';
import 'screens/loans_screen.dart';
import 'screens/reservations_screen.dart';
import 'screens/iot_screen.dart';
import 'screens/admin_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SupabaseService.inicializar();

  runApp(const LibraryIoTApp());
}

class LibraryIoTApp extends StatelessWidget {
  const LibraryIoTApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Library IoT',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF818CF8),
          secondary: Color(0xFF10B981),
          surface: Color(0xFF1E293B),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0F172A),
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1E293B),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Color(0xFF1E293B),
          indicatorColor: Color(0xFF4338CA),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF6366F1),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

// ========================================================
// AUTENTICACION
// ========================================================

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  Session? sesion;

  late StreamSubscription<AuthState> suscripcion;

  @override
  void initState() {
    super.initState();

    sesion = SupabaseService.sesionActual;

    suscripcion = SupabaseService.client.auth.onAuthStateChange.listen(
      (evento) {
        if (!mounted) return;

        final cambioUsuario = sesion?.user.id != evento.session?.user.id;

        setState(() {
          sesion = evento.session;
        });

        if (cambioUsuario && evento.session == null) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      },
      onError: (Object error) {
        debugPrint('Error de sesión: $error');
      },
    );
  }

  @override
  void dispose() {
    suscripcion.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (sesion == null) {
      return const LoginScreen();
    }

    return MainHomeScreen(key: ValueKey(sesion!.user.id));
  }
}

// ========================================================
// PANTALLA PRINCIPAL
// ========================================================

class MainHomeScreen extends StatefulWidget {
  const MainHomeScreen({super.key});

  @override
  State<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends State<MainHomeScreen> {
  int indice = 0;
  bool cargando = true;

  String? error;

  Map<String, dynamic> perfil = {};

  bool get administrador =>
      perfil['rol'] == 'administrador' && perfil['activo'] == true;

  @override
  void initState() {
    super.initState();
    cargarPerfil();
  }

  Future<void> cargarPerfil() async {
    if (!mounted) return;

    setState(() {
      cargando = true;
      error = null;
    });

    try {
      final datos = await SupabaseService.consultarPerfil();

      if (!mounted) return;

      setState(() {
        perfil = datos;
        cargando = false;

        if (!administrador && indice > 2) {
          indice = 0;
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString();
        cargando = false;
      });
    }
  }

  Future<void> abrirPerfil() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );

    if (mounted && SupabaseService.sesionActual != null) {
      await cargarPerfil();
    }
  }

  Future<void> abrirReservaciones() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ReservationsScreen()),
    );

    if (mounted) {
      setState(() {
        indice = 0;
      });
      await cargarPerfil();
    }
  }

  Future<void> cerrarSesion() async {
    try {
      await SupabaseService.cerrarSesion();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (error != null || perfil['activo'] != true) {
      return Scaffold(
        appBar: AppBar(title: const Text('Smart Library IoT')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 64),
                const SizedBox(height: 16),
                Text(
                  error ??
                      'Tu cuenta está desactivada. '
                          'Contacta al administrador.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: cargarPerfil,
                  child: const Text('Reintentar'),
                ),
                TextButton(
                  onPressed: cerrarSesion,
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final pantallas = <Widget>[
      const CatalogScreen(),
      const LoansScreen(),
      const IoTScreen(),
      if (administrador) const AdminScreen(),
    ];

    final titulos = [
      'Smart Library IoT',
      'Mis préstamos',
      'Monitoreo IoT',
      if (administrador) 'Administración',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.auto_stories, color: Color(0xFF818CF8)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(titulos[indice], overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: abrirReservaciones,
            icon: const Icon(Icons.bookmarks_outlined),
            tooltip: 'Mis reservaciones',
          ),
          IconButton(
            onPressed: abrirPerfil,
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Mi perfil',
          ),
        ],
      ),
      body: Column(
        children: [
          if (indice == 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text('Hola, ${perfil['nombre'] ?? ''}'),
                  subtitle: Text(
                    administrador
                        ? 'Cuenta de administrador'
                        : 'Biblioteca inteligente',
                  ),
                ),
              ),
            ),
          Expanded(child: pantallas[indice]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: indice,
        onDestinationSelected: (valor) {
          setState(() => indice = valor);
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Catálogo',
          ),
          const NavigationDestination(
            icon: Icon(Icons.library_books_outlined),
            selectedIcon: Icon(Icons.library_books),
            label: 'Préstamos',
          ),
          const NavigationDestination(
            icon: Icon(Icons.sensors_outlined),
            selectedIcon: Icon(Icons.sensors),
            label: 'IoT',
          ),
          if (administrador)
            const NavigationDestination(
              icon: Icon(Icons.admin_panel_settings_outlined),
              selectedIcon: Icon(Icons.admin_panel_settings),
              label: 'Admin',
            ),
        ],
      ),
    );
  }
}
