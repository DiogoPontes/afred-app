import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class InvestmentAllocation extends StatelessWidget {
  final List<Map<String, dynamic>> investments;
  final bool hideValues;
  final String Function(double) moneyFormatter;

  const InvestmentAllocation({
    super.key,
    required this.investments,
    required this.hideValues,
    required this.moneyFormatter,
  });

  static const _colors = [
    Color(0xFFC79A2E),
    Color(0xFF55A9A0),
    Color(0xFF7796D1),
    Color(0xFFB58ACB),
    Color(0xFFE18B65),
    Color(0xFF83A66A),
    Color(0xFF8C9AA9),
  ];

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString().replaceAll(',', '.') ?? '') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final totals = <String, double>{};
    for (final item in investments) {
      final category = (item['category'] as String?)?.trim();
      final key = category == null || category.isEmpty ? 'Outros' : category;
      totals[key] = (totals[key] ?? 0) + _number(item['currentValue']);
    }
    final entries = totals.entries.where((entry) => entry.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<double>(0, (sum, entry) => sum + entry.value);
    final muted = Theme.of(context).colorScheme.secondary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Distribuição da carteira',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text('Patrimônio por categoria', style: TextStyle(color: muted, fontSize: 11)),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: Text('Adicione investimentos para visualizar a distribuição.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 12)),
              ),
            )
          else
            Row(
              children: [
                SizedBox(
                  width: 126,
                  height: 126,
                  child: PieChart(
                    PieChartData(
                      centerSpaceRadius: 34,
                      sectionsSpace: 3,
                      sections: [
                        for (var i = 0; i < entries.length; i++)
                          PieChartSectionData(
                            value: entries[i].value,
                            color: _colors[i % _colors.length],
                            radius: 17,
                            showTitle: false,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    children: [
                      for (var i = 0; i < entries.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: _colors[i % _colors.length],
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(entries[i].key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11)),
                              ),
                              Text(
                                '${hideValues ? '•••' : '${(entries[i].value / total * 100).toStringAsFixed(1)}%'}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 12),
                      Row(
                        children: [
                          Expanded(child: Text('Total', style: TextStyle(color: muted, fontSize: 11))),
                          Flexible(
                            child: Text(hideValues ? '••••••' : moneyFormatter(total),
                                textAlign: TextAlign.end,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
