// routes/auth.js
// Rutas de autenticación: registro e inicio de sesión

const express = require('express');
const router = express.Router();
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const db = require('../config/db');
require('dotenv').config();

// ─────────────────────────────────────────────
// POST /api/auth/register
// Registra un nuevo usuario
// ─────────────────────────────────────────────
router.post('/register', async (req, res) => {
  const { nombre, email, password } = req.body;

  if (!email || !password) {
    return res.status(400).json({ msg: 'Email y contraseña son obligatorios.' });
  }

  try {
    // Verificar si el email ya existe
    const [existing] = await db.query(
      'SELECT id FROM usuarios WHERE email = ?',
      [email.trim()]
    );

    if (existing.length > 0) {
      return res.status(409).json({ msg: 'Ya existe una cuenta con ese correo.' });
    }

    // Encriptar la contraseña
    const hashedPassword = await bcrypt.hash(password, 10);
    const nombreFinal = nombre || email.split('@')[0];

    // Insertar el usuario
    const [result] = await db.query(
      'INSERT INTO usuarios (nombre, email, password) VALUES (?, ?, ?)',
      [nombreFinal, email.trim(), hashedPassword]
    );

    // Generar token JWT
    const token = jwt.sign(
      { id: result.insertId, email: email.trim() },
      process.env.JWT_SECRET,
      { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
    );

    return res.status(201).json({
      msg: 'Usuario registrado exitosamente.',
      token,
      usuario: { id: result.insertId, nombre: nombreFinal, email: email.trim() }
    });
  } catch (err) {
    console.error('Error en /register:', err.message);
    return res.status(500).json({ msg: 'Error interno del servidor.' });
  }
});

// ─────────────────────────────────────────────
// POST /api/auth/login
// Inicia sesión con email y contraseña
// ─────────────────────────────────────────────
router.post('/login', async (req, res) => {
  const { email, password } = req.body;

  if (!email || !password) {
    return res.status(400).json({ msg: 'Email y contraseña son obligatorios.' });
  }

  try {
    // Buscar el usuario por email
    const [rows] = await db.query(
      'SELECT * FROM usuarios WHERE email = ?',
      [email.trim()]
    );

    if (rows.length === 0) {
      return res.status(401).json({ msg: 'Credenciales incorrectas.' });
    }

    const usuario = rows[0];

    // Comparar la contraseña (funciona con bcrypt y con contraseñas en texto plano)
    let passwordValida = false;
    if (usuario.password.startsWith('$2b$') || usuario.password.startsWith('$2a$')) {
      // Contraseña encriptada con bcrypt
      passwordValida = await bcrypt.compare(password, usuario.password);
    } else {
      // Contraseña en texto plano (compatibilidad con datos de prueba)
      passwordValida = (password === usuario.password);
    }

    if (!passwordValida) {
      return res.status(401).json({ msg: 'Credenciales incorrectas.' });
    }

    // Generar token JWT
    const token = jwt.sign(
      { id: usuario.id, email: usuario.email },
      process.env.JWT_SECRET,
      { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
    );

    return res.status(200).json({
      msg: 'Sesión iniciada correctamente.',
      token,
      usuario: { id: usuario.id, nombre: usuario.nombre, email: usuario.email }
    });
  } catch (err) {
    console.error('Error en /login:', err.message);
    return res.status(500).json({ msg: 'Error interno del servidor.' });
  }
});

module.exports = router;
