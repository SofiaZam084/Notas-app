import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  DatabaseHelper._init();

  static const String _usersKey = 'db_users';
  static const String _notesKey = 'db_notas';

  Future<Map<String, dynamic>> _loadUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_usersKey);
    if (raw == null || raw.isEmpty) {
      return {};
    }
    return json.decode(raw) as Map<String, dynamic>;
  }

  Future<void> _saveUsers(Map<String, dynamic> users) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_usersKey, json.encode(users));
  }

  Future<List<Map<String, dynamic>>> _loadNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesKey);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    final data = json.decode(raw) as List<dynamic>;
    return data.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<void> _saveNotes(List<Map<String, dynamic>> notes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_notesKey, json.encode(notes));
  }

  Future<void> upsertNotas(List<dynamic> notas) async {
    final existing = await _loadNotes();
    final merged = <String, Map<String, dynamic>>{};
    for (final nota in existing) {
      merged[nota['id'].toString()] = nota;
    }
    for (final nota in notas) {
      final current = Map<String, dynamic>.from(nota as Map<String, dynamic>);
      merged[current['id'].toString()] = current;
    }
    await _saveNotes(merged.values.toList());
  }

  Future<List<Map<String, dynamic>>> getNotas() async {
    return await _loadNotes();
  }

  Future<Map<String, dynamic>?> getUsuario(String email) async {
    final users = await _loadUsers();
    if (!users.containsKey(email)) return null;
    return Map<String, dynamic>.from(users[email] as Map<String, dynamic>);
  }

  Future<int> crearUsuario(
      {required String nombre,
      required String email,
      required String password}) async {
    final users = await _loadUsers();
    final trimmedEmail = email.trim();
    final userId = users.containsKey(trimmedEmail)
        ? (users[trimmedEmail]['id'] as int)
        : users.length + 1;
    users[trimmedEmail] = {
      'id': userId,
      'nombre': nombre,
      'email': trimmedEmail,
      'password': password,
    };
    await _saveUsers(users);
    return userId;
  }

  Future<int> insertarNota(Map<String, dynamic> nota) async {
    final notes = await _loadNotes();
    final note = Map<String, dynamic>.from(nota);
    notes.removeWhere((item) => item['id'].toString() == note['id'].toString());
    notes.add(note);
    await _saveNotes(notes);
    return 1;
  }

  Future<int> actualizarNota(int id, Map<String, dynamic> nota) async {
    final notes = await _loadNotes();
    final note = Map<String, dynamic>.from(nota);
    final index = notes.indexWhere((item) => item['id'].toString() == id.toString());
    if (index >= 0) {
      notes[index] = note;
      await _saveNotes(notes);
      return 1;
    }
    return 0;
  }

  Future<int> eliminarNota(int id) async {
    final notes = await _loadNotes();
    final originalLength = notes.length;
    notes.removeWhere((item) => item['id'].toString() == id.toString());
    await _saveNotes(notes);
    return originalLength - notes.length;
  }

  Future<void> replaceNotas(List<Map<String, dynamic>> notas) async {
    await _saveNotes(notas);
  }

  Future close() async {
    return;
  }
}
