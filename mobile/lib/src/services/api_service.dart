import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl = 'http://localhost:3000';
  static const String defaultCafeteria = 'CAF_GRANDE';

  static String? token;
  static List carrito = [];
  static Map? ultimoPedido;

  static Future<void> login(String correo, String password) async {
    final uri = Uri.parse('$baseUrl/auth/login');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'correo': correo.trim(), 'password': password}),
    );

    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['token'] != null) {
      token = data['token'].toString();
    } else {
      throw Exception(data['error'] ?? 'Credenciales incorrectas');
    }
  }

  static Future<List> fetchMenu({String cafeteriaId = defaultCafeteria}) async {
    final uri = Uri.parse('$baseUrl/cafeterias/$cafeteriaId/menu');
    final response = await http.get(
      uri,
      headers: {'Content-Type': 'application/json'},
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as List;
    } else {
      throw Exception('Error al cargar el menú (${response.statusCode})');
    }
  }

  static void agregarAlCarrito(Map item) {
    final id = item['id'].toString();
    final idx = carrito.indexWhere((e) => e['id'] == id);
    if (idx >= 0) {
      carrito[idx]['cantidad'] = (carrito[idx]['cantidad'] as int) + 1;
    } else {
      final precio = (item['precio'] as num?)?.toDouble() ??
          double.tryParse('${item['precio']}') ??
          0.0;
      carrito.add({
        'id': id,
        'nombre': (item['nombre'] ?? '').toString(),
        'precio': precio,
        'cantidad': 1,
      });
    }
  }

  static void cambiarCantidad(String id, int delta) {
    final idx = carrito.indexWhere((e) => e['id'] == id);
    if (idx < 0) return;
    final nueva = (carrito[idx]['cantidad'] as int) + delta;
    if (nueva <= 0) {
      carrito.removeAt(idx);
    } else {
      carrito[idx]['cantidad'] = nueva;
    }
  }

  static int get cantidadTotal {
    int total = 0;
    for (final item in carrito) {
      total += (item['cantidad'] as int);
    }
    return total;
  }

  static double get totalCarrito {
    double total = 0.0;
    for (final item in carrito) {
      total += (item['precio'] as double) * (item['cantidad'] as int);
    }
    return total;
  }

  static Future crearPedido({String cafeteriaId = defaultCafeteria}) async {
    if (token == null) {
      throw Exception('Inicia sesión primero para enviar un pedido');
    }

    final uri = Uri.parse('$baseUrl/cafeterias/$cafeteriaId/pedidos');
    final bodyItems = carrito
        .map((e) => {'id_producto': e['id'], 'cantidad': e['cantidad']})
        .toList();

    final response = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'items': bodyItems}),
    );

    final data = jsonDecode(response.body);
    if (response.statusCode == 201 || response.statusCode == 200) {
      ultimoPedido = data as Map;
      carrito.clear();
      return ultimoPedido!;
    } else {
      throw Exception(data['error'] ?? 'No se pudo crear el pedido');
    }
  }

  static Future verPedido(
    String pedidoId, {
    String cafeteriaId = defaultCafeteria,
  }) async {
    final uri = Uri.parse('$baseUrl/cafeterias/$cafeteriaId/pedidos/$pedidoId');
    final response = await http.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    final data = jsonDecode(response.body);
    if (response.statusCode == 200) {
      return data as Map;
    } else {
      throw Exception(data['error'] ?? 'Error al consultar el pedido');
    }
  }
}