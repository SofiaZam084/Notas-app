import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/database_helper.dart';
import 'login_page.dart';

String get _apiBaseUrl {
  if (!kIsWeb) return 'http://10.0.2.2:4000';
  final base = Uri.base;
  final host = base.host.isNotEmpty ? base.host : 'localhost';
  return Uri(scheme: 'http', host: host, port: 4000).toString();
}

// Modelo de datos que representa una nota
class Nota {
  final String id;
  final String titulo;
  final String contenido;
  final int usuarioId;

  Nota({required this.id, required this.titulo, required this.contenido, this.usuarioId = 0});

  // Convierte un JSON recibido desde la API en un objeto Nota
  factory Nota.fromJson(Map<String, dynamic> json) {
    return Nota(
      id: json['id'].toString(),
      titulo: json['titulo'] ?? '',
      contenido: json['contenido'] ?? '',
      usuarioId: json['usuario_id'] is int ? json['usuario_id'] : int.tryParse(json['usuario_id']?.toString() ?? '0') ?? 0,
    );
  }

  // Convierte un registro de la BD local (Map) en un objeto Nota
  factory Nota.fromMap(Map<String, dynamic> map) {
    return Nota(
      id: map['id'].toString(),
      titulo: map['titulo'] ?? '',
      contenido: map['contenido'] ?? '',
      usuarioId: map['usuario_id'] is int
          ? map['usuario_id']
          : int.tryParse(map['usuario_id']?.toString() ?? '0') ?? 0,
    );
  }

  // Convierte un objeto Nota a un Map para poder guardarlo en la BD local
  Map<String, dynamic> toDbMap() {
    return {
      'id': int.tryParse(id) ?? 0,
      'titulo': titulo,
      'contenido': contenido,
      'usuario_id': usuarioId,
    };
  }
}

// Pantalla principal donde se muestran, crean, editan y eliminan las notas
class NotasPage extends StatefulWidget {
  final String token; // Token de autenticación JWT recibido al iniciar sesión

  const NotasPage({super.key, required this.token});

  @override
  State<NotasPage> createState() => _NotasPageState();
}

class _NotasPageState extends State<NotasPage> {
  late DatabaseHelper dbHelper; // Controlador de la BD local SQLite
  late Future<void> _notasFuture; // Futuro usado para cargar las notas
  List<Nota> _notas = []; // Lista de notas que se mostrarán en pantalla
  bool _hayConexion = true; // Indica si hay conexión a internet o no

  @override
  void initState() {
    super.initState();
    dbHelper = DatabaseHelper.instance; // Inicializa la BD local
    _notasFuture = _inicializarYcargarNotas(); // Carga inicial de notas
  }

  // Inicializa la carga de notas: primero revisa conexión
  Future<void> _inicializarYcargarNotas() async {
    await _cargarNotasLocales();
    final conectado = await _cargarNotasAPI();
    if (mounted) {
      setState(() {
        _hayConexion = conectado;
      });
    } else {
      _hayConexion = conectado;
    }
  }

  // Carga las notas almacenadas en la base de datos local
  Future<void> _cargarNotasLocales() async {
    try {
      final locales =
          (await dbHelper.getNotas()).map((m) => Nota.fromMap(m)).toList();
      if (mounted) {
        setState(() {
          _notas = locales;
        });
      }
    } catch (e) {
      debugPrint('Error cargando notas locales: $e');
      rethrow;
    }
  }

  // Carga las notas desde la API y actualiza también la BD local
  Future<bool> _cargarNotasAPI() async {
    final authToken = await _getEffectiveToken();
    if (authToken == null) {
      debugPrint('No hay token válido para cargar la API. Mantengo notas locales.');
      await _cargarNotasLocales();
      return false;
    }

    final hadSynced = await _loadHasSynced();

    try {
      final response = await http
          .get(
            Uri.parse('$_apiBaseUrl/api/notas'),
            headers: {'Authorization': 'Bearer $authToken'},
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        debugPrint('API devolvió status ${response.statusCode}');
        return false;
      }

      final data = json.decode(response.body) as List;
      final notasCargadas = data.map((item) => Nota.fromJson(item)).toList();

      final localRows = await dbHelper.getNotas();
      final localNotas = localRows.map((m) => Nota.fromMap(m)).toList();

      await _syncLocalChangesToServer(notasCargadas, localNotas, hadSynced, authToken);

      // Relee el estado final desde el servidor para mantener la base local consistente.
      final refreshedNotas = await _fetchRemoteNotas(authToken);
      final notasParaDb = refreshedNotas.map((n) => n.toDbMap()).toList();
      try {
        await dbHelper.replaceNotas(notasParaDb);
      } catch (e) {
        debugPrint('Error reemplazando notas en BD local: $e');
      }

      if (mounted) {
        setState(() {
          _notas = refreshedNotas;
        });
      }

      await _saveHasSynced(true);
      return true;
    } catch (e) {
      debugPrint('Error petición API: $e');
      return false;
    }
  }

