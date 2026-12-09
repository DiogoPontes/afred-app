import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

class FinanceInvoicesScreen extends StatefulWidget {
  const FinanceInvoicesScreen({super.key});

  @override
  State<FinanceInvoicesScreen> createState() => _FinanceInvoicesScreenState();
}

class _FinanceInvoicesScreenState extends State<FinanceInvoicesScreen> {
  final Box _records = Hive.box('alfred_box');
  final Box _cards = Hive.box('cards');
  final Box _payments = Hive.box('finance_invoice_payments');
  String _filter = 'Todas';

  DateTime? _parseDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  DateTime _addMonth(DateTime date) {
    final monthIndex = date.month;
    final year = date.year + ((monthIndex) ~/ 12);
    final month = (monthIndex % 12) + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, date.day.clamp(1, lastDay).toInt(), 12);
  }

  DateTime _invoiceDueDate(DateTime purchase, Map card) {
    final closingDay = int.tryParse(card['closingDay']?.toString() ?? '') ?? 1;
    final dueDay = int.tryParse(card['dueDay']?.toString() ?? '') ?? closingDay;
    final target = purchase.day >= closingDay ? _addMonth(purchase) : purchase;
    final lastDay = DateTime(target.year, target.month + 1, 0).day;
    return DateTime(target.year, target.month, dueDay.clamp(1, lastDay).toInt(), 12);
  }

  String _invoiceId(String cardId, DateTime due) =>
      '${cardId}_${due.year}${due.month.toString().padLeft(2, '0')}${due.day.toString().padLeft(2, '0')}';

  List<Map<String, dynamic>> _buildInvoices() {
    final grouped = <String, Map<String, dynamic>>{};
    for (final key in _records.keys) {
      final raw = _records.get(key);
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      if (item['module'] != 'Finanças' ||
          item['paymentMethod'] != 'Crédito' ||
          item['isIncome'] == true ||
          item['cardId'] == null) {
        continue;
      }
      final purchaseDate = _parseDate(item['timestamp']);
      if (purchaseDate == null) continue;
      final cardId = item['cardId'].toString();
      final cardRaw = _cards.get(item['cardId']) ?? _cards.get(cardId);
      if (cardRaw is! Map) continue;
      final card = Map<String, dynamic>.from(cardRaw);
      final closingDay = int.tryParse(card['closingDay']?.toString() ?? '') ?? 1;

      // Consolida todas as compras no crédito no ciclo correspondente:
      // antes do fechamento vencem no ciclo atual; após o fechamento, no próximo.
      final due = _invoiceDueDate(purchaseDate, card);
      final id = _invoiceId(cardId, due);
      final amount = item['amount'] is num
          ? (item['amount'] as num).toDouble()
          : 0.0;
      final invoice = grouped.putIfAbsent(id, () => {
        'id': id,
        'cardId': cardId,
        'cardName': (item['cardName'] ?? card['name'] ?? 'Cartão').toString(),
        'dueDate': due,
        'amount': 0.0,
        'purchaseCount': 0,
      });
      invoice['amount'] = (invoice['amount'] as double) + amount;
      invoice['purchaseCount'] = (invoice['purchaseCount'] as int) + 1;
    }

    final now = DateTime.now();
    final invoices = grouped.values.map((invoice) {
      final payment = _payments.get(invoice['id']);
      final paid = payment is Map && payment['isPaid'] == true;
      final due = invoice['dueDate'] as DateTime;
      return {
        ...invoice,
        'isPaid': paid,
        'paidAt': payment is Map ? _parseDate(payment['paidAt']) : null,
        'isOverdue': !paid && DateTime(due.year, due.month, due.day)
            .isBefore(DateTime(now.year, now.month, now.day)),
      };
    }).toList();

    invoices.sort((a, b) =>
        (a['dueDate'] as DateTime).compareTo(b['dueDate'] as DateTime));
    return invoices;
  }

  Future<void> _setPaid(Map<String, dynamic> invoice, bool paid) async {
    final action = paid ? 'marcar como paga' : 'reabrir';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(paid ? 'Confirmar pagamento' : 'Reabrir fatura'),
        content: Text(paid
            ? 'Confirma o pagamento de R\$ ${(invoice['amount'] as double).toStringAsFixed(2)} da fatura ${invoice['cardName']}?'
            : 'Deseja reabrir esta fatura? O registro do pagamento anterior será preservado no histórico.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(paid ? 'Confirmar pagamento' : 'Reabrir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final previous = _payments.get(invoice['id']);
    final record = previous is Map
        ? Map<String, dynamic>.from(previous)
        : <String, dynamic>{};
    final actionAt = DateTime.now();
    final history = record['paymentHistory'] is List
        ? List<Map<String, dynamic>>.from(
            (record['paymentHistory'] as List).whereType<Map>().map(
              (entry) => Map<String, dynamic>.from(entry),
            ),
          )
        : <Map<String, dynamic>>[];
    history.add({
      'action': paid ? 'paid' : 'reopened',
      'timestamp': actionAt.toIso8601String(),
      'amount': invoice['amount'],
    });
    record.addAll({
      'invoiceId': invoice['id'],
      'cardId': invoice['cardId'],
      'cardName': invoice['cardName'],
      'dueDate': (invoice['dueDate'] as DateTime).toIso8601String(),
      'amountAtPayment': invoice['amount'],
      'isPaid': paid,
      'updatedAt': actionAt.toIso8601String(),
      'paymentHistory': history,
    });
    if (paid) {
      record['paidAt'] = actionAt.toIso8601String();
    } else {
      record['reopenedAt'] = actionAt.toIso8601String();
    }
    await _payments.put(invoice['id'], record);
  }

  String _money(num value) =>
      'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';

  String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Faturas de cartões')),
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: _records.listenable(),
          builder: (context, _, __) => ValueListenableBuilder(
            valueListenable: _cards.listenable(),
            builder: (context, _, __) => ValueListenableBuilder(
              valueListenable: _payments.listenable(),
              builder: (context, _, __) {
                final all = _buildInvoices();
                final pending = all.where((i) => i['isPaid'] != true).toList();
                final paid = all.where((i) => i['isPaid'] == true).toList();
                final overdue = pending.where((i) => i['isOverdue'] == true).toList();
                final shown = all.where((invoice) {
                  if (_filter == 'Pendentes') return invoice['isPaid'] != true;
                  if (_filter == 'Pagas') return invoice['isPaid'] == true;
                  if (_filter == 'Vencidas') return invoice['isOverdue'] == true;
                  return true;
                }).toList();
                final pendingTotal = pending.fold<double>(
                    0, (sum, item) => sum + (item['amount'] as double));

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Total em aberto'),
                            const SizedBox(height: 6),
                            Text(_money(pendingTotal),
                                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                )),
                            const SizedBox(height: 12),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              _metric('${pending.length} pendentes', Icons.pending_actions),
                              _metric('${overdue.length} vencidas', Icons.warning_amber_rounded),
                              _metric('${paid.length} pagas', Icons.check_circle_outline),
                            ]),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: ['Todas', 'Pendentes', 'Vencidas', 'Pagas'].map((filter) =>
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(filter),
                            selected: _filter == filter,
                            onSelected: (_) => setState(() => _filter = filter),
                          ),
                        )).toList()),
                    ),
                    const SizedBox(height: 8),
                    if (shown.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: Text('Nenhuma fatura encontrada.')),
                      )
                    else
                      ...shown.map((invoice) {
                        final due = invoice['dueDate'] as DateTime;
                        final isPaid = invoice['isPaid'] == true;
                        final isOverdue = invoice['isOverdue'] == true;
                        final paidAt = invoice['paidAt'] as DateTime?;
                        final color = isPaid
                            ? Colors.green
                            : isOverdue
                                ? Colors.red
                                : Theme.of(context).colorScheme.primary;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  CircleAvatar(
                                    backgroundColor: color.withOpacity(0.12),
                                    child: Icon(Icons.credit_card, color: color),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(invoice['cardName'] as String,
                                          style: const TextStyle(fontWeight: FontWeight.w700)),
                                      Text('Vencimento: ${_date(due)}',
                                          style: Theme.of(context).textTheme.bodySmall),
                                    ],
                                  )),
                                  Text(_money(invoice['amount'] as double),
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                ]),
                                const SizedBox(height: 10),
                                Row(children: [
                                  Icon(
                                    isPaid ? Icons.check_circle : isOverdue ? Icons.error_outline : Icons.schedule,
                                    size: 16,
                                    color: color,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(
                                    isPaid
                                        ? 'Paga em ${paidAt == null ? 'data não informada' : _date(paidAt)}'
                                        : isOverdue ? 'Fatura vencida' : '${invoice['purchaseCount']} lançamento(s)',
                                    style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
                                  )),
                                  if (isPaid)
                                    OutlinedButton(
                                      onPressed: () => _setPaid(invoice, false),
                                      child: const Text('Reabrir'),
                                    )
                                  else
                                    FilledButton.icon(
                                      onPressed: () => _setPaid(invoice, true),
                                      icon: const Icon(Icons.check, size: 18),
                                      label: const Text('Marcar paga'),
                                    ),
                                ]),
                              ],
                            ),
                          ),
                        );
                      }),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _metric(String label, IconData icon) => Chip(
    avatar: Icon(icon, size: 16),
    label: Text(label),
    visualDensity: VisualDensity.compact,
  );
}
