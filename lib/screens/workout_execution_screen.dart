import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

class WorkoutExecutionScreen extends StatefulWidget {
  const WorkoutExecutionScreen({
    super.key,
    required this.sessionKey,
  });

  final String sessionKey;

  @override
  State<WorkoutExecutionScreen> createState() => _WorkoutExecutionScreenState();
}

class _WorkoutExecutionScreenState extends State<WorkoutExecutionScreen> {
  final Box _sessionsBox = Hive.box('workout_sessions');
  Map<String, dynamic> _session = {};
  Timer? _elapsedTimer;
  Timer? _restTimer;
  int _elapsedSeconds = 0;
  int? _restRemaining;
  bool _loading = true;
  bool _saving = false;

  List<Map<String, dynamic>> get _exercises =>
      (_session['exercises'] as List? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  void _loadSession() {
    final raw = _sessionsBox.get(widget.sessionKey);
    if (raw is! Map) {
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível localizar esta execução.')),
        );
        Navigator.of(context).pop();
      });
      return;
    }

    _session = Map<String, dynamic>.from(raw);
    _updateElapsed();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _updateElapsed();
      setState(() {});
    });
    _loading = false;
  }

  void _updateElapsed() {
    final startedAt = DateTime.tryParse(_session['startedAt']?.toString() ?? '');
    if (startedAt == null) return;
    final endedAt = _session['finishedAt'] == null
        ? DateTime.now()
        : DateTime.tryParse(_session['finishedAt'].toString()) ?? DateTime.now();
    _elapsedSeconds = endedAt.difference(startedAt).inSeconds.clamp(0, 864000).toInt();
  }

  String _formatDuration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainder = seconds % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${remainder.toString().padLeft(2, '0')}';
  }

  Future<void> _persist() async {
    _session['updatedAt'] = DateTime.now().toIso8601String();
    await _sessionsBox.put(widget.sessionKey, Map<String, dynamic>.from(_session));
  }

  Future<void> _updateSet({
    required int exerciseIndex,
    required int setIndex,
    int? repetitions,
    double? weight,
    bool? completed,
  }) async {
    final exercises = _exercises;
    if (exerciseIndex >= exercises.length) return;
    final exercise = exercises[exerciseIndex];
    final sets = (exercise['setsData'] as List? ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    if (setIndex >= sets.length) return;

    final set = sets[setIndex];
    if (repetitions != null) set['repetitions'] = repetitions;
    if (weight != null) set['weight'] = weight;
    if (completed != null) {
      set['completed'] = completed;
      set['completedAt'] =
          completed ? DateTime.now().toIso8601String() : null;
    }

    sets[setIndex] = set;
    exercise['setsData'] = sets;
    exercises[exerciseIndex] = exercise;
    _session['exercises'] = exercises;
    await _persist();

    if (completed == true) {
      final rest = (exercise['restSeconds'] as num?)?.toInt() ?? 0;
      if (rest > 0) _startRest(rest);
    }
  }

  void _startRest(int seconds) {
    _restTimer?.cancel();
    setState(() => _restRemaining = seconds);
    _restTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if ((_restRemaining ?? 0) <= 1) {
        timer.cancel();
        setState(() => _restRemaining = 0);
      } else {
        setState(() => _restRemaining = (_restRemaining ?? 1) - 1);
      }
    });
  }

  void _skipRest() {
    _restTimer?.cancel();
    setState(() => _restRemaining = null);
  }

  int get _completedSets {
    var count = 0;
    for (final exercise in _exercises) {
      for (final raw in (exercise['setsData'] as List? ?? [])) {
        if (raw is Map && raw['completed'] == true) count++;
      }
    }
    return count;
  }

  int get _totalSets => _exercises.fold<int>(
        0,
        (total, exercise) =>
            total + ((exercise['setsData'] as List?)?.length ?? 0),
      );

  Future<void> _finishWorkout() async {
    if (_saving) return;
    final shouldFinish = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Finalizar treino?'),
        content: Text(
          'Você concluiu $_completedSets de $_totalSets séries. '
          'A execução será salva no histórico.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Continuar treino'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Finalizar'),
          ),
        ],
      ),
    );
    if (shouldFinish != true || !mounted) return;

    setState(() => _saving = true);
    _restTimer?.cancel();
    _session['status'] = 'completed';
    _session['finishedAt'] = DateTime.now().toIso8601String();
    _updateElapsed();
    _session['durationSeconds'] = _elapsedSeconds;
    _session['completedSets'] = _completedSets;
    _session['totalSets'] = _totalSets;

    var totalVolume = 0.0;
    for (final exercise in _exercises) {
      for (final raw in (exercise['setsData'] as List? ?? [])) {
        if (raw is Map && raw['completed'] == true) {
          final reps = (raw['repetitions'] as num?)?.toInt() ?? 0;
          final weight = (raw['weight'] as num?)?.toDouble() ?? 0;
          totalVolume += reps * weight;
        }
      }
    }
    _session['volumeKg'] = totalVolume;
    await _persist();

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _restTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final exercises = _exercises;
    final planName = _session['planName']?.toString() ?? 'Treino';

    return Scaffold(
      appBar: AppBar(
        title: Text(planName),
        actions: [
          IconButton(
            tooltip: 'Finalizar treino',
            onPressed: _saving ? null : _finishWorkout,
            icon: const Icon(Icons.flag_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Column(
              children: [
                Text(
                  _formatDuration(_elapsedSeconds),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [],
                      ),
                ),
                const Text('TEMPO DE TREINO'),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.check_circle_outline, size: 18),
                    const SizedBox(width: 6),
                    Text('$_completedSets / $_totalSets séries concluídas'),
                  ],
                ),
              ],
            ),
          ),
          if (_restRemaining != null)
            Material(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.timer_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _restRemaining == 0
                            ? 'Descanso concluído'
                            : 'Descanso: ${_formatDuration(_restRemaining!)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(onPressed: _skipRest, child: const Text('Pular')),
                  ],
                ),
              ),
            ),
          Expanded(
            child: exercises.isEmpty
                ? const Center(child: Text('Esta execução não possui exercícios.'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    itemCount: exercises.length,
                    itemBuilder: (context, exerciseIndex) {
                      final exercise = exercises[exerciseIndex];
                      final sets = (exercise['setsData'] as List? ?? [])
                          .whereType<Map>()
                          .map((item) => Map<String, dynamic>.from(item))
                          .toList();
                      final equipment = exercise['equipment']?.toString() ?? '';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        clipBehavior: Clip.antiAlias,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(child: Text('${exerciseIndex + 1}')),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          exercise['name']?.toString() ?? 'Exercício',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        if (equipment.isNotEmpty)
                                          Text(
                                            equipment,
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text('${sets.where((item) => item['completed'] == true).length}/${sets.length}'),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: const [
                                  SizedBox(width: 42, child: Text('Série')),
                                  Expanded(child: Text('Reps')),
                                  SizedBox(width: 12),
                                  Expanded(child: Text('Carga (kg)')),
                                  SizedBox(width: 42, child: Text('OK')),
                                ],
                              ),
                              const Divider(height: 16),
                              ...List.generate(sets.length, (setIndex) {
                                final set = sets[setIndex];
                                final completed = set['completed'] == true;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 42,
                                        child: Text(
                                          '${set['setNumber'] ?? setIndex + 1}',
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      Expanded(
                                        child: TextFormField(
                                          key: ValueKey('reps-$exerciseIndex-$setIndex'),
                                          initialValue: (set['repetitions'] ?? 0).toString(),
                                          keyboardType: TextInputType.number,
                                          textAlign: TextAlign.center,
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (value) {
                                            final parsed = int.tryParse(value);
                                            if (parsed != null && parsed >= 0) {
                                              _updateSet(
                                                exerciseIndex: exerciseIndex,
                                                setIndex: setIndex,
                                                repetitions: parsed,
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextFormField(
                                          key: ValueKey('weight-$exerciseIndex-$setIndex'),
                                          initialValue: (set['weight'] ?? 0).toString().replaceAll('.', ','),
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          textAlign: TextAlign.center,
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (value) {
                                            final parsed = double.tryParse(value.replaceAll(',', '.'));
                                            if (parsed != null && parsed >= 0) {
                                              _updateSet(
                                                exerciseIndex: exerciseIndex,
                                                setIndex: setIndex,
                                                weight: parsed,
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                      SizedBox(
                                        width: 42,
                                        child: Checkbox(
                                          value: completed,
                                          onChanged: (value) {
                                            _updateSet(
                                              exerciseIndex: exerciseIndex,
                                              setIndex: setIndex,
                                              completed: value ?? false,
                                            );
                                            setState(() {});
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                              const SizedBox(height: 4),
                              Text(
                                'Meta da ficha: ${exercise['repetitions'] ?? 10} reps • '
                                '${(exercise['weight'] as num?)?.toStringAsFixed(1) ?? '0.0'} kg • '
                                '${exercise['restSeconds'] ?? 60}s de descanso',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _finishWorkout,
                  icon: const Icon(Icons.flag),
                  label: const Text('Finalizar treino'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
