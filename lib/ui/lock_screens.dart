import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/lock.dart';
import '../services.dart';
import 'theme.dart';
import 'widgets.dart';

class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.onDigit, required this.onBackspace, this.extra});
  final void Function(String d) onDigit;
  final VoidCallback onBackspace;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    Widget key(String d) => SizedBox(
      width: 84,
      height: 72,
      child: Center(
        child: Material(
          color: c.surfaceContainerHigh.withValues(alpha: 0.65),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              HapticFeedback.selectionClick();
              onDigit(d);
            },
            child: SizedBox(
              width: 64,
              height: 64,
              child: Center(
                child: Text(d, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(mainAxisAlignment: MainAxisAlignment.center, children: row.map(key).toList()),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(width: 84, height: 72, child: Center(child: extra ?? const SizedBox(width: 64, height: 64))),
            key('0'),
            SizedBox(
              width: 84,
              height: 72,
              child: Center(
                child: IconButton(
                  onPressed: onBackspace,
                  icon: const Icon(Icons.backspace_outlined),
                  tooltip: 'Стереть',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(56, 56),
                    foregroundColor: c.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.length, this.max = 6, this.error = false});
  final int length;
  final int max;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final count = length < 4 ? 4 : (length > max ? max : length);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        count,
        (i) => AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.all(7),
          width: i < length ? 16 : 14,
          height: i < length ? 16 : 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < length ? (error ? c.error : c.primary) : Colors.transparent,
            border: Border.all(color: error ? c.error : (i < length ? c.primary : c.outline), width: 1.5),
          ),
        ),
      ),
    );
  }
}

/// Soft tinted background shared by the lock screens.
class _LockBackground extends StatelessWidget {
  const _LockBackground({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.hero.first.withValues(alpha: 0.16), c.surface, c.surface],
          stops: const [0, 0.45, 1],
        ),
      ),
      child: child,
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;
  static bool biometricInProgress = false;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final s = Services.I;
  String _pin = '';
  bool _error = false;
  bool _bioAvailable = false;
  int _fails = 0;

  @override
  void initState() {
    super.initState();
    _initBio();
  }

  Future<void> _initBio() async {
    if (!s.settings.biometric) return;
    final ok = await s.lock.biometricAvailable();
    if (!mounted) return;
    setState(() => _bioAvailable = ok);
    if (ok) _bio();
  }

  Future<void> _bio() async {
    LockScreen.biometricInProgress = true;
    final ok = await s.lock.biometric();
    // The system prompt pauses the activity; ignore that pause.
    Future.delayed(const Duration(seconds: 1), () => LockScreen.biometricInProgress = false);
    if (ok && mounted) widget.onUnlocked();
  }

  void _digit(String d) {
    if (_pin.length >= 6) return;
    setState(() {
      _pin += d;
      _error = false;
    });
    if (_pin.length >= 4 && s.lock.check(_pin)) {
      widget.onUnlocked();
    } else if (_pin.length == 6) {
      _fails++;
      setState(() {
        _error = true;
        _pin = '';
      });
      HapticFeedback.heavyImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      body: _LockBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SoftIcon(Icons.menu_book_rounded, size: 64, radius: 20),
                  const SizedBox(height: 18),
                  Text('Дневник', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('Введите код, чтобы продолжить', style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
                  const SizedBox(height: 26),
                  PinDots(length: _pin.length, error: _error),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 22),
                    child: _error
                        ? Text(
                            _fails >= 3
                                ? 'Забыли код? Переустановка удалит дневник и файлы на этом устройстве.'
                                : 'Неверный код',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: c.error),
                          )
                        : null,
                  ),
                  const SizedBox(height: 10),
                  PinPad(
                    onDigit: _digit,
                    onBackspace: () =>
                        setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1)),
                    extra: _bioAvailable
                        ? IconButton(
                            onPressed: _bio,
                            icon: const Icon(Icons.fingerprint, size: 28),
                            tooltip: 'Отпечаток',
                            style: IconButton.styleFrom(foregroundColor: c.primary),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key, required this.onDone, this.firstRun = false});
  final VoidCallback onDone;
  final bool firstRun;
  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  final s = Services.I;
  String _pin = '';
  String? _first;
  bool _error = false;

  void _digit(String d) {
    if (_pin.length >= 6) return;
    setState(() {
      _pin += d;
      _error = false;
    });
  }

  Future<void> _next() async {
    if (!validPin(_pin)) return;
    if (_first == null) {
      setState(() {
        _first = _pin;
        _pin = '';
      });
      return;
    }
    if (_first != _pin) {
      setState(() {
        _first = null;
        _pin = '';
        _error = true;
      });
      return;
    }
    await s.lock.setPin(_pin);
    final bio = await s.lock.biometricAvailable();
    if (bio && mounted) {
      final use = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Вход по отпечатку'),
          content: const Text('Открывать дневник отпечатком пальца или лицом? Код останется запасным способом.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Нет')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Да')),
          ],
        ),
      );
      await s.settings.update((x) => x.biometric = use ?? false);
    }
    await s.settings.update((x) => x.lockEnabled = true);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: widget.firstRun ? null : AppBar(title: const Text('Код для входа')),
      body: _LockBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.firstRun) ...[
                    const SoftIcon(Icons.shield_rounded, size: 60, radius: 18),
                    const SizedBox(height: 14),
                    Text('Дневник', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      'Придумайте код из 4–6 цифр — он защитит оценки и сообщения, если телефон возьмёт кто-то другой.',
                      textAlign: TextAlign.center,
                      style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Text(
                    _first == null ? 'Новый код' : 'Повторите код',
                    style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  PinDots(length: _pin.length, error: _error),
                  SizedBox(
                    height: 24,
                    child: _error ? Text('Коды не совпали', style: TextStyle(color: c.error)) : null,
                  ),
                  const SizedBox(height: 8),
                  PinPad(
                    onDigit: _digit,
                    onBackspace: () =>
                        setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1)),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 200,
                    child: FilledButton(onPressed: validPin(_pin) ? _next : null, child: const Text('Далее')),
                  ),
                  if (widget.firstRun)
                    TextButton(
                      onPressed: () async {
                        await s.settings.update((x) => x.lockEnabled = false);
                        widget.onDone();
                      },
                      child: const Text('Не использовать код (можно включить в Настройках)'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
