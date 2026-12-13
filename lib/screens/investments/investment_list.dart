import 'package:flutter/material.dart';

class InvestmentListItem extends StatelessWidget {
  final Map<String, dynamic> investment;
  final bool hideValues;
  final String Function(double) moneyFormatter;
  final double Function(dynamic) numberParser;
  final String Function(dynamic) dateFormatter;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  const InvestmentListItem({
    super.key,
    required this.investment,
    required this.hideValues,
    required this.moneyFormatter,
    required this.numberParser,
    required this.dateFormatter,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final invested = numberParser(investment['investedValue']);
    final current = numberParser(investment['currentValue']);
    final result = current - invested;
    final percentage = invested == 0 ? 0.0 : result / invested * 100;
    final positive = result >= 0;
    final color = positive ? const Color(0xFF42C995) : const Color(0xFFE57373);
    final ticker = investment['ticker'] as String? ?? '';
    final institution = investment['institution'] as String? ?? '';
    final category = investment['category'] as String? ?? 'Outros';

    return Dismissible(
      key: Key('investment_${investment['_key']}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        decoration: BoxDecoration(
          color: Colors.redAccent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      confirmDismiss: (_) async {
        await onDelete();
        return false;
      },
      child: Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Theme.of(context).dividerColor.withOpacity(.25)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onEdit,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFC79A2E).withOpacity(.13),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    category == 'Ações' ? Icons.show_chart : Icons.account_balance_wallet_outlined,
                    color: const Color(0xFFC79A2E),
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(investment['name'] as String? ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      const SizedBox(height: 4),
                      Text(
                        '$category${ticker.isNotEmpty ? ' • $ticker' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 11),
                      ),
                      if (institution.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(institution,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 10)),
                      ],
                      const SizedBox(height: 5),
                      Text(
                        'Atualizado em ${dateFormatter(investment['updatedAt'])}',
                        style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 9),
                      ),
                      const SizedBox(height: 3),
                      Text('Aplicado: ${hideValues ? '••••••' : moneyFormatter(invested)}',
                          style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 10)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(hideValues ? '••••••' : moneyFormatter(current),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(
                      hideValues ? '•••' : '${percentage >= 0 ? '+' : ''}${percentage.toStringAsFixed(2)}%',
                      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text('Resultado',
                        style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 9)),
                    const SizedBox(height: 2),
                    IconButton(
                      tooltip: 'Excluir carteira',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.redAccent,
                        size: 19,
                      ),
                      onPressed: () => onDelete(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
