import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart' show PlatformInAppWebViewController;

import 'services.dart';
import 'ui/home_shell.dart';
import 'ui/lock_screens.dart';
import 'ui/login_screen.dart';
import 'ui/theme.dart';

/// Wallpaper accent colour (Material You) from the platform, Android 12+.
Color? systemAccent;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PlatformInAppWebViewController.debugLoggingSettings.enabled = false;
  runApp(const _Startup());
}

Future<void> _accent() async {
  try {
    final v = await const MethodChannel(
      'dnevnik/system',
    ).invokeMethod<int>('accentColor').timeout(const Duration(milliseconds: 400));
    if (v != null) systemAccent = Color(v);
  } catch (_) {
    /* Material seed fallback. */
  }
}

class _Startup extends StatefulWidget {
  const _Startup();
  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  Future<void> _start() async {
    await Future.wait<void>([_accent(), Services.create().then<void>((_) {})]);
  }

  late Future<void> _ready = _start();
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _ready,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done && !snapshot.hasError) return const DnevnikApp();
      // No personal data is built until RootGate has checked the local lock.
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        darkTheme: ThemeData.dark(),
        home: Scaffold(
          body: Center(
            child: snapshot.hasError
                ? FilledButton(
                    onPressed: () => setState(() {
                      _ready = _start();
                    }),
                    child: const Text('Не удалось открыть дневник. Повторить'),
                  )
                : const Icon(Icons.menu_book_rounded, size: 64),
          ),
        ),
      );
    },
  );
}

class DnevnikApp extends StatelessWidget {
  const DnevnikApp({super.key});

  ThemeData _theme(ColorScheme scheme, bool compact) => buildAppTheme(scheme, compact: compact);

  @override
  Widget build(BuildContext context) {
    final s = Services.I.settings;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final seed = (s.dynamicColor ? systemAccent : null) ?? const Color(0xFF3F51B5);
        final lightScheme = ColorScheme.fromSeed(seedColor: seed);
        final darkScheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark);
        return MaterialApp(
          title: 'Дневник',
          debugShowCheckedModeBanner: false,
          themeMode: s.themeMode,
          theme: _theme(lightScheme, s.compact),
          darkTheme: _theme(darkScheme, s.compact),
          locale: const Locale('ru'),
          home: const RootGate(),
        );
      },
    );
  }
}

/// PIN lock first, then sign-in, then the app.
class RootGate extends StatefulWidget {
  const RootGate({super.key});
  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> with WidgetsBindingObserver {
  final s = Services.I;
  late bool _locked;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = s.settings.lockEnabled && s.lock.hasPin;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      s.repo.onPause();
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      s.repo.onResume();
      final p = _pausedAt;
      _pausedAt = null;
      if (p != null &&
          s.settings.lockEnabled &&
          s.lock.hasPin &&
          !LockScreen.biometricInProgress &&
          DateTime.now().difference(p).inSeconds >= s.settings.lockAfterSeconds) {
        setState(() => _locked = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([s.settings, s.repo]),
      builder: (context, _) {
        if (s.settings.lockEnabled && !s.lock.hasPin) {
          return PinSetupScreen(onDone: () => setState(() => _locked = false), firstRun: true);
        }
        if (_locked && s.settings.lockEnabled) {
          return LockScreen(onUnlocked: () => setState(() => _locked = false));
        }
        if (!s.repo.canReadDiary) return const LoginIntro();
        return const HomeShell();
      },
    );
  }
}
