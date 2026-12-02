import 'catalog_admin_screen.dart';
import 'warehouse_receipt_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../core/api.dart';
import '../core/workspace.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../core/translations.dart';
import '../widgets/notifications_modal.dart';
import 'agenda_conversation_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _stats;
  List<dynamic> _alerts = [];
  bool _isLoading = true;
  String? _loadError;
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _loadData();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() { _isLoading = true; _loadError = null; });
    try {
      final results = await Future.wait([
        DashboardApi.stats(),
        DashboardApi.alerts(),
      ]);
      if (mounted) {
        setState(() {
          _stats = results[0];
          _alerts = (results[1] as Map<String, dynamic>?)?['alerts'] ?? [];
          _isLoading = false;
        });
        _animController.forward();
      }
    } catch (e) {
      if (mounted) setState(() { _isLoading = false; _loadError = e.toString(); });
    }
  }

  String _getCurrentDate() {
    final now = DateTime.now();
    const weekdays = ['Дүйсенбі', 'Сейсенбі', 'Сәрсенбі', 'Бейсенбі', 'Жұма', 'Сенбі', 'Жексенбі'];
    const months = ['Қаңтар', 'Ақпан', 'Наурыз', 'Сәуір', 'Мамыр', 'Маусым',
      'Шілде', 'Тамыз', 'Қыркүйек', 'Қазан', 'Қараша', 'Желтоқсан'];
    return '${weekdays[now.weekday - 1].toUpperCase()}, ${now.day} ${months[now.month - 1].toUpperCase()}';
  }

  Future<void> _openReceipt() async {
    if (await WarehouseReceiptScreen.open(context) == true && mounted) await _loadData();
  }

  void _showStroyAiDialog(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const StroyAiDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = context.watch<AuthProvider>().user;
    final role = account?['role'];
    final canUseAi = canUseExecutiveAssistant(account);
    final themeProvider = context.watch<ThemeProvider>();
    final isDark = themeProvider.themeMode == ThemeMode.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.user;
    final fullName = user?['fullName'] ?? user?['full_name'] ?? 'Пайдаланушы';
    final firstName = fullName.toString().split(' ').first;

    final requestsCount = _stats?['requestsCount'] ?? 0;
    final pendingCount = _stats?['pendingRequests'] ?? 0;
    final lowStockCount = _stats?['lowStockCount'] ?? 0;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _loadData,
        color: const Color(0xFFF97316),
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: Color(0xFFF97316)))
            : FadeTransition(
                opacity: _fadeAnim,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  children: [
                    if (_loadError != null) ListTile(
                      title: Text(_loadError!), trailing: TextButton(onPressed: _loadData, child: const Text('Қайта көру'))),
                    // ── Top Bar ──────────────────────────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Logo
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFF97316).withValues(alpha: 0.4),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const Text('P',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold)),
                        ),
                        Row(
                          children: [
                            // Dark/Light toggle
                            IconButton(
                              icon: Icon(
                                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                                  color: textColor),
                              onPressed: () => themeProvider.toggleTheme(),
                            ),
                            if (canUseAi)
                            IconButton(
                              icon: const Icon(Icons.auto_awesome_rounded,
                                  color: Color(0xFFF97316)),
                              onPressed: () => _showStroyAiDialog(context, isDark),
                              tooltip: 'Stroy AI',
                            ),
                            // Notifications
                            Stack(
                              children: [
                                IconButton(
                                  icon: Icon(Icons.notifications_none_rounded,
                                      color: textColor, size: 28),
                                  onPressed: () {
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (context) => const NotificationsModal(),
                                    );
                                  },
                                ),
                                if (_alerts.isNotEmpty)
                                  Positioned(
                                    right: 8,
                                    top: 8,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                          color: Colors.red, shape: BoxShape.circle),
                                      child: Text(
                                        '${_alerts.length}',
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),

                    // ── Header ───────────────────────────────────────────────
                    Text(
                      _getCurrentDate(),
                      style: const TextStyle(
                          color: Color(0xFFF97316),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2),
                    ),
                    Text(
                      '${'dash_greeting'.tr(context)}, $firstName!',
                      style: TextStyle(
                          color: textColor,
                          fontSize: 28,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'dash_project'.tr(context),
                      style: TextStyle(
                          color: isDark ? Colors.white60 : const Color(0xFF64748B),
                          fontSize: 14),
                    ),
                    const SizedBox(height: 28),

                    // ── Smart Alert Banner ────────────────────────────────────
                    if (_alerts.isNotEmpty)
                      _buildAlertBanner(_alerts, isDark),

                    if (_alerts.isNotEmpty) const SizedBox(height: 16),

                    if (canUseAi || role == 'director') ...[
                      _buildActionCard(
                        icon: Icons.phone_in_talk_outlined,
                        title: 'Қоңыраулар',
                        subtitle: canUseAi
                            ? 'Еске салу, жеке қоңырау және директорлар жиналысы'
                            : 'Әкімшіден Stroy AI рұқсатын сұраңыз',
                        isDark: isDark,
                        textColor: textColor,
                        onTap: () {
                          if (canUseAi) {
                            context.go('/workspace?tab=calls');
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text('Әкімші қызметкерлер тізімінде сізге Stroy AI рұқсатын қоса алады.'),
                            ));
                          }
                        },
                        gradient: const [Color(0xFF175B53), Color(0xFF103C3A)],
                      ),
                      if (canUseAi) ...[
                        const SizedBox(height: 10),
                        SizedBox(width: double.infinity, child: FilledButton.tonalIcon(
                          onPressed: () =>
                              Navigator.of(context, rootNavigator: true).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => const AgendaConversationScreen(),
                                ),
                              ),
                          icon: const Icon(Icons.graphic_eq_rounded),
                          label: const Text('AI-мен сөйлесу'),
                        )),
                      ],
                      const SizedBox(height: 16),
                    ],
                    // ── Active Requests Card ──────────────────────────────────
                    _buildActiveRequestsCard(requestsCount, isDark),
                    const SizedBox(height: 16),

                    // ── 2 Column Cards ────────────────────────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatCard(
                            label: 'dash_pending'.tr(context),
                            value: '$pendingCount',
                            subLabel: pendingCount > 0 ? '$pendingCount ${'dash_urgent_reqs'.tr(context)}' : 'dash_all_approved'.tr(context),
                            subColor: pendingCount > 0 ? Colors.orange : Colors.green,
                            icon: Icons.access_time_rounded,
                            onTap: () => context.go('/requests'),
                            isDark: isDark,
                            textColor: textColor,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildStatCard(
                            label: 'dash_low_stock'.tr(context),
                            value: '$lowStockCount',
                            subLabel: lowStockCount > 0 ? '$lowStockCount ${'dash_critical_items'.tr(context)}' : 'dash_stock_ok'.tr(context),
                            subColor: lowStockCount > 0 ? Colors.redAccent : Colors.green,
                            icon: Icons.warning_amber_rounded,
                            onTap: () => context.go('/materials'),
                            isDark: isDark,
                            textColor: textColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),

                    if (_stats != null && (role == 'general_director' || role == 'director'))
                      Card(child: Column(children: [
                        ListTile(leading: const Icon(Icons.schedule_outlined),
                          title: const Text('Мерзімі өтіп кеткен өтінімдер'),
                          trailing: Text('${_stats!['overdueRequests']}'),
                          onTap: () => context.go('/requests')),
                        ListTile(leading: const Icon(Icons.rule_outlined),
                          title: const Text('Соңғы 7 күндегі жеткізілім айырмасы'),
                          trailing: Text('${_stats!['discrepancyReceipts']}')),
                      ])),
                    // ── Quick Actions ─────────────────────────────────────────
                    Text('dash_quick_actions'.tr(context),
                        style: TextStyle(
                            color: textColor,
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),

                    if (canUseAi || role == 'admin') ...[
                      _buildActionCard(
                        icon: Icons.auto_awesome_outlined,
                        title: canUseAi ? 'Басшы көмекшісі' : 'Басшы көмекшісіне рұқсат',
                        subtitle: canUseAi
                            ? 'Кездесулер, қоңыраулар және PDF тапсырмалар'
                            : 'Гендиректор мен директорлардың рөлін баптау',
                        isDark: isDark,
                        textColor: textColor,
                        onTap: () => context.go(canUseAi ? '/workspace' : '/users'),
                        gradient: const [Color(0xFF45499A), Color(0xFF303471)],
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (['storekeeper', 'admin', 'director', 'general_director'].contains(role)) ...[
                      _buildActionCard(
                        icon: Icons.add_a_photo_outlined,
                        title: 'Қоймаға қабылдау',
                        subtitle: 'Тауарды немесе құжатты фотоға түсіру',
                        isDark: isDark,
                        textColor: textColor,
                        onTap: _openReceipt,
                        gradient: const [Color(0xFF176852), Color(0xFF104737)],
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (role == 'admin' || role == 'general_director') ...[
                      _buildActionCard(
                        icon: Icons.apartment_outlined, title: 'Пәтерлер каталогын басқару',
                        subtitle: 'Дайын нысандар және клиент өтініштері',
                        isDark: isDark, textColor: textColor,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CatalogAdminScreen())),
                        gradient: const [Color(0xFF326276), Color(0xFF254958)],
                      ),
                      const SizedBox(height: 12),
                    ],
                    // New Request
                    _buildActionCard(
                      icon: Icons.add_circle_outline_rounded,
                      title: 'dash_new_req'.tr(context),
                      subtitle: 'dash_new_req_sub'.tr(context),
                      isDark: isDark,
                      textColor: textColor,
                      onTap: () => context.go('/requests'),
                      gradient: const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                    ),
                    const SizedBox(height: 12),

                    if (canUseAi)
                    _buildActionCard(
                      icon: Icons.smart_toy_rounded,
                      title: 'dash_stroy_ai'.tr(context),
                      subtitle: 'dash_stroy_ai_sub'.tr(context),
                      isDark: isDark,
                      textColor: textColor,
                      onTap: () => _showStroyAiDialog(context, isDark),
                      gradient: const [Color(0xFFF97316), Color(0xFFEA580C)],
                    ),

                    const SizedBox(height: 32),

                    // ── Recent Transactions ───────────────────────────────────
                    if (_stats?['recentTransactions'] != null &&
                        (_stats!['recentTransactions'] as List).isNotEmpty) ...[
                      Text('dash_recent_tx'.tr(context),
                          style: TextStyle(
                              color: textColor,
                              fontSize: 18,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      ..._buildRecentTransactions(
                          _stats!['recentTransactions'] as List, isDark, textColor),
                    ],
                    const SizedBox(height: 32),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildAlertBanner(List<dynamic> alerts, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('dash_alert_title'.tr(context),
                    style: const TextStyle(
                        color: Colors.red,
                        fontSize: 13,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  alerts.take(2).map((a) => '${a['name']}: ${a['current_quantity']} ${a['unit']}').join(' • '),
                  style: TextStyle(
                      color: Colors.red.withValues(alpha: 0.8), fontSize: 11),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => context.go('/materials'),
            child: Text('dash_alert_view'.tr(context),
                style: const TextStyle(color: Colors.red, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveRequestsCard(int count, bool isDark) {
    return InkWell(
      onTap: () => context.go('/requests'),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF1E1B4B), Color(0xFF312E81)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('dash_active_reqs'.tr(context),
                    style: const TextStyle(color: Colors.white70, fontSize: 14)),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF97316).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.assignment_outlined,
                      color: Color(0xFFF97316), size: 20),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              '$count',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  height: 1),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF22C55E).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.arrow_upward, color: Color(0xFF22C55E), size: 12),
                      const SizedBox(width: 2),
                      Text('dash_active_badge'.tr(context), style: const TextStyle(color: Color(0xFF22C55E), fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text('dash_project_name'.tr(context),
                    style: const TextStyle(color: Colors.white38, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String label,
    required String value,
    required String subLabel,
    required Color subColor,
    required IconData icon,
    required VoidCallback onTap,
    required bool isDark,
    required Color textColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label,
                    style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                        fontSize: 11)),
                Icon(icon,
                    color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                    size: 16),
              ],
            ),
            const SizedBox(height: 12),
            Text(value,
                style: TextStyle(
                    color: textColor, fontSize: 28, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(subLabel,
                style: TextStyle(color: subColor, fontSize: 10),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
    required Color textColor,
    required VoidCallback onTap,
    required List<Color> gradient,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: gradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: gradient[0].withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          color: textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(subtitle,
                      style: TextStyle(
                          color: isDark ? Colors.white60 : const Color(0xFF64748B),
                          fontSize: 12)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildRecentTransactions(
      List<dynamic> txs, bool isDark, Color textColor) {
    return txs.take(4).map((tx) {
      final isIn = tx['type'] == 'in';
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (isIn ? Colors.green : Colors.orange).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isIn ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                color: isIn ? Colors.green : Colors.orange,
                size: 16,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tx['material_name'] ?? '',
                      style: TextStyle(
                          color: textColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                  Text(tx['user_name'] ?? '',
                      style: TextStyle(
                          color: isDark ? Colors.white54 : const Color(0xFF64748B),
                          fontSize: 11)),
                ],
              ),
            ),
            Text(
              '${isIn ? '+' : '-'}${tx['quantity']} ${tx['unit'] ?? 'дана'}',
              style: TextStyle(
                  color: isIn ? Colors.green : Colors.orange,
                  fontSize: 13,
                  fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }).toList();
  }
}

// ─── Stroy AI Dialog ────────────────────────────────────────────────────────────
class StroyAiDialog extends StatefulWidget {
  const StroyAiDialog({super.key});

  @override
  State<StroyAiDialog> createState() => _StroyAiDialogState();
}

class _StroyAiDialogState extends State<StroyAiDialog> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<Map<String, String>> _messages = [
    {
      'role': 'bot',
      'text':
          'Сәлем! Мен Stroy AI — қойма және өтінімдер бойынша көмекшіңізбін.\n\nМысалы:\n• "Цемент қанша бар?"\n• "Аз қалған материалдар"\n• "Бүгінгі өтінімдер"'
    },
  ];
  bool _isTyping = false;

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    setState(() {
      _messages.add({'role': 'user', 'text': text});
      _isTyping = true;
    });
    _controller.clear();
    _scrollToBottom();

    try {
      final res = await DashboardApi.aiChat(text);
      if (mounted) {
        setState(() {
          _messages.add({'role': 'bot', 'text': res['reply'] ?? 'Кешіріңіз, түсінбедім.'});
          _isTyping = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add({
            'role': 'bot',
            'text': 'Желі қатесі. Backend іске қосулы ма? Тексеріңіз.'
          });
          _isTyping = false;
        });
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1E293B) : Colors.white;

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 24,
        left: 24,
        right: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.smart_toy_rounded,
                    color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Stroy AI',
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                          fontSize: 20,
                          fontWeight: FontWeight.bold)),
                  Row(
                    children: [
                      Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                              color: Color(0xFF22C55E), shape: BoxShape.circle)),
                      const SizedBox(width: 4),
                      Text('Белсенді',
                          style: TextStyle(
                              color: isDark ? Colors.white54 : Colors.black54,
                              fontSize: 11)),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context)),
            ],
          ),
          const Divider(height: 24),

          // Messages
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              itemCount: _messages.length + (_isTyping ? 1 : 0),
              itemBuilder: (context, index) {
                if (_isTyping && index == _messages.length) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF2D3748)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(16)
                            .copyWith(bottomLeft: Radius.zero),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _dot(isDark),
                          const SizedBox(width: 4),
                          _dot(isDark),
                          const SizedBox(width: 4),
                          _dot(isDark),
                        ],
                      ),
                    ),
                  );
                }
                final msg = _messages[index];
                final isBot = msg['role'] == 'bot';
                return Align(
                  alignment:
                      isBot ? Alignment.centerLeft : Alignment.centerRight,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    constraints: BoxConstraints(
                        maxWidth:
                            MediaQuery.of(context).size.width * 0.75),
                    decoration: BoxDecoration(
                      color: isBot
                          ? (isDark
                              ? const Color(0xFF2D3748)
                              : const Color(0xFFF1F5F9))
                          : const Color(0xFFF97316),
                      borderRadius: BorderRadius.circular(16).copyWith(
                        bottomLeft: isBot
                            ? Radius.zero
                            : const Radius.circular(16),
                        bottomRight: !isBot
                            ? Radius.zero
                            : const Radius.circular(16),
                      ),
                    ),
                    child: Text(
                      msg['text']!,
                      style: TextStyle(
                        color: isBot
                            ? (isDark ? Colors.white : Colors.black87)
                            : Colors.white,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Quick chips
          if (_messages.length <= 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _chip('Аз қалған материалдар?', isDark),
                    const SizedBox(width: 8),
                    _chip('Бүгінгі өтінімдер', isDark),
                    const SizedBox(width: 8),
                    _chip('Қойма жағдайы', isDark),
                  ],
                ),
              ),
            ),

          // Input
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2D3748) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                  color: const Color(0xFFF97316).withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    onSubmitted: _sendMessage,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      hintText: 'Сұрағыңызды жазыңыз...',
                      hintStyle: TextStyle(
                          color: isDark ? Colors.white54 : Colors.black54),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send_rounded,
                      color: Color(0xFFF97316)),
                  onPressed: () => _sendMessage(_controller.text),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text('AI қателесуі мүмкін. Маңызды деректерді тексеріңіз.',
                style: TextStyle(
                    color: Colors.grey.withValues(alpha: 0.6), fontSize: 9)),
          ),
        ],
      ),
    );
  }

  Widget _dot(bool isDark) => Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          color: isDark ? Colors.white38 : Colors.black26,
          shape: BoxShape.circle,
        ),
      );

  Widget _chip(String text, bool isDark) => InkWell(
        onTap: () => _sendMessage(text),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFF97316).withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(16),
            color: const Color(0xFFF97316).withValues(alpha: 0.05),
          ),
          child: Text(text,
              style: TextStyle(
                  color: const Color(0xFFF97316), fontSize: 12)),
        ),
      );
}
