import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'session.dart';
import 'repo.dart';

/// Serialize WebView cleanup between successive screens.
Future<void> _cleanup = Future.value();
Future<void> clearBrowserData() {
  final job = _cleanup.then((_) async {
    await Future.wait<void>([
      CookieManager.instance().deleteAllCookies().then<void>((_) {}),
      WebStorageManager.instance().deleteAllData(),
      InAppWebViewController.clearAllCache(),
      removeLegacyLogin((key) => const FlutterSecureStorage().delete(key: key)),
    ]);
  });
  _cleanup = job.catchError((Object _) {});
  return job;
}

Future<void> clearWebSession(Repo repo, {Future<void> Function()? purge}) async {
  await repo.resetSession();
  await (purge ?? clearBrowserData)();
}
