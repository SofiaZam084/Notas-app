// middleware/auth.js
// Verifica que el token JWT sea válido antes de acceder a rutas protegidas

const jwt = require('jsonwebtoken');
require('dotenv').config();

module.exports = (req, res, next) => {
  const authHeader = req.headers['authorization'];

  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ msg: 'No autorizado. Token no proporcionado.' });
  }

  const token = authHeader.split(' ')[1];

  try {
    const decoded = jwt.verify(token, process.env.JWT_SECRET);
    req.usuario = decoded; // { id, email }
    next();
  } catch (err) {
    return res.status(401).json({ msg: 'Token inválido o expirado.' });
  }
};
