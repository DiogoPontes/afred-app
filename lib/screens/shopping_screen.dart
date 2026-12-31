// lib/screens/shopping_screen.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../services/supabase_service.dart';
import '../app_config.dart';

const String kShoppingProductsBox = 'alfred_shopping_products';
const String kShoppingListBox = 'alfred_shopping_list';
const String kShoppingSavedBox = 'alfred_shopping_saved';

// Guarda ids apagados de propósito, para o sync do outro
// aparelho nunca "ressuscitar" o que o usuário excluiu.
const String kShoppingTombstonesBox = 'alfred_shopping_tombstones';

// Unidades que aceitam quantidade fracionada (passo 0,1 nos botões ±).
const List<String> kFractionalUnits = ['kg', 'g', 'l', 'litro', 'litros', 'ml'];

final RegExp _qtyPriceChars = RegExp(r'[0-9.,]');

double _asDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.replaceAll(',', '.')) ?? 0.0;
  return 0.0;
}

String _money(double v) {
  final isNegative = v < 0;
  final s = v.abs().toStringAsFixed(2).replaceAll('.', ',');
  return '${isNegative ? '-' : ''}R\$ $s';
}

/// 2 → "2"; 1.4 → "1,4"; 1.32 → "1,32"
String _fmtQty(double q) {
  final rounded = double.parse(q.toStringAsFixed(3));
  if (rounded == rounded.roundToDouble()) return rounded.round().toString();
  String s = rounded.toStringAsFixed(3);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  return s.replaceAll('.', ',');
}

