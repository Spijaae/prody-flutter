import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;

/// The web app, zipped into the Windows and Android builds (tool/bundle_web.sh), so a
/// browser on the same Wi-Fi can open Prody from this device and sync with it. Pages on
/// the internet can't reach home devices, which is why it's served from here.
class WebBundle {
  WebBundle._(this._files);

  static const assetPath = 'assets/web_bundle/prody_web.zip';

  final Map<String, ArchiveFile> _files;
  final _cache = <String, Uint8List>{};

  /// Null when this build has no web app inside (a dev build without the bundle step).
  static Future<WebBundle?> load() async {
    try {
      final data = await rootBundle.load(assetPath);
      return fromZip(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (_) {
      return null;
    }
  }

  static WebBundle? fromZip(Uint8List zip) {
    try {
      final archive = ZipDecoder().decodeBytes(zip);
      final files = {for (final f in archive.files) if (f.isFile) f.name.replaceAll('\\', '/'): f};
      return files.containsKey('index.html') ? WebBundle._(files) : null;
    } catch (_) {
      return null;
    }
  }

  /// The file at [path] ("/" is index.html), or null. index.html is served for the root,
  /// with its base href set to "/" whatever the build used (GitHub Pages builds use "/prody-flutter/").
  ({Uint8List bytes, String type, bool fresh})? file(String path) {
    var name = path.startsWith('/') ? path.substring(1) : path;
    if (name.isEmpty) name = 'index.html';
    final f = _files[name];
    if (f == null) return null;
    final bytes = _cache[name] ??= name == 'index.html' ? _rebase(f.readBytes()!) : Uint8List.fromList(f.readBytes()!);
    return (bytes: bytes, type: typeOf(name), fresh: _alwaysFresh.contains(name));
  }

  /// Fetched again on every load, so a new build shows up straight away.
  static const _alwaysFresh = {'index.html', 'flutter_bootstrap.js', 'version.json', 'manifest.json'};

  static Uint8List _rebase(List<int> html) => Uint8List.fromList(
      utf8.encode(utf8.decode(html).replaceFirst(RegExp(r'<base href="[^"]*">'), '<base href="/">')));

  static String typeOf(String name) {
    final ext = name.contains('.') ? name.substring(name.lastIndexOf('.') + 1).toLowerCase() : '';
    return switch (ext) {
      'html' => 'text/html; charset=utf-8',
      'js' || 'mjs' => 'text/javascript; charset=utf-8',
      'wasm' => 'application/wasm',
      'json' => 'application/json',
      'css' => 'text/css',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'svg' => 'image/svg+xml',
      'ico' => 'image/x-icon',
      'ttf' => 'font/ttf',
      'otf' => 'font/otf',
      'woff2' => 'font/woff2',
      'txt' => 'text/plain; charset=utf-8',
      _ => 'application/octet-stream',
    };
  }
}
