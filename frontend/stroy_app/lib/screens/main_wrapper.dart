import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/translations.dart';
import '../core/warehouse_fields.dart';
import '../core/workspace.dart';
import '../providers/auth_provider.dart';
import 'warehouse_receipt_screen.dart';
import 'workspace_call_screen.dart';

class MainWrapper extends StatefulWidget {
  const MainWrapper({super.key, required this.child});
  final Widget child;

  @override
  State<MainWrapper> createState() => _MainWrapperState();
}

class _MainWrapperState extends State<MainWrapper> with WidgetsBindingObserver {
  Timer? _timer;
  bool _polling = false;
  bool _foreground = true;
  DateTime? _lastTaskCheck;
  int _unread = 0;
  final _seenCalls = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _poll();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _poll();
  }

  Future<void> _poll() async {
    if (!mounted || !_foreground || _polling) return;
    final auth = context.read<AuthProvider>();
    final account = auth.user;
    if (account == null || auth.isLocked || account['role'] == 'client') return;
    _polling = true;
    try {
      if (_lastTaskCheck == null ||
          DateTime.now().difference(_lastTaskCheck!) >
              const Duration(seconds: 12)) {
        _lastTaskCheck = DateTime.now();
        final replies = await Future.wait([
          WorkspaceApi.get('tasks'),
          WorkspaceApi.get('notices'),
        ]);
        final list = records(replies[0]['tasks']);
        final notices = records(replies[1]['notices']);
        if (!mounted || auth.user?['id'] != account['id']) return;
        final count = list
            .where(
              (task) =>
                  task['assignee_id'] == account['id'] &&
                  task['read_at'] == null,
            )
            .length;
        final unread =
            count + notices.where((notice) => notice['read_at'] == null).length;
        if (unread != _unread) setState(() => _unread = unread);
      }
      final role = account['role'];
      if (role != 'general_director' &&
          !(role == 'director' && account['ai_enabled'] == true)) {
        return;
      }
      final calls = records((await WorkspaceApi.get('calls'))['calls']);
      if (!mounted ||
          auth.user?['id'] != account['id'] ||
          auth.isLocked ||
          !_foreground) {
        return;
      }
      if (calls.any(
        (call) =>
            call['state'] == 'accepted' ||
            (call['state'] == 'ringing' && call['caller_id'] == account['id']),
      )) {
        return;
      }
      final incoming = calls
          .where(
            (call) =>
                call['state'] == 'ringing' &&
                call['callee_id'] == account['id'] &&
                !_seenCalls.contains(call['id']),
          )
          .firstOrNull;
      if (incoming == null) return;
      final id = incoming['id'] as int;
      _seenCalls.add(id);
      var consent = false;
      final answer = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            icon: const Icon(Icons.call),
            title: Text('${incoming['caller_name']} қоңырау шалып жатыр'),
            content: incoming['caller_consent'] != true
                ? null
                : SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('AI тапсырмасы үшін жазуға келісемін'),
                    subtitle: const Text(
                      'Екі тарап келіскенде ғана жазба өңделеді.',
                    ),
                    value: consent,
                    onChanged: (value) => update(() => consent = value),
                  ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Қабылдамау'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Жауап беру'),
              ),
            ],
          ),
        ),
      );
      if (!mounted || auth.user?['id'] != account['id']) return;
      await WorkspaceApi.patch('calls/$id', {
        'action': answer == true ? 'accept' : 'end',
        'consent': consent,
      });
      if (answer == true && mounted) {
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => WorkspaceCallScreen(call: incoming, caller: false),
          ),
        );
      }
    } catch (error) {
      debugPrint('Workspace refresh: ${displayError(error)}');
    } finally {
      _polling = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final receive = [
      'storekeeper',
      'admin',
      'director',
      'general_director',
    ].contains(user['role']);
    final worker = user['role'] == 'worker';
    final path = GoRouterState.of(context).uri.path;
    final routes = worker
        ? const ['/workspace', '/profile']
        : const ['/', '/requests', '/materials', '/workspace', '/profile'];
    final selected = routes.indexOf(path);
    return Scaffold(
      body: widget.child,
      floatingActionButton: receive && (path == '/materials' || path == '/')
          ? FloatingActionButton(
              tooltip: 'Қоймаға қабылдау',
              onPressed: () async {
                final saved = await WarehouseReceiptScreen.open(context);
                if (saved == true && context.mounted && path != '/materials') {
                  context.go('/materials');
                }
              },
              child: const Icon(Icons.add_a_photo_outlined),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected < 0 ? 0 : selected,
        onDestinationSelected: (index) => context.go(routes[index]),
        destinations: [
          if (!worker) ...[
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: 'nav_home'.tr(context),
            ),
            NavigationDestination(
              icon: const Icon(Icons.assignment_outlined),
              selectedIcon: const Icon(Icons.assignment),
              label: 'nav_requests'.tr(context),
            ),
            NavigationDestination(
              icon: const Icon(Icons.inventory_2_outlined),
              selectedIcon: const Icon(Icons.inventory_2),
              label: 'nav_materials'.tr(context),
            ),
          ],
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              child: const Icon(Icons.task_alt),
            ),
            label: 'Істер',
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: 'nav_profile'.tr(context),
          ),
        ],
      ),
    );
  }
}
