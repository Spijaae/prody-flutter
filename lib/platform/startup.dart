import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

/// "Start with Windows": a value under HKCU\...\Run pointing at this exe. No admin rights needed.
abstract final class WindowsStartup {
  static const _key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _name = 'Prody';

  static Future<bool> set(bool on) async {
    if (kIsWeb || !Platform.isWindows) return false;
    final r = on
        ? await Process.run('reg', ['add', _key, '/v', _name, '/t', 'REG_SZ', '/d', '"${Platform.resolvedExecutable}"', '/f'])
        : await Process.run('reg', ['delete', _key, '/v', _name, '/f']);
    return r.exitCode == 0 || !on;
  }
}
