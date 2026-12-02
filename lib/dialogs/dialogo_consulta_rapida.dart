import 'package:flutter/material.dart';

import '../utils/input_formatters.dart';

class DialogoConsultaRapida extends StatefulWidget {
  const DialogoConsultaRapida({super.key});

  @override
  State<DialogoConsultaRapida> createState() => _DialogoConsultaRapidaState();
}

typedef QuickLookupDialog = DialogoConsultaRapida;

class _DialogoConsultaRapidaState extends State<DialogoConsultaRapida> {
  final TextEditingController _placaController = TextEditingController(
    text: 'BRA2E19',
  );
  final TextEditingController _renavamController = TextEditingController(
    text: '00817263541',
  );
  bool _searched = false;
  bool _loading = false;

  @override
  void dispose() {
    _placaController.dispose();
    _renavamController.dispose();
    super.dispose();
  }

  void _onSearch() async {
    setState(() => _loading = true);
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() {
      _loading = false;
      _searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF1E293B)),
      ),
      title: const Row(
        children: [
          Icon(Icons.search, color: Color(0xFF60A5FA)),
          SizedBox(width: 8),
          Text(
            'Consulta Integrada DETRAN',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _placaController,
                style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [BrazilianPlateFormatter()],
                decoration: InputDecoration(
                  labelText: 'Placa do Veículo',
                  labelStyle: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFCBD5E1),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF020617),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _renavamController,
                style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  labelText: 'RENAVAM',
                  labelStyle: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFCBD5E1),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF020617),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                ),
              ),
              if (_loading) ...[
                const SizedBox(height: 20),
                const Center(
                  child: CircularProgressIndicator(color: Color(0xFF2563EB)),
                ),
              ] else if (_searched) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF020617),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Extrato de Débitos (DETRAN-MG)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF60A5FA),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _row(
                        'IPVA 2026',
                        'R\$ 1.840,00',
                        const Color(0xFFFBBF24),
                      ),
                      const SizedBox(height: 6),
                      _row(
                        'Licenciamento 2026',
                        'R\$ 160,00',
                        const Color(0xFFFBBF24),
                      ),
                      const SizedBox(height: 6),
                      _row(
                        'Multa por Excesso Vel.',
                        'R\$ 130,16',
                        const Color(0xFFF87171),
                      ),
                      const Divider(color: Color(0xFF1E293B), height: 16),
                      _row(
                        'Total Pendente:',
                        'R\$ 2.130,16',
                        const Color(0xFF34D399),
                        isBold: true,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'Fechar',
            style: TextStyle(color: Color(0xFF60A5FA)),
          ),
        ),
        ElevatedButton.icon(
          onPressed: _onSearch,
          icon: const Icon(Icons.search, size: 14),
          label: const Text('Consultar na Base'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(String label, String val, Color color, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            color: isBold ? Colors.white : const Color(0xFFCBD5E1),
          ),
        ),
        Text(
          val,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
