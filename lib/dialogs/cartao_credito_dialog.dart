import 'package:flutter/material.dart';

class CartaoCreditoDialog extends StatefulWidget {
  final double amount;
  final VoidCallback onConfirmarPagamento;

  const CartaoCreditoDialog({
    super.key,
    required this.amount,
    required this.onConfirmarPagamento,
  });

  @override
  State<CartaoCreditoDialog> createState() => _CartaoCreditoDialogState();
}

class _CartaoCreditoDialogState extends State<CartaoCreditoDialog> {
  final _formKey = GlobalKey<FormState>();
  final _numeroController = TextEditingController();
  final _nomeController = TextEditingController();
  final _validadeController = TextEditingController();
  final _cvvController = TextEditingController();
  int _parcelas = 1;
  bool _isProcessing = false;

  @override
  void dispose() {
    _numeroController.dispose();
    _nomeController.dispose();
    _validadeController.dispose();
    _cvvController.dispose();
    super.dispose();
  }

  void _processarPagamento() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isProcessing = true);
    await Future.delayed(const Duration(milliseconds: 1200));

    if (!mounted) return;

    Navigator.pop(context);
    widget.onConfirmarPagamento();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Pagamento no cartão de crédito APROVADO com sucesso!'),
        backgroundColor: Color(0xFF10B981),
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final valorFormatado = widget.amount.toStringAsFixed(2).replaceAll('.', ',');

    return AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF1E293B)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.credit_card, color: Color(0xFF60A5FA)),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cartão de Crédito',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                Text(
                  'Pagamento seguro e parcelado',
                  style: TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
                ),
              ],
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Valor total
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF020617),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total a pagar:',
                        style: TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
                      ),
                      Text(
                        'R\$ $valorFormatado',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF60A5FA),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Número do Cartão
                TextFormField(
                  controller: _numeroController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 13, color: Colors.white, fontFamily: 'monospace'),
                  decoration: InputDecoration(
                    labelText: 'Número do Cartão',
                    labelStyle: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
                    hintText: '0000 0000 0000 0000',
                    hintStyle: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    prefixIcon: const Icon(Icons.payment, size: 18, color: Color(0xFF60A5FA)),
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
                  validator: (value) {
                    if (value == null || value.trim().length < 13) {
                      return 'Informe um número de cartão válido';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),

                // Nome impresso
                TextFormField(
                  controller: _nomeController,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(fontSize: 13, color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Nome Impresso no Cartão',
                    labelStyle: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
                    hintText: 'EX: CARLOS E SILVA',
                    hintStyle: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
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
                  validator: (value) {
                    if (value == null || value.trim().length < 3) {
                      return 'Informe o nome impresso no cartão';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),

                // Validade e CVV
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _validadeController,
                        keyboardType: TextInputType.datetime,
                        style: const TextStyle(fontSize: 13, color: Colors.white, fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          labelText: 'Validade (MM/AA)',
                          labelStyle: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
                          hintText: '12/28',
                          hintStyle: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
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
                        validator: (value) {
                          if (value == null || value.trim().length < 4) {
                            return 'Inválido';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _cvvController,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        style: const TextStyle(fontSize: 13, color: Colors.white, fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          labelText: 'CVV (Cód. Segurança)',
                          labelStyle: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
                          hintText: '123',
                          hintStyle: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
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
                        validator: (value) {
                          if (value == null || value.trim().length < 3) {
                            return 'Inválido';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Opções de Parcelamento
                const Text('Opções de Parcelamento:', style: TextStyle(fontSize: 12, color: Color(0xFFCBD5E1))),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF020617),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _parcelas,
                      dropdownColor: const Color(0xFF0F172A),
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                      isExpanded: true,
                      items: [1, 2, 3, 6, 12].map((p) {
                        final valParcela = (widget.amount / p).toStringAsFixed(2).replaceAll('.', ',');
                        return DropdownMenuItem<int>(
                          value: p,
                          child: Text('$p x de R\$ $valParcela ${p == 1 ? '(Sem juros)' : ''}'),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _parcelas = val);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isProcessing ? null : () => Navigator.pop(context),
          child: const Text('Cancelar', style: TextStyle(color: Color(0xFFCBD5E1))),
        ),
        ElevatedButton(
          onPressed: _isProcessing ? null : _processarPagamento,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: _isProcessing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : Text('Pagar R\$ $valorFormatado no Cartão'),
        ),
      ],
    );
  }
}
