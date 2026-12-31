import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'exercise_library_screen.dart';
import 'workout_execution_screen.dart';

class WorkoutPlanScreen extends StatefulWidget {
  const WorkoutPlanScreen({Key? key}) : super(key: key);
  @override
  State<WorkoutPlanScreen> createState() => _WorkoutPlanScreenState();
}

class _WorkoutPlanScreenState extends State<WorkoutPlanScreen> {
  final Box _plansBox = Hive.box('workout_plans');
  final Box _exerciseBox = Hive.box('workout_exercises');
  final Box _sessionsBox = Hive.box('workout_sessions');

  static const List<String> _allMuscleGroups = [
    'Peito','Costas','Ombro','Bíceps','Tríceps','Antebraço',
    'Abdômen Infra','Abdômen Supra','Abdômen Lateral','Oblíquo',
    'Quadríceps','Posterior de coxa','Glúteo','Panturrilha','Trapézio','Lombar',
  ];
  static const List<String> _weekDays = [
    'Segunda','Terça','Quarta','Quinta','Sexta','Sábado','Domingo',
  ];

  List<Map<String,dynamic>> _getPlans() {
    final out=<Map<String,dynamic>>[];
    for(final key in _plansBox.keys){
      final raw=_plansBox.get(key);
      if(raw is Map){out.add(Map<String,dynamic>.from(raw)..['_key']=key);}
    }
    out.sort((a,b)=>(a['name']??'').toString().compareTo((b['name']??'').toString()));
    return out;
  }

  List<Map<String,dynamic>> _getExercises() {
    final out=<Map<String,dynamic>>[];
    for(final key in _exerciseBox.keys){
      final raw=_exerciseBox.get(key);
      if(raw is Map){out.add(Map<String,dynamic>.from(raw)..['_key']=key);}
    }
    out.sort((a,b)=>(a['name']??'').toString().compareTo((b['name']??'').toString()));
    return out;
  }

  String _daysLabel(List<int> days) {
    if(days.isEmpty)return 'Sem dias definidos';
    return days.map((d)=>_weekDays[d-1].substring(0,3)).join(' • ');
  }

