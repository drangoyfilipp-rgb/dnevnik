import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class FileIndex {
  static Map<String, String>? _map;
  static Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/files.json');

  static Future<Map<String, String>> load() async {
    if (_map != null) return _map!;
    try {
      final f = await _file();
      _map = await f.exists() ? Map<String, String>.from(jsonDecode(await f.readAsString()) as Map) : {};
    } catch (_) {
      _map = {};
    }
    return _map!;
  }

  static Future<void> put(String url, String path) async {
    final m = await load();
    m[url] = path;
    await (await _file()).writeAsString(jsonEncode(m));
  }

  static Future<void> clear(Directory root, Directory downloads) async {
    _map = {};
    final file = File('${root.path}/files.json');
    if (await file.exists()) await file.delete();
    if (await downloads.exists()) await downloads.delete(recursive: true);
  }

  static Future<File?> existing(String url) async {
    final index = await load();
    final p = index[url];
    if (p == null || index.values.where((v) => v == p).length > 1) return null;
    final f = File(p);
    return await f.exists() && await f.length() > 0 ? f : null;
  }
}
