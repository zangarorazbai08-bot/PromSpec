import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/warehouse_fields.dart';

class WarehouseAdjustmentScreen extends StatefulWidget {
  const WarehouseAdjustmentScreen({
    super.key,
    required this.warehouse,
    required this.warehouses,
    required this.item,
  });
  final int warehouse;
  final List<Map<String, dynamic>> warehouses;
  final Map<String, dynamic> item;

  @override
  State<WarehouseAdjustmentScreen> createState() => _AdjustmentState();
}

class _AdjustmentState extends State<WarehouseAdjustmentScreen> {
  final _form = GlobalKey<FormState>();
  final _notes = TextEditingController();
  final _count = TextEditingController();
  final _key = newOperationKey();
  String _kind = 'return';
  int? _destination;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _count.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await WarehouseApi.adjust({
        'operation_key': _key,
        'warehouse_id': widget.warehouse,
        'destination_id': _destination,
        'material_id': widget.item['id'],
        'type': _kind,
        'notes': _notes.text,
        'quantity': _kind == 'count' && _count.text.trim() == '0'
            ? '0'
            : parseQuantity(_count.text),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${result['material']} · ${formatAmount(result['before'])} → ${formatAmount(result['after'])} ${result['unit']}',
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Қойма операциясы')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_saving) const LinearProgressIndicator(),
          Text(
            '${widget.item['name']}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            'Қалдық · ${formatAmount(widget.item['current_quantity'])} ${widget.item['unit']}',
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'Түрі'),
            items: const [
              DropdownMenuItem(
                value: 'return',
                child: Text('Нысаннан қайтару'),
              ),
              DropdownMenuItem(
                value: 'transfer',
                child: Text('Басқа қоймаға өткізу'),
              ),
              DropdownMenuItem(value: 'count', child: Text('Түгендеу')),
            ],
            onChanged: _saving
                ? null
                : (value) => setState(() => _kind = value!),
          ),
          if (_kind == 'transfer') ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _destination,
              decoration: const InputDecoration(labelText: 'Алушы қойма'),
              items: [
                for (final row in widget.warehouses.where(
                  (row) => row['id'] != widget.warehouse,
                ))
                  DropdownMenuItem(
                    value: row['id'] as int,
                    child: Text('${row['name']}'),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _destination = value),
              validator: (value) => value == null ? 'Қойманы таңдаңыз' : null,
            ),
          ],
          const SizedBox(height: 10),
          TextFormField(
            controller: _count,
            enabled: !_saving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _kind == 'count'
                  ? 'Түгендеудегі нақты қалдық'
                  : 'Саны',
            ),
            validator: (value) =>
                (_kind == 'count' && value?.trim() == '0') ||
                    parseQuantity(value ?? '') != null
                ? null
                : 'Дұрыс сан енгізіңіз',
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _notes,
            enabled: !_saving,
            maxLines: 2,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Себебі немесе нысан'),
            validator: (value) =>
                (value?.trim().isEmpty ?? true) ? 'Себебін жазыңыз' : null,
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check),
            label: const Text('Операцияны растау'),
          ),
        ],
      ),
    ),
  );
}
