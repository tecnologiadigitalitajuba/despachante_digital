import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PixDialog extends StatelessWidget {
  final double amount;
  final VoidCallback? onConfirmarPagamento;

  const PixDialog({
    super.key,
    required this.amount,
    this.onConfirmarPagamento,
  });

  static const String chavePixCopiaECola =
      '00020126580014br.gov.bcb.pix0136autodespachantemg@pagamentos.com.br5204000053039865802BR5921AUTODESPACHANTE MG6009BELO HORI62070503***6304E2CA';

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
          Icon(Icons.pix, color: Color(0xFF10B981)),
          SizedBox(width: 8),
          Text(
            'Pagamento via Pix',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Image.network(
                'https://api.qrserver.com/v1/create-qr-code/?size=150x150&data=$chavePixCopiaECola',
                height: 150,
                width: 150,
                errorBuilder: (context, error, stackTrace) => const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.qr_code_2, size: 100, color: Color(0xFF0F172A)),
                    SizedBox(height: 4),
                    Text(
                      'QR Code Pix',
                      style: TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Escaneie o QR Code acima com o app do seu banco ou use a chave Pix abaixo:',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Valor a pagar:',
                    style: TextStyle(fontSize: 12, color: Color(0xFFD1FAE5)),
                  ),
                  Text(
                    'R\$ ${amount.toStringAsFixed(2).replaceAll('.', ',')}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF34D399),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar', style: TextStyle(color: Color(0xFF94A3B8))),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(const ClipboardData(text: chavePixCopiaECola));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Chave Pix Copia e Cola copiada para a área de transferência!'),
                backgroundColor: Color(0xFF059669),
              ),
            );
          },
          icon: const Icon(Icons.copy, size: 14, color: Color(0xFF34D399)),
          label: const Text('Copiar Pix', style: TextStyle(color: Color(0xFF34D399))),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Color(0xFF10B981)),
          ),
        ),
        ElevatedButton.icon(
          onPressed: () {
            Navigator.pop(context);
            if (onConfirmarPagamento != null) {
              onConfirmarPagamento!();
            }
          },
          icon: const Icon(Icons.check_circle, size: 14),
          label: const Text('Já Paguei via Pix'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF059669),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
