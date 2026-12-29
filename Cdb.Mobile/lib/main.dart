import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/api.dart';
import 'core/api_client.dart';
import 'core/session.dart';
import 'features/account/login_page.dart';
import 'features/home/home_page.dart';
import 'shell/app_shell.dart';
import 'shell/navigation.dart';
import 'ui/controls.dart';
import 'ui/palette.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Aplikacja rysuje pod paskami systemu - shell sam odsuwa od nich to, co klikalne.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  await restorePalette();
  final client = await ApiClient.create();
  runApp(CdbApp(api: Api(client)));
}

class CdbApp extends StatelessWidget {
  const CdbApp({super.key, required this.api});

  final Api api;

  @override
  Widget build(BuildContext context) {
    // Oba kontrolery stoją nad nawigatorem: połączenie na żywo ma przeżyć każdy widok, bo jego zamknięcie kończy sesję we dwoje.
    return MultiProvider(
      providers: [
        Provider<Api>.value(value: api),
        ChangeNotifierProvider<AuthController>(create: (_) => AuthController(api)),
        ChangeNotifierProxyProvider<AuthController, RealtimeController>(
          create: (context) => RealtimeController(api, context.read<AuthController>()),
          update: (_, _, realtime) => realtime!,
        ),
      ],
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
        child: PaletteScope(
          builder: (_) => MaterialApp(
            title: 'Czwarty do brydża',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            darkTheme: buildTheme(),
            themeMode: ThemeMode.dark,
            navigatorKey: navigatorKey,
            navigatorObservers: [pageObserver],
            builder: (context, child) => RealtimeLayer(child: child ?? const SizedBox.shrink()),
            home: const AuthGate(),
          ),
        ),
      ),
    );
  }
}

/// Bramka: kto nie jest zalogowany, widzi logowanie; kto jest - start. Wylogowanie (także przez wygasłe ciasteczko) zdejmuje
/// wszystkie otwarte widoki, żeby następne konto nie weszło w cudzy stan.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _userId;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final userId = auth.user?.id;

    if (userId != _userId) {
      final hadUser = _userId != null;
      _userId = userId;
      if (hadUser) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          setLeaveGuard(null);
          navigatorKey.currentState?.popUntil((route) => route.isFirst);
        });
      }
    }

    if (auth.loading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Spinner(size: 28),
              const SizedBox(height: Space.s4),
              Text('Sprawdzam sesję…', style: TextStyle(color: AppColors.textMuted)),
            ],
          ),
        ),
      );
    }

    return auth.user == null ? const LoginPage() : HomePage(key: ValueKey(userId));
  }
}