  Future<List<Nota>> _fetchRemoteNotas(String authToken) async {
    final response = await http
        .get(
          Uri.parse('$_apiBaseUrl/api/notas'),
          headers: {'Authorization': 'Bearer $authToken'},
        )
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      throw Exception('Error al obtener notas remotas: ${response.statusCode}');
    }

    final data = json.decode(response.body) as List;
    return data.map((item) => Nota.fromJson(item)).toList();
  }

  Future<void> _syncLocalChangesToServer(List<Nota> remoteNotas, List<Nota> localNotas, bool hadSynced, String authToken) async {
    final remoteIds = remoteNotas.map((nota) => nota.id).toSet();

    // Crea en el servidor las notas locales que aún no existen en remoto.
    for (final nota in localNotas.where((nota) => !remoteIds.contains(nota.id))) {
      try {
        final response = await http.post(
          Uri.parse('$_apiBaseUrl/api/notas'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $authToken',
          },
          body: json.encode({'titulo': nota.titulo, 'contenido': nota.contenido}),
        );

        if (response.statusCode == 201) {
          final created = Nota.fromJson(json.decode(response.body) as Map<String, dynamic>);
          await dbHelper.eliminarNota(int.tryParse(nota.id) ?? 0);
          await dbHelper.insertarNota(created.toDbMap());
        }
      } catch (e) {
        debugPrint('Error sincronizando nota local al servidor: $e');
      }
    }

    // Refresca la lista local después de crear las notas nuevas en el servidor.
    final updatedLocalRows = await dbHelper.getNotas();
    final updatedLocalNotas = updatedLocalRows.map((m) => Nota.fromMap(m)).toList();
    final updatedLocalIds = updatedLocalNotas.map((nota) => nota.id).toSet();

    // Actualiza en el servidor las notas que existen de forma remota y pueden haber cambiado localmente.
    for (final nota in updatedLocalNotas.where((nota) => remoteIds.contains(nota.id))) {
      try {
        await http.put(
          Uri.parse('$_apiBaseUrl/api/notas/${nota.id}'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $authToken',
          },
          body: json.encode({'titulo': nota.titulo, 'contenido': nota.contenido}),
        );
      } catch (e) {
        debugPrint('Error actualizando nota en servidor: $e');
      }
    }

    if (hadSynced) {
      // Elimina en el servidor las notas que ya no existen localmente.
      for (final remoteId in remoteIds.where((id) => !updatedLocalIds.contains(id))) {
        try {
          await http.delete(
            Uri.parse('$_apiBaseUrl/api/notas/$remoteId'),
            headers: {'Authorization': 'Bearer $authToken'},
          );
        } catch (e) {
          debugPrint('Error eliminando nota remota sincronizada: $e');
        }
      }
    }
  }

  Future<bool> _loadHasSynced() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('notas_has_synced') ?? false;
  }

  Future<void> _saveHasSynced(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notas_has_synced', value);
  }

  Future<String?> _getEffectiveToken() async {
    if (widget.token != 'offline-token') {
      return widget.token;
    }
    final prefs = await SharedPreferences.getInstance();
    final lastEmail = prefs.getString('last_user_email');
    if (lastEmail == null || lastEmail.isEmpty) {
      return null;
    }
    return prefs.getString('auth_token_$lastEmail');
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
      ),
    );
  }

  // Crea una nueva nota en el servidor (no funciona en modo offline)
  Future<void> _crearNota(String titulo, String contenido) async {
    final notaLocal = Nota(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      titulo: titulo,
      contenido: contenido,
    );

    if (!_hayConexion) {
      await dbHelper.insertarNota(notaLocal.toDbMap());
      await _cargarNotasLocales();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nota creada localmente.')),
      );
      return;
    }

    final authToken = await _getEffectiveToken();
    if (authToken == null) {
      await dbHelper.insertarNota(notaLocal.toDbMap());
      await _cargarNotasLocales();
      if (!mounted) return;
      _showError('No hay token válido. Nota guardada localmente.');
      return;
    }

    try {
      final response = await http.post(
        Uri.parse('$_apiBaseUrl/api/notas'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $authToken',
        },
        body: json.encode({'titulo': titulo, 'contenido': contenido}),
      );

      if (response.statusCode == 201) {
        final created = Nota.fromJson(json.decode(response.body) as Map<String, dynamic>);
        await dbHelper.insertarNota(created.toDbMap());
        if (mounted) {
          setState(() {
            _notas.insert(0, created);
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Nota guardada en servidor y en local.')),
          );
        }
        // Aseguramos la consistencia con servidor.
        await _cargarNotasAPI();
      } else {
        await dbHelper.insertarNota(notaLocal.toDbMap());
        await _cargarNotasLocales();
        if (!mounted) return;
        _showError('No se pudo guardar la nota en el servidor. Guardada localmente.');
      }
    } catch (e) {
      await dbHelper.insertarNota(notaLocal.toDbMap());
      await _cargarNotasLocales();
      if (!mounted) return;
      _showError('Error de conexión. Nota guardada localmente.');
    }
  }

  // Actualiza una nota existente en el servidor (no funciona offline)
  Future<void> _actualizarNota(
      Nota nota, String nuevoTitulo, String nuevoContenido) async {
    final notaLocal = Nota(
        id: nota.id, titulo: nuevoTitulo, contenido: nuevoContenido);
    if (!_hayConexion) {
      await dbHelper.actualizarNota(
          int.tryParse(nota.id) ?? 0, notaLocal.toDbMap());
      await _cargarNotasLocales();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nota actualizada localmente.')),
      );
      return;
    }

    final authToken = await _getEffectiveToken();
    if (authToken == null) {
      await dbHelper.actualizarNota(
          int.tryParse(nota.id) ?? 0, notaLocal.toDbMap());
      await _cargarNotasLocales();
      if (!mounted) return;
      _showError('No hay token válido. Nota actualizada localmente.');
      return;
    }

    try {
      final response = await http.put(
        Uri.parse('$_apiBaseUrl/api/notas/${nota.id}'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $authToken',
        },
        body: json.encode({'titulo': nuevoTitulo, 'contenido': nuevoContenido}),
      );

      if (response.statusCode == 200) {
        final updated = Nota.fromJson(json.decode(response.body) as Map<String, dynamic>);
        await dbHelper.actualizarNota(int.tryParse(updated.id) ?? 0, updated.toDbMap());
        if (mounted) {
          setState(() {
            final index = _notas.indexWhere((n) => n.id == updated.id);
            if (index >= 0) {
              _notas[index] = updated;
            }
          });
        }
        await _cargarNotasAPI(); // Recarga después de actualizar para sincronizar
      } else {
        await dbHelper.actualizarNota(
            int.tryParse(nota.id) ?? 0, notaLocal.toDbMap());
        await _cargarNotasLocales();
        if (!mounted) return;
        _showError('No se pudo actualizar la nota en el servidor. Actualizada localmente.');
      }
    } catch (e) {
      await dbHelper.actualizarNota(
          int.tryParse(nota.id) ?? 0, notaLocal.toDbMap());
      await _cargarNotasLocales();
      if (!mounted) return;
      _showError('Error de conexión. Nota actualizada localmente.');
    }
  }

  // Elimina una nota en el servidor (no funciona offline)
  Future<void> _eliminarNota(String id) async {
    final noteId = int.tryParse(id) ?? 0;
    if (noteId == 0) {
      if (!mounted) return;
      _showError('ID de nota inválido. No se puede eliminar.');
      return;
    }

    final isLocalOnly = id.length > 10;

    // Eliminar de la lista local de inmediato para que la UI responda rápido.
    if (mounted) {
      setState(() {
        _notas.removeWhere((nota) => nota.id == id);
      });
    }

    await dbHelper.eliminarNota(noteId);

    if (!_hayConexion || isLocalOnly) {
      await _cargarNotasLocales();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nota eliminada localmente.')),
      );
      return;
    }

    final authToken = await _getEffectiveToken();
    if (authToken == null) {
      await _cargarNotasLocales();
      if (!mounted) return;
      _showError('No hay token válido. Nota eliminada localmente.');
      return;
    }

    try {
      final response = await http.delete(
        Uri.parse('$_apiBaseUrl/api/notas/$id'),
        headers: {'Authorization': 'Bearer $authToken'},
      );

      if (response.statusCode == 200 || response.statusCode == 204) {
        await _cargarNotasAPI(); // Recarga después de eliminar
      } else {
        await _cargarNotasLocales();
        if (!mounted) return;
        _showError('No se pudo eliminar la nota en el servidor. Se eliminó localmente.');
      }
    } catch (e) {
      await _cargarNotasLocales();
      if (!mounted) return;
      _showError('Error de conexión. Nota eliminada localmente.');
    }
  }

  // Muestra un diálogo para crear o editar una nota
  void _mostrarDialogoNota({Nota? nota}) {
    final tituloController = TextEditingController(text: nota?.titulo ?? '');
    final contenidoController =
        TextEditingController(text: nota?.contenido ?? '');
    final esNuevo = nota == null;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(esNuevo ? 'Nueva Nota' : 'Editar Nota'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: tituloController,
                    decoration: const InputDecoration(labelText: 'Título')),
                const SizedBox(height: 12),
                TextField(
                  controller: contenidoController,
                  keyboardType: TextInputType.multiline,
                  minLines: 5,
                  maxLines: 12,
                  decoration: const InputDecoration(
                    labelText: 'Contenido',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                final titulo = tituloController.text;
                final contenido = contenidoController.text;
                if (esNuevo) {
                  _crearNota(titulo, contenido);
                } else {
                  _actualizarNota(nota, titulo, contenido);
                }
                Navigator.of(context).pop();
              },
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );
  }

  // Construye la lista de notas en la UI
  Widget _buildListaNotas() {
    return ListView.builder(
      itemCount: _notas.length,
      itemBuilder: (context, index) {
        final nota = _notas[index];
        return Dismissible(
          key: Key(nota.id),
          direction: DismissDirection.endToStart,
          onDismissed: (direction) => _eliminarNota(nota.id),
          background: Container(
            color: Colors.red,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          child: Card(
            color: const Color(0xFFF7EDF9), // Fondo lila claro
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ListTile(
              title: Text(
                nota.titulo,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Colors.black87,
                  letterSpacing: 0.2,
                ),
              ),
              subtitle: Text(
                nota.contenido,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF6B6B6B),
                  fontSize: 14,
                ),
              ),
              onTap: () => _mostrarDialogoNota(nota: nota), // Editar nota
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                tooltip: 'Eliminar nota',
                onPressed: () => _eliminarNota(nota.id),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Estructura principal de la pantalla
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8FC), // Fondo general gris muy claro
      appBar: AppBar(
        backgroundColor: const Color(0xFF7C4DFF), // Morado
        elevation: 0,
        title: const Text(
          'Mis Notas',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w400,
            fontSize: 22,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          tooltip: 'Volver al inicio',
          onPressed: () {
            showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text("Volver al inicio"),
                content: const Text("¿Deseas regresar a la pantalla de inicio?"),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text("Cancelar"),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const LoginPage()),
                        (route) => false,
                      );
                    },
                    child: const Text("Si, volver"),
                  ),
                ],
              ),
            );
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync, color: Colors.white),
            tooltip: 'Sincronizar',
            onPressed: () {
              setState(() {
                _notasFuture = _inicializarYcargarNotas(); // Recarga notas
              });
            },
          ),
        ],
        // Aviso visual cuando se está en modo offline
        bottom: !_hayConexion
            ? PreferredSize(
                preferredSize: const Size.fromHeight(30.0),
                child: Container(
                  color: Colors.blue.shade700,
                  width: double.infinity,
                  padding: const EdgeInsets.all(4),
                  child: const Text('Modo Offline',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white)),
                ),
              )
            : null,
      ),
      body: FutureBuilder<void>(
        future: _notasFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator()); // Cargando
          } else if (snapshot.hasError) {
            return Center(
                child: Text('Error al cargar notas: ${snapshot.error}'));
          } else if (_notas.isEmpty) {
            return const Center(child: Text('No tienes notas todavía.'));
          } else {
            return _buildListaNotas(); // Muestra lista de notas
          }
        },
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 12, right: 4),
        child: FloatingActionButton(
          backgroundColor: const Color(0xFF7C4DFF),
          onPressed: () => _mostrarDialogoNota(), // Crear nueva nota
          tooltip: 'Crear Nota',
          elevation: 4,
          child: const Icon(Icons.add, color: Colors.white),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }
}
