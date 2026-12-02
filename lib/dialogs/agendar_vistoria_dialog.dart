import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AgendarVistoriaDialog extends StatefulWidget {
  final ValueChanged<String> onAgendamentoConfirmado;

  const AgendarVistoriaDialog({
    super.key,
    required this.onAgendamentoConfirmado,
  });

  @override
  State<AgendarVistoriaDialog> createState() => _AgendarVistoriaDialogState();
}

class _AgendarVistoriaDialogState extends State<AgendarVistoriaDialog> {
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String? _selectedTime;

  final List<String> _morningSlots = ['09:00', '10:00', '11:00'];
  final List<String> _afternoonSlots = ['13:00', '14:00', '15:00', '16:00'];

  @override
  void initState() {
    super.initState();
    // Ajustar para próximo dia útil se necessário
    while (!_isDiaUtilValido(_selectedDate) || _selectedDate.isBefore(DateTime.now())) {
      _selectedDate = _selectedDate.add(const Duration(days: 1));
    }
  }

  bool _isFeriado(DateTime date) {
    final fixedHolidays = [
      DateTime(date.year, 1, 1),
      DateTime(date.year, 4, 21),
      DateTime(date.year, 5, 1),
      DateTime(date.year, 9, 7),
      DateTime(date.year, 10, 12),
      DateTime(date.year, 11, 2),
      DateTime(date.year, 11, 15),
      DateTime(date.year, 12, 25),
    ];
    for (final h in fixedHolidays) {
      if (date.year == h.year && date.month == h.month && date.day == h.day) {
        return true;
      }
    }
    return false;
  }

  bool _isDiaUtilValido(DateTime date) {
    if (date.weekday < 1 || date.weekday > 5) return false;
    if (_isFeriado(date)) return false;
    return true;
  }

  bool _isSlotAvailable(String timeStr) {
    final parts = timeStr.split(':');
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);

    final slotDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      hour,
      minute,
    );

    // Regra: intervalo de pelo menos 1 hora a partir do horário atual se for hoje
    final minAllowedTime = DateTime.now().add(const Duration(hours: 1));
    return slotDateTime.isAfter(minAllowedTime);
  }

  Future<void> _escolherData() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 60)),
      selectableDayPredicate: (date) => _isDiaUtilValido(date),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF2563EB),
              onPrimary: Colors.white,
              surface: Color(0xFF0F172A),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && _isDiaUtilValido(picked)) {
      setState(() {
        _selectedDate = picked;
        _selectedTime = null; // Reset time when date changes
      });
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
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
          Icon(Icons.event_available, color: Color(0xFF60A5FA), size: 22),
          SizedBox(width: 10),
          Text(
            'Agendar Vistoria Veicular',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Selecione a data (Segunda a Sexta, exceto feriados) e o horário disponível para a vistoria:',
                style: TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF020617),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.location_on, color: Color(0xFFFBBF24), size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Endereço do Despachante (Local da Vistoria):',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Praça Doutor José Brsaz, n° 55, Morro Chic\n(Em frente à Rodoviária, ao lado do Novo Hotel)',
                      style: TextStyle(fontSize: 11, color: Color(0xFFCBD5E1), height: 1.3),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final query = Uri.encodeComponent('Praça Doutor José Brsaz, 55, Morro Chic, Itajubá - MG');
                          final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
                          try {
                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                          } catch (_) {
                            try {
                              await launchUrl(uri, mode: LaunchMode.platformDefault);
                            } catch (_) {}
                          }
                        },
                        icon: const Icon(Icons.map, size: 14, color: Colors.white),
                        label: const Text('Abrir no Google Maps', style: TextStyle(fontSize: 11, color: Colors.white)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF334155)),
                          backgroundColor: const Color(0xFF1E293B),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // SELETOR DE DATA
              const Text(
                'Data da Vistoria:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFCBD5E1)),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _escolherData,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF020617),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF334155)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.calendar_today, size: 16, color: Color(0xFF60A5FA)),
                          const SizedBox(width: 10),
                          Text(
                            _formatDate(_selectedDate),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ],
                      ),
                      const Text(
                        'Alterar Data',
                        style: TextStyle(fontSize: 12, color: Color(0xFF60A5FA), fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // HORÁRIOS DISPONÍVEIS
              const Text(
                'Horários Disponíveis (Intervalo mínimo de 1h):',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFCBD5E1)),
              ),
              const SizedBox(height: 10),

              const Text('Manhã (09:00 às 11:00)', style: TextStyle(fontSize: 11, color: Color(0xFFCBD5E1))),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _morningSlots.map((time) {
                  final available = _isSlotAvailable(time);
                  final selected = _selectedTime == time;
                  return ChoiceChip(
                    label: Text(time),
                    selected: selected,
                    selectedColor: const Color(0xFF2563EB),
                    backgroundColor: const Color(0xFF020617),
                    labelStyle: TextStyle(
                      color: available ? (selected ? Colors.white : const Color(0xFFCBD5E1)) : Colors.grey[700],
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                    side: BorderSide(
                      color: selected ? const Color(0xFF60A5FA) : const Color(0xFF1E293B),
                    ),
                    onSelected: available
                        ? (_) => setState(() => _selectedTime = time)
                        : null,
                  );
                }).toList(),
              ),

              const SizedBox(height: 12),
              const Text('Tarde (13:00 às 16:00)', style: TextStyle(fontSize: 11, color: Color(0xFFCBD5E1))),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _afternoonSlots.map((time) {
                  final available = _isSlotAvailable(time);
                  final selected = _selectedTime == time;
                  return ChoiceChip(
                    label: Text(time),
                    selected: selected,
                    selectedColor: const Color(0xFF2563EB),
                    backgroundColor: const Color(0xFF020617),
                    labelStyle: TextStyle(
                      color: available ? (selected ? Colors.white : const Color(0xFFCBD5E1)) : Colors.grey[700],
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                    side: BorderSide(
                      color: selected ? const Color(0xFF60A5FA) : const Color(0xFF1E293B),
                    ),
                    onSelected: available
                        ? (_) => setState(() => _selectedTime = time)
                        : null,
                    );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar', style: TextStyle(color: Color(0xFFCBD5E1))),
        ),
        ElevatedButton(
          onPressed: _selectedTime == null
              ? null
              : () {
                  final agendamentoStr = '${_formatDate(_selectedDate)} às $_selectedTime';
                  Navigator.pop(context);
                  widget.onAgendamentoConfirmado(agendamentoStr);
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFF1E293B),
          ),
          child: const Text('Confirmar Agendamento'),
        ),
      ],
    );
  }
}
