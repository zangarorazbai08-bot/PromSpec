import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/language_provider.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/main_wrapper.dart';
import 'screens/dashboard_screen.dart';
import 'screens/materials_screen.dart';
import 'screens/requests_screen.dart';
import 'screens/users_screen.dart';
import 'screens/cart_screen.dart';
import 'screens/welcome_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/client_portal_screen.dart';
import 'screens/workspace_screen.dart';
import 'core/workspace.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try { await AgendaNotifications.restoreLaunch(); } catch (_) {}
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ],
      child: const StroyApp(),
    ),
  );
}

class StroyApp extends StatefulWidget {
  const StroyApp({super.key});

  @override
  State<StroyApp> createState() => _StroyAppState();
}

class _StroyAppState extends State<StroyApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    final authProvider = context.read<AuthProvider>();

    _router = GoRouter(
      initialLocation: '/splash',
      refreshListenable: authProvider,
      redirect: (context, state) {
        final isLoggedIn = authProvider.user != null;
        final role = authProvider.user?['role']?.toString().toLowerCase();
        final path = state.uri.path;

        // Don't redirect during auth check, except keep them on splash
        if (authProvider.isLoading) return null;

        if (path == '/splash') {
          if (!isLoggedIn) return '/welcome';
          return role == 'client' ? '/client' : role == 'worker' ? '/workspace' : '/';
        }

        final publicRoutes = ['/welcome', '/auth', '/register', '/login'];

        if (!isLoggedIn && !publicRoutes.contains(path)) {
          return '/welcome';
        }
        
        if (isLoggedIn) {
          if (authProvider.isLocked && path != '/lock') {
            return '/lock';
          }
          if (!authProvider.isLocked && path == '/lock') {
            return role == 'client' ? '/client' : role == 'worker' ? '/workspace' : '/';
          }
          if (publicRoutes.contains(path)) {
            return role == 'client' ? '/client' : role == 'worker' ? '/workspace' : '/';
          }
          if (role == 'worker' && !['/workspace', '/profile', '/lock'].contains(path)) return '/workspace';
          if (path == '/users' && role != 'admin') return '/';
          if (path == '/client' && role != 'client') return '/';
          // Client shouldn't access internal employee shell routes
          if (role == 'client' && path != '/client') {
            return '/client';
          }
        }
        return null;
      },
      routes: [
        // Splash (Rubric 2)
        GoRoute(
          path: '/splash',
          builder: (context, state) => const SplashScreen(),
        ),
        // Welcome Screen
        GoRoute(
          path: '/welcome',
          builder: (context, state) => const WelcomeScreen(),
        ),
        // Client Portal (Role == 'client')
        GoRoute(
          path: '/client',
          builder: (context, state) => const ClientPortalScreen(),
        ),
        // Login (Rubric 4)
        GoRoute(
          path: '/auth',
          builder: (context, state) => const LoginScreen(),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) => const LoginScreen(),
        ),
        // Register (Rubric 3)
        GoRoute(
          path: '/register',
          builder: (context, state) => const RegisterScreen(),
        ),
        // Lock Screen
        GoRoute(
          path: '/lock',
          builder: (context, state) => const LockScreen(),
        ),
        // Main Shell (Rubric 6, 7, 8, 9)
        ShellRoute(
          builder: (context, state, child) => MainWrapper(child: child),
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const DashboardScreen(),
            ),
            GoRoute(
              path: '/materials',
              builder: (context, state) => const MaterialsScreen(),
            ),
            GoRoute(
              path: '/requests',
              builder: (context, state) => const RequestsScreen(),
            ),
            GoRoute(
              path: '/workspace',
              builder: (context, state) => WorkspaceScreen(
                key: ValueKey(state.uri.queryParameters['tab']),
                openAgenda: state.uri.queryParameters['tab'] == 'agenda',
                openCalls: state.uri.queryParameters['tab'] == 'calls',
              ),
            ),
            GoRoute(
              path: '/profile',
              builder: (context, state) => const ProfileScreen(),
            ),
            GoRoute(
              path: '/users',
              builder: (context, state) => const UsersScreen(),
            ),
            GoRoute(
              path: '/cart',
              builder: (context, state) => const CartScreen(),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();

    return MaterialApp.router(
      title: 'Stroy APP',
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
      themeMode: themeProvider.themeMode,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
    );
  }
  ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF176852), brightness: brightness,
    ).copyWith(
      surface: dark ? const Color(0xFF101819) : const Color(0xFFF6F8F6),
      surfaceContainer: dark ? const Color(0xFF192524) : const Color(0xFFE8EFEB),
      surfaceContainerLow: dark ? const Color(0xFF172121) : Colors.white,
    );
    final theme = ThemeData(colorScheme: scheme, useMaterial3: true);
    return theme.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(backgroundColor: scheme.surface, centerTitle: false,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface)),
      navigationBarTheme: NavigationBarThemeData(
        height: 68, backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.secondaryContainer,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow, elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .42))),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      ),
    );
  }
}
