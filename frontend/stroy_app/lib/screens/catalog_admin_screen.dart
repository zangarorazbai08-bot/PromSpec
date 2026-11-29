import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/warehouse_fields.dart';

class CatalogAdminScreen extends StatefulWidget {
  const CatalogAdminScreen({super.key});

  @override
  State<CatalogAdminScreen> createState() => _CatalogAdminState();
}

class _CatalogAdminState extends State<CatalogAdminScreen> {
  List<Map<String, dynamic>> _listings = [], _inquiries = [];
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await Future.wait([
        Api.request('/catalog/manage'),
        Api.request('/catalog/inquiries'),
      ]);
      if (mounted) {
        setState(() {
          _listings = records(data[0]['listings']);
          _inquiries = records(data[1]['inquiries']);
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish(Map<String, dynamic> row, bool value) async {
    try {
      await Api.request(
        '/catalog/listings/${row['id']}',
        method: 'PATCH',
        body: {'published': value},
      );
      if (mounted) await _reload();
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Пәтерлер каталогы')),
    body: RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      final saved = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(builder: (_) => const _NewListing()),
                      );
                      if (saved == true && mounted) await _reload();
                    },
              icon: const Icon(Icons.add),
              label: const Text('Дайын нысанды қосу'),
            ),
          ),
          const SizedBox(height: 12),
          for (final item in _listings)
            Card(
              child: SwitchListTile(
                value: item['published'] == true,
                title: Text('${item['name']}'),
                subtitle: Text(
                  '${item['city']} · ${item['demo_key'] == null ? '' : 'Демо · '}${item['price_from']} ₸ · ${item['published'] == true ? 'Жарияланған' : 'Жоба'}',
                ),
                onChanged: _busy ? null : (value) => _publish(item, value),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'Клиент өтініштері',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (!_busy && _inquiries.isEmpty)
            const ListTile(title: Text('Жаңа өтініштер жоқ')),
          for (final row in _inquiries)
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text('${row['name']}'),
                subtitle: SelectableText('${row['topic']}\n${row['phone']}'),
              ),
            ),
        ],
      ),
    ),
  );
}

class _NewListing extends StatefulWidget {
  const _NewListing();

  @override
  State<_NewListing> createState() => _NewListingState();
}

class _NewListingState extends State<_NewListing> {
  final Map<String, String> _values = {};
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.request(
        '/catalog/listings',
        method: 'POST',
        body: {
          ..._values,
          'rooms': (_values['rooms'] ?? '')
              .split(',')
              .map((room) => int.tryParse(room.trim()))
              .toList(),
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const fields = {
      'name': 'Тұрғын үй кешені',
      'city': 'Қала',
      'address': 'Мекенжайы',
      'price_from': 'Бағасы, теңгеден',
      'price_per_m2': '1 м² бағасы, теңге',
      'completion_year': 'Пайдалануға берілген жылы',
      'rooms': 'Бөлмелер (мысалы, 1, 2, 3)',
      'description': 'Сипаттамасы',
      'image_url': 'Нысан фотосының HTTPS сілтемесі',
      'floorplan_url': 'Пәтер жоспарының HTTPS сілтемесі',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Жаңа нысан')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          for (final field in fields.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                enabled: !_busy,
                onChanged: (value) => _values[field.key] = value,
                keyboardType:
                    [
                      'price_from',
                      'price_per_m2',
                      'completion_year',
                    ].contains(field.key)
                    ? TextInputType.number
                    : TextInputType.text,
                decoration: InputDecoration(labelText: field.value),
              ),
            ),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Жоба ретінде сақтау'),
          ),
        ],
      ),
    );
  }
}
