const pool = require('./db');
const { respuesta, leerUsuario, esPersonalDe } = require('./utils');

const ESTADOS = ['PENDIENTE', 'EN_PREPARACION', 'LISTO', 'ENTREGADO'];
const SUCURSALES = {
  CAF_GRANDE: 'Cafetería Grande (Principal)',
  CAF_CHICA_1: 'Cafetería Chica 1',
  CAF_CHICA_2: 'Cafetería Chica 2',
};

async function resolverIdUsuario(usuario) {
  let idUsuario = usuario.id_usuario || usuario.id || usuario.idUsuario || usuario.sub;
  if (!idUsuario && usuario.correo) {
    const u = await pool.query(
      'SELECT id_usuario FROM usuarios WHERE correo_institucional = $1',
      [usuario.correo]
    );
    idUsuario = u.rows[0]?.id_usuario;
  }
  return idUsuario;
}

async function verPedidos(event) {
  const idCafeteria = event.pathParameters.id;
  const usuario = leerUsuario(event);

  if (!esPersonalDe(usuario, idCafeteria)) {
    return respuesta(403, { error: 'Solo el personal de esta cafetería puede ver los pedidos' });
  }

  const resultado = await pool.query(
    `SELECT pe.id_pedido::text AS id,
            u.nombre_completo AS "alumnoNombre",
            COALESCE(u.matricula, '') AS matricula,
            pe.total::float AS total,
            pe.fecha_pedido AT TIME ZONE 'UTC' AS "horaPedido",
            pe.estado,
            COALESCE(array_agg(d.cantidad || 'x ' || pr.nombre) FILTER (WHERE d.id_detalle IS NOT NULL), '{}') AS items
     FROM pedidos pe
     JOIN usuarios u ON u.id_usuario = pe.id_usuario
     LEFT JOIN detalle_pedidos d ON d.id_pedido = pe.id_pedido
     LEFT JOIN productos pr ON pr.id_producto = d.id_producto
     WHERE pe.id_cafeteria = $1
     GROUP BY pe.id_pedido, u.nombre_completo, u.matricula
     ORDER BY pe.fecha_pedido`,
    [idCafeteria]
  );

  return respuesta(200, resultado.rows);
}

async function cambiarEstado(event) {
  const idCafeteria = event.pathParameters.id;
  const idPedido = event.pathParameters.pid;
  const usuario = leerUsuario(event);

  if (!esPersonalDe(usuario, idCafeteria)) {
    return respuesta(403, { error: 'Solo el personal de esta cafetería puede cambiar pedidos' });
  }

  const { estado } = JSON.parse(event.body || '{}');
  if (!ESTADOS.includes(estado)) {
    return respuesta(400, { error: 'Estado no válido' });
  }

  const resultado = await pool.query(
    'UPDATE pedidos SET estado = $1 WHERE id_pedido::text = $2 AND id_cafeteria = $3',
    [estado, idPedido, idCafeteria]
  );

  if (resultado.rowCount === 0) {
    return respuesta(404, { error: 'Pedido no encontrado' });
  }

  return respuesta(200, { mensaje: 'Estado actualizado' });
}

async function crearPedido(event) {
  const idCafeteria = event.pathParameters.id;
  const usuario = leerUsuario(event);

  if (!usuario) {
    return respuesta(401, { error: 'Debes iniciar sesión para realizar un pedido' });
  }

  const idUsuario = await resolverIdUsuario(usuario);
  if (!idUsuario) {
    return respuesta(401, { error: 'Usuario no identificado en la base de datos' });
  }

  const { items } = JSON.parse(event.body || '{}');
  if (!Array.isArray(items) || items.length === 0) {
    return respuesta(400, { error: 'El carrito está vacío' });
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    let total = 0;
    const detalles = [];

    for (const item of items) {
      const idProducto = Number(item.id_producto || item.id);
      const cantidad = Number(item.cantidad) || 1;
      if (!idProducto || cantidad <= 0) continue;

      const prodRes = await client.query(
        `SELECT id_producto, nombre, precio::float AS precio, disponible
         FROM productos
         WHERE id_producto = $1 AND id_cafeteria = $2`,
        [idProducto, idCafeteria]
      );

      if (prodRes.rowCount === 0) {
        await client.query('ROLLBACK');
        return respuesta(404, { error: `Producto ${idProducto} no encontrado en esta cafetería` });
      }

      const prod = prodRes.rows[0];
      if (!prod.disponible) {
        await client.query('ROLLBACK');
        return respuesta(409, { error: `"${prod.nombre}" está agotado y no puede pedirse` });
      }

      total += prod.precio * cantidad;
      detalles.push({
        id_producto: prod.id_producto,
        nombre: prod.nombre,
        cantidad,
        precio_unitario: prod.precio,
      });
    }

    if (detalles.length === 0) {
      await client.query('ROLLBACK');
      return respuesta(400, { error: 'No hay productos válidos en el pedido' });
    }

    const sufijo = String(Date.now()).slice(-4) + Math.floor(Math.random() * 10);
    const folio = `#TESE-${sufijo}`;
    const sucursal = SUCURSALES[idCafeteria] || idCafeteria;

    const pedidoRes = await client.query(
      `INSERT INTO pedidos (id_usuario, folio, estado, sucursal, total, id_cafeteria)
       VALUES ($1, $2, 'PENDIENTE', $3, $4, $5)
       RETURNING id_pedido::text AS id, folio, estado, total::float AS total, fecha_pedido AT TIME ZONE 'UTC' AS "horaPedido"`,
      [idUsuario, folio, sucursal, total, idCafeteria]
    );

    const pedido = pedidoRes.rows[0];

    for (const d of detalles) {
      await client.query(
        `INSERT INTO detalle_pedidos (id_pedido, id_producto, cantidad, precio_unitario)
         VALUES ($1, $2, $3, $4)`,
        [pedido.id, d.id_producto, d.cantidad, d.precio_unitario]
      );
    }

    await client.query('COMMIT');

    return respuesta(201, {
      ...pedido,
      items: detalles.map((d) => `${d.cantidad}x ${d.nombre}`),
    });
  } catch (err) {
    await client.query('ROLLBACK');
    return respuesta(500, { error: `Error al crear pedido: ${err.message}` });
  } finally {
    client.release();
  }
}

async function verPedido(event) {
  const idCafeteria = event.pathParameters.id;
  const idPedido = event.pathParameters.pid;
  const usuario = leerUsuario(event);

  if (!usuario) {
    return respuesta(401, { error: 'Debes iniciar sesión' });
  }

  const resultado = await pool.query(
    `SELECT pe.id_pedido::text AS id,
            pe.folio,
            pe.estado,
            pe.total::float AS total,
            pe.fecha_pedido AT TIME ZONE 'UTC' AS "horaPedido",
            COALESCE(array_agg(d.cantidad || 'x ' || pr.nombre) FILTER (WHERE d.id_detalle IS NOT NULL), '{}') AS items
     FROM pedidos pe
     LEFT JOIN detalle_pedidos d ON d.id_pedido = pe.id_pedido
     LEFT JOIN productos pr ON pr.id_producto = d.id_producto
     WHERE pe.id_pedido::text = $1 AND pe.id_cafeteria = $2
     GROUP BY pe.id_pedido`,
    [idPedido, idCafeteria]
  );

  if (resultado.rowCount === 0) {
    return respuesta(404, { error: 'Pedido no encontrado' });
  }

  return respuesta(200, resultado.rows[0]);
}

module.exports = { verPedidos, cambiarEstado, crearPedido, verPedido };