/// Normaliza para busca/ordenação (ignora maiúsculas e acentos).
String _norm(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('à', 'a')
    .replaceAll('ã', 'a')
    .replaceAll('â', 'a')
    .replaceAll('é', 'e')
    .replaceAll('ê', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ô', 'o')
    .replaceAll('õ', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ç', 'c');

bool _isFractionalUnit(String unit) =>
    kFractionalUnits.contains(unit.trim().toLowerCase());

double _stepFor(String unit) => _isFractionalUnit(unit) ? 0.1 : 1.0;

class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({Key? key}) : super(key: key);

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  late Future<void> _boxesReady;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  // Campo de quantidade embutido em cada linha da lista.
  final Map<String, TextEditingController> _qtyCtrls = {};
  final Map<String, FocusNode> _qtyFocusNodes = {};

  @override
  void initState() {
    super.initState();
    _boxesReady = _openBoxes();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    for (final c in _qtyCtrls.values) {
      c.dispose();
    }
    for (final n in _qtyFocusNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  Future<void> _openBoxes() async {
    if (!Hive.isBoxOpen(kShoppingProductsBox)) {
      await Hive.openBox(kShoppingProductsBox);
    }
    if (!Hive.isBoxOpen(kShoppingListBox)) {
      await Hive.openBox(kShoppingListBox);
    }
    if (!Hive.isBoxOpen(kShoppingSavedBox)) {
      await Hive.openBox(kShoppingSavedBox);
    }
    if (!Hive.isBoxOpen(kShoppingTombstonesBox)) {
      await Hive.openBox(kShoppingTombstonesBox);
    }

    // No modo de recuperação, compras permanecem exclusivamente locais.
    // Evita consultas e qualquer tentativa de mesclagem com as tabelas remotas.
    if (!kAlfredRecoveryMode) {
      // Sincroniza com a nuvem em segundo plano; a UI abre
      // imediatamente com os dados locais e atualiza sozinha.
      unawaited(_syncFromCloud());
    }
  }

  Box get _productsBox => Hive.box(kShoppingProductsBox);

  Box get _listBox => Hive.box(kShoppingListBox);

  Box get _savedBox => Hive.box(kShoppingSavedBox);

  // ── Túmulos (ids apagados não voltam pelo sync) ──

  Future<void> _tombstone(String id) async {
    try {
      if (!Hive.isBoxOpen(kShoppingTombstonesBox)) {
        await Hive.openBox(kShoppingTombstonesBox);
      }
      await Hive.box(kShoppingTombstonesBox)
          .put(id, DateTime.now().toIso8601String());
    } catch (_) {}
  }

  void _untombstone(String id) {
    try {
      if (!Hive.isBoxOpen(kShoppingTombstonesBox)) return;
      Hive.box(kShoppingTombstonesBox).delete(id);
    } catch (_) {}
  }

  bool _isTombstoned(String id) {
    try {
      if (!Hive.isBoxOpen(kShoppingTombstonesBox)) return false;
      return Hive.box(kShoppingTombstonesBox).get(id) != null;
    } catch (_) {
      return false;
    }
  }

  // ── Nuvem (Supabase): escrita espelhada + merge na abertura ──

  String? get _userId {
    // Barreira central: nenhuma ação manual de compras pode acessar a nuvem
    // enquanto o app estiver em modo de recuperação local.
    if (kAlfredRecoveryMode) return null;

    try {
      return SupabaseService.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  String _newId() {
    final rnd = Random();
    final suffix =
        List.generate(4, (_) => rnd.nextInt(16).toRadixString(16)).join();
    return '${DateTime.now().microsecondsSinceEpoch}$suffix';
  }

  List<Map<String, dynamic>> _rowsOf(dynamic res) {
    if (res is List) {
      return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  Future<void> _cloudUpsertProduct(Map<String, dynamic> product) async {
    final uid = _userId;
    if (uid == null) return;
    try {
      await SupabaseService.client.from('shopping_products').upsert({
        'id': product['id'].toString(),
        'user_id': uid,
        'name': product['name'].toString(),
        'unit': (product['unit'] ?? '').toString(),
        'price': _asDouble(product['price']),
      }).timeout(const Duration(seconds: 15));
    } catch (_) {
      // Offline ou erro: fica só no local.
    }
  }

  Future<void> _cloudDeleteProduct(String id) async {
    final uid = _userId;
    if (uid == null) return;
    try {
      await SupabaseService.client
          .from('shopping_products')
          .delete()
          .eq('id', id)
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  Future<void> _cloudUpsertListItem(Map<String, dynamic> item) async {
    final uid = _userId;
    if (uid == null) return;
    try {
      await SupabaseService.client.from('shopping_list_items').upsert({
        'id': item['id'].toString(),
        'user_id': uid,
        'product_id': (item['productId'] ?? '').toString(),
        'name': item['name'].toString(),
        'unit': (item['unit'] ?? '').toString(),
        'price': _asDouble(item['price']),
        'quantity': _asDouble(item['quantity']),
        'is_bought': item['isBought'] == true,
      }).timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  Future<void> _cloudDeleteListItem(String id) async {
    final uid = _userId;
    if (uid == null) return;
    try {
      await SupabaseService.client
          .from('shopping_list_items')
          .delete()
          .eq('id', id)
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  Future<void> _cloudUpsertSavedList(
      String dayKey, Map<String, dynamic> snapshot) async {
    final uid = _userId;
    if (uid == null) return;
    try {
      await SupabaseService.client.from('shopping_saved_lists').upsert({
        'id': dayKey,
        'user_id': uid,
        'day': dayKey,
        'items': snapshot['items'] ?? [],
        'total': _asDouble(snapshot['total']),
        'units': snapshot['units'] is num
            ? (snapshot['units'] as num).toInt()
            : 0,
        'saved_at': DateTime.now().toUtc().toIso8601String(),
      }).timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  Future<void> _cloudDeleteSavedList(String dayKey) async {
    final uid = _userId;
    if (uid == null) return;
    try {
      await SupabaseService.client
          .from('shopping_saved_lists')
          .delete()
          .eq('id', dayKey)
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  Future<void> _syncFromCloud() async {
    if (kAlfredRecoveryMode) return;

    final uid = _userId;
    if (uid == null) return;

    try {
      final productsRes = await SupabaseService.client
          .from('shopping_products')
          .select()
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 15));

      final listRes = await SupabaseService.client
          .from('shopping_list_items')
          .select()
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 15));

      final savedRes = await SupabaseService.client
          .from('shopping_saved_lists')
          .select()
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;

      await _mergeProducts(_rowsOf(productsRes));
      await _mergeListItems(_rowsOf(listRes));
      await _mergeSavedLists(_rowsOf(savedRes));
    } catch (_) {
      // Offline: segue com os dados locais.
    }
  }

  // ── Merge com deduplicação (dono = menor id, igual nos 2 aparelhos) ──

  // ── Merge conservador: somente acrescenta registros remotos ausentes ──
  //
  // A sincronização automática nunca deduplica, apaga ou sobrescreve dados
  // locais e nunca envia exclusões à nuvem. Conflitos e duplicidades ficam
  // preservados para uma reconciliação explícita, após backup e comparação.

  Future<void> _mergeProducts(List<Map<String, dynamic>> rows) async {
    var inserted = 0;
    var skipped = 0;

    for (final row in rows) {
      final id = (row['id'] ?? '').toString().trim();
      final name = (row['name'] ?? '').toString();

      if (id.isEmpty || name.trim().isEmpty || _isTombstoned(id)) {
        skipped++;
        continue;
      }

      // Uma chave local existente sempre vence automaticamente.
      if (_productsBox.containsKey(id)) {
        skipped++;
        continue;
      }

      await _productsBox.put(id, {
        'id': id,
        'name': name,
        'unit': (row['unit'] ?? '').toString(),
        'price': _asDouble(row['price']),
      });
      inserted++;
    }

    debugPrint(
      '[ShoppingSync] Produtos: $inserted remoto(s) acrescentado(s), '
      '$skipped preservado(s)/ignorado(s). Nenhuma exclusão ou sobrescrita.',
    );
  }

  Future<void> _mergeListItems(List<Map<String, dynamic>> rows) async {
    var inserted = 0;
    var skipped = 0;

    for (final row in rows) {
      final id = (row['id'] ?? '').toString().trim();
      final name = (row['name'] ?? '').toString();

      if (id.isEmpty || name.trim().isEmpty || _isTombstoned(id)) {
        skipped++;
        continue;
      }

      // Não combina quantidades nem estado de compra por heurística.
      // Se a chave já existe localmente, preserva o registro inteiro.
      if (_listBox.containsKey(id)) {
        skipped++;
        continue;
      }

      await _listBox.put(id, {
        'id': id,
        'productId': (row['product_id'] ?? '').toString(),
        'name': name,
        'unit': (row['unit'] ?? '').toString(),
        'price': _asDouble(row['price']),
        'quantity': _asDouble(row['quantity']),
        'isBought': row['is_bought'] == true,
      });
      inserted++;
    }

    debugPrint(
      '[ShoppingSync] Itens da lista: $inserted remoto(s) acrescentado(s), '
      '$skipped preservado(s)/ignorado(s). Nenhuma exclusão ou sobrescrita.',
    );
  }

  Future<void> _mergeSavedLists(List<Map<String, dynamic>> rows) async {
    var inserted = 0;
    var skipped = 0;

    for (final row in rows) {
      final day = (row['day'] ?? row['id'] ?? '').toString().trim();

      if (day.isEmpty || _isTombstoned(day)) {
        skipped++;
        continue;
      }

      // Uma lista salva local nunca é substituída automaticamente.
      if (_savedBox.containsKey(day)) {
        skipped++;
        continue;
      }

      final itemsRaw = row['items'];
      final items = itemsRaw is List
          ? itemsRaw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];

      await _savedBox.put(day, {
        'day': day,
        'items': items,
        'total': _asDouble(row['total']),
        'units': row['units'] is num
            ? (row['units'] as num).toInt()
            : items.length,
        'savedAt': (row['saved_at'] ?? '').toString(),
      });
      inserted++;
    }

    debugPrint(
      '[ShoppingSync] Listas salvas: $inserted remoto(s) acrescentada(s), '
      '$skipped preservada(s)/ignorada(s). Nenhuma exclusão ou sobrescrita.',
    );
  }

  // ── Dados ──

  String _nameOf(Map<String, dynamic> m) => (m['name'] ?? '').toString();

  /// "1 kg coração de alcatra": unidade cadastrada + nome.
  String _titleOf(Map<String, dynamic> item) {
    final unit = (item['unit'] ?? '').toString().trim();
    final name = _nameOf(item);
    return unit.isEmpty ? name : '$unit $name';
  }

  List<Map<String, dynamic>> get _products {
    final rows = _productsBox.values
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    rows.sort((a, b) => _norm(_nameOf(a)).compareTo(_norm(_nameOf(b))));
    return rows;
  }

  List<Map<String, dynamic>> get _listItems {
    final rows = _listBox.values
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    // Ordem alfabética.
    rows.sort((a, b) => _norm(_nameOf(a)).compareTo(_norm(_nameOf(b))));
    return rows;
  }

  List<Map<String, dynamic>> get _savedLists {
    final rows = <Map<String, dynamic>>[];
    for (final key in _savedBox.keys.toList()) {
      final raw = _savedBox.get(key);
      if (raw is! Map) continue;
      final snap = Map<String, dynamic>.from(raw);
      snap['day'] = snap['day']?.toString() ?? key.toString();
      snap['_key'] = key;
      rows.add(snap);
    }
    rows.sort((a, b) =>
        (b['day'] ?? '').toString().compareTo((a['day'] ?? '').toString()));
    return rows;
  }

  Map<String, dynamic>? _listItemForProduct(dynamic productId) {
    final id = productId.toString();
    for (final raw in _listBox.values) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      if ((item['productId'] ?? '').toString() == id) return item;
    }
    return null;
  }

  Map<String, dynamic>? _existingListItemForProduct(Map<String, dynamic> product) {
    final productId = (product['id'] ?? '').toString();
    final name = _norm(_nameOf(product));
    final unit = _norm((product['unit'] ?? '').toString());
    for (final item in _listItems) {
      final itemProductId = (item['productId'] ?? '').toString();
      if (productId.isNotEmpty && itemProductId == productId) return item;
      if (_norm(_nameOf(item)) == name &&
          _norm((item['unit'] ?? '').toString()) == unit) {
        return item;
      }
    }
    return null;
  }

  String _dayKeyOf(DateTime d) =>      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _labelOfDayKey(String dayKey) {
    final parts = dayKey.split('-');
    if (parts.length != 3) return dayKey;
    return '${parts[2]}/${parts[1]}/${parts[0]}';
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  // ── Stepper embutido (− [campo] +) ──

  FocusNode _focusNodeFor(String id) {
    return _qtyFocusNodes.putIfAbsent(id, () {
      final node = FocusNode();
      node.addListener(() {
        if (!node.hasFocus) {
          // Ao sair do campo, confirma o que foi digitado.
          final raw = _listBox.get(id);
          if (raw is Map) {
            _commitInlineQty(Map<String, dynamic>.from(raw));
          }
        }
      });
      return node;
    });
  }

  TextEditingController _ctrlFor(String id, double qty) {
    final ctrl = _qtyCtrls.putIfAbsent(
        id, () => TextEditingController(text: _fmtQty(qty)));

    // Só sobrescreve o texto se o campo NÃO estiver em foco
    // (para não interromper a digitação do usuário).
    final node = _qtyFocusNodes[id];
    final focused = node?.hasFocus ?? false;
    if (!focused &&
        _asDouble(ctrl.text).toStringAsFixed(3) != qty.toStringAsFixed(3)) {
      ctrl.text = _fmtQty(qty);
    }
    return ctrl;
  }

  void _onInlineQtyChanged(Map<String, dynamic> item) {
    final ctrl = _qtyCtrls[item['id'].toString()];
    if (ctrl == null) return;

    final v = _asDouble(ctrl.text);
    if (v > 0 && v != _asDouble(item['quantity'])) {
      _setQty(item, v);
    }
  }

  void _commitInlineQty(Map<String, dynamic> item) {
    final id = item['id'].toString();
    final ctrl = _qtyCtrls[id];
    if (ctrl == null) return;

    final v = _asDouble(ctrl.text);
    final current = _asDouble(item['quantity']);

    if (v > 0 && v != current) {
      _setQty(item, v);
    } else if (v <= 0) {
      // Valor zerado/inválido digitado → restaura o anterior
      // (a retirada do item é pelos botões - ou pelo menu).
      ctrl.text = _fmtQty(current);
    }
  }

  Future<void> _bumpQty(Map<String, dynamic> item, double delta) async {
    final newQty = double.parse(
        (_asDouble(item['quantity']) + delta).toStringAsFixed(3));
    if (newQty <= 0) {
      await _removeFromList(item);
    } else {
      await _setQty(item, newQty);
    }
  }

  // ── Ações ──

  Future<void> _addToList(
    Map<String, dynamic> product, {
    double? price,
    double quantity = 1.0,
  }) async {
    if (_existingListItemForProduct(product) != null) {
      _snack('${_nameOf(product)} já está na lista atual');
      return;
    }
    final item = {
      'id': _newId(),
      'productId': product['id'].toString(),
      'name': product['name'].toString(),
      'unit': (product['unit'] ?? '').toString(),
      // O preço da compra é independente do preço padrão do catálogo.
      'price': price ?? _asDouble(product['price']),
      'quantity': quantity,
      'isBought': false,
    };
    await _listBox.put(item['id'], item);
    unawaited(_cloudUpsertListItem(item));
  }

  Future<void> _removeFromList(Map<String, dynamic> item) async {
    await _listBox.delete(item['id'].toString());
    await _tombstone(item['id'].toString());
    unawaited(_cloudDeleteListItem(item['id'].toString()));
  }

  Future<void> _toggleBought(Map<String, dynamic> item) async {
    final updated = Map<String, dynamic>.from(item);
    updated['isBought'] = !(item['isBought'] == true);
    await _listBox.put(updated['id'].toString(), updated);
    unawaited(_cloudUpsertListItem(updated));
  }

  Future<void> _setQty(Map<String, dynamic> item, double qty) async {
    final clean = double.parse(qty.toStringAsFixed(3));
    final updated = Map<String, dynamic>.from(item);
    updated['quantity'] = clean;
    await _listBox.put(updated['id'].toString(), updated);
    unawaited(_cloudUpsertListItem(updated));
  }

  Future<void> _saveProduct(Map<String, dynamic> product) async {
    await _productsBox.put(product['id'].toString(), product);
    unawaited(_cloudUpsertProduct(product));
  }

  Future<void> _deleteProduct(Map<String, dynamic> product) async {
    final item = _listItemForProduct(product['id']);
    if (item != null) await _removeFromList(item);

    await _productsBox.delete(product['id'].toString());
    await _tombstone(product['id'].toString());
    unawaited(_cloudDeleteProduct(product['id'].toString()));
  }

  Future<void> _showProductDialog({
    Map<String, dynamic>? existingProduct,
    String initialName = '',
  }) async {
    final nameCtrl = TextEditingController(
        text: existingProduct?['name']?.toString() ?? initialName);
    final unitCtrl = TextEditingController(
        text: (existingProduct?['unit'] ?? '').toString());
    final priceCtrl = TextEditingController(
        text: existingProduct == null
            ? ''
            : _asDouble(existingProduct['price'])
                .toStringAsFixed(2)
                .replaceAll('.', ','));

    await showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title:
            Text(existingProduct == null ? 'Novo produto' : 'Editar produto'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: existingProduct == null,
              decoration:
                  const InputDecoration(labelText: 'Nome do produto'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: unitCtrl,
              decoration: const InputDecoration(
                labelText: 'Unidade',
                hintText: 'Ex: 1 kg, 400 g, un, cx...',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: priceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(_qtyPriceChars),
              ],
              decoration: const InputDecoration(
                labelText: 'Valor por unidade',
                hintText: 'Ex: 40,00',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;

              final product = {
                'id': existingProduct?['id']?.toString() ?? _newId(),
                'name': name,
                'unit': unitCtrl.text.trim(),
                'price': _asDouble(priceCtrl.text),
              };

              Navigator.pop(dialogCtx);
              _saveProduct(product);
            },
            child: Text(existingProduct == null ? 'Cadastrar' : 'Salvar'),
          ),
        ],
      ),
    );
  }

  /// Toque no item da lista: mesmo formulário do "Editar produto"
  /// (nome, unidade e valor). A quantidade NÃO se edita aqui —
  /// só pelo stepper − [campo] + da própria linha.
  Future<void> _showItemDialog(Map<String, dynamic> item) async {
    final nameCtrl = TextEditingController(text: _nameOf(item));
    final unitCtrl =
        TextEditingController(text: (item['unit'] ?? '').toString());
    final priceCtrl = TextEditingController(
        text: _asDouble(item['price'])
            .toStringAsFixed(2)
            .replaceAll('.', ','));

    await showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Editar item'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration:
                  const InputDecoration(labelText: 'Nome do produto'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: unitCtrl,
              decoration: const InputDecoration(
                labelText: 'Unidade',
                hintText: 'Ex: 1 kg, 400 g, un, cx...',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: priceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(_qtyPriceChars),
              ],
              decoration: const InputDecoration(
                labelText: 'Valor por unidade',
                hintText: 'Ex: 40,00',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;

              final updated = Map<String, dynamic>.from(item);
              updated['name'] = name;
              updated['unit'] = unitCtrl.text.trim();
              updated['price'] = _asDouble(priceCtrl.text);

              Navigator.pop(dialogCtx);
              _listBox.put(updated['id'].toString(), updated);
              unawaited(_cloudUpsertListItem(updated));
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveToDay() async {
    final items = _listItems;
    if (items.isEmpty) {
      _snack('A lista está vazia');
      return;
    }

    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
      helpText: 'Salvar lista em qual dia?',
    );
    if (picked == null) return;

    final dayKey = _dayKeyOf(picked);

    final snapshotItems = items.map((item) {
      final qty = _asDouble(item['quantity']);
      final unitPrice = _asDouble(item['price']);
      return {
        'name': _nameOf(item),
        'unit': (item['unit'] ?? '').toString(),
        'quantity': qty,
        'price': unitPrice,
        'lineTotal': unitPrice * qty,
        'isBought': item['isBought'] == true,
      };
    }).toList();

    final total = snapshotItems.fold<double>(
        0, (s, e) => s + (e['lineTotal'] as double));

    final snapshot = {
      'day': dayKey,
      'items': snapshotItems,
      'total': total,
      'units': items.length,
      'savedAt': DateTime.now().toIso8601String(),
    };

    // Se esse dia já tinha sido apagado, a nova gravação vale.
    _untombstone(dayKey);

    await _savedBox.put(dayKey, snapshot);
    unawaited(_cloudUpsertSavedList(dayKey, snapshot));

    _snack('Lista salva em ${_labelOfDayKey(dayKey)}');
  }

  Future<void> _finishPurchase() async {
    final items = _listItems;
    if (items.isEmpty) return;

    final today = _dayKeyOf(DateTime.now());
    final existing = _savedLists.where((saved) =>
        (saved['day'] ?? '').toString() == today).toList();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Finalizar compra?'),
        content: Text(
          'A lista será salva no histórico de hoje e os ${items.length} itens serão retirados da lista atual. ${existing.isNotEmpty ? 'Já existe uma lista salva para hoje; ela será substituída.' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx, false), child: const Text('Continuar comprando')),
          FilledButton(onPressed: () => Navigator.pop(dialogCtx, true), child: const Text('Salvar e finalizar')),
        ],
      ),
    );
    if (confirmed != true) return;

    final snapshotItems = items.map((item) {
      final quantity = _asDouble(item['quantity']);
      final price = _asDouble(item['price']);
      return {
        'name': _nameOf(item),
        'unit': (item['unit'] ?? '').toString(),
        'quantity': quantity,
        'price': price,
        'lineTotal': quantity * price,
        'isBought': item['isBought'] == true,
      };
    }).toList();
    final total = snapshotItems.fold<double>(
        0, (sum, item) => sum + (item['lineTotal'] as double));
    final snapshot = {
      'day': today,
      'items': snapshotItems,
      'total': total,
      'units': items.length,
      'savedAt': DateTime.now().toIso8601String(),
    };

    _untombstone(today);
    await _savedBox.put(today, snapshot);
    unawaited(_cloudUpsertSavedList(today, snapshot));

    for (final item in items) {
      final id = item['id'].toString();
      await _listBox.delete(id);
      await _tombstone(id);
      unawaited(_cloudDeleteListItem(id));
    }
    if (mounted) _snack('Compra finalizada e salva no histórico.');
  }

  Future<void> _confirmDeleteSavedList(Map<String, dynamic> snap) async {
    final dayKey = (snap['day'] ?? '').toString();
    final boxKey = snap['_key'] ?? dayKey;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Remover lista salva'),
        content: Text(
            'Remover a lista do dia ${_labelOfDayKey(dayKey)}? O quadrado some da Home.'),
        actions: [
          TextButton(            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    // Apaga pela CHAVE real da box (não pelo campo day) —
    // registros antigos podiam ter chave diferente do dia.
    await _savedBox.delete(boxKey);

    await _tombstone(dayKey);
    if (boxKey.toString() != dayKey) await _tombstone(boxKey.toString());

    if (dayKey.isNotEmpty) unawaited(_cloudDeleteSavedList(dayKey));
  }

  /// Reutiliza um snapshot sem apagar nem sobrescrever a lista atual.
  /// Duplicados por nome + unidade são ignorados.
  Future<void> _reuseSavedList(Map<String, dynamic> snap) async {
    final raw = snap['items'];
    final savedItems = raw is List
        ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    final existingKeys = <String>{};
    for (final current in _listItems) {
      existingKeys.add('${_norm(_nameOf(current))}|${_norm((current['unit'] ?? '').toString())}');
    }

    var added = 0;
    var skipped = 0;
    for (final saved in savedItems) {
      final name = _nameOf(saved).trim();
      final unit = (saved['unit'] ?? '').toString().trim();
      final quantity = _asDouble(saved['quantity']);
      if (name.isEmpty || quantity <= 0) {
        skipped++;
        continue;
      }

      final key = '${_norm(name)}|${_norm(unit)}';
      if (!existingKeys.add(key)) {
        skipped++;
        continue;
      }

      Map<String, dynamic>? catalogProduct;
      for (final product in _products) {
        if (_norm(_nameOf(product)) == _norm(name) &&
            _norm((product['unit'] ?? '').toString()) == _norm(unit)) {
          catalogProduct = product;
          break;
        }
      }

      final item = <String, dynamic>{
        'id': _newId(),
        'productId': catalogProduct?['id']?.toString() ?? '',
        'name': name,
        'unit': unit,
        // O preço histórico fica somente no item da lista atual.
        'price': _asDouble(saved['price']),
        'quantity': quantity,
        'isBought': false,
      };
      await _listBox.put(item['id'], item);
      unawaited(_cloudUpsertListItem(item));
      added++;
    }

    if (mounted) {
      _snack('Lista reutilizada: $added adicionado(s), $skipped repetido(s)/inválido(s) ignorado(s).');
    }
  }

  /// Abre a lista salva e oferece reutilização na lista atual.
  Future<void> _openSavedList(Map<String, dynamic> snap) async {
    final dayKey = (snap['day'] ?? '').toString();
    final raw = snap['items'];
    final items = raw is List
        ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    double total = 0;
    for (final item in items) {
      final lineTotal = _asDouble(item['lineTotal']);
      total += lineTotal != 0
          ? lineTotal
          : _asDouble(item['price']) * _asDouble(item['quantity']);
    }
    final units = snap['units'] is num ? (snap['units'] as num).toInt() : items.length;

    await showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text('Lista de ${_labelOfDayKey(dayKey)}'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$units ${units == 1 ? 'item' : 'itens'} • ${_money(total)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              const SizedBox(height: 8),
              const Text(
                'Reutilizar acrescenta os itens à lista atual. Repetidos são ignorados; os itens atuais e a lista salva não são alterados.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: Text('Lista vazia.')),
                      )
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 320),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: items.length,
                          itemBuilder: (ctx, i) {
                            final item = items[i];
                            final qty = _asDouble(item['quantity']);
                            final price = _asDouble(item['price']);
                            final lineTotal = _asDouble(item['lineTotal']) != 0
                                ? _asDouble(item['lineTotal'])
                                : qty * price;
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(_titleOf(item), maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text('${_fmtQty(qty)} x ${_money(price)}',
                                  style: const TextStyle(fontSize: 12)),
                              trailing: Text(_money(lineTotal),
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Fechar')),
          TextButton(
            onPressed: () {
              Navigator.pop(dCtx);
              _confirmDeleteSavedList(snap);
            },
            child: const Text('Excluir'),
          ),
          FilledButton.icon(
            onPressed: items.isEmpty
                ? null
                : () {
                    Navigator.pop(dCtx);
                    _reuseSavedList(snap);
                  },
            icon: const Icon(Icons.playlist_add),
            label: const Text('Reutilizar lista'),
          ),
        ],
      ),
    );
  }

  // ── UI ──  // ── UI ──

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _boxesReady,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Compras')),
          body: SafeArea(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                _productsBox.listenable(),
                _listBox.listenable(),
                _savedBox.listenable(),
              ]),
              builder: (context, _) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSearchField(),
                      const SizedBox(height: 12),
                      _buildFrequentProducts(),
                      _buildCurrentList(),
                      const SizedBox(height: 12),
                      _buildSavedLists(),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchCtrl,
      onChanged: (value) => setState(() => _query = value),
      decoration: InputDecoration(
        hintText: 'Buscar produto ou item da lista...',
        prefixIcon: const Icon(Icons.search, size: 20),
        isDense: true,
        border: const OutlineInputBorder(),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear, size: 18),
                tooltip: 'Limpar busca',
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _query = '');
                },
              ),
      ),
    );
  }

  bool _matches(String? name) {
    final query = _query.trim();
    if (query.isEmpty) return true;
    return _norm(name ?? '').contains(_norm(query));
  }

  void _cleanupCtrls(Set<String> liveIds) {
    for (final id in _qtyCtrls.keys.toList()) {
      if (!liveIds.contains(id)) {
        _qtyCtrls.remove(id)?.dispose();
      }
    }
    for (final id in _qtyFocusNodes.keys.toList()) {
      if (!liveIds.contains(id)) {
        _qtyFocusNodes.remove(id)?.dispose();
      }
    }
  }

  Widget _buildCurrentList() {
    final items = _listItems;
    final visible = items.where((it) => _matches(_nameOf(it))).toList();
    final pending = visible.where((it) => it['isBought'] != true).toList();
    final bought = visible.where((it) => it['isBought'] == true).toList();

    double subtotal(List<Map<String, dynamic>> rows) => rows.fold<double>(
          0,
          (sum, item) => sum +
              _asDouble(item['price']) * _asDouble(item['quantity']),
        );

    final total = subtotal(items);
    final pendingTotal = subtotal(items.where((it) => it['isBought'] != true).toList());
    final boughtTotal = subtotal(items.where((it) => it['isBought'] == true).toList());

    final liveIds = items.map((e) => e['id'].toString()).toSet();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cleanupCtrls(liveIds));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Lista atual',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  tooltip: 'Salvar lista',
                  onPressed: _saveToDay,
                  icon: const Icon(Icons.save_outlined),
                ),
                IconButton(
                  tooltip: 'Finalizar compra',
                  onPressed: items.isEmpty ? null : _finishPurchase,
                  icon: const Icon(Icons.task_alt),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: _summaryMetric('Total estimado', _money(total))),
                      Expanded(child: _summaryMetric('Pendente', _money(pendingTotal))),
                      Expanded(child: _summaryMetric('Comprado', _money(boughtTotal))),
                    ],
                  ),
                  const Divider(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${items.length} itens',
                          style: const TextStyle(fontSize: 12)),
                      Text('${items.where((it) => it['isBought'] == true).length} de ${items.length} comprados',
                          style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: items.isEmpty
                        ? 0
                        : items.where((it) => it['isBought'] == true).length /
                            items.length,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
              ),
            ),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text('Adicione produtos pela busca acima.',
                      style: TextStyle(color: Colors.grey)),
                ),
              )
            else if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text('Nenhum item encontrado para "$_query".',
                      style: const TextStyle(color: Colors.grey)),
                ),
              )
            else ...[
              const SizedBox(height: 10),
              _sectionHeader('Pendentes', pending.length, pendingTotal,
                  icon: Icons.shopping_cart_outlined),
              if (pending.isEmpty)
                _emptySection('Tudo comprado nesta lista.')
              else
                ...pending.map(_buildListItem),
              const SizedBox(height: 10),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                initiallyExpanded: bought.isNotEmpty,
                title: Text('Comprados (${bought.length})',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(_money(boughtTotal),
                    style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                children: bought.map(_buildListItem).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summaryMetric(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10, color: Colors.grey[600])),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, int count, double total,
      {required IconData icon}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 7),
          Expanded(child: Text('$title ($count)',
              style: const TextStyle(fontWeight: FontWeight.w600))),
          Text(_money(total), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _emptySection(String message) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(message, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
      );

  Widget _buildListItem(Map<String, dynamic> item) {
    final id = item['id'].toString();
    final unit = (item['unit'] ?? '').toString().trim();
    final qty = _asDouble(item['quantity']);
    final price = _asDouble(item['price']);
    final lineTotal = price * qty;
    final bought = item['isBought'] == true;
    final step = _stepFor(unit);
    final bigStep = _isFractionalUnit(unit) ? 1.0 : 10.0;

    final focusNode = _focusNodeFor(id);
    final ctrl = _ctrlFor(id, qty);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Colors.black12)),
      ),
      child: Row(
        children: [
          SizedBox(
            height: 32,
            width: 32,
            child: Checkbox(
              value: bought,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (_) => _toggleBought(item),
            ),
          ),
          Expanded(
            // Toque no texto abre o formulário de nome/unidade/valor
            // (igual ao "Editar produto"). Sem quantidade aqui.
            child: InkWell(
              onTap: () => _showItemDialog(item),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // "1 kg coração de alcatra" (unidade cadastrada + nome)
                    Text(
                      _titleOf(item),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        decoration:
                            bought ? TextDecoration.lineThrough : null,
                        color: bought ? Colors.grey : null,
                      ),
                    ),
                    // "1,32 x R$ 55,98"
                    Text(
                      '${_fmtQty(qty)} x ${_money(price)}',
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),                    // Total do item
                    Text(
                      _money(lineTotal),
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            height: 30,
            width: 30,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 18,
              tooltip: 'Diminuir (segure p/ -1)',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => _bumpQty(item, -step),
              onLongPress: () => _bumpQty(item, -bigStep),
            ),
          ),
          // Campo de quantidade compacto (cabe "1,53").
          Tooltip(
            message: 'Quantidade — pode digitar fração, ex: 1,32',
            child: SizedBox(
              width: 48,
              child: TextField(
                controller: ctrl,
                focusNode: focusNode,
                textAlign: TextAlign.center,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(_qtyPriceChars),
                ],
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _onInlineQtyChanged(item),
                onSubmitted: (_) => _commitInlineQty(item),
              ),
            ),
          ),
          SizedBox(
            height: 30,
            width: 30,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 18,
              tooltip: 'Aumentar (segure p/ +1)',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => _bumpQty(item, step),
              onLongPress: () => _bumpQty(item, bigStep),
            ),
          ),
          SizedBox(
            height: 30,
            width: 30,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 19,
              tooltip: 'Retirar item da lista',
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              onPressed: () => _removeFromList(item),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSavedLists() {
    final saved = _savedLists;
    if (saved.isEmpty) return const SizedBox.shrink();

    return Card(
      child: ExpansionTile(
        initiallyExpanded: false,
        title: Text('Listas salvas (${saved.length})',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        subtitle: const Text('Abra uma lista para visualizar ou reutilizar.',
            style: TextStyle(fontSize: 12)),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        children: saved.map(_buildSavedRow).toList(),
      ),
    );
  }

  Widget _buildFrequentProducts() {
    final counts = <String, int>{};
    final samples = <String, Map<String, dynamic>>{};
    for (final saved in _savedLists) {
      final raw = saved['items'];
      if (raw is! List) continue;
      for (final value in raw.whereType<Map>()) {
        final item = Map<String, dynamic>.from(value);
        final name = _nameOf(item).trim();
        final unit = (item['unit'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final key = '${_norm(name)}|${_norm(unit)}';
        counts[key] = (counts[key] ?? 0) + 1;
        samples[key] = item;
      }
    }

    final ranked = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final top = ranked.take(6).toList();
    if (top.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Mais usados',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Atalhos baseados nas listas salvas.',
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: top.map((key) {
                final item = samples[key]!;
                final name = _nameOf(item);
                final unit = (item['unit'] ?? '').toString();
                final alreadyAdded = _listItems.any((current) =>
                    _norm(_nameOf(current)) == _norm(name) &&
                    _norm((current['unit'] ?? '').toString()) == _norm(unit));
                return ActionChip(
                  avatar: Icon(
                    alreadyAdded ? Icons.check : Icons.add,
                    size: 16,
                  ),
                  label: Text(name, overflow: TextOverflow.ellipsis),
                  onPressed: alreadyAdded
                      ? null
                      : () async {
                          final catalog = _products.where((product) =>
                              _norm(_nameOf(product)) == _norm(name) &&
                              _norm((product['unit'] ?? '').toString()) == _norm(unit));
                          final product = catalog.isEmpty
                              ? <String, dynamic>{
                                  'id': '',
                                  'name': name,
                                  'unit': unit,
                                  'price': _asDouble(item['price']),
                                }
                              : catalog.first;
                          if ((product['id'] ?? '').toString().isNotEmpty) {
                            await _addToList(product);
                          } else {
                            final newItem = <String, dynamic>{
                              'id': _newId(),
                              'productId': '',
                              'name': name,
                              'unit': unit,
                              'price': _asDouble(item['price']),
                              'quantity': 1.0,
                              'isBought': false,
                            };
                            await _listBox.put(newItem['id'], newItem);
                            unawaited(_cloudUpsertListItem(newItem));
                          }
                        },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedRow(Map<String, dynamic> snap) {
    final dayKey = (snap['day'] ?? snap['_key'] ?? '').toString();
    final total = _asDouble(snap['total']);
    final units = snap['units'] is num ? (snap['units'] as num).toInt() : 0;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Colors.black12)),
      ),
      child: Row(
        children: [
          Expanded(
            // Toque abre a lista salva (itens + total + excluir).
            child: InkWell(
              onTap: () => _openSavedList(snap),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _labelOfDayKey(dayKey),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '$units ${units == 1 ? 'item' : 'itens'} • ${_money(total)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 32,
            width: 32,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 20,
              tooltip: 'Remover lista salva',
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              onPressed: () => _confirmDeleteSavedList(snap),
            ),
          ),
        ],
      ),
    );
  }


}