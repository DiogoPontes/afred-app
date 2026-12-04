// lib/screens/routine_screen.dart
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Acesso às boxes do módulo Rotinas.
///
/// actions: { name: String, color: int }
/// items:   { weekday: 1..7, start: 'HH:mm', end: 'HH:mm' | '',
///            actionKey: dynamic, doneDates: List<String> (yyyy-MM-dd) }
class RoutineStore {
  static const String actionsBoxName = 'alfred_routine_actions';
  static const String itemsBoxName = 'alfred_routine_items';

  static Future<void> open() async {
    if (!Hive.isBoxOpen(actionsBoxName)) {
      await Hive.openBox(actionsBoxName);
    }
    if (!Hive.isBoxOpen(itemsBoxName)) {
      await Hive.openBox(itemsBoxName);
    }
  }

  static bool get isOpen =>
      Hive.isBoxOpen(actionsBoxName) && Hive.isBoxOpen(itemsBoxName);

  static Box get actions => Hive.box(actionsBoxName);
  static Box get items => Hive.box(itemsBoxName);

  static String dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime mondayOf(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  static List<String> doneDatesOf(Map item) {
    final raw = item['doneDates'];
    if (raw is List) return raw.map((e) => e.toString()).toList();
    return <String>[];
  }

  /// Quantidade de horários e de concluídos para uma data (usado na Home).
  static ({int total, int done}) summaryForDate(DateTime date) {
    if (!isOpen) return (total: 0, done: 0);
    final key = dateKey(date);
    int total = 0;
    int done = 0;
    for (final k in items.keys) {
      final raw = items.get(k);
      if (raw is! Map) continue;
      if (raw['weekday'] != date.weekday) continue;
      total++;
      if (doneDatesOf(raw).contains(key)) done++;
    }
    return (total: total, done: done);
  }
}

const List<Color> kRoutinePalette = [
  Color(0xFF3465A4),
  Color(0xFF2E7D32),
  Color(0xFFEF6C00),
  Color(0xFFC62828),
  Color(0xFF8E24AA),
  Color(0xFF00897B),
  Color(0xFFF9A825),
  Color(0xFF6D4C41),
  Color(0xFF546E7A),
  Color(0xFFD81B60),
];

const List<String> _kDayShort = [
  'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'
];

String _fmtTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

TimeOfDay? _parseTime(String? s) {
  if (s == null || s.isEmpty) return null;
  final p = s.split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return TimeOfDay(hour: h, minute: m);
}

int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

/// Diálogo para criar/editar uma ação reutilizável.
/// Retorna a chave da ação criada/editada, ou null se cancelado.
Future<dynamic> showRoutineActionDialog(
  BuildContext context, {
  dynamic existingKey,
}) async {
  await RoutineStore.open();
  final box = RoutineStore.actions;
  final existing = existingKey != null ? box.get(existingKey) : null;

  final nameCtrl = TextEditingController(
    text: existing is Map ? (existing['name']?.toString() ?? '') : '',
  );
  int color = existing is Map && existing['color'] is int
      ? existing['color'] as int
      : kRoutinePalette.first.value;

  final result = await showDialog<dynamic>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialog) => AlertDialog(
        title: Text(existingKey == null ? 'Nova ação' : 'Editar ação'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nome da ação',
                  hintText: 'Ex: Concurso, Inglês, Academia',
                ),
              ),
              const SizedBox(height: 16),
              const Text('Cor',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in kRoutinePalette)
                    GestureDetector(
                      onTap: () => setStateDialog(() => color = c.value),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == c.value
                                ? Colors.white
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: color == c.value
                            ? const Icon(Icons.check,
                                size: 16, color: Colors.white)
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;

              // Evita duplicar nomes (ignora a própria ação em edição).
              final duplicated = box.keys.any((k) {
                if (k == existingKey) return false;
                final raw = box.get(k);
                return raw is Map &&
                    (raw['name']?.toString().toLowerCase() ==
                        name.toLowerCase());
              });
              if (duplicated) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Já existe uma ação com esse nome')),
                );
                return;
              }

              final data = {'name': name, 'color': color};
              dynamic key = existingKey;
              if (existingKey != null) {
                await box.put(existingKey, data);
              } else {
                key = await box.add(data);
              }
              if (ctx.mounted) Navigator.pop(ctx, key);
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  );

  nameCtrl.dispose();
  return result;
}

