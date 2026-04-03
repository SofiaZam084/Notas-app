import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('notas.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(path,
        version: 2, onCreate: _createDB, onUpgrade: _upgradeDB);
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE usuarios (
          id INTEGER PRIMARY KEY,
          nombre TEXT NOT NULL,
          email TEXT NOT NULL UNIQUE,
          password TEXT NOT NULL,
          fecha_registro TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        )
      ''');
    }
  }

  Future _createDB(Database db, int version) async {
    const textType = 'TEXT NOT NULL';
    const intType = 'INTEGER NOT NULL';
    // Hacemos que el 'id' que viene del servidor sea nuestra clave primaria.
    const idPkType = 'INTEGER PRIMARY KEY';

    await db.execute('''
      CREATE TABLE notas ( 
        id $idPkType, 
        titulo $textType,
        contenido $textType,
        usuario_id $intType
      )
    ''');

    await db.execute('''
      CREATE TABLE usuarios (
        id INTEGER PRIMARY KEY,
        nombre TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        password TEXT NOT NULL,
        fecha_registro TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');
  }

  // --- NUEVAS FUNCIONES PARA EL MODO OFFLINE ---

  /// Inserta una lista de notas. Si una nota con el mismo ID ya existe,
  /// la reemplaza. Esto es perfecto para sincronizar con el servidor.
  Future<void> upsertNotas(List<dynamic> notas) async {
    final db = await instance.database;
    // Usamos un 'batch' para ejecutar múltiples operaciones a la vez. Es más eficiente.
    final batch = db.batch();

    for (var nota in notas) {
      // Preparamos la inserción. ConflictAlgorithm.replace se encarga de la magia.
      batch.insert('notas', nota as Map<String, dynamic>,
          conflictAlgorithm: ConflictAlgorithm.replace);
    }

    // Ejecutamos todas las operaciones pendientes.
    await batch.commit(noResult: true);
  }

  /// Obtiene todas las notas guardadas en la base de datos local.
  Future<List<Map<String, dynamic>>> getNotas() async {
    final db = await instance.database;
    final result = await db.query('notas');
    return result.toList();
  }

  Future<Map<String, dynamic>?> getUsuario(String email) async {
    final db = await instance.database;
    final result = await db.query(
      'usuarios',
      where: 'email = ?',
      whereArgs: [email],
      limit: 1,
    );
    return result.isNotEmpty ? result.first : null;
  }

  Future<int> crearUsuario(
      {required String nombre,
      required String email,
      required String password}) async {
    final db = await instance.database;
    return await db.insert('usuarios', {
      'nombre': nombre,
      'email': email,
      'password': password,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> insertarNota(Map<String, dynamic> nota) async {
    final db = await instance.database;
    return await db.insert('notas', nota,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> actualizarNota(int id, Map<String, dynamic> nota) async {
    final db = await instance.database;
    return await db.update('notas', nota,
        where: 'id = ?', whereArgs: [id], conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> eliminarNota(int id) async {
    final db = await instance.database;
    return await db.delete('notas', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> replaceNotas(List<Map<String, dynamic>> notas) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('notas');
      for (var nota in notas) {
        await txn.insert('notas', nota,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future close() async {
    final db = await instance.database;
    db.close();
  }
}
