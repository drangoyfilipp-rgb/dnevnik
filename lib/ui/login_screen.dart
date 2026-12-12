import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/bridge.dart';
import '../core/diagnostics.dart';
import '../core/myschool.dart';
import '../core/web_session.dart';
import '../services.dart';
import 'diagnostics_screen.dart';

class LoginIntro extends StatelessWidget {
  const LoginIntro({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final t = theme.textTheme;
    final repo = Services.I.repo;
    final expired = repo.sessionExpired;
    final primary = c.primary;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              c.primaryContainer.withValues(alpha: theme.brightness == Brightness.dark ? 0.35 : 0.85),
              c.surface,
              c.surface,
            ],
            stops: const [0, 0.55, 1],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [c.primary, Color.lerp(c.primary, c.tertiary, 0.55)!],
                          ),
                          borderRadius: BorderRadius.circular(26),
                          boxShadow: [
                            BoxShadow(
                              color: primary.withValues(alpha: 0.28),
                              blurRadius: 28,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Icon(Icons.menu_book_rounded, size: 42, color: c.onPrimary),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Дневник',
                      textAlign: TextAlign.center,
                      style: t.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.surfaceContainerHighest.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'Госуслуги · Моя школа',
                          style: t.labelMedium?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(height: 30),
                    if (expired) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: c.errorContainer.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: c.error.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.lock_clock_rounded, color: c.error, size: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Сессия Госуслуг закончилась',
                                    style: t.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: c.onErrorContainer,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Войдите заново. Сохранённые расписание, задания и оценки останутся на месте.',
                                    style: t.bodySmall?.copyWith(color: c.onErrorContainer),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                    ] else ...[
                      _FeatureRow(icon: Icons.calendar_month_rounded, text: 'Расписание и звонки на неделю'),
                      const SizedBox(height: 12),
                      _FeatureRow(icon: Icons.assignment_turned_in_rounded, text: 'Домашние задания с файлами'),
                      const SizedBox(height: 12),
                      _FeatureRow(icon: Icons.insights_rounded, text: 'Оценки, средние баллы и итоговые'),
                      const SizedBox(height: 26),
                    ],
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        textStyle: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      icon: Icon(expired ? Icons.restart_alt_rounded : Icons.login_rounded),
                      label: Text(expired ? 'Начать заново' : 'Войти через Госуслуги'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => LoginWebView(cleanStart: expired)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Вход идёт на официальной странице Госуслуг (gosuslugi.ru/school). Приложение не видит и не '
                      'сохраняет пароль. После закрытия приложения для обновления может понадобиться вход.',
                      style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () =>
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const DiagnosticsScreen())),
                      icon: const Icon(Icons.troubleshoot_rounded, size: 18),
                      label: const Text('Диагностика'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: c.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 19, color: c.primary),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
      ],
    );
  }
}

/// Official www.gosuslugi.ru/school web app in a WebView with the API bridge.
/// [browse] = «Дневник Госуслуг» from «Ещё»: no auto-close, data is captured while browsing.
/// [cleanStart] wipes the stored cookies before the first page load — used after the
/// ЕСИА wall, where the old session only leads back to the error page.
class LoginWebView extends StatefulWidget {
  const LoginWebView({super.key, this.browse = false, this.cleanStart = false, this.cleanup});
  @visibleForTesting
  final Future<void> Function()? cleanup;
  final bool browse;
  final bool cleanStart;
  @override
  State<LoginWebView> createState() => _LoginWebViewState();
}

class _LoginWebViewState extends State<LoginWebView> {
  double _progress = 0;
  String _host = '';
  bool _signedIn = false;
  bool _closing = false;
  int _datamart = 0;
  InAppWebViewController? _c;
  StreamSubscription<WebCapture>? _sub;
  Timer? _hintTimer;
  Timer? _finishTimer;
  bool _failed = false;
  bool _active(InAppWebViewController c) => mounted && _ready && !_wiping && identical(_c, c);
  bool _showHint = false;
  bool _ready = true;
  bool _wiping = false;