class RoutineScreen extends StatefulWidget {
  const RoutineScreen({Key? key}) : super(key: key);

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  DateTime _weekStart = RoutineStore.mondayOf(DateTime.now());
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 7,
      vsync: this,
      initialIndex: DateTime.now().weekday - 1,
    );
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) setState(() {});
    });
    RoutineStore.open().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  DateTime _dateOfWeekday(int weekday) =>
      _weekStart.add(Duration(days: weekday - 1));

  String _two(int n) => n.toString().padLeft(2, '0');

  String get _weekLabel {
    final end = _weekStart.add(const Duration(days: 6));
    return '${_two(_weekStart.day)}/${_two(_weekStart.month)} – '
        '${_two(end.day)}/${_two(end.month)}';
  }

  bool get _isCurrentWeek =>
      _weekStart == RoutineStore.mondayOf(DateTime.now());

  void _changeWeek(int delta) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: 7 * delta));
    });
  }

  // ── Dados ──

  List<MapEntry<dynamic, Map>> _itemsOfDay(int weekday) {
    final box = RoutineStore.items;
    final list = <MapEntry<dynamic, Map>>[];
    for (final k in box.keys) {
      final raw = box.get(k);
      if (raw is Map && raw['weekday'] == weekday) {
        list.add(MapEntry(k, raw));
      }
    }
    list.sort((a, b) {
      final ta = _parseTime(a.value['start']?.toString());
      final tb = _parseTime(b.value['start']?.toString());
      return (ta == null ? 0 : _minutes(ta))
          .compareTo(tb == null ? 0 : _minutes(tb));
    });
    return list;
  }

  Map? _actionOf(dynamic key) {
    final raw = RoutineStore.actions.get(key);
    return raw is Map ? raw : null;
  }

  Future<void> _toggleDone(dynamic key, Map item, DateTime date) async {
    final dk = RoutineStore.dateKey(date);
    final done = RoutineStore.doneDatesOf(item);
    if (done.contains(dk)) {
      done.remove(dk);
    } else {
      done.add(dk);
    }
    final updated = Map<String, dynamic>.from(item);
    updated['doneDates'] = done;
    await RoutineStore.items.put(key, updated);
  }

  Future<void> _confirmDelete(dynamic key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover horário?'),
        content: const Text('Este horário será removido da rotina.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remover', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok == true) await RoutineStore.items.delete(key);
  }

  // ── Formulário de horário ──

  Future<void> _openItemForm({dynamic itemKey, required int weekday}) async {
    final isEdit = itemKey != null;
    final existing = isEdit ? RoutineStore.items.get(itemKey) : null;

    final selectedDays = <int>{
      if (existing is Map && existing['weekday'] is int)
        existing['weekday'] as int
      else
        weekday,
    };
    TimeOfDay? start =
        existing is Map ? _parseTime(existing['start']?.toString()) : null;
    TimeOfDay? end =
        existing is Map ? _parseTime(existing['end']?.toString()) : null;
    dynamic actionKey = existing is Map ? existing['actionKey'] : null;
    if (actionKey != null && RoutineStore.actions.get(actionKey) == null) {
      actionKey = null;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final actionKeys = RoutineStore.actions.keys.toList()
            ..sort((a, b) {
              final na = (_actionOf(a)?['name'] ?? '').toString().toLowerCase();
              final nb = (_actionOf(b)?['name'] ?? '').toString().toLowerCase();
              return na.compareTo(nb);
            });

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Text(
                      isEdit ? 'Editar horário' : 'Novo horário',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Dias
                  Text(isEdit ? 'Dia' : 'Dias da semana',
                      style:
                          const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (int d = 1; d <= 7; d++)
                        FilterChip(
                          label: Text(_kDayShort[d - 1]),
                          selected: selectedDays.contains(d),
                          onSelected: (sel) => setSheet(() {
                            if (isEdit) {
                              selectedDays
                                ..clear()
                                ..add(d);
                            } else if (sel) {
                              selectedDays.add(d);
                            } else if (selectedDays.length > 1) {
                              selectedDays.remove(d);
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Horários
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.schedule),
                          label: Text(start == null
                              ? 'Início'
                              : 'Início ${_fmtTime(start!)}'),
                          onPressed: () async {
                            final t = await showTimePicker(
                              context: ctx,
                              initialTime:
                                  start ?? const TimeOfDay(hour: 7, minute: 0),
                            );
                            if (t != null) setSheet(() => start = t);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.schedule_outlined),
                          label: Text(end == null
                              ? 'Fim (opcional)'
                              : 'Fim ${_fmtTime(end!)}'),
                          onPressed: () async {
                            final base = end ?? start;
                            final t = await showTimePicker(
                              context: ctx,
                              initialTime: base ??
                                  const TimeOfDay(hour: 8, minute: 0),
                            );
                            if (t != null) setSheet(() => end = t);
                          },
                        ),
                      ),
                      if (end != null)
                        IconButton(
                          tooltip: 'Remover fim',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setSheet(() => end = null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Ação
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<dynamic>(
                          value: actionKey,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'O que vou fazer',
                          ),
                          items: [
                            for (final k in actionKeys)
                              DropdownMenuItem<dynamic>(
                                value: k,
                                child: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: Color(
                                            (_actionOf(k)?['color'] as int?) ??
                                                kRoutinePalette.first.value),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        '${_actionOf(k)?['name'] ?? ''}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: (v) => setSheet(() => actionKey = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Nova ação',
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () async {
                          final k = await showRoutineActionDialog(ctx);
                          if (k != null) setSheet(() => actionKey = k);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.check),
                      label: Text(isEdit ? 'Salvar alterações' : 'Adicionar'),
                      onPressed: () async {
                        if (start == null) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                                content: Text('Informe o horário de início')),
                          );
                          return;
                        }
                        if (end != null && _minutes(end!) <= _minutes(start!)) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'O fim precisa ser depois do início')),
                          );
                          return;
                        }
                        if (actionKey == null) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Escolha ou crie uma ação')),
                          );
                          return;
                        }

                        if (isEdit) {
                          final old = Map<String, dynamic>.from(existing as Map);
                          old['weekday'] = selectedDays.first;
                          old['start'] = _fmtTime(start!);
                          old['end'] = end == null ? '' : _fmtTime(end!);
                          old['actionKey'] = actionKey;
                          await RoutineStore.items.put(itemKey, old);
                        } else {
                          for (final d in selectedDays) {
                            await RoutineStore.items.add({
                              'weekday': d,
                              'start': _fmtTime(start!),
                              'end': end == null ? '' : _fmtTime(end!),
                              'actionKey': actionKey,
                              'doneDates': <String>[],
                            });
                          }
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── UI ──

  Widget _dayList(int weekday) {
    final date = _dateOfWeekday(weekday);
    final dk = RoutineStore.dateKey(date);

    return ValueListenableBuilder(
      valueListenable: RoutineStore.items.listenable(),
      builder: (context, _, __) {
        return ValueListenableBuilder(
          valueListenable: RoutineStore.actions.listenable(),
          builder: (context, _, __) {
            final entries = _itemsOfDay(weekday);

            if (entries.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_repeat,
                        size: 56, color: Colors.grey[400]),
                    const SizedBox(height: 12),
                    const Text('Nenhum horário neste dia',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text('Toque em + para montar a rotina.',
                        style:
                            TextStyle(color: Colors.grey[600], fontSize: 13)),
                  ],
                ),
              );
            }

            final doneCount = entries
                .where((e) => RoutineStore.doneDatesOf(e.value).contains(dk))
                .length;

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$doneCount de ${entries.length} concluídos',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final key = entries[i].key;
                      final item = entries[i].value;
                      final action = _actionOf(item['actionKey']);
                      final name = action?['name']?.toString() ?? 'Ação removida';
                      final color = Color(
                        (action?['color'] as int?) ??
                            Colors.grey.value,
                      );
                      final start = item['start']?.toString() ?? '';
                      final end = item['end']?.toString() ?? '';
                      final isDone =
                          RoutineStore.doneDatesOf(item).contains(dk);

                      return Material(
                        color: color.withOpacity(isDone ? 0.06 : 0.14),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () =>
                              _openItemForm(itemKey: key, weekday: weekday),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border(
                                left: BorderSide(color: color, width: 5),
                              ),
                            ),
                            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 92,
                                  child: Text(
                                    end.isEmpty ? start : '$start–$end',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey[500],
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      decoration: isDone
                                          ? TextDecoration.lineThrough
                                          : TextDecoration.none,
                                      color: isDone ? Colors.grey : null,
                                    ),
                                  ),
                                ),
                                Checkbox(
                                  value: isDone,
                                  activeColor: color,
                                  onChanged: (_) =>
                                      _toggleDone(key, item, date),
                                ),
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert, size: 20),
                                  onSelected: (v) {
                                    if (v == 'edit') {
                                      _openItemForm(
                                          itemKey: key, weekday: weekday);
                                    } else if (v == 'delete') {
                                      _confirmDelete(key);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'edit', child: Text('Editar')),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Remover',
                                          style:
                                              TextStyle(color: Colors.red)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rotinas'),
        actions: [
          IconButton(
            tooltip: 'Gerenciar ações',
            icon: const Icon(Icons.list_alt),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const RoutineActionsScreen()),
              );
              if (mounted) setState(() {});
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: [
            for (int d = 1; d <= 7; d++)
              Tab(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_kDayShort[d - 1]),
                    Text(
                      '${_two(_dateOfWeekday(d).day)}/${_two(_dateOfWeekday(d).month)}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: _dateOfWeekday(d) == today
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: _ready
          ? FloatingActionButton(
              onPressed: () => _openItemForm(weekday: _tabs.index + 1),
              child: const Icon(Icons.add),
            )
          : null,
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => _changeWeek(-1),
                    ),
                    TextButton(
                      onPressed: _isCurrentWeek
                          ? null
                          : () => setState(() => _weekStart =
                              RoutineStore.mondayOf(DateTime.now())),
                      child: Text(
                        _isCurrentWeek
                            ? 'Esta semana • $_weekLabel'
                            : '$_weekLabel (voltar para hoje)',
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => _changeWeek(1),
                    ),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      for (int d = 1; d <= 7; d++) _dayList(d),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Lista das ações reutilizáveis (criar, editar, remover).
class RoutineActionsScreen extends StatefulWidget {
  const RoutineActionsScreen({Key? key}) : super(key: key);

  @override
  State<RoutineActionsScreen> createState() => _RoutineActionsScreenState();
}

class _RoutineActionsScreenState extends State<RoutineActionsScreen> {
  bool _ready = RoutineStore.isOpen;

  @override
  void initState() {
    super.initState();
    if (!_ready) {
      RoutineStore.open().then((_) {
        if (mounted) setState(() => _ready = true);
      });
    }
  }

  int _usageCount(dynamic actionKey) {
    int n = 0;
    for (final k in RoutineStore.items.keys) {
      final raw = RoutineStore.items.get(k);
      if (raw is Map && raw['actionKey'] == actionKey) n++;
    }
    return n;
  }

  Future<void> _delete(dynamic key) async {
    final usage = _usageCount(key);
    if (usage > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Esta ação está em $usage horário(s). Remova-os antes de excluir a ação.',
          ),
        ),
      );
      return;
    }
    await RoutineStore.actions.delete(key);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ações')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showRoutineActionDialog(context),
        child: const Icon(Icons.add),
      ),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : ValueListenableBuilder(
              valueListenable: RoutineStore.actions.listenable(),
              builder: (context, Box box, _) {
                final keys = box.keys.toList()
                  ..sort((a, b) {
                    final na = ((box.get(a) as Map?)?['name'] ?? '')
                        .toString()
                        .toLowerCase();
                    final nb = ((box.get(b) as Map?)?['name'] ?? '')
                        .toString()
                        .toLowerCase();
                    return na.compareTo(nb);
                  });

                if (keys.isEmpty) {
                  return const Center(
                    child: Text('Nenhuma ação cadastrada.\nToque em + para criar.',
                        textAlign: TextAlign.center),
                  );
                }

                return ListView.separated(
                  itemCount: keys.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final key = keys[i];
                    final a = box.get(key) as Map;
                    final color = Color(
                        (a['color'] as int?) ?? kRoutinePalette.first.value);
                    final usage = _usageCount(key);
                    return ListTile(
                      leading: CircleAvatar(
                          radius: 10, backgroundColor: color),
                      title: Text('${a['name']}'),
                      subtitle: Text(
                        usage == 0
                            ? 'Não usada'
                            : 'Usada em $usage horário(s)',
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: Colors.grey[600],
                        ),
                      ),
                      onTap: () =>
                          showRoutineActionDialog(context, existingKey: key),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red),
                        onPressed: () => _delete(key),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}