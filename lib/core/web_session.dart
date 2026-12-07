// Полный сброс веб-сессии: иначе кнопка «Начать заново» оставляет старые cookie
// в secure storage репозитория и данные WebView, и ошибка ЕСИА возвращается до
// полной переустановки приложения.

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'bridge.dart';
import 'diagnostics.dart';
import 'repo.dart';

Future<void> clearWebSession(Repo repo) async {
  try {
    await CookieManager.instance().deleteAllCookies();
  } catch (e) {
    Diagnostics.instance.error('очистка cookie WebView', e);
  }
  try {
    await WebStorageManager.instance().deleteAllData();
  } catch (e) {
    Diagnostics.instance.error('очистка storage WebView', e);
  }
  await repo.resetSession();
  await CookieKeeper.persist();
}
