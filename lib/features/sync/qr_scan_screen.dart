import 'dart:async';
import 'dart:isolate';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/p_icon.dart';
import '../../platform/app_blocker.dart';
import '../../sync/pair_link.dart';
import 'qr_decode.dart';

/// Scans another device's pairing QR (phone and tablet apps). Pops with the [PairLink].
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> with WidgetsBindingObserver {
  CameraController? _cam;
  String? _problem;
  bool _denied = false;
  bool _decoding = false;
  bool _done = false;
  DateTime _last = DateTime(0);
  String? _notOurs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_stop());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The camera is released in the background and taken again on return (e.g. from Settings).
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      unawaited(_stop());
    } else if (state == AppLifecycleState.resumed && _cam == null && !_done) {
      unawaited(_start());
    }
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) return _fail('No camera found on this device.');
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final cam = CameraController(back, ResolutionPreset.medium, enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
      await cam.initialize();
      if (!mounted) {
        await cam.dispose();
        return;
      }
      await cam.startImageStream(_onFrame);
      setState(() {
        _cam = cam;
        _problem = null;
        _denied = false;
      });
    } on CameraException catch (e) {
      final denied = e.code.startsWith('CameraAccess');
      _fail(denied ? 'Prody needs the camera to scan the code. Allow it in Settings.' : "The camera didn't start. Try again.",
          denied: denied);
    } catch (_) {
      _fail("The camera didn't start. Try again.");
    }
  }

  Future<void> _stop() async {
    final cam = _cam;
    _cam = null;
    if (cam == null) return;
    try {
      if (cam.value.isStreamingImages) await cam.stopImageStream();
    } catch (_) {}
    await cam.dispose();
    if (mounted) setState(() {});
  }

  void _fail(String msg, {bool denied = false}) {
    if (!mounted) return;
    setState(() {
      _problem = msg;
      _denied = denied;
    });
  }

  /// Decodes at most ~4 frames a second, off the UI thread.
  void _onFrame(CameraImage img) {
    final now = DateTime.now();
    if (_decoding || _done || now.difference(_last) < const Duration(milliseconds: 250)) return;
    _decoding = true;
    _last = now;
    final plane = img.planes.first;
    final w = img.width, h = img.height, stride = plane.bytesPerRow;
    var luma = Uint8List.fromList(plane.bytes);
    if (luma.length < stride * h) luma = Uint8List(stride * h)..setAll(0, luma); // last row can be short
    unawaited(Isolate.run(() => decodeQrFromLuma(luma, w, h, stride)).then((text) {
      _decoding = false;
      if (text == null || _done || !mounted) return;
      final link = PairLink.parse(text);
      if (link == null) {
        if (_notOurs == null) setState(() => _notOurs = "That's not a Prody code. Open Me → Sync → Show QR code on your other device.");
        return;
      }
      _done = true;
      unawaited(HapticFeedback.selectionClick());
      context.pop(link);
    }, onError: (_) => _decoding = false));
  }

  @override
  Widget build(BuildContext context) {
    final cam = _cam;
    return Scaffold(
      backgroundColor: PColors.ink,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (cam != null && cam.value.isInitialized)
            FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: cam.value.previewSize?.height ?? 1,
                height: cam.value.previewSize?.width ?? 1,
                child: CameraPreview(cam),
              ),
            ),
          if (cam != null) const _Frame(),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: RoundIconButton(
                    tooltip: 'Back',
                    size: 44,
                    onPressed: () => context.pop(),
                    child: const PIcon(PIcons.chevL, size: 20, color: PColors.navy),
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      children: [
                        Text(
                          _problem ?? _notOurs ?? 'Point at the QR code on your other device',
                          textAlign: TextAlign.center,
                          style: PText.bodyStrong.copyWith(color: PColors.onNight),
                        ),
                        if (_denied) ...[
                          const SizedBox(height: 16),
                          SecondaryButton(label: 'Open Settings', onPressed: () => AndroidBlocker.openSetting('appInfo')),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A square guide in the middle of the preview.
class _Frame extends StatelessWidget {
  const _Frame();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Center(
          child: LayoutBuilder(builder: (context, c) {
            final side = (c.maxWidth < c.maxHeight ? c.maxWidth : c.maxHeight) * 0.66;
            return Container(
              width: side,
              height: side,
              decoration: BoxDecoration(
                border: Border.all(color: PColors.onNight, width: 3),
                borderRadius: BorderRadius.circular(PRadius.r24),
              ),
            );
          }),
        ),
      );
}
