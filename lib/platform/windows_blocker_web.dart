import 'app_blocker.dart';

/// Web stand-in for the Windows blocker, which needs dart:ffi. Never created on web
/// (AppBlocker.create returns NoopBlocker there); it only keeps the import compiling.
class WindowsBlocker extends NoopBlocker {}
