// server.js
// Servidor principal — punto de entrada de la API

require('dotenv').config();
const express = require('express');
const cors = require('cors');

const app = express();
const PORT = process.env.PORT || 4000;

// ─────────────────────────────────────────────
// MIDDLEWARES
// ─────────────────────────────────────────────

// Permitir peticiones desde Flutter (web en localhost y Android en 10.0.2.2)
app.use(cors({
  origin: '*', // En producción, cambia esto a tu dominio específico
  methods: ['GET', 'POST', 'PUT', 'DELETE'],
  allowedHeaders: ['Content-Type', 'Authorization'],
}));

// Parsear JSON en el body de las peticiones
app.use(express.json());

// ─────────────────────────────────────────────
// RUTAS
// ─────────────────────────────────────────────

app.use('/api/auth', require('./routes/auth'));
app.use('/api/notas', require('./routes/notas'));

// Ruta raíz para verificar que el servidor está corriendo
app.get('/', (req, res) => {
  res.json({
    msg: '✅ Backend de Notas funcionando correctamente.',
    endpoints: {
      auth: {
        register: 'POST /api/auth/register',
        login:    'POST /api/auth/login',
      },
      notas: {
        listar:    'GET    /api/notas',
        crear:     'POST   /api/notas',
        actualizar:'PUT    /api/notas/:id',
        eliminar:  'DELETE /api/notas/:id',
      }
    }
  });
});

// Manejo de rutas no encontradas
app.use((req, res) => {
  res.status(404).json({ msg: 'Ruta no encontrada.' });
});

// ─────────────────────────────────────────────
// INICIAR SERVIDOR
// ─────────────────────────────────────────────
app.listen(PORT, () => {
  console.log(`🚀 Servidor corriendo en http://localhost:${PORT}`);
  console.log(`   → Presiona Ctrl+C para detener`);
});
