import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/phase.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/sky.dart';
import '../../data/providers.dart';
import '../../platform/categories.dart';
import '../../platform/notifications.dart';
import '../focus/start_focus.dart';
import '../session/session_controller.dart';
import '../../core/rules/flux.dart';
import '../today/setup_service.dart';

/// Onboarding order (PRD §8). A1 is /welcome; the rest are /onboarding/<step>.
const _steps = ['name', 'reasons', 'flux', 'blocking', 'notifications', 'first-focus'];

String _next(String step) {
  final i = _steps.indexOf(step);
  return i < 0 || i == _steps.length - 1 ? '/today' : '/onboarding/${_steps[i + 1]}';
}

/// Shared day-sky layout: Flux + bubble on top, content, one primary action at the bottom.
class _OnboardingFrame extends StatelessWidget {
  const _OnboardingFrame({required this.bubble, required this.child, required this.primary, this.secondary, this.flux = const FluxArt(width: 170, bob: true)});
  final String bubble;
  final Widget child;
  final Widget primary;
  final Widget? secondary;
  final Widget flux;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SkyBackground(
          phase: SkyPhase.day,
          stars: false,
          child: SafeArea(
            child: PhoneColumn(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 24),
                            Center(child: flux),
                            const SizedBox(height: 12),
                            FluxBubble(bubble),
                            const SizedBox(height: 24),
                            child,
                          ],
                        ),
                      ),
                    ),
                    primary,
                    if (secondary != null) Center(child: secondary!),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// A1: Flux introduces itself; one "Get started" (no accounts).
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => _OnboardingFrame(
        bubble: "Hi, I'm Flux. Plan your day, focus, and I'll grow with every minute.",
        flux: const FluxArt(mood: FluxMood.talking, width: 220, bob: true),
        primary: PrimaryButton(label: 'Get started', onPressed: () => context.go('/onboarding/name')),
        child: Column(
          children: [
            Text('Prody', style: PText.title1.copyWith(fontSize: 40, color: PColors.navy), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text('A calm planner that blocks distractions while you focus.', style: PText.body.copyWith(color: PColors.body), textAlign: TextAlign.center),
          ],
        ),
      );
}

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key, required this.step});
  final String step;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (step) {
        'name' => const _NameStep(),
        'reasons' => const _ReasonsStep(),
        'flux' => const _FluxStep(),
        'blocking' => const _BlockingStep(),
        'notifications' => const _NotificationsStep(),
        'first-focus' => const _FirstFocusStep(),
        _ => const WelcomeScreen(),
      };
}

/// A2
class _NameStep extends ConsumerStatefulWidget {
  const _NameStep();
  @override
  ConsumerState<_NameStep> createState() => _NameStepState();
}

class _NameStepState extends ConsumerState<_NameStep> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    await ref.read(settingsRepoProvider).update((s) => s.copyWith(name: _c.text.trim()));
    if (mounted) context.go(_next('name'));
  }

  @override
  Widget build(BuildContext context) => _OnboardingFrame(
        bubble: 'What should I call you?',
        primary: PrimaryButton(label: 'Continue', onPressed: _go),
        child: TextField(
          controller: _c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Your name'),
          onSubmitted: (_) => _go(),
        ),
      );
}

/// A3: up to 3 distraction types; they pre-fill the first block list.
class _ReasonsStep extends ConsumerStatefulWidget {
  const _ReasonsStep();
  @override
  ConsumerState<_ReasonsStep> createState() => _ReasonsStepState();
}

class _ReasonsStepState extends ConsumerState<_ReasonsStep> {
  final _picked = <String>[];

  Future<void> _go() async {
    await ref.read(settingsRepoProvider).update((s) => s.copyWith(reasons: List.of(_picked)));
    final repo = ref.read(blockListsRepoProvider);
    final id = await repo.ensureDefault(categories: _picked);
    for (final c in _picked) {
      await repo.setCategory(id, c, true);
    }
    if (mounted) context.go(_next('reasons'));
  }

  @override
  Widget build(BuildContext context) => _OnboardingFrame(
        bubble: 'What pulls you away most? Pick up to 3.',
        primary: PrimaryButton(label: _picked.isEmpty ? 'Skip for now' : 'Continue', onPressed: _go),
        child: Wrap(
          spacing: 8,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            for (final c in blockCategories)
              ChoicePill(
                label: c.label,
                leading: PIcon(c.icon, size: 18, color: _picked.contains(c.key) ? PColors.onNight : PColors.navy),
                selected: _picked.contains(c.key),
                onTap: () => setState(() {
                  if (_picked.contains(c.key)) {
                    _picked.remove(c.key);
                  } else if (_picked.length < 3) {
                    _picked.add(c.key);
                  }
                }),
              ),
          ],
        ),
      );
}

