import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api.dart';
import '../providers/theme_provider.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<dynamic> _users = [];
  bool _isLoading = true;
  String? _error;
  String _selectedRoleFilter = 'Барлығы';

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await UsersApi.list();
      if (mounted) {
        setState(() {
          _users = res['users'] ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _deleteUser(dynamic id, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Қолданушыны жою'),
        content: Text('Шынымен «$name» аккаунтын базадан жойғыңыз келе ме?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Жоқ'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Жою', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await UsersApi.delete(id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Пайдаланушы сәтті жойылды'),
              backgroundColor: Colors.green,
            ),
          );
          _loadUsers();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Қате: ${e.toString().replaceAll('Exception: ', '')}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _showAddEmployeeDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String selectedRole = 'foreman';
    bool isSaving = false;
    String? dialogError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.person_add_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Жаңа қызметкерді тіркеу',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: MediaQuery.of(context).size.width * 0.9,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Қауіпсіздік үшін қызметкерлер тек админ арқылы базаға қосылады:',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 16),

                      // Full name
                      TextField(
                        controller: nameCtrl,
                        decoration: InputDecoration(
                          labelText: 'Аты-жөні *',
                          hintText: 'Болат Серікұлы',
                          prefixIcon: const Icon(Icons.badge_outlined),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Email
                      TextField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Email (логин) *',
                          hintText: 'foreman@example.com',
                          prefixIcon: const Icon(Icons.email_outlined),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Password
                      TextField(
                        controller: passCtrl,
                        decoration: InputDecoration(
                          labelText: 'Құпия сөз *',
                          hintText: 'Кемінде 6 символ',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Phone
                      TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: 'Телефон нөмірі',
                          hintText: '+7 (777) 123-45-67',
                          prefixIcon: const Icon(Icons.phone_outlined),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Role picker
                      const Text(
                        'Қызметкер рөлі:',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.withValues(alpha: 0.4)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: selectedRole,
                            items: const [
                              DropdownMenuItem(
                                value: 'foreman',
                                child: Row(
                                  children: [
                                    Icon(Icons.engineering_rounded, color: Colors.orange, size: 20),
                                    SizedBox(width: 8),
                                    Text('👷 Прораб (Foreman)'),
                                  ],
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'storekeeper',
                                child: Row(
                                  children: [
                                    Icon(Icons.inventory_2_rounded, color: Colors.green, size: 20),
                                    SizedBox(width: 8),
                                    Text('📦 Қоймашы (Storekeeper)'),
                                  ],
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'supplier',
                                child: Row(
                                  children: [
                                    Icon(Icons.local_shipping_rounded, color: Colors.blue, size: 20),
                                    SizedBox(width: 8),
                                    Text('🚚 Жеткізуші (Supplier)'),
                                  ],
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'director',
                                child: Row(
                                  children: [
                                    Icon(Icons.business_center_rounded, color: Colors.purple, size: 20),
                                    SizedBox(width: 8),
                                    Text('💼 Директор (Director)'),
                                  ],
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'admin',
                                child: Row(
                                  children: [
                                    Icon(Icons.shield_rounded, color: Colors.deepPurple, size: 20),
                                    SizedBox(width: 8),
                                    Text('🛡️ Әкімші (Admin)'),
                                  ],
                                ),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setDialogState(() => selectedRole = val);
                              }
                            },
                          ),
                        ),
                      ),

                      if (dialogError != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline, color: Colors.red, size: 16),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  dialogError!,
                                  style: const TextStyle(color: Colors.red, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(dialogCtx),
                  child: const Text('Бас тарту'),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final name = nameCtrl.text.trim();
                          final email = emailCtrl.text.trim();
                          final pass = passCtrl.text.trim();
                          final phone = phoneCtrl.text.trim();

                          if (name.isEmpty || email.isEmpty || pass.isEmpty) {
                            setDialogState(() => dialogError = 'Міндетті өрістерді толтырыңыз');
                            return;
                          }
                          if (!email.contains('@')) {
                            setDialogState(() => dialogError = 'Email дұрыс емес');
                            return;
                          }
                          if (pass.length < 6) {
                            setDialogState(() => dialogError = 'Құпия сөз кемінде 6 символ болуы керек');
                            return;
                          }

                          setDialogState(() {
                            isSaving = true;
                            dialogError = null;
                          });

                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await UsersApi.createEmployee({
                              'full_name': name,
                              'email': email,
                              'password': pass,
                              'phone': phone,
                              'role': selectedRole,
                            });

                            if (!dialogCtx.mounted || !mounted) return;
                            Navigator.pop(dialogCtx);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('✅ $name сәтті тіркелді! Енді ол осы логинмен мәңгі кіре алады.'),
                                backgroundColor: const Color(0xFF10B981),
                                duration: const Duration(seconds: 4),
                              ),
                            );
                            _loadUsers();
                          } catch (e) {
                            setDialogState(() {
                              isSaving = false;
                              dialogError = e.toString().replaceAll('Exception: ', '');
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Базаға тіркеу'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _setEmployeeAccess(Map<String, dynamic> user) async {
    const roles = <String, String>{
      'general_director': 'Генералдық директор', 'director': 'Директор',
      'admin': 'Әкімші', 'foreman': 'Прораб', 'storekeeper': 'Қоймашы',
      'worker': 'Жұмысшы', 'supplier': 'Жеткізуші',
    };
    final previous = user['role']?.toString();
    var role = roles.containsKey(previous) ? previous! : 'worker';
    var department = user['department']?.toString() ?? '';
    var assistant = user['ai_enabled'] == true;
    final savedScope = user['project_ids'] as List?;
    var restrictProjects = savedScope != null;
    final selectedProjects = {...?savedScope?.cast<int>()};
    List<dynamic> projects;
    try {
      projects = (await WarehouseApi.projects())['projects'] as List;
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    if (!mounted) return;
    final saved = await showDialog<Map<String, dynamic>>(context: context, builder: (context) =>
      StatefulBuilder(builder: (context, setModalState) => AlertDialog(
        title: Text(user['full_name']?.toString() ?? 'Қолжетімділік'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            initialValue: role, isExpanded: true, decoration: const InputDecoration(labelText: 'Рөлі'),
            items: [for (final entry in roles.entries) DropdownMenuItem(value: entry.key, child: Text(entry.value))],
            onChanged: (value) => setModalState(() => role = value!),
          ),
          TextFormField(initialValue: department, onChanged: (value) => department = value,
            decoration: const InputDecoration(labelText: 'Бағыты (мысалы, фасад)')),
          if (role == 'director') SwitchListTile(
            contentPadding: EdgeInsets.zero, title: const Text('Stroy AI рұқсаты'),
            value: assistant, onChanged: (value) => setModalState(() => assistant = value),
          ),
          if (role == 'director' || role == 'foreman') ...[
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Таңдалған нысандар ғана'),
              value: restrictProjects, onChanged: (value) => setModalState(() => restrictProjects = value)),
            if (restrictProjects) ...[
              for (final project in projects) CheckboxListTile(
                dense: true, contentPadding: EdgeInsets.zero,
                value: selectedProjects.contains(project['id']), title: Text('${project['name']}'),
                onChanged: (value) => setModalState(() {
                  if (value == true) { selectedProjects.add(project['id'] as int); }
                  else { selectedProjects.remove(project['id']); }
                })),
            ],
          ],
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Бас тарту')),
          FilledButton(onPressed: () => Navigator.pop(context, {
            'role': role, 'department': department, 'ai_enabled': role == 'director' && assistant,
            'project_ids': restrictProjects && (role == 'director' || role == 'foreman') ? selectedProjects.toList() : null
          }), child: const Text('Растау')),
        ],
      )));
    if (saved == null || !mounted) return;
    try {
      await Api.request('/users/${user['id']}/approve', method: 'PATCH', body: saved);
      if (mounted) await _loadUsers();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final isDark = themeProvider.themeMode == ThemeMode.dark;
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

    final roleFilters = ['Барлығы', 'Прорабтар', 'Қоймашылар', 'Жеткізушілер', 'Клиенттер', 'Басшылық'];

    final filteredUsers = _users.where((u) {
      final role = (u['role'] ?? '').toString().toLowerCase();
      if (_selectedRoleFilter == 'Барлығы') return true;
      if (_selectedRoleFilter == 'Прорабтар') return role == 'foreman';
      if (_selectedRoleFilter == 'Қоймашылар') return role == 'storekeeper';
      if (_selectedRoleFilter == 'Жеткізушілер') return role == 'supplier';
      if (_selectedRoleFilter == 'Клиенттер') return role == 'client';
      if (_selectedRoleFilter == 'Басшылық') return role == 'admin' || role == 'director';
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: cardColor,
        elevation: 0,
        title: const Text(
          'Қызметкерлерді басқару',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Жаңарту',
            onPressed: _loadUsers,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddEmployeeDialog,
        backgroundColor: const Color(0xFF8B5CF6),
        icon: const Icon(Icons.person_add_rounded, color: Colors.white),
        label: const Text('Қызметкер қосу', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: RefreshIndicator(
        onRefresh: _loadUsers,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Top Stats Banner
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.3),
                    blurRadius: 16,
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
                      const Text(
                        'Жалпы тіркелгендер:',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_users.length} адам',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Қызметкерлер тізімі мен құқықтары',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Төмендегі «Қызметкер қосу» батырмасы арқылы прораб немесе қоймашыны лезде тіркеңіз.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Role Filters
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: roleFilters.length,
                separatorBuilder: (ctx, idx) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final f = roleFilters[i];
                  final isSel = _selectedRoleFilter == f;
                  return ChoiceChip(
                    label: Text(f),
                    selected: isSel,
                    selectedColor: const Color(0xFF8B5CF6),
                    labelStyle: TextStyle(
                      color: isSel ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      fontSize: 12,
                    ),
                    backgroundColor: cardColor,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    onSelected: (_) => setState(() => _selectedRoleFilter = f),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Text('Қате: $_error', style: const TextStyle(color: Colors.red)),
                    const SizedBox(height: 10),
                    ElevatedButton(onPressed: _loadUsers, child: const Text('Қайта көру')),
                  ],
                ),
              )
            else if (filteredUsers.isEmpty)
              Container(
                padding: const EdgeInsets.all(40),
                alignment: Alignment.center,
                child: Column(
                  children: [
                    Icon(Icons.people_outline_rounded, size: 48, color: Colors.grey[400]),
                    const SizedBox(height: 12),
                    const Text('Бұл санатта әзірге қызметкерлер жоқ'),
                  ],
                ),
              )
            else
              ...filteredUsers.map((u) => _buildUserCard(u, cardColor, textColor, isDark)),

            const SizedBox(height: 80), // Fab space
          ],
        ),
      ),
    );
  }

  Widget _buildUserCard(dynamic u, Color cardColor, Color textColor, bool isDark) {
    final name = u['full_name']?.toString() ?? 'Атаусыз';
    final email = u['email']?.toString() ?? '';
    final phone = u['phone']?.toString() ?? '';
    final role = (u['role'] ?? 'client').toString().toLowerCase();
    final isApproved = u['is_approved'] == true;

    Color roleColor;
    String roleLabel;
    IconData roleIcon;

    switch (role) {
      case 'admin':
        roleColor = const Color(0xFF8B5CF6);
        roleLabel = 'Әкімші (Admin)';
        roleIcon = Icons.shield_rounded;
        break;
      case 'general_director':
      case 'director':
        roleColor = const Color(0xFF6D28D9);
        roleLabel = role == 'general_director' ? 'Гендиректор' : 'Директор';
        roleIcon = Icons.business_center_rounded;
        break;
      case 'foreman':
        roleColor = const Color(0xFFF97316);
        roleLabel = 'Прораб (Foreman)';
        roleIcon = Icons.engineering_rounded;
        break;
      case 'storekeeper':
        roleColor = const Color(0xFF10B981);
        roleLabel = 'Қоймашы (Storekeeper)';
        roleIcon = Icons.inventory_2_rounded;
        break;
      case 'supplier':
        roleColor = const Color(0xFF0EA5E9);
        roleLabel = 'Жеткізуші (Supplier)';
        roleIcon = Icons.local_shipping_rounded;
        break;
      case 'worker':
        roleColor = const Color(0xFF176852);
        roleLabel = 'Жұмысшы';
        roleIcon = Icons.handyman_outlined;
        break;
      case 'client':
      default:
        roleColor = const Color(0xFF64748B);
        roleLabel = 'Клиент (Client)';
        roleIcon = Icons.person_rounded;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: roleColor.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(color: roleColor.withValues(alpha: 0.4)),
          ),
          child: Icon(roleIcon, color: roleColor, size: 24),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: textColor,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: roleColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                roleLabel,
                style: TextStyle(
                  color: roleColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (!isApproved) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('Күтуде', style: TextStyle(color: Colors.amber, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.email_outlined, size: 14, color: Colors.grey),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    email,
                    style: TextStyle(color: isDark ? Colors.white60 : Colors.black54, fontSize: 12),
                  ),
                ),
              ],
            ),
            if (phone.isNotEmpty) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  const Icon(Icons.phone_outlined, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    phone,
                    style: TextStyle(color: isDark ? Colors.white60 : Colors.black54, fontSize: 12),
                  ),
                ],
              ),
            ],
          ],
        ),
        trailing: role == 'client' ? IconButton(
          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
          tooltip: 'Жою', onPressed: () => _deleteUser(u['id'], name),
        ) : PopupMenuButton<String>(
          tooltip: 'Аккаунт әрекеттері',
          onSelected: (action) => action == 'access'
              ? _setEmployeeAccess(Map<String, dynamic>.from(u))
              : _deleteUser(u['id'], name),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'access', child: Text(isApproved ? 'Рөл мен рұқсат' : 'Рөл беріп растау')),
            const PopupMenuItem(value: 'delete', child: Text('Жою')),
          ],
        ),
      ),
    );
  }
}
