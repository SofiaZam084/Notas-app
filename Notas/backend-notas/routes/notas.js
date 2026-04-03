// routes/notas.js
// CRUD completo de notas — todas las rutas requieren token JWT

const express = require('express');
const router = express.Router();
const db = require('../config/db');
const authMiddleware = require('../middleware/auth');

// Todas las rutas de notas requieren autenticación
router.use(authMiddleware);

// ─────────────────────────────────────────────
// GET /api/notas
// Obtiene todas las notas del usuario autenticado
// ─────────────────────────────────────────────
router.get('/', async (req, res) => {
  try {
    const [notas] = await db.query(
      'SELECT id, titulo, contenido, fecha_creacion, usuario_id FROM notas WHERE usuario_id = ? ORDER BY fecha_creacion DESC',
      [req.usuario.id]
    );
    return res.status(200).json(notas);
  } catch (err) {
    console.error('Error en GET /notas:', err.message);
    return res.status(500).json({ msg: 'Error al obtener las notas.' });
  }
});

// ─────────────────────────────────────────────
// POST /api/notas
// Crea una nueva nota
// ─────────────────────────────────────────────
router.post('/', async (req, res) => {
  const { titulo, contenido } = req.body;

  if (!titulo) {
    return res.status(400).json({ msg: 'El título es obligatorio.' });
  }

  try {
    const [result] = await db.query(
      'INSERT INTO notas (titulo, contenido, usuario_id) VALUES (?, ?, ?)',
      [titulo, contenido || '', req.usuario.id]
    );

    const [nuevaNota] = await db.query(
      'SELECT id, titulo, contenido, fecha_creacion, usuario_id FROM notas WHERE id = ?',
      [result.insertId]
    );

    return res.status(201).json(nuevaNota[0]);
  } catch (err) {
    console.error('Error en POST /notas:', err.message);
    return res.status(500).json({ msg: 'Error al crear la nota.' });
  }
});

// ─────────────────────────────────────────────
// PUT /api/notas/:id
// Actualiza una nota existente
// ─────────────────────────────────────────────
router.put('/:id', async (req, res) => {
  const { id } = req.params;
  const { titulo, contenido } = req.body;

  if (!titulo) {
    return res.status(400).json({ msg: 'El título es obligatorio.' });
  }

  try {
    // Verificar que la nota pertenece al usuario
    const [rows] = await db.query(
      'SELECT id FROM notas WHERE id = ? AND usuario_id = ?',
      [id, req.usuario.id]
    );

    if (rows.length === 0) {
      return res.status(404).json({ msg: 'Nota no encontrada.' });
    }

    await db.query(
      'UPDATE notas SET titulo = ?, contenido = ? WHERE id = ? AND usuario_id = ?',
      [titulo, contenido || '', id, req.usuario.id]
    );

    const [actualizada] = await db.query(
      'SELECT id, titulo, contenido, fecha_creacion, usuario_id FROM notas WHERE id = ?',
      [id]
    );

    return res.status(200).json(actualizada[0]);
  } catch (err) {
    console.error('Error en PUT /notas/:id:', err.message);
    return res.status(500).json({ msg: 'Error al actualizar la nota.' });
  }
});

// ─────────────────────────────────────────────
// DELETE /api/notas/:id
// Elimina una nota
// ─────────────────────────────────────────────
router.delete('/:id', async (req, res) => {
  const { id } = req.params;

  try {
    // Verificar que la nota pertenece al usuario
    const [rows] = await db.query(
      'SELECT id FROM notas WHERE id = ? AND usuario_id = ?',
      [id, req.usuario.id]
    );

    if (rows.length === 0) {
      return res.status(404).json({ msg: 'Nota no encontrada.' });
    }

    await db.query('DELETE FROM notas WHERE id = ? AND usuario_id = ?', [id, req.usuario.id]);

    return res.status(200).json({ msg: 'Nota eliminada correctamente.' });
  } catch (err) {
    console.error('Error en DELETE /notas/:id:', err.message);
    return res.status(500).json({ msg: 'Error al eliminar la nota.' });
  }
});

module.exports = router;
