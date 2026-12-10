import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

class ExerciseLibraryScreen extends StatefulWidget {
  const ExerciseLibraryScreen({Key? key}) : super(key: key);
  @override
  State<ExerciseLibraryScreen> createState() => _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends State<ExerciseLibraryScreen> {
  final Box _box = Hive.box('workout_exercises');
  String _search = '';
  String _groupFilter = 'Todos';

  static const List<String> muscleGroups = [
    'Peito','Costas','Ombro','Bíceps','Tríceps','Antebraço',
    'Abdômen Infra','Abdômen Supra','Abdômen Lateral','Oblíquo',
    'Quadríceps','Posterior de coxa','Glúteo','Panturrilha','Trapézio','Lombar',
  ];

  static const List<Map<String, String>> _defaults = [
    {'id':'supino_reto_barra','name':'Supino reto com barra','muscleGroup':'Peito','equipment':'Barra'},
    {'id':'supino_inclinado_halteres','name':'Supino inclinado com halteres','muscleGroup':'Peito','equipment':'Halteres'},
    {'id':'crucifixo_maquina','name':'Crucifixo na máquina','muscleGroup':'Peito','equipment':'Máquina'},
    {'id':'flexao_bracos','name':'Flexão de braços','muscleGroup':'Peito','equipment':'Peso corporal'},
    {'id':'puxada_frontal','name':'Puxada frontal','muscleGroup':'Costas','equipment':'Polia'},
    {'id':'remada_curvada','name':'Remada curvada','muscleGroup':'Costas','equipment':'Barra'},
    {'id':'remada_baixa','name':'Remada baixa','muscleGroup':'Costas','equipment':'Polia'},
    {'id':'pulldown','name':'Pulldown','muscleGroup':'Costas','equipment':'Polia'},
    {'id':'desenvolvimento_halteres','name':'Desenvolvimento com halteres','muscleGroup':'Ombro','equipment':'Halteres'},
    {'id':'elevacao_lateral','name':'Elevação lateral','muscleGroup':'Ombro','equipment':'Halteres'},
    {'id':'elevacao_frontal','name':'Elevação frontal','muscleGroup':'Ombro','equipment':'Halteres'},
    {'id':'rosca_direta','name':'Rosca direta','muscleGroup':'Bíceps','equipment':'Barra'},
    {'id':'rosca_martelo','name':'Rosca martelo','muscleGroup':'Bíceps','equipment':'Halteres'},
    {'id':'triceps_pulley','name':'Tríceps pulley','muscleGroup':'Tríceps','equipment':'Polia'},
    {'id':'triceps_testa','name':'Tríceps testa','muscleGroup':'Tríceps','equipment':'Barra'},
    {'id':'agachamento_livre','name':'Agachamento livre','muscleGroup':'Quadríceps','equipment':'Barra'},
    {'id':'leg_press','name':'Leg press 45°','muscleGroup':'Quadríceps','equipment':'Máquina'},
    {'id':'cadeira_extensora','name':'Cadeira extensora','muscleGroup':'Quadríceps','equipment':'Máquina'},
    {'id':'mesa_flexora','name':'Mesa flexora','muscleGroup':'Posterior de coxa','equipment':'Máquina'},
    {'id':'stiff','name':'Stiff','muscleGroup':'Posterior de coxa','equipment':'Barra'},
    {'id':'hip_thrust','name':'Elevação pélvica','muscleGroup':'Glúteo','equipment':'Barra'},
    {'id':'panturrilha_em_pe','name':'Panturrilha em pé','muscleGroup':'Panturrilha','equipment':'Máquina'},
    {'id':'panturrilha_sentado','name':'Panturrilha sentado','muscleGroup':'Panturrilha','equipment':'Máquina'},
    {'id':'prancha','name':'Prancha abdominal','muscleGroup':'Abdômen Infra','equipment':'Peso corporal'},
    {'id':'abdominal_crunch','name':'Abdominal crunch','muscleGroup':'Abdômen Supra','equipment':'Peso corporal'},
    {'id':'encolhimento','name':'Encolhimento','muscleGroup':'Trapézio','equipment':'Halteres'},
    {'id':'extensao_lombar','name':'Extensão lombar','muscleGroup':'Lombar','equipment':'Peso corporal'},
  ];

  @override
  void initState() { super.initState(); _seedDefaults(); }

  Future<void> _seedDefaults() async {
    if (_box.get('__default_library_seeded') == true) return;
    for (final exercise in _defaults) {
      final id = exercise['id']!;
      if (!_box.containsKey(id)) {
        await _box.put(id, {
          ...exercise, 'isCustom': false,
          'createdAt': DateTime.now().toIso8601String(),
          'updatedAt': DateTime.now().toIso8601String(),
        });
      }
    }
    await _box.put('__default_library_seeded', true);
  }

  List<Map<String, dynamic>> _exercises() {
    final result = <Map<String, dynamic>>[];
    for (final key in _box.keys) {
      final raw = _box.get(key);
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw)..['_key'] = key;
      final name = (item['name'] ?? '').toString().toLowerCase();
      if (_search.isNotEmpty && !name.contains(_search.toLowerCase())) continue;
      if (_groupFilter != 'Todos' && item['muscleGroup'] != _groupFilter) continue;
      result.add(item);
    }
    result.sort((a,b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
    return result;
  }

  Future<void> _editExercise({dynamic key, Map<String, dynamic>? existing}) async {
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final equipmentCtrl = TextEditingController(text: existing?['equipment']?.toString() ?? '');
    String group = existing?['muscleGroup']?.toString() ?? muscleGroups.first;
    await showModalBottomSheet(
      context: context, isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(16,20,16,MediaQuery.of(sheetContext).viewInsets.bottom+20),
          child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(existing == null ? 'Novo exercício' : 'Editar exercício', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height:16),
              TextField(controller:nameCtrl, textCapitalization:TextCapitalization.sentences, decoration:const InputDecoration(labelText:'Nome do exercício')),
              const SizedBox(height:12),
              DropdownButtonFormField<String>(
                value:group, isExpanded:true, decoration:const InputDecoration(labelText:'Grupo muscular'),
                items:muscleGroups.map((g)=>DropdownMenuItem(value:g,child:Text(g))).toList(),
                onChanged:(v)=>setModal(()=>group=v??group),
              ),
              const SizedBox(height:12),
              TextField(controller:equipmentCtrl, textCapitalization:TextCapitalization.sentences, decoration:const InputDecoration(labelText:'Equipamento (opcional)')),
              const SizedBox(height:20),
              Row(children:[
                Expanded(child:OutlinedButton(onPressed:()=>Navigator.pop(sheetContext),child:const Text('Cancelar'))),
                const SizedBox(width:12),
                Expanded(child:ElevatedButton.icon(
                  icon:const Icon(Icons.save), label:const Text('Salvar'),
                  onPressed:() async {
                    final name=nameCtrl.text.trim();
                    if(name.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Informe o nome do exercício.')));return;}
                    final exerciseKey=key??'custom_${DateTime.now().microsecondsSinceEpoch}';
                    await _box.put(exerciseKey,{
                      'id':exerciseKey.toString(),'name':name,'muscleGroup':group,
                      'equipment':equipmentCtrl.text.trim(),
                      'isCustom':existing?['isCustom']??true,
                      'createdAt':existing?['createdAt']??DateTime.now().toIso8601String(),
                      'updatedAt':DateTime.now().toIso8601String(),
                    });
                    if(mounted)setState((){});
                    if(sheetContext.mounted)Navigator.pop(sheetContext);
                  },
                )),
              ]),
            ],
          )),
        ),
      ),
    );
    nameCtrl.dispose(); equipmentCtrl.dispose();
  }

  Future<void> _deleteExercise(Map<String,dynamic> exercise) async {
    final confirmed=await showDialog<bool>(
      context:context,
      builder:(dialogContext)=>AlertDialog(
        title:const Text('Excluir exercício'),
        content:Text('Excluir "${exercise['name']}" da biblioteca? As fichas que já guardaram este exercício manterão seus dados.'),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:const Text('Cancelar')),
          TextButton(onPressed:()=>Navigator.pop(dialogContext,true),child:const Text('Excluir')),
        ],
      ),
    );
    if(confirmed==true){await _box.delete(exercise['_key']);if(mounted)setState((){});}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:AppBar(title:const Text('Biblioteca de exercícios')),
      floatingActionButton:FloatingActionButton.extended(onPressed:()=>_editExercise(),icon:const Icon(Icons.add),label:const Text('Novo exercício')),
      body:Column(children:[
        Padding(
          padding:const EdgeInsets.fromLTRB(16,12,16,8),
          child:TextField(
            onChanged:(v)=>setState(()=>_search=v),
            decoration:InputDecoration(
              hintText:'Buscar exercício',prefixIcon:const Icon(Icons.search),
              suffixIcon:_search.isEmpty?null:IconButton(onPressed:()=>setState(()=>_search=''),icon:const Icon(Icons.clear)),
            ),
          ),
        ),
        SizedBox(height:48,child:ListView(
          scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:12),
          children:['Todos',...muscleGroups].map((g)=>Padding(
            padding:const EdgeInsets.symmetric(horizontal:4),
            child:ChoiceChip(label:Text(g),selected:_groupFilter==g,onSelected:(_)=>setState(()=>_groupFilter=g)),
          )).toList(),
        )),
        Expanded(child:ValueListenableBuilder(
          valueListenable:_box.listenable(),
          builder:(context,Box box,_) {
            final items=_exercises();
            if(items.isEmpty)return const Center(child:Text('Nenhum exercício encontrado.'));
            return ListView.separated(
              padding:const EdgeInsets.fromLTRB(16,8,16,100),itemCount:items.length,
              separatorBuilder:(_,__)=>const SizedBox(height:6),
              itemBuilder:(context,index){
                final exercise=items[index];final equipment=(exercise['equipment']??'').toString();
                return Card(child:ListTile(
                  leading:const CircleAvatar(child:Icon(Icons.fitness_center)),
                  title:Text(exercise['name']?.toString()??''),
                  subtitle:Text([exercise['muscleGroup']?.toString()??'',if(equipment.isNotEmpty)equipment,if(exercise['isCustom']==true)'Personalizado'].join(' • ')),
                  trailing:PopupMenuButton<String>(
                    onSelected:(v){if(v=='edit')_editExercise(key:exercise['_key'],existing:exercise);if(v=='delete')_deleteExercise(exercise);},
                    itemBuilder:(_)=>const[
                      PopupMenuItem(value:'edit',child:Text('Editar')),
                      PopupMenuItem(value:'delete',child:Text('Excluir')),
                    ],
                  ),
                ));
              },
            );
          },
        )),
      ]),
    );
  }
}
