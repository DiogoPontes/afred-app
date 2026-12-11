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
    final setsCtrl=TextEditingController(text:(existing?['sets']??3).toString());
    final repsCtrl=TextEditingController(text:(existing?['repetitions']??10).toString());
    final weightCtrl=TextEditingController(text:(existing?['weight']??0).toString().replaceAll('.',','));
    final restCtrl=TextEditingController(text:(existing?['restSeconds']??60).toString());
    final result=await showDialog<Map<String,dynamic>>(
      context:context,
      builder:(dialogContext)=>AlertDialog(
        title:Text(existing==null?'Configurar exercício':'Editar exercício'),
        content:SingleChildScrollView(child:Column(
          mainAxisSize:MainAxisSize.min,
          children:[
            Text(existing?['name']?.toString()??'Exercício',style:const TextStyle(fontWeight:FontWeight.w600)),
            const SizedBox(height:12),
            TextField(controller:setsCtrl,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Quantidade de séries')),
            TextField(controller:repsCtrl,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Repetições por série')),
            TextField(controller:weightCtrl,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Carga inicial (kg)')),
            TextField(controller:restCtrl,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Descanso (segundos)')),
          ],
        )),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext),child:const Text('Cancelar')),
          ElevatedButton(
            onPressed:(){
              final sets=int.tryParse(setsCtrl.text.trim());
              final reps=int.tryParse(repsCtrl.text.trim());
              final weight=double.tryParse(weightCtrl.text.trim().replaceAll(',','.'));
              final rest=int.tryParse(restCtrl.text.trim());
              if(sets==null||sets<1||sets>30||reps==null||reps<1||reps>300||weight==null||weight<0||rest==null||rest<0){
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Confira séries, repetições, carga e descanso.')));
                return;
              }
              Navigator.pop(dialogContext,{
                'sets':sets,'repetitions':reps,'weight':weight,'restSeconds':rest,
              });
            },
            child:const Text('Confirmar'),
          ),
        ],
      ),
    );
    setsCtrl.dispose();repsCtrl.dispose();weightCtrl.dispose();restCtrl.dispose();
    return result;
  }

  Future<void> _addExercise(List<Map<String,dynamic>> selectedExercises) async {
    if(_exerciseBox.isEmpty){
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>const ExerciseLibraryScreen()));
    }
    if(!mounted)return;
    final available=_getExercises().where((exercise)=>!selectedExercises.any((selected)=>selected['exerciseId']==exercise['_key'])).toList();
    if(available.isEmpty){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Todos os exercícios da biblioteca já foram adicionados ou a biblioteca está vazia.')));
      return;
    }
    final chosen=await showDialog<Map<String,dynamic>>(
      context:context,
      builder:(dialogContext)=>SimpleDialog(
        title:const Text('Adicionar exercício'),
        children:available.map((exercise)=>SimpleDialogOption(
          onPressed:()=>Navigator.pop(dialogContext,exercise),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(exercise['name']?.toString()??'',style:const TextStyle(fontWeight:FontWeight.w600)),
            Text(exercise['muscleGroup']?.toString()??'',style:Theme.of(context).textTheme.bodySmall),
          ]),
        )).toList(),
      ),
    );
    if(chosen==null)return;
    final config=await _configureExercise(existing:chosen);
    if(config==null)return;
    selectedExercises.add({
      'exerciseId':chosen['_key'],
      'name':chosen['name']?.toString()??'',
      'muscleGroup':chosen['muscleGroup']?.toString()??'',
      'equipment':chosen['equipment']?.toString()??'',
      ...config,
    });
    if(mounted)setState((){});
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
                      await _addExercise(exercises);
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
                      final weight=(exercise['weight'] as num?)?.toDouble()??0;
                      final rest=(exercise['restSeconds'] as num?)?.toInt()??60;
                      return Card(
                        child:ListTile(
                          contentPadding:const EdgeInsets.symmetric(horizontal:12,vertical:4),
                          leading:CircleAvatar(child:Text('${index+1}')),
                          title:Text(exercise['name']?.toString()??''),
                          subtitle:Text('${exercise['sets']??3} séries × ${exercise['repetitions']??10} reps • ${weight.toStringAsFixed(1)} kg • ${rest}s descanso'),
                          onTap:()async{await _editExerciseConfig(exercises,index);setModal((){});},
                          trailing:IconButton(icon:const Icon(Icons.delete_outline),tooltip:'Remover da ficha',onPressed:()=>setModal(()=>exercises.removeAt(index))),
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
        final setCount = ((exercise['sets'] as num?)?.toInt() ?? 3).clamp(1, 30).toInt();
        final targetReps =
            ((exercise['repetitions'] as num?)?.toInt() ?? 10).clamp(1, 300).toInt();
        final targetWeight =
            (exercise['weight'] as num?)?.toDouble() ?? 0.0;
        final setsData = List.generate(setCount, (index) => {
          'setNumber': index + 1,
          'targetRepetitions': targetReps,
          'targetWeight': targetWeight,
          'repetitions': targetReps,
          'weight': targetWeight,
          'completed': false,
          'completedAt': null,
        });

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
