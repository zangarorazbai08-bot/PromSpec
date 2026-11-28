import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api.dart';
import '../core/warehouse_fields.dart';
import '../core/waybill_pdf.dart';

class WarehouseRequestCreate extends StatefulWidget {
  const WarehouseRequestCreate({super.key});

  @override
  State<WarehouseRequestCreate> createState() => _CreateState();
}

class _CreateState extends State<WarehouseRequestCreate> {
  final _notes = TextEditingController();
  final _form = GlobalKey<FormState>();
  final _lines = <_RequestLine>[_RequestLine()];
  List<Map<String, dynamic>> _projects = [];
  List<Map<String, dynamic>> _materials = [];
  int? _project;
  DateTime? _needed;
  bool _waybill = true;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Future.wait([
        WarehouseApi.projects(),
        MaterialsApi.list(),
      ]);
      if (!mounted) return;
      setState(() {
        _projects = records(data[0]['projects'])
            .where((project) => project['status'] == 'active')
            .toList();
        _materials = records(data[1]['materials']);
        _project = _projects.firstOrNull?['id'] as int?;
        if (_projects.isEmpty) _error = 'Алдымен белсенді нысан қосыңыз.';
      });
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _needed ?? now,
      firstDate: DateUtils.dateOnly(now),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (!mounted || day == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (!mounted || time == null) return;
    setState(
      () => _needed = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _project == null) return;
    if (_lines.map((line) => line.material).toSet().length != _lines.length) {
      setState(() => _error = 'Қайталанған материалды бір жолға біріктіріңіз.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await RequestsApi.create({
        'project_id': _project,
        'request_type': 'issuance',
        'notes': _notes.text.trim(),
        'needed_at': _needed?.toUtc().toIso8601String(),
        'waybill_required': _waybill,
        'items': _lines
            .map(
              (line) => {
                'material_id': line.material,
                'quantity': parseQuantity(line.quantity.text),
              },
            )
            .toList(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final line in _lines) {
      line.quantity.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Қоймаға жаңа өтінім')),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(12),
      child: FilledButton.icon(
        onPressed: _loading || _saving || _project == null ? null : _save,
        icon: const Icon(Icons.send_outlined),
        label: const Text('Қоймашыға жіберу'),
      ),
    ),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_loading || _saving) const LinearProgressIndicator(),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (!_loading && _projects.isEmpty)
            TextButton(onPressed: _load, child: const Text('Қайта жүктеу')),
          if (_projects.isNotEmpty) ...[
            DropdownButtonFormField<int>(
              initialValue: _project,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Нысан'),
              items: [
                for (final row in _projects)
                  DropdownMenuItem(
                    value: row['id'] as int,
                    child: Text('${row['name']}'),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _project = value),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(
                _needed == null
                    ? 'Қашан керек?'
                    : DateFormat('dd.MM.yyyy HH:mm').format(_needed!),
              ),
              trailing: _needed == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Күнді алып тастау',
                      onPressed: _saving
                          ? null
                          : () => setState(() => _needed = null),
                    ),
              onTap: _saving ? null : _pickDate,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _waybill,
              title: const Text('Жүкқұжат керек'),
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _waybill = value),
            ),
            for (final line in _lines)
              Card(
                key: ObjectKey(line),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: line.material,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Материал',
                              ),
                              items: [
                                for (final row in _materials)
                                  DropdownMenuItem(
                                    value: row['id'] as int,
                                    child: Text(
                                      '${row['name']} · ${row['unit']}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: _saving
                                  ? null
                                  : (value) =>
                                        setState(() => line.material = value),
                              validator: (value) =>
                                  value == null ? 'Материалды таңдаңыз' : null,
                            ),
                          ),
                          if (_lines.length > 1)
                            IconButton(
                              tooltip: 'Жолды жою',
                              icon: const Icon(Icons.close),
                              onPressed: _saving
                                  ? null
                                  : () {
                                      setState(() => _lines.remove(line));
                                      WidgetsBinding.instance
                                          .addPostFrameCallback(
                                            (_) => line.quantity.dispose(),
                                          );
                                    },
                            ),
                        ],
                      ),
                      TextFormField(
                        controller: line.quantity,
                        enabled: !_saving,
                        decoration: const InputDecoration(
                          labelText: 'Керек саны',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (value) => parseQuantity(value ?? '') == null
                            ? 'Оң сан енгізіңіз'
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving || _lines.length >= 200
                    ? null
                    : () => setState(() => _lines.add(_RequestLine())),
                icon: const Icon(Icons.add),
                label: const Text('Тағы материал қосу'),
              ),
            ),
            TextField(
              controller: _notes,
              enabled: !_saving,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Ескертпе'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _RequestLine {
  int? material;
  final quantity = TextEditingController();
}

class WarehouseRequestDetails extends StatefulWidget {
  const WarehouseRequestDetails({
    super.key,
    required this.id,
    required this.role,
  });
  final int id;
  final String role;

  @override
  State<WarehouseRequestDetails> createState() => _DetailsState();
}

class _DetailsState extends State<WarehouseRequestDetails> {
  final _issueForm = GlobalKey<FormState>();
  final _counts = <int, TextEditingController>{};
  List<Map<String, dynamic>> _warehouses = [];
  Map<String, dynamic>? _request;
  bool _busy = false;
  bool _changed = false;
  String? _error;
  int? _warehouse;
  String _dispatchKey = newOperationKey();

  bool get _canIssue => ['storekeeper', 'admin'].contains(widget.role);

  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  Future<void> _load() async {
    final reply = await RequestsApi.details(widget.id);
    final warehouses = _canIssue
        ? records((await WarehouseApi.warehouses())['warehouses'])
        : <Map<String, dynamic>>[];
    if (!mounted) return;
    final request = Map<String, dynamic>.from(reply['request'] as Map);
    final items = records(request['items']);
    for (final item in items) {
      final id = item['id'] as int;
      final left = amount(item['quantity']) - amount(item['issued_quantity']);
      final reserved = amount(item['reserved_quantity']);
      final controller = _counts.putIfAbsent(id, TextEditingController.new);
      controller.text = left > 0 && reserved > 0 ? formatAmount(reserved) : '';
    }
    setState(() {
      _request = request;
      _warehouses = warehouses;
      _warehouse =
          request['warehouse_id'] as int? ??
          warehouses.firstOrNull?['id'] as int?;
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

  Future<void> _dispatch(List<Map<String, dynamic>> items) async {
    if (!_issueForm.currentState!.validate()) return;
    final lines = [
      for (final item in items)
        if (parseQuantity(_counts[item['id']]!.text) case final value?)
          {'id': item['id'], 'quantity': value},
    ];
    if (lines.isEmpty) {
      setState(() => _error = 'Берілетін нақты санды енгізіңіз.');
      return;
    }
    await _run(() async {
      await RequestsApi.dispatch(widget.id, {
        'operation_key': _dispatchKey,
        'items': lines,
      });
      _changed = true;
      await _load();
      _dispatchKey = newOperationKey();
    });
  }

  Future<void> _confirmReceipt() async {
    var notes = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Материалды қабылдауды растау'),
        content: TextField(
          onChanged: (value) => notes = value,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Айырма болса, осында жазыңыз',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Бас тарту'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Растау'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await RequestsApi.confirm(widget.id, notes: notes.trim());
      _changed = true;
      await _load();
    });
  }

  @override
  void dispose() {
    for (final count in _counts.values) {
      count.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final items = records(request?['items']);
    final open = [
      'pending',
      'processing',
      'approved',
    ].contains(request?['status']);
    final accepted =
        request?['status'] == 'approved' && request?['warehouse_id'] != null;
    final dispatches = records(request?['dispatches']);
    return Scaffold(
      appBar: AppBar(
        title: Text(request?['request_number']?.toString() ?? 'Өтінім'),
        leading: BackButton(onPressed: () => Navigator.pop(context, _changed)),
      ),
      body: Form(
        key: _issueForm,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (request == null && !_busy)
              TextButton(
                onPressed: () => _run(_load),
                child: const Text('Қайта жүктеу'),
              ),
            if (request != null) ...[
              Text(
                '${request['project_name']}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('Прораб · ${request['foreman_name']}'),
              if (request['needed_at'] != null)
                Text(
                  'Керек уақыты · ${DateFormat('dd.MM.yyyy HH:mm').format(DateTime.parse(request['needed_at']).toLocal())}',
                ),
              if ((request['notes']?.toString() ?? '').isNotEmpty)
                Text('${request['notes']}'),
              if (request['waybill_required'] == true)
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.description_outlined),
                  title: Text('Жүкқұжат сұралған'),
                ),
              const SizedBox(height: 12),
              if (_canIssue && open && !accepted) ...[
                DropdownButtonFormField<int>(
                  initialValue: _warehouse,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Қай қоймадан'),
                  items: [
                    for (final row in _warehouses)
                      DropdownMenuItem(
                        value: row['id'] as int,
                        child: Text('${row['name']}'),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _warehouse = value),
                ),
                FilledButton(
                  onPressed: _busy || _warehouse == null
                      ? null
                      : () => _run(() async {
                          await RequestsApi.accept(widget.id, _warehouse!);
                          _changed = true;
                          await _load();
                        }),
                  child: const Text('Қабылдау және резервтеу'),
                ),
              ],
              for (final item in items)
                _item(item, canEdit: _canIssue && accepted),
              if (_canIssue && accepted)
                FilledButton.icon(
                  onPressed: _busy ? null : () => _dispatch(items),
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: const Text('Берілді'),
                ),
              if (request['status'] == 'issued' && widget.role == 'foreman')
                FilledButton.icon(
                  onPressed: _busy ? null : _confirmReceipt,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Алғанымды растаймын'),
                ),
              if ((request['receipt_notes']?.toString() ?? '').isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.note_outlined),
                  title: const Text('Прорабтың ескертпесі'),
                  subtitle: Text('${request['receipt_notes']}'),
                ),
              if (dispatches.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Беру тарихы',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final dispatch in dispatches)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.local_shipping_outlined),
                      title: Text(
                        '${dispatch['number']} · ${records(dispatch['items']).length} материал',
                      ),
                      subtitle: Text('${dispatch['warehouse']}'),
                      trailing: dispatch['waybill_required'] != true
                          ? null
                          : IconButton(
                              tooltip: 'Жүкқұжат PDF жүктеу',
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              onPressed: _busy
                                  ? null
                                  : () => _run(() => shareWaybill(dispatch)),
                            ),
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _item(Map<String, dynamic> item, {required bool canEdit}) {
    final left = amount(item['quantity']) - amount(item['issued_quantity']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${item['material_name']}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'Сұралды ${formatAmount(item['quantity'])} · Берілді ${formatAmount(item['issued_quantity'])} · Қалды ${formatAmount(left)} ${item['unit']}',
            ),
            if (amount(item['reserved_quantity']) > 0)
              Text(
                'Резервте ${formatAmount(item['reserved_quantity'])} ${item['unit']}',
              ),
            if (canEdit && left > 0)
              TextFormField(
                key: ValueKey(item['id']),
                controller: _counts[item['id']],
                enabled: !_busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Қазір берілетін саны',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  final count = parseQuantity(value);
                  return count == null || amount(count) > left + 0.00001
                      ? 'Қалған санды тексеріңіз'
                      : null;
                },
              ),
          ],
        ),
      ),
    );
  }
}
