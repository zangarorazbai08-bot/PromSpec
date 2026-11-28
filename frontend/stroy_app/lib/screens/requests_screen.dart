import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/warehouse_fields.dart';
import '../providers/auth_provider.dart';
import 'warehouse_request_screens.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  static const _statuses = {
    'pending': 'Жаңа',
    'processing': 'Өңделуде',
    'approved': 'Қабылданды',
    'issued': 'Берілді',
    'confirmed': 'Алып кетті',
    'rejected': 'Қабылданбады',
  };
  var _rows = <Map<String, dynamic>>[];
  bool _loading = true;
  String _filter = '';
  String _search = '';
  String? _error;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final version = ++_version;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await RequestsApi.list(
        status: _filter.isEmpty ? null : _filter,
      );
      if (mounted && version == _version) {
        setState(() => _rows = records(data['requests']));
      }
    } catch (error) {
      if (mounted && version == _version) {
        setState(() {
          _rows = [];
          _error = displayError(error);
        });
      }
    } finally {
      if (mounted && version == _version) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const WarehouseRequestCreate()),
    );
    if (created == true && mounted) {
      _filter = '';
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthProvider>().user?['role']?.toString() ?? '';
    final canCreate = ['foreman', 'admin'].contains(role);
    final visible = _rows
        .where(
          (row) =>
              [
                row['request_number'],
                row['project_name'],
                row['foreman_name'],
                row['material'],
                row['title'],
              ].whereType<String>().any(
                (text) => text.toLowerCase().contains(_search),
              ),
        )
        .toList();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Өтінімдер'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            tooltip: 'Жаңарту',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Нөмір, нысан немесе материал',
              ),
              onChanged: (value) =>
                  setState(() => _search = value.trim().toLowerCase()),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final filter in {'': 'Барлығы', ..._statuses}.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(filter.value),
                      selected: _filter == filter.key,
                      onSelected: (_) {
                        _filter = filter.key;
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (_error != null)
                    ListTile(
                      title: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      trailing: TextButton(
                        onPressed: _load,
                        child: const Text('Қайта көру'),
                      ),
                    ),
                  if (_error == null && !_loading && visible.isEmpty)
                    const ListTile(
                      leading: Icon(Icons.inbox_outlined),
                      title: Text('Өтінім табылмады'),
                    ),
                  for (final row in visible)
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        onTap: () async {
                          await Navigator.of(context).push<bool>(
                            MaterialPageRoute(
                              builder: (_) => WarehouseRequestDetails(
                                id: row['id'] as int,
                                role: role,
                              ),
                            ),
                          );
                          if (mounted) await _load();
                        },
                        leading: Icon(switch (row['status']) {
                          'approved' => Icons.inventory_outlined,
                          'issued' ||
                          'confirmed' => Icons.local_shipping_outlined,
                          'rejected' => Icons.block,
                          _ => Icons.assignment_outlined,
                        }, color: theme.colorScheme.primary),
                        title: Text(
                          '${row['request_number']} · ${row['project_name']}',
                        ),
                        subtitle: Text(
                          [
                            if (row['material'] != null)
                              '${row['material']} · ${row['quantity']}',
                            if ((row['items_count'] as int? ?? 0) > 1)
                              'Тағы ${(row['items_count'] as int) - 1} материал',
                            _statuses[row['status']] ?? '${row['status']}',
                            if (row['waybill_required'] == true) 'Жүкқұжат',
                          ].join(' • '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (canCreate)
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                  label: const Text('Қоймаға өтінім жіберу'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
