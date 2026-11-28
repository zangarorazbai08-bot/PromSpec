import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/warehouse_fields.dart';

class WarehouseReceiptScreen extends StatefulWidget {
  const WarehouseReceiptScreen({super.key});

  static Future<bool?> open(BuildContext context) => Navigator.of(context)
      .push<bool>(
        MaterialPageRoute(builder: (_) => const WarehouseReceiptScreen()),
      );

  @override
  State<WarehouseReceiptScreen> createState() => _WarehouseReceiptScreenState();
}

class _WarehouseReceiptScreenState extends State<WarehouseReceiptScreen> {
  final _picker = ImagePicker();
  final _form = GlobalKey<FormState>();
  final _key = newOperationKey();
  final _supplier = TextEditingController();
  final _document = TextEditingController();
  final _notes = TextEditingController();
  final _photos = <String>[];
  final _lines = <_ReceiptLine>[];
  List<Map<String, dynamic>> _warehouses = [];
  List<Map<String, dynamic>> _catalog = [];
  List<dynamic> _warnings = [];
  int? _warehouse;
  bool _documentMode = false;
  bool _busy = false;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _run(() async {
      final replies = await Future.wait([
        WarehouseApi.warehouses(),
        MaterialsApi.list(),
      ]);
      if (!mounted) return;
      _warehouses = records(replies[0]['warehouses']);
      _catalog = records(replies[1]['materials']);
      _warehouse = _warehouses.firstOrNull?['id'] as int?;
      _ready = true;
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
      final recovered = await _picker.retrieveLostData();
      if (recovered.exception != null) throw recovered.exception!;
      await _append(recovered.files ?? []);
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _append(List<XFile> files) async {
    for (final file in files.take(8 - _photos.length)) {
      final bytes = await file.readAsBytes();
      if (bytes.length > 400000) {
        throw Exception(
          'Фото тым үлкен. Жақынырақ түсіріңіз немесе көлемі 400 КБ-қа дейінгі фото таңдаңыз.',
        );
      }
      final mime =
          file.mimeType ??
          (file.name.toLowerCase().endsWith('.png')
              ? 'image/png'
              : file.name.toLowerCase().endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg');
      if (!['image/png', 'image/webp', 'image/jpeg'].contains(mime)) {
        throw Exception('JPEG, PNG немесе WebP фотосын таңдаңыз.');
      }
      if (mounted) {
        setState(() => _photos.add('data:$mime;base64,${base64Encode(bytes)}'));
      }
    }
  }

  Future<void> _capture(bool gallery) => _run(() async {
    if (gallery) {
      final files = await _picker.pickMultiImage(
        maxWidth: 1400,
        imageQuality: 70,
      );
      await _append(files);
    } else {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1400,
        imageQuality: 70,
      );
      if (file != null) await _append([file]);
    }
  });

  Future<void> _analyze() => _run(() async {
    final response = await WarehouseApi.analyze(
      _photos,
      _documentMode ? 'document' : 'product',
    );
    if (!mounted) return;
    final items = records(response['items']);
    if (items.isEmpty) {
      throw Exception(
        'Материал анықталмады. Жапсырманы жақыннан түсіріңіз немесе қолмен енгізіңіз.',
      );
    }
    final previous = [..._lines];
    _lines.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final line in previous) {
        line.dispose();
      }
    });
    for (final row in items) {
      final name = row['name']?.toString() ?? '';
      final unit = row['unit']?.toString() ?? '';
      final match = _catalog
          .where(
            (item) =>
                item['name'].toString().trim().toLowerCase() ==
                    name.trim().toLowerCase() &&
                (unit.isEmpty ||
                    item['unit'].toString().trim().toLowerCase() ==
                        unit.trim().toLowerCase()) &&
                (row['color'] == null ||
                    item['color'].toString().toLowerCase() ==
                        row['color'].toString().toLowerCase()),
          )
          .toList();
      _lines.add(
        _ReceiptLine(row, match.length == 1 ? match.single['id'] as int : null),
      );
    }
    if (_documentMode) {
      _supplier.text = response['supplier']?.toString() ?? _supplier.text;
      _document.text =
          response['document_number']?.toString() ?? _document.text;
    }
    _warnings = response['warnings'] as List? ?? [];
  });

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _warehouse == null || _lines.isEmpty) {
      return;
    }
    await _run(() async {
      final response = await WarehouseApi.receive({
        'operation_key': _key,
        'warehouse_id': _warehouse,
        'photos': _photos,
        'supplier': _supplier.text,
        'document_number': _document.text,
        'notes': _notes.text,
        'items': _lines
            .map(
              (line) => {
                'material_id': line.materialId,
                'name': line.name.text,
                'unit': line.unit.text,
                'color': line.color.text,
                'category': line.category,
                'quantity': parseQuantity(line.quantity.text),
                'document_quantity': _documentMode
                    ? parseQuantity(line.expected.text)
                    : null,
              },
            )
            .toList(),
      });
      if (!mounted) return;
      final result = records(response['result']);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.check_circle_outline),
          title: const Text('Қоймаға қабылданды'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in result)
                  ListTile(
                    title: Text('${item['name']}'),
                    subtitle: Text(
                      '${formatAmount(item['before'])} → ${formatAmount(item['after'])} ${item['unit']}'
                      '${item['difference'] != null && amount(item['difference']) != 0 ? ' · айырма ${formatAmount(item['difference'])}' : ''}',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Дайын'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    });
  }

  @override
  void dispose() {
    _supplier.dispose();
    _document.dispose();
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Қоймаға қабылдау')),
      bottomNavigationBar: _ready && _lines.isNotEmpty
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text('Қабылдау · ${_lines.length} жол'),
              ),
            )
          : null,
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (!_ready && !_busy)
              OutlinedButton(
                onPressed: _load,
                child: const Text('Қайта жүктеу'),
              ),
            if (_ready) ...[
              DropdownButtonFormField<int>(
                initialValue: _warehouse,
                decoration: const InputDecoration(labelText: 'Қойма'),
                items: _warehouses
                    .map(
                      (row) => DropdownMenuItem(
                        value: row['id'] as int,
                        child: Text('${row['name']}'),
                      ),
                    )
                    .toList(),
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _warehouse = value),
              ),
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.inventory_2_outlined),
                    label: Text('Тауар'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.description_outlined),
                    label: Text('Жүкқұжат'),
                  ),
                ],
                selected: {_documentMode},
                onSelectionChanged: _busy
                    ? null
                    : (selection) =>
                          setState(() => _documentMode = selection.single),
              ),
              const SizedBox(height: 12),
              Text(
                _documentMode
                    ? 'Құжат беттерін ретімен қосыңыз.'
                    : 'Тауарды және оның жапсырмасын түсіріңіз.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy || _photos.length == 8
                        ? null
                        : () => _capture(false),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(
                      _photos.isEmpty ? 'Фото түсіру' : 'Тағы түсіру',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy || _photos.length == 8
                        ? null
                        : () => _capture(true),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Галерея'),
                  ),
                ],
              ),
              if (_photos.isNotEmpty) ...[
                SizedBox(
                  height: 95,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _photos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) => Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(
                            base64Decode(_photos[index].split(',').last),
                            height: 95,
                            width: 95,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox(
                              width: 95,
                              height: 95,
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          child: IconButton.filledTonal(
                            tooltip: 'Фотосуретті алып тастау',
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: _busy
                                ? null
                                : () => setState(() => _photos.removeAt(index)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _analyze,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text('AI арқылы оқу · ${_photos.length} фото'),
                ),
              ],
              for (final warning in _warnings) Text('• $warning'),
              if (_documentMode) ...[
                TextField(
                  controller: _supplier,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Жеткізуші'),
                ),
                TextField(
                  controller: _document,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Құжат нөмірі'),
                ),
              ],
              const SizedBox(height: 16),
              if (_lines.isNotEmpty)
                Text(
                  'Тексерілетін материалдар',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              for (final line in _lines) _lineCard(line),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => setState(
                          () => _lines.add(_ReceiptLine(const {}, null)),
                        ),
                  icon: const Icon(Icons.add),
                  label: const Text('Материалды қолмен қосу'),
                ),
              ),
              if (_lines.isNotEmpty)
                TextField(
                  controller: _notes,
                  enabled: !_busy,
                  maxLength: 500,
                  decoration: const InputDecoration(labelText: 'Ескертпе'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _lineCard(_ReceiptLine line) => Card(
    key: ObjectKey(line),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  line.name.text.isEmpty ? 'Материал' : line.name.text,
                ),
              ),
              IconButton(
                tooltip: 'Жолды жою',
                icon: const Icon(Icons.close),
                onPressed: _busy
                    ? null
                    : () {
                        setState(() => _lines.remove(line));
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => line.dispose(),
                        );
                      },
              ),
            ],
          ),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: line.materialId ?? -1,
            decoration: const InputDecoration(labelText: 'Қойма каталогы'),
            items: [
              const DropdownMenuItem(value: -1, child: Text('Жаңа материал')),
              for (final item in _catalog)
                DropdownMenuItem(
                  value: item['id'] as int,
                  child: Text(
                    '${item['name']} · ${item['unit']}${item['color'] == null ? '' : ' · ${item['color']}'}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(
                    () => line.materialId = value == -1 ? null : value,
                  ),
          ),
          if (line.materialId == null) ...[
            TextFormField(
              controller: line.name,
              enabled: !_busy,
              maxLength: 160,
              decoration: const InputDecoration(labelText: 'Материал атауы'),
              validator: (value) =>
                  value!.trim().isEmpty ? 'Атауын жазыңыз' : null,
            ),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: line.unit,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Өлшем бірлігі',
                    ),
                    validator: (value) =>
                        value!.trim().isEmpty ? 'Бірлігін жазыңыз' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: line.color,
                    enabled: !_busy,
                    decoration: const InputDecoration(labelText: 'Түсі'),
                  ),
                ),
              ],
            ),
          ],
          if (_documentMode)
            TextFormField(
              controller: line.expected,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Құжаттағы саны'),
              validator: (value) =>
                  value!.isNotEmpty && parseQuantity(value) == null
                  ? 'Санды тексеріңіз'
                  : null,
            ),
          TextFormField(
            controller: line.quantity,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Нақты қабылданатын саны',
            ),
            validator: (value) => parseQuantity(value ?? '') == null
                ? 'Оң сан енгізіңіз (2 ондыққа дейін)'
                : null,
          ),
        ],
      ),
    ),
  );
}

class _ReceiptLine {
  _ReceiptLine(Map<String, dynamic> row, this.materialId)
    : name = TextEditingController(text: row['name']?.toString()),
      unit = TextEditingController(text: row['unit']?.toString()),
      color = TextEditingController(text: row['color']?.toString()),
      expected = TextEditingController(text: row['quantity']?.toString()),
      quantity = TextEditingController(text: row['quantity']?.toString()),
      category = row['category']?.toString();

  int? materialId;
  final TextEditingController name, unit, color, expected, quantity;
  final String? category;

  void dispose() {
    for (final controller in [name, unit, color, expected, quantity]) {
      controller.dispose();
    }
  }
}