  Future<Map<String,dynamic>?> _configureExercise({Map<String,dynamic>? existing}) async {
    final oldSets = (existing?['setsData'] as List? ?? []).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    final count = ((existing?['sets'] as num?)?.toInt() ?? 3).clamp(1, 30).toInt();
    final rows = oldSets.isNotEmpty
        ? oldSets.map((set) => {'reps': (set['repetitions'] ?? set['targetRepetitions'] ?? 10).toString(), 'weight': (set['weight'] ?? set['targetWeight'] ?? 0).toString().replaceAll('.', ',')}).toList()
        : List.generate(count, (_) => {'reps': (existing?['repetitions'] ?? 10).toString(), 'weight': (existing?['weight'] ?? 0).toString().replaceAll('.', ',')});
    final restCtrl = TextEditingController(text: (existing?['restSeconds'] ?? 60).toString());
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialog) => AlertDialog(
          title: Text(existing == null ? 'Configurar exercício' : 'Editar exercício'),
          content: SizedBox(width: 460, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(existing?['name']?.toString() ?? 'Exercício', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 18),
              Row(children: [
                const Expanded(child: Text('Séries', style: TextStyle(fontWeight: FontWeight.w700))),
                TextButton.icon(onPressed: rows.length >= 30 ? null : () => setDialog(() => rows.add({'reps': '10', 'weight': '0'})), icon: const Icon(Icons.add, size: 18), label: const Text('Adicionar série')),
              ]),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.55), borderRadius: BorderRadius.circular(10)),
                child: Row(children: const [
                  SizedBox(width: 48, child: Text('#', style: TextStyle(fontWeight: FontWeight.w600))),
                  Expanded(child: Text('Repetições', style: TextStyle(fontWeight: FontWeight.w600))),
                  SizedBox(width: 10), Expanded(child: Text('Carga (kg)', style: TextStyle(fontWeight: FontWeight.w600))), SizedBox(width: 36),
                ]),
              ),
              const SizedBox(height: 6),
              ...List.generate(rows.length, (index) {
                final row = rows[index];
                return Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [
                  SizedBox(width: 48, child: Text('Série ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w600))),
                  Expanded(child: TextFormField(key: ValueKey('plan-reps-$index'), initialValue: row['reps'], keyboardType: TextInputType.number, textAlign: TextAlign.center,
                    decoration: const InputDecoration(isDense: true, hintText: '12', border: OutlineInputBorder()), onChanged: (value) => row['reps'] = value)),
                  const SizedBox(width: 10),
                  Expanded(child: TextFormField(key: ValueKey('plan-weight-$index'), initialValue: row['weight'], keyboardType: const TextInputType.numberWithOptions(decimal: true), textAlign: TextAlign.center,
                    decoration: const InputDecoration(isDense: true, hintText: '30', border: OutlineInputBorder()), onChanged: (value) => row['weight'] = value)),
                  SizedBox(width: 36, child: IconButton(tooltip: 'Remover série', visualDensity: VisualDensity.compact,
                    onPressed: rows.length <= 1 ? null : () => setDialog(() => rows.removeAt(index)), icon: const Icon(Icons.remove_circle_outline, size: 19))),
                ]));
              }),
              const SizedBox(height: 12),
              TextField(controller: restCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Descanso entre séries (segundos)', prefixIcon: Icon(Icons.timer_outlined))),
              const SizedBox(height: 8),
              Text('Você pode definir uma meta diferente para cada série. A execução poderá ser ajustada novamente durante o treino.', style: Theme.of(context).textTheme.bodySmall),
            ],
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
            FilledButton(onPressed: () {
              final rest = int.tryParse(restCtrl.text.trim());
              final setsData = <Map<String, dynamic>>[];
              for (var i = 0; i < rows.length; i++) {
                final reps = int.tryParse(rows[i]['reps']!.trim());
                final weight = double.tryParse(rows[i]['weight']!.trim().replaceAll(',', '.'));
                if (reps == null || reps < 1 || reps > 300 || weight == null || weight < 0 || weight > 10000) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Confira as repetições e a carga de cada série.'))); return;
                }
                setsData.add({'setNumber': i + 1, 'repetitions': reps, 'weight': weight});
              }
              if (rest == null || rest < 0 || rest > 3600) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Informe um descanso válido.'))); return;
              }
              Navigator.pop(dialogContext, {'sets': setsData.length, 'repetitions': setsData.first['repetitions'], 'weight': setsData.first['weight'], 'setsData': setsData, 'restSeconds': rest});
            }, child: const Text('Confirmar')),
          ],
        ),
      ),
    );
    restCtrl.dispose();
    return result;
  }

  Future<Map<String, dynamic>?> _editLibraryExercise({Map<String, dynamic>? existing, required List<String> allowedGroups}) async {
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final equipmentCtrl = TextEditingController(text: existing?['equipment']?.toString() ?? '');
    String group = allowedGroups.contains(existing?['muscleGroup']) ? existing!['muscleGroup'].toString() : allowedGroups.first;
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context, isScrollControlled: true, backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(20, 22, 20, MediaQuery.of(sheetContext).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(existing == null ? 'Novo exercício' : 'Editar exercício', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 18),
          TextField(controller: nameCtrl, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Nome do exercício', prefixIcon: Icon(Icons.fitness_center))),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(value: group, isExpanded: true, decoration: const InputDecoration(labelText: 'Grupo muscular', prefixIcon: Icon(Icons.accessibility_new)),
            items: allowedGroups.map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(), onChanged: (value) => setSheet(() => group = value ?? group)),
          const SizedBox(height: 12),
          TextField(controller: equipmentCtrl, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Equipamento (opcional)', prefixIcon: Icon(Icons.handyman_outlined))),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(sheetContext), child: const Text('Cancelar'))),
            const SizedBox(width: 12),
            Expanded(child: FilledButton.icon(onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Informe o nome do exercício.'))); return; }
              Navigator.pop(sheetContext, {
                'id': (existing?['_key'] ?? 'custom_${DateTime.now().microsecondsSinceEpoch}').toString(),
                'name': name, 'muscleGroup': group, 'equipment': equipmentCtrl.text.trim(),
                'isCustom': existing?['isCustom'] ?? true, 'createdAt': existing?['createdAt'] ?? DateTime.now().toIso8601String(),
                'updatedAt': DateTime.now().toIso8601String(),
              });
            }, icon: const Icon(Icons.save_outlined), label: const Text('Salvar'))),
          ]),
        ]),
      )),
    );
    nameCtrl.dispose(); equipmentCtrl.dispose();
    return result;
  }

  Future<void> _addExercise(List<Map<String, dynamic>> selectedExercises, List<String> selectedGroups) async {
    if (selectedGroups.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selecione os grupos musculares antes de adicionar exercícios.'))); return;
    }
    final searchCtrl = TextEditingController();
    Map<String, dynamic>? chosen;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, setDialog) {
      final available = _getExercises().where((exercise) {
        final belongs = selectedGroups.contains(exercise['muscleGroup']);
        final matches = (exercise['name'] ?? '').toString().toLowerCase().contains(searchCtrl.text.trim().toLowerCase());
        return belongs && matches;
      }).toList();
      return AlertDialog(
        title: const Text('Adicionar exercício'),
        content: SizedBox(width: 480, height: 430, child: Column(children: [
          TextField(controller: searchCtrl, onChanged: (_) => setDialog(() {}), decoration: InputDecoration(
            hintText: 'Buscar nos grupos selecionados', prefixIcon: const Icon(Icons.search),
            suffixIcon: searchCtrl.text.isEmpty ? null : IconButton(onPressed: () { searchCtrl.clear(); setDialog(() {}); }, icon: const Icon(Icons.close)))),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 5, runSpacing: 5, children: selectedGroups.map((group) =>
            Chip(label: Text(group, style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact)).toList())),
          const SizedBox(height: 8),
          Expanded(child: available.isEmpty
            ? const Center(child: Text('Nenhum exercício encontrado nesses grupos.', textAlign: TextAlign.center))
            : ListView.separated(itemCount: available.length, separatorBuilder: (_, __) => const Divider(height: 1), itemBuilder: (context, index) {
                final exercise = available[index];
                final alreadyAdded = selectedExercises.any((item) => item['exerciseId'] == exercise['_key']);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Icon(alreadyAdded ? Icons.check : Icons.fitness_center, size: 19)),
                  title: Text(exercise['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text([
                    exercise['muscleGroup']?.toString() ?? '',
                    if ((exercise['equipment'] ?? '').toString().isNotEmpty) exercise['equipment'].toString(),
                    if (alreadyAdded) 'Já está na ficha',
                  ].join(' • ')),
                  onTap: alreadyAdded ? null : () { chosen = exercise; Navigator.pop(dialogContext); },
                  trailing: IconButton(tooltip: 'Editar exercício', icon: const Icon(Icons.edit_outlined), onPressed: () async {
                    final updated = await _editLibraryExercise(existing: exercise, allowedGroups: selectedGroups);
                    if (updated == null) return;
                    await _exerciseBox.put(exercise['_key'], updated);
                    for (var i = 0; i < selectedExercises.length; i++) {
                      if (selectedExercises[i]['exerciseId'] == exercise['_key']) {
                        selectedExercises[i] = {
                          ...selectedExercises[i],
                          'name': updated['name'],
                          'muscleGroup': updated['muscleGroup'],
                          'equipment': updated['equipment'],
                        };
                      }
                    }
                    setDialog(() {});
                  }),
                );
              })),
        ])),
        actions: [
          TextButton.icon(onPressed: () async {
            final created = await _editLibraryExercise(allowedGroups: selectedGroups);
            if (created == null) return;
            final key = created['id']; await _exerciseBox.put(key, created); chosen = {...created, '_key': key};
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          }, icon: const Icon(Icons.add), label: const Text('Criar exercício')),
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Fechar')),
        ],
      );
    }));
    searchCtrl.dispose();
    if (!mounted || chosen == null) return;
    final config = await _configureExercise(existing: chosen);
    if (config == null) return;
    selectedExercises.add({'exerciseId': chosen!['_key'], 'name': chosen!['name']?.toString() ?? '',
      'muscleGroup': chosen!['muscleGroup']?.toString() ?? '', 'equipment': chosen!['equipment']?.toString() ?? '', ...config});
    if (mounted) setState(() {});
  }

  Future<void> _editExerciseConfig(List<Map<String,dynamic>> exercises,int index) async {
    final config=await _configureExercise(existing:exercises[index]);
    if(config!=null&&mounted){
      exercises[index]={...exercises[index],...config};
      setState((){});
    }
  }

  Future<void> _showAddOrEdit({Map<String,dynamic>? existing}) async {
    final nameCtrl=TextEditingController(text:existing?['name'] as String? ?? '');
    final selectedGroups=List<String>.from(existing?['muscleGroups'] as List? ?? []);
    final selectedDays=List<int>.from(existing?['weekdays'] as List? ?? []);
    final exercises=(existing?['exercises'] as List? ?? [])
        .whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList();

    await showModalBottomSheet(
      context:context,isScrollControlled:true,
      shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(18))),
      builder:(sheetContext)=>StatefulBuilder(
        builder:(sheetContext,setModal)=>Padding(
          padding:EdgeInsets.only(bottom:MediaQuery.of(sheetContext).viewInsets.bottom),
          child:FractionallySizedBox(
            heightFactor:0.92,
            child:Column(children:[
              Padding(
                padding:const EdgeInsets.fromLTRB(20,16,12,8),
                child:Row(children:[
                  Expanded(child:Text(existing==null?'Nova ficha de treino':'Editar ficha',style:Theme.of(context).textTheme.titleLarge)),
                  IconButton(onPressed:()=>Navigator.pop(sheetContext),icon:const Icon(Icons.close)),
                ]),
              ),
              Expanded(child:ListView(
                padding:const EdgeInsets.fromLTRB(16,8,16,16),
                children:[
                  TextField(controller:nameCtrl,textCapitalization:TextCapitalization.sentences,decoration:const InputDecoration(labelText:'Nome da ficha',hintText:'Ex.: Treino A - Peito e Tríceps',prefixIcon:Icon(Icons.edit_note))),
                  const SizedBox(height:20),
                  const Text('Grupos musculares',style:TextStyle(fontWeight:FontWeight.w600)),
                  const SizedBox(height:8),
                  Wrap(spacing:7,runSpacing:5,children:_allMuscleGroups.map((group)=>FilterChip(
                    label:Text(group),selected:selectedGroups.contains(group),
                    onSelected:(value)=>setModal((){
                      if(value){selectedGroups.add(group);}else{selectedGroups.remove(group);}
                    }),
                  )).toList()),
                  const SizedBox(height:20),
                  const Text('Dias da semana',style:TextStyle(fontWeight:FontWeight.w600)),
                  const SizedBox(height:4),
                  Text('Selecione os dias em que esta ficha está planejada.',style:Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height:8),
                  Wrap(spacing:7,runSpacing:5,children:List.generate(7,(index){
                    final day=index+1;
                    return FilterChip(
                      label:Text(_weekDays[index]),selected:selectedDays.contains(day),
                      onSelected:(value)=>setModal((){
                        if(value){selectedDays.add(day);}else{selectedDays.remove(day);}
                        selectedDays.sort();
                      }),
                    );
                  })),
                  const SizedBox(height:20),
                  Row(children:[
                    const Expanded(child:Text('Exercícios da ficha',style:TextStyle(fontWeight:FontWeight.w600))),
                    TextButton.icon(onPressed:()async{
                      await _addExercise(exercises, selectedGroups);
                      setModal((){});
                    },icon:const Icon(Icons.add),label:const Text('Adicionar')),
                  ]),
                  if(exercises.isEmpty)
                    Container(
                      padding:const EdgeInsets.all(16),
                      decoration:BoxDecoration(color:Theme.of(context).colorScheme.primaryContainer.withOpacity(0.18),borderRadius:BorderRadius.circular(12)),
                      child:const Text('Adicione exercícios da biblioteca para montar esta ficha.'),
                    )
                  else
                    ...List.generate(exercises.length,(index){
                      final exercise=exercises[index];
                      final rest=(exercise['restSeconds'] as num?)?.toInt()??60;
                      final configuredTargets = (exercise['setsData'] as List? ?? [])
                          .whereType<Map>()
                          .map((set) => Map<String, dynamic>.from(set))
                          .toList();
                      final displayTargets = configuredTargets.isNotEmpty
                          ? configuredTargets
                          : List.generate(
                              ((exercise['sets'] as num?)?.toInt() ?? 3).clamp(1, 30).toInt(),
                              (_) => {'repetitions': exercise['repetitions'] ?? 10, 'weight': exercise['weight'] ?? 0},
                            );
                      final setTargets = displayTargets
                          .map((set) => '${set['repetitions'] ?? 10} reps • ${((set['weight'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)} kg')
                          .join('   |   ');
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () async { await _editExerciseConfig(exercises, index); setModal(() {}); },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(children: [
                              CircleAvatar(
                                radius: 19,
                                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                                child: Text('${index + 1}', style: TextStyle(color: Theme.of(context).colorScheme.onPrimaryContainer, fontWeight: FontWeight.w700)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(exercise['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 3),
                                Text(exercise['muscleGroup']?.toString() ?? '', style: Theme.of(context).textTheme.bodySmall),
                                const SizedBox(height: 5),
                                Text(setTargets, style: Theme.of(context).textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                                Text('${rest}s de descanso', style: Theme.of(context).textTheme.labelSmall),
                              ])),
                              IconButton(
                                tooltip: 'Remover da ficha',
                                onPressed: () => setModal(() => exercises.removeAt(index)),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ]),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height:12),
                  Text('As configurações são padrões da ficha. Os dados de cada execução serão registrados separadamente no histórico.',style:Theme.of(context).textTheme.bodySmall),
                ],
              )),
              SafeArea(top:false,child:Padding(
                padding:const EdgeInsets.fromLTRB(16,8,16,12),
                child:Row(children:[
                  Expanded(child:OutlinedButton(onPressed:()=>Navigator.pop(sheetContext),child:const Text('Cancelar'))),
                  const SizedBox(width:12),
                  Expanded(child:ElevatedButton.icon(
                    icon:const Icon(Icons.save),label:const Text('Salvar ficha'),
                    onPressed:()async{
                      final name=nameCtrl.text.trim();
                      if(name.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Informe um nome para a ficha.')));return;}
                      if(selectedGroups.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Selecione ao menos um grupo muscular.')));return;}
                      final key=existing?['_key']??'plan_${DateTime.now().microsecondsSinceEpoch}';
                      await _plansBox.put(key,{
                        'name':name,
                        'muscleGroups':selectedGroups,
                        'weekdays':selectedDays,
                        'exercises':exercises,
                        'createdAt':existing?['createdAt']??DateTime.now().toIso8601String(),
                        'updatedAt':DateTime.now().toIso8601String(),
                      });
                      if(sheetContext.mounted)Navigator.pop(sheetContext);
                      if(mounted)setState((){});
                    },
                  )),
                ]),
              )),
            ]),
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    if(mounted)setState((){});
  }

  Future<void> _openWorkout(Map<String, dynamic> plan) async {
    final planKey = plan['_key'].toString();
    final planExercises = (plan['exercises'] as List? ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    if (planExercises.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Adicione exercícios à ficha antes de iniciar.')),
      );
      return;
    }

    String? sessionKey;
    for (final key in _sessionsBox.keys) {
      final raw = _sessionsBox.get(key);
      if (raw is Map &&
          raw['status'] == 'in_progress' &&
          raw['planKey']?.toString() == planKey) {
        sessionKey = key.toString();
        break;
      }
    }

    if (sessionKey == null) {
      sessionKey = 'workout_${DateTime.now().microsecondsSinceEpoch}';
      final executionExercises = <Map<String, dynamic>>[];

      for (final exercise in planExercises) {
        final legacyCount = ((exercise['sets'] as num?)?.toInt() ?? 3).clamp(1, 30).toInt();
        final legacyReps = ((exercise['repetitions'] as num?)?.toInt() ?? 10).clamp(1, 300).toInt();
        final legacyWeight = (exercise['weight'] as num?)?.toDouble() ?? 0.0;
        final configuredSets = (exercise['setsData'] as List? ?? []).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
        final setsData = configuredSets.isNotEmpty
            ? configuredSets.asMap().entries.map((entry) {
                final index = entry.key; final item = entry.value;
                final reps = ((item['repetitions'] as num?)?.toInt() ?? legacyReps).clamp(1, 300).toInt();
                final weight = (item['weight'] as num?)?.toDouble() ?? legacyWeight;
                return {'setNumber': index + 1, 'targetRepetitions': reps, 'targetWeight': weight, 'repetitions': reps, 'weight': weight, 'completed': false, 'completedAt': null};
              }).toList()
            : List.generate(legacyCount, (index) => {'setNumber': index + 1, 'targetRepetitions': legacyReps, 'targetWeight': legacyWeight, 'repetitions': legacyReps, 'weight': legacyWeight, 'completed': false, 'completedAt': null});
        final setCount = setsData.length;
        final targetReps = (setsData.first['repetitions'] as num?)?.toInt() ?? legacyReps;
        final targetWeight = (setsData.first['weight'] as num?)?.toDouble() ?? legacyWeight;

        executionExercises.add({
          'exerciseId': exercise['exerciseId'],
          'name': exercise['name']?.toString() ?? 'Exercício',
          'muscleGroup': exercise['muscleGroup']?.toString() ?? '',
          'equipment': exercise['equipment']?.toString() ?? '',
          'sets': setCount,
          'repetitions': targetReps,
          'weight': targetWeight,
          'restSeconds': (exercise['restSeconds'] as num?)?.toInt() ?? 60,
          'setsData': setsData,
        });
      }

      final now = DateTime.now().toIso8601String();
      await _sessionsBox.put(sessionKey, {
        'planKey': planKey,
        'planName': plan['name']?.toString() ?? 'Treino',
        'status': 'in_progress',
        'startedAt': now,
        'updatedAt': now,
        'finishedAt': null,
        'durationSeconds': 0,
        'exercises': executionExercises,
      });
    }

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WorkoutExecutionScreen(sessionKey: sessionKey!),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _confirmDelete(Map<String,dynamic> plan) async {
    final confirmed=await showDialog<bool>(
      context:context,
      builder:(dialogContext)=>AlertDialog(
        title:const Text('Excluir ficha'),
        content:Text('Excluir "${plan['name']}"? Esta ação não pode ser desfeita.'),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:const Text('Cancelar')),
          ElevatedButton(
            style:ElevatedButton.styleFrom(backgroundColor:Colors.redAccent),
            onPressed:()=>Navigator.pop(dialogContext,true),
            child:const Text('Excluir',style:TextStyle(color:Colors.white)),
          ),
        ],
      ),
    );
    if(confirmed==true){await _plansBox.delete(plan['_key']);if(mounted)setState((){});}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:AppBar(
        title:const Text('Treinos de Musculação'),
        actions:[
          IconButton(
            icon:const Icon(Icons.library_books_outlined),
            tooltip:'Biblioteca de exercícios',
            onPressed:()async{
              await Navigator.push(context,MaterialPageRoute(builder:(_)=>const ExerciseLibraryScreen()));
              if(mounted)setState((){});
            },
          ),
          IconButton(icon:const Icon(Icons.add),tooltip:'Nova ficha',onPressed:()=>_showAddOrEdit()),
        ],
      ),
      floatingActionButton:FloatingActionButton.extended(onPressed:()=>_showAddOrEdit(),icon:const Icon(Icons.add),label:const Text('Nova ficha')),
      body:ValueListenableBuilder(
        valueListenable:_plansBox.listenable(),
        builder:(context,Box box,_){
          final plans=_getPlans();
          if(plans.isEmpty){
            return Center(child:Padding(
              padding:const EdgeInsets.all(28),
              child:Column(mainAxisSize:MainAxisSize.min,children:[
                Icon(Icons.sports_gymnastics,size:64,color:Colors.grey[400]),
                const SizedBox(height:16),
                const Text('Nenhuma ficha cadastrada',style:TextStyle(fontSize:17,fontWeight:FontWeight.w600)),
                const SizedBox(height:8),
                Text('Crie uma ficha, escolha os exercícios e associe aos dias da semana.',textAlign:TextAlign.center,style:TextStyle(color:Colors.grey[600])),
              ]),
            ));
          }
          return ListView.separated(
            padding:const EdgeInsets.fromLTRB(16,16,16,100),itemCount:plans.length,
            separatorBuilder:(_,__)=>const SizedBox(height:10),
            itemBuilder:(context,index){
              final plan=plans[index];
              final groups=List<String>.from(plan['muscleGroups'] as List? ?? []);
              final days=List<int>.from(plan['weekdays'] as List? ?? []);
              final exercises=(plan['exercises'] as List? ?? []).whereType<Map>().toList();
              return Card(
                child:Padding(
                  padding:const EdgeInsets.all(14),
                  child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Row(children:[
                      const Icon(Icons.sports_gymnastics,color:Colors.grey),
                      const SizedBox(width:8),
                      Expanded(child:Text(plan['name']?.toString()??'Treino',style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold))),
                      IconButton(icon:const Icon(Icons.edit,size:20),tooltip:'Editar',onPressed:()=>_showAddOrEdit(existing:plan)),
                      IconButton(icon:const Icon(Icons.delete_outline,size:20,color:Colors.redAccent),tooltip:'Excluir',onPressed:()=>_confirmDelete(plan)),
                    ]),
                    if(groups.isNotEmpty)Wrap(spacing:6,runSpacing:2,children:groups.map((g)=>Chip(label:Text(g,style:const TextStyle(fontSize:11)),visualDensity:VisualDensity.compact)).toList()),
                    const SizedBox(height:8),
                    Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      const Icon(Icons.calendar_month_outlined,size:17),
                      const SizedBox(width:7),
                      Expanded(child:Text(_daysLabel(days),style:Theme.of(context).textTheme.bodySmall)),
                    ]),
                    const SizedBox(height:5),
                    Row(children:[
                      const Icon(Icons.fitness_center,size:17),
                      const SizedBox(width:7),
                      Text('${exercises.length} exercício(s)',style:Theme.of(context).textTheme.bodySmall),
                    ]),
                    if(exercises.isNotEmpty)...[
                      const SizedBox(height:8),
                      Text(exercises.take(3).map((e)=>e['name']?.toString()??'').join(' • '),style:Theme.of(context).textTheme.bodySmall,maxLines:2,overflow:TextOverflow.ellipsis),
                      if(exercises.length>3)Text('+ ${exercises.length-3} exercícios',style:Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height:12),
                      SizedBox(
                        width:double.infinity,
                        child:ElevatedButton.icon(
                          onPressed:()=>_openWorkout(plan),
                          icon:const Icon(Icons.play_arrow),
                          label:const Text('Iniciar treino / Retomar'),
                        ),
                      ),
                    ],
                  ]),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