  @override
  void initState() {
    super.initState();
    _sub = Bridge.events.listen((cap) {
      if (!_ready || _wiping || !mounted) return;
      if (cap.isDatamart && cap.status >= 200 && cap.status < 300) {
        _datamart++;
        if (mounted) setState(() {});
        if (_signedIn && !widget.browse) {
          // Give the web app a moment to load the rest of its data, then return.
          _finishTimer?.cancel();
          _finishTimer = Timer(const Duration(seconds: 3), _finish);
        }
      }
    });
    if (widget.cleanStart || !widget.browse || !Services.I.repo.loggedIn) {
      _ready = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_restart(initial: true));
      });
    }
  }

  @override
  void dispose() {
    _finishTimer?.cancel();
    _sub?.cancel();
    _hintTimer?.cancel();
    unawaited(
      (widget.cleanup ?? clearBrowserData)().catchError(
        (Object e) => Diagnostics.instance.error('очистка WebView', e),
      ),
    );
    super.dispose();
  }

  Future<void> _restart({bool initial = false}) async {
    if (_wiping) return;
    _hintTimer?.cancel();
    _finishTimer?.cancel();
    setState(() {
      _ready = _failed = _signedIn = _closing = _showHint = false;
      _wiping = true;
      _datamart = 0;
      _progress = 0;
      _host = '';
      _c = null;
    });
    try {
      if (!initial) await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await clearWebSession(Services.I.repo, purge: widget.cleanup);
      if (!mounted) return;
      setState(() => _ready = true);
      if (!initial) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Сессия очищена — входим заново')));
      }
    } catch (e) {
      Diagnostics.instance.error('очистка входа', e);
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _wiping = false);
    }
  }

  Future<void> _check(InAppWebViewController c, WebUri? url) async {
    if (!_active(c) || _closing) return;
    Bridge.notePage(url);
    if (url == null) return;
    final u = Uri.parse(url.toString());

    if (_signedIn || !Bridge.isSchoolPage(u)) return;
    final cookies = await Bridge.portalCookies();
    if ((cookies['acc_t'] ?? '').isEmpty) return;
    final ua = await Bridge.userAgent(c);
    if (!_active(c) || _signedIn) return;
    _signedIn = true;
    await Services.I.repo.saveSession(cookies, ua);

    if (!_active(c) || _closing) return;
    setState(() {});
    if (!widget.browse) {
      if (_datamart > 0) {
        _finishTimer?.cancel();
        _finishTimer = Timer(const Duration(seconds: 3), _finish);
      }
      _hintTimer = Timer(const Duration(seconds: 12), () {
        if (mounted) setState(() => _showHint = true);
      });
    }
  }

  Future<void> _finish() async {
    if (_closing || !mounted || !_ready || _wiping) return;
    _closing = true;
    _finishTimer?.cancel();
    _hintTimer?.cancel();
    if (widget.browse) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    Services.I.repo.refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final t = theme.textTheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final controller = _c;
        if (controller != null && await controller.canGoBack()) {
          await controller.goBack();
        } else if (context.mounted) {
          if (_signedIn) {
            _finish();
          } else {
            Navigator.of(context).pop();
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.browse ? 'Дневник Госуслуг' : (_host.isEmpty ? 'Вход в Госуслуги' : _host),
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          actions: [
            TextButton(
              onPressed: _wiping ? null : _restart,
              style: TextButton.styleFrom(
                foregroundColor: c.error,
                textStyle: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Начать заново'),
            ),
            if (_signedIn || widget.browse) TextButton(onPressed: _finish, child: const Text('Готово')),
            const SizedBox(width: 4),
          ],
          bottom: _progress < 1
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(value: _progress == 0 ? null : _progress),
                )
              : null,
        ),
        body: Column(
          children: [
            if (_signedIn && !widget.browse)
              Material(
                color: c.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, size: 18, color: c.onSecondaryContainer),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _showHint && _datamart == 0
                              ? 'Если Госуслуги просят выбрать регион или дать согласие — пройдите шаги и откройте дневник, затем нажмите «Готово».'
                              : 'Вход выполнен — загружаю дневник…',
                          style: t.bodySmall?.copyWith(color: c.onSecondaryContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: !_ready
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!_failed) const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            _failed ? 'Ошибка очистки. Нажмите «Начать заново».' : 'Очищаем старую сессию…',
                            textAlign: TextAlign.center,
                            style: t.bodyMedium,
                          ),
                        ],
                      ),
                    )
                  : InAppWebView(
                      initialUrlRequest: URLRequest(url: WebUri(kMsFeedUrl)),
                      initialUserScripts: bridgeScripts(),
                      initialSettings: InAppWebViewSettings(
                        javaScriptEnabled: true,
                        domStorageEnabled: true,
                        databaseEnabled: true,
                        thirdPartyCookiesEnabled: true,
                        saveFormData: false,
                        incognito: true,
                        cacheEnabled: false,
                        supportZoom: true,
                      ),
                      onWebViewCreated: (controller) {
                        _c = controller;
                        Bridge.attach(controller, active: () => _active(controller));
                      },
                      onProgressChanged: (web, p) {
                        if (_active(web)) setState(() => _progress = p / 100);
                      },
                      onLoadStart: (web, url) {
                        if (_active(web)) setState(() => _host = url?.host ?? '');
                      },
                      onLoadStop: (controller, url) => _check(controller, url),
                      onUpdateVisitedHistory: (controller, url, _) => _check(controller, url),
                      onReceivedError: (_, req, err) {
                        if (req.isForMainFrame ?? true) {
                          Diagnostics.instance.error(
                            'WebView',
                            '${err.type} ${err.description} (${maskPath(req.url.toString())})',
                          );
                        }
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
