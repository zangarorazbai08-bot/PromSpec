import 'dart:math' as math;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../core/api.dart';

// ─── RESIDENTIAL COMPLEXES (ЖК) DATA ───
class ResidentialComplex {
  final int id;
  final String name;
  final String city;
  final String location;
  final int priceFrom;
  final int pricePerSqM;
  final int completionYear;
  final String status;
  final List<int> rooms;
  final List<String> features;
  final String imageUrl;
  final String description;
  final String floorplanUrl;
  final bool demo;

  const ResidentialComplex({
    required this.id,
    required this.name,
    required this.city,
    required this.location,
    required this.priceFrom,
    required this.pricePerSqM,
    required this.completionYear,
    required this.status,
    required this.rooms,
    required this.features,
    required this.imageUrl,
    required this.description,
    required this.floorplanUrl,
    this.demo = false,
  });
}

// ─── FACADE FINISHES DATA ───
class FacadeMaterial {
  final int id;
  final String name;
  final int pricePerSqM;
  final String material;
  final int guaranteeYears;
  final String thermalIsolation;
  final String imageUrl;
  final String description;

  const FacadeMaterial({
    required this.id,
    required this.name,
    required this.pricePerSqM,
    required this.material,
    required this.guaranteeYears,
    required this.thermalIsolation,
    required this.imageUrl,
    required this.description,
  });
}

const List<FacadeMaterial> kMaterials = [
  FacadeMaterial(
    id: 1,
    name: 'Травертин табиғи тасы (Сары тас)',
    pricePerSqM: 24000,
    material: 'Табиғи Травертин',
    guaranteeYears: 30,
    thermalIsolation: 'Орташа',
    imageUrl: 'https://images.unsplash.com/photo-1600566752355-35792bedcfea?auto=format&fit=crop&w=800&q=80',
    description: 'Дәстүрлі сәнділіктің белгісі. Қырғыз және Иран кен орындарынан жеткізілетін, суыққа төзімді және асыл көрініске ие табиғи тас.',
  ),
  FacadeMaterial(
    id: 2,
    name: 'Алюминий композит панельдері (Алюкобонд)',
    pricePerSqM: 18500,
    material: 'Алюминий / Полимер',
    guaranteeYears: 20,
    thermalIsolation: 'Жоғары',
    imageUrl: 'https://images.unsplash.com/photo-1600607687939-ce8a6c25118c?auto=format&fit=crop&w=800&q=80',
    description: 'Заманауи ғимараттарға арналған жеңіл әрі иілгіш алюминий композиттер. Жоғары жел өтіне төзімді және өте ұзақ қызмет етеді.',
  ),
  FacadeMaterial(
    id: 3,
    name: 'Премиум Гранит қаптамасы',
    pricePerSqM: 32000,
    material: 'Табиғи Гранит',
    guaranteeYears: 50,
    thermalIsolation: 'Орташа',
    imageUrl: 'https://images.unsplash.com/photo-1600573472591-ee6b68d14c68?auto=format&fit=crop&w=800&q=80',
    description: 'Ең берік және мәңгілік қаптама. Ғимараттың бірінші қабаттары мен кіреберістеріне арналған беделді материал.',
  ),
  FacadeMaterial(
    id: 4,
    name: 'Жапондық KMEW фиброцемент панельдері',
    pricePerSqM: 35000,
    material: 'Фиброцемент / Фотокерамика',
    guaranteeYears: 30,
    thermalIsolation: 'Өте жоғары',
    imageUrl: 'https://images.unsplash.com/photo-1545324418-cc1a3fa10c00?auto=format&fit=crop&w=800&q=80',
    description: 'Фотокерамикалық сыртқы қабаты бар жапондық панельдер. Күн сәулесі арқылы кірді ыдыратып, жаңбыр суымен өзін-өзі жуып тұрады.',
  ),
  FacadeMaterial(
    id: 5,
    name: 'Термопанельдер (Фасадтық клинкер)',
    pricePerSqM: 16000,
    material: 'Клинкер плиткасы + ППУ',
    guaranteeYears: 20,
    thermalIsolation: 'Өте жоғары',
    imageUrl: 'https://images.unsplash.com/photo-1605276374104-dee2a0ed3cd6?auto=format&fit=crop&w=800&q=80',
    description: 'Жылытқыш базальт плитасы мен декоративті сыртқы қорғаныш бір уақытта орнатылатын тиімді әрі эстетикалық жүйе.',
  ),
];

