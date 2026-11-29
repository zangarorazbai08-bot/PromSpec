import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/translations.dart';
import '../core/warehouse_fields.dart';
import '../core/workspace.dart';
import '../providers/auth_provider.dart';
import 'warehouse_receipt_screen.dart';
import 'workspace_call_screen.dart';
import 'executive_meeting_screen.dart';
import 'agenda_conversation_screen.dart';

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
  DateTime? _lastReminderCheck;
  int _unread = 0;
  final _seenCalls = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AgendaNotifications.pendingAnswer.addListener(_answerReminder);
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) { _answerReminder(); _poll(); }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) { _answerReminder(); _poll(); }
  }

  void _answerReminder() {
    if (!mounted || !_foreground || _polling) return;
    unawaited(_poll());
  }

  Future<void> _poll() async {
    if (!mounted || !_foreground || _polling) return;
    final auth = context.read<AuthProvider>();
    final account = auth.user;
    if (account == null || auth.isLocked || account['role'] == 'client') return;
    _polling = true;
    try {
      final reminderId = AgendaNotifications.pendingAnswer.value;
      if (reminderId != null && canUseExecutiveAssistant(account)) {
        AgendaNotifications.pendingAnswer.value = null;
        final response = await WorkspaceApi.get('agenda/$reminderId');
        if (!mounted || auth.isLocked || auth.user?['id'] != account['id']) return;
        await WorkspaceApi.patch('agenda/$reminderId/reminder', {});
        if (mounted) await _openReminderConversation(Map<String, dynamic>.from(response['event'] as Map));
        return;
      }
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
      if (!canUseExecutiveAssistant(account)) return;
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
      if (incoming == null) {
        if (await _checkIncomingMeeting(auth, account)) return;
        await _checkAgendaReminder(auth, account);
        return;
      }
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
                      'Екі тарап келіскенде аудио мәтін мен құжат жобасын дайындау үшін AI қызметіне жіберіледі.',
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

  Future<bool> _checkIncomingMeeting(AuthProvider auth, Map<String, dynamic> account) async {
    final response = await WorkspaceApi.get('meetings/incoming');
    final room = response['room'];
    if (room == null || !mounted || !_foreground || auth.isLocked || auth.user?['id'] != account['id']) return false;
    final recording = room['recording'] == true;
    unawaited(SystemSound.play(SystemSoundType.alert).catchError((Object _) {}));
    final accept = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.groups_2_outlined),
        title: const Text('Директорлар жиналысы'),
        content: Text(recording
            ? '${room['host_name']} шақырды. Қосылсаңыз, дауысыңыз жазылып, жеке тапсырма құжаттарын дайындау үшін AI қызметіне жіберіледі.'
            : '${room['host_name']} жиналысқа шақырды.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Бас тарту')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(recording ? 'Келісемін, қосылу' : 'Қосылу')),
        ],
      ),
    );
    if (!mounted || auth.isLocked || auth.user?['id'] != account['id']) return true;
    await WorkspaceApi.patch('meetings/${room['id']}', {'action': accept == true ? 'join' : 'leave', 'consent': recording && accept == true});
    if (accept == true && mounted) {
      await Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(
        builder: (_) => ExecutiveMeetingScreen(room: Map<String,dynamic>.from(room as Map), userId: account['id'] as int),
      ));
    }
    return true;
  }

  Future<void> _checkAgendaReminder(
    AuthProvider auth,
    Map<String, dynamic> account,
  ) async {
    final now = DateTime.now();
    if (_lastReminderCheck != null &&
        now.difference(_lastReminderCheck!) < const Duration(seconds: 15)) {
      return;
    }
    _lastReminderCheck = now;
    final response = await WorkspaceApi.get('agenda/reminder');
    final event = response['event'];
    if (event == null || !mounted || !_foreground || auth.isLocked ||
        auth.user?['id'] != account['id']) {
      return;
    }
    if (await AgendaNotifications.handlesReminder(event['id'] as int)) return;
    if (!mounted || !_foreground || auth.user?['id'] != account['id']) return;
    final location = event['location'] as String;
    final time = workspaceDate(event['starts_at']);
    unawaited(SystemSound.play(SystemSoundType.alert).catchError((Object _) {}));
    final openAgenda = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.ring_volume_outlined),
        title: const Text('Кездесу туралы қоңырау'),
        content: Text([
          event['title'] as String,
          time,
          if (location.isNotEmpty) location,
        ].join('\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Жабу'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext, true);
            },
            icon: const Icon(Icons.call),
            label: const Text('Жауап беру'),
          ),
        ],
      ),
    );
    if (openAgenda == null || !mounted || auth.user?['id'] != account['id']) return;
    await WorkspaceApi.patch('agenda/${event['id']}/reminder', {});
    if (openAgenda && mounted && !auth.isLocked && auth.user?['id'] == account['id']) {
      await _openReminderConversation(Map<String, dynamic>.from(event as Map));
    }
  }

  Future<void> _openReminderConversation(Map<String, dynamic> event) =>
      Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(
        builder: (_) => AgendaConversationScreen(event: event),
      ));

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    AgendaNotifications.pendingAnswer.removeListener(_answerReminder);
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
            label: canUseExecutiveAssistant(user) ? 'Көмекші' : 'Істер',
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