/// A4: the egg and three rules.
class _FluxStep extends StatelessWidget {
  const _FluxStep();

  @override
  Widget build(BuildContext context) {
    Widget rule(Color bg, String text) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(PRadius.r16)),
          child: Text(text, style: PText.bodyStrong.copyWith(color: PColors.ink)),
        );
    return _OnboardingFrame(
      bubble: "I'm still an egg. Your focus time helps me grow.",
      flux: Container(
        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: PColors.sun.withValues(alpha: 0.45), blurRadius: 50, spreadRadius: 6)]),
        child: const FluxArt(stage: FluxStage.seed, width: 180, bob: true),
      ),
      primary: PrimaryButton(label: 'Continue', onPressed: () => context.go(_next('flux'))),
      child: Column(
        children: [
          rule(PColors.pBlue, 'Every focused minute helps Flux grow'),
          rule(PColors.pGreen, 'Flux never shrinks, even on slow days'),
          rule(PColors.pOrange, 'Your first session hatches the egg'),
        ],
      ),
    );
  }
}

/// A5: plain-language disclosure first, then the OS prompt.
class _BlockingStep extends ConsumerWidget {
  const _BlockingStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = defaultTargetPlatform == TargetPlatform.android;
    final windows = defaultTargetPlatform == TargetPlatform.windows;
    final body = android
        ? 'Prody uses Android Accessibility to see which app is open during a focus session, and covers apps on your block list. '
            'It reads nothing else, and nothing leaves your phone.'
        : windows
            ? 'During a focus session Prody checks which program is in front and minimises the ones on your block list. '
                'Nothing leaves your PC. No extra permission is needed.'
            : 'App blocking is not available on this device yet. The focus timer still works.';
    return _OnboardingFrame(
      bubble: "I'll keep distractions away while you focus.",
      flux: const FluxArt(mood: FluxMood.focused, width: 170, bob: true),
      primary: PrimaryButton(
        label: android ? 'Allow blocking' : 'Continue',
        onPressed: () async {
          if (android) {
            try {
              await ref.read(appBlockerProvider).requestPermission();
            } catch (_) {}
            await ref.read(setupCheckerProvider).check();
          }
          if (context.mounted) context.go(_next('blocking'));
        },
      ),
      secondary: android ? PTextButton(label: 'Not now', onPressed: () => context.go(_next('blocking'))) : null,
      child: Text(body, style: PText.body.copyWith(color: PColors.body), textAlign: TextAlign.center),
    );
  }
}

/// A6: skipping adds a reminder card on Today.
class _NotificationsStep extends ConsumerWidget {
  const _NotificationsStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _OnboardingFrame(
        bubble: "I'll tap you on the shoulder before a session starts.",
        flux: const FluxArt(mood: FluxMood.talking, width: 170, bob: true),
        primary: PrimaryButton(
          label: 'Allow notifications',
          onPressed: () async {
            final ok = await Notifications.instance.requestPermission();
            await ref.read(settingsRepoProvider).update((s) => s.copyWith(notificationsSkipped: !ok));
            await ref.read(setupCheckerProvider).check();
            if (context.mounted) context.go(_next('notifications'));
          },
        ),
        secondary: PTextButton(
          label: 'Skip',
          onPressed: () async {
            await ref.read(settingsRepoProvider).update((s) => s.copyWith(notificationsSkipped: true));
            if (context.mounted) context.go(_next('notifications'));
          },
        ),
        child: Text('Reminders before scheduled sessions, and a nudge when time is up.', style: PText.body.copyWith(color: PColors.body), textAlign: TextAlign.center),
      );
}

/// A7: starts a real 25-min session. "Later" goes to Today.
class _FirstFocusStep extends ConsumerWidget {
  const _FirstFocusStep();

  Future<void> _finish(WidgetRef ref) => ref.read(settingsRepoProvider).update((s) => s.copyWith(onboardingDone: true));

  @override
  Widget build(BuildContext context, WidgetRef ref) => _OnboardingFrame(
        bubble: 'Ready? 25 minutes of focus will hatch me.',
        flux: const FluxArt(stage: FluxStage.seed, width: 170, bob: true),
        primary: PrimaryButton(
          label: 'Start 25 min focus',
          onPressed: () async {
            await _finish(ref);
            if (context.mounted) await startFocus(context, ref, title: 'First focus', minutes: 25);
          },
        ),
        secondary: PTextButton(
          label: 'Later',
          onPressed: () async {
            await _finish(ref);
            if (context.mounted) context.go('/today');
          },
        ),
        child: const SizedBox.shrink(),
      );
}
