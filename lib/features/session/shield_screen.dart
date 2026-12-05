import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/phase.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/sky.dart';
import '../../platform/categories.dart';
import 'session_controller.dart';

/// D4: blocked-app shield (Windows and Android fallback; Android normally uses its native shield).
/// Two buttons only: Back to focus, I really need it.
class ShieldScreen extends ConsumerWidget {
  const ShieldScreen({super.key, this.app, this.category});
  final String? app;
  final String? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final cat = category != null ? categoryByKey(category!) : null;
    final title = cat?.shieldTitle ?? (app != null ? '$app can wait' : 'This can wait');
    final now = DateTime.now();
    final mins = s == null ? 0 : s.focusedSec(now) ~/ 60;
    final subtitle = s == null
        ? 'Your focus session has ended.'
        : '$mins minutes into ${s.title}.${s.note != null && s.note!.isNotEmpty ? ' Your note: ${s.note}' : ''}';
    return Scaffold(
      body: SkyBackground(
        phase: SkyPhase.night,
        clouds: false,
        child: SafeArea(
          child: PhoneColumn(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Spacer(),
                  const FluxArt(mood: FluxMood.focused, width: 180, bob: true),
                  const SizedBox(height: 28),
                  Semantics(
                      header: true,
                      child: Text(title, style: PText.title1.copyWith(fontSize: 28, color: PColors.onNight), textAlign: TextAlign.center)),
                  const SizedBox(height: 12),
                  Text(subtitle, style: PText.body.copyWith(color: PColors.onNightSub), textAlign: TextAlign.center),
                  const Spacer(),
                  PrimaryButton.onNight(label: 'Back to focus', onPressed: () => context.go(s == null ? '/today' : '/session')),
                  const SizedBox(height: 10),
                  if (s != null)
                    SecondaryButton(
                      label: 'I really need it',
                      night: true,
                      onPressed: () => context.go('/session?exit=1'),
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
