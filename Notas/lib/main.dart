import 'package:flutter/material.dart';
import 'screens/login_page.dart';

Future<void> main() async {
  // --- LA LÍNEA CLAVE ESTÁ AQUÍ ---
  // Asegura que los plugins se inicialicen antes de que la app corra.
  WidgetsFlutterBinding.ensureInitialized();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'App de Notas',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: LoginPage(),
      debugShowCheckedModeBanner: false,
    );
  }
}
