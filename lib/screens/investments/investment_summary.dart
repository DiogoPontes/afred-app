import 'package:flutter/material.dart';

class InvestmentSummary extends StatelessWidget {
  final double invested;
  final double current;
  final double result;
  final double percentage;
  final bool hideValues;

  const InvestmentSummary({
    super.key,
    required this.invested,
    required this.current,
    required this.result,
    required this.percentage,
    required this.hideValues,
  });

  String _money(double value) =>
      'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';

  String _value(double value) => hideValues ? '••••••' : _money(value);

  @override
  Widget build(BuildContext context) {
    final positive = result >= 0;
    final accent = positive ? const Color(0xFF42C995) : const Color(0xFFE57373);
    final muted = Theme.of(context).colorScheme.secondary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B3047), Color(0xFF122235)],
        ),
        border: Border.all(color: Colors.white.withOpacity(.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('PATRIMÔNIO ATUAL',
              style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          Text(
            _value(current),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 27,
              fontWeight: FontWeight.w700,
              letterSpacing: -.6,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(positive ? Icons.trending_up : Icons.trending_down,
                  size: 17, color: accent),
              const SizedBox(width: 5),
              Text(
                '${positive ? '+' : ''}${hideValues ? '••••' : _money(result)}  '
                '(${percentage >= 0 ? '+' : ''}${percentage.toStringAsFixed(2)}%)',
                style: TextStyle(color: accent, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text('Resultado', style: TextStyle(color: muted, fontSize: 11)),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 17),
            child: Divider(color: Color(0x334F657B), height: 1),
          ),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  label: 'Total aplicado',
                  value: _value(invested),
                  icon: Icons.savings_outlined,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Metric(
                  label: 'Rentabilidade',
                  value: hideValues
                      ? '••••'
                      : '${percentage >= 0 ? '+' : ''}${percentage.toStringAsFixed(2)}%',
                  icon: Icons.percent,
                  valueColor: accent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? valueColor;

  const _Metric({
    required this.label,
    required this.value,
    required this.icon,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(icon, size: 14, color: const Color(0xFFC79A2E)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(label,
                style: const TextStyle(color: Color(0xFF9AA4B2), fontSize: 11)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(value,
            style: TextStyle(
              color: valueColor ?? const Color(0xFFE6F0F6),
              fontWeight: FontWeight.w700,
              fontSize: 15,
            )),
      ],
    );
  }
}