class ClientPortalScreen extends StatefulWidget {
  const ClientPortalScreen({super.key});

  @override
  State<ClientPortalScreen> createState() => _ClientPortalScreenState();
}

class _ClientPortalScreenState extends State<ClientPortalScreen> {
  int _currentTab = 0; // 0: Complexes, 1: Facades, 2: Calculator, 3: Contact, 4: Profile

  var _complexes = <ResidentialComplex>[];
  var _savedIds = <int>{};
  final _updatingSaved = <int>{};
  bool _onlySaved = false;
  String? _catalogError;
  bool _loadingCatalog = true;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    setState(() { _loadingCatalog = true; _catalogError = null; });
    try {
      final data = await Api.request('/catalog/listings');
      final list = (data['listings'] as List).cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _savedIds = {for (final row in list) if (row['saved'] == true) row['id'] as int};
        _complexes = [for (final row in list) ResidentialComplex(
        id: row['id'] as int, name: row['name'] as String, city: row['city'] as String,
        location: row['address'] as String, priceFrom: int.parse(row['price_from'].toString()),
        pricePerSqM: int.parse(row['price_per_m2'].toString()), completionYear: row['completion_year'] as int,
        status: row['demo_key'] == null ? 'Сатылымда' : 'Демо · үлгі баға', rooms: (row['rooms'] as List).cast<int>(), features: const [],
        imageUrl: row['image_url'] as String, description: row['description'] as String,
        floorplanUrl: row['floorplan_url'] as String,
        demo: row['demo_key'] != null,
      )]; });
    } catch (error) {
      if (mounted) setState(() => _catalogError = error.toString());
    } finally {
      if (mounted) setState(() => _loadingCatalog = false);
    }
  }

  Future<void> _toggleSaved(int id) async {
    if (_updatingSaved.contains(id)) return;
    final saved = !_savedIds.contains(id);
    setState(() => _updatingSaved.add(id));
    try {
      await Api.request('/catalog/shortlist/$id', method: 'PUT', body: {'saved': saved});
      if (mounted) setState(() => saved ? _savedIds.add(id) : _savedIds.remove(id));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Таңдаулылар жаңартылмады. Қайта көріңіз.')));
    } finally {
      if (mounted) setState(() => _updatingSaved.remove(id));
    }
  }

  // Complexes Filter State
  String _selectedCity = 'Барлығы';
  int? _selectedRoom;
  String _searchQuery = '';

  // Calculator State
  double _propertyPrice = 35000000;
  double _downPaymentPercent = 20;
  double _loanYears = 15;
  double _interestRate = 16.0;

  // Profile state
  File? _profileImage;
  bool _savingProfile = false;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  final _currencyFormat = NumberFormat('#,###', 'ru_RU');

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickProfileImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null && mounted) {
      setState(() => _profileImage = File(picked.path));
    }
  }

  Future<void> _saveProfile(AuthProvider authProvider) async {
    setState(() => _savingProfile = true);
    try {
      final data = <String, dynamic>{};
      if (_nameCtrl.text.isNotEmpty) data['full_name'] = _nameCtrl.text;
      if (_emailCtrl.text.isNotEmpty) data['email'] = _emailCtrl.text;
      if (data.isNotEmpty) {
        await UsersApi.updateProfile(data);
        await authProvider.checkAuth();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Профиль сәтті жаңартылды!'),
            backgroundColor: Color(0xFF22C55E),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Қате: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final isDark = themeProvider.themeMode == ThemeMode.dark;
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.user;

    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardColor,
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.apartment_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stroy APP',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const Text(
                  'Клиент порталы',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF8B5CF6),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified_user_rounded, color: Color(0xFF8B5CF6), size: 14),
                const SizedBox(width: 4),
                Text(
                  user?['full_name']?.toString().split(' ').first ?? 'Клиент',
                  style: const TextStyle(
                    color: Color(0xFF8B5CF6),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: Colors.redAccent, size: 20),
            tooltip: 'Шығу',
            onPressed: () => _confirmLogout(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // Navigation Segmented Bar
          _buildTopTabs(cardColor, textColor),

          // Content
          Expanded(
            child: IndexedStack(
              index: _currentTab,
              children: [
                _buildComplexesView(cardColor, textColor, isDark),
                _buildFacadesView(cardColor, textColor, isDark),
                _buildCalculatorView(cardColor, textColor, isDark),
                _buildContactView(cardColor, textColor, isDark),
                _buildProfileView(cardColor, textColor, isDark, authProvider, user),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopTabs(Color cardColor, Color textColor) {
    final tabs = [
      {'icon': Icons.business_rounded, 'label': 'Тұрғын үйлер'},
      {'icon': Icons.layers_rounded, 'label': 'Қасбеттер'},
      {'icon': Icons.calculate_rounded, 'label': 'Ипотека'},
      {'icon': Icons.headset_mic_rounded, 'label': 'Байланыс'},
      {'icon': Icons.person_rounded, 'label': 'Профиль'},
    ];

    return Container(
      color: cardColor,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: List.generate(tabs.length, (idx) {
            final active = _currentTab == idx;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _currentTab = idx),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    gradient: active
                        ? const LinearGradient(
                            colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                          )
                        : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tabs[idx]['icon'] as IconData,
                        size: 18,
                        color: active
                            ? Colors.white
                            : (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white60
                                : Colors.black54),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        tabs[idx]['label'] as String,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: active ? FontWeight.bold : FontWeight.normal,
                          color: active
                              ? Colors.white
                              : (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white60
                                  : Colors.black54),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // TAB 1: RESIDENTIAL COMPLEXES
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildComplexesView(Color cardColor, Color textColor, bool isDark) {
    final cities = ['Барлығы', ..._complexes.map((item) => item.city).toSet()];

    if (_loadingCatalog) return const Center(child: CircularProgressIndicator());
    if (_catalogError != null) return Center(child: FilledButton(onPressed: _loadCatalog, child: const Text('Каталогты қайта жүктеу')));
    final filtered = _complexes.where((c) {
      final matchesCity = _selectedCity == 'Барлығы' || c.city == _selectedCity;
      final matchesRoom = _selectedRoom == null || c.rooms.contains(_selectedRoom);
      final matchesSearch = _searchQuery.isEmpty ||
          c.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          c.location.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCity && matchesRoom && matchesSearch && (!_onlySaved || _savedIds.contains(c.id));
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Пәтерлер', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerLeft, child: FilterChip(
          avatar: const Icon(Icons.bookmark_border_rounded), label: Text('Таңдаулылар · ${_savedIds.length}'),
          selected: _onlySaved, onSelected: (value) => setState(() => _onlySaved = value),
        )),
        const SizedBox(height: 12),
        // Search field
        TextField(
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText: 'ЖК атауы немесе орналасқан жері...',
            prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF8B5CF6)),
            filled: true,
            fillColor: cardColor,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),

        // City filter chips
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cities.length,
            separatorBuilder: (ctx, idx) => const SizedBox(width: 8),
            itemBuilder: (ctx, i) {
              final city = cities[i];
              final isSel = _selectedCity == city;
              return ChoiceChip(
                label: Text(city),
                selected: isSel,
                onSelected: (_) => setState(() => _selectedCity = city),
                selectedColor: const Color(0xFF8B5CF6),
                labelStyle: TextStyle(
                  color: isSel ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                  fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                  fontSize: 12,
                ),
                backgroundColor: cardColor,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              );
            },
          ),
        ),
        const SizedBox(height: 8),

        // Room filter chips
        Row(
          children: [
            const Text('Бөлме саны: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _roomChip('Барлығы', null),
                    _roomChip('1 бөлме', 1),
                    _roomChip('2 бөлме', 2),
                    _roomChip('3 бөлме', 3),
                    _roomChip('4+ бөлме', 4),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        Text(
          '${filtered.length} ұсыныс',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        const SizedBox(height: 12),

        // Complex Cards
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            alignment: Alignment.center,
            child: Column(
              children: [
                Icon(Icons.search_off_rounded, size: 48, color: Colors.grey[400]),
                const SizedBox(height: 12),
                const Text('Таңдалған критерийлер бойынша тұрғын үй табылмады'),
              ],
            ),
          )
        else
          for (final complex in filtered) ...[
            _buildComplexCard(complex, cardColor, textColor, isDark),
            Align(alignment: Alignment.centerRight, child: TextButton.icon(
              onPressed: _updatingSaved.contains(complex.id) ? null : () => _toggleSaved(complex.id),
              icon: Icon(_savedIds.contains(complex.id) ? Icons.bookmark_rounded : Icons.bookmark_border_rounded),
              label: Text(_savedIds.contains(complex.id) ? 'Таңдаулыда' : 'Сақтау'),
            )),
          ],
      ],
    );
  }

  Widget _roomChip(String label, int? roomVal) {
    final isSel = _selectedRoom == roomVal;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () => setState(() => _selectedRoom = roomVal),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isSel ? const Color(0xFF3B82F6) : Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSel ? const Color(0xFF3B82F6) : Colors.grey.withValues(alpha: 0.3),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
              color: isSel ? Colors.white : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildComplexCard(
      ResidentialComplex c, Color cardColor, Color textColor, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _showComplexDetails(c),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image with badge
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  child: Image.network(
                    c.imageUrl,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      height: 180,
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                      child: const Center(
                        child: Icon(Icons.apartment_rounded, size: 48, color: Color(0xFF8B5CF6)),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on_rounded, size: 12, color: Colors.amber),
                        const SizedBox(width: 4),
                        Text(
                          c.city,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${c.completionYear} ж.',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // Content
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          c.name,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          c.status,
                          style: const TextStyle(
                            color: Color(0xFF8B5CF6),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    c.location,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Features Chips
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: c.features.take(3).map((f) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          f,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // Price & Action Button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Бағасы:',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                          Text(
                            '${_currencyFormat.format(c.priceFrom)} ₸-ден',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF8B5CF6),
                            ),
                          ),
                          Text(
                            '${_currencyFormat.format(c.pricePerSqM)} ₸/м²',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showComplexDetails(c),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                        label: const Text('Толығырақ'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF8B5CF6),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          elevation: 0,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showComplexDetails(ResidentialComplex c) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.85,
        decoration: BoxDecoration(
          color: Theme.of(ctx).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            // Drag handle
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[400],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.network(
                      c.imageUrl,
                      height: 220,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox(height: 220, child: Center(child: Icon(Icons.apartment_outlined))),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    c.name,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on_rounded, size: 16, color: Colors.amber),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${c.city}, ${c.location}',
                          style: TextStyle(color: Colors.grey[600], fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _infoItem('Бастапқы баға', '${_currencyFormat.format(c.priceFrom)} ₸'),
                        _infoItem('1 м² бағасы', '${_currencyFormat.format(c.pricePerSqM)} ₸'),
                        _infoItem('Тапсырылуы', '${c.completionYear} жыл'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Сипаттамасы', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(
                    c.description,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  if (c.floorplanUrl.isNotEmpty) ...[
                    const Text('Пәтер жоспары', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Image.network(c.floorplanUrl, fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Text('Пәтер жоспары жүктелмеді.')),
                  ],
                  const SizedBox(height: 24),
                  if (!c.demo) SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showOrderConsultationDialog(c.name);
                      },
                      icon: const Icon(Icons.phone_in_talk_rounded),
                      label: const Text('Пәтерді көруге өтініш беру'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B5CF6),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoItem(String label, String value) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // TAB 2: FACADE FINISHES
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildFacadesView(Color cardColor, Color textColor, bool isDark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            children: [
              Icon(Icons.shield_rounded, color: Colors.white, size: 36),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Премиум қасбет қаптамалары',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '50 жылға дейінгі кепілдікпен ресми құрылыс материалдары',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...kMaterials.map((mat) => Container(
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                    child: Image.network(
                      mat.imageUrl,
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                mat.name,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: textColor,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${mat.guaranteeYears} жыл кепілдік',
                                style: const TextStyle(
                                  color: Color(0xFF10B981),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          mat.description,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white70 : Colors.black87,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Бағасы:', style: TextStyle(fontSize: 11, color: Colors.grey)),
                                Text(
                                  '${_currencyFormat.format(mat.pricePerSqM)} ₸/м²',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF8B5CF6),
                                  ),
                                ),
                              ],
                            ),
                            ElevatedButton(
                              onPressed: () => _showOrderConsultationDialog(mat.name),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF8B5CF6),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                elevation: 0,
                              ),
                              child: const Text('Есептеуге өтініш'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // TAB 3: MORTGAGE CALCULATOR
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildCalculatorView(Color cardColor, Color textColor, bool isDark) {
    final downPaymentAmount = _propertyPrice * (_downPaymentPercent / 100);
    final loanAmount = _propertyPrice - downPaymentAmount;
    final monthlyRate = (_interestRate / 100) / 12;
    final months = _loanYears * 12;

    double monthlyPayment = 0;
    if (loanAmount > 0 && monthlyRate > 0) {
      final powFactor = math.pow(1 + monthlyRate, months);
      monthlyPayment = loanAmount * (monthlyRate * powFactor) / (powFactor - 1);
    }
    final totalPayment = (monthlyPayment * months) + downPaymentAmount;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Result Summary Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: Colors.amber, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Ипотекалық есептеу',
                    style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Ай сайынғы төлем:', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 4),
              Text(
                '${_currencyFormat.format(monthlyPayment.round())} ₸/ай',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(color: Colors.white24),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _calcMini('Несие сомасы', '${_currencyFormat.format(loanAmount.round())} ₸'),
                  _calcMini('Бастапқы жарна', '${_currencyFormat.format(downPaymentAmount.round())} ₸'),
                  _calcMini('Жалпы төлем', '${_currencyFormat.format(totalPayment.round())} ₸'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Sliders container
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Property Price
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Пәтер құны:', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    '${_currencyFormat.format(_propertyPrice.round())} ₸',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF8B5CF6)),
                  ),
                ],
              ),
              Slider(
                value: _propertyPrice,
                min: 10000000,
                max: 120000000,
                divisions: 110,
                activeColor: const Color(0xFF8B5CF6),
                onChanged: (val) => setState(() => _propertyPrice = val),
              ),
              const SizedBox(height: 16),

              // Down Payment
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Бастапқы жарна (%):', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    '${_downPaymentPercent.round()}% (${_currencyFormat.format(downPaymentAmount.round())} ₸)',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF8B5CF6)),
                  ),
                ],
              ),
              Slider(
                value: _downPaymentPercent,
                min: 10,
                max: 60,
                divisions: 10,
                activeColor: const Color(0xFF8B5CF6),
                onChanged: (val) => setState(() => _downPaymentPercent = val),
              ),
              const SizedBox(height: 16),

              // Loan Term
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Мерзімі (жыл):', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    '${_loanYears.round()} жыл',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF8B5CF6)),
                  ),
                ],
              ),
              Slider(
                value: _loanYears,
                min: 3,
                max: 25,
                divisions: 22,
                activeColor: const Color(0xFF8B5CF6),
                onChanged: (val) => setState(() => _loanYears = val),
              ),
              const SizedBox(height: 16),

              // Program rates selection
              const Text('Ипотека бағдарламасы:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _rateOption('7-20-25 (7%)', 7.0),
                  _rateOption('Баспана Хит (14.5%)', 14.5),
                  _rateOption('Стандартты (16%)', 16.0),
                  _rateOption('Нарықтық (18%)', 18.0),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: () => _showOrderConsultationDialog('Ипотекалық өтінім'),
            icon: const Icon(Icons.send_rounded),
            label: const Text('Ипотекаға өтінім қалдыру'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF8B5CF6),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _calcMini(String title, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.white70, fontSize: 10)),
        const SizedBox(height: 2),
        Text(val, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _rateOption(String title, double rate) {
    final isSel = _interestRate == rate;
    return ChoiceChip(
      label: Text(title),
      selected: isSel,
      selectedColor: const Color(0xFF8B5CF6),
      labelStyle: TextStyle(
        color: isSel ? Colors.white : null,
        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      onSelected: (_) => setState(() => _interestRate = rate),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // TAB 4: CONTACT & FEEDBACK
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildContactView(Color cardColor, Color textColor, bool isDark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.support_agent_rounded, color: Color(0xFF8B5CF6), size: 28),
                  SizedBox(width: 10),
                  Text(
                    'Байланыс орталығы',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _contactRow(Icons.phone_rounded, 'Байланыс телефоны', '+7 (701) 500-20-26'),
              const Divider(height: 24),
              _contactRow(Icons.chat_rounded, 'WhatsApp кеңесші', '+7 (777) 888-99-00'),
              const Divider(height: 24),
              _contactRow(Icons.email_rounded, 'Электронды пошта', 'sales@promspecstroy.kz'),
              const Divider(height: 24),
              _contactRow(Icons.location_on_rounded, 'Бас кеңсе', 'Алматы қ., әл-Фараби даңғылы, 77/7'),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Quick Message Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Сұрақ қою / Өтініш қалдыру', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(
                decoration: InputDecoration(
                  hintText: 'Аты-жөніңіз',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  hintText: 'Телефон нөміріңіз',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Сізді қандай тұрғын үй немесе қызмет қызықтырады?',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Өтінішіңіз қабылданды! Жақын арада кеңесші хабарласады.'),
                        backgroundColor: Color(0xFF10B981),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Жіберу'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _contactRow(IconData icon, String title, String value) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF8B5CF6).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: const Color(0xFF8B5CF6), size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey)),
              Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showOrderConsultationDialog(String topic) async {
    var name = '';
    var phone = '';
    final details = await showDialog<Map<String, dynamic>>(context: context, builder: (ctx) => AlertDialog(
      title: Text('$topic бойынша кеңес алу'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(onChanged: (value) => name = value, decoration: const InputDecoration(labelText: 'Атыңыз')),
        const SizedBox(height: 8),
        TextField(onChanged: (value) => phone = value, keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Телефон')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Бас тарту')),
        FilledButton(onPressed: () => Navigator.pop(ctx, {'name': name, 'phone': phone, 'topic': topic}),
          child: const Text('Жіберу')),
      ],
    ));
    if (details == null || !mounted) return;
    try {
      await Api.request('/catalog/inquiries', method: 'POST', body: details);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Өтініш компанияға жіберілді.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Жүйеден шығу'),
        content: const Text('Шынымен шыққыңыз келе ме?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Жоқ')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.read<AuthProvider>().logout();
            },
            child: const Text('Иә, шығу', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // TAB 5: PROFILE
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildProfileView(
    Color cardColor,
    Color textColor,
    bool isDark,
    AuthProvider authProvider,
    Map<String, dynamic>? user,
  ) {
    final fullName = user?['fullName'] ?? user?['full_name'] ?? 'Клиент';
    final email = user?['email'] ?? '';
    final initials = fullName.isEmpty
        ? 'K'
        : fullName.trim().split(' ').take(2).map((s) => s[0].toUpperCase()).join();

    if (_nameCtrl.text.isEmpty) _nameCtrl.text = fullName;
    if (_emailCtrl.text.isEmpty) _emailCtrl.text = email;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar section
          Center(
            child: Stack(
              children: [
                GestureDetector(
                  onTap: _pickProfileImage,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: _profileImage == null
                          ? const LinearGradient(
                              colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                            )
                          : null,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: _profileImage != null
                        ? ClipOval(
                            child: Image.file(
                              _profileImage!,
                              fit: BoxFit.cover,
                              width: 100,
                              height: 100,
                            ),
                          )
                        : Center(
                            child: Text(
                              initials,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 36,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: GestureDetector(
                    onTap: _pickProfileImage,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(
                        color: Color(0xFF8B5CF6),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.camera_alt_rounded,
                          color: Colors.white, size: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Фотоға басу үшін сүретке басыңыз',
              style: TextStyle(
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  fontSize: 12),
            ),
          ),
          const SizedBox(height: 28),

          // Role badge
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_user_rounded,
                      color: Color(0xFF8B5CF6), size: 15),
                  const SizedBox(width: 6),
                  const Text('Клиент',
                      style: TextStyle(
                          color: Color(0xFF8B5CF6),
                          fontWeight: FontWeight.bold,
                          fontSize: 13)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),

          // Form card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 2)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Профиль ақпараты',
                    style: TextStyle(
                        color: textColor,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),

                // Full name field
                Text('Толық атыңыз',
                    style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : const Color(0xFFE2E8F0)),
                  ),
                  child: TextField(
                    controller: _nameCtrl,
                    style: TextStyle(color: textColor, fontSize: 15),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Атыңызды енгізіңіз...',
                      hintStyle: TextStyle(
                          color: isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.person_outline_rounded,
                          color: Color(0xFF8B5CF6), size: 20),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Email field
                Text('Email',
                    style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : const Color(0xFFE2E8F0)),
                  ),
                  child: TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    style: TextStyle(color: textColor, fontSize: 15),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'email@example.com',
                      hintStyle: TextStyle(
                          color: isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.email_outlined,
                          color: Color(0xFF8B5CF6), size: 20),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Save button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _savingProfile ? null : () => _saveProfile(authProvider),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF8B5CF6),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                    child: _savingProfile
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Text('Сақтау',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Logout button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: () => _confirmLogout(context),
              icon: const Icon(Icons.logout_rounded, color: Colors.redAccent, size: 18),
              label: const Text('Жүйеден шығу',
                  style: TextStyle(
                      color: Colors.redAccent,
                      fontSize: 15,
                      fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.4)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
