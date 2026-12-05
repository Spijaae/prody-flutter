import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';
import 'package:window_manager/window_manager.dart';

import 'app_blocker.dart';
import 'categories.dart';

/// Windows: no official "block an app" API, so Prody watches the foreground window
/// every 500 ms and, if it belongs to a blocked exe, minimises it and brings Prody's
/// shield to the front (docs/blocking.md). Prody must be running.
class WindowsBlocker extends AppBlocker {
  Timer? _timer;
  Set<String> _blocked = const {};
  DateTime? _pausedUntil;
  final _events = StreamController<BlockEvent>.broadcast();
  String? _lastExe;
  DateTime _lastEventAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Exes never blocked (Prody itself, shell, system).
  static const _never = {'prody.exe', 'explorer.exe', 'searchhost.exe', 'shellexperiencehost.exe', 'startmenuexperiencehost.exe', 'taskmgr.exe', 'lockapp.exe'};

  @override
  Future<BlockerStatus> status() async => BlockerStatus.ready;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<List<PickableApp>> listApps() async => [
        for (final c in blockCategories)
          for (final e in c.windowsExes) PickableApp(id: e, label: e, category: c.label),
      ];

  @override
  Future<void> startBlocking(BlockPlan plan) async {
    _blocked = plan.resolvedApps(android: false).difference(_never);
    _pausedUntil = null;
    _timer?.cancel();
    if (_blocked.isEmpty) return;
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _check());
  }

  @override
  Future<void> pauseBlocking(Duration d) async => _pausedUntil = DateTime.now().add(d);

  @override
  Future<void> resumeBlocking() async => _pausedUntil = null;

  @override
  Future<void> stopBlocking() async {
    _timer?.cancel();
    _timer = null;
    _blocked = const {};
  }

  @override
  Stream<BlockEvent> events() => _events.stream;

  void _check() {
    if (_pausedUntil != null && DateTime.now().isBefore(_pausedUntil!)) return;
    final hwnd = GetForegroundWindow();
    if (hwnd.address == 0) return;
    final exe = _exeOf(hwnd);
    if (exe == null || !_blocked.contains(exe)) {
      _lastExe = exe;
      return;
    }
    ShowWindow(hwnd, SW_MINIMIZE);
    unawaited(_raiseProdyShield());
    final now = DateTime.now();
    // One event per open, not per poll.
    if (exe != _lastExe || now.difference(_lastEventAt) > const Duration(seconds: 10)) {
      _lastEventAt = now;
      final cat = categoryForApp(windowsExe: exe);
      _events.add(BlockEvent(appId: exe, label: exe.replaceAll('.exe', ''), category: cat?.label ?? 'Apps', at: now));
    }
    _lastExe = exe;
  }

  Future<void> _raiseProdyShield() async {
    try {
      if (await windowManager.isMinimized()) await windowManager.restore();
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {
      // window_manager not ready (tests); ignore.
    }
  }

  static String? _exeOf(HWND hwnd) {
    final pid = calloc<Uint32>();
    try {
      GetWindowThreadProcessId(hwnd, pid);
      if (pid.value == 0) return null;
      final h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid.value).value;
      if (h.address == 0) return null;
      final buf = wsalloc(MAX_PATH);
      final size = calloc<Uint32>()..value = MAX_PATH;
      try {
        final ok = QueryFullProcessImageName(h, PROCESS_NAME_WIN32, buf, size).value;
        if (!ok) return null;
        final path = buf.toDartString();
        return path.split(RegExp(r'[\\/]')).last.toLowerCase();
      } finally {
        free(buf);
        calloc.free(size);
        CloseHandle(h);
      }
    } finally {
      calloc.free(pid);
    }
  }
}
