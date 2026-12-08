import 'package:flutter/material.dart';
import '../services/api_service.dart';

class CartPickupScreen extends StatefulWidget {
  const CartPickupScreen({super.key});

  @override
  State<CartPickupScreen> createState() => _CartPickupScreenState();
}

class _CartPickupScreenState extends State<CartPickupScreen> {
  bool _enviando = false;

  Future<void> _confirmarPedido() async {
    setState(() => _enviando = true);
    try {
      await ApiService.crearPedido();
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/ticket');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ApiService.carrito;

    return Scaffold(
      appBar: AppBar(title: const Text('Mi Carrito & Pick-Up')),
      body: items.isEmpty
          ? const Center(
              child: Text(
                'Tu carrito está vacío.\nAgrega platillos desde el menú.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Expanded(
                    child: ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final id = item['id'].toString();
                        final nombre = item['nombre'].toString();
                        final cantidad = item['cantidad'] as int;
                        final subtotal = (item['precio'] as double) * cantidad;

                        return ListTile(
                          title: Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('\$${subtotal.toStringAsFixed(2)}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () => setState(() => ApiService.cambiarCantidad(id, -1)),
                              ),
                              Text('$cantidad', style: const TextStyle(fontSize: 16)),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed: () => setState(() => ApiService.cambiarCantidad(id, 1)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total a Pagar:',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '\$${ApiService.totalCarrito.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: _enviando ? null : _confirmarPedido,
                    child: _enviando
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Text('Generar Pedido y Ticket QR', style: TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            ),
    );
  }
}