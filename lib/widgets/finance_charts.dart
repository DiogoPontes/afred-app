// lib/widgets/finance_charts.dart

import 'dart:collection';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

/// Painel independente de gráficos e estatísticas financeiras.
/// Os dados são lidos diretamente do histórico financeiro no Hive e os
/// filtros desta tela não dependem da seleção da tela principal de Finanças.
class FinanceChartsScreen extends StatefulWidget {
  final Box box;
  final List<Map<String, dynamic>>? items;
  final double? total;

  const FinanceChartsScreen({
    Key? key,
    required this.box,
    this.items,
    this.total,
  }) : super(key: key);

  @override
  State<FinanceChartsScreen> createState() => _FinanceChartsScreenState();
}

class _FinanceChartsScreenState extends State<FinanceChartsScreen> {
  late List<Map<String, dynamic>> _items;

  final NumberFormat _currency =
      NumberFormat.simpleCurrency(locale: 'pt_BR');
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');
  final DateFormat _dateTimeFormat = DateFormat('dd/MM/yyyy • HH:mm');

  final List<Color> _palette = const [
    Color(0xFF4F8EF7),
    Color(0xFF25A879),
    Color(0xFFFFA64D),
    Color(0xFF9B72CF),
    Color(0xFFE76F7A),
    Color(0xFF39A6B5),
    Color(0xFFB58A62),
    Color(0xFF6D82C4),
    Color(0xFFCB8AB7),
    Color(0xFF8D9B45),
    Color(0xFFDB9B38),
    Color(0xFF718096),
  ];

  static const String _allTypes = 'Todos';
  static const String _expenses = 'Despesas';
  static const String _incomes = 'Receitas';

  String _period = 'Este mês';
  String _type = _allTypes;
  String _card = 'Todos';
  String? _category;
  DateTimeRange? _customRange;
  int _selectedMonth = DateTime.now().month;
  int _selectedYear = DateTime.now().year;
  final Set<String> _hiddenCategories = <String>{};
  int _touchedPieIndex = -1;

