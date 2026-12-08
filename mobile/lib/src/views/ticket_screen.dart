import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key});

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  Map? _pedido;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _pedido = ApiService.ultimoPedido;
    _pollingTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _actualizarEstado(),
    );
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _actualizarEstado() async {
    final id = _pedido?['id']?.toString();
    if (id == null) return;
    try {
      final actualizado = await ApiService.verPedido(id);
      if (!mounted) return;
      setState(() => _pedido = actualizado);
    } catch (_) {}
  }

  String _textoEstado(String estado) {
    switch (estado) {
      case 'PENDIENTE':
        return 'Pedido Recibido (En cola)';
      case 'EN_PREPARACION':
        return '¡Pedido en Preparación!';
      case 'LISTO':
        return '¡Listo para Recoger en Ventanilla!';
      case 'ENTREGADO':
        return 'Pedido Entregado';
      default:
        return estado;
    }
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'PENDIENTE':
        return Colors.blueGrey;
      case 'EN_PREPARACION':
        return Colors.orange;
      case 'LISTO':
        return Colors.green;
      case 'ENTREGADO':
        return Colors.blue;
      default:
        return Colors.black87;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pedido = _pedido;
    if (pedido == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ticket Digital de Recogida')),
        body: const Center(child: Text('No hay un pedido activo.')),
      );
    }

    final estado = (pedido['estado'] ?? 'PENDIENTE').toString();
    final folio = (pedido['folio'] ?? '#TESE').toString();
    final total = (pedido['total'] as num?)?.toDouble() ?? 0.0;
    final items = (pedido['items'] as List?) ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Ticket Digital de Recogida')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              _textoEstado(estado),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: _colorEstado(estado),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Presenta este código QR en la ventanilla de la cafetería.'),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border.all(color: _colorEstado(estado), width: 2),
                borderRadius: BorderRadius.circular(12),
                color: Colors.white,
              ),
              child: Column(
                children: [
                  const Icon(Icons.qr_code_2, size: 180, color: Colors.black87),
                  const SizedBox(height: 8),
                  Text('Folio: $folio', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Resumen del Ticket:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const Divider(),
                    for (final linea in items) Text('• $linea'),
                    const SizedBox(height: 8),
                    Text(
                      'Total Pagado: \$${total.toStringAsFixed(2)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const Text('Actualización automática cada 3 segundos'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () {
                Navigator.pushNamedAndRemoveUntil(context, '/catalog', (route) => false);
              },
              child: const Text('Regresar al Menú Principal'),
            ),
          ],
        ),
      ),
    );
  }
}