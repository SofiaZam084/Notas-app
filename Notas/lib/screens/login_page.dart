import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../services/database_helper.dart';
import 'notas_page.dart'; // Importamos la pantalla de notas para poder navegar a ella

String get _apiBaseUrl {
  if (!kIsWeb) return 'http://10.0.2.2:4000';
  final base = Uri.base;
  final host = base.host.isNotEmpty ? base.host : 'localhost';
  return Uri(scheme: 'http', host: host, port: 4000).toString();
}

// --- Pantalla de Login (Ahora en su propio archivo) ---
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _isRegisterMode = false;

  Future<void> _login() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
    });
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final url = Uri.parse('$_apiBaseUrl/api/auth/login');
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': email,
          'password': password,
        }),
      );
      if (response.statusCode == 200) {
        final token = json.decode(response.body)['token'];
        await _saveUserLocally(email, password);
        await _saveTokenLocally(email, token);
        await _saveLastUserEmail(email);
        if (mounted) {
          Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => NotasPage(token: token),
              ));
        }
      } else {
        final body = json.decode(response.body);
        _showError('Error de login: ${body['msg'] ?? response.statusCode}');
      }
    } catch (e) {
      final offlineToken = await _loginOffline(email, password);
      if (offlineToken != null) {
        await _saveLastUserEmail(email);
        if (mounted) {
          Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => NotasPage(token: offlineToken),
              ));
        }
      } else {
        _showError('Error de conexión: No se pudo conectar al servidor.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _register() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (email.isEmpty || password.isEmpty || confirmPassword.isEmpty) {
      _showError('Por favor completa todos los campos.');
      return;
    }

    if (password != confirmPassword) {
      _showError('Las contraseñas no coinciden.');
      return;
    }

    if (!mounted) return;
    setState(() {
      _isLoading = true;
    });

    final url = Uri.parse('$_apiBaseUrl/api/auth/register');
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': email,
          'password': password,
        }),
      );

      final body = json.decode(response.body);
      if (response.statusCode == 201 || response.statusCode == 200) {
        await _saveUserLocally(email, password);
        await _saveLastUserEmail(email);
        if (body is Map && body['token'] != null) {
          final token = body['token'];
          await _saveTokenLocally(email, token);
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => NotasPage(token: token),
              ),
            );
          }
        } else {
          if (mounted) {
            setState(() {
              _isRegisterMode = false;
            });
          }
          _showSuccess('Registro exitoso. Ingresa con tu cuenta.');
        }
      } else {
        _showError('Error de registro: ${body['msg'] ?? response.statusCode}');
      }
    } catch (e) {
      if (await _registerOffline(email, password)) {
        if (mounted) {
          setState(() {
            _isRegisterMode = false;
          });
        }
        _showSuccess('Registro local exitoso. Ingresa con tu cuenta.');
      } else {
        final existing = await DatabaseHelper.instance.getUsuario(email);
        if (existing != null) {
          _showError('Ese usuario ya existe localmente. Ingresa sin conexión o usa la contraseña registrada.');
        } else {
          _showError('Error de conexión: No se pudo conectar al servidor.');
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<String?> _loginOffline(String email, String password) async {
    final trimmedEmail = email.trim();
    final user = await DatabaseHelper.instance.getUsuario(trimmedEmail);
    if (user != null && user['password'] == password) {
      final storedToken = await _loadTokenLocally(trimmedEmail);
      return storedToken ?? 'offline-token';
    }
    return null;
  }

  Future<void> _saveTokenLocally(String email, String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token_$email', token);
    await _saveLastUserEmail(email);
  }

  Future<String?> _loadTokenLocally(String email) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token_$email');
  }

  Future<void> _saveLastUserEmail(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_user_email', email.trim());
  }

  Future<void> _saveUserLocally(String email, String password) async {
    final trimmedEmail = email.trim();
    await DatabaseHelper.instance.crearUsuario(
      nombre: trimmedEmail.split('@').first,
      email: trimmedEmail,
      password: password,
    );
  }

  Future<bool> _registerOffline(String email, String password) async {
    final trimmedEmail = email.trim();
    final existing = await DatabaseHelper.instance.getUsuario(trimmedEmail);
    if (existing != null) {
      if (existing['password'] == password) {
        return true;
      }
      return false;
    }

    await DatabaseHelper.instance.crearUsuario(
      nombre: trimmedEmail.split('@').first,
      email: trimmedEmail,
      password: password,
    );
    return true;
  }

  void _showSuccess(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: Colors.green,
    ));
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: Colors.redAccent,
    ));
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  '¡Bienvenido!',
                  style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Inicia sesión para continuar',
                  style: TextStyle(fontSize: 16, color: Colors.black54),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 40),
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'Correo Electrónico',
                    prefixIcon: const Icon(Icons.email_outlined),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Contraseña',
                    prefixIcon: const Icon(Icons.lock_outline),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                if (_isRegisterMode) ...[
                  const SizedBox(height: 20),
                  TextField(
                    controller: _confirmPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Confirmar Contraseña',
                      prefixIcon: const Icon(Icons.lock_outline),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
                const SizedBox(height: 30),
                ElevatedButton(
                  onPressed: _isLoading ? null : (_isRegisterMode ? _register : _login),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 5,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 3,
                          ),
                        )
                      : Text(
                          _isRegisterMode ? 'Registrarse' : 'Ingresar',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _isRegisterMode
                          ? '¿Ya tienes cuenta?'
                          : '¿No tienes cuenta?',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () {
                              if (!mounted) return;
                              setState(() {
                                _isRegisterMode = !_isRegisterMode;
                              });
                            },
                      child: Text(
                        _isRegisterMode ? 'Iniciar sesión' : 'Regístrate',
                        style: const TextStyle(
                            color: Colors.deepPurple,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