  static const List<String> _monthNames = [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
    'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.items != null) {
      _items = widget.items!
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } else {
      _loadFromBox();
    }
  }

  void _loadFromBox() {
    _items = [];
    try {
      for (final raw in widget.box.values) {
        if (raw is Map) {
          final item = Map<String, dynamic>.from(raw);
          if ((item['module'] ?? '') == 'Finanças') _items.add(item);
        }
      }
    } catch (error) {
      debugPrint('Erro ao carregar dados financeiros: $error');
    }
  }

  double _amount(Map<String, dynamic> item) {
    final raw = item['amount'] ?? item['value'] ?? item['valor'] ?? 0;
    if (raw is num) return raw.toDouble();
    var text = raw.toString().trim().replaceAll(RegExp(r'[^0-9,.-]'), '');
    if (text.contains(',') && text.contains('.')) {
      text = text.replaceAll('.', '').replaceAll(',', '.');
    } else {
      text = text.replaceAll(',', '.');
    }
    return double.tryParse(text) ?? 0;
  }

  String _categoryOf(Map<String, dynamic> item) {
    final value = (item['category'] ??
            item['categoria'] ??
            item['cat'] ??
            '')
        .toString()
        .trim();
    return value.isEmpty ? 'Sem categoria' : value;
  }

  DateTime? _dateOf(Map<String, dynamic> item) {
    final value = item['_ts'] ?? item['timestamp'] ?? item['date'];
    if (value is DateTime) return value;
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  bool _isIncome(Map<String, dynamic> item) =>
      item['isIncome'] == true || item['type']?.toString().toLowerCase() == 'receita';

  List<Map<String, dynamic>> get _filteredItems {
    final now = DateTime.now();
    DateTime? start;
    DateTime? end;

    switch (_period) {
      case 'Hoje':
        start = DateTime(now.year, now.month, now.day);
        end = start.add(const Duration(days: 1));
        break;
      case 'Esta semana':
        start = DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: now.weekday - 1));
        end = start.add(const Duration(days: 7));
        break;
      case 'Este mês':
        start = DateTime(now.year, now.month);
        end = DateTime(now.year, now.month + 1);
        break;
      case 'Últimos 30 dias':
        start = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 29));
        end = DateTime(now.year, now.month, now.day + 1);
        break;
      case 'Este ano':
        start = DateTime(now.year);
        end = DateTime(now.year + 1);
        break;
      case 'Mês específico':
        start = DateTime(_selectedYear, _selectedMonth);
        end = DateTime(_selectedYear, _selectedMonth + 1);
        break;
      case 'Personalizado':
        if (_customRange != null) {
          start = DateTime(
            _customRange!.start.year,
            _customRange!.start.month,
            _customRange!.start.day,
          );
          end = DateTime(
            _customRange!.end.year,
            _customRange!.end.month,
            _customRange!.end.day + 1,
          );
        }
        break;
    }

    return _items.where((item) {
      final date = _dateOf(item);
      if (start != null && (date == null || date.isBefore(start!))) {
        return false;
      }
      if (end != null && (date == null || !date.isBefore(end!))) {
        return false;
      }
      if (_type == _expenses && _isIncome(item)) return false;
      if (_type == _incomes && !_isIncome(item)) return false;
      if (_category != null && _category != _categoryOf(item)) return false;
      if (_card != 'Todos') {
        final cardName = (item['cardName'] ?? '').toString().trim();
        if (_card == 'Sem cartão') {
          if (cardName.isNotEmpty) return false;
        } else if (cardName != _card) {
          return false;
        }
      }
      return true;
    }).toList()
      ..sort((a, b) =>
          (_dateOf(b) ?? DateTime(1970)).compareTo(_dateOf(a) ?? DateTime(1970)));
  }

  List<String> get _categories {
    final values = _items.map(_categoryOf).toSet().toList()..sort();
    return values;
  }

  List<int> get _availableYears {
    final years = _items
        .map(_dateOf)
        .whereType<DateTime>()
        .map((date) => date.year)
        .toSet();
    years.add(DateTime.now().year);
    final result = years.toList()..sort((a, b) => b.compareTo(a));
    return result;
  }

  List<String> get _cards {
    final values = _items
        .map((item) => (item['cardName'] ?? '').toString().trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['Todos', 'Sem cartão', ...values];
  }

  double _sum(List<Map<String, dynamic>> items, {required bool income}) {
    return items
        .where((item) => _isIncome(item) == income)
        .fold<double>(0, (sum, item) => sum + _amount(item));
  }

  List<MapEntry<String, double>> get _categoryTotalsAll {
    final result = <String, double>{};
    for (final item in _filteredItems) {
      if (_isIncome(item)) continue;
      final category = _categoryOf(item);
      result[category] = (result[category] ?? 0) + _amount(item);
    }
    final entries = result.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  LinkedHashMap<String, double> get _categoryTotals {
    final result = LinkedHashMap<String, double>();
    for (final entry in _categoryTotalsAll) {
      if (!_hiddenCategories.contains(entry.key)) {
        result[entry.key] = entry.value;
      }
    }
    return result;
  }

  Future<void> _selectCustomRange() async {
    final now = DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 2),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: DateTime(now.year, now.month, now.day),
          ),
      helpText: 'Selecione o período',
      saveText: 'Aplicar',
      cancelText: 'Cancelar',
      builder: (context, child) => Theme(
        data: Theme.of(context),
        child: child!,
      ),
    );
    if (selected != null) {
      setState(() {
        _customRange = selected;
        _period = 'Personalizado';
      });
    }
  }

  void _openCategory(String category) {
    final records = _filteredItems
        .where((item) => !_isIncome(item) && _categoryOf(item) == category)
        .toList();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _CategoryRecordsScreen(
          category: category,
          records: records,
          currency: _currency,
          dateFormat: _dateTimeFormat,
          amountOf: _amount,
          dateOf: _dateOf,
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          )),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            )),
          ],
        ],
      ),
    );
  }

  Widget _metricCard({
    required String label,
    required double value,
    required IconData icon,
    required Color color,
    String? footnote,
    String? valueText,
  }) {
    return Card(
      elevation: 0,
      color: color.withOpacity(0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: color.withOpacity(0.22)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 21),
            const SizedBox(height: 12),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                valueText ?? _currency.format(value),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
            if (footnote != null) ...[
              const SizedBox(height: 3),
              Text(footnote, style: Theme.of(context).textTheme.labelSmall),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filters() {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune, size: 19),
                const SizedBox(width: 8),
                Text('Filtros', style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                )),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() {
                    _period = 'Todos';
                    _type = _allTypes;
                    _card = 'Todos';
                    _category = null;
                    _customRange = null;
                    _selectedMonth = DateTime.now().month;
                    _selectedYear = DateTime.now().year;
                    _hiddenCategories.clear();
                    _touchedPieIndex = -1;
                  }),
                  child: const Text('Limpar'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _period,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Período',
                prefixIcon: Icon(Icons.calendar_month_outlined),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: const [
                'Todos',
                'Hoje',
                'Esta semana',
                'Este mês',
                'Últimos 30 dias',
                'Este ano',
                'Mês específico',
                'Personalizado',
              ].map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) {
                if (value == 'Personalizado') {
                  _selectCustomRange();
                } else {
                  setState(() {
                    _period = value ?? 'Todos';
                    _touchedPieIndex = -1;
                  });
                }
              },
            ),
            if (_period == 'Mês específico') ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<int>(
                      value: _selectedMonth,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Mês',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: List.generate(12, (index) => index + 1)
                          .map((month) => DropdownMenuItem(
                                value: month,
                                child: Text(_monthNames[month - 1]),
                              ))
                          .toList(),
                      onChanged: (month) {
                        if (month != null) {
                          setState(() {
                            _selectedMonth = month;
                            _touchedPieIndex = -1;
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      value: _availableYears.contains(_selectedYear)
                          ? _selectedYear
                          : _availableYears.first,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Ano',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: _availableYears
                          .map((year) => DropdownMenuItem(
                                value: year,
                                child: Text(year.toString()),
                              ))
                          .toList(),
                      onChanged: (year) {
                        if (year != null) {
                          setState(() {
                            _selectedYear = year;
                            _touchedPieIndex = -1;
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
            if (_period == 'Personalizado' && _customRange != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _selectCustomRange,
                  icon: const Icon(Icons.edit_calendar),
                  label: Text(
                    '${_dateFormat.format(_customRange!.start)} até ${_dateFormat.format(_customRange!.end)}',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: _allTypes, label: Text('Todos')),
                ButtonSegment(value: _expenses, label: Text('Despesas')),
                ButtonSegment(value: _incomes, label: Text('Receitas')),
              ],
              selected: {_type},
              showSelectedIcon: false,
              onSelectionChanged: (selection) =>
                  setState(() => _type = selection.first),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _category,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Categoria',
                prefixIcon: Icon(Icons.category_outlined),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: null,
                  child: Text('Todas as categorias'),
                ),
                ..._categories.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value),
                )),
              ],
              onChanged: (value) => setState(() => _category = value),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _card,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Cartão',
                prefixIcon: Icon(Icons.credit_card_outlined),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: _cards.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => setState(() => _card = value ?? 'Todos'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryChart() {
    final totals = _categoryTotals;
    if (_categoryTotalsAll.isEmpty) {
      return const _EmptyState(
        icon: Icons.pie_chart_outline,
        message: 'Não há despesas para os filtros selecionados.',
      );
    }

    final entries = totals.entries.toList();
    final total = entries.fold<double>(0, (sum, entry) => sum + entry.value);
    final sections = <PieChartSectionData>[];

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final selected = i == _touchedPieIndex;
      final percent = total > 0 ? entry.value / total * 100 : 0;
      sections.add(PieChartSectionData(
        value: entry.value,
        color: _palette[i % _palette.length],
        radius: selected ? 78 : 66,
        title: percent >= 7 ? '${percent.toStringAsFixed(0)}%' : '',
        titleStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ));
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            SizedBox(
              height: 230,
              child: entries.isEmpty
                  ? const Center(
                      child: Text('Todas as categorias estão ocultas. Use o ícone de olho para incluir alguma.'),
                    )
                  : PieChart(
                      PieChartData(
                        sections: sections,
                        centerSpaceRadius: 48,
                        sectionsSpace: 3,
                        borderData: FlBorderData(show: false),
                        pieTouchData: PieTouchData(
                          touchCallback: (event, response) {
                            final index = response?.touchedSection?.touchedSectionIndex;
                            if (index != null && index >= 0 && index < entries.length) {
                              setState(() => _touchedPieIndex = index);
                            } else if (_touchedPieIndex != -1) {
                              setState(() => _touchedPieIndex = -1);
                            }
                          },
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            ...List.generate(_categoryTotalsAll.length, (index) {
              final entry = _categoryTotalsAll[index];
              final visibleIndex = entries.indexWhere((item) => item.key == entry.key);
              final isVisible = visibleIndex >= 0;
              final color = _palette[
                  (isVisible ? visibleIndex : index) % _palette.length];
              final percent = total > 0 && isVisible
                  ? entry.value / total * 100
                  : 0.0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openCategory(entry.key),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: isVisible ? color : Theme.of(context).colorScheme.outlineVariant,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(entry.key, style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: isVisible ? null : Theme.of(context).colorScheme.onSurfaceVariant,
                                      decoration: isVisible ? null : TextDecoration.lineThrough,
                                    )),
                                    Text(
                                      isVisible
                                          ? '${percent.toStringAsFixed(1)}% do total visível'
                                          : 'Categoria retirada do gráfico',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (isVisible)
                                Text(_currency.format(entry.value), style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                )),
                              const SizedBox(width: 6),
                              const Icon(Icons.chevron_right, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: isVisible ? 'Retirar do gráfico' : 'Incluir no gráfico',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() {
                          if (isVisible) {
                            _hiddenCategories.add(entry.key);
                          } else {
                            _hiddenCategories.remove(entry.key);
                          }
                          _touchedPieIndex = -1;
                        });
                      },
                      icon: Icon(
                        isVisible ? Icons.visibility : Icons.visibility_off,
                        color: isVisible
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 4),
            Text(
              'Toque em uma categoria para ver todos os lançamentos.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _recentRecords() {
    final records = _filteredItems.take(5).toList();
    if (records.isEmpty) {
      return const _EmptyState(
        icon: Icons.receipt_long_outlined,
        message: 'Nenhum lançamento encontrado.',
      );
    }
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          for (var i = 0; i < records.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            _RecordTile(
              item: records[i],
              amount: _amount(records[i]),
              date: _dateOf(records[i]),
              currency: _currency,
              dateFormat: _dateTimeFormat,
              category: _categoryOf(records[i]),
              isIncome: _isIncome(records[i]),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredItems;
    final incomes = _sum(filtered, income: true);
    final expenses = _sum(filtered, income: false);
    final balance = incomes - expenses;
    final count = filtered.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gráficos e estatísticas'),
        actions: [
          IconButton(
            tooltip: 'Atualizar dados',
            onPressed: () {
              setState(() {
                if (widget.items == null) _loadFromBox();
              });
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: filtered.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _filters(),
                  const SizedBox(height: 28),
                  const _EmptyState(
                    icon: Icons.analytics_outlined,
                    message: 'Nenhum registro corresponde aos filtros selecionados.',
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  _filters(),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _metricCard(
                          label: 'Receitas',
                          value: incomes,
                          icon: Icons.south_west_rounded,
                          color: const Color(0xFF25A879),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _metricCard(
                          label: 'Despesas',
                          value: expenses,
                          icon: Icons.north_east_rounded,
                          color: const Color(0xFFE76F7A),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _metricCard(
                          label: 'Saldo do período',
                          value: balance,
                          icon: Icons.account_balance_wallet_outlined,
                          color: balance >= 0
                              ? const Color(0xFF4F8EF7)
                              : const Color(0xFFE76F7A),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _metricCard(
                          label: 'Lançamentos',
                          value: count.toDouble(),
                          icon: Icons.receipt_long_outlined,
                          color: const Color(0xFF9B72CF),
                          footnote: 'registros encontrados',
                          valueText: count.toString(),
                        ),
                      ),
                    ],
                  ),
                  _sectionTitle(
                    'Despesas por categoria',
                    subtitle: 'Distribuição dos gastos no recorte selecionado',
                  ),
                  _categoryChart(),
                  _sectionTitle(
                    'Lançamentos recentes',
                    subtitle: 'Os cinco registros mais recentes dos filtros atuais',
                  ),
                  _recentRecords(),
                ],
              ),
      ),
    );
  }
}

class _CategoryRecordsScreen extends StatelessWidget {
  final String category;
  final List<Map<String, dynamic>> records;
  final NumberFormat currency;
  final DateFormat dateFormat;
  final double Function(Map<String, dynamic>) amountOf;
  final DateTime? Function(Map<String, dynamic>) dateOf;

  const _CategoryRecordsScreen({
    required this.category,
    required this.records,
    required this.currency,
    required this.dateFormat,
    required this.amountOf,
    required this.dateOf,
  });

  @override
  Widget build(BuildContext context) {
    final total = records.fold<double>(0, (sum, item) => sum + amountOf(item));
    return Scaffold(
      appBar: AppBar(title: Text(category)),
      body: records.isEmpty
          ? const _EmptyState(
              icon: Icons.receipt_long_outlined,
              message: 'Não há lançamentos nesta categoria para o filtro atual.',
            )
          : Column(
              children: [
                Card(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  elevation: 0,
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(Icons.summarize_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Total da categoria'),
                              Text(currency.format(total), style: Theme.of(context)
                                  .textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  )),
                            ],
                          ),
                        ),
                        Text('${records.length} registros'),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: records.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = records[index];
                      return _RecordTile(
                        item: item,
                        amount: amountOf(item),
                        date: dateOf(item),
                        currency: currency,
                        dateFormat: dateFormat,
                        category: category,
                        isIncome: false,
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final double amount;
  final DateTime? date;
  final NumberFormat currency;
  final DateFormat dateFormat;
  final String category;
  final bool isIncome;

  const _RecordTile({
    required this.item,
    required this.amount,
    required this.date,
    required this.currency,
    required this.dateFormat,
    required this.category,
    required this.isIncome,
  });

  @override
  Widget build(BuildContext context) {
    final title = (item['title'] ??
            item['description'] ??
            item['descricao'] ??
            category)
        .toString();
    return Card(
      elevation: 0,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: (isIncome ? Colors.green : Colors.red).withOpacity(0.12),
          child: Icon(
            isIncome ? Icons.south_west : Icons.north_east,
            color: isIncome ? Colors.green : Colors.red,
          ),
        ),
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(date == null ? category : dateFormat.format(date!)),
        trailing: Text(
          currency.format(amount),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: isIncome ? Colors.green : null,
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;

  const _EmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Column(
        children: [
          Icon(icon, size: 42, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
