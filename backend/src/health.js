const pool = require('./db');
const { respuesta } = require('./utils');

async function check() {
  try {
    await pool.query('SELECT 1');
    return respuesta(200, {
      estado: 'ok',
      servicio: 'tese-pickup-backend',
      baseDatos: 'conectada',
    });
  } catch (error) {
    console.error('Health check: PostgreSQL no disponible', error.message);
    return respuesta(503, {
      estado: 'degradado',
      servicio: 'tese-pickup-backend',
      baseDatos: 'no disponible',
    });
  }
}

module.exports = { check };
