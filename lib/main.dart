import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';

// Pantallas del ecosistema
import 'screens/home_screen.dart';
import 'screens/formularios/form.dart';
import 'screens/map_screen.dart';
import 'screens/submenus/dashboard.dart';
import 'screens/listados/list.dart';
import 'screens/mapas/mapa_proys_screen.dart';
import 'screens/mapas/mapa_hitos_screen.dart';
import 'data/api_webservice.dart';


void main() {
  WidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = MyHttpOverrides();
  runApp(const ConstructProApp());
}

class ConstructProApp extends StatelessWidget {
  const ConstructProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GeoProy v1',
      debugShowCheckedModeBanner: false,

      // 1. LOCALIZACIÓN (Español para calendarios)
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es', 'ES')],

      // 2. TEMA VISUAL (Ingeniería Moderna)
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E293B),
          primary: const Color(0xFF1E293B),
          surface: const Color(0xFFF8FAFC),
        ),
        textTheme: GoogleFonts.poppinsTextTheme(Theme.of(context).textTheme),
        appBarTheme: AppBarTheme(
          centerTitle: true,
          backgroundColor: const Color(0xFF1E293B),
          foregroundColor: Colors.white,
          titleTextStyle: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        cardTheme: CardThemeData(
          elevation: 2,
          shadowColor: Colors.black12,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),

      // 3. ENRUTAMIENTO DINÁMICO (Type-Safe)
      initialRoute: '/',
      onGenerateRoute: (settings) {
        final args = settings.arguments;

        switch (settings.name) {
          case '/':
            return MaterialPageRoute(builder: (_) => const HomeScreen());
          case '/listado':
            return MaterialPageRoute(builder: (_) => const ProjectListScreen());
          case '/dashboard':
            return MaterialPageRoute(builder: (_) => const DashboardScreen());
          case '/form_proyecto':
            return MaterialPageRoute(builder: (_) => FormularioObra(arguments: args));
          case '/form_hito':
            return MaterialPageRoute(builder: (_) => FormularioObra(arguments: args));
          case '/mapa':
            return MaterialPageRoute(builder: (_) => MapHitoScreen(hitoId: args is int ? args : 1));
          case '/mapa_global':
            return MaterialPageRoute(builder: (_) => const MapaProyectosScreen());
          case '/mapa_fiscalizacion': return MaterialPageRoute(builder: (_) => const MapaFiscalizacionScreen());
          default:
            return MaterialPageRoute(builder: (_) => const HomeScreen());
        }
      },
    );
  }
}
