import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class MenuCatalogScreen extends StatefulWidget {
  const MenuCatalogScreen({super.key});

  @override
  State<MenuCatalogScreen> createState() => _MenuCatalogScreenState();
}

class _MenuCatalogScreenState extends State<MenuCatalogScreen> {
  List _platillos = [];
  bool _cargando = true;
  String? _error;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _cargarMenu();
    // Consulta el backend cada 3 segundos para reflejar cambios del panel web
    _pollingTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _cargarMenu(silencioso: true),
    );
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _cargarMenu({bool silencioso = false}) async {
    if (!silencioso && mounted) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }

    try {
      final menu = await ApiService.fetchMenu();
      if (!mounted) return;
      setState(() {
        _platillos = menu;
        _cargando = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        if (!silencioso) _error = e.toString();
      });
    }
  }

  IconData _iconoPorCategoria(String categoria) {
    return categoria.toLowerCase().contains('bebida')
        ? Icons.local_drink
        : Icons.fastfood;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Menú de la Cafetería'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar menú',
            onPressed: () => _cargarMenu(),
          ),
Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.shopping_cart),
                onPressed: () async {
                  await Navigator.pushNamed(context, '/cart');
                  if (mounted) setState(() {});
                },
              ),
              if (ApiService.cantidadTotal > 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: CircleAvatar(
                    radius: 9,
                    backgroundColor: Colors.red,
                    child: Text(
                      '${ApiService.cantidadTotal}',
                      style: const TextStyle(fontSize: 11, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(
                'No se pudo conectar con el servidor:\n$_error',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => _cargarMenu(),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (_platillos.isEmpty) {
      return const Center(child: Text('No hay platillos registrados todavía.'));
    }

    return RefreshIndicator(
      onRefresh: () => _cargarMenu(),
      child: ListView.builder(
        padding: const EdgeInsets.all(8.0),
        itemCount: _platillos.length,
        itemBuilder: (context, index) {
          final item = _platillos[index];
          final nombre = (item['nombre'] ?? '').toString();
          final categoria = (item['categoria'] ?? 'General').toString();
          final precio = (item['precio'] as num?)?.toDouble() ??
              double.tryParse('${item['precio']}') ??
              0.0;
          final disponible = item['disponible'] == true;

          return Card(
            color: disponible ? null : Colors.grey.shade200,
            child: ListTile(
              leading: Icon(
                _iconoPorCategoria(categoria),
                color: disponible ? Colors.orange : Colors.grey,
                size: 40,
              ),
              title: Text(
                nombre,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: disponible ? null : Colors.grey.shade600,
                  decoration: disponible ? null : TextDecoration.lineThrough,
                ),
              ),
              subtitle: Text(
                '\$${precio.toStringAsFixed(2)} • $categoria • ${disponible ? 'Disponible' : 'Agotado'}',
                style: TextStyle(
                  color: disponible ? null : Colors.red.shade700,
                ),
              ),
                trailing: ElevatedButton(
                onPressed: disponible
                    ? () {
                        setState(() => ApiService.agregarAlCarrito(item as Map));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            duration: const Duration(seconds: 1),
                            content: Text('¡$nombre agregado al carrito!'),
                          ),
                        );
                      }
                    : null,
                child: Text(disponible ? 'Agregar' : 'Agotado'),
              ),
            ),
          );
        },
      ),
    );
  }
